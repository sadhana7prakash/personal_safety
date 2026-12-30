import 'package:flutter/material.dart';

import 'src/voice_sos/voice_sos.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PersonalSafetyVoiceApp());
}

/// Standalone runner demonstrating Member 4 (Voice SOS) integrated with a
/// preview of Member 1's dashboard, Member 2's location status, Member 3's
/// mic-handoff hook, Member 5's 5-second confirmation screen, and Member 6's
/// JSON backend payload.
class PersonalSafetyVoiceApp extends StatefulWidget {
  const PersonalSafetyVoiceApp({super.key});

  @override
  State<PersonalSafetyVoiceApp> createState() => _PersonalSafetyVoiceAppState();
}

class _PersonalSafetyVoiceAppState extends State<PersonalSafetyVoiceApp>
    with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  late final VoiceSosController _voiceController;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _voiceController = VoiceSosController(
      // Replace with FirebaseKeywordRepository(userId: uid) once Member 6
      // connects Firebase to the shared Flutter project.
      repository: LocalKeywordRepository(),
      // Replace with your live TeamIntegrationBridge connecting Members 1,2,3,5,6.
      integrationBridge: DemoTeamIntegrationBridge(),
      onSosTriggered: _openSosConfirmation,
    );
    _voiceController.initialize();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _voiceController.handleLifecycleState(state);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _voiceController.dispose();
    super.dispose();
  }

  Future<void> _openSosConfirmation(SosTriggerEvent event) async {
    final nav = _navigatorKey.currentState;
    if (nav == null) return;

    await nav.push(
      MaterialPageRoute<bool>(
        fullscreenDialog: true,
        builder: (_) => SosConfirmationScreen(
          initialEvent: event,
          onCancel: _voiceController.markSosCancelled,
          onProceed: _voiceController.activateConfirmedSos,
          onResolve: _voiceController.markSosResolved,
        ),
      ),
    );
  }

  Future<void> _triggerManualSos() async {
    await _voiceController.pauseForSos();
    final event = await _voiceController.buildManualSosEvent();
    await _openSosConfirmation(event);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      debugShowCheckedModeBanner: false,
      title: 'Personal Safety Assistant - Voice SOS',
      theme: SafetyTheme.lightTheme(),
      home: _DashboardPreviewScreen(
        controller: _voiceController,
        onManualSos: _triggerManualSos,
      ),
    );
  }
}

/// Preview dashboard matching Member 1's layout so Member 4 can show exactly
/// how the Voice SOS module plugs into the full Team 9B application.
class _DashboardPreviewScreen extends StatelessWidget {
  const _DashboardPreviewScreen({
    required this.controller,
    required this.onManualSos,
  });

  final VoiceSosController controller;
  final VoidCallback onManualSos;

  void _openVoiceSettings(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => VoiceSosSettingsScreen(controller: controller),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Personal Safety'),
            Text(
              'Team 9B • Member 4 Voice SOS Preview',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: SafetyTheme.textSecondary,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Voice SOS Settings',
            onPressed: () => _openVoiceSettings(context),
            icon: const Icon(Icons.mic_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Member 4 embedded dashboard widget
          VoiceStatusBanner(
            controller: controller,
            onTapManage: () => _openVoiceSettings(context),
          ),
          const SizedBox(height: 18),

          // Manual one-tap SOS button (Member 1 & Member 5 shared workflow)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: SafetyTheme.borderSubtle),
            ),
            child: Column(
              children: [
                GestureDetector(
                  onTap: onManualSos,
                  child: Container(
                    width: 152,
                    height: 152,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const RadialGradient(
                        colors: [
                          Color(0xFFF04438),
                          SafetyTheme.emergencyRedDark,
                        ],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: SafetyTheme.emergencyRed.withValues(alpha: 0.35),
                          blurRadius: 28,
                          spreadRadius: 4,
                        ),
                      ],
                    ),
                    child: const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'SOS',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 38,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 2,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Tap for 5s confirm',
                            style: TextStyle(
                              color: Color(0xFFFFE4E2),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Or say "Help me" while Voice SOS is enabled',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: SafetyTheme.textSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => _openVoiceSettings(context),
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  label: const Text('Configure Voice Keywords & Test'),
                  style: FilledButton.styleFrom(
                    backgroundColor: SafetyTheme.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Preview cards showing how other teammates connect
          const _IntegrationPreviewTile(
            icon: Icons.location_on_rounded,
            color: SafetyTheme.safeGreen,
            title: 'Member 2 • GPS Location Status',
            subtitle:
                'Ready to attach lat/lng, address & Google Maps link (demo: 11.016844, 76.955832)',
          ),
          const SizedBox(height: 10),
          const _IntegrationPreviewTile(
            icon: Icons.videocam_rounded,
            color: SafetyTheme.accentIndigo,
            title: 'Member 3 • Audio / Video Recording',
            subtitle:
                'Voice SOS automatically releases the mic before emergency recording starts.',
          ),
          const SizedBox(height: 10),
          const _IntegrationPreviewTile(
            icon: Icons.contacts_rounded,
            color: SafetyTheme.warningAmber,
            title: 'Member 1 • Trusted Emergency Contacts',
            subtitle: '2 demo contacts connected for SMS alert preview.',
          ),
        ],
      ),
    );
  }
}

class _IntegrationPreviewTile extends StatelessWidget {
  const _IntegrationPreviewTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: SafetyTheme.borderSubtle),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: SafetyTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12.2,
                    color: SafetyTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
