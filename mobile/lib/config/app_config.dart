/// Cấu hình tập trung của ứng dụng.
///
/// Khi có firmware ESP32 thật, các giá trị nhận diện BLE và thời gian chờ chỉ
/// cần được cập nhật tại file này.
abstract final class AppConfig {
  static const appName = 'ESP32 Setup';
  static const appVersion = '0.1.0';
  static const deviceNamePrefix = 'ESP32-Setup';
  static const demoModeLabel = 'Chế độ giao diện mẫu';

  // UUID dự kiến cho Nordic UART Service. UI prototype chưa sử dụng BLE thật.
  static const bleServiceUuid = '6E400001-B5A3-F393-E0A9-E50E24DCCA9E';
  static const bleWriteUuid = '6E400002-B5A3-F393-E0A9-E50E24DCCA9E';
  static const bleNotifyUuid = '6E400003-B5A3-F393-E0A9-E50E24DCCA9E';

  static const mockScanDelay = Duration(milliseconds: 650);
  static const mockConnectDelay = Duration(milliseconds: 550);
  static const mockProvisionDelay = Duration(milliseconds: 900);
  static const mockFailureSsid = 'demo-fail';
}
