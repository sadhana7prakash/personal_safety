import 'package:flutter/material.dart';

import '../models/voice_sos_state.dart';
import '../theme/safety_theme.dart';

/// Animated pulsing microphone badge indicating live Voice SOS state.
class ListeningIndicator extends StatefulWidget {
  const ListeningIndicator({
    super.key,
    required this.status,
    this.soundLevel = 0.0,
    this.size = 64,
  });

  final VoiceSosStatus status;
  final double soundLevel;
  final double size;

  @override
  State<ListeningIndicator> createState() => _ListeningIndicatorState();
}

class _ListeningIndicatorState extends State<ListeningIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant ListeningIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.status != widget.status) {
      _syncAnimation();
    }
  }

  void _syncAnimation() {
    if (widget.status == VoiceSosStatus.listening ||
        widget.status == VoiceSosStatus.triggered) {
      if (!_pulseController.isAnimating) {
        _pulseController.repeat();
      }
    } else {
      _pulseController.stop();
      _pulseController.reset();
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  Color _accentColor() {
    switch (widget.status) {
      case VoiceSosStatus.listening:
        return SafetyTheme.safeGreen;
      case VoiceSosStatus.triggered:
        return SafetyTheme.emergencyRed;
      case VoiceSosStatus.initializing:
        return SafetyTheme.accentIndigo;
      case VoiceSosStatus.pausedForBackground:
      case VoiceSosStatus.pausedForSos:
      case VoiceSosStatus.permissionDenied:
        return SafetyTheme.warningAmber;
      case VoiceSosStatus.permanentlyDenied:
      case VoiceSosStatus.unavailable:
      case VoiceSosStatus.error:
        return SafetyTheme.emergencyRed;
      case VoiceSosStatus.idle:
        return SafetyTheme.textSecondary;
    }
  }

  IconData _icon() {
    switch (widget.status) {
      case VoiceSosStatus.listening:
        return Icons.mic_rounded;
      case VoiceSosStatus.triggered:
        return Icons.warning_amber_rounded;
      case VoiceSosStatus.pausedForBackground:
      case VoiceSosStatus.pausedForSos:
        return Icons.pause_circle_outline_rounded;
      case VoiceSosStatus.permissionDenied:
      case VoiceSosStatus.permanentlyDenied:
        return Icons.mic_off_rounded;
      case VoiceSosStatus.unavailable:
      case VoiceSosStatus.error:
        return Icons.error_outline_rounded;
      case VoiceSosStatus.initializing:
      case VoiceSosStatus.idle:
        return Icons.mic_none_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = _accentColor();
    final isActive = widget.status == VoiceSosStatus.listening ||
        widget.status == VoiceSosStatus.triggered;
    // Normalize Android/iOS dB sound level loosely into 0..1 visual boost.
    final normalizedLevel = ((widget.soundLevel + 2) / 12).clamp(0.0, 1.0);

    return SizedBox(
      width: widget.size + 28,
      height: widget.size + 28,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (isActive)
            AnimatedBuilder(
              animation: _pulseController,
              builder: (context, _) {
                final t = _pulseController.value;
                final scale = 1.0 + (0.36 * t) + (0.14 * normalizedLevel);
                return Opacity(
                  opacity: (1.0 - t) * 0.45,
                  child: Transform.scale(
                    scale: scale,
                    child: Container(
                      width: widget.size,
                      height: widget.size,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: color,
                      ),
                    ),
                  ),
                );
              },
            ),
          Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: 0.14),
              border: Border.all(color: color, width: 2),
            ),
            child: widget.status == VoiceSosStatus.initializing
                ? Padding(
                    padding: EdgeInsets.all(widget.size * 0.28),
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: color,
                    ),
                  )
                : Icon(_icon(), color: color, size: widget.size * 0.48),
          ),
        ],
      ),
    );
  }
}
