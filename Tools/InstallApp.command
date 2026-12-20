#!/bin/zsh
# Use the adjacent application from the release archive, or a local build.
set -euo pipefail
app="${1:-${0:A:h}/NetFlowBar.app}"
label="com.laichao.netflowbar"
domain="gui/$(id -u)"
dest="$HOME/Applications/NetFlowBar.app"
agent="$HOME/Library/LaunchAgents/$label.plist"
executable="$dest/Contents/MacOS/NetFlowBar"

codesign --verify --strict --all-architectures "$app"
if [[ "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" != "$label" || ! -x "$app/Contents/MacOS/NetFlowBar" ]]; then
    echo "请将安装脚本与 NetFlowBar.app 放在同一个文件夹中。" >&2
    exit 1
fi
if [[ -e "$dest" ]] && [[ "$(plutil -extract CFBundleIdentifier raw "$dest/Contents/Info.plist")" != "$label" ]]; then
    echo "安装位置已有其他应用，已停止。" >&2
    exit 1
fi
if [[ -e "$agent" ]] && [[ "$(plutil -extract Label raw "$agent")" != "$label" ]]; then
    echo "启动项名称冲突，已停止。" >&2
    exit 1
fi

workdir="$(mktemp -d -t netflowbar-install)"
trap 'rm -rf "$workdir"' EXIT
job="$workdir/$label.plist"
plutil -create xml1 "$job"
plutil -insert Label -string "$label" "$job"
plutil -insert ProgramArguments -json '[]' "$job"
plutil -insert ProgramArguments.0 -string "$executable" "$job"
plutil -insert RunAtLoad -bool true "$job"
plutil -insert LimitLoadToSessionType -string Aqua "$job"
plutil -insert ProcessType -string Interactive "$job"
plutil -lint "$job"
mkdir -p "$HOME/Library/LaunchAgents" "$HOME/Applications"
ditto "$app" "$workdir/New.app"
if launchctl print "$domain/$label" >/dev/null 2>&1; then
    launchctl bootout "$domain/$label"
fi
if [[ -e "$dest" ]]; then mv "$dest" "$workdir/Previous.app"; fi
if ! mv "$workdir/New.app" "$dest"; then
    if [[ -e "$workdir/Previous.app" ]]; then mv "$workdir/Previous.app" "$dest"; fi
    exit 1
fi
install -m 0644 "$job" "$agent"
launchctl enable "$domain/$label"
launchctl bootstrap "$domain" "$agent"
sleep 2
if ! launchctl print "$domain/$label" | grep -q 'state = running'; then
    echo "已安装，但自动启动未成功。请查看系统设置中的登录项。" >&2
    exit 1
fi
echo "已安装到 $dest，登录后自动启动。"
