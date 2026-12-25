#!/usr/bin/env bash
# 永安探險記 — 一鍵匯出 + 上傳 itch.io
#
# 用法：
#   ./scripts/publish.sh              # 匯出三平台 + 上傳 itch.io
#   ./scripts/publish.sh --no-upload  # 只匯出、不上傳
#   ./scripts/publish.sh web          # 只處理網頁版（也可 mac / windows，可多選）
#
# 第一次使用前要先 `butler login`（會開瀏覽器授權，只需一次）。

set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"

GODOT="${GODOT_PATH:-/Users/frank/Downloads/15_軟體安裝檔/Godot.app/Contents/MacOS/Godot}"
ITCH_USER="${ITCH_USER:-frankfangcode}"     # ← 若 itch 帳號不同請改這裡或設環境變數
ITCH_GAME="${ITCH_GAME:-gaiacraftyongan}"  # ← itch 專案網址代號

UPLOAD=1
TARGETS=()
for arg in "$@"; do
  case "$arg" in
    --no-upload) UPLOAD=0 ;;
    web|mac|windows) TARGETS+=("$arg") ;;
    *) echo "未知參數：$arg"; exit 1 ;;
  esac
done
[ ${#TARGETS[@]} -eq 0 ] && TARGETS=(web mac windows)

has() { printf '%s\n' "${TARGETS[@]}" | grep -qx "$1"; }

[ -x "$GODOT" ] || { echo "找不到 Godot：$GODOT"; echo "請設定 GODOT_PATH 環境變數。"; exit 1; }
echo "▶ Godot：$("$GODOT" --version)"

mkdir -p build/web build/macos build/windows
touch build/.gdignore

echo "▶ 匯入資源…"
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true

export_one() {  # $1=preset $2=輸出路徑
  echo "▶ 匯出 $1 …"
  local log; log=$(mktemp)
  if ! "$GODOT" --headless --path . --export-release "$1" "$2" >"$log" 2>&1; then
    echo "✗ $1 匯出失敗："; grep -iE "error|失敗|無法" "$log" | grep -v "Single_Files" | head -10; exit 1
  fi
  if grep -qiE "^ERROR: (Cannot export|Project export)" "$log"; then
    echo "✗ $1 匯出失敗："; grep -iE "^ERROR" "$log" | head -10; exit 1
  fi
  rm -f "$log"
}

if has web; then
  rm -rf build/web/* build/YonganAdventure-Web.zip
  export_one "Web" "build/web/index.html"
  cp web/vendor/html5-qrcode.min.js build/web/html5-qrcode.min.js
  cp web/vendor/html5-qrcode.LICENSE.txt build/web/html5-qrcode.LICENSE.txt
  mkdir -p build/web/scan
  sed 's#<head>#<head><base href="../">#' build/web/index.html > build/web/scan/index.html
  ( cd build/web && zip -q -r ../YonganAdventure-Web.zip . -x '.DS_Store' )
fi

if has mac; then
  rm -f build/macos/*.zip
  export_one "macOS" "build/macos/YonganAdventure-macOS.zip"
fi

if has windows; then
  rm -f build/windows/*.exe build/YonganAdventure-Windows.zip
  export_one "Windows Desktop" "build/windows/YonganAdventure.exe"
  ( cd build/windows && zip -q -9 ../YonganAdventure-Windows.zip YonganAdventure.exe )
fi

echo "▶ 產出："
ls -la build/*.zip build/macos/*.zip 2>/dev/null | awk '{printf "   %7.1f MB  %s\n", $5/1e6, $9}'

if [ "$UPLOAD" -eq 0 ]; then
  echo "✔ 完成（未上傳）。"
  exit 0
fi

command -v butler >/dev/null || { echo "✗ 找不到 butler。安裝：見 build/README-上架說明.md"; exit 1; }
if ! butler status "$ITCH_USER/$ITCH_GAME" >/dev/null 2>&1; then
  echo "✗ butler 未登入或專案 $ITCH_USER/$ITCH_GAME 不存在。"
  echo "  先執行：butler login"
  echo "  並確認已在 itch.io 網頁建立專案，網址代號為 $ITCH_GAME"
  exit 1
fi

VERSION="$(date +%Y.%m.%d-%H%M)"
push() { echo "▶ 上傳 $2 …"; butler push "$1" "$ITCH_USER/$ITCH_GAME:$2" --userversion "$VERSION"; }

has web     && push build/YonganAdventure-Web.zip       html
has mac     && push build/macos/YonganAdventure-macOS.zip mac
has windows && push build/YonganAdventure-Windows.zip   windows

echo "✔ 上傳完成，版本 $VERSION"
echo "  頁面：https://$ITCH_USER.itch.io/$ITCH_GAME"
butler status "$ITCH_USER/$ITCH_GAME" || true
