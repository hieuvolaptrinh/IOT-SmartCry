class WifiCredentials {
  const WifiCredentials({required this.ssid, required this.password});

  final String ssid;
  final String password;
}

enum ProvisioningState {
  idle,
  sending,
  success,
  failure,
}
