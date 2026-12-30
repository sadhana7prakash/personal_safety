import '../models/emergency_keyword.dart';
import '../models/voice_sos_settings.dart';
import 'keyword_repository.dart';
import 'local_keyword_repository.dart';

/// Drop-in Firebase Firestore repository template for Member 6 integration.
///
/// How to activate when Member 6 adds Firebase to the team Flutter app:
/// 1. Uncomment `firebase_core`, `cloud_firestore`, and `firebase_auth` in `pubspec.yaml`.
/// 2. Configure Firebase with `flutterfire configure`.
/// 3. Uncomment the Firestore implementation block below.
/// 4. Pass `FirebaseKeywordRepository(userId: currentUser.uid)` to `VoiceSosController`.
///
/// Firestore structure agreed with Member 6:
///   users/{userId}/voice_settings/config   -> VoiceSosSettings JSON
///   users/{userId}/voice_keywords/{kwId}   -> EmergencyKeyword JSON
///
/// Until Firebase is connected, this safely falls back to [LocalKeywordRepository]
/// so Member 4's module compiles and runs out-of-the-box without errors.
class FirebaseKeywordRepository implements KeywordRepository {
  FirebaseKeywordRepository({
    required this.userId,
    LocalKeywordRepository? localCache,
  }) : _localCache = localCache ?? LocalKeywordRepository(userScope: userId);

  final String userId;
  final LocalKeywordRepository _localCache;

  /*
  // ---- UNCOMMENT AFTER ADDING cloud_firestore ----
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _keywordsCollection =>
      _db.collection('users').doc(userId).collection('voice_keywords');

  DocumentReference<Map<String, dynamic>> get _settingsDoc => _db
      .collection('users')
      .doc(userId)
      .collection('voice_settings')
      .doc('config');
  */

  @override
  Future<List<EmergencyKeyword>> loadKeywords() async {
    /*
    try {
      final snapshot = await _keywordsCollection.orderBy('createdAt').get();
      if (snapshot.docs.isNotEmpty) {
        final remote = snapshot.docs
            .map((doc) => EmergencyKeyword.fromJson({...doc.data(), 'id': doc.id}))
            .toList();
        await _localCache.saveKeywords(remote);
        return remote;
      }
    } catch (_) {
      // Offline fallback: always let Voice SOS read locally cached phrases.
    }
    */
    return _localCache.loadKeywords();
  }

  @override
  Future<void> saveKeywords(List<EmergencyKeyword> keywords) async {
    // Always write locally first so offline emergency detection stays up to date.
    await _localCache.saveKeywords(keywords);

    /*
    try {
      final batch = _db.batch();
      final existing = await _keywordsCollection.get();
      final keepIds = keywords.map((k) => k.id).toSet();

      for (final doc in existing.docs) {
        if (!keepIds.contains(doc.id)) {
          batch.delete(doc.reference);
        }
      }
      for (final keyword in keywords) {
        batch.set(
          _keywordsCollection.doc(keyword.id),
          keyword.toJson(),
          SetOptions(merge: true),
        );
      }
      await batch.commit();
    } catch (_) {
      // Remote sync can be retried when connectivity returns.
    }
    */
  }

  @override
  Future<VoiceSosSettings> loadSettings() async {
    /*
    try {
      final doc = await _settingsDoc.get();
      final data = doc.data();
      if (data != null) {
        final remote = VoiceSosSettings.fromJson(data);
        await _localCache.saveSettings(remote);
        return remote;
      }
    } catch (_) {
      // Fall back to local preferences when offline.
    }
    */
    return _localCache.loadSettings();
  }

  @override
  Future<void> saveSettings(VoiceSosSettings settings) async {
    await _localCache.saveSettings(settings);

    /*
    try {
      await _settingsDoc.set(settings.toJson(), SetOptions(merge: true));
    } catch (_) {
      // Remote sync can be retried when connectivity returns.
    }
    */
  }
}
