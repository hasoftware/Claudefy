# Claudefy cho macOS

Phiên bản bash của Claudefy. Chạy trên macOS từ Big Sur trở lên (đã thử với macOS Sonoma và Sequoia).

## File trong thư mục này

| File | Mô tả |
|---|---|
| claudefy.sh | Menu chính: Install, Reset, Statusline style, About, Stats |
| install-claudefy.sh | Trình cài đặt all-in-one, có thể chạy độc lập không qua menu |
| lib/statusline-command.sh | Script thu thập dữ liệu cho statusline, copy vào ~/.claude. Tổng dòng code, framework và tỉ lệ code chỉ hiện nếu có DevRadar (`npm install -g @hasoftware/devradar`) |
| lib/statusline-render.sh | Phần vẽ statusline cho cả năm kiểu, dùng chung y hệt giữa Linux và macOS |
| lib/notify-stop.sh | Hook Stop, phát chuông và toast notification qua osascript |
| lib/set-title.sh | Hook SessionStart, đặt tên tab terminal theo project |

## Yêu cầu

- macOS 11 Big Sur trở lên
- bash 3.2 mặc định của macOS hoặc bash 5 cài qua Homebrew
- Claude Code CLI
- jq để parse JSON. Cài: `brew install jq`
- Homebrew để tự cài font. Cài tại brew.sh

Khuyến nghị thêm: git, node, gh CLI (đều cài được qua brew).

## Cài đặt

Tải toàn bộ thư mục MACOS từ repository về máy. Cấp quyền thực thi và chạy:

```bash
cd duongdan-toi-thumuc-MACOS
chmod +x claudefy.sh install-claudefy.sh lib/*.sh
./claudefy.sh
```

Menu sẽ hiện ra, chọn 1 để cài đặt.

Hoặc bỏ qua menu, chạy thẳng installer:

```bash
./install-claudefy.sh
./install-claudefy.sh --skip-font
./install-claudefy.sh --skip-mcp
./install-claudefy.sh --force
./install-claudefy.sh --style editor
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

Lần cài đầu tiên, installer hiện mẫu của từng kiểu và hỏi bạn chọn. Cài lại thì giữ nguyên kiểu đang dùng; nâng cấp từ 1.5 thì giữ Classic. Muốn đổi sau này, chạy `./claudefy.sh` và chọn mục 3 (Statusline style).

Lựa chọn được lưu trong `~/.claude/claudefy.json`. Muốn xem trước tất cả các kiểu mà không đổi gì, chạy:

```bash
bash ~/.claude/statusline-command.sh --preview all
```

## Font

Installer dùng Homebrew cask để cài JetBrainsMono Nerd Font:

```bash
brew install --cask font-jetbrains-mono-nerd-font
```

Sau khi cài, đặt font trong terminal đang dùng.

Terminal.app: Menu Terminal, Preferences, chọn Profile, mục Text, đổi Font thành JetBrainsMono Nerd Font.

iTerm2: Preferences, Profiles, chọn profile, mục Text, đổi Font thành JetBrainsMono Nerd Font.

## Notification

Trên macOS, notification dùng osascript với lệnh `display notification`. Lần đầu chạy, hệ thống có thể hỏi quyền hiện notification. Cho phép trong System Settings, Notifications, mục Script Editor hoặc terminal đang dùng.

## Repository và liên hệ

Repository: https://github.com/hasoftware/Claudefy

Telegram: https://t.me/hasoftware
