import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../models/emergency_keyword.dart';
import '../models/voice_sos_settings.dart';

/// Result returned when an emergency phrase is detected in speech text.
@immutable
class PhraseMatchResult {
  const PhraseMatchResult({
    required this.keyword,
    required this.matchedSegment,
    required this.transcript,
    required this.matchMethod,
    required this.score,
    required this.confidence,
    required this.confidenceReported,
  });

  final EmergencyKeyword keyword;
  final String matchedSegment;
  final String transcript;

  /// `"exact"` for token-boundary match, `"fuzzy"` for typo-tolerant match.
  final String matchMethod;

  /// Similarity score between 0.0 and 1.0 (1.0 for exact match).
  final double score;

  /// STT engine confidence (0.0 to 1.0), or 1.0 if not reported by OS.
  final double confidence;

  /// True when the OS speech recognizer provided a genuine confidence rating.
  final bool confidenceReported;
}

/// Validation result for adding/editing custom emergency keywords.
@immutable
class KeywordValidationResult {
  const KeywordValidationResult._({
    required this.isValid,
    this.errorMessage,
    this.warningMessage,
    this.normalizedPhrase,
  });

  const KeywordValidationResult.valid({
    String? warningMessage,
    String? normalizedPhrase,
  }) : this._(
          isValid: true,
          warningMessage: warningMessage,
          normalizedPhrase: normalizedPhrase,
        );

  const KeywordValidationResult.invalid(String message)
      : this._(
          isValid: false,
          errorMessage: message,
        );

  final bool isValid;
  final String? errorMessage;
  final String? warningMessage;
  final String? normalizedPhrase;
}

