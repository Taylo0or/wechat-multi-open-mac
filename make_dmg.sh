#!/bin/zsh
# 打包「微信多开」为可直接下载、拖拽安装的 DMG 磁盘镜像。
# 用法： ./make_dmg.sh        （会先确保 build/ 里有最新 App，没有则自动 build）
set -e
cd "$(dirname "$0")"

APP_NAME="微信多开"
VERSION="1.0.0"
APP="build/$APP_NAME.app"
DMG="dist/WeChatMultiOpen-$VERSION.dmg"
VOL="微信多开 $VERSION"

# 1) 确保有最新构建
if [ ! -x "$APP/Contents/MacOS/WeChatMultiOpen" ]; then
    echo "▸ 未发现构建产物，先执行 build.sh …"
    ./build.sh
fi

mkdir -p dist
rm -f "$DMG"

# 2) 组织 DMG 内容：App + 指向 /Applications 的快捷方式（拖拽安装）
STAGE="$(mktemp -d)/dmg"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"

# 安装说明（首次打开被 Gatekeeper 拦截时的解决办法）
cat > "$STAGE/安装说明.txt" <<'TXT'
微信多开 · 安装方法
====================

1. 把「微信多开」拖到右侧的「应用程序」文件夹。
2. 首次打开：在「启动台/应用程序」里【右键点击 → 打开】，在弹窗里再点「打开」。
   （因为本 App 未做 Apple 付费公证，直接双击可能被系统拦截，右键打开即可放行。）

如果提示「已损坏，无法打开」，在「终端」执行下面一行后再打开即可：
   xattr -dr com.apple.quarantine "/Applications/微信多开.app"

使用前请确保已从微信官网安装了原版微信（/Applications/WeChat.app）。
TXT

# 3) 生成压缩 DMG
echo "▸ 生成 DMG …"
hdiutil create -volname "$VOL" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
rm -rf "$(dirname "$STAGE")"

SIZE=$(du -h "$DMG" | awk '{print $1}')
echo "✓ 已生成： $DMG  ($SIZE)"
