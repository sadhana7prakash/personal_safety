import 'package:flutter/material.dart';

import '../models/emergency_keyword.dart';
import '../theme/safety_theme.dart';

/// Displays either the locked default keyword ("Help me") or an editable/
/// deletable custom emergency keyword.
class KeywordTile extends StatelessWidget {
  const KeywordTile({
    super.key,
    required this.keyword,
    this.onToggle,
    this.onEdit,
    this.onDelete,
  });

  final EmergencyKeyword keyword;
  final ValueChanged<bool>? onToggle;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final isDefault = keyword.isDefault;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: isDefault
            ? SafetyTheme.emergencyRedSoft.withValues(alpha: 0.55)
            : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDefault
              ? SafetyTheme.emergencyRed.withValues(alpha: 0.35)
              : SafetyTheme.borderSubtle,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: isDefault
                  ? SafetyTheme.emergencyRed
                  : (keyword.isEnabled
                      ? SafetyTheme.safeGreenSoft
                      : const Color(0xFFF2F4F7)),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              isDefault ? Icons.shield_rounded : Icons.record_voice_over_rounded,
              color: isDefault
                  ? Colors.white
                  : (keyword.isEnabled
                      ? SafetyTheme.safeGreen
                      : SafetyTheme.textSecondary),
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '"${keyword.phrase}"',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: keyword.isEnabled
                        ? SafetyTheme.textPrimary
                        : SafetyTheme.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isDefault
                      ? 'DEFAULT • Always active for safety'
                      : (keyword.isEnabled ? 'Active custom phrase' : 'Paused'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isDefault ? FontWeight.w600 : FontWeight.w500,
                    color: isDefault
                        ? SafetyTheme.emergencyRedDark
                        : SafetyTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (isDefault)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: SafetyTheme.emergencyRed.withValues(alpha: 0.35),
                ),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.lock_outline_rounded,
                    size: 13,
                    color: SafetyTheme.emergencyRedDark,
                  ),
                  SizedBox(width: 4),
                  Text(
                    'Default',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: SafetyTheme.emergencyRedDark,
                    ),
                  ),
                ],
              ),
            )
          else ...[
            Switch.adaptive(
              value: keyword.isEnabled,
              activeTrackColor: SafetyTheme.safeGreen,
              onChanged: onToggle,
            ),
            IconButton(
              tooltip: 'Edit phrase',
              onPressed: onEdit,
              icon: const Icon(
                Icons.edit_outlined,
                size: 20,
                color: SafetyTheme.textSecondary,
              ),
              visualDensity: VisualDensity.compact,
            ),
            IconButton(
              tooltip: 'Delete phrase',
              onPressed: onDelete,
              icon: const Icon(
                Icons.delete_outline_rounded,
                size: 20,
                color: SafetyTheme.emergencyRed,
              ),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ],
      ),
    );
  }
}
