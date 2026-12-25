// 在自己電腦上試玩《水底寮的約定》（含真的 AI）。
// 用法（在專案根目錄，二選一）：
//   GEMINI_API_KEY=你的key node scripts/sanhao_local.mjs      ← Google Gemini（有免費方案）
//   ANTHROPIC_API_KEY=你的key node scripts/sanhao_local.mjs   ← Anthropic Claude
// 然後用瀏覽器打開 http://localhost:8080
// 沒給 key 也能開，只是阿公會進「離線模式」。
//
// 遊戲檔案：build/sanhao-web（Godot 網頁匯出）；/api/* 直接交給 worker/src/index.js 處理，
// 所以跟正式上線的 AI 行為一模一樣。key 只存在這個終端機的環境變數裡。
import http from "node:http";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import worker, { provider } from "../worker/src/index.js";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..", "build", "sanhao-web");
const PORT = Number(process.env.PORT || 8080);
const env = {
  ANTHROPIC_API_KEY: process.env.ANTHROPIC_API_KEY || "",
  GEMINI_API_KEY: process.env.GEMINI_API_KEY || "",
  PROVIDER: process.env.PROVIDER || "",
  MODEL: process.env.MODEL || "claude-haiku-5-5",
  GEMINI_MODEL: process.env.GEMINI_MODEL || "gemini-3.5-flash",
  GEMINI_TIER: process.env.GEMINI_TIER || "free",
  ALLOWED_ORIGINS: "*",
  PER_MINUTE: "30",
  DAILY_CAP: "500",
};
const TYPES = {
  ".html": "text/html; charset=utf-8", ".js": "text/javascript", ".wasm": "application/wasm",
  ".pck": "application/octet-stream", ".png": "image/png", ".jpg": "image/jpeg", ".json": "application/json",
};

if (!fs.existsSync(path.join(ROOT, "index.html"))) {
  console.error(`找不到 ${ROOT}/index.html，請先匯出網頁版（scripts/sanhao_deploy.sh 或 Godot 匯出 Web 到 build/sanhao-web）。`);
  process.exit(1);
}

http.createServer(async (req, res) => {
  try {
    const url = new URL(req.url, `http://localhost:${PORT}`);
    if (url.pathname.startsWith("/api/")) {
      const chunks = [];
      for await (const c of req) chunks.push(c);
      const headers = new Headers();
      for (const [k, v] of Object.entries(req.headers)) if (typeof v === "string") headers.set(k, v);
      headers.set("CF-Connecting-IP", "127.0.0.1");
      if (!headers.get("Origin")) headers.set("Origin", `http://localhost:${PORT}`);
      const r = await worker.fetch(new Request(url, { method: req.method, headers, body: req.method === "POST" ? Buffer.concat(chunks) : undefined }), env, {});
      res.writeHead(r.status, Object.fromEntries(r.headers));
      res.end(Buffer.from(await r.arrayBuffer()));
      if (url.pathname !== "/api/health") console.log(`${new Date().toLocaleTimeString()}  ${url.pathname}  ${r.status}`);
      return;
    }
    const file = path.normalize(path.join(ROOT, url.pathname === "/" ? "index.html" : decodeURIComponent(url.pathname)));
    if (!file.startsWith(ROOT) || !fs.existsSync(file) || fs.statSync(file).isDirectory()) {
      res.writeHead(404);
      res.end("not found");
      return;
    }
    res.writeHead(200, { "Content-Type": TYPES[path.extname(file)] || "application/octet-stream", "Cache-Control": "no-cache" });
    fs.createReadStream(file).pipe(res);
  } catch (err) {
    res.writeHead(500);
    res.end(String(err));
  }
}).listen(PORT, "127.0.0.1", () => {
  console.log(`\n▶ 《水底寮的約定》在 http://localhost:${PORT}`);
  const p = provider(env);
  const key = p === "gemini" ? env.GEMINI_API_KEY : env.ANTHROPIC_API_KEY;
  if (key) console.log(p === "gemini" ? `  AI：Google Gemini（${env.GEMINI_MODEL}）` : `  AI：Anthropic Claude（${env.MODEL}）`);
  else console.log("  AI：沒有 key → 離線模式（要真的 AI 請加 GEMINI_API_KEY=... 或 ANTHROPIC_API_KEY=...）");
  console.log("  按 Ctrl+C 結束\n");
});
