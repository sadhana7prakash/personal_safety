import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

/// Simplified result model passed from [VoiceEngine] to the controller.
/// Decouples business logic and unit tests from the platform plugin.
@immutable
class SpeechTranscriptEvent {
  const SpeechTranscriptEvent({
    required this.words,
    required this.finalResult,
    required this.confidence,
    required this.confidenceReported,
  });

  final String words;
  final bool finalResult;
  final double confidence;
  final bool confidenceReported;
}

/// Result of checking/requesting microphone permission.
enum MicPermissionState {
  granted,
  denied,
  permanentlyDenied,
}

/// Abstract engine interface so unit tests can substitute a fake recognizer.
abstract class VoiceEngine {
  bool get isListening;
  Future<MicPermissionState> requestMicrophonePermission();
  Future<bool> openDeviceSettings();
  Future<bool> initialize({
    required void Function(String status) onStatus,
    required void Function(String errorMessage, bool permanent) onError,
  });
  Future<List<stt.LocaleName>> getAvailableLocales();
  Future<void> startListening({
    required void Function(SpeechTranscriptEvent event) onResult,
    required void Function(double level) onSoundLevel,
    required bool preferOnDevice,
    String? localeId,
  });
  Future<void> stopListening();
  Future<void> cancelListening();
}

/// Production implementation powered by Flutter's `speech_to_text` plugin
/// and `permission_handler`.
///
/// Foreground-only contract:
/// Android and iOS restrict always-on background microphone listening when an
/// app is closed. This service listens ONLY while the user has explicitly
/// enabled Voice SOS and the app is active in the foreground.
class SpeechToTextEngine implements VoiceEngine {
  SpeechToTextEngine({stt.SpeechToText? speechToText})
      : _speech = speechToText ?? stt.SpeechToText();

  final stt.SpeechToText _speech;
  bool _initialized = false;

  void Function(String status)? _onStatus;
  void Function(String errorMessage, bool permanent)? _onError;

  @override
  bool get isListening => _speech.isListening;

  @override
  Future<MicPermissionState> requestMicrophonePermission() async {
    var micStatus = await Permission.microphone.status;
    if (micStatus.isPermanentlyDenied) {
      return MicPermissionState.permanentlyDenied;
    }
    if (!micStatus.isGranted) {
      micStatus = await Permission.microphone.request();
      if (micStatus.isPermanentlyDenied) {
        return MicPermissionState.permanentlyDenied;
      }
      if (!micStatus.isGranted) {
        return MicPermissionState.denied;
      }
    }

    // iOS additionally requires explicit Speech Recognition permission.
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      var speechStatus = await Permission.speech.status;
      if (speechStatus.isPermanentlyDenied) {
        return MicPermissionState.permanentlyDenied;
      }
      if (!speechStatus.isGranted) {
        speechStatus = await Permission.speech.request();
        if (speechStatus.isPermanentlyDenied) {
          return MicPermissionState.permanentlyDenied;
        }
        if (!speechStatus.isGranted) {
          return MicPermissionState.denied;
        }
      }
    }

    return MicPermissionState.granted;
  }

  @override
  Future<bool> openDeviceSettings() {
    return openAppSettings();
  }

  @override
  Future<bool> initialize({
    required void Function(String status) onStatus,
    required void Function(String errorMessage, bool permanent) onError,
  }) async {
    _onStatus = onStatus;
    _onError = onError;

    if (_initialized) {
      return _speech.isAvailable;
    }

    try {
      final available = await _speech.initialize(
        onStatus: (status) => _onStatus?.call(status),
        onError: _handleSpeechError,
        debugLogging: kDebugMode,
      );
      _initialized = available;
      return available;
    } catch (error) {
      _onError?.call(error.toString(), true);
      return false;
    }
  }

  void _handleSpeechError(SpeechRecognitionError error) {
    _onError?.call(error.errorMsg, error.permanent);
  }

  @override
  Future<List<stt.LocaleName>> getAvailableLocales() async {
    if (!_initialized) return const [];
    try {
      return await _speech.locales();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> startListening({
    required void Function(SpeechTranscriptEvent event) onResult,
    required void Function(double level) onSoundLevel,
    required bool preferOnDevice,
    String? localeId,
  }) async {
    if (!_initialized) return;

    await _speech.listen(
      onResult: (SpeechRecognitionResult result) {
        final hasRating = result.hasConfidenceRating;
        onResult(
          SpeechTranscriptEvent(
            words: result.recognizedWords,
            finalResult: result.finalResult,
            confidence: hasRating ? result.confidence : 1.0,
            confidenceReported: hasRating && result.confidence >= 0.0,
          ),
        );
      },
      onSoundLevelChange: onSoundLevel,
      // Android/iOS OS sessions automatically end after silence; the controller
      // cleanly restarts listening while foreground Voice SOS remains enabled.
      listenOptions: stt.SpeechListenOptions(
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 5),
        localeId: localeId,
        partialResults: true,
        cancelOnError: false,
        listenMode: stt.ListenMode.confirmation,
        onDevice: preferOnDevice,
      ),
    );
  }

  @override
  Future<void> stopListening() async {
    if (!_initialized) return;
    try {
      if (_speech.isListening) {
        await _speech.stop();
      }
    } catch (_) {
      // Ignore stop errors during teardown.
    }
  }

  @override
  Future<void> cancelListening() async {
    if (!_initialized) return;
    try {
      if (_speech.isListening) {
        await _speech.cancel();
      }
    } catch (_) {
      // Ignore cancel errors during teardown.
    }
  }
}

/// Wrapper helper classifying `speech_to_text` error codes so transient
/// silence timeouts seamlessly restart instead of showing scary error banners.
class VoiceErrorClassifier {
  static bool isBenignTimeout(String errorMsg) {
    final normalized = errorMsg.toLowerCase();
    return normalized.contains('error_no_match') ||
        normalized.contains('error_speech_timeout') ||
        normalized.contains('error_client') ||
        normalized.contains('no match') ||
        normalized.contains('timeout');
  }

  static bool isPermissionError(String errorMsg) {
    final normalized = errorMsg.toLowerCase();
    return normalized.contains('permission') ||
        normalized.contains('insufficient');
  }

  static String toUserFriendlyMessage(String errorMsg) {
    final normalized = errorMsg.toLowerCase();
    if (isPermissionError(normalized)) {
      return 'Microphone or speech permission is required for Voice SOS.';
    }
    if (normalized.contains('network')) {
      return 'Network unavailable for cloud speech recognition. Try enabling On-Device mode if supported.';
    }
    if (normalized.contains('busy')) {
      return 'Speech recognizer is busy. Will retry shortly.';
    }
    if (normalized.contains('not_available') ||
        normalized.contains('unavailable')) {
      return 'Speech recognition service is unavailable on this device.';
    }
    return 'Speech listener issue: $errorMsg';
  }
}
