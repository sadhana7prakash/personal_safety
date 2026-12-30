import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import '../models/emergency_keyword.dart';
import '../models/sos_trigger_event.dart';
import '../models/voice_sos_settings.dart';
import '../models/voice_sos_state.dart';
import '../repositories/keyword_repository.dart';
import '../repositories/local_keyword_repository.dart';
import '../services/phrase_matcher.dart';
import '../services/team_integration_bridge.dart';
import '../services/voice_sos_service.dart';

/// Callback fired when a configured emergency phrase is confirmed by
/// [PhraseMatcher] and should open Member 5's 5-second SOS confirmation screen.
typedef VoiceSosTriggeredCallback = Future<void> Function(
  SosTriggerEvent event,
);

/// Central state manager for Member 4 (AI Voice-Activated SOS Detection).
///
/// Responsibilities:
/// - Manages default ("Help me") and custom emergency phrases with persistence.
/// - Handles explicit user opt-in/opt-out & OS microphone permissions.
/// - Runs a safe foreground-only listening loop with automatic session restart
///   after OS silence timeouts.
/// - Releases the microphone cleanly on app backgrounding AND before Member 3's
///   camera/audio recorder starts after SOS confirmation.
/// - Evaluates speech using [PhraseMatcher] to avoid false alerts.
/// - Emits a rich [SosTriggerEvent] ready for Member 5 and Member 6.
class VoiceSosController extends ChangeNotifier {
  VoiceSosController({
    KeywordRepository? repository,
    VoiceEngine? engine,
    PhraseMatcher? matcher,
    TeamIntegrationBridge? integrationBridge,
    this.onSosTriggered,
  })  : _repository = repository ?? LocalKeywordRepository(),
        _engine = engine ?? SpeechToTextEngine(),
        _matcher = matcher ?? PhraseMatcher(),
        _bridge = integrationBridge ?? DemoTeamIntegrationBridge();

  final KeywordRepository _repository;
  final VoiceEngine _engine;
  final PhraseMatcher _matcher;
  final TeamIntegrationBridge _bridge;

  /// Connected by the host app (or Member 5) to show the 5-second SOS screen.
  VoiceSosTriggeredCallback? onSosTriggered;

  // --- Persisted data ---
  List<EmergencyKeyword> _keywords = [EmergencyKeyword.defaultKeyword()];
  VoiceSosSettings _settings = VoiceSosSettings.defaults();

  // --- Runtime state ---
  bool _initialized = false;
  bool _isDisposed = false;
  bool _isForeground = true;
  bool _isSosFlowActive = false;
  bool _isEngineReady = false;
  int _consecutiveRestartErrors = 0;

  VoiceSosStatus _status = VoiceSosStatus.idle;
  String _liveTranscript = '';
  double _soundLevel = 0.0;
  String? _statusMessage;
  List<stt.LocaleName> _availableLocales = const [];
  final List<VoiceDetectionLogEntry> _detectionLog = [];
  Timer? _restartTimer;
  Timer? _cooldownTicker;
  int _cooldownSecondsLeft = 0;

  // Track which log entry corresponds to an active SOS event ID.
  final Map<String, String> _eventToLogId = {};

  // --- Public getters ---
  bool get isInitialized => _initialized;
  VoiceSosStatus get status => _status;
  VoiceSosSettings get settings => _settings;
  bool get isEnabled => _settings.isEnabled;
  bool get isSosFlowActive => _isSosFlowActive;
  bool get isListening => _status == VoiceSosStatus.listening;
  String get liveTranscript => _liveTranscript;
  double get soundLevel => _soundLevel;
  String? get statusMessage => _statusMessage;
  int get cooldownSecondsLeft => _cooldownSecondsLeft;
  List<stt.LocaleName> get availableLocales =>
      List.unmodifiable(_availableLocales);
  List<VoiceDetectionLogEntry> get detectionLog =>
      List.unmodifiable(_detectionLog);

  EmergencyKeyword get defaultKeyword => _keywords.firstWhere(
        (k) => k.isDefault,
        orElse: EmergencyKeyword.defaultKeyword,
      );

  List<EmergencyKeyword> get customKeywords =>
      List.unmodifiable(_keywords.where((k) => !k.isDefault).toList());

