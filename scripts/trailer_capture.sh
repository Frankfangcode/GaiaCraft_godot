#!/bin/zsh
# 用法：scripts/trailer_capture.sh <輸出目錄> <wide|tall> [segment...]
set -e
cd "$(dirname "$0")/.."
OUT=$1; ORI=$2; shift 2
SEGS=("$@"); [ ${#SEGS[@]} -eq 0 ] && SEGS=(title walk grandpa beach slider azalea trap gauge village underwater quiz)
GODOT="${GODOT_PATH:-/Users/frank/Downloads/15_軟體安裝檔/Godot.app/Contents/MacOS/Godot}"
if [ "$ORI" = "tall" ]; then VW=432; VH=768; WW=1080; WH=1920; else VW=768; VH=432; WW=1920; WH=1080; fi
cat > override.cfg <<CFG
[display]
window/size/viewport_width=$VW
window/size/viewport_height=$VH
window/size/window_width_override=$WW
window/size/window_height_override=$WH
window/stretch/mode="canvas_items"
window/stretch/aspect="expand"
CFG
trap 'rm -f override.cfg' EXIT
for s in "${SEGS[@]}"; do
  d="$OUT/$ORI/$s"; rm -rf "$d"; mkdir -p "$d"
  "$GODOT" --path . --write-movie "$d/f.png" --fixed-fps 30 --resolution ${WW}x${WH} --script res://scripts/trailer_capture.gd -- "$s" $VW $VH $WW $WH 2>&1 | grep -i "goto:\|SCRIPT ERROR\|Parse\|capture size" || true
  n=$(ls "$d" | grep -c png)
  ffmpeg -y -loglevel error -framerate 30 -i "$d/f%08d.png" -c:v libx264 -pix_fmt yuv420p -crf 17 -preset fast "$OUT/$ORI/$s.mp4"
  rm -rf "$d"
  echo "$ORI/$s: $n frames"
done
