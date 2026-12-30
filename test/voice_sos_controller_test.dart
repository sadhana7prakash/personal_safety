import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_safety/src/voice_sos/voice_sos.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

class _FakeKeywordRepository implements KeywordRepository {
  List<EmergencyKeyword> keywords = [EmergencyKeyword.defaultKeyword()];
  VoiceSosSettings settings = VoiceSosSettings.defaults();

  @override
  Future<List<EmergencyKeyword>> loadKeywords() async => List.from(keywords);

  @override
  Future<void> saveKeywords(List<EmergencyKeyword> list) async {
    keywords = List.from(list);
  }

  @override
  Future<VoiceSosSettings> loadSettings() async => settings;

  @override
  Future<void> saveSettings(VoiceSosSettings value) async {
    settings = value;
  }
}

class _FakeVoiceEngine implements VoiceEngine {
  bool listening = false;
  MicPermissionState permission = MicPermissionState.granted;
  void Function(SpeechTranscriptEvent event)? onResult;

  @override
  bool get isListening => listening;

  @override
  Future<MicPermissionState> requestMicrophonePermission() async => permission;

  @override
  Future<bool> openDeviceSettings() async => true;

  @override
  Future<bool> initialize({
    required void Function(String status) onStatus,
    required void Function(String errorMessage, bool permanent) onError,
  }) async {
    return true;
  }

  @override
  Future<List<stt.LocaleName>> getAvailableLocales() async => const [];

  @override
  Future<void> startListening({
    required void Function(SpeechTranscriptEvent event) onResult,
    required void Function(double level) onSoundLevel,
    required bool preferOnDevice,
    String? localeId,
  }) async {
    this.onResult = onResult;
    listening = true;
  }

  @override
  Future<void> stopListening() async {
    listening = false;
  }

  @override
  Future<void> cancelListening() async {
    listening = false;
  }

  void emitSpeech(String words, {bool isFinal = true, double confidence = 0.92}) {
    onResult?.call(
      SpeechTranscriptEvent(
        words: words,
        finalResult: isFinal,
        confidence: confidence,
        confidenceReported: true,
      ),
    );
  }
}

void main() {
  late _FakeKeywordRepository repo;
  late _FakeVoiceEngine engine;
  late List<SosTriggerEvent> triggeredEvents;
  late VoiceSosController controller;

  setUp(() {
    repo = _FakeKeywordRepository();
    engine = _FakeVoiceEngine();
    triggeredEvents = [];
    controller = VoiceSosController(
      repository: repo,
      engine: engine,
      integrationBridge: DemoTeamIntegrationBridge(),
      onSosTriggered: (event) async {
        triggeredEvents.add(event);
      },
    );
  });

  tearDown(() {
    controller.dispose();
  });

  test('starts disabled until user explicitly enables Voice SOS', () async {
    await controller.initialize();
    expect(controller.isEnabled, isFalse);
    expect(controller.status, VoiceSosStatus.idle);
    expect(engine.isListening, isFalse);
  });

  test('protects default "Help me" keyword from edit and delete', () async {
    await controller.initialize();
    final def = controller.defaultKeyword;
    expect(def.phrase, 'Help me');

    final deleteOk = await controller.deleteCustomKeyword(def.id);
    expect(deleteOk, isFalse);

    final editRes = await controller.updateCustomKeyword(
      id: def.id,
      newRawPhrase: 'Something else',
    );
    expect(editRes.isValid, isFalse);
    expect(controller.defaultKeyword.phrase, 'Help me');
  });

  test('supports full CRUD for custom keywords', () async {
    await controller.initialize();

    final addRes = await controller.addCustomKeyword('Call my sister');
    expect(addRes.isValid, isTrue);
    expect(controller.customKeywords.length, 1);

    final id = controller.customKeywords.first.id;
    final editRes = await controller.updateCustomKeyword(
      id: id,
      newRawPhrase: 'Call security now',
    );
    expect(editRes.isValid, isTrue);
    expect(controller.customKeywords.first.phrase, 'Call security now');

    await controller.toggleKeywordEnabled(id, false);
    expect(controller.customKeywords.first.isEnabled, isFalse);

    await controller.deleteCustomKeyword(id);
    expect(controller.customKeywords, isEmpty);
  });

  test('triggers SOS on emergency phrase, pauses mic, and resumes on cancel', () async {
    await controller.initialize();
    await controller.setEnabled(true);
    expect(controller.status, VoiceSosStatus.listening);

    engine.emitSpeech('please help me now');
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(triggeredEvents.length, 1);
    expect(triggeredEvents.first.matchedKeyword, 'Help me');
    expect(triggeredEvents.first.source, SosTriggerSource.voiceKeyword);
    expect(controller.status, VoiceSosStatus.pausedForSos);
    expect(engine.isListening, isFalse);
    expect(
      controller.detectionLog.first.outcome,
      VoiceDetectionOutcome.pendingConfirmation,
    );

    await controller.markSosCancelled(triggeredEvents.first);
    expect(
      controller.detectionLog.first.outcome,
      VoiceDetectionOutcome.cancelledByUser,
    );
    expect(controller.status, VoiceSosStatus.listening);
  });

  test('pauses in background and resumes when returning to foreground', () async {
    await controller.initialize();
    await controller.setEnabled(true);
    expect(controller.status, VoiceSosStatus.listening);

    await controller.handleLifecycleState(AppLifecycleState.paused);
    expect(controller.status, VoiceSosStatus.pausedForBackground);
    expect(engine.isListening, isFalse);

    await controller.handleLifecycleState(AppLifecycleState.resumed);
    expect(controller.status, VoiceSosStatus.listening);
    expect(engine.isListening, isTrue);
  });

  test('handles denied microphone permission gracefully', () async {
    engine.permission = MicPermissionState.denied;
    await controller.initialize();
    await controller.setEnabled(true);

    expect(controller.status, VoiceSosStatus.permissionDenied);
    expect(engine.isListening, isFalse);
  });
}
