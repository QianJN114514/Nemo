import 'dart:async';

import 'package:flutter/foundation.dart';

import 'robot_link.dart';

enum RemoteSpeed { slow, fast }

enum RemoteMove { forward, backward, turnLeft, turnRight }

/// 遥控页面的状态与输入调度。
///
/// 输入模型是“按住走、松开停”：
/// - 前进/后退互斥，左转/右转互斥；
/// - 前进 + 左转可以同时按住，控制器会交替下发「走一步 / 转一点」；
/// - 只有所有方向键都松开时才停车，松开其中一个不会停。
class RemoteControlController extends ChangeNotifier {
  RemoteControlController(this._link);

  final RobotLink _link;

  StreamSubscription<RobotSensorState>? _sensorSubscription;
  StreamSubscription<String>? _alertSubscription;

  final Set<RemoteMove> _pressed = <RemoteMove>{};
  bool _connected = false;
  bool _loopRunning = false;
  bool _stopWhenIdle = false;
  bool _disposed = false;
  bool _preferTurn = false;
  bool _stopFlash = false;
  int _stepsSinceSensorQuery = 0;
  RobotSensorState _sensors = const RobotSensorState();
  String? _alert;
  RemoteSpeed _speed = RemoteSpeed.slow;
  Timer? _flashTimer;

  bool get connected => _connected;
  bool get busy => _loopRunning;
  bool get stopFlash => _stopFlash;
  RobotSensorState get sensors => _sensors;
  String? get alert => _alert;
  RemoteSpeed get speed => _speed;

  int get stepMm => _speed == RemoteSpeed.slow ? 80 : 160;
  int get turnDeg => _speed == RemoteSpeed.slow ? 12 : 25;
  String get speedLabel => _speed == RemoteSpeed.slow ? '慢' : '快';

  bool isPressed(RemoteMove move) => _pressed.contains(move);

  Future<void> init() async {
    _sensorSubscription = _link.sensorStream.listen((state) {
      if (_disposed) return;
      _sensors = state;
      notifyListeners();
    });
    _alertSubscription = _link.alertStream.listen((message) {
      if (_disposed) return;
      _alert = message;
      notifyListeners();
    });

    try {
      _connected = await _link.connect();
    } catch (e) {
      _connected = false;
      _alert = '连接失败：$e';
    }
    if (_disposed) return;
    notifyListeners();
    if (_connected) {
      unawaited(_safeRefreshSensors());
    }
  }

  void setSpeed(RemoteSpeed value) {
    if (_speed == value) return;
    _speed = value;
    notifyListeners();
  }

  void clearAlert() {
    if (_alert == null) return;
    _alert = null;
    notifyListeners();
  }

  /// 手指按下方向键。重复按下同一个键会被忽略。
  void press(RemoteMove move) {
    if (_disposed || !_connected) return;
    if (_pressed.contains(move)) return;
    if (_hasOpposite(move)) {
      _alert = '不能同时按相反方向';
      notifyListeners();
      return;
    }
    _pressed.add(move);
    _stopWhenIdle = false;
    _alert = null;
    notifyListeners();
    if (!_loopRunning) {
      unawaited(_runLoop());
    }
  }

  /// 手指松开方向键。只有所有键都松开才安排停车。
  void release(RemoteMove move) {
    if (_disposed) return;
    if (!_pressed.remove(move)) return;
    if (_pressed.isEmpty) {
      _stopWhenIdle = true;
    }
    notifyListeners();
  }

  bool _hasOpposite(RemoteMove move) {
    switch (move) {
      case RemoteMove.forward:
        return _pressed.contains(RemoteMove.backward);
      case RemoteMove.backward:
        return _pressed.contains(RemoteMove.forward);
      case RemoteMove.turnLeft:
        return _pressed.contains(RemoteMove.turnRight);
      case RemoteMove.turnRight:
        return _pressed.contains(RemoteMove.turnLeft);
    }
  }

  RemoteMove? _nextMove() {
    final RemoteMove? linear;
    if (_pressed.contains(RemoteMove.forward)) {
      linear = RemoteMove.forward;
    } else if (_pressed.contains(RemoteMove.backward)) {
      linear = RemoteMove.backward;
    } else {
      linear = null;
    }

    final RemoteMove? turn;
    if (_pressed.contains(RemoteMove.turnLeft)) {
      turn = RemoteMove.turnLeft;
    } else if (_pressed.contains(RemoteMove.turnRight)) {
      turn = RemoteMove.turnRight;
    } else {
      turn = null;
    }

    if (linear != null && turn != null) {
      _preferTurn = !_preferTurn;
      return _preferTurn ? turn : linear;
    }
    return linear ?? turn;
  }

  Future<void> _runLoop() async {
    _loopRunning = true;
    notifyListeners();
    try {
      while (!_disposed && _pressed.isNotEmpty && !_stopWhenIdle) {
        final move = _nextMove();
        if (move == null) break;
        try {
          switch (move) {
            case RemoteMove.forward:
              await _link.forward(stepMm);
              break;
            case RemoteMove.backward:
              await _link.backward(stepMm);
              break;
            case RemoteMove.turnLeft:
              await _link.turnLeft(turnDeg);
              break;
            case RemoteMove.turnRight:
              await _link.turnRight(turnDeg);
              break;
          }
        } catch (e) {
          _alert = '操作失败：$e';
          _pressed.clear();
          _stopWhenIdle = true;
          notifyListeners();
        }

        _stepsSinceSensorQuery++;
        if (_stepsSinceSensorQuery >= 4) {
          _stepsSinceSensorQuery = 0;
          unawaited(_safeRefreshSensors());
        }
        // 给其它事件（松手、另一个键按下）一个插队的机会。
        await Future<void>.delayed(const Duration(milliseconds: 12));
      }
    } finally {
      _loopRunning = false;
      if (_stopWhenIdle) {
        _stopWhenIdle = false;
        try {
          await _link.stop();
        } catch (_) {}
        unawaited(_safeRefreshSensors());
      }
      if (!_disposed) notifyListeners();
      if (!_disposed && _pressed.isNotEmpty && !_stopWhenIdle) {
        unawaited(_runLoop());
      }
    }
  }

  Future<void> _safeRefreshSensors() async {
    try {
      await _link.refreshSensors();
    } catch (_) {}
  }

  /// 急停：立刻清空所有按键状态并下发停止包。
  Future<void> emergencyStop() async {
    _pressed.clear();
    _stopWhenIdle = true;
    _stopFlash = true;
    _flashTimer?.cancel();
    _flashTimer = Timer(const Duration(milliseconds: 900), () {
      _stopFlash = false;
      if (!_disposed) notifyListeners();
    });
    notifyListeners();
    try {
      await _link.stop();
    } catch (e) {
      _alert = '急停失败：$e';
    }
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _flashTimer?.cancel();
    _sensorSubscription?.cancel();
    _alertSubscription?.cancel();
    unawaited(_link.dispose());
    super.dispose();
  }
}
