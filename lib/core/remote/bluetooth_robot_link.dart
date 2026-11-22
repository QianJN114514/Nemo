import 'dart:async';

import '../services/bluetooth_service.dart';
import 'robot_link.dart';

/// 把现有的 [MyBluetoothService] 适配成遥控页面使用的 [RobotLink]。
///
/// 复用全局唯一的蓝牙连接，避免遥控和语音抢同一个 BLE 设备。
class BluetoothRobotLink implements RobotLink {
  BluetoothRobotLink(this._service);

  final MyBluetoothService _service;

  final StreamController<RobotSensorState> _sensors =
      StreamController<RobotSensorState>.broadcast();
  final StreamController<String> _alerts = StreamController<String>.broadcast();

  StreamSubscription<DeviceResponseEvent>? _subscription;

  @override
  bool get isConnected => _service.isConnected;

  @override
  Stream<RobotSensorState> get sensorStream => _sensors.stream;

  @override
  Stream<String> get alertStream => _alerts.stream;

  void _listen() {
    if (_subscription != null) return;
    _subscription = _service.responseStream.listen((event) {
      if (event is SensorStatusEvent) {
        _sensors.add(RobotSensorState(
          frontObstacle: event.frontObstacle,
          rearObstacle: event.rearObstacle,
          frontCliff: event.frontCliff,
          rearCliff: event.rearCliff,
        ));
      } else if (event is MotionInterruptedEvent) {
        _alerts.add('遇到${_obstacleText(event.obstacleType)}，小车已自动停下');
      }
    });
  }

  String _obstacleText(int type) {
    switch (type) {
      case 0x01:
        return '前方障碍';
      case 0x02:
        return '后方障碍';
      case 0x03:
        return '前方悬崖';
      case 0x04:
        return '后方悬崖';
      default:
        return '障碍';
    }
  }

  @override
  Future<bool> connect() async {
    _listen();
    return _service.ensureConnected();
  }

  @override
  Future<void> forward(int millimeters) async {
    final fb = await _service.sendLinearMotionAndAwaitFeedback(
      '前进',
      millimeters,
      fromManual: true,
    );
    if (fb.kind == LinearMotionEndKind.timedOut) {
      _alerts.add('小车没有回报完成，请确认周围是否安全');
    }
    await refreshSensors();
  }

  @override
  Future<void> backward(int millimeters) async {
    final fb = await _service.sendLinearMotionAndAwaitFeedback(
      '后退',
      millimeters,
      fromManual: true,
    );
    if (fb.kind == LinearMotionEndKind.timedOut) {
      _alerts.add('小车没有回报完成，请确认周围是否安全');
    }
    await refreshSensors();
  }

  @override
  Future<void> turnLeft(int degrees) async {
    await _service.sendCommand('左转', degrees, fromManual: true);
    await refreshSensors();
  }

  @override
  Future<void> turnRight(int degrees) async {
    await _service.sendCommand('右转', degrees, fromManual: true);
    await refreshSensors();
  }

  @override
  Future<void> stop() => _service.abortMotion();

  @override
  Future<void> refreshSensors() => _service.querySensors();

  @override
  Future<void> dispose() async {
    await _subscription?.cancel();
    _subscription = null;
    await _sensors.close();
    await _alerts.close();
  }
}