/// False-alert-resistant phrase detector for Voice SOS.
///
/// Anti-false-positive safeguards:
/// 1. **Whole-token boundary matching** (e.g. `"helpful"` will NOT trigger `"help"`,
///    and `"saved"` will NOT trigger `"save me"`).
/// 2. **Normalized Unicode tokenization** (handles punctuation, extra spaces,
///    casing, and non-Latin scripts like Tamil/Hindi cleanly).
/// 3. **Configurable sensitivity** (Strict = exact phrase only; Balanced/Sensitive
///    = controlled Levenshtein tolerance on longer tokens).
/// 4. **Confidence gating** (ignores low-confidence background chatter when the
///    platform reports confidence scores).
/// 5. **Cooldown & utterance deduplication** (prevents repeated alerts from a
///    single spoken phrase or rolling partial speech updates).
class PhraseMatcher {
  PhraseMatcher({DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  DateTime? _lastTriggerAt;
  String? _lastTriggeredTranscript;
  String? _lastTriggeredKeywordId;

  /// Common filler words that cause constant accidental alerts if used alone.
  static const Set<String> _noisySingleWords = {
    'a',
    'an',
    'and',
    'at',
    'be',
    'but',
    'by',
    'for',
    'go',
    'hi',
    'hello',
    'hey',
    'i',
    'in',
    'is',
    'it',
    'me',
    'my',
    'no',
    'of',
    'ok',
    'okay',
    'on',
    'or',
    'so',
    'the',
    'to',
    'up',
    'we',
    'yes',
    'you',
  };

  /// Normalizes free-form text by lowercasing, stripping punctuation while
  /// preserving Unicode letters/digits/apostrophes, and collapsing spaces.
  static String normalize(String text) {
    final cleaned = text
        .toLowerCase()
        .replaceAll(RegExp(r"[^\p{L}\p{N}'\s]", unicode: true), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return cleaned;
  }

  /// Splits normalized text into individual word tokens.
  static List<String> tokenize(String text) {
    final normalized = normalize(text);
    if (normalized.isEmpty) return const [];
    return normalized.split(' ');
  }

  /// Validates a user-entered custom keyword before saving.
  static KeywordValidationResult validateKeywordPhrase({
    required String rawPhrase,
    required List<EmergencyKeyword> existingKeywords,
    String? excludingId,
  }) {
    final trimmed = rawPhrase.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (trimmed.isEmpty) {
      return const KeywordValidationResult.invalid(
        'Please enter an emergency phrase.',
      );
    }

    final normalized = normalize(trimmed);
    final tokens = tokenize(trimmed);

    if (normalized.isEmpty || tokens.isEmpty) {
      return const KeywordValidationResult.invalid(
        'Phrase must contain letters or words.',
      );
    }
    if (normalized.length < 3) {
      return const KeywordValidationResult.invalid(
        'Phrase must be at least 3 characters long.',
      );
    }
    if (trimmed.length > 50) {
      return const KeywordValidationResult.invalid(
        'Keep emergency phrases under 50 characters.',
      );
    }
    if (tokens.length > 6) {
      return const KeywordValidationResult.invalid(
        'Use 1 to 6 words for reliable speech detection.',
      );
    }

    if (tokens.length == 1 && _noisySingleWords.contains(tokens.first)) {
      return const KeywordValidationResult.invalid(
        'That word is too common in everyday speech and would cause false alerts.',
      );
    }

    final duplicate = existingKeywords.any(
      (k) => k.id != excludingId && normalize(k.phrase) == normalized,
    );
    if (duplicate) {
      return const KeywordValidationResult.invalid(
        'This emergency phrase is already in your list.',
      );
    }

    String? warning;
    if (tokens.length == 1) {
      warning =
          'Tip: Multi-word phrases like "Call for help" reduce accidental triggers.';
    }

    return KeywordValidationResult.valid(
      warningMessage: warning,
      normalizedPhrase: trimmed,
    );
  }

  /// Checks whether the cooldown period after the previous trigger is active.
  bool isInCooldown(Duration cooldown) {
    final last = _lastTriggerAt;
    if (last == null) return false;
    return _clock().difference(last) < cooldown;
  }

  /// Seconds remaining in the current cooldown window (0 if ready).
  int remainingCooldownSeconds(Duration cooldown) {
    final last = _lastTriggerAt;
    if (last == null) return 0;
    final elapsed = _clock().difference(last);
    final remaining = cooldown - elapsed;
    if (remaining <= Duration.zero) return 0;
    return (remaining.inMilliseconds / 1000).ceil();
  }

  /// Clears cooldown and deduplication memory (e.g. when user starts a manual test).
  void resetGuardState() {
    _lastTriggerAt = null;
    _lastTriggeredTranscript = null;
    _lastTriggeredKeywordId = null;
  }

  /// Marks a transcript/keyword pair as triggered so subsequent rolling STT
  /// updates for the same utterance do not fire duplicate SOS alerts.
  void markTriggered({
    required EmergencyKeyword keyword,
    required String transcript,
  }) {
    _lastTriggerAt = _clock();
    _lastTriggeredKeywordId = keyword.id;
    _lastTriggeredTranscript = normalize(transcript);
  }

  /// Evaluates a speech transcript against active keywords using all safeguards.
  ///
  /// Returns `null` when no safe match is found or when blocked by cooldown,
  /// confidence threshold, or duplicate-utterance suppression.
  PhraseMatchResult? evaluate({
    required String transcript,
    required List<EmergencyKeyword> keywords,
    required VoiceSosSettings settings,
    required double confidence,
    required bool confidenceReported,
    bool bypassCooldown = false,
  }) {
    final normalizedTranscript = normalize(transcript);
    final spokenTokens = tokenize(transcript);
    if (spokenTokens.isEmpty) return null;

    // 1. Confidence gate (only applies when the OS actually provides a score).
    //    Android often reports -1.0 when hasConfidenceRating == false.
    if (confidenceReported &&
        confidence >= 0.0 &&
        confidence < settings.minConfidence) {
      return null;
    }

    // 2. Cooldown guard to prevent rapid duplicate alerts.
    final cooldown = Duration(seconds: settings.cooldownSeconds);
    if (!bypassCooldown && isInCooldown(cooldown)) {
      return null;
    }

    final activeKeywords = keywords.where((k) => k.isEnabled).toList();
    if (activeKeywords.isEmpty) return null;

    // Prefer longer (more specific) phrases first so "I need help" matches
    // before a shorter word like "help".
    activeKeywords.sort(
      (a, b) => tokenize(b.phrase).length.compareTo(tokenize(a.phrase).length),
    );

    PhraseMatchResult? bestFuzzyMatch;

    for (final keyword in activeKeywords) {
      final targetTokens = tokenize(keyword.phrase);
      if (targetTokens.isEmpty || targetTokens.length > spokenTokens.length) {
        continue;
      }

      // 3. Deduplication guard: ignore identical rolling partial/final transcript
      //    for the same keyword until the phrase changes meaningfully.
      if (!bypassCooldown &&
          _lastTriggeredKeywordId == keyword.id &&
          _lastTriggeredTranscript == normalizedTranscript) {
        continue;
      }

      // 4. Sliding window exact token-boundary search (always tried first).
      final exactWindow = _findExactTokenSequence(spokenTokens, targetTokens);
      if (exactWindow != null) {
        return PhraseMatchResult(
          keyword: keyword,
          matchedSegment: exactWindow,
          transcript: transcript.trim(),
          matchMethod: 'exact',
          score: 1.0,
          confidence: confidenceReported ? confidence : 1.0,
          confidenceReported: confidenceReported,
        );
      }

      // 5. Optional typo-tolerant fuzzy match for Balanced & Sensitive modes.
      if (settings.sensitivity != DetectionSensitivity.strict) {
        final fuzzy = _findFuzzyTokenSequence(
          spokenTokens,
          targetTokens,
          settings.sensitivity,
        );
        if (fuzzy != null &&
            (bestFuzzyMatch == null || fuzzy.score > bestFuzzyMatch.score)) {
          bestFuzzyMatch = PhraseMatchResult(
            keyword: keyword,
            matchedSegment: fuzzy.segment,
            transcript: transcript.trim(),
            matchMethod: 'fuzzy',
            score: fuzzy.score,
            confidence: confidenceReported ? confidence : 1.0,
            confidenceReported: confidenceReported,
          );
        }
      }
    }

    return bestFuzzyMatch;
  }

  /// Exact whole-token sequence search. Prevents partial-word false positives
  /// such as "helpful" matching "help" or "emergency-room" partial noise.
  String? _findExactTokenSequence(
    List<String> spoken,
    List<String> target,
  ) {
    final limit = spoken.length - target.length;
    for (var i = 0; i <= limit; i++) {
      var matched = true;
      for (var j = 0; j < target.length; j++) {
        if (spoken[i + j] != target[j]) {
          matched = false;
          break;
        }
      }
      if (matched) {
        return spoken.sublist(i, i + target.length).join(' ');
      }
    }
    return null;
  }

  _FuzzyCandidate? _findFuzzyTokenSequence(
    List<String> spoken,
    List<String> target,
    DetectionSensitivity sensitivity,
  ) {
    // Only allow fuzzy tolerance when every matched token is close enough
    // and overall window similarity exceeds strict safety thresholds.
    final minWindowScore =
        sensitivity == DetectionSensitivity.balanced ? 0.84 : 0.76;
    final maxPerTokenEdits =
        sensitivity == DetectionSensitivity.balanced ? 1 : 2;

    _FuzzyCandidate? best;
    final limit = spoken.length - target.length;

    for (var i = 0; i <= limit; i++) {
      var allTokensAcceptable = true;
      var scoreSum = 0.0;

      for (var j = 0; j < target.length; j++) {
        final targetWord = target[j];
        final spokenWord = spoken[i + j];

        if (targetWord == spokenWord) {
          scoreSum += 1.0;
          continue;
        }

        // Never fuzzy-match very short words (e.g. "me", "in", "go", "save" vs "have")
        // in Balanced mode to avoid false triggers from everyday speech.
        if (targetWord.length < 4) {
          allTokensAcceptable = false;
          break;
        }

        final dist = _levenshtein(targetWord, spokenWord);
        final maxLen = math.max(targetWord.length, spokenWord.length);
        final allowedEdits = math.min(
          maxPerTokenEdits,
          targetWord.length <= 5 ? 1 : maxPerTokenEdits,
        );

        if (dist > allowedEdits) {
          allTokensAcceptable = false;
          break;
        }

        final wordSim = 1.0 - (dist / maxLen);
        if (wordSim < (sensitivity == DetectionSensitivity.balanced ? 0.75 : 0.65)) {
          allTokensAcceptable = false;
          break;
        }
        scoreSum += wordSim;
      }

      if (!allTokensAcceptable) continue;

      final windowScore = scoreSum / target.length;
      if (windowScore >= minWindowScore &&
          (best == null || windowScore > best.score)) {
        best = _FuzzyCandidate(
          segment: spoken.sublist(i, i + target.length).join(' '),
          score: windowScore,
        );
      }
    }

    return best;
  }

  /// Standard Levenshtein edit distance for controlled STT typo tolerance.
  static int _levenshtein(String a, String b) {
    if (a == b) return 0;
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;

    final prev = List<int>.generate(b.length + 1, (i) => i);
    final curr = List<int>.filled(b.length + 1, 0);

    for (var i = 0; i < a.length; i++) {
      curr[0] = i + 1;
      for (var j = 0; j < b.length; j++) {
        final cost = a[i] == b[j] ? 0 : 1;
        curr[j + 1] = math.min(
          math.min(curr[j] + 1, prev[j + 1] + 1),
          prev[j] + cost,
        );
      }
      for (var j = 0; j <= b.length; j++) {
        prev[j] = curr[j];
      }
    }
    return prev[b.length];
  }
}

class _FuzzyCandidate {
  const _FuzzyCandidate({
    required this.segment,
    required this.score,
  });

  final String segment;
  final double score;
}
