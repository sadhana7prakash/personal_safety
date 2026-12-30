import 'package:flutter/material.dart';

import '../controllers/voice_sos_controller.dart';
import '../models/emergency_keyword.dart';
import '../models/voice_sos_settings.dart';
import '../models/voice_sos_state.dart';
import '../theme/safety_theme.dart';
import '../widgets/keyword_tile.dart';
import '../widgets/listening_indicator.dart';

/// Complete Member 4 screen:
/// - Explicit Voice SOS enable/disable switch (foreground-only OS notice)
/// - Live microphone status, transcript preview & permission recovery
/// - Default protected keyword ("Help me")
/// - Custom emergency keyword CRUD (add / edit / delete / toggle)
/// - False-alert prevention settings (sensitivity, confidence, cooldown, final-only)
/// - Phrase simulator (lets the team test false positives without a mic)
/// - Recent voice detection history
class VoiceSosSettingsScreen extends StatefulWidget {
  const VoiceSosSettingsScreen({
    super.key,
    required this.controller,
  });

  final VoiceSosController controller;

  @override
  State<VoiceSosSettingsScreen> createState() => _VoiceSosSettingsScreenState();
}

class _VoiceSosSettingsScreenState extends State<VoiceSosSettingsScreen> {
  final TextEditingController _simulatorController = TextEditingController();
  String? _simulatorFeedback;
  bool _simulatorMatched = false;

  VoiceSosController get _c => widget.controller;

  @override
  void dispose() {
    _simulatorController.dispose();
    super.dispose();
  }

