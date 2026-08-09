# BabyCry Mobile

Ứng dụng Flutter quản lý hồ sơ trẻ, thiết bị BabyCry và lịch sử phân tích
tiếng khóc. Dữ liệu người dùng được lưu cục bộ bằng Drift/SQLite.

## Chức năng

- Trang chủ tổng hợp trạng thái thiết bị, hồ sơ và cảnh báo.
- Theo dõi trạng thái `cry/non-cry`, nhận thông báo và gán sự kiện cho trẻ.
- Quản lý nhiều hồ sơ trẻ và xem thống kê theo nguyên nhân tiếng khóc.
- Quản lý nhiều thiết bị; BLE và cấu hình Wi-Fi nằm trong cùng một luồng.

## Kiến trúc

- `lib/data/database`: schema Drift và database cục bộ.
- `lib/data/repository`: API dữ liệu reactive cho từng feature.
- `lib/services`: interface thiết bị, adapter mock và local notification.
- `lib/viewmodels`: state độc lập cho 4 tab, sử dụng Provider.
- `lib/ui`: giao diện Material 3.

Adapter hiện tại là mock vì firmware chưa có packet protocol ổn định. Kết nối
thật chỉ cần triển khai lại `BabyCryDeviceAdapter`; ViewModel và UI không phụ
thuộc trực tiếp vào thư viện BLE.

## Phát triển

```sh
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter analyze
flutter test
```

Mật khẩu Wi-Fi chỉ tồn tại trong bộ nhớ trong lúc provision và không được lưu
vào SQLite. Kết quả nhận diện chỉ mang tính tham khảo, không phải chẩn đoán y tế.
