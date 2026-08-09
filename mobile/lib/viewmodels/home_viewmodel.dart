import 'package:flutter/foundation.dart';

import 'device_viewmodel.dart';
import 'wifi_config_viewmodel.dart';

class HomeViewModel extends ChangeNotifier {
  HomeViewModel(this._deviceViewModel, this._wifiViewModel) {
    _deviceViewModel.addListener(_forwardChange);
    _wifiViewModel.addListener(_forwardChange);
  }

  final DeviceViewModel _deviceViewModel;
  final WifiConfigViewModel _wifiViewModel;

  bool get isConnected => _deviceViewModel.isConnected;
  bool get isConfigured => _wifiViewModel.isSuccess;
  String get deviceName =>
      _deviceViewModel.connectedDevice?.name ?? 'Chưa có thiết bị';
  String? get assignedIp => _wifiViewModel.assignedIp;

  int get completedSteps {
    if (isConfigured) return 3;
    if (isConnected) return 2;
    if (_deviceViewModel.devices.isNotEmpty) return 1;
    return 0;
  }

  String get headline {
    if (isConfigured) return 'ESP32 đã sẵn sàng';
    if (isConnected) return 'Hãy cấu hình Wi-Fi';
    return 'Bắt đầu thiết lập ESP32';
  }

  String get description {
    if (isConfigured) {
      return 'Thiết bị mẫu đã nhận cấu hình và kết nối mạng thành công.';
    }
    if (isConnected) {
      return 'Kết nối BLE mẫu đang hoạt động. Tiếp tục nhập thông tin mạng.';
    }
    return 'Tìm một thiết bị ở gần để bắt đầu quy trình cấu hình.';
  }

  int get nextTabIndex => isConnected ? 2 : 1;
  String get nextActionLabel => isConnected ? 'Cấu hình Wi-Fi' : 'Tìm thiết bị';

  void _forwardChange() => notifyListeners();

  @override
  void dispose() {
    _deviceViewModel.removeListener(_forwardChange);
    _wifiViewModel.removeListener(_forwardChange);
    super.dispose();
  }
}