  Future<void> _showKeywordDialog({EmergencyKeyword? existing}) async {
    final textController = TextEditingController(text: existing?.phrase ?? '');
    String? errorText;
    String? warningText;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: Text(
                existing == null
                    ? 'Add Emergency Keyword'
                    : 'Edit Emergency Keyword',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Choose a clear phrase you can speak under stress. Multi-word phrases avoid accidental alerts.',
                    style: TextStyle(
                      fontSize: 13,
                      color: SafetyTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: textController,
                    autofocus: true,
                    textCapitalization: TextCapitalization.sentences,
                    maxLength: 50,
                    decoration: InputDecoration(
                      labelText: 'Emergency phrase',
                      hintText: 'e.g. Call police now',
                      errorText: errorText,
                      helperText: warningText,
                      helperMaxLines: 2,
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: SafetyTheme.emergencyRed,
                  ),
                  onPressed: () async {
                    final result = existing == null
                        ? await _c.addCustomKeyword(textController.text)
                        : await _c.updateCustomKeyword(
                            id: existing.id,
                            newRawPhrase: textController.text,
                          );

                    if (!result.isValid) {
                      setDialogState(() {
                        errorText = result.errorMessage;
                        warningText = null;
                      });
                      return;
                    }

                    if (!dialogContext.mounted) return;
                    Navigator.of(dialogContext).pop();

                    if (mounted && result.warningMessage != null) {
                      ScaffoldMessenger.of(this.context).showSnackBar(
                        SnackBar(content: Text(result.warningMessage!)),
                      );
                    }
                  },
                  child: Text(existing == null ? 'Add Phrase' : 'Save'),
                ),
              ],
            );
          },
        );
      },
    );

    textController.dispose();
  }

  Future<void> _confirmDeleteKeyword(EmergencyKeyword keyword) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove Keyword?'),
        content: Text(
          'Remove "${keyword.phrase}" from your voice-activated SOS triggers?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: SafetyTheme.emergencyRed,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _c.deleteCustomKeyword(keyword.id);
    }
  }

  Future<void> _runSimulation({required bool triggerSos}) async {
    final input = _simulatorController.text.trim();
    if (input.isEmpty) return;

    final match = await _c.simulateUtterance(
      input,
      triggerSosIfMatched: triggerSos,
    );

    if (!mounted) return;
    setState(() {
      if (match != null) {
        _simulatorMatched = true;
        _simulatorFeedback =
            'MATCHED "${match.keyword.phrase}" (${match.matchMethod}, score ${(match.score * 100).round()}%)';
      } else {
        _simulatorMatched = false;
        _simulatorFeedback = _c.cooldownSecondsLeft > 0
            ? 'Blocked by cooldown (${_c.cooldownSecondsLeft}s left).'
            : 'No match — safely ignored (prevents false alerts).';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Voice SOS Settings'),
      ),
      body: ListenableBuilder(
        listenable: _c,
        builder: (context, _) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              _buildMasterStatusCard(),
              const SizedBox(height: 12),
              _buildForegroundNotice(),
              const SizedBox(height: 20),
              _buildSectionHeader(
                'DEFAULT EMERGENCY KEYWORD',
                subtitle: 'Always active so you are never locked out',
              ),
              KeywordTile(keyword: _c.defaultKeyword),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _buildSectionHeader(
                      'MY CUSTOM EMERGENCY KEYWORDS',
                      subtitle: '${_c.customKeywords.length} configured',
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: () => _showKeywordDialog(),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Add'),
                    style: FilledButton.styleFrom(
                      backgroundColor: SafetyTheme.emergencyRed,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (_c.customKeywords.isEmpty)
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: SafetyTheme.borderSubtle),
                  ),
                  child: const Text(
                    'No custom phrases yet. Tap "Add" to configure personal triggers like "Save me" or "Call home now".',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: SafetyTheme.textSecondary),
                  ),
                )
              else
                ..._c.customKeywords.map(
                  (kw) => KeywordTile(
                    keyword: kw,
                    onToggle: (val) => _c.toggleKeywordEnabled(kw.id, val),
                    onEdit: () => _showKeywordDialog(existing: kw),
                    onDelete: () => _confirmDeleteKeyword(kw),
                  ),
                ),
              const SizedBox(height: 20),
              _buildFalseAlertProtectionCard(),
              const SizedBox(height: 16),
              _buildSimulatorCard(),
              const SizedBox(height: 16),
              _buildDetectionLogCard(),
            ],
          );
        },
      ),
    );
  }

  Widget _buildMasterStatusCard() {
    final status = _c.status;
    final showSettingsButton = status == VoiceSosStatus.permanentlyDenied;
    final showRetryButton = status == VoiceSosStatus.permissionDenied ||
        status == VoiceSosStatus.error;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                ListeningIndicator(
                  status: status,
                  soundLevel: _c.soundLevel,
                  size: 56,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        status.displayLabel,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: SafetyTheme.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _c.statusMessage ??
                            (_c.isListening
                                ? 'Listening for ${_c.activeKeywordCount} active phrase(s).'
                                : 'Turn on to detect emergency phrases while the app is open.'),
                        style: const TextStyle(
                          fontSize: 13,
                          color: SafetyTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch.adaptive(
                  value: _c.isEnabled,
                  activeTrackColor: SafetyTheme.safeGreen,
                  onChanged: (value) => _c.setEnabled(value),
                ),
              ],
            ),
            if (_c.isListening || _c.liveTranscript.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF9FAFB),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: SafetyTheme.borderSubtle),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'LIVE TRANSCRIPT',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: SafetyTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _c.liveTranscript.isEmpty
                          ? 'Speak naturally to test microphone input...'
                          : '"${_c.liveTranscript}"',
                      style: TextStyle(
                        fontSize: 14,
                        fontStyle: _c.liveTranscript.isEmpty
                            ? FontStyle.italic
                            : FontStyle.normal,
                        color: _c.liveTranscript.isEmpty
                            ? SafetyTheme.textSecondary
                            : SafetyTheme.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (_c.cooldownSecondsLeft > 0) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(
                    Icons.timer_outlined,
                    size: 16,
                    color: SafetyTheme.warningAmber,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Cooldown active (${_c.cooldownSecondsLeft}s) to prevent duplicate alerts',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: SafetyTheme.warningAmber,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _c.resetCooldown,
                    child: const Text('Reset'),
                  ),
                ],
              ),
            ],
            if (showSettingsButton || showRetryButton) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: showSettingsButton
                    ? OutlinedButton.icon(
                        onPressed: _c.openAppSettingsScreen,
                        icon: const Icon(Icons.settings_outlined),
                        label: const Text('Open App Settings'),
                      )
                    : OutlinedButton.icon(
                        onPressed: () => _c.setEnabled(true),
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Grant Permission / Retry'),
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildForegroundNotice() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: SafetyTheme.warningAmberSoft.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: SafetyTheme.warningAmber.withValues(alpha: 0.3),
        ),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: 18,
            color: SafetyTheme.warningAmber,
          ),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Foreground listening only: Android and iOS restrict always-on microphone access when an app is closed. Voice SOS listens only while enabled and active on screen.',
              style: TextStyle(
                fontSize: 12.2,
                color: SafetyTheme.warningAmber,
                height: 1.38,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFalseAlertProtectionCard() {
    final s = _c.settings;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(
                  Icons.verified_user_outlined,
                  size: 20,
                  color: SafetyTheme.safeGreen,
                ),
                SizedBox(width: 8),
                Text(
                  'False-Alert Protection',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: SafetyTheme.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'Matching Sensitivity',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            SegmentedButton<DetectionSensitivity>(
              segments: DetectionSensitivity.values
                  .map(
                    (mode) => ButtonSegment(
                      value: mode,
                      label: Text(mode.label),
                    ),
                  )
                  .toList(),
              selected: {s.sensitivity},
              onSelectionChanged: (selection) {
                _c.updateSensitivity(selection.first);
              },
            ),
            const SizedBox(height: 6),
            Text(
              s.sensitivity.description,
              style: const TextStyle(
                fontSize: 12,
                color: SafetyTheme.textSecondary,
              ),
            ),
            const Divider(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Min. Confidence Threshold',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                Text(
                  '${(s.minConfidence * 100).round()}%',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: SafetyTheme.emergencyRedDark,
                  ),
                ),
              ],
            ),
            Slider(
              value: s.minConfidence,
              min: 0.0,
              max: 0.95,
              divisions: 19,
              label: '${(s.minConfidence * 100).round()}%',
              onChanged: (v) => _c.updateMinConfidence(v),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Cooldown Between Alerts',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                Text(
                  '${s.cooldownSeconds}s',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: SafetyTheme.emergencyRedDark,
                  ),
                ),
              ],
            ),
            Slider(
              value: s.cooldownSeconds.toDouble(),
              min: 5,
              max: 60,
              divisions: 11,
              label: '${s.cooldownSeconds}s',
              onChanged: (v) => _c.updateCooldownSeconds(v.round()),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Check finalized speech only',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'Slower by ~1s, further reduces false alerts mid-sentence.',
                style: TextStyle(fontSize: 12),
              ),
              value: s.requireFinalResult,
              onChanged: _c.updateRequireFinalResult,
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Prefer on-device recognition',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'Uses offline speech engine when installed on the phone.',
                style: TextStyle(fontSize: 12),
              ),
              value: s.preferOnDevice,
              onChanged: _c.updatePreferOnDevice,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSimulatorCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(
                  Icons.science_outlined,
                  size: 20,
                  color: SafetyTheme.accentIndigo,
                ),
                SizedBox(width: 8),
                Text(
                  'Test Phrase Detection (No Mic Needed)',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: SafetyTheme.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Try "Please help me now" vs "You are so helpful" to verify false-alert protection.',
              style: TextStyle(
                fontSize: 12.2,
                color: SafetyTheme.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _simulatorController,
              decoration: const InputDecoration(
                hintText: 'Type a spoken sentence to test...',
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ActionChip(
                  label: const Text('Please help me'),
                  onPressed: () {
                    _simulatorController.text = 'Please help me right now';
                    _runSimulation(triggerSos: false);
                  },
                ),
                ActionChip(
                  label: const Text('That was helpful'),
                  onPressed: () {
                    _simulatorController.text = 'That video was really helpful';
                    _runSimulation(triggerSos: false);
                  },
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _runSimulation(triggerSos: false),
                    child: const Text('Check Match'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: SafetyTheme.emergencyRed,
                    ),
                    onPressed: () => _runSimulation(triggerSos: true),
                    child: const Text('Test SOS Trigger'),
                  ),
                ),
              ],
            ),
            if (_simulatorFeedback != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _simulatorMatched
                      ? SafetyTheme.emergencyRedSoft
                      : SafetyTheme.safeGreenSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _simulatorFeedback!,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: _simulatorMatched
                        ? SafetyTheme.emergencyRedDark
                        : SafetyTheme.safeGreen,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDetectionLogCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Recent Detection Log',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: SafetyTheme.textPrimary,
                    ),
                  ),
                ),
                if (_c.detectionLog.isNotEmpty)
                  TextButton(
                    onPressed: _c.clearDetectionLog,
                    child: const Text('Clear'),
                  ),
              ],
            ),
            if (_c.detectionLog.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'No emergency phrases detected yet.',
                  style: TextStyle(
                    fontSize: 13,
                    color: SafetyTheme.textSecondary,
                  ),
                ),
              )
            else
              ..._c.detectionLog.take(8).map((entry) {
                final time = TimeOfDay.fromDateTime(entry.timestamp)
                    .format(context);
                return Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.history_rounded,
                        size: 18,
                        color: SafetyTheme.textSecondary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '"${entry.matchedKeyword}" • ${entry.outcome.label}',
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Heard: "${entry.transcript}" ($time, ${entry.matchMethod})',
                              style: const TextStyle(
                                fontSize: 12,
                                color: SafetyTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, {String? subtitle}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.7,
              color: SafetyTheme.textSecondary,
            ),
          ),
          if (subtitle != null)
            Text(
              subtitle,
              style: const TextStyle(
                fontSize: 12,
                color: SafetyTheme.textSecondary,
              ),
            ),
        ],
      ),
    );
  }
}
