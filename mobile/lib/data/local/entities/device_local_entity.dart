class DeviceLocalEntity {
  const DeviceLocalEntity({
    required this.id,
    required this.bleIdentifier,
    required this.originalName,
    required this.customName,
    required this.ssid,
    required this.assignedIp,
    required this.isProvisioned,
    required this.lastSeenAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final String bleIdentifier;
  final String originalName;
  final String? customName;
  final String? ssid;
  final String? assignedIp;
  final bool isProvisioned;
  final DateTime? lastSeenAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  String get displayName {
    final name = customName?.trim();
    return name == null || name.isEmpty ? originalName : name;
  }
}
