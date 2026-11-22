import 'dart:async';

import 'package:voicegpt/core/remote/robot_link.dart';

/// 测试用假连接，不依赖蓝牙硬件。
class FakeRobotLink implements RobotLink {
  FakeRobotLink({
    this.connectDelay = Duration.zero,
    this.commandDelay = const Duration(milliseconds: 20),
  });

  final Duration connectDelay;
  final Duration commandDelay;

  bool _connected = false;

  int forwardCount = 0;
  int backwardCount = 0;
  int turnLeftCount = 0;
  int turnRightCount = 0;
  int stopCount = 0;

  final StreamController<RobotSensorState> _sensors =
      StreamController<RobotSensorState>.broadcast();
  final StreamController<String> _alerts = StreamController<String>.broadcast();

  @override
  bool get isConnected => _connected;

  @override
  Stream<RobotSensorState> get sensorStream => _sensors.stream;

  @override
  Stream<String> get alertStream => _alerts.stream;

  @override
  Future<bool> connect() async {
    await Future<void>.delayed(connectDelay);
    _connected = true;
    _sensors.add(const RobotSensorState());
    return true;
  }

  @override
  Future<void> forward(int millimeters) async {
    forwardCount++;
    await Future<void>.delayed(commandDelay);
  }

  @override
  Future<void> backward(int millimeters) async {
    backwardCount++;
    await Future<void>.delayed(commandDelay);
  }

  @override
  Future<void> turnLeft(int degrees) async {
    turnLeftCount++;
    await Future<void>.delayed(commandDelay);
  }

  @override
  Future<void> turnRight(int degrees) async {
    turnRightCount++;
    await Future<void>.delayed(commandDelay);
  }

  @override
  Future<void> stop() async {
    stopCount++;
  }

  @override
  Future<void> refreshSensors() async {
    _sensors.add(const RobotSensorState());
  }

  @override
  Future<void> dispose() async {
    await _sensors.close();
    await _alerts.close();
  }
}
