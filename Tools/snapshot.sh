#!/bin/zsh
# 视觉快照：以 Mac Catalyst 构建一个临时工程，用 ImageRenderer 把关键界面渲染为 PNG。
# 不需要 iOS 模拟器。输出目录：build/shots
# 用法：./Tools/snapshot.sh
set -euo pipefail
cd "$(dirname "$0")/.."

sed -e 's/    CODE_SIGN_STYLE: Automatic/    CODE_SIGN_STYLE: Automatic\n    SUPPORTS_MACCATALYST: YES/' \
    -e 's/^name: RiQi$/name: RiQiSnap/' project.yml > .snapshot.yml
trap 'rm -rf .snapshot.yml RiQiSnap.xcodeproj' EXIT
xcodegen generate --spec .snapshot.yml >/dev/null

xcodebuild -project RiQiSnap.xcodeproj -scheme RiQi \
  -destination 'platform=macOS,variant=Mac Catalyst' \
  -derivedDataPath build/cat CODE_SIGNING_ALLOWED=NO -quiet build

rm -rf build/shots
RIQI_SNAPSHOT_DIR="$PWD/build/shots" build/cat/Build/Products/Debug-maccatalyst/RiQi.app/Contents/MacOS/RiQi
echo "✓ snapshots → build/shots"
ls build/shots