  List<EmergencyKeyword> get allKeywords => List.unmodifiable(_keywords);

  int get activeKeywordCount => _keywords.where((k) => k.isEnabled).length;

  /// Loads saved keywords & settings from local storage (or Firebase).
  /// Does NOT automatically start listening unless the user previously enabled
  /// Voice SOS explicitly AND permissions are granted.
  Future<void> initialize() async {
    if (_initialized) return;
    _keywords = await _repository.loadKeywords();
    _settings = await _repository.loadSettings();
    _initialized = true;
    _safeNotify();

    if (_settings.isEnabled && _isForeground && !_isSosFlowActive) {
      await _startListeningInternal();
    }
  }

  /// Explicitly enables or disables foreground voice detection.
  Future<void> setEnabled(bool enabled) async {
    _settings = _settings.copyWith(
      isEnabled: enabled,
      updatedAt: DateTime.now(),
    );
    await _repository.saveSettings(_settings);

    if (enabled) {
      _consecutiveRestartErrors = 0;
      _statusMessage = null;
      await _startListeningInternal();
    } else {
      await _stopListeningInternal(targetStatus: VoiceSosStatus.idle);
      _statusMessage = 'Voice SOS is turned off. Microphone is not active.';
      _safeNotify();
    }
  }

  /// Call this from your app's `WidgetsBindingObserver.didChangeAppLifecycleState`.
  /// Safely releases the microphone when backgrounded (respecting Android/iOS
  /// restrictions) and resumes when returning to foreground.
  Future<void> handleLifecycleState(AppLifecycleState state) async {
    if (state == AppLifecycleState.resumed) {
      _isForeground = true;
      if (_settings.isEnabled && !_isSosFlowActive) {
        _statusMessage = null;
        await _startListeningInternal();
      }
      return;
    }

    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _isForeground = false;
      if (_settings.isEnabled && !_isSosFlowActive) {
        await _stopListeningInternal(
          targetStatus: VoiceSosStatus.pausedForBackground,
        );
        _statusMessage =
            'Paused while app is in background due to OS microphone restrictions.';
        _safeNotify();
      }
    }
  }

  /// Temporarily pauses Voice SOS so Member 3's camera/audio recorder has
  /// exclusive access to the microphone during an active emergency.
  Future<void> pauseForSos() async {
    _isSosFlowActive = true;
    await _stopListeningInternal(targetStatus: VoiceSosStatus.pausedForSos);
    _statusMessage =
        'Voice listener paused while SOS confirmation or recording is active.';
    _safeNotify();
  }

  /// Resumes Voice SOS after an SOS confirmation is cancelled or resolved.
  Future<void> resumeAfterSos() async {
    _isSosFlowActive = false;
    if (_settings.isEnabled && _isForeground) {
      _statusMessage = null;
      await _startListeningInternal();
    } else {
      _status = VoiceSosStatus.idle;
      _statusMessage = null;
      _safeNotify();
    }
  }

  /// Opens the device's OS Settings screen when mic permission is blocked.
  Future<bool> openAppSettingsScreen() {
    return _engine.openDeviceSettings();
  }

  // ---------------------------------------------------------------------------
  // Keyword Management (CRUD)
  // ---------------------------------------------------------------------------

  /// Adds a new custom emergency phrase after validation.
  Future<KeywordValidationResult> addCustomKeyword(String rawPhrase) async {
    final validation = PhraseMatcher.validateKeywordPhrase(
      rawPhrase: rawPhrase,
      existingKeywords: _keywords,
    );
    if (!validation.isValid) {
      return validation;
    }

    final now = DateTime.now();
    final newKeyword = EmergencyKeyword(
      id: 'kw_${now.microsecondsSinceEpoch}',
      phrase: validation.normalizedPhrase!,
      isDefault: false,
      isEnabled: true,
      createdAt: now,
      updatedAt: now,
    );

    _keywords = [..._keywords, newKeyword];
    await _repository.saveKeywords(_keywords);
    _safeNotify();
    return validation;
  }

  /// Modifies an existing custom emergency phrase. Default "Help me" is protected.
  Future<KeywordValidationResult> updateCustomKeyword({
    required String id,
    required String newRawPhrase,
  }) async {
    final index = _keywords.indexWhere((k) => k.id == id);
    if (index == -1) {
      return const KeywordValidationResult.invalid('Keyword not found.');
    }
    if (_keywords[index].isDefault) {
      return const KeywordValidationResult.invalid(
        'The default "Help me" phrase cannot be modified.',
      );
    }

    final validation = PhraseMatcher.validateKeywordPhrase(
      rawPhrase: newRawPhrase,
      existingKeywords: _keywords,
      excludingId: id,
    );
    if (!validation.isValid) {
      return validation;
    }

    final updated = List<EmergencyKeyword>.from(_keywords);
    updated[index] = updated[index].copyWith(
      phrase: validation.normalizedPhrase!,
      updatedAt: DateTime.now(),
    );
    _keywords = updated;
    await _repository.saveKeywords(_keywords);
    _safeNotify();
    return validation;
  }

  /// Enables or disables a custom keyword (default "Help me" remains active).
  Future<bool> toggleKeywordEnabled(String id, bool enabled) async {
    final index = _keywords.indexWhere((k) => k.id == id);
    if (index == -1 || _keywords[index].isDefault) return false;

    final updated = List<EmergencyKeyword>.from(_keywords);
    updated[index] = updated[index].copyWith(
      isEnabled: enabled,
      updatedAt: DateTime.now(),
    );
    _keywords = updated;
    await _repository.saveKeywords(_keywords);
    _safeNotify();
    return true;
  }

  /// Deletes a custom keyword. Default "Help me" cannot be removed.
  Future<bool> deleteCustomKeyword(String id) async {
    final index = _keywords.indexWhere((k) => k.id == id);
    if (index == -1 || _keywords[index].isDefault) return false;

    _keywords = _keywords.where((k) => k.id != id).toList();
    await _repository.saveKeywords(_keywords);
    _safeNotify();
    return true;
  }

  // ---------------------------------------------------------------------------
  // False-Alert Protection Settings
  // ---------------------------------------------------------------------------

  Future<void> updateSensitivity(DetectionSensitivity sensitivity) async {
    _settings = _settings.copyWith(
      sensitivity: sensitivity,
      updatedAt: DateTime.now(),
    );
    await _repository.saveSettings(_settings);
    _safeNotify();
  }

  Future<void> updateMinConfidence(double minConfidence) async {
    _settings = _settings.copyWith(
      minConfidence: minConfidence,
      updatedAt: DateTime.now(),
    );
    await _repository.saveSettings(_settings);
    _safeNotify();
  }

  Future<void> updateCooldownSeconds(int seconds) async {
    _settings = _settings.copyWith(
      cooldownSeconds: seconds,
      updatedAt: DateTime.now(),
    );
    await _repository.saveSettings(_settings);
    _safeNotify();
  }

  Future<void> updateRequireFinalResult(bool requireFinal) async {
    _settings = _settings.copyWith(
      requireFinalResult: requireFinal,
      updatedAt: DateTime.now(),
    );
    await _repository.saveSettings(_settings);
    _safeNotify();
  }

  Future<void> updatePreferOnDevice(bool preferOnDevice) async {
    _settings = _settings.copyWith(
      preferOnDevice: preferOnDevice,
      updatedAt: DateTime.now(),
    );
    await _repository.saveSettings(_settings);
    _safeNotify();
    if (_settings.isEnabled && _isForeground && !_isSosFlowActive) {
      await _restartListeningSession();
    }
  }

  Future<void> updateLocaleId(String? localeId) async {
    _settings = _settings.copyWith(
      localeId: localeId,
      clearLocaleId: localeId == null,
      updatedAt: DateTime.now(),
    );
    await _repository.saveSettings(_settings);
    _safeNotify();
    if (_settings.isEnabled && _isForeground && !_isSosFlowActive) {
      await _restartListeningSession();
    }
  }

  // ---------------------------------------------------------------------------
  // Testing / Simulation (Useful on emulators without a microphone)
  // ---------------------------------------------------------------------------

  /// Evaluates a typed transcript through the exact same [PhraseMatcher]
  /// pipeline as live speech. Optionally triggers Member 5's confirmation flow.
  Future<PhraseMatchResult?> simulateUtterance(
    String transcript, {
    bool triggerSosIfMatched = true,
    double confidence = 0.95,
  }) async {
    _liveTranscript = transcript;
    _safeNotify();

    final match = _matcher.evaluate(
      transcript: transcript,
      keywords: _keywords,
      settings: _settings,
      confidence: confidence,
      confidenceReported: true,
      bypassCooldown: false,
    );

    if (match != null && triggerSosIfMatched) {
      await _handlePhraseMatched(
        PhraseMatchResult(
          keyword: match.keyword,
          matchedSegment: match.matchedSegment,
          transcript: match.transcript,
          matchMethod: 'simulated',
          score: match.score,
          confidence: match.confidence,
          confidenceReported: match.confidenceReported,
        ),
      );
    }
    return match;
  }

  /// Clears cooldown timer so testers can re-run simulations immediately.
  void resetCooldown() {
    _matcher.resetGuardState();
    _cooldownTicker?.cancel();
    _cooldownSecondsLeft = 0;
    _safeNotify();
  }

  void clearDetectionLog() {
    _detectionLog.clear();
    _eventToLogId.clear();
    _safeNotify();
  }

  // ---------------------------------------------------------------------------
  // Member 5 Confirmation Outcome Callbacks
  // ---------------------------------------------------------------------------

  /// Builds a manual SOS event (for Member 1's dashboard SOS button) so both
  /// manual and voice alerts share Member 5's exact same confirmation flow.
  Future<SosTriggerEvent> buildManualSosEvent({
    bool isGuestWithoutLogin = false,
  }) async {
    final userId =
        isGuestWithoutLogin ? null : await _bridge.getCurrentUserId();
    final userName =
        isGuestWithoutLogin ? null : await _bridge.getCurrentUserName();
    final contacts = isGuestWithoutLogin
        ? const <EmergencyContactSummary>[]
        : await _bridge.getEmergencyContacts();
    final location = await _bridge.getCurrentLocation();

    return SosTriggerEvent(
      eventId: 'sos_${DateTime.now().millisecondsSinceEpoch}',
      source: isGuestWithoutLogin
          ? SosTriggerSource.guestWithoutLogin
          : SosTriggerSource.manualButton,
      status: SosAlertStatus.pendingConfirmation,
      triggeredAt: DateTime.now(),
      userId: userId,
      userName: userName,
      emergencyContacts: contacts,
      location: location,
    );
  }

  Future<void> markSosCancelled(SosTriggerEvent event) async {
    final logId = _eventToLogId[event.eventId];
    if (logId != null) {
      _updateLogOutcome(logId, VoiceDetectionOutcome.cancelledByUser);
    }
    await _bridge.syncSosEvent(event.copyWith(status: SosAlertStatus.cancelled));
    await resumeAfterSos();
  }

  /// Called when the user taps "Proceed" or the 5-second countdown expires.
  /// Coordinates Member 3 recording start, Member 5 notifications, and Member 6 sync.
  Future<SosTriggerEvent> activateConfirmedSos(
    SosTriggerEvent event, {
    required bool autoProceeded,
  }) async {
    // Ensure STT microphone is fully released before Member 3 records audio/video.
    await pauseForSos();

    final logId = _eventToLogId[event.eventId];
    if (logId != null) {
      _updateLogOutcome(
        logId,
        autoProceeded
            ? VoiceDetectionOutcome.autoProceeded
            : VoiceDetectionOutcome.proceededByUser,
      );
    }

    var activeEvent = event.copyWith(status: SosAlertStatus.active);
    final recordingUrl = await _bridge.startEmergencyRecording(activeEvent);
    if (recordingUrl != null) {
      activeEvent = activeEvent.copyWith(recordingUrl: recordingUrl);
    }

    await _bridge.dispatchSosNotifications(activeEvent);
    await _bridge.syncSosEvent(activeEvent);
    return activeEvent;
  }

  Future<void> markSosResolved(SosTriggerEvent event) async {
    await _bridge.stopEmergencyRecording(event.eventId);
    await _bridge.syncSosEvent(event.copyWith(status: SosAlertStatus.resolved));
    await resumeAfterSos();
  }

  // ---------------------------------------------------------------------------
  // Internal speech loop
  // ---------------------------------------------------------------------------

  Future<void> _startListeningInternal() async {
    if (_isDisposed || !_settings.isEnabled || !_isForeground || _isSosFlowActive) {
      return;
    }
    if (_engine.isListening && _status == VoiceSosStatus.listening) {
      return;
    }

    _restartTimer?.cancel();
    _status = VoiceSosStatus.initializing;
    _safeNotify();

    final permission = await _engine.requestMicrophonePermission();
    if (permission == MicPermissionState.permanentlyDenied) {
      _status = VoiceSosStatus.permanentlyDenied;
      _statusMessage =
          'Microphone permission is permanently blocked. Open Settings to enable Voice SOS.';
      _safeNotify();
      return;
    }
    if (permission == MicPermissionState.denied) {
      _status = VoiceSosStatus.permissionDenied;
      _statusMessage =
          'Microphone access is needed to listen for your emergency phrases.';
      _safeNotify();
      return;
    }

    if (!_isEngineReady) {
      final ready = await _engine.initialize(
        onStatus: _onEngineStatus,
        onError: _onEngineError,
      );
      if (!ready) {
        _status = VoiceSosStatus.unavailable;
        _statusMessage =
            'Speech recognition is unavailable on this device or emulator.';
        _safeNotify();
        return;
      }
      _isEngineReady = true;
      _availableLocales = await _engine.getAvailableLocales();
    }

    try {
      await _engine.startListening(
        onResult: _onTranscriptResult,
        onSoundLevel: (level) {
          if (_isDisposed) return;
          _soundLevel = level;
          _safeNotify();
        },
        preferOnDevice: _settings.preferOnDevice,
        localeId: _settings.localeId,
      );
      _status = VoiceSosStatus.listening;
      _statusMessage = null;
      _consecutiveRestartErrors = 0;
      _safeNotify();
    } catch (error) {
      _status = VoiceSosStatus.error;
      _statusMessage = 'Could not start speech listener: $error';
      _safeNotify();
      _scheduleRestart(delay: const Duration(seconds: 2));
    }
  }

  Future<void> _restartListeningSession() async {
    await _engine.stopListening();
    _scheduleRestart(delay: const Duration(milliseconds: 300));
  }

  Future<void> _stopListeningInternal({
    required VoiceSosStatus targetStatus,
  }) async {
    _restartTimer?.cancel();
    _soundLevel = 0.0;
    await _engine.cancelListening();
    _status = targetStatus;
    _safeNotify();
  }

  void _onEngineStatus(String status) {
    if (_isDisposed) return;
    if (status == 'listening') {
      _status = VoiceSosStatus.listening;
      _safeNotify();
      return;
    }

    if (status == 'done' || status == 'notListening') {
      if (_settings.isEnabled && _isForeground && !_isSosFlowActive) {
        // OS session ended normally after silence timeout — restart cleanly.
        _scheduleRestart(delay: const Duration(milliseconds: 350));
      } else {
        _soundLevel = 0.0;
        _safeNotify();
      }
    }
  }

  void _onEngineError(String errorMsg, bool permanent) {
    if (_isDisposed) return;

    if (VoiceErrorClassifier.isPermissionError(errorMsg)) {
      _status = VoiceSosStatus.permissionDenied;
      _statusMessage = VoiceErrorClassifier.toUserFriendlyMessage(errorMsg);
      _safeNotify();
      return;
    }

    if (VoiceErrorClassifier.isBenignTimeout(errorMsg)) {
      if (_settings.isEnabled && _isForeground && !_isSosFlowActive) {
        _scheduleRestart(delay: const Duration(milliseconds: 400));
      }
      return;
    }

    _consecutiveRestartErrors++;
    _status = VoiceSosStatus.error;
    _statusMessage = VoiceErrorClassifier.toUserFriendlyMessage(errorMsg);
    _safeNotify();

    if (!permanent &&
        _settings.isEnabled &&
        _isForeground &&
        !_isSosFlowActive &&
        _consecutiveRestartErrors <= 5) {
      final backoffSeconds = _consecutiveRestartErrors.clamp(1, 5);
      _scheduleRestart(delay: Duration(seconds: backoffSeconds));
    }
  }

  void _scheduleRestart({required Duration delay}) {
    _restartTimer?.cancel();
    if (_isDisposed || !_settings.isEnabled || !_isForeground || _isSosFlowActive) {
      return;
    }
    _restartTimer = Timer(delay, () {
      if (_isDisposed || !_settings.isEnabled || !_isForeground || _isSosFlowActive) {
        return;
      }
      _startListeningInternal();
    });
  }

  Future<void> _onTranscriptResult(SpeechTranscriptEvent event) async {
    if (_isDisposed || _isSosFlowActive) return;

    _liveTranscript = event.words;
    _safeNotify();

    if (_settings.requireFinalResult && !event.finalResult) {
      return;
    }

    final match = _matcher.evaluate(
      transcript: event.words,
      keywords: _keywords,
      settings: _settings,
      confidence: event.confidence,
      confidenceReported: event.confidenceReported,
    );

    if (match != null) {
      await _handlePhraseMatched(match);
    }
  }

  Future<void> _handlePhraseMatched(PhraseMatchResult match) async {
    _matcher.markTriggered(
      keyword: match.keyword,
      transcript: match.transcript,
    );
    _startCooldownTicker();

    _status = VoiceSosStatus.triggered;
    _statusMessage = 'Detected "${match.keyword.phrase}" — opening confirmation.';
    await pauseForSos();

    final now = DateTime.now();
    final eventId = 'sos_${now.millisecondsSinceEpoch}';
    final logId = 'log_${now.microsecondsSinceEpoch}';

    _detectionLog.insert(
      0,
      VoiceDetectionLogEntry(
        id: logId,
        matchedKeyword: match.keyword.phrase,
        transcript: match.transcript,
        confidence: match.confidence,
        confidenceReported: match.confidenceReported,
        matchMethod: match.matchMethod,
        timestamp: now,
        outcome: VoiceDetectionOutcome.pendingConfirmation,
      ),
    );
    if (_detectionLog.length > 30) {
      _detectionLog.removeLast();
    }
    _eventToLogId[eventId] = logId;
    _safeNotify();

    // Enrich event with Member 1 & Member 2 data for Member 5 and Member 6.
    final userId = await _bridge.getCurrentUserId();
    final userName = await _bridge.getCurrentUserName();
    final contacts = await _bridge.getEmergencyContacts();
    final location = await _bridge.getCurrentLocation();

    final event = SosTriggerEvent(
      eventId: eventId,
      source: SosTriggerSource.voiceKeyword,
      status: SosAlertStatus.pendingConfirmation,
      triggeredAt: now,
      userId: userId,
      userName: userName,
      matchedKeyword: match.keyword.phrase,
      transcript: match.transcript,
      confidence: match.confidence,
      confidenceReported: match.confidenceReported,
      matchMethod: match.matchMethod,
      location: location,
      emergencyContacts: contacts,
    );

    if (onSosTriggered != null) {
      await onSosTriggered!(event);
    }
  }

  void _startCooldownTicker() {
    _cooldownTicker?.cancel();
    final cooldown = Duration(seconds: _settings.cooldownSeconds);
    _cooldownSecondsLeft = _matcher.remainingCooldownSeconds(cooldown);
    _safeNotify();

    _cooldownTicker = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_isDisposed) {
        timer.cancel();
        return;
      }
      final left = _matcher.remainingCooldownSeconds(cooldown);
      _cooldownSecondsLeft = left;
      if (left <= 0) {
        timer.cancel();
      }
      _safeNotify();
    });
  }

  void _updateLogOutcome(String logId, VoiceDetectionOutcome outcome) {
    final index = _detectionLog.indexWhere((e) => e.id == logId);
    if (index != -1) {
      _detectionLog[index] = _detectionLog[index].copyWith(outcome: outcome);
      _safeNotify();
    }
  }

  void _safeNotify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _restartTimer?.cancel();
    _cooldownTicker?.cancel();
    _engine.cancelListening();
    super.dispose();
  }
}
