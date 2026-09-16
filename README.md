# Android-Linux Print Bridge 🖨️📱

> **Chia sẻ máy in tem nhiệt TSPL (AIYIN A70) từ Linux sang máy tính bảng / điện thoại Android qua mạng LAN.**  
> In trực tiếp phiếu gửi hàng Shopee từ ứng dụng Shopee / trình duyệt Android bằng **Android Print Framework** tiêu chuẩn, **không cần tài khoản Cloud, không cần cài app driver bên thứ 3**.

---

## 🎯 Tính Năng Nổi Bật

- **Tương thích Native Android**: Hoạt động trực tiếp với **Dịch vụ In Mặc định (Default Print Service)** và **Mopria Print Service** trên Android. Khi bấm in trên Shopee, hệ thống mở ngay hộp thoại in Android.
- **Tự động Cắt & Căn Chỉnh Khổ Tem Shopee (Auto-Crop & Scale)**:
  - Shopee xuất file PDF khổ A4 (`595 x 842 pt`) nhưng nội dung tem thực tế chỉ nằm ở 1/4 góc trên bên trái (`~283 x 425 pt`).
  - Pipeline tự động nhận diện tài liệu A4, cắt lấy đúng con tem, thu nhỏ về **`70%`** và căn chỉnh lề (lề trái `2.0 mm`, lề phải `4.7 mm`), vừa khít con tem nhiệt **`76 x 130 mm`**.
- **Loại bỏ hiện tượng nhả thêm 1 tờ trắng đằng sau**: Khắc phục lỗi kinh điển của CUPS khi in PDF A4 bị cắt thành 2 trang (trang sau bị trắng).
- **Triệt tiêu lỗi kẹt "Waiting..." và "Cancelling..." trên Android**:
  - Máy in nhiệt in quá nhanh (~0.4s) khiến Android Spooler bị lỡ nhịp trạng thái và treo thông báo.
  - Driver backend giữ trạng thái `processing` trong 2.5 giây (vừa khít với thời gian máy in nhả giấy) và hỗ trợ hủy tức thì (`0.01s`), giúp thanh thông báo Android tự động tắt sau khi in xong.
- **Tự động quét thấy máy in (Zero-Config mDNS / Avahi)**: Sửa lỗi máy in chập chờn / biến mất trên Android do CUPS tự chèn cờ `TLS=1.2` lỗi thời.
- **Tự thích ứng IP động (Dynamic IP Resilience cho Wi-Fi nhà trọ/DHCP)**:
  - Sử dụng hostname mDNS động (`%h.local`) thay vì gán cứng địa chỉ IP trong Avahi service.
  - Tích hợp daemon `aiyin-ip-watcher` theo dõi IP card mạng theo thời gian thực: tự động làm mới mDNS và CUPS ngay khi router cấp IP mới, giúp thiết bị di động luôn nhận diện đúng máy in mà không lo bị kẹt do đổi IP mạng nhà trọ.

---

## 🏗️ Kiến Trúc Hệ Thống (Pipeline)

```mermaid
flowchart TD
    subgraph Android["Thiết bị Android (Tablet / Phone)"]
        A[Shopee App / Web] -->|Bấm In phiếu gửi hàng| B[Android Print Framework]
        B -->|Mopria / IPP Everywhere| C[Gửi file PDF qua cổng 631]
    end

    subgraph Linux["Linux Host (Ubuntu / Debian / Raspberry Pi)"]
        C --> D[CUPS Daemon :631]
        D --> E["tspl-autocrop (Python 3 Filter)"]
        E -->|1. Cắt 1/4 góc trái A4| E1[pypdf: CropBox]
        E1 -->|2. Scale 70% trên khổ 76x130mm| E2[pypdf: Transform]
        E2 -->|3. Render 203 DPI Raster| E3[Ghostscript]
        E3 --> F["rastertotspl (C Driver Filter)"]
        F -->|Xuất lệnh BITMAP TSPL| G["tspl backend (Bash Spooler)"]
        G -->|Giữ trạng thái 2.5s chống kẹt Spooler| G1[Xử lý tín hiệu SIGTERM]
        G1 -->|Ghi burst dữ liệu| H["/dev/usb/lp0 (USB)"]
    end

    subgraph Printer["Máy In Tem Nhiệt"]
        H --> I["AIYIN A70 (TSPL / 203 DPI)"]
        I --> J[Xuất đúng 1 tem 76x130mm hoàn hảo]
    end
```

---

## 📋 Yêu Cầu Phần Cứng & Môi Trường

| Hạng mục | Yêu cầu tối thiểu | Khuyên dùng |
|---|---|---|
| **Máy in** | Máy in tem nhãn nhiệt hỗ trợ tập lệnh **TSPL / TSPL2** | **AIYIN A70** (USB `353d:1157`), HZD950-PRO, Xprinter, Munbyn |
| **Khổ giấy** | Cuộn tem nhãn nhiệt có khe hở (Gap 3mm) | **`76 x 130 mm`** (hoặc `100 x 150 mm` / `4 x 6 in`) |
| **Linux Host** | Ubuntu 20.04/22.04/24.04, Debian 11/12, Raspberry Pi OS | Ubuntu Server / Mini PC kết nối cùng Wi-Fi / Router |
| **Thiết bị in** | Mọi thiết bị Android 8.0+ kết nối cùng mạng Wi-Fi | Xiaomi Pad, Samsung Galaxy Tab, điện thoại Android |

---

## 🚀 Hướng Dẫn Cài Đặt (Chỉ 1 Bước)

