class EspDevice {
  const EspDevice({
    required this.id,
    required this.name,
    this.rssi,
    this.isCompatible = true,
  });

  final String id;
  final String name;
  final int? rssi;
  final bool isCompatible;
}
