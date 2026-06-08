#!/bin/zsh
# 构建「微信多开」macOS App —— 使用 swiftc 编译 SwiftUI 并手动组装 .app Bundle
# （仅依赖 Command Line Tools，无需完整 Xcode）
set -e
cd "$(dirname "$0")"

APP_NAME="微信多开"
BIN_NAME="WeChatMultiOpen"
BUNDLE_ID="com.taylent.wechatmultiopen"
VERSION="1.0.0"

# 编译产物目录（仅此目录会被清理）。
# 注意：用户创建的微信分身实例存放在 ~/Applications/WeChatMultiOpen/，
#       本脚本【从不】触碰那里，build 不会删除任何已创建的实例。
BUILD_DIR="build"
APP="$BUILD_DIR/$APP_NAME.app"
SDK="$(xcrun --show-sdk-path)"
TARGET="arm64-apple-macos13.0"

echo "▸ 清理编译产物（仅 ./$BUILD_DIR，不影响已创建的实例）…"
# 防御性护栏：变量必须非空且为相对的 build 目录，绝不会误删其它路径
if [ -n "$BUILD_DIR" ] && [ "$BUILD_DIR" = "build" ]; then
    rm -rf "./$BUILD_DIR"
fi
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "▸ 生成图标…"
swiftc -sdk "$SDK" -target "$TARGET" Tools/make_icon.swift -o "$BUILD_DIR/make_icon"
"$BUILD_DIR/make_icon" "$BUILD_DIR" >/dev/null
iconutil -c icns "$BUILD_DIR/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"

echo "▸ 拷贝图标库资源…"
if [ -d Resources/Icons ]; then
    cp -R Resources/Icons "$APP/Contents/Resources/Icons"
    echo "    -> $(ls Resources/Icons | wc -l | tr -d ' ') 个图标"
fi

echo "▸ 编译 Swift 源码…"
swiftc -sdk "$SDK" -target "$TARGET" -parse-as-library -O \
    Sources/*.swift \
    -o "$APP/Contents/MacOS/$BIN_NAME"

echo "▸ 写入 Info.plist…"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>$APP_NAME</string>
    <key>CFBundleDisplayName</key><string>$APP_NAME</string>
    <key>CFBundleExecutable</key><string>$BIN_NAME</string>
    <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$VERSION</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
    <key>NSHumanReadableCopyright</key><string>Taylent · WeChat Multi-Open</string>
</dict>
</plist>
PLIST

echo "▸ Ad-hoc 签名…"
codesign --force --deep --sign - "$APP" 2>/dev/null || true

# 安装到 /Applications（无权限则退回 ~/Applications），让 App 像普通软件一样可在
# 启动台 / 聚焦 / 访达里找到，不会“消失”。已创建的分身实例不受影响。
echo "▸ 安装到 应用程序…"
if cp -Rf "$APP" "/Applications/$APP_NAME.app" 2>/dev/null; then
    INSTALLED="/Applications/$APP_NAME.app"
else
    mkdir -p "$HOME/Applications"
    rm -rf "$HOME/Applications/$APP_NAME.app"
    cp -R "$APP" "$HOME/Applications/$APP_NAME.app"
    INSTALLED="$HOME/Applications/$APP_NAME.app"
fi
# 注册到 LaunchServices，确保聚焦/启动台立即收录
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
    -f "$INSTALLED" 2>/dev/null || true

echo "✓ 构建完成： $APP"
echo "✓ 已安装到：  $INSTALLED   （可在启动台/聚焦中搜索“微信多开”打开）"
