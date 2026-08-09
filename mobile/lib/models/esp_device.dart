class EspDevice {
  const EspDevice({
    required this.id,
    required this.name,
    required this.rssi,
    this.isCompatible = true,
    this.mockConnectionFails = false,
  });

  final String id;
  final String name;
  final int rssi;
  final bool isCompatible;
  final bool mockConnectionFails;
}

enum DeviceConnectionState {
  idle,
  scanning,
  connecting,
  connected,
  error,
}
