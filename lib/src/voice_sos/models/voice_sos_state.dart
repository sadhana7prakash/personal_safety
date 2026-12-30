import 'package:flutter/foundation.dart';

/// Runtime states of the foreground Voice SOS listener.
enum VoiceSosStatus {
  /// Feature is disabled by the user or stopped cleanly.
  idle,

  /// Requesting permissions and initializing the speech recognition engine.
  initializing,

  /// Actively listening in the foreground for emergency phrases.
  listening,

  /// Paused automatically because the app moved to background (OS restriction).
  pausedForBackground,

  /// Paused temporarily while the 5-second SOS screen or Member 3's
  /// camera/audio recording owns the microphone.
  pausedForSos,

  /// Microphone or speech permission was denied (can ask again).
  permissionDenied,

  /// Permission was permanently denied; user must enable it in OS Settings.
  permanentlyDenied,

  /// Device lacks speech recognition support or service is unavailable.
  unavailable,

  /// An emergency keyword was just detected and sent to confirmation.
  triggered,

  /// Recoverable error encountered during recognition.
  error,
}

extension VoiceSosStatusX on VoiceSosStatus {
  String get displayLabel {
    switch (this) {
      case VoiceSosStatus.idle:
        return 'Off';
      case VoiceSosStatus.initializing:
        return 'Starting...';
      case VoiceSosStatus.listening:
        return 'Listening';
      case VoiceSosStatus.pausedForBackground:
        return 'Paused (Background)';
      case VoiceSosStatus.pausedForSos:
        return 'Paused (SOS Active)';
      case VoiceSosStatus.permissionDenied:
        return 'Mic Permission Needed';
      case VoiceSosStatus.permanentlyDenied:
        return 'Mic Blocked in Settings';
      case VoiceSosStatus.unavailable:
        return 'Speech Unavailable';
      case VoiceSosStatus.triggered:
        return 'Keyword Detected!';
      case VoiceSosStatus.error:
        return 'Listener Error';
    }
  }

  bool get isActivelyListening => this == VoiceSosStatus.listening;
}

/// Outcome of a single voice detection event (used for history & debugging).
enum VoiceDetectionOutcome {
  pendingConfirmation,
  cancelledByUser,
  proceededByUser,
  autoProceeded,
  suppressedByCooldown,
}

extension VoiceDetectionOutcomeX on VoiceDetectionOutcome {
  String get label {
    switch (this) {
      case VoiceDetectionOutcome.pendingConfirmation:
        return 'Pending';
      case VoiceDetectionOutcome.cancelledByUser:
        return 'Cancelled';
      case VoiceDetectionOutcome.proceededByUser:
        return 'SOS Sent';
      case VoiceDetectionOutcome.autoProceeded:
        return 'Auto-Sent';
      case VoiceDetectionOutcome.suppressedByCooldown:
        return 'Cooldown';
    }
  }
}

/// Audit log item shown in the Voice SOS screen and optionally synced to Member 6.
@immutable
class VoiceDetectionLogEntry {
  const VoiceDetectionLogEntry({
    required this.id,
    required this.matchedKeyword,
    required this.transcript,
    required this.confidence,
    required this.confidenceReported,
    required this.matchMethod,
    required this.timestamp,
    required this.outcome,
  });

  final String id;
  final String matchedKeyword;
  final String transcript;
  final double confidence;
  final bool confidenceReported;
  final String matchMethod; // "exact", "fuzzy", or "simulated"
  final DateTime timestamp;
  final VoiceDetectionOutcome outcome;

  VoiceDetectionLogEntry copyWith({VoiceDetectionOutcome? outcome}) {
    return VoiceDetectionLogEntry(
      id: id,
      matchedKeyword: matchedKeyword,
      transcript: transcript,
      confidence: confidence,
      confidenceReported: confidenceReported,
      matchMethod: matchMethod,
      timestamp: timestamp,
      outcome: outcome ?? this.outcome,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'matchedKeyword': matchedKeyword,
      'transcript': transcript,
      'confidence': confidence,
      'confidenceReported': confidenceReported,
      'matchMethod': matchMethod,
      'timestamp': timestamp.toIso8601String(),
      'outcome': outcome.name,
    };
  }
}
