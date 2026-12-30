import 'package:flutter/foundation.dart';

/// How an SOS alert was initiated.
enum SosTriggerSource {
  manualButton,
  voiceKeyword,
  guestWithoutLogin,
}

/// Lifecycle status shared with Member 5 (Notifications) and Member 6 (Backend).
enum SosAlertStatus {
  pendingConfirmation,
  active,
  cancelled,
  resolved,
}

/// Shared location snapshot provided by Member 2 (GPS module).
@immutable
class SosLocationSnapshot {
  const SosLocationSnapshot({
    required this.latitude,
    required this.longitude,
    this.address,
    this.googleMapsUrl,
    this.capturedAt,
  });

  final double latitude;
  final double longitude;
  final String? address;
  final String? googleMapsUrl;
  final DateTime? capturedAt;

  String get effectiveMapsUrl =>
      googleMapsUrl ??
      'https://maps.google.com/?q=${latitude.toStringAsFixed(6)},${longitude.toStringAsFixed(6)}';

  Map<String, dynamic> toJson() {
    return {
      'latitude': latitude,
      'longitude': longitude,
      'address': address,
      'googleMapsUrl': effectiveMapsUrl,
      'capturedAt': capturedAt?.toIso8601String(),
    };
  }
}

/// Lightweight contact descriptor provided by Member 1 (User & Contacts module).
@immutable
class EmergencyContactSummary {
  const EmergencyContactSummary({
    required this.name,
    required this.phoneNumber,
  });

  final String name;
  final String phoneNumber;

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'phoneNumber': phoneNumber,
    };
  }
}

/// Central SOS event payload emitted by Member 4 and consumed by:
/// - Member 5 (5-second confirmation screen & SMS/alert dispatch)
/// - Member 6 (FastAPI endpoint `POST /api/sos/trigger` & Firestore `sos_events`)
///
/// Enriched with data from Member 1 (user/contacts), Member 2 (GPS),
/// and later Member 3 (evidence recording link).
@immutable
class SosTriggerEvent {
  const SosTriggerEvent({
    required this.eventId,
    required this.source,
    required this.status,
    required this.triggeredAt,
    this.userId,
    this.userName,
    this.matchedKeyword,
    this.transcript,
    this.confidence,
    this.confidenceReported = false,
    this.matchMethod,
    this.location,
    this.emergencyContacts = const [],
    this.recordingUrl,
    this.notes,
  });

  final String eventId;
  final SosTriggerSource source;
  final SosAlertStatus status;
  final DateTime triggeredAt;

  // Member 1 (Authentication & Profile)
  final String? userId;
  final String? userName;
  final List<EmergencyContactSummary> emergencyContacts;

  // Member 4 (Voice detection metadata)
  final String? matchedKeyword;
  final String? transcript;
  final double? confidence;
  final bool confidenceReported;
  final String? matchMethod;

  // Member 2 (GPS location)
  final SosLocationSnapshot? location;

  // Member 3 (Audio/video evidence link, attached once recording uploads)
  final String? recordingUrl;

  final String? notes;

  SosTriggerEvent copyWith({
    SosAlertStatus? status,
    SosLocationSnapshot? location,
    List<EmergencyContactSummary>? emergencyContacts,
    String? recordingUrl,
    String? notes,
  }) {
    return SosTriggerEvent(
      eventId: eventId,
      source: source,
      status: status ?? this.status,
      triggeredAt: triggeredAt,
      userId: userId,
      userName: userName,
      matchedKeyword: matchedKeyword,
      transcript: transcript,
      confidence: confidence,
      confidenceReported: confidenceReported,
      matchMethod: matchMethod,
      location: location ?? this.location,
      emergencyContacts: emergencyContacts ?? this.emergencyContacts,
      recordingUrl: recordingUrl ?? this.recordingUrl,
      notes: notes ?? this.notes,
    );
  }

  /// Generates the human-readable SMS/notification body for Member 5.
  String buildEmergencyMessage() {
    final buffer = StringBuffer();
    buffer.writeln('EMERGENCY SOS ALERT');
    if (userName != null && userName!.trim().isNotEmpty) {
      buffer.writeln('User: $userName');
    } else {
      buffer.writeln('User: Unregistered / Guest');
    }
    buffer.writeln(
      'Trigger: ${source == SosTriggerSource.voiceKeyword ? 'Voice keyword "${matchedKeyword ?? 'Unknown'}"' : 'Manual SOS button'}',
    );
    buffer.writeln('Time: ${triggeredAt.toLocal()}');
    if (location != null) {
      if (location!.address != null && location!.address!.isNotEmpty) {
        buffer.writeln('Address: ${location!.address}');
      }
      buffer.writeln(
        'Coordinates: ${location!.latitude.toStringAsFixed(6)}, ${location!.longitude.toStringAsFixed(6)}',
      );
      buffer.writeln('Map: ${location!.effectiveMapsUrl}');
    } else {
      buffer.writeln('Location: Pending GPS acquisition');
    }
    if (recordingUrl != null && recordingUrl!.isNotEmpty) {
      buffer.writeln('Evidence Recording: $recordingUrl');
    }
    return buffer.toString().trim();
  }

  /// Serializes to the JSON contract expected by Member 6's backend API.
  Map<String, dynamic> toBackendJson() {
    return {
      'eventId': eventId,
      'userId': userId,
      'userName': userName,
      'source': source == SosTriggerSource.voiceKeyword
          ? 'voice'
          : (source == SosTriggerSource.guestWithoutLogin ? 'guest' : 'manual'),
      'status': status.name,
      'triggeredAt': triggeredAt.toUtc().toIso8601String(),
      'voiceMetadata': source == SosTriggerSource.voiceKeyword
          ? {
              'matchedKeyword': matchedKeyword,
              'transcript': transcript,
              'confidence': confidenceReported ? confidence : null,
              'matchMethod': matchMethod,
            }
          : null,
      'location': location?.toJson(),
      'emergencyContacts':
          emergencyContacts.map((contact) => contact.toJson()).toList(),
      'recordingUrl': recordingUrl,
      'notes': notes,
    };
  }
}
