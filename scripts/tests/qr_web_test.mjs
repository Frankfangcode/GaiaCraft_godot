// Real exported-web check for the system-camera URL, quiz, unlock, and persistence.
// node scripts/tests/qr_web_test.mjs URL OUTPUT WIDTH HEIGHT
import { spawn } from 'node:child_process';
import { mkdtempSync, writeFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import assert from 'node:assert/strict';

const url = process.argv[2] || 'http://127.0.0.1:8765/scan/?s=st05&k=K7M2P9QX';
const out = process.argv[3] || '.screenshots/qr/flow';
const width = Number(process.argv[4] || 375);
const height = Number(process.argv[5] || 812);
const scannerMode = process.argv.includes('--scanner');
const hangingCamera = process.argv.includes('--hanging-camera');
const profile = mkdtempSync(join(tmpdir(), 'gaiacraft-qr-'));
const save = {
  version: 1, scene: 'res://scenes/main/TownMapScene.tscn', position: [416, 704],
  flags: { coco_rescued: true, qr_task_station: 'st05', tutorial_walked: true, tutorial_talked: true, tutorial_done: true },
  stage: 0, quest_no: 0, quest_title: '', objective: '', water_level: 'mid', items: [],
  appearance: { body: 'Body_1', eyes: 'Eyes_Brown', outfit: 'Outfit_Dungarees_Blue', hairstyle: 'Hairstyle_Short_Brown_Dark', accessory: '', current_tool: 'None' },
};
const chrome = spawn('/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', [
  '--headless=new', '--no-first-run', '--remote-debugging-port=0', '--use-angle=swiftshader',
  '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', `--user-data-dir=${profile}`, 'about:blank',
], { stdio: ['ignore', 'ignore', 'pipe'] });
const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
let ws;
try {
  const endpoint = await new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error('Chrome startup timeout')), 15000);
    chrome.stderr.on('data', data => { const m = String(data).match(/DevTools listening on (ws:\/\/\S+)/); if (m) { clearTimeout(timer); resolve(m[1]); } });
    chrome.on('error', reject);
  });
  ws = new WebSocket(endpoint);
  await new Promise(resolve => ws.addEventListener('open', resolve, { once: true }));
  let id = 0; const pending = new Map(); const logs = [];
  ws.addEventListener('message', event => {
    const m = JSON.parse(event.data);
    if (m.id && pending.has(m.id)) { const p = pending.get(m.id); clearTimeout(p.timer); pending.delete(m.id); m.error ? p.reject(new Error(JSON.stringify(m.error))) : p.resolve(m.result); }
    else if (m.method === 'Runtime.consoleAPICalled') logs.push(m.params.args.map(a => a.value ?? a.description ?? '').join(' '));
    else if (m.method === 'Runtime.exceptionThrown') logs.push('EXCEPTION ' + JSON.stringify(m.params.exceptionDetails));
  });
  const send = (method, params = {}, sessionId) => new Promise((resolve, reject) => {
    const requestId = ++id; const timer = setTimeout(() => { pending.delete(requestId); reject(new Error(`CDP timeout: ${method}`)); }, 45000);
    pending.set(requestId, { resolve, reject, timer }); ws.send(JSON.stringify({ id: requestId, method, params, sessionId }));
  });
  const { targetId } = await send('Target.createTarget', { url: 'about:blank' });
  const { sessionId } = await send('Target.attachToTarget', { targetId, flatten: true });
  const S = (method, params) => send(method, params, sessionId);
  await S('Page.enable'); await S('Runtime.enable');
  await S('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: 1, mobile: width < 600 });
  await S('Emulation.setTouchEmulationEnabled', { enabled: width < 600, maxTouchPoints: 5 });
  await S('Page.addScriptToEvaluateOnNewDocument', { source: `localStorage.setItem('yongan.adventure.v1', ${JSON.stringify(JSON.stringify(save))});` });
  const evaluate = async expression => {
    const result = await S('Runtime.evaluate', { expression, returnByValue: true });
    if (result.exceptionDetails) throw new Error(JSON.stringify(result.exceptionDetails));
    return result.result.value;
  };
  const shot = async suffix => { const { data } = await S('Page.captureScreenshot', { format: 'png' }); writeFileSync(`${out}-${suffix}.png`, Buffer.from(data, 'base64')); };
  await S('Page.navigate', { url });
  for (let i = 0; i < 70; i++) { await sleep(500); if (await evaluate(`Boolean(document.querySelector('canvas') && (!document.getElementById('status') || getComputedStyle(document.getElementById('status')).display === 'none'))`)) break; }
  assert.equal(await evaluate(`typeof Html5Qrcode`), 'function', 'bundled scanner library loads');
  await S('Input.dispatchKeyEvent', { type: 'keyDown', key: 'z', code: 'KeyZ', windowsVirtualKeyCode: 90 });
  await S('Input.dispatchKeyEvent', { type: 'keyUp', key: 'z', code: 'KeyZ', windowsVirtualKeyCode: 90 });
  await sleep(3500);
  let stored = await evaluate(`JSON.parse(localStorage.getItem('yongan.adventure.v1'))`);
  if (scannerMode) {
    if (hangingCamera) await evaluate(`window.Html5Qrcode=class { start(){return new Promise(()=>{})} stop(){return Promise.resolve()} clear(){} }; true`);
    await evaluate(`window.GaiaQR.start(); true`);
    await sleep(hangingCamera ? 9200 : 2200);
    await shot('scanner');
    const scanner = await evaluate(`({display:getComputedStyle(document.getElementById('gaia-qr-overlay')).display,message:document.getElementById('gaia-qr-message').textContent,reader:Boolean(document.getElementById('gaia-qr-reader')),fits:document.documentElement.scrollWidth<=window.innerWidth})`);
    assert.equal(scanner.display, 'grid', 'scanner overlay opens');
    assert.equal(scanner.reader, true, 'scanner viewfinder exists');
    assert(scanner.message.length > 0 && !scanner.message.includes('正在開啟'), 'camera failure provides a recovery message');
    assert.equal(scanner.fits, true, 'scanner card does not overflow the mobile viewport');
  } else {
    await shot('quiz');
    await S('Input.dispatchMouseEvent', { type: 'mousePressed', x: width / 2, y: height / 2, button: 'left', clickCount: 1 });
    await S('Input.dispatchMouseEvent', { type: 'mouseReleased', x: width / 2, y: height / 2, button: 'left', clickCount: 1 });
    await sleep(1800);
    await shot('unlocked');
    stored = await evaluate(`JSON.parse(localStorage.getItem('yongan.adventure.v1'))`);
    assert(stored.items.includes('Turtle_Blessing'), 'system-camera route unlocks the turtle token');
    assert.equal(stored.flags.qr_unlocked_st05, true, 'station completion persists');
    assert.equal(typeof stored.flags.qr_unlocked_st05_at, 'string', 'unlock time persists');
    assert.equal(stored.flags.qr_player_id.length, 8, 'anonymous group ID persists');
  }
  const errors = logs.filter(line => /SCRIPT ERROR|EXCEPTION|ERROR:|Aborted\(/i.test(line));
  writeFileSync(`${out}.json`, JSON.stringify({ width, height, errors, saved: stored }, null, 2) + '\n');
  assert.deepEqual(errors, [], 'no browser or engine runtime errors');
  console.log(`PASS QR ${scannerMode ? 'scanner error' : 'web flow'} ${width}x${height}`);
} finally {
  ws?.close();
  if (chrome.exitCode === null) {
    const exited = new Promise(resolve => chrome.once('exit', resolve));
    chrome.kill();
    await Promise.race([exited, sleep(3000)]);
  }
  rmSync(profile, { recursive: true, force: true, maxRetries: 3, retryDelay: 100 });
}
