// 手機觸控自動測試：用 Chrome DevTools Protocol 模擬真實 iPhone（觸控 + 裝置尺寸），
// 對網頁版做搖桿拖曳、互動鈕、背包鈕的實際觸控，並逐步截圖。
//
// 用法：
//   ./scripts/publish.sh --no-upload web          # 先匯出網頁版
//   (cd build/web && python3 -m http.server 8765) &
//   node scripts/test-mobile.mjs http://localhost:8765/index.html shot
//
// 產出 shot_01_idle.png … shot_09_inventory.png，看圖確認觸控介面與遊戲反應。
// 需要 Node 18+（用內建的 fetch 與 WebSocket）與桌面版 Chrome。
import { spawn } from 'node:child_process';
import { writeFileSync, rmSync } from 'node:fs';

const URL_ = process.argv[2];
const OUT = process.argv[3] || 'mob';
const PROF = '/tmp/chrome-cdp-prof-godot';
rmSync(PROF, { recursive: true, force: true });

const chrome = spawn('/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', [
  '--headless=new', '--no-first-run', '--remote-debugging-port=9333',
  '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist',
  `--user-data-dir=${PROF}`, '--window-size=390,844', 'about:blank',
], { stdio: ['ignore', 'pipe', 'pipe'] });

const logs = [];
chrome.stderr.on('data', d => logs.push(d.toString()));

const sleep = ms => new Promise(r => setTimeout(r, ms));

async function getWsUrl() {
  for (let i = 0; i < 60; i++) {
    try {
      const r = await fetch('http://127.0.0.1:9333/json/version');
      return (await r.json()).webSocketDebuggerUrl;
    } catch { await sleep(500); }
  }
  throw new Error('CDP 連不上');
}

const wsUrl = await getWsUrl();
const ws = new WebSocket(wsUrl);
let id = 0;
const pending = new Map();
const events = [];

ws.addEventListener('message', e => {
  const m = JSON.parse(e.data);
  if (m.id && pending.has(m.id)) { pending.get(m.id)(m); pending.delete(m.id); }
  else if (m.method) events.push(m);
});
await new Promise(r => ws.addEventListener('open', r));

function send(method, params = {}, sessionId) {
  const msgId = ++id;
  return new Promise(res => {
    pending.set(msgId, res);
    ws.send(JSON.stringify({ id: msgId, method, params, sessionId }));
  });
}

// 開新分頁並 attach
const { result: { targetId } } = await send('Target.createTarget', { url: 'about:blank' });
const { result: { sessionId } } = await send('Target.attachToTarget', { targetId, flatten: true });
const S = (m, p) => send(m, p, sessionId);

await S('Page.enable');
await S('Runtime.enable');
await S('Log.enable');

// ── 關鍵：模擬 iPhone 尺寸 + 開啟觸控 ──
await S('Emulation.setDeviceMetricsOverride', {
  width: 390, height: 844, deviceScaleFactor: 3, mobile: true,
});
await S('Emulation.setTouchEmulationEnabled', { enabled: true, maxTouchPoints: 5 });
await S('Emulation.setUserAgentOverride', {
  userAgent: 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1',
});

const consoleLines = [];
ws.addEventListener('message', e => {
  const m = JSON.parse(e.data);
  if (m.method === 'Runtime.consoleAPICalled') {
    consoleLines.push((m.params.args || []).map(a => a.value ?? a.description ?? '').join(' '));
  }
  if (m.method === 'Log.entryAdded') consoleLines.push('[log] ' + m.params.entry.text);
});

console.log('▶ 載入', URL_);
await S('Page.navigate', { url: URL_ });

