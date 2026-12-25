#!/usr/bin/env bash
# 《水底寮的約定》參賽版上線：
#   1. 部署 AI 中繼（Cloudflare Worker，只放 /api/*）
#   2. 把中繼網址寫進遊戲、匯出網頁版到 build/sanhao-web
#   3.（有設 PAGES_REPO 時）把網頁版推到 GitHub Pages
# 用法：
#   ./scripts/sanhao_deploy.sh https://yongan-ai.<子網域>.workers.dev
#   PAGES_REPO=https://github.com/<中性組織>/<中性組織>.github.io.git ./scripts/sanhao_deploy.sh https://...
# 第一次使用前請先照 docs/三好2026_部署步驟.md 做 1–4 步。
set -euo pipefail
cd "$(dirname "$0")/.."

ENDPOINT="${1:-}"
[[ "$ENDPOINT" == https://* ]] || { echo "請給 AI 中繼網址，例如：./scripts/sanhao_deploy.sh https://yongan-ai.xxx.workers.dev"; exit 1; }
ENDPOINT="${ENDPOINT%/}"
GODOT="${GODOT_PATH:-/Users/frank/Downloads/15_軟體安裝檔/Godot.app/Contents/MacOS/Godot}"

if grep -q "請貼上 kv namespace create" worker/wrangler.toml; then
  echo "✗ 還沒設定 KV：請先執行 (cd worker && npx wrangler kv namespace create YONGAN_KV)，把 id 貼進 worker/wrangler.toml"
  exit 1
fi

echo "▶ 部署 AI 中繼…"
( cd worker && npx wrangler deploy )
echo "▶ 檢查 $ENDPOINT/api/health"
curl -fsS "$ENDPOINT/api/health" && echo

echo "▶ 寫入 AI 網址並匯出網頁版…"
printf '{"endpoint": "%s"}\n' "$ENDPOINT" > assets/ai/ai_config.json
[ -x "$GODOT" ] || { echo "找不到 Godot：$GODOT（請設定 GODOT_PATH）"; exit 1; }
mkdir -p build/sanhao-web
touch build/.gdignore
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
rm -rf build/sanhao-web/*
"$GODOT" --headless --path . --export-release "Web" build/sanhao-web/index.html
cp web/vendor/html5-qrcode.min.js build/sanhao-web/
touch build/sanhao-web/.nojekyll

if [ -n "${PAGES_REPO:-}" ]; then
  echo "▶ 推到 GitHub Pages：$PAGES_REPO"
  TMP="$(mktemp -d)"
  git clone --depth 1 "$PAGES_REPO" "$TMP"
  find "$TMP" -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} +
  cp -R build/sanhao-web/. "$TMP/"
  ( cd "$TMP" && git add -A && { git commit -q -m "update game build" || echo "（網頁版沒有變更）"; } && git push )
  rm -rf "$TMP"
  echo "✔ 已推送。GitHub Pages 通常 1–2 分鐘內更新。"
else
  echo "✔ 網頁版在 build/sanhao-web/。把整個資料夾上傳到 GitHub Pages（見部署步驟第 5 步）。"
fi
