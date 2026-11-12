import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/database/app_database.dart';
import '../../data/repository/device_repository.dart';
import '../../models/esp_device.dart';
import '../../theme/app_theme.dart';
import '../../viewmodels/configuration_viewmodel.dart';

class ConfigurationPage extends StatefulWidget {
  const ConfigurationPage({super.key});

  @override
  State<ConfigurationPage> createState() => _ConfigurationPageState();
}

class _ConfigurationPageState extends State<ConfigurationPage> {
  final _ssidController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _showSetup = false;
  bool _showPassword = false;

  @override
  void dispose() {
    _ssidController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _openSetup(ConfigurationViewModel vm) {
    setState(() => _showSetup = true);
    vm.clearSetup();
    vm.scan();
  }

  void _closeSetup(ConfigurationViewModel vm) {
    _ssidController.clear();
    _passwordController.clear();
    vm.clearSetup();
    setState(() => _showSetup = false);
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ConfigurationViewModel>();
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
                      'Cấu hình',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 5),
                    const Text(
                      'Kết nối BLE và thiết lập Wi-Fi tại một nơi',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              FilledButton.icon(
                key: const ValueKey('add_device'),
                onPressed: _showSetup ? null : () => _openSetup(vm),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Thêm'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          if (_showSetup) ...[
            _SetupPanel(
              vm: vm,
              ssidController: _ssidController,
              passwordController: _passwordController,
              showPassword: _showPassword,
              onTogglePassword: () =>
                  setState(() => _showPassword = !_showPassword),
              onClose: () => _closeSetup(vm),
            ),
            const SizedBox(height: 24),
          ],
          const Text(
            'Thiết bị đã lưu',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          if (vm.savedDevices.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 38),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  const Icon(
                    Icons.devices_other_rounded,
                    size: 45,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Chưa có thiết bị CrySense',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Quét BLE và cấu hình Wi-Fi để lưu thiết bị đầu tiên.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: () => _openSetup(vm),
                    icon: const Icon(Icons.bluetooth_searching_rounded),
                    label: const Text('Bắt đầu thiết lập'),
                  ),
                ],
              ),
            )
          else
            ...vm.savedDevices.map(
              (device) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _SavedDeviceCard(
                  device: device,
                  connected: vm.isDeviceConnected(device),
                  busy: vm.isConnecting,
                  onConnect: () => vm.isDeviceConnected(device)
                      ? vm.disconnect()
                      : vm.connectSaved(device),
                  onRename: () => _renameDevice(context, vm, device),
                  onForget: () => _forgetDevice(context, vm, device),
                ),
              ),
            ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.lock_outline_rounded, color: AppColors.primary, size: 20),
                SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Bảo mật thông tin mạng',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                          fontSize: 13,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'CrySense chỉ truyền mật khẩu trong lúc cấu hình và không lưu mật khẩu Wi-Fi vào ứng dụng.',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _renameDevice(
    BuildContext context,
    ConfigurationViewModel vm,
    Device device,
  ) async {
    final controller = TextEditingController(text: device.displayName);
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Đổi tên thiết bị'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Tên hiển thị'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 250));
    controller.dispose();
    if (name != null) await vm.rename(device, name);
  }

  Future<void> _forgetDevice(
    BuildContext context,
    ConfigurationViewModel vm,
    Device device,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Quên thiết bị?'),
        content: Text(
          'Gỡ ${device.displayName} khỏi ứng dụng? Lịch sử cũ vẫn được giữ lại.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Quên thiết bị'),
          ),
        ],
      ),
    );
    if (confirmed == true) await vm.forget(device);
  }
}

class _SetupPanel extends StatelessWidget {
  const _SetupPanel({
    required this.vm,
    required this.ssidController,
    required this.passwordController,
    required this.showPassword,
    required this.onTogglePassword,
    required this.onClose,
  });

