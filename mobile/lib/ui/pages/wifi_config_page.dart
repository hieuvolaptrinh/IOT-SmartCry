import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/wifi_credentials.dart';
import '../../theme/app_theme.dart';
import '../../viewmodels/device_viewmodel.dart';
import '../../viewmodels/wifi_config_viewmodel.dart';
import '../widgets/connection_badge.dart';
import '../widgets/demo_badge.dart';
import '../widgets/section_header.dart';
import '../widgets/status_card.dart';

class WifiConfigPage extends StatefulWidget {
  const WifiConfigPage({super.key});

  @override
  State<WifiConfigPage> createState() => _WifiConfigPageState();
}

class _WifiConfigPageState extends State<WifiConfigPage> {
  final _ssidController = TextEditingController();
  final _passwordController = TextEditingController();

  @override
  void dispose() {
    _ssidController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _reset(WifiConfigViewModel vm) {
    _ssidController.clear();
    _passwordController.clear();
    vm.reset();
  }

  @override
  Widget build(BuildContext context) {
    final deviceVm = context.watch<DeviceViewModel>();
    final vm = context.watch<WifiConfigViewModel>();
    final theme = Theme.of(context);

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 112),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Cấu hình Wi-Fi',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 5),
                    const Text(
                      'Gửi thông tin mạng tới ESP32',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              const DemoBadge(),
            ],
          ),
          const SizedBox(height: 22),
          StatusCard(
            icon: deviceVm.isConnected
                ? Icons.bluetooth_connected_rounded
                : Icons.bluetooth_disabled_rounded,
            title: deviceVm.isConnected
                ? deviceVm.connectedDevice!.name
                : 'Chưa kết nối thiết bị',
            description: deviceVm.isConnected
                ? 'Sẵn sàng nhận cấu hình Wi-Fi mẫu.'
                : 'Mở tab Thiết bị và kết nối ESP32 trước.',
            color: deviceVm.isConnected ? AppColors.success : AppColors.textSecondary,
            background: deviceVm.isConnected ? AppColors.successSoft : Colors.white,
            trailing: ConnectionBadge(connected: deviceVm.isConnected),
          ),
          const SizedBox(height: 24),
          const SectionHeader(title: 'Thông tin mạng'),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.security_rounded, color: AppColors.primary, size: 19),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Mật khẩu chỉ tồn tại trong phiên giao diện mẫu.',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                TextField(
                  key: const ValueKey('ssid_field'),
                  controller: _ssidController,
                  enabled: deviceVm.isConnected && !vm.isSending,
                  onChanged: vm.updateSsid,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Tên Wi-Fi',
                    hintText: 'SSID',
                    prefixIcon: Icon(Icons.wifi_rounded),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey('password_field'),
                  controller: _passwordController,
                  enabled: deviceVm.isConnected && !vm.isSending,
                  onChanged: vm.updatePassword,
                  obscureText: !vm.showPassword,
                  onSubmitted: (_) => vm.canSubmit ? vm.submit() : null,
                  decoration: InputDecoration(
                    labelText: 'Mật khẩu Wi-Fi',
                    hintText: 'Có thể để trống với mạng mở',
                    prefixIcon: const Icon(Icons.lock_outline_rounded),
                    suffixIcon: IconButton(
                      key: const ValueKey('toggle_password'),
                      tooltip: vm.showPassword ? 'Ẩn mật khẩu' : 'Hiện mật khẩu',
                      onPressed: deviceVm.isConnected
                          ? vm.togglePasswordVisibility
                          : null,
                      icon: Icon(
                        vm.showPassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                    ),
                  ),
                ),
                if (vm.validationMessage != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    vm.validationMessage!,
                    key: const ValueKey('validation_message'),
                    style: const TextStyle(color: AppColors.danger, fontSize: 12),
                  ),
                ],
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    key: const ValueKey('submit_wifi'),
                    onPressed: vm.canSubmit ? vm.submit : null,
                    icon: vm.isSending
                        ? const SizedBox(
                            width: 17,
                            height: 17,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.send_rounded),
                    label: Text(vm.isSending ? 'Đang gửi cấu hình' : 'Gửi cấu hình'),
                  ),
                ),
              ],
            ),
          ),
          if (vm.state == ProvisioningState.success ||
              vm.state == ProvisioningState.failure) ...[
            const SizedBox(height: 20),
            StatusCard(
              key: const ValueKey('provision_result'),
              icon: vm.isSuccess
                  ? Icons.check_circle_rounded
                  : Icons.error_outline_rounded,
              title: vm.isSuccess ? 'Cấu hình thành công' : 'Cấu hình thất bại',
              description: vm.isSuccess
                  ? '${vm.resultMessage} IP: ${vm.assignedIp}'
                  : vm.resultMessage!,
              color: vm.isSuccess ? AppColors.success : AppColors.danger,
              background: vm.isSuccess ? AppColors.successSoft : AppColors.dangerSoft,
              child: Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => _reset(vm),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Cấu hình lại'),
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
          const Text(
            'Mẹo kiểm thử: dùng SSID “demo-fail” để xem trạng thái thất bại.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
          ),
        ],
      ),
    );
  }
}
