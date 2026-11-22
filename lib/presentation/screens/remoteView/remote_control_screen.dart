import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/remote/bluetooth_robot_link.dart';
import '../../../core/remote/remote_control_controller.dart';
import '../../../core/remote/robot_link.dart';
import '../../../core/services/bluetooth_service.dart';

/// 手机当遥控器：按住方向键移动，全部松开后停车。
///
/// 进入页面会切到“手动模式”，语音链路下发的运动指令会被忽略；
/// 退出页面时先停车，再交还控制权。
class RemoteControlScreen extends StatefulWidget {
  const RemoteControlScreen({super.key});

  @override
  State<RemoteControlScreen> createState() => _RemoteControlScreenState();
}

class _RemoteControlScreenState extends State<RemoteControlScreen>
    with WidgetsBindingObserver {
  late final MyBluetoothService _bluetooth;
  late final RemoteControlController _controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _bluetooth = context.read<MyBluetoothService>();

    final RobotLink link = BluetoothRobotLink(_bluetooth);
    _controller = RemoteControlController(link);

    _bluetooth.setManualMode(true);
    unawaited(_bluetooth.abortMotion());
    unawaited(_controller.init());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    unawaited(_bluetooth.stopMotion().catchError((_) {}));
    Future<void>.delayed(const Duration(milliseconds: 300), () {
      _bluetooth.setManualMode(false);
    });
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      unawaited(_controller.emergencyStop());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            return Stack(
              children: [
                _buildBackground(),
                _buildTopBar(context),
                Positioned(
                  left: 28,
                  bottom: 44,
                  child: _buildLeftPad(),
                ),
                Positioned(
                  right: 28,
                  bottom: 44,
                  child: _buildRightPad(),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 42,
                  child: Center(
                    child: _StopButton(
                      enabled: _controller.connected,
                      flashing: _controller.stopFlash,
                      onPressed: () => _controller.emergencyStop(),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 10,
                  child: Center(
                    child: Text(
                      '按住方向键移动，全部松开后停车',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.35),
                        fontSize: 11,
                      ),
                    ),
                  ),
                ),
                if (_controller.alert != null) _buildAlert(),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildBackground() {
    return Positioned.fill(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.center,
            radius: 1.1,
            colors: [
              const Color(0xFF102A33),
              Colors.black.withOpacity(0.98),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar(BuildContext context) {
    final connected = _controller.connected;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 16, 0),
        child: Row(
          children: [
            IconButton(
              tooltip: '返回',
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.arrow_back, color: Colors.white),
            ),
            const Text(
              '遥控小车',
              style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w600,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(width: 12),
            Text(
              _controller.connected ? '按住移动' : '等待连接',
              style: const TextStyle(color: Colors.white38, fontSize: 12),
            ),
            const Spacer(),
            _statusChip(
              color: connected ? Colors.lightGreenAccent : Colors.grey,
              text: connected ? '已连接' : '未连接',
            ),
            const SizedBox(width: 14),
            _riskChip('前', _controller.sensors.frontRisk),
            const SizedBox(width: 6),
            _riskChip('后', _controller.sensors.rearRisk),
            const SizedBox(width: 16),
            _buildSpeedToggle(),
          ],
        ),
      ),
    );
  }

  Widget _statusChip({required Color color, required String text}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(text, style: const TextStyle(color: Colors.white70, fontSize: 13)),
      ],
    );
  }

  Widget _riskChip(String label, bool risky) {
    final color = risky ? Colors.redAccent : Colors.lightGreenAccent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.55)),
      ),
      child: Text(
        '$label${risky ? '有障碍' : '安全'}',
        style: TextStyle(color: color, fontSize: 12),
      ),
    );
  }

  Widget _buildSpeedToggle() {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.08),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _speedOption('慢', RemoteSpeed.slow),
          _speedOption('快', RemoteSpeed.fast),
        ],
      ),
    );
  }

  Widget _speedOption(String label, RemoteSpeed speed) {
    final selected = _controller.speed == speed;
    return GestureDetector(
      onTap: () => _controller.setSpeed(speed),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? Colors.lightBlueAccent : Colors.transparent,
          borderRadius: BorderRadius.circular(19),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.black : Colors.white70,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildLeftPad() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _padButton(
          icon: Icons.keyboard_arrow_up,
          label: '前进',
          move: RemoteMove.forward,
        ),
        const SizedBox(height: 18),
        _padButton(
          icon: Icons.keyboard_arrow_down,
          label: '后退',
          move: RemoteMove.backward,
        ),
      ],
    );
  }

  Widget _buildRightPad() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _padButton(
          icon: Icons.keyboard_arrow_left,
          label: '左转',
          move: RemoteMove.turnLeft,
        ),
        const SizedBox(width: 18),
        _padButton(
          icon: Icons.keyboard_arrow_right,
          label: '右转',
          move: RemoteMove.turnRight,
        ),
      ],
    );
  }

  Widget _padButton({
    required IconData icon,
    required String label,
    required RemoteMove move,
  }) {
    final enabled = _controller.connected;
    final active = _controller.isPressed(move);
    final color = active
        ? Colors.lightBlueAccent.withOpacity(0.28)
        : Colors.white.withOpacity(0.10);
    final border = active
        ? Colors.lightBlueAccent.withOpacity(0.9)
        : Colors.white.withOpacity(0.22);

    return Opacity(
      opacity: enabled ? 1 : 0.35,
      child: Listener(
        onPointerDown: enabled
            ? (_) {
                HapticFeedback.selectionClick();
                _controller.press(move);
              }
            : null,
        onPointerUp: enabled ? (_) => _controller.release(move) : null,
        onPointerCancel: enabled ? (_) => _controller.release(move) : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 90),
          width: 96,
          height: 96,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: border),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                color: active ? Colors.lightBlueAccent : Colors.white,
                size: 42,
              ),
              Text(
                label,
                style: TextStyle(
                  color: active ? Colors.lightBlueAccent : Colors.white70,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAlert() {
    return Positioned(
      top: 62,
      left: 0,
      right: 0,
      child: Center(
        child: GestureDetector(
          onTap: _controller.clearAlert,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.orange.withOpacity(0.92),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.warning_amber, color: Colors.black, size: 18),
                const SizedBox(width: 8),
                Text(
                  _controller.alert!,
                  style: const TextStyle(color: Colors.black, fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StopButton extends StatefulWidget {
  const _StopButton({
    required this.enabled,
    required this.flashing,
    required this.onPressed,
  });

  final bool enabled;
  final bool flashing;
  final VoidCallback onPressed;

  @override
  State<_StopButton> createState() => _StopButtonState();
}

class _StopButtonState extends State<_StopButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.enabled;
    return AnimatedScale(
      scale: _down ? 0.92 : 1,
      duration: const Duration(milliseconds: 80),
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _down = true) : null,
        onTapUp: enabled
            ? (_) {
                setState(() => _down = false);
                HapticFeedback.mediumImpact();
                widget.onPressed();
              }
            : null,
        onTapCancel: enabled ? () => setState(() => _down = false) : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: 108,
          height: 108,
          decoration: BoxDecoration(
            color: widget.flashing
                ? Colors.red
                : enabled
                    ? Colors.redAccent.withOpacity(0.92)
                    : Colors.redAccent.withOpacity(0.35),
            shape: BoxShape.circle,
            boxShadow: enabled
                ? [
                    BoxShadow(
                      color: Colors.redAccent.withOpacity(
                        widget.flashing ? 0.75 : 0.35,
                      ),
                      blurRadius: widget.flashing ? 40 : 24,
                      spreadRadius: widget.flashing ? 10 : 4,
                    ),
                  ]
                : null,
          ),
          child: Center(
            child: Text(
              widget.flashing ? '已急停' : '急停',
              style: TextStyle(
                color: Colors.white,
                fontSize: widget.flashing ? 18 : 22,
                fontWeight: FontWeight.w700,
                letterSpacing: 2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
