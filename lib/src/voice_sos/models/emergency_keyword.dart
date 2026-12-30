import 'package:flutter/foundation.dart';

/// Represents a single emergency trigger phrase configured for Voice SOS.
///
/// Shared schema with Member 6's backend (FastAPI / Firebase Firestore):
/// collection: `users/{userId}/voice_keywords/{id}`
@immutable
class EmergencyKeyword {
  const EmergencyKeyword({
    required this.id,
    required this.phrase,
    this.isDefault = false,
    this.isEnabled = true,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Stable unique identifier (UUID or timestamp-based ID).
  final String id;

  /// Human-readable trigger phrase, e.g. "Help me" or "Save me".
  final String phrase;

  /// True for the built-in default phrase ("Help me").
  /// Default phrases cannot be deleted or edited to prevent accidental lockout.
  final bool isDefault;

  /// Whether this phrase is actively monitored when Voice SOS is enabled.
  final bool isEnabled;

  final DateTime createdAt;
  final DateTime updatedAt;

  /// The system default emergency phrase required by the project spec.
  static const String defaultPhraseId = 'default_help_me';
  static const String defaultPhraseText = 'Help me';

  /// Factory for the protected default phrase.
  factory EmergencyKeyword.defaultKeyword() {
    final now = DateTime.now();
    return EmergencyKeyword(
      id: defaultPhraseId,
      phrase: defaultPhraseText,
      isDefault: true,
      isEnabled: true,
      createdAt: now,
      updatedAt: now,
    );
  }

  /// Pre-seeded editable custom phrases matching the project specification.
  static List<EmergencyKeyword> initialCustomKeywords() {
    final now = DateTime.now();
    const samples = ['Save me', 'Emergency', 'I need help'];
    return List.generate(samples.length, (index) {
      return EmergencyKeyword(
        id: 'seed_custom_${index + 1}',
        phrase: samples[index],
        isDefault: false,
        isEnabled: true,
        createdAt: now,
        updatedAt: now,
      );
    });
  }

  EmergencyKeyword copyWith({
    String? id,
    String? phrase,
    bool? isDefault,
    bool? isEnabled,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return EmergencyKeyword(
      id: id ?? this.id,
      phrase: phrase ?? this.phrase,
      isDefault: isDefault ?? this.isDefault,
      isEnabled: isEnabled ?? this.isEnabled,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'phrase': phrase,
      'isDefault': isDefault,
      'isEnabled': isEnabled,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory EmergencyKeyword.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    return EmergencyKeyword(
      id: (json['id'] as String?) ?? 'kw_${now.microsecondsSinceEpoch}',
      phrase: (json['phrase'] as String? ?? '').trim(),
      isDefault: (json['isDefault'] as bool?) ?? false,
      isEnabled: (json['isEnabled'] as bool?) ?? true,
      createdAt: _parseDate(json['createdAt']) ?? now,
      updatedAt: _parseDate(json['updatedAt']) ?? now,
    );
  }

  static DateTime? _parseDate(dynamic value) {
    if (value is String) {
      return DateTime.tryParse(value);
    }
    if (value is int) {
      return DateTime.fromMillisecondsSinceEpoch(value);
    }
    return null;
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is EmergencyKeyword &&
            other.id == id &&
            other.phrase == phrase &&
            other.isDefault == isDefault &&
            other.isEnabled == isEnabled);
  }

  @override
  int get hashCode => Object.hash(id, phrase, isDefault, isEnabled);
}
