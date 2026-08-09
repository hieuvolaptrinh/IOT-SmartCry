import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/esp_device.dart';
import '../../theme/app_theme.dart';
import '../../viewmodels/device_viewmodel.dart';
import '../widgets/demo_badge.dart';
import '../widgets/device_tile.dart';
import '../widgets/section_header.dart';
import '../widgets/status_card.dart';

class DevicePage extends StatefulWidget {
  const DevicePage({super.key});

  @override
  State<DevicePage> createState() => _DevicePageState();
}

class _DevicePageState extends State<DevicePage> {
  bool _startedInitialScan = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_startedInitialScan) return;
    _startedInitialScan = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<DeviceViewModel>().scan();
    });
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<DeviceViewModel>();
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
                      'Thiết bị',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 5),
                    const Text(
                      'Tìm và kết nối với bo mạch ESP32',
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
            icon: vm.isConnected
                ? Icons.bluetooth_connected_rounded
                : Icons.bluetooth_searching_rounded,
            title: vm.isConnected
                ? vm.connectedDevice!.name
                : vm.isScanning
                ? 'Đang tìm thiết bị'
                : 'Chưa kết nối',
            description: vm.isConnected
                ? 'Kết nối BLE mẫu đang hoạt động.'
                : vm.isScanning
                ? 'Danh sách mẫu sẽ xuất hiện sau ít giây.'
                : 'Quét để tìm các thiết bị ở gần.',
            color: vm.isConnected ? AppColors.success : AppColors.primary,
            background: vm.isConnected ? AppColors.successSoft : Colors.white,
            trailing: FilledButton.icon(
              key: const ValueKey('scan_button'),
              onPressed: vm.isConnecting
                  ? null
                  : vm.isConnected
                  ? vm.disconnect
                  : vm.isScanning
                  ? vm.stopScan
                  : vm.scan,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 13),
                backgroundColor: vm.isConnected
                    ? AppColors.textPrimary
                    : AppColors.primary,
              ),
              icon: Icon(
                vm.isConnected
                    ? Icons.link_off_rounded
                    : vm.isScanning
                    ? Icons.stop_rounded
                    : Icons.refresh_rounded,
                size: 18,
              ),
              label: Text(
                vm.isConnected
                    ? 'Ngắt'
                    : vm.isScanning
                    ? 'Dừng'
                    : 'Quét',
              ),
            ),
          ),
          if (vm.errorMessage != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
              decoration: BoxDecoration(
                color: AppColors.dangerSoft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline_rounded, color: AppColors.danger),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      vm.errorMessage!,
                      style: const TextStyle(color: AppColors.danger, fontSize: 12),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Đóng',
                    onPressed: vm.clearError,
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 24),
          SectionHeader(
            title: 'Thiết bị gần đây',
            trailing: vm.isScanning
                ? const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : null,
          ),
          const SizedBox(height: 10),
          if (vm.devices.isEmpty)
            _EmptyDeviceState(scanning: vm.isScanning)
          else
            ...vm.devices.map((device) {
              final connected = vm.connectedDevice?.id == device.id;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: DeviceTile(
                  device: device,
                  connected: connected,
                  connecting: vm.state == DeviceConnectionState.connecting,
                  onConnect: device.isCompatible && !vm.isConnecting
                      ? () => vm.connect(device)
                      : null,
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _EmptyDeviceState extends StatelessWidget {
  const _EmptyDeviceState({required this.scanning});

  final bool scanning;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 42),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Icon(
            scanning ? Icons.radar_rounded : Icons.devices_other_rounded,
            size: 46,
            color: AppColors.textSecondary.withValues(alpha: 0.55),
          ),
          const SizedBox(height: 12),
          Text(
            scanning ? 'Đang tìm kiếm thiết bị' : 'Không tìm thấy thiết bị',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            scanning
                ? 'Quá trình mô phỏng chỉ mất vài giây.'
                : 'Nhấn Quét để thử lại.',
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
