# Mac Check 🍎

Script bash kiểm tra MacBook có dính **MDM / DEP (ABM)**, **Activation Lock**, **iCloud**, agent quản lý của công ty (Jamf, Kandji, Intune...) và một số check quan trọng khác — dùng chủ yếu khi **mua MacBook cũ**.

Chạy 1 lệnh, không cần cài gì thêm. Script chỉ **đọc** thông tin hệ thống, không sửa/xoá gì trên máy.

## Chạy ngay (1 lệnh)

**Check đầy đủ** (khuyên dùng — cần mật khẩu admin và có internet):

```bash
curl -fsSL https://raw.githubusercontent.com/nnquangit/macos/main/mac-check.sh | sudo bash
```

**Check nhanh** không cần sudo (sẽ bỏ qua bước check DEP với server Apple):

```bash
curl -fsSL https://raw.githubusercontent.com/nnquangit/macos/main/mac-check.sh | bash
```

> 💡 Nguyên tắc chung khi `curl | bash`: nên đọc qua [source](./mac-check.sh) trước khi chạy. Script này chỉ gọi các lệnh có sẵn của macOS (`profiles`, `system_profiler`, `nvram`, `fdesetup`, `csrutil`, `firmwarepasswd`...) ở chế độ đọc.

## Script check những gì?

| Mục                             | Lệnh gốc                                    | Vì sao quan trọng                                                                                                                         |
| ------------------------------- | ------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------- |
| MDM enrollment (local)          | `profiles status -type enrollment`          | Máy có đang bị MDM server quản lý không                                                                                                   |
| **DEP/ABM với server Apple** ⭐ | `sudo profiles show -type enrollment`       | **Quan trọng nhất khi mua máy cũ**: nếu serial nằm trong ABM của một tổ chức thì xoá sạch ổ cứng xong, máy vẫn bị ép enroll lại lúc setup |
| Dấu vết DEP cache trên máy      | `/var/db/ConfigurationProfiles/Settings`    | Check offline xem máy từng có record DEP chưa                                                                                             |
| Configuration profiles          | `profiles -P`                               | Profile lạ thường là dấu hiệu của MDM                                                                                                     |
| Agent MDM phổ biến              | quét file cài đặt + LaunchDaemons + process | Jamf, Kandji, Mosyle, Intune, Workspace ONE/AirWatch, Addigy, Meraki, Fleet, FileWave, Hexnode...                                         |
| Activation Lock                 | `system_profiler SPHardwareDataType`        | `Enabled` = máy đang khoá với iCloud của người khác                                                                                       |
| Find My Mac                     | `nvram`                                     | Đang bật = còn gắn với một tài khoản iCloud — bắt người bán tắt trước khi trả tiền                                                        |
| Tài khoản iCloud                | `MobileMeAccounts.plist`                    | Xem còn account nào đang đăng nhập                                                                                                        |
| FileVault                       | `fdesetup status`                           | Ổ đang mã hoá bằng account của ai                                                                                                         |
| SIP                             | `csrutil status`                            | SIP tắt = máy từng bị vọc sâu vào hệ thống                                                                                                |
| Firmware password (Intel)       | `firmwarepasswd -check`                     | Bật mà không có pass thì không boot ổ khác / vào Recovery được                                                                            |
| Pin                             | `system_profiler SPPowerDataType`           | Cycle count + condition                                                                                                                   |
| Thông tin máy                   | model, chip, RAM, serial                    | Serial để tự check bảo hành tại [checkcoverage.apple.com](https://checkcoverage.apple.com)                                                |

## Đọc kết quả

- 🟢 `[OK]` — bình thường
- 🟡 `[WARN]` — cần để ý, hoặc thiếu quyền/mạng nên bỏ qua check đó
- 🔴 `[FLAG]` — red flag, mua máy cũ thì cân nhắc kỹ

Cuối script có phần **TỔNG KẾT** gom toàn bộ flag lại. Máy sạch sẽ báo `Sạch — không phát hiện MDM/DEP, Activation Lock hay khoá gì.`

## Chạy thủ công

```bash
git clone https://github.com/nnquangit/macos.git
cd macos
chmod +x mac-check.sh
sudo ./mac-check.sh
```

## Lưu ý

- Chỉ chạy trên **macOS**. Tương thích bash 3.2 mặc định của hệ thống, chạy được cả Intel lẫn Apple Silicon.
- Bước check DEP với server Apple cần **sudo + internet**. Máy "sạch" theo `profiles status` thôi là **chưa đủ** — phải check với server Apple mới chắc.
- Firmware password chỉ có trên máy Intel. Máy Apple Silicon dùng Recovery Lock, chỉ set được qua MDM — nên máy không dính MDM thì không phải lo.
- Kết quả DEP check có thể sai nếu đang mất mạng hoặc bị chặn kết nối tới server Apple — script sẽ báo `[WARN]` trong trường hợp này.

## Disclaimer

Script này chỉ phục vụ mục đích **kiểm tra/chẩn đoán** (đặc biệt trước khi mua máy cũ). Nó không bypass, không gỡ MDM hay Activation Lock, và không thay đổi bất kỳ thứ gì trên máy.

## License

MIT
