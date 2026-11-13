# BabyCry Mobile

Ứng dụng Flutter quản lý hồ sơ trẻ, thiết bị BabyCry và lịch sử phân tích
tiếng khóc. Dữ liệu người dùng được lưu cục bộ bằng Drift/SQLite.

## Chức năng

- Trang chủ tổng hợp trạng thái thiết bị, hồ sơ và cảnh báo.
- Nhận sự kiện khóc qua BLE, lưu theo bé đang được chọn và phát âm báo.
- Quản lý nhiều hồ sơ trẻ và xem thống kê theo nguyên nhân tiếng khóc.
- Quét, kết nối và quản lý thiết bị SmartCry qua BLE.

## Kiến trúc

- `lib/data/database`: schema Drift và database cục bộ.
- `lib/data/local/entities`: các entity lưu cục bộ.
- `lib/data/repository`: API dữ liệu reactive cho từng feature.
- `lib/services`: kết nối BLE với ESP32 và thông báo cục bộ.
- `lib/viewmodels`: state độc lập cho 4 tab, sử dụng Provider.
- `lib/ui`: giao diện Material 3.

## Phát triển

```sh
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter analyze
flutter test
```