Trên máy chủ Linux (đã cắm máy in qua cổng USB):

```bash
# Clone repository
git clone https://github.com/buiminhduc23011/android-linux-print-bridge.git
cd android-linux-print-bridge

# Cấp quyền và chạy script cài đặt tự động
chmod +x install.sh
sudo ./install.sh
```

Script sẽ tự động:
1. Cài đặt các thư viện hệ thống: `cups`, `cups-filters`, `avahi-daemon`, `ghostscript`, `python3-pypdf`, `gcc`.
2. Biên dịch bộ lọc nhị phân `rastertotspl`.
3. Cài đặt bộ lọc thông minh `tspl-autocrop` và backend `tspl`.
4. Cấu hình bảo mật CUPS, mở quyền hủy lệnh không cần mật khẩu cho mạng LAN.
5. Thiết lập phát sóng Bonjour/mDNS qua Avahi chuẩn Mopria 1.3 (không dính lỗi TLS).
6. Khởi động và tạo máy in mặc định `AIYIN_A70` (kèm chính sách `retry-job` chống dừng hàng đợi khi có lỗi nhỏ).
7. Thiết lập tự khởi động cùng hệ thống (`systemd`) và tự động bật lại hàng đợi khi cắm/bật máy in USB (`udev` hotplug rule).
8. Sử dụng RAM disk (`/dev/shm`) xử lý bộ đệm PDF/raster — tăng tốc in và chống lỗi tràn ổ cứng (`No space left on device`).

---

## 📱 Hướng Dẫn In Từ Android Tablet / Phone

### Bước 1: Kích hoạt dịch vụ in trên Android
1. Mở **Cài đặt (Settings)** trên thiết bị Android.
2. Vào mục **Thiết bị đã kết nối (Connected devices)** $\rightarrow$ **In ấn (Printing)** *(hoặc tìm kiếm từ khóa "In ấn" / "Printing")*.
3. Bật **Dịch vụ In Mặc định (Default Print Service)** sang **BẬT (ON)**.

### Bước 2: In đơn hàng từ Shopee
- **Cách tối ưu nhất (Dùng App Shopee)**:
  1. Mở ứng dụng **Shopee** $\rightarrow$ **Tôi** $\rightarrow$ **Shop của tôi** $\rightarrow$ **Chờ giao hàng**.
  2. Bấm vào đơn $\rightarrow$ Chọn **In phiếu gửi hàng**.
  3. Chọn máy in **`AIYIN A70`** $\rightarrow$ Bấm biểu tượng **In**.
- **Lưu ý khi dùng trình duyệt Chrome trên Android**:
  - Chrome Android mặc định không tích hợp PDF Viewer in trực tiếp nên sẽ tự động tải file `.pdf` về máy.
  - Bạn có thể mở file tải về trong thanh thông báo và bấm In, hoặc sử dụng trình duyệt **Samsung Internet** (hỗ trợ in PDF trực tiếp trên tab).

---

## 🛠️ Tùy Chỉnh Nâng Cao (Customization)

### 1. Điều chỉnh tỷ lệ Scale hoặc Căn lề
Chỉnh sửa file `/usr/lib/cups/filter/tspl-autocrop`:
```python
# Tỷ lệ scale tem (Mặc định: 0.70 tương đương 70%)
SCALE = 0.70

# Dịch chuyển lề ngang (tx tính bằng pt, 1 pt = 0.3528 mm)
# Giảm số 6.0 để dịch sang trái, tăng lên để dịch sang phải
tx = 6.0 - (8.64 * SCALE)

# Dịch chuyển lề trên (Mặc định 10 pt ~ 3.5 mm)
ty = (TARGET_H - 10.0) - (838.16 * SCALE)
```

### 2. Xem log và giám sát máy in trên Linux
```bash
# Xem trạng thái hàng đợi máy in
lpstat -o
lpstat -p AIYIN_A70

# Theo dõi trực tiếp log CUPS khi có lệnh in
sudo tail -f /var/log/cups/error_log

# In thử file PDF nội bộ từ dòng lệnh Linux
lp -d AIYIN_A70 /path/to/shipping_label.pdf
```

### 3. Gỡ cài đặt (Uninstall)
```bash
sudo ./uninstall.sh
```

---

## ❓ Câu Hỏi Thường Gặp (Troubleshooting)

### Q1: Máy tính bảng hiện thông báo "Cancelling..." rất lâu thì làm sao?
> **Xử lý**: Đây là do bộ nhớ cache của Android Spooler của các lần in thử trước đó. Hãy **Khởi động lại (Restart) máy tính bảng** 1 lần để Android làm sạch hàng đợi. Với phiên bản driver hiện tại, lỗi này đã được triệt tiêu hoàn toàn.

### Q2: Máy in trên Android vừa tìm thấy xong lại biến mất?
> **Nguyên nhân**: CUPS mặc định tự động phát sóng kèm thẻ `TLS=1.2`. Khi Android kết nối HTTPS với chứng chỉ tự ký sẽ thất bại và đánh dấu máy in offline.  
> **Giải pháp**: Script `install.sh` đã tắt cờ này bằng `BrowseLocalProtocols none` và ủy quyền mDNS cho Avahi với giao thức HTTP chuẩn.

---

## 📜 Giấy Phép (License)
Dự án được phân phối dưới giấy phép **MIT License**.
Phần driver lõi TSPL kế thừa và phát triển từ cộng đồng mã nguồn mở `tspl-cups-driver` (RunTheWall).
