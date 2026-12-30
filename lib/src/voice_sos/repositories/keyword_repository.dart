import '../models/emergency_keyword.dart';
import '../models/voice_sos_settings.dart';

/// Persistence contract for Voice SOS keywords and preferences.
///
/// Member 4 starts with [LocalKeywordRepository] (SharedPreferences).
/// When Member 6 finishes Firebase Firestore integration, inject
/// [FirebaseKeywordRepository] without changing any UI or controller code.
abstract class KeywordRepository {
  Future<List<EmergencyKeyword>> loadKeywords();
  Future<void> saveKeywords(List<EmergencyKeyword> keywords);

  Future<VoiceSosSettings> loadSettings();
  Future<void> saveSettings(VoiceSosSettings settings);
}
