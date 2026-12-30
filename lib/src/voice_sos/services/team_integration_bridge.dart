import 'package:flutter/foundation.dart';

import '../models/sos_trigger_event.dart';

/// Integration contract connecting Member 4 (Voice SOS) with all other
/// team modules (Members 1, 2, 3, 5, and 6).
///
/// Pass a real implementation when integrating into the combined team app,
/// or use [DemoTeamIntegrationBridge] while running Member 4 standalone.
abstract class TeamIntegrationBridge {
  // --- Member 1: User Auth & Emergency Contacts ---
  Future<String?> getCurrentUserId();
  Future<String?> getCurrentUserName();
  Future<List<EmergencyContactSummary>> getEmergencyContacts();

  // --- Member 2: GPS & Current Location ---
  Future<SosLocationSnapshot?> getCurrentLocation();

  // --- Member 3: Audio & Video Evidence Recording ---
  /// Called right AFTER Member 4 has released the microphone and the user
  /// proceeded (or 5s countdown expired) on Member 5's confirmation screen.
  Future<String?> startEmergencyRecording(SosTriggerEvent event);
  Future<void> stopEmergencyRecording(String eventId);

  // --- Member 5: Notifications & SMS Dispatch ---
  Future<void> dispatchSosNotifications(SosTriggerEvent event);

  // --- Member 6: Backend API & Database ---
  Future<void> syncSosEvent(SosTriggerEvent event);
}

/// Standalone demo implementation with illustrative sample data so Member 4
/// can run and demonstrate the full end-to-end flow without waiting on other
/// teammates' branches.
class DemoTeamIntegrationBridge implements TeamIntegrationBridge {
  @override
  Future<String?> getCurrentUserId() async => 'demo_user_001';

  @override
  Future<String?> getCurrentUserName() async => 'Ananya Krishnan (Demo)';

  @override
  Future<List<EmergencyContactSummary>> getEmergencyContacts() async {
    return const [
      EmergencyContactSummary(
        name: 'Amma (Primary)',
        phoneNumber: '+91 98765 43210',
      ),
      EmergencyContactSummary(
        name: 'Karthik (Trusted)',
        phoneNumber: '+91 91234 56789',
      ),
    ];
  }

  @override
  Future<SosLocationSnapshot?> getCurrentLocation() async {
    // Illustrative coordinates matching Member 2's example output.
    return SosLocationSnapshot(
      latitude: 11.016844,
      longitude: 76.955832,
      address: 'Race Course Road, Coimbatore (Illustrative Demo Location)',
      capturedAt: DateTime.now(),
    );
  }

  @override
  Future<String?> startEmergencyRecording(SosTriggerEvent event) async {
    debugPrint(
      '[Member 3 Mock] Started foreground video/audio capture for ${event.eventId}',
    );
    return 'https://storage.example.com/sos-evidence/${event.eventId}.mp4';
  }

  @override
  Future<void> stopEmergencyRecording(String eventId) async {
    debugPrint('[Member 3 Mock] Stopped recording for $eventId');
  }

  @override
  Future<void> dispatchSosNotifications(SosTriggerEvent event) async {
    debugPrint(
      '[Member 5 Mock] Dispatching SMS to ${event.emergencyContacts.length} contact(s):\n'
      '${event.buildEmergencyMessage()}',
    );
  }

  @override
  Future<void> syncSosEvent(SosTriggerEvent event) async {
    debugPrint(
      '[Member 6 Mock] POST /api/sos/trigger -> ${event.toBackendJson()}',
    );
  }
}
