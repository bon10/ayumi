#!/bin/sh
# assets/icon の SVG から、iOS と Android のアプリアイコンを書き出す。
# 絵を直したら、SVG を編集してからこのスクリプトを実行する。
# 必要なもの：rsvg-convert（librsvg）と magick（ImageMagick）
set -eu
cd "$(dirname "$0")/.."

src=assets/icon
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

rsvg-convert -w 1024 -h 1024 "$src/background.svg" -o "$tmp/bg.png"
rsvg-convert -w 1024 -h 1024 "$src/foreground.svg" -o "$tmp/fg.png"

# iOS：四角いまま塗りつぶし、透明度を外して書き出す。角を iOS が丸めること、App Store が透明な画素を含むアイコンを
# 受け付けないことを前提にしている（どちらも Apple の文書では仕様未確認。Flutter の既定のアイコンもこの形）。
# 足あとは Android の安全領域に収まる大きさで描いてあるので、iOS では 1.15 倍にして余白を詰める。
magick "$tmp/fg.png" -background none -gravity center -resize 115% -extent 1024x1024 "$tmp/fg_ios.png"
magick "$tmp/bg.png" "$tmp/fg_ios.png" -composite -alpha off "$tmp/ios.png"
ios=ios/Runner/Assets.xcassets/AppIcon.appiconset
for spec in 20:1 20:2 20:3 29:1 29:2 29:3 40:1 40:2 40:3 60:2 60:3 76:1 76:2 83.5:2 1024:1; do
  size=${spec%%:*}
  scale=${spec##*:}
  px=$(awk "BEGIN { print int($size * $scale + 0.5) }")
  magick "$tmp/ios.png" -resize "${px}x${px}" "$ios/Icon-App-${size}x${size}@${scale}x.png"
done

# Android：minSdk 26 なので、背景と前景を分けたアダプティブアイコンを使う（mipmap-anydpi-v26/ic_launcher.xml）。
# 前景・背景を 108dp 四方とし、端末が切り抜く形に関わらず見える範囲を中心の直径 66dp とみなしている（Android の文書では仕様未確認）。古い形式の ic_launcher.png も、同じ絵を角丸にして置き換えておく。
res=android/app/src/main/res
for spec in mdpi:1 hdpi:1.5 xhdpi:2 xxhdpi:3 xxxhdpi:4; do
  dpi=${spec%%:*}
  scale=${spec##*:}
  adaptive=$(awk "BEGIN { print int(108 * $scale + 0.5) }")
  legacy=$(awk "BEGIN { print int(48 * $scale + 0.5) }")
  magick "$tmp/fg.png" -resize "${adaptive}x${adaptive}" "$res/mipmap-$dpi/ic_launcher_foreground.png"
  magick "$tmp/bg.png" -resize "${adaptive}x${adaptive}" "$res/mipmap-$dpi/ic_launcher_background.png"
  magick "$tmp/bg.png" "$tmp/fg_ios.png" -composite \
    \( -size 1024x1024 xc:none -fill white -draw "roundrectangle 0,0,1023,1023,180,180" \) \
    -alpha set -compose DstIn -composite -resize "${legacy}x${legacy}" "$res/mipmap-$dpi/ic_launcher.png"
done
