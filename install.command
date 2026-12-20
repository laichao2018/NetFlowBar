#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")"
mode="${1:---install}"
case "$mode" in
    --install|--package|--test) ;;
    *) echo "用法：./install.command [--test | --package | --install]" >&2; exit 2 ;;
esac
workdir="$(mktemp -d -t netflowbar)"
trap 'rm -rf "$workdir"' EXIT
app="$workdir/NetFlowBar.app"
target="$(uname -m)-apple-macos14.0"
version="$(plutil -extract CFBundleShortVersionString raw Info.plist)"

echo "正在运行网速与布局测试…"
xcrun swiftc -target "$target" Sources/Traffic.swift Sources/Processes.swift Sources/PopoverLayout.swift Tests/Checks.swift -o "$workdir/checks"
"$workdir/checks"
if [[ "$mode" == "--test" ]]; then exit 0; fi

echo "正在构建 NetFlowBar $version…"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$workdir/AppIcon.iconset"
cp Info.plist "$app/Contents/Info.plist"
binary="$app/Contents/MacOS/NetFlowBar"
compile_app() {
    xcrun swiftc -O -whole-module-optimization -module-name NetFlowBar \
        -file-prefix-map "$PWD=." -target "$1" Sources/*.swift -o "$2"
}
if [[ "$mode" == "--package" ]]; then
    for arch in arm64 x86_64; do
        compile_app "$arch-apple-macos14.0" "$workdir/NetFlowBar-$arch"
    done
    xcrun lipo -create "$workdir/NetFlowBar-arm64" "$workdir/NetFlowBar-x86_64" -output "$binary"
    xcrun lipo "$binary" -verify_arch arm64 x86_64
else
    compile_app "$target" "$binary"
fi
xcrun swift Tools/Icon.swift "$workdir/AppIcon.iconset"
iconutil -c icns "$workdir/AppIcon.iconset" -o "$app/Contents/Resources/AppIcon.icns"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --strict --all-architectures "$app"

if [[ "$mode" == "--package" ]]; then
    folder="NetFlowBar-v$version-macOS-universal"
    mkdir -p "$workdir/$folder" dist
    mv "$app" "$workdir/$folder/"
    cp Tools/InstallApp.command README.md "$workdir/$folder/"
    ditto -c -k --keepParent --norsrc --noextattr "$workdir/$folder" "$workdir/$folder.zip"
    mv "$workdir/$folder.zip" "dist/$folder.zip"
    (cd dist && shasum -a 256 "$folder.zip" > "$folder.zip.sha256")
    echo "已生成 dist/$folder.zip 和校验文件。"
else
    /bin/zsh Tools/InstallApp.command "$app"
fi
