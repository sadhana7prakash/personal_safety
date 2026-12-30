import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/emergency_keyword.dart';
import '../models/voice_sos_settings.dart';
import 'keyword_repository.dart';

/// Local storage implementation using SharedPreferences.
/// Works offline and requires zero Firebase setup for Member 4 development.
class LocalKeywordRepository implements KeywordRepository {
  LocalKeywordRepository({this.userScope = 'default_user'});

  /// Optional user ID from Member 1 so multiple accounts on the same phone
  /// don't share custom emergency phrases.
  final String userScope;

  String get _keywordsKey => 'voice_sos_keywords_$userScope';
  String get _settingsKey => 'voice_sos_settings_$userScope';

  @override
  Future<List<EmergencyKeyword>> loadKeywords() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keywordsKey);

    if (raw == null || raw.isEmpty) {
      // First run: always include protected "Help me" + sample custom keywords.
      final initial = <EmergencyKeyword>[
        EmergencyKeyword.defaultKeyword(),
        ...EmergencyKeyword.initialCustomKeywords(),
      ];
      await saveKeywords(initial);
      return initial;
    }

    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      final list = decoded
          .whereType<Map<String, dynamic>>()
          .map(EmergencyKeyword.fromJson)
          .where((k) => k.phrase.isNotEmpty)
          .toList();

      // Always guarantee the default "Help me" keyword exists.
      final hasDefault = list.any(
        (k) =>
            k.isDefault ||
            k.phrase.toLowerCase() ==
                EmergencyKeyword.defaultPhraseText.toLowerCase(),
      );
      if (!hasDefault) {
        list.insert(0, EmergencyKeyword.defaultKeyword());
      }
      return list;
    } catch (_) {
      return <EmergencyKeyword>[EmergencyKeyword.defaultKeyword()];
    }
  }

  @override
  Future<void> saveKeywords(List<EmergencyKeyword> keywords) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(keywords.map((k) => k.toJson()).toList());
    await prefs.setString(_keywordsKey, encoded);
  }

  @override
  Future<VoiceSosSettings> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_settingsKey);
    if (raw == null || raw.isEmpty) {
      return VoiceSosSettings.defaults();
    }
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return VoiceSosSettings.fromJson(decoded);
    } catch (_) {
      return VoiceSosSettings.defaults();
    }
  }

  @override
  Future<void> saveSettings(VoiceSosSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_settingsKey, jsonEncode(settings.toJson()));
  }
}
