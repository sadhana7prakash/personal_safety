import 'package:flutter_test/flutter_test.dart';
import 'package:personal_safety/src/voice_sos/voice_sos.dart';

void main() {
  late DateTime fakeNow;
  late PhraseMatcher matcher;
  late List<EmergencyKeyword> keywords;
  late VoiceSosSettings strictSettings;

  setUp(() {
    fakeNow = DateTime(2026, 12, 30, 10, 0, 0);
    matcher = PhraseMatcher(clock: () => fakeNow);
    keywords = [
      EmergencyKeyword.defaultKeyword(),
      EmergencyKeyword(
        id: 'kw_save',
        phrase: 'Save me',
        createdAt: fakeNow,
        updatedAt: fakeNow,
      ),
      EmergencyKeyword(
        id: 'kw_emergency',
        phrase: 'Emergency',
        createdAt: fakeNow,
        updatedAt: fakeNow,
      ),
      EmergencyKeyword(
        id: 'kw_need_help',
        phrase: 'I need help',
        createdAt: fakeNow,
        updatedAt: fakeNow,
      ),
      EmergencyKeyword(
        id: 'kw_help',
        phrase: 'help',
        isEnabled: false,
        createdAt: fakeNow,
        updatedAt: fakeNow,
      ),
    ];
    strictSettings = VoiceSosSettings.defaults().copyWith(
      sensitivity: DetectionSensitivity.strict,
      minConfidence: 0.65,
      cooldownSeconds: 15,
    );
  });

  group('PhraseMatcher exact matching & false-alert prevention', () {
    test('detects default "Help me" regardless of case or punctuation', () {
      final result = matcher.evaluate(
        transcript: 'Please, HELP ME!! Someone is following me.',
        keywords: keywords,
        settings: strictSettings,
        confidence: 0.91,
        confidenceReported: true,
      );

      expect(result, isNotNull);
      expect(result!.keyword.phrase, 'Help me');
      expect(result.matchMethod, 'exact');
      expect(result.score, 1.0);
    });

    test('rejects partial-word false positives in background speech', () {
      final helpfulResult = matcher.evaluate(
        transcript: 'That tutorial was really helpful for my project',
        keywords: [
          EmergencyKeyword(
            id: 'k1',
            phrase: 'help',
            createdAt: fakeNow,
            updatedAt: fakeNow,
          ),
        ],
        settings: strictSettings,
        confidence: 0.99,
        confidenceReported: true,
      );
      expect(helpfulResult, isNull);

      final savedResult = matcher.evaluate(
        transcript: 'He saved me a seat at the cafe',
        keywords: keywords,
        settings: strictSettings,
        confidence: 0.99,
        confidenceReported: true,
      );
      expect(savedResult, isNull);
    });

    test('ignores disabled custom keywords', () {
      final result = matcher.evaluate(
        transcript: 'help',
        keywords: keywords,
        settings: strictSettings,
        confidence: 0.99,
        confidenceReported: true,
      );
      expect(result, isNull);
    });

    test('prefers longer specific phrase over shorter phrase', () {
      final localKeywords = [
        EmergencyKeyword(
          id: 'short',
          phrase: 'help',
          createdAt: fakeNow,
          updatedAt: fakeNow,
        ),
        EmergencyKeyword(
          id: 'long',
          phrase: 'I need help',
          createdAt: fakeNow,
          updatedAt: fakeNow,
        ),
      ];
      final result = matcher.evaluate(
        transcript: 'oh no I need help right now',
        keywords: localKeywords,
        settings: strictSettings,
        confidence: 0.9,
        confidenceReported: true,
      );
      expect(result, isNotNull);
      expect(result!.keyword.id, 'long');
    });

    test('rejects low-confidence background chatter when score is reported', () {
      final result = matcher.evaluate(
        transcript: 'help me',
        keywords: keywords,
        settings: strictSettings,
        confidence: 0.42,
        confidenceReported: true,
      );
      expect(result, isNull);
    });

    test('still matches when OS does not report confidence rating', () {
      final result = matcher.evaluate(
        transcript: 'help me',
        keywords: keywords,
        settings: strictSettings,
        confidence: -1.0,
        confidenceReported: false,
      );
      expect(result, isNotNull);
      expect(result!.confidenceReported, isFalse);
    });

    test('balanced mode tolerates minor STT typo while strict rejects it', () {
      final strictResult = matcher.evaluate(
        transcript: 'this is an emergncy',
        keywords: keywords,
        settings: strictSettings,
        confidence: 0.9,
        confidenceReported: true,
      );
      expect(strictResult, isNull);

      final balancedResult = matcher.evaluate(
        transcript: 'this is an emergncy',
        keywords: keywords,
        settings: strictSettings.copyWith(
          sensitivity: DetectionSensitivity.balanced,
        ),
        confidence: 0.9,
        confidenceReported: true,
      );
      expect(balancedResult, isNotNull);
      expect(balancedResult!.keyword.phrase, 'Emergency');
      expect(balancedResult.matchMethod, 'fuzzy');
    });

    test('cooldown suppresses duplicate trigger until window expires', () {
      final first = matcher.evaluate(
        transcript: 'help me',
        keywords: keywords,
        settings: strictSettings,
        confidence: 0.95,
        confidenceReported: true,
      );
      expect(first, isNotNull);
      matcher.markTriggered(keyword: first!.keyword, transcript: 'help me');

      fakeNow = fakeNow.add(const Duration(seconds: 5));
      final duringCooldown = matcher.evaluate(
        transcript: 'help me please',
        keywords: keywords,
        settings: strictSettings,
        confidence: 0.95,
        confidenceReported: true,
      );
      expect(duringCooldown, isNull);
      expect(
        matcher.remainingCooldownSeconds(const Duration(seconds: 15)),
        10,
      );

      fakeNow = fakeNow.add(const Duration(seconds: 11));
      final afterCooldown = matcher.evaluate(
        transcript: 'help me please',
        keywords: keywords,
        settings: strictSettings,
        confidence: 0.95,
        confidenceReported: true,
      );
      expect(afterCooldown, isNotNull);
    });

    test('deduplicates identical transcript even after cooldown', () {
      final first = matcher.evaluate(
        transcript: 'help me',
        keywords: keywords,
        settings: strictSettings,
        confidence: 0.95,
        confidenceReported: true,
      );
      matcher.markTriggered(keyword: first!.keyword, transcript: 'help me');

      fakeNow = fakeNow.add(const Duration(seconds: 20));
      final sameUtterance = matcher.evaluate(
        transcript: 'Help me!',
        keywords: keywords,
        settings: strictSettings,
        confidence: 0.95,
        confidenceReported: true,
      );
      expect(sameUtterance, isNull);
    });
  });

  group('Keyword validation', () {
    test('rejects empty, too short, noisy single word, and duplicate phrases', () {
      expect(
        PhraseMatcher.validateKeywordPhrase(
          rawPhrase: '   ',
          existingKeywords: keywords,
        ).isValid,
        isFalse,
      );
      expect(
        PhraseMatcher.validateKeywordPhrase(
          rawPhrase: 'hi',
          existingKeywords: keywords,
        ).isValid,
        isFalse,
      );
      expect(
        PhraseMatcher.validateKeywordPhrase(
          rawPhrase: 'okay',
          existingKeywords: keywords,
        ).isValid,
        isFalse,
      );
      expect(
        PhraseMatcher.validateKeywordPhrase(
          rawPhrase: 'help me',
          existingKeywords: keywords,
        ).isValid,
        isFalse,
      );
      expect(
        PhraseMatcher.validateKeywordPhrase(
          rawPhrase: 'Call police now',
          existingKeywords: keywords,
        ).isValid,
        isTrue,
      );
    });

    test('warns on custom single-word phrase while still allowing it', () {
      final res = PhraseMatcher.validateKeywordPhrase(
        rawPhrase: 'Danger',
        existingKeywords: keywords,
      );
      expect(res.isValid, isTrue);
      expect(res.warningMessage, isNotNull);
    });
  });
}
