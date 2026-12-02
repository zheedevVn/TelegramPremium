# Reza (Regram iOS) — Zhee Dev Edition

> **Tiếng Việt (Mặc định)** · [English](README.en.md)

**Reza (Regram iOS)** là ứng dụng Telegram iOS mã nguồn mở được phát triển và tùy biến trên nền Telegram iOS (`13.5 / build 34667`), tập trung vào **quyền riêng tư tối đa**, **mở khóa tiện ích phía client**, **trợ lý AI / LLM (dịch, tóm tắt, nhận diện giọng nói)**, **tải & chụp màn hình nội dung riêng tư**, và **tối ưu giao diện**.

---

## Tổng Quan Kiến Trúc & Luồng Hoạt Động

```mermaid
flowchart TB
    User["Người dùng iOS"] --> UI["TelegramUI & GalleryUI"]
    UI --> Gate{"Bộ điều khiển Reza Pro\n(RGSimpleSettings)"}

    Gate --> Privacy["Quyền riêng tư & Bảo vệ nội dung\n• Anti-Revoke & Lịch sử sửa\n• Lưu Media & Chụp màn hình vùng riêng tư\n• Ghost Mode & Tải Story gốc"]
    Gate --> Filter["Lọc nội dung & Quảng cáo\n• ReSieve CoreML On-Device\n• Regex/Keyword Filter\n• Ẩn Story Ads & Similar Channels"]
    Gate --> AI["AI / LLM & Giọng nói\n• Dịch (OpenAI / Anthropic / Google / Apple)\n• Tóm tắt đoạn chat (LLM)\n• Speech-to-Text (Whisper / Apple)"]
    Gate --> Business["Tiện ích Telegram Client\n• Auto-Reply cục bộ (Business)\n• Saved Messages Tags & Bookmarks\n• Tự chia tin nhắn > 4096 ký tự\n• Show Off & Tùy biến từng chat"]
    Gate --> Net["Mạng & Cập nhật IPA\n• DoH (DNS over HTTPS) & IPv4/IPv6\n• DC1–DC5 Ping Diagnostics\n• Tự ký P12/PFX & TrollStore"]
```

---

## Tính Năng Nổi Bật

### 1. Quyền Riêng Tư, Lưu Media & Chụp Màn Hình Vùng Riêng Tư

```mermaid
flowchart LR
    Content["Tin nhắn / Ảnh / Video / Story\n(Secret Chat, View-Once, Cấm lưu)"] --> Check{"RGSimpleSettings"}
    Check -- "allowSavingProtectedContent" --> Save["Cho phép Lưu / Tải về\n& Chuyển tiếp cục bộ"]
    Check -- "allowProtectedScreenshots" --> Capture["Bỏ khóa setLayerDisableScreenshots\nChụp màn hình & Quay màn hình tự do"]
    Check -- "antiScreenshotNotification" --> Silent["Chặn gửi thông báo\nđã chụp màn hình"]
    Check -- "allowDownloadingStories" --> Story["Tải Story ảnh/video\nchất lượng gốc + Lưu lịch sử"]
```

- **Tải video/ảnh & chụp màn hình trong vùng riêng tư**: Mở khóa `setLayerDisableScreenshots` và `isCopyProtectionEnabled` trong Secret Chat, media xem một lần (View-Once), tin nhắn/nhóm/kênh bật chống sao chép.
- **Chống thu hồi (Anti-Revoke) & Lịch sử chỉnh sửa**: Lưu cục bộ tin nhắn bị xóa (kèm icon/text đánh dấu tùy chỉnh) và toàn bộ lịch sử sửa chữ + ảnh thay thế.
- **Ghost Mode**: Ẩn trạng thái đã xem Story, ẩn Online, ẩn Đang nhập (Typing).
- **Lọc quảng cáo & Kênh tương tự**: Tích hợp mô hình AI **ReSieve** chạy trực tiếp trên máy (CoreML), chặn Sponsored Messages, Story Ads và ẩn tab **Similar Channels** (`hideSimilarChannels`).

---

### 2. Tính Năng Độc Quyền Telegram (Client-Side) & Năng Suất

