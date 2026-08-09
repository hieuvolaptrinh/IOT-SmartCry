import 'package:flutter/foundation.dart';

import '../config/app_config.dart';
import '../models/wifi_credentials.dart';
import 'device_viewmodel.dart';

class WifiConfigViewModel extends ChangeNotifier {
  WifiConfigViewModel(this._deviceViewModel) {
    _deviceViewModel.addListener(_onDeviceChanged);
  }

  final DeviceViewModel _deviceViewModel;
  String _ssid = '';
  String _password = '';
  bool _showPassword = false;
  ProvisioningState _state = ProvisioningState.idle;
  String? _validationMessage;
  String? _resultMessage;
  String? _assignedIp;

  String get ssid => _ssid;
  String get password => _password;
  bool get showPassword => _showPassword;
  ProvisioningState get state => _state;
  String? get validationMessage => _validationMessage;
  String? get resultMessage => _resultMessage;
  String? get assignedIp => _assignedIp;
  bool get isSending => _state == ProvisioningState.sending;
  bool get isSuccess => _state == ProvisioningState.success;
  bool get canSubmit => _deviceViewModel.isConnected && !isSending;

  void updateSsid(String value) {
    _ssid = value;
    if (_validationMessage != null) _validationMessage = null;
    if (_state != ProvisioningState.sending) _resetResult();
    notifyListeners();
  }

  void updatePassword(String value) {
    _password = value;
    if (_state != ProvisioningState.sending) _resetResult();
    notifyListeners();
  }

  void togglePasswordVisibility() {
    _showPassword = !_showPassword;
    notifyListeners();
  }

  Future<bool> submit() async {
    if (!_deviceViewModel.isConnected) {
      _validationMessage = 'Hãy kết nối ESP32 trước khi gửi cấu hình.';
      notifyListeners();
      return false;
    }
    if (_ssid.trim().isEmpty) {
      _validationMessage = 'Tên Wi-Fi không được để trống.';
      notifyListeners();
      return false;
    }
    if (isSending) return false;

    _validationMessage = null;
    _resultMessage = null;
    _assignedIp = null;
    _state = ProvisioningState.sending;
    notifyListeners();

    await Future<void>.delayed(AppConfig.mockProvisionDelay);
    if (_ssid.trim().toLowerCase() == AppConfig.mockFailureSsid) {
      _state = ProvisioningState.failure;
      _resultMessage = 'ESP32 không thể kết nối Wi-Fi mẫu. Vui lòng kiểm tra lại.';
      notifyListeners();
      return false;
    }

    _state = ProvisioningState.success;
    _assignedIp = '192.168.1.108';
    _resultMessage = 'Cấu hình mẫu đã hoàn tất.';
    notifyListeners();
    return true;
  }

  void reset() {
    _ssid = '';
    _password = '';
    _showPassword = false;
    _validationMessage = null;
    _resetResult();
    notifyListeners();
  }

  void _resetResult() {
    _state = ProvisioningState.idle;
    _resultMessage = null;
    _assignedIp = null;
  }

  void _onDeviceChanged() {
    if (!_deviceViewModel.isConnected &&
        _state != ProvisioningState.idle) {
      _resetResult();
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _deviceViewModel.removeListener(_onDeviceChanged);
    super.dispose();
  }
}
