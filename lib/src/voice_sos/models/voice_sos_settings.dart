import 'package:flutter/foundation.dart';

/// Controls how strict phrase matching is to balance responsiveness vs
/// avoiding accidental triggers from similar words or background chatter.
enum DetectionSensitivity {
  /// Exact whole-word/phrase match only. Lowest false-alert rate.
  strict,

  /// Exact match plus minor speech-to-text typo tolerance on longer words.
  balanced,

  /// Higher tolerance for noisy environments or slightly misrecognized speech.
  sensitive,
}

extension DetectionSensitivityX on DetectionSensitivity {
  String get label {
    switch (this) {
      case DetectionSensitivity.strict:
        return 'Strict';
      case DetectionSensitivity.balanced:
        return 'Balanced';
      case DetectionSensitivity.sensitive:
        return 'Sensitive';
    }
  }

  String get description {
    switch (this) {
      case DetectionSensitivity.strict:
        return 'Exact phrase match only. Best for preventing false alerts.';
      case DetectionSensitivity.balanced:
        return 'Allows minor recognition variations on longer words.';
      case DetectionSensitivity.sensitive:
        return 'More responsive in noisy spaces; slightly higher false-alert risk.';
    }
  }

  static DetectionSensitivity fromName(String? value) {
    for (final item in DetectionSensitivity.values) {
      if (item.name == value) {
        return item;
      }
    }
    return DetectionSensitivity.strict;
  }
}

/// Persistent settings for the Voice SOS module.
///
/// NOTE: [isEnabled] defaults to `false` because listening must only start
/// after the user explicitly turns on Voice SOS and grants mic permission.
@immutable
class VoiceSosSettings {
  const VoiceSosSettings({
    this.isEnabled = false,
    this.sensitivity = DetectionSensitivity.strict,
    this.minConfidence = 0.65,
    this.cooldownSeconds = 15,
    this.requireFinalResult = false,
    this.preferOnDevice = false,
    this.localeId,
    required this.updatedAt,
  });

  /// Explicit user opt-in toggle for foreground voice monitoring.
  final bool isEnabled;

  /// Matching strictness to minimize false alerts.
  final DetectionSensitivity sensitivity;

  /// Minimum STT confidence threshold (0.0 to 1.0) when reported by the OS.
  final double minConfidence;

  /// Seconds to wait after a trigger before another voice trigger can fire.
  final int cooldownSeconds;

  /// When true, ignores intermediate partial speech results and evaluates
  /// only finalized utterances (slower by ~1s, fewer false alerts).
  final bool requireFinalResult;

  /// Requests on-device offline recognition when supported by the phone.
  final bool preferOnDevice;

  /// Optional BCP-47 locale ID (e.g. `en_US`, `en_IN`). Null uses system default.
  final String? localeId;

  final DateTime updatedAt;

  factory VoiceSosSettings.defaults() {
    return VoiceSosSettings(
      isEnabled: false,
      sensitivity: DetectionSensitivity.strict,
      minConfidence: 0.65,
      cooldownSeconds: 15,
      requireFinalResult: false,
      preferOnDevice: false,
      localeId: null,
      updatedAt: DateTime.now(),
    );
  }

  VoiceSosSettings copyWith({
    bool? isEnabled,
    DetectionSensitivity? sensitivity,
    double? minConfidence,
    int? cooldownSeconds,
    bool? requireFinalResult,
    bool? preferOnDevice,
    String? localeId,
    bool clearLocaleId = false,
    DateTime? updatedAt,
  }) {
    return VoiceSosSettings(
      isEnabled: isEnabled ?? this.isEnabled,
      sensitivity: sensitivity ?? this.sensitivity,
      minConfidence: (minConfidence ?? this.minConfidence).clamp(0.0, 0.95),
      cooldownSeconds: (cooldownSeconds ?? this.cooldownSeconds).clamp(5, 60),
      requireFinalResult: requireFinalResult ?? this.requireFinalResult,
      preferOnDevice: preferOnDevice ?? this.preferOnDevice,
      localeId: clearLocaleId ? null : (localeId ?? this.localeId),
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'isEnabled': isEnabled,
      'sensitivity': sensitivity.name,
      'minConfidence': minConfidence,
      'cooldownSeconds': cooldownSeconds,
      'requireFinalResult': requireFinalResult,
      'preferOnDevice': preferOnDevice,
      'localeId': localeId,
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory VoiceSosSettings.fromJson(Map<String, dynamic> json) {
    final rawConfidence = (json['minConfidence'] as num?)?.toDouble() ?? 0.65;
    final rawCooldown = (json['cooldownSeconds'] as num?)?.toInt() ?? 15;
    return VoiceSosSettings(
      isEnabled: (json['isEnabled'] as bool?) ?? false,
      sensitivity: DetectionSensitivityX.fromName(json['sensitivity'] as String?),
      minConfidence: rawConfidence.clamp(0.0, 0.95),
      cooldownSeconds: rawCooldown.clamp(5, 60),
      requireFinalResult: (json['requireFinalResult'] as bool?) ?? false,
      preferOnDevice: (json['preferOnDevice'] as bool?) ?? false,
      localeId: json['localeId'] as String?,
      updatedAt: json['updatedAt'] is String
          ? (DateTime.tryParse(json['updatedAt'] as String) ?? DateTime.now())
          : DateTime.now(),
    );
  }
}