| Nhóm tính năng | Chi tiết hoạt động | Trạng thái |
| --- | --- | --- |
| **Ghim & Tài khoản** | Ghim chat local không giới hạn, không giới hạn số tài khoản đăng nhập | Đã tích hợp |
| **Saved Messages Tags** | Bookmark tin nhắn, gắn tag màu và lọc nhanh ngay trên thiết bị | Đã tích hợp |
| **Local Auto-Reply** | Giả lập *Telegram Business* (tin chào mừng & tự trả lời khi vắng mặt theo cooldown) | Mới nâng cấp |
| **Tự chia tin nhắn dài** | Tự động tách tin nhắn vượt quá 4096 ký tự thành các đoạn liền mạch | Đã tích hợp |
| **Tùy biến từng Chat** | Cấu hình riêng định dạng mặc định, Pangu spacing, màu nhấn & ghi chú hình nền cho từng hội thoại | Mới nâng cấp |
| **Show Off** | Hiển thị cục bộ huy hiệu Premium, Stars/TON, Gifts, số điện thoại & thẻ TON | Đã tích hợp |

---

### 3. Hệ Thống AI / LLM, Dịch Thuật & Giọng Nói

```mermaid
sequenceDiagram
    participant U as Người dùng
    participant C as Chat / WebView
    participant E as Engine Dịch / LLM / STT
    U->>C: Nhấn Dịch / Tóm tắt / Chuyển giọng nói
    C->>E: Gửi văn bản hoặc audio M4A (<= 25 MB)
    alt Dịch thuật
        E-->>C: Telegram / Apple / Google / Yandex / TranSmart / LLM
    else Tóm tắt đoạn chat
        E-->>C: OpenAI Chat Completions / Anthropic Messages
    else Speech-to-Text
        E-->>C: Whisper-compatible API / Apple / Telegram
    end
    C-->>U: Hiển thị kết quả trực tiếp trong tin nhắn
```

---

### 4. Mạng, Chẩn Đoán & Cập Nhật IPA

- **Kiểm tra DC1–DC5**: Đo độ trễ min/avg, jitter, route kết nối hiện tại (Miami, Amsterdam, Singapore).
- **DNS over HTTPS (DoH) & Chính sách IP**: Hỗ trợ Google/Cloudflare DoH, Custom DoH, ép IPv4/IPv6.
- **Cập nhật trong app**: Kiểm tra bản phát hành GitHub Releases, kiểm tra SHA-256, hỗ trợ cài qua **TrollStore** hoặc tự ký bằng **P12/PFX** trên thiết bị kèm Live Activity.

---

## Quy Trình Build (macOS + Xcode + Bazel)

```mermaid
flowchart LR
    A["1. Clone Repo\ngit clone --recursive"] --> B["2. Áp dụng Patch\nrules_apple-local.patch"]
    B --> C["3. Tạo Config\nbuild-input/reza-development.json"]
    C --> D["4. Build IPA\npython3 build-system/Make/Make.py build"]
    D --> E["5. Output\nbazel-bin/Telegram/Reza.ipa"]
```

Yêu cầu môi trường theo [versions.json](versions.json): **macOS 27**, **Xcode 27.1**, **Bazel 9.2.0**, **Python 3**.

```sh
mkdir -p build-input
cp build-system/template_minimal_development_configuration.json build-input/reza-development.json

python3 build-system/Make/Make.py --overrideXcodeVersion \
  --cacheDir="$PWD/build-input/bazel-cache" \
  build \
  --configurationPath=build-input/reza-development.json \
  --codesigningInformationPath=build-input/codesigning \
  --buildNumber=34667 --configuration=release_arm64 \
  --target=//Telegram:Reza
```

---

## About & Tác Giả (Author)

- **Tác giả / Maintainer:** **Zhee Dev (Hồ Đức Minh)**
- **GitHub:** [https://github.com/zheedevVn](https://github.com/zheedevVn)
- **Website:** [https://mmovn.space](https://mmovn.space)
- **Telegram:** [https://t.me/zheevipv1](https://t.me/zheevipv1)
- **Facebook:** [https://facebook.com/hoducminh.depzai](https://facebook.com/hoducminh.depzai)
- **Zalo:** [https://zalo.me/0944921186](https://zalo.me/0944921186)
- **TikTok:** [https://tiktok.com/nv1qda](https://tiktok.com/nv1qda)

---

## Từ Khóa (Keywords)

`Regram iOS`, `Reza iOS`, `Telegram iOS Mod`, `Telegram Client iOS`, `Zhee Dev`, `Hồ Đức Minh`, `zheedevVn`, `Anti-Revoke Telegram`, `Chống thu hồi tin nhắn Telegram`, `Lưu ảnh video vùng riêng tư Telegram`, `Chụp màn hình Secret Chat Telegram`, `Tải Story Telegram`, `ReSieve Ad Filter`, `Chặn quảng cáo Telegram`, `Dịch AI LLM Telegram`, `Tóm tắt chat Telegram`, `Whisper Speech to Text Telegram`, `Local Auto-Reply Telegram Business`, `TrollStore IPA Telegram`, `Bazel Telegram iOS`.
