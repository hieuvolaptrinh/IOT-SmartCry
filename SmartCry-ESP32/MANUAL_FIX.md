# 🔧 MANUAL FIX - Lỗi `esp_bt.h: No such file or directory`

## ❌ Nguyên nhân:
ESP-IDF chưa enable Bluetooth trong sdkconfig

## ✅ Cách fix (3 bước):

### **Bước 1: Mở ESP-IDF Command Prompt**

**Windows:**
- Nhấn **Start Menu**
- Tìm **"ESP-IDF 5.5 CMD"** hoặc **"ESP-IDF Command Prompt"**
- Click để mở

### **Bước 2: Navigate đến project**

```bash
cd /d d:\IT\IOT-SmartCry\SmartCry-ESP32
```

### **Bước 3: Enable Bluetooth trong menuconfig**

```bash
idf.py menuconfig
```

Làm theo:
1. Dùng **mũi tên** di chuyển đến: **Component config**
2. Nhấn **Enter**
3. Tìm **Bluetooth** 
4. Nhấn **Y** để enable (xuất hiện dấu **[*]**)
5. Nhấn **S** để Save
6. Nhấn **Q** để Quit

### **Bước 4: Build lại**

```bash
idf.py fullclean
idf.py build
```

**Nếu thành công:**
```
Project build complete.
```

### **Bước 5: Flash lên ESP32**

```bash
idf.py -p COM3 flash monitor
```
(Thay COM3 bằng port của bạn - kiểm tra trong Device Manager)

---

## 🎯 Thành công khi thấy:

```
I (xxx) BLE_MGR: ==================================================
I (xxx) BLE_MGR:  ✅ BLE Advertising started!
I (xxx) BLE_MGR:  Thiết bị: SmartCry-01
I (xxx) BLE_MGR: ==================================================
```

---

## 🚨 Nếu vẫn lỗi:

### Lỗi: `idf.py: command not found`
→ Bạn chưa mở **ESP-IDF Command Prompt**
→ Mở lại từ Start Menu

### Lỗi: `Bluetooth not found in menuconfig`
→ Chạy:
```bash
idf.py fullclean
idf.py reconfigure
idf.py menuconfig
```

### Lỗi: `bt component not found`
→ ESP-IDF version quá cũ. Update:
```bash
cd C:\esp\v5.5.6\esp-idf
git pull
```

---

## 📸 Screenshot hướng dẫn menuconfig:

```
┌────────────────────────────────────────────────┐
│ ESP-IDF Configuration                          │
├────────────────────────────────────────────────┤
│                                                │
│  > Component config ────────────────────────   │  ← Vào đây
│    Build type                                  │
│    Compiler options                            │
│    ...                                         │
│                                                │
└────────────────────────────────────────────────┘
```

Sau đó:

```
┌────────────────────────────────────────────────┐
│ Component config                               │
├────────────────────────────────────────────────┤
│                                                │
│  > Bluetooth ──────────────────────────────    │  ← Vào đây
│    Wi-Fi                                       │
│    Ethernet                                    │
│    ...                                         │
│                                                │
└────────────────────────────────────────────────┘
```

Cuối cùng:

```
┌────────────────────────────────────────────────┐
│ Bluetooth                                      │
├────────────────────────────────────────────────┤
│                                                │
│  [*] Bluetooth          ← NHẤN Y ĐỂ ENABLE    │
│  (3) Bluetooth HCI task priority               │
│  [ ] Release BLE memory                        │
│                                                │
└────────────────────────────────────────────────┘
```

Nhấn **S** (Save) → Nhấn **Q** (Quit)

---

**Xong! Build lại là chạy!** 🎉
