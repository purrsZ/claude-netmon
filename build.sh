#!/bin/bash
# 从源码生成图标 + 编译 Swift + 打包成可双击的 ClaudeNetMon.app
# 依赖:Xcode Command Line Tools(swiftc / sips / iconutil 均系统自带)
set -e
cd "$(dirname "$0")"

# 1) 图标位图:没有就用 makeicon.swift 现画一张 1024 PNG
if [ ! -f icon_1024.png ]; then
  echo "==> 生成图标 icon_1024.png"
  swiftc -O makeicon.swift -o makeicon
  ./makeicon
fi

# 2) 由 PNG 生成多尺寸 AppIcon.icns
if [ ! -f AppIcon.icns ] || [ icon_1024.png -nt AppIcon.icns ]; then
  echo "==> 生成 AppIcon.icns"
  rm -rf AppIcon.iconset && mkdir AppIcon.iconset
  for s in 16 32 128 256 512; do
    sips -z "$s" "$s" icon_1024.png --out "AppIcon.iconset/icon_${s}x${s}.png" >/dev/null
    d=$((s * 2))
    sips -z "$d" "$d" icon_1024.png --out "AppIcon.iconset/icon_${s}x${s}@2x.png" >/dev/null
  done
  iconutil -c icns AppIcon.iconset -o AppIcon.icns
fi

# 3) 编译 HUD
echo "==> 编译 HUD.swift"
swiftc -O HUD.swift -o ClaudeNetMon

# 4) 组装 .app bundle
APP="ClaudeNetMon.app"
echo "==> 组装 $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp ClaudeNetMon "$APP/Contents/MacOS/ClaudeNetMon"
cp feed.py "$APP/Contents/Resources/feed.py"
cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>ClaudeNetMon</string>
  <key>CFBundleDisplayName</key><string>Claude 网络监测</string>
  <key>CFBundleExecutable</key><string>ClaudeNetMon</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIdentifier</key><string>local.zwh.claudenetmon</string>
  <key>CFBundleVersion</key><string>1.0</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

echo "==> 完成:$(pwd)/$APP"
echo "    启动:open $(pwd)/$APP"