  final ConfigurationViewModel vm;
  final TextEditingController ssidController;
  final TextEditingController passwordController;
  final bool showPassword;
  final VoidCallback onTogglePassword;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final step = vm.provisionedIp != null
        ? 3
        : vm.setupDevice != null
        ? 2
        : 1;
    return Container(
      key: const ValueKey('device_setup_panel'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Thiết lập CrySense mới',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                ),
              ),
              IconButton(
                onPressed: onClose,
                icon: const Icon(Icons.close_rounded),
                tooltip: 'Đóng',
              ),
            ],
          ),
          const SizedBox(height: 8),
          _StepHeader(current: step),
          const SizedBox(height: 18),
          if (step == 1) ...[
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Chọn thiết bị BLE ở gần',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                TextButton.icon(
                  key: const ValueKey('scan_devices'),
                  onPressed: vm.isScanning ? null : vm.scan,
                  icon: vm.isScanning
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded),
                  label: Text(vm.isScanning ? 'Đang quét' : 'Quét lại'),
                ),
              ],
            ),
            if (vm.discoveredDevices.isEmpty && !vm.isScanning)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: Text(
                    'Không tìm thấy thiết bị.',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                ),
              )
            else
              ...vm.discoveredDevices.map(
                (device) => _DiscoveredDeviceTile(
                  device: device,
                  busy: vm.isConnecting,
                  onConnect: () => vm.selectAndConnect(device),
                ),
              ),
          ],
          if (step == 2) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.successSoft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  const Icon(Icons.bluetooth_connected_rounded,
                      color: AppColors.success),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          vm.setupDevice!.name,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const Text(
                          'BLE đã kết nối. Tiếp tục nhập thông tin Wi-Fi.',
                          style: TextStyle(
                              color: AppColors.textSecondary, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const ValueKey('ssid_field'),
              controller: ssidController,
              enabled: !vm.isProvisioning,
              decoration: const InputDecoration(
                labelText: 'Tên Wi-Fi *',
                hintText: 'SSID',
                prefixIcon: Icon(Icons.wifi_rounded),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('password_field'),
              controller: passwordController,
              enabled: !vm.isProvisioning,
              obscureText: !showPassword,
              decoration: InputDecoration(
                labelText: 'Mật khẩu Wi-Fi',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  onPressed: onTogglePassword,
                  icon: Icon(
                    showPassword
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const ValueKey('submit_wifi'),
                onPressed: vm.isProvisioning
                    ? null
                    : () => vm.provision(
                        ssid: ssidController.text,
                        password: passwordController.text,
                      ),
                icon: vm.isProvisioning
                    ? const SizedBox(
                        width: 17,
                        height: 17,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.wifi_tethering_rounded),
                label: Text(
                  vm.isProvisioning
                      ? 'Đang chờ ESP32 xác nhận…'
                      : 'Gửi cấu hình và lưu',
                ),
              ),
            ),
          ],
          if (step == 3) ...[
            Container(
              key: const ValueKey('provision_success'),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.successSoft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  const Icon(Icons.check_circle_rounded, color: AppColors.success),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Thiết bị đã sẵn sàng',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          'Wi-Fi đã cấu hình thành công • IP ${vm.provisionedIp}',
                          style: const TextStyle(
                              color: AppColors.textSecondary, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: onClose,
                child: const Text('Hoàn tất'),
              ),
            ),
          ],
          if (vm.errorMessage != null) ...[
            const SizedBox(height: 10),
            Text(
              vm.errorMessage!,
              key: const ValueKey('configuration_error'),
              style: const TextStyle(color: AppColors.danger, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}

class _StepHeader extends StatelessWidget {
  const _StepHeader({required this.current});
  final int current;
  @override
  Widget build(BuildContext context) {
    const labels = ['BLE', 'Wi-Fi', 'Hoàn tất'];
    return Row(
      children: List.generate(labels.length, (index) {
        final step = index + 1;
        final active = step <= current;
        return Expanded(
          child: Row(
            children: [
              CircleAvatar(
                radius: 13,
                backgroundColor: active
                    ? AppColors.primary
                    : AppColors.primarySoft,
                foregroundColor: active ? Colors.white : AppColors.primary,
                child: Text(
                  '$step',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  labels[index],
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: active
                        ? AppColors.textPrimary
                        : AppColors.textSecondary,
                  ),
                ),
              ),
              if (index < labels.length - 1)
                Container(width: 10, height: 1, color: AppColors.border),
            ],
          ),
        );
      }),
    );
  }
}

class _DiscoveredDeviceTile extends StatelessWidget {
  const _DiscoveredDeviceTile({
    required this.device,
    required this.busy,
    required this.onConnect,
  });
  final EspDevice device;
  final bool busy;
  final VoidCallback onConnect;
  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: CircleAvatar(
      backgroundColor: AppColors.primarySoft,
      child: Icon(
        device.isCompatible ? Icons.bluetooth_rounded : Icons.block_rounded,
        color: device.isCompatible
            ? AppColors.primary
            : AppColors.textSecondary,
      ),
    ),
    title: Text(
      device.name,
      style: const TextStyle(fontWeight: FontWeight.w700),
    ),
    subtitle: Text('${device.id} • ${device.rssi} dBm'),
    trailing: FilledButton(
      key: ValueKey('connect_${device.id}'),
      onPressed: device.isCompatible && !busy ? onConnect : null,
      child: const Text('Kết nối'),
    ),
  );
}

class _SavedDeviceCard extends StatelessWidget {
  const _SavedDeviceCard({
    required this.device,
    required this.connected,
    required this.busy,
    required this.onConnect,
    required this.onRename,
    required this.onForget,
  });
  final Device device;
  final bool connected;
  final bool busy;
  final VoidCallback onConnect;
  final VoidCallback onRename;
  final VoidCallback onForget;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(
      color: connected ? AppColors.successSoft : Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(
        color: connected ? AppColors.success : AppColors.border,
      ),
    ),
    child: Row(
      children: [
        CircleAvatar(
          backgroundColor: connected ? Colors.white : AppColors.primarySoft,
          child: Icon(
            connected
                ? Icons.bluetooth_connected_rounded
                : Icons.memory_rounded,
            color: connected ? AppColors.success : AppColors.primary,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                device.displayName,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 3),
              Text(
                '${device.ssid ?? 'Chưa có Wi-Fi'}${device.assignedIp == null ? '' : ' • ${device.assignedIp}'}',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
        TextButton(
          onPressed: busy ? null : onConnect,
          child: Text(connected ? 'Ngắt' : 'Kết nối'),
        ),
        PopupMenuButton<String>(
          onSelected: (value) => value == 'rename' ? onRename() : onForget(),
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'rename', child: Text('Đổi tên')),
            PopupMenuItem(value: 'forget', child: Text('Quên thiết bị')),
          ],
        ),
      ],
    ),
  );
}
