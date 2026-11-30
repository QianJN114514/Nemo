import 'package:flutter_test/flutter_test.dart';
import 'package:voicegpt/core/remote/remote_control_controller.dart';

import 'support/fake_robot_link.dart';

Future<void> settle([int ms = 80]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  test('慢速/快速对应不同的步长和转角', () {
    final controller = RemoteControlController(FakeRobotLink());
    expect(controller.speed, RemoteSpeed.slow);
    expect(controller.stepMm, 64);
    expect(controller.turnDeg, 12);

    controller.setSpeed(RemoteSpeed.fast);
    expect(controller.stepMm, 128);
    expect(controller.turnDeg, 25);

    controller.dispose();
  });

  test('按住前进会连续下发，松开后停车', () async {
    final link = FakeRobotLink(commandDelay: const Duration(milliseconds: 15));
    final controller = RemoteControlController(link);
    await controller.init();

    controller.press(RemoteMove.forward);
    await settle(120);
    controller.release(RemoteMove.forward);
    await settle(120);

    expect(link.forwardCount, greaterThan(0));
    expect(link.stopCount, greaterThan(0));

    controller.dispose();
  });

  test('前进和后退不能同时按下', () async {
    final link = FakeRobotLink(commandDelay: const Duration(milliseconds: 15));
    final controller = RemoteControlController(link);
    await controller.init();

    controller.press(RemoteMove.forward);
    controller.press(RemoteMove.backward);
    await settle(100);
    controller.release(RemoteMove.forward);
    controller.release(RemoteMove.backward);
    await settle(100);

    expect(link.backwardCount, 0);
    expect(link.forwardCount, greaterThan(0));

    controller.dispose();
  });

  test('前进和左转可以同时按住', () async {
    final link = FakeRobotLink(commandDelay: const Duration(milliseconds: 15));
    final controller = RemoteControlController(link);
    await controller.init();

    controller.press(RemoteMove.forward);
    controller.press(RemoteMove.turnLeft);
    await settle(220);
    controller.release(RemoteMove.forward);
    controller.release(RemoteMove.turnLeft);
    await settle(120);

    expect(link.forwardCount, greaterThan(0));
    expect(link.turnLeftCount, greaterThan(0));

    controller.dispose();
  });

  test('松开其中一个键不会停车，全部松开才停', () async {
    final link = FakeRobotLink(commandDelay: const Duration(milliseconds: 15));
    final controller = RemoteControlController(link);
    await controller.init();

    controller.press(RemoteMove.forward);
    controller.press(RemoteMove.turnLeft);
    await settle(80);
    controller.release(RemoteMove.forward);
    await settle(80);
    expect(link.stopCount, 0);

    controller.release(RemoteMove.turnLeft);
    await settle(120);
    expect(link.stopCount, greaterThan(0));

    controller.dispose();
  });

  test('急停会立刻下发停止并给出视觉反馈', () async {
    final link = FakeRobotLink(commandDelay: const Duration(milliseconds: 15));
    final controller = RemoteControlController(link);
    await controller.init();

    controller.press(RemoteMove.forward);
    await settle(40);
    await controller.emergencyStop();

    expect(link.stopCount, greaterThan(0));
    expect(controller.stopFlash, isTrue);

    controller.dispose();
  });
}