// 等 Godot 載完：偵測 canvas 且引擎已啟動
let ready = false;
for (let i = 0; i < 150; i++) {
  await sleep(2000);
  const r = await S('Runtime.evaluate', {
    expression: `(() => {
      const c = document.querySelector('canvas');
      if (!c) return 'no-canvas';
      const st = document.getElementById('status');
      const hidden = !st || st.style.display === 'none' || getComputedStyle(st).display === 'none';
      return JSON.stringify({w: c.width, h: c.height, hidden});
    })()`, returnByValue: true,
  });
  const v = r.result?.result?.value;
  if (typeof v === 'string' && v.startsWith('{')) {
    const o = JSON.parse(v);
    if (o.hidden && o.w > 0) { ready = true; console.log('  canvas', o.w + 'x' + o.h, '就緒 (' + (i * 2) + 's)'); break; }
  }
  if (i % 10 === 9) console.log('  等待中…', (i * 2) + 's');
}
if (!ready) console.log('⚠ 逾時，仍嘗試截圖');
await sleep(4000);

async function shot(name) {
  const r = await S('Page.captureScreenshot', { format: 'png' });
  writeFileSync(`${OUT}_${name}.png`, Buffer.from(r.result.data, 'base64'));
  console.log('  📸', `${OUT}_${name}.png`);
}

// canvas 在頁面上的位置
const box = JSON.parse((await S('Runtime.evaluate', {
  expression: `(() => { const c = document.querySelector('canvas'); const r = c.getBoundingClientRect();
    return JSON.stringify({x:r.x,y:r.y,w:r.width,h:r.height}); })()`, returnByValue: true,
})).result.result.value);
console.log('  canvas 版面:', box);

async function touch(type, pts) {
  await S('Input.dispatchTouchEvent', {
    type, touchPoints: pts.map((p, i) => ({ x: p.x, y: p.y, id: i })),
  });
}

await shot('01_idle');

// ── 測試：在左下角搖桿區按住並往右拖（角色應該往右走）──
const jx = box.x + 105, jy = box.y + box.h - 105;
console.log('▶ 觸控搖桿於', Math.round(jx), Math.round(jy));
await touch('touchStart', [{ x: jx, y: jy }]);
await sleep(300);
await shot('02_joystick_down');
for (let i = 1; i <= 6; i++) {
  await touch('touchMove', [{ x: jx + i * 9, y: jy }]);
  await sleep(120);
}
await sleep(600);
await shot('03_drag_right');
await sleep(1500);
await shot('04_moving');
await touch('touchEnd', []);
await sleep(500);
await shot('05_released');

// ── 測試：走到烏龜旁邊再按「互動」，驗證對話有沒有跳出來 ──
console.log('▶ 再往右走幾格靠近 NPC');
await touch('touchStart', [{ x: jx, y: jy }]);
for (let i = 1; i <= 6; i++) { await touch('touchMove', [{ x: jx + i * 9, y: jy }]); await sleep(150); }
await sleep(2200);
await touch('touchEnd', []);
await sleep(600);
await shot('06_near_npc');

const ix = box.x + box.w - 62, iy = box.y + box.h - 62;
console.log('▶ 觸控互動鈕於', Math.round(ix), Math.round(iy));
await touch('touchStart', [{ x: ix, y: iy }]);
await sleep(200);
await shot('07_interact_down');
await touch('touchEnd', []);
await sleep(900);
await shot('08_dialogue');

// ── 測試：右上角「背包」按鈕 ──
const bx = box.x + box.w - 40, by = box.y + 40;
console.log('▶ 觸控背包鈕於', Math.round(bx), Math.round(by));
await touch('touchStart', [{ x: bx, y: by }]);
await sleep(150);
await touch('touchEnd', []);
await sleep(900);
await shot('09_inventory');

console.log('\n--- 遊戲內除錯輸出 ---');
consoleLines.filter(l => l.includes('[DBG]')).forEach(l => console.log('  ' + l.trim()));
const errs = consoleLines.filter(l => /error|Error|SCRIPT|failed/i.test(l));
console.log('\n主控台錯誤:', errs.length ? errs.slice(0, 8) : '(無)');
const godot = consoleLines.filter(l => /Godot Engine|OpenGL/i.test(l));
console.log('引擎:', godot.slice(0, 2));

ws.close();
chrome.kill();
process.exit(0);
