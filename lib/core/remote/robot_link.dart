import 'dart:async';

/// 小车四个方向的避障/悬崖状态。
class RobotSensorState {
  const RobotSensorState({
    this.frontObstacle = false,
    this.rearObstacle = false,
    this.frontCliff = false,
    this.rearCliff = false,
  });

  final bool frontObstacle;
  final bool rearObstacle;
  final bool frontCliff;
  final bool rearCliff;

  bool get frontRisk => frontObstacle || frontCliff;
  bool get rearRisk => rearObstacle || rearCliff;
  bool get hasAnyRisk => frontRisk || rearRisk;

  RobotSensorState copyWith({
    bool? frontObstacle,
    bool? rearObstacle,
    bool? frontCliff,
    bool? rearCliff,
  }) {
    return RobotSensorState(
      frontObstacle: frontObstacle ?? this.frontObstacle,
      rearObstacle: rearObstacle ?? this.rearObstacle,
      frontCliff: frontCliff ?? this.frontCliff,
      rearCliff: rearCliff ?? this.rearCliff,
    );
  }
}

/// 遥控页面依赖的最小机器人能力。
///
/// XHRobot 协议没有电量上报，所以这里不提供电量。
abstract class RobotLink {
  bool get isConnected;

  Stream<RobotSensorState> get sensorStream;

  /// 需要提示给用户的一句话（例如撞到障碍、悬崖）。
  Stream<String> get alertStream;

  Future<bool> connect();

  Future<void> forward(int millimeters);

  Future<void> backward(int millimeters);

  Future<void> turnLeft(int degrees);

  Future<void> turnRight(int degrees);

  /// 立即中止当前动作并停车。
  Future<void> stop();

  Future<void> refreshSensors();

  Future<void> dispose();
}
