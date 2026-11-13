class CryEventLocalEntity {
  const CryEventLocalEntity({
    required this.id,
    required this.sourceEventId,
    required this.deviceId,
    required this.deviceIdentifier,
    required this.deviceNameSnapshot,
    required this.childId,
    required this.reason,
    required this.confidence,
    required this.occurredAt,
    required this.isRead,
  });

  final int id;
  final String sourceEventId;
  final int? deviceId;
  final String deviceIdentifier;
  final String deviceNameSnapshot;
  final int? childId;
  final String reason;
  final double confidence;
  final DateTime occurredAt;
  final bool isRead;
}
