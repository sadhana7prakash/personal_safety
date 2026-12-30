import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/sos_trigger_event.dart';
import '../theme/safety_theme.dart';

/// Shared 5-second SOS confirmation screen (Member 5 workflow) triggered by
/// BOTH Member 4 (voice emergency keyword) and Member 1 (manual SOS button).
///
/// Behavior:
/// - Counts down from 5 seconds to 0.
/// - "Cancel SOS" stops the emergency process immediately and resumes Voice SOS.
/// - "Proceed" immediately activates the emergency workflow.
/// - If no action is taken, automatically proceeds after 5 seconds.
/// - Once activated, displays the enriched alert preview (Members 1, 2, 3, 5, 6).
class SosConfirmationScreen extends StatefulWidget {
  const SosConfirmationScreen({
    super.key,
    required this.initialEvent,
    required this.onCancel,
    required this.onProceed,
    required this.onResolve,
    this.countdownSeconds = 5,
  });

  final SosTriggerEvent initialEvent;
  final Future<void> Function(SosTriggerEvent event) onCancel;
  final Future<SosTriggerEvent> Function(
    SosTriggerEvent event, {
    required bool autoProceeded,
  }) onProceed;
  final Future<void> Function(SosTriggerEvent event) onResolve;
  final int countdownSeconds;

  @override
  State<SosConfirmationScreen> createState() => _SosConfirmationScreenState();
}

class _SosConfirmationScreenState extends State<SosConfirmationScreen> {
  Timer? _timer;
  late int _secondsRemaining;
  bool _isProcessing = false;
  bool _isActivated = false;
  bool _autoProceeded = false;
  SosTriggerEvent? _activeEvent;

  @override
  void initState() {
    super.initState();
    _secondsRemaining = widget.countdownSeconds;
    HapticFeedback.heavyImpact();
    _startCountdown();
  }

  void _startCountdown() {
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_secondsRemaining <= 1) {
        timer.cancel();
        setState(() => _secondsRemaining = 0);
        _proceed(autoProceeded: true);
      } else {
        setState(() => _secondsRemaining--);
        HapticFeedback.selectionClick();
      }
    });
  }

  Future<void> _cancel() async {
    if (_isProcessing || _isActivated) return;
    _timer?.cancel();
    setState(() => _isProcessing = true);
    await widget.onCancel(widget.initialEvent);
    if (mounted) {
      Navigator.of(context).pop(false);
    }
  }

  Future<void> _proceed({required bool autoProceeded}) async {
    if (_isProcessing || _isActivated) return;
    _timer?.cancel();
    setState(() {
      _isProcessing = true;
      _autoProceeded = autoProceeded;
    });
    final activated = await widget.onProceed(
      widget.initialEvent,
      autoProceeded: autoProceeded,
    );
    if (!mounted) return;
    setState(() {
      _isProcessing = false;
      _isActivated = true;
      _activeEvent = activated;
    });
  }

  Future<void> _resolve() async {
    if (_isProcessing || _activeEvent == null) return;
    setState(() => _isProcessing = true);
    await widget.onResolve(_activeEvent!);
    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: _isActivated
            ? const Color(0xFF1A0707)
            : SafetyTheme.emergencyRedDark,
        body: SafeArea(
          child: _isActivated ? _buildActiveView() : _buildCountdownView(),
        ),
      ),
    );
  }

  Widget _buildCountdownView() {
    final event = widget.initialEvent;
    final isVoice = event.source == SosTriggerSource.voiceKeyword;
    final progress =
        widget.countdownSeconds == 0 ? 0.0 : _secondsRemaining / widget.countdownSeconds;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isVoice ? Icons.mic_rounded : Icons.touch_app_rounded,
                  color: Colors.white,
                  size: 16,
                ),
                const SizedBox(width: 6),
                Text(
                  isVoice
                      ? 'Voice Trigger: "${event.matchedKeyword ?? ''}"'
                      : 'Manual SOS Trigger',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          const Text(
            'Emergency SOS',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: 32,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Are you sure you want to send an SOS alert?\nYour emergency contacts will be notified.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Color(0xFFFFE4E2),
              fontSize: 16,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 36),
          SizedBox(
            width: 196,
            height: 196,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 196,
                  height: 196,
                  child: CircularProgressIndicator(
                    value: progress,
                    strokeWidth: 10,
                    backgroundColor: Colors.white.withValues(alpha: 0.2),
                    valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _secondsRemaining.toString().padLeft(2, '0'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 64,
                        fontWeight: FontWeight.w900,
                        height: 1.0,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'SECONDS REMAINING',
                      style: TextStyle(
                        color: Color(0xFFFFE4E2),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (isVoice && event.transcript != null && event.transcript!.isNotEmpty) ...[
            const SizedBox(height: 24),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                'Heard: "${event.transcript}"',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          ],
          const Spacer(),
          const Text(
            'Auto-proceeds if no action is taken',
            style: TextStyle(
              color: Color(0xFFFFD3CF),
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _isProcessing ? null : _cancel,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white, width: 1.8),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'Cancel SOS',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: ElevatedButton(
                  onPressed: _isProcessing
                      ? null
                      : () => _proceed(autoProceeded: false),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: SafetyTheme.emergencyRedDark,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: _isProcessing
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.2),
                        )
                      : const Text(
                          'Proceed',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActiveView() {
    final event = _activeEvent!;
    final prettyJson = const JsonEncoder.withIndent('  ')
        .convert(event.toBackendJson());

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: SafetyTheme.emergencyRed,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.emergency_rounded, color: Colors.white, size: 28),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'SOS Alert Activated',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  _autoProceeded
                      ? 'Auto-proceeded after 5-second countdown. Voice mic paused so Member 3 recording can run cleanly.'
                      : 'Confirmed by user. Voice mic paused so Member 3 recording can run cleanly.',
                  style: const TextStyle(
                    color: Color(0xFFFFE4E2),
                    fontSize: 13.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _DarkInfoCard(
            title: 'Member 5 • Generated SMS Alert Preview',
            body: event.buildEmergencyMessage(),
          ),
          const SizedBox(height: 12),
          _DarkInfoCard(
            title: 'Member 6 • Backend Payload (POST /api/sos/trigger)',
            body: prettyJson,
            monospace: true,
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: _isProcessing ? null : _resolve,
            icon: const Icon(Icons.check_circle_outline_rounded),
            label: const Text(
              'Mark Emergency Resolved & Resume Voice SOS',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: SafetyTheme.safeGreen,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DarkInfoCard extends StatelessWidget {
  const _DarkInfoCard({
    required this.title,
    required this.body,
    this.monospace = false,
  });

  final String title;
  final String body;
  final bool monospace;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Color(0xFFFFB4AE),
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 8),
          SelectableText(
            body,
            style: TextStyle(
              color: Colors.white,
              fontSize: monospace ? 11.5 : 13,
              fontFamily: monospace ? 'monospace' : null,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}
