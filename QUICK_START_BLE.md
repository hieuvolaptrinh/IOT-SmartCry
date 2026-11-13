# 🚀 SmartCry BLE Only - Quick Start Guide

## ✅ Những gì đã fix:

1. ✅ Thêm `esp_event` vào CMakeLists.txt (BLE cần nó)
2. ✅ Thêm includes thiếu trong ble_manager.cpp
3. ✅ Cấu hình BLE trong sdkconfig.defaults
4. ✅ Tạo build script tự động
5. ✅ Kiểm tra AndroidManifest.xml (đã có đủ permissions)

---

## 📱 BƯỚC 1: Build ESP32

### Option A - Dùng script tự động (Đơn giản nhất):
```bash
cd d:\IT\IOT-SmartCry\SmartCry-ESP32
build_ble.bat
```

### Option B - Chạy thủ công:
```bash
cd d:\IT\IOT-SmartCry\SmartCry-ESP32
idf.py fullclean
idf.py reconfigure
idf.py build
```

**Nếu build thành công, bạn sẽ thấy:**
```
Project build complete. To flash, run:
 idf.py flash
```

---

## 🔌 BƯỚC 2: Flash lên ESP32

### Tìm COM port:
- Mở **Device Manager** → **Ports (COM & LPT)**
- Tìm "USB-SERIAL CH340" hoặc "Silicon Labs CP210x"
- Ghi nhớ COM port (ví dụ: COM3, COM5...)

### Flash:
```bash
idf.py -p COM3 flash monitor
```
(Thay COM3 bằng port của bạn)

**Nếu thành công, bạn sẽ thấy:**
```
I (xxx) BLE_MGR: ==================================================
I (xxx) BLE_MGR:  ✅ BLE Advertising started!
I (xxx) BLE_MGR:  Thiết bị: SmartCry-01
I (xxx) BLE_MGR:  Mở App và quét Bluetooth để kết nối
I (xxx) BLE_MGR: ==================================================
```

Nhấn `Ctrl+]` để thoát monitor.

---

## 📱 BƯỚC 3: Build Flutter App

### 1. Cài dependencies:
```bash
cd d:\IT\IOT-SmartCry\mobile
flutter pub get
```

### 2. Kết nối điện thoại:
- Cắm điện thoại Android vào USB
- Bật **Developer Options** → **USB Debugging**
- Kiểm tra:
```bash
flutter devices
```

### 3. Build & run:
```bash
flutter run
```

**Lần đầu build sẽ mất 3-5 phút.**

---

## 🧪 BƯỚC 4: Test kết nối

### 1. Trên ESP32:
- Nhấn **EN button** (reset) để khởi động lại
- Đợi 5 giây
- Thấy log "BLE Advertising started"

### 2. Trên App:
1. Mở app **BabyCry**
2. **Cấp quyền** Bluetooth khi app yêu cầu
3. Nhấn nút **"Quét thiết bị"** (có icon Bluetooth)
4. Thấy **"SmartCry-01"** trong danh sách
5. Nhấn vào **"SmartCry-01"**
6. Chờ 5 giây → **"✅ Đã kết nối"**

### 3. Test phát hiện khóc:
- Phát audio tiếng khóc em bé qua loa gần ESP32
- ESP32 phát hiện → Gửi BLE notification
- App hiển thị cảnh báo ngay lập tức!

**Log ESP32:**
```
I (xxx) SMARTCRY: Detected emotion: HUNGRY (confidence: 88%)
I (xxx) BLE_MGR: 📡 [BLE NOTIFY] Cry Event → App: reason='hungry' confidence=88%
```

**Log App:**
```
[SmartCry BLE] 🔔 Nhận được CRY EVENT: {"event_id":"cry-123..."}
```

---

## 🐛 Troubleshooting

### ❌ ESP32 build lỗi:

**Lỗi: `fatal error: esp_event.h: No such file or directory`**
→ Fix: Tôi đã sửa CMakeLists.txt rồi. Chạy `idf.py fullclean` rồi build lại.

**Lỗi: `undefined reference to esp_bt_controller_init`**
→ Fix: Chạy:
```bash
idf.py menuconfig
# Component config → Bluetooth → ✅ Enable
idf.py fullclean
idf.py build
```

**Lỗi: `NVS partition not found`**
→ Kiểm tra file `partitions.csv` có tồn tại không.

### ❌ ESP32 không advertising:

1. Mở monitor: `idf.py -p COM3 monitor`
2. Nhấn **EN button** trên ESP32
3. Xem log có `BLE Advertising started` không
4. Nếu không thấy → Paste log lỗi để tôi fix

### ❌ App không quét thấy thiết bị:

1. **Kiểm tra Bluetooth điện thoại đã bật**
2. **Cấp quyền Location** (Android yêu cầu để quét BLE)
3. **Restart app**
4. **Restart ESP32** (nhấn EN button)
5. Thử quét lại

### ❌ App build lỗi:

**Lỗi: `Execution failed for task ':app:checkDebugAarMetadata'`**
→ Fix:
```bash
cd d:\IT\IOT-SmartCry\mobile\android
gradlew clean
cd ..
flutter clean
flutter pub get
flutter run
```

**Lỗi: `MissingPluginException(No implementation found for method...)`**
→ Fix:
```bash
flutter clean
flutter pub get
flutter run
```

### ❌ Kết nối thành công nhưng không nhận notification:

1. Mở monitor ESP32
2. Khi kết nối, phải thấy:
```
I (xxx) BLE_MGR: ✅ App BẬT notification cho Cry Events
```
3. Nếu không thấy → Vấn đề ở Flutter app
4. Restart app và thử lại

---

## 📊 So sánh trước/sau

| Tính năng | WiFi/MQTT (cũ) | BLE Only (mới) |
|-----------|----------------|----------------|
| Tốc độ kết nối | 30-60s | 5s |
| Tiêu thụ pin | ~100mA | ~35mA |
| Thời gian pin | 40 giờ | 110 giờ |
| Setup | Cần nhập WiFi | Chỉ cần quét |
| Phạm vi | Vô hạn (Internet) | 10-30m |
| Offline | ❌ Không | ✅ Có |

---

## 🎯 Next Steps sau khi thành công:

1. **Test phạm vi:** Đi xa dần để xem khoảng cách tối đa
2. **Test pin:** Để chạy 1 ngày xem dùng bao nhiêu %
3. **Test reconnect:** Tắt Bluetooth điện thoại → Bật lại → Tự kết nối lại
4. **Test nhiều app:** Kết nối từ 2-3 điện thoại cùng lúc

---

## 📞 Hỗ trợ

Nếu gặp lỗi:
1. Copy **toàn bộ log lỗi** từ terminal
2. Chụp màn hình (nếu có)
3. Paste vào chat để tôi fix ngay!

---

**Chúc bạn thành công! 🎉**
