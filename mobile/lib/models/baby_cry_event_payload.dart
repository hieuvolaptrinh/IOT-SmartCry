import 'baby_cry_reason.dart';

class BabyCryEventPayload {
  const BabyCryEventPayload({
    required this.sourceEventId,
    required this.deviceIdentifier,
    required this.isCry,
    required this.occurredAt,
    this.deviceName,
    this.reason,
    this.confidence = 0,
  });

  final String sourceEventId;
  final String deviceIdentifier;
  final String? deviceName;
  final bool isCry;
  final BabyCryReason? reason;
  final double confidence;
  final DateTime occurredAt;
}
