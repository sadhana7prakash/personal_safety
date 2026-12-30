import 'package:flutter/material.dart';

import '../controllers/voice_sos_controller.dart';
import '../models/voice_sos_state.dart';
import '../theme/safety_theme.dart';
import 'listening_indicator.dart';

/// Compact dashboard card that Member 1 can embed directly on the Main
/// Dashboard to surface Voice SOS status and open Member 4's settings screen.
class VoiceStatusBanner extends StatelessWidget {
  const VoiceStatusBanner({
    super.key,
    required this.controller,
    required this.onTapManage,
  });

  final VoiceSosController controller;
  final VoidCallback onTapManage;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final status = controller.status;
        final isListening = status.isActivelyListening;

        return Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTapManage,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: isListening
                      ? SafetyTheme.safeGreen.withValues(alpha: 0.45)
                      : SafetyTheme.borderSubtle,
                ),
              ),
              child: Row(
                children: [
                  ListeningIndicator(
                    status: status,
                    soundLevel: controller.soundLevel,
                    size: 40,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Flexible(
                              child: Text(
                                'Voice-Activated SOS',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: SafetyTheme.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            _StatusChip(status: status),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          isListening
                              ? 'Listening for ${controller.activeKeywordCount} phrase(s) including "${controller.defaultKeyword.phrase}"'
                              : (controller.statusMessage ??
                                  'Tap to enable voice trigger phrases (foreground only)'),
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: SafetyTheme.textSecondary,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Switch.adaptive(
                    value: controller.isEnabled,
                    activeTrackColor: SafetyTheme.safeGreen,
                    onChanged: (value) => controller.setEnabled(value),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final VoiceSosStatus status;

  @override
  Widget build(BuildContext context) {
    final bg = status == VoiceSosStatus.listening
        ? SafetyTheme.safeGreenSoft
        : (status == VoiceSosStatus.triggered ||
                status == VoiceSosStatus.error ||
                status == VoiceSosStatus.permanentlyDenied
            ? SafetyTheme.emergencyRedSoft
            : const Color(0xFFF2F4F7));
    final fg = status == VoiceSosStatus.listening
        ? SafetyTheme.safeGreen
        : (status == VoiceSosStatus.triggered ||
                status == VoiceSosStatus.error ||
                status == VoiceSosStatus.permanentlyDenied
            ? SafetyTheme.emergencyRedDark
            : SafetyTheme.textSecondary);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        status.displayLabel,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}
