# Claudefy cho Windows

Phiên bản PowerShell của Claudefy. Chạy trên Windows 10 và Windows 11.

## File trong thư mục này

| File | Mô tả |
|---|---|
| Claudefy.cmd | Trình khởi chạy double-click, kiểm tra pwsh rồi gọi Claudefy.ps1 |
| Claudefy.ps1 | Menu chính: Install, Reset, Theme, Statusline style, About, Stats |
| Install-Claudefy.ps1 | Trình cài đặt all-in-one, có thể chạy độc lập không qua menu |
| lib\statusline-command.ps1 | Script vẽ statusline, được installer copy vào `%USERPROFILE%\.claude` |

## Yêu cầu

- Windows 10 hoặc Windows 11
- PowerShell 7 trở lên, cài bằng `winget install Microsoft.PowerShell`
- Claude Code CLI
- winget (khuyến nghị, để tự cài JetBrainsMono Nerd Font)

## Cài đặt

Tải toàn bộ thư mục `windows`, giữ nguyên thư mục con `lib` bên trong, vì installer lấy statusline từ đó. Sau đó:

Cách bấm chuột: bấm hai lần vào Claudefy.cmd.

Cách dòng lệnh:

```powershell
cd duongdan-toi-thumuc
.\Claudefy.ps1
```

Hoặc bỏ qua menu, chạy thẳng installer:

```powershell
.\Install-Claudefy.ps1
.\Install-Claudefy.ps1 -SkipFont
.\Install-Claudefy.ps1 -SkipWindowsTerminal
.\Install-Claudefy.ps1 -SkipMCP
.\Install-Claudefy.ps1 -Force
.\Install-Claudefy.ps1 -Style editor
```

## Kiểu statusline

Có năm kiểu để chọn, cùng hiển thị một bộ thông tin nhưng trình bày khác nhau:

| Kiểu | Mô tả |
|---|---|
| `classic` | Powerline nhiều màu như bản 1.5, đủ mọi widget trên 3–4 dòng |
| `quiet` | Không có nền màu, màu chỉ xuất hiện khi có việc cần để ý; tự đổi theo theme của terminal |
| `gauges` | Context, quota 5h/7d và prompt cache vẽ thành thanh đo mảnh |
| `editor` | Thanh kiểu vim/lualine, khối đầu dòng đổi màu theo tình trạng git và context |
| `capsules` | Badge bo tròn hai tông, nhóm theo màu |

Lần cài đầu tiên, installer hiện mẫu của từng kiểu và hỏi bạn chọn. Cài lại thì giữ nguyên kiểu đang dùng; nâng cấp từ 1.5 thì giữ Classic. Muốn đổi sau này, mở Claudefy.ps1 và chọn mục 4 (Statusline style).

Lựa chọn được lưu trong `%USERPROFILE%\.claude\claudefy.json`. Muốn xem trước tất cả các kiểu mà không đổi gì, chạy:

```powershell
pwsh -File "$env:USERPROFILE\.claude\statusline-command.ps1" -Preview all
```

## Sau khi cài

Đóng tất cả cửa sổ Windows Terminal rồi mở lại để font Nerd Font được nạp. Sau đó mở Claude Code trong project bất kỳ.

## Menu Theme

Phiên bản Windows có mục Theme for Claude Code với mười color scheme chọn sẵn. Mở Claudefy.ps1, chọn mục 3 trong menu chính.

Mười theme có sẵn: One Half Dark, Dracula, Tokyo Night, Catppuccin Mocha, Nord, Solarized Dark, Gruvbox Dark, Monokai, Synthwave 84, GitHub Dark.

## Repository và liên hệ

Repository: https://github.com/hasoftware/Claudefy

Telegram: https://t.me/hasoftware
