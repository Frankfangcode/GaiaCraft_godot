// Desktop Chromium with iPhone viewport/touch emulation, NOT an iOS device test.
// Observe real Web Audio allocations before Godot starts; catch long-track Sample regressions.
// node scripts/tests/web_startup.mjs URL output-prefix [--baseline] [--language-check]
import { spawn } from 'node:child_process';
import { mkdtempSync, writeFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import assert from 'node:assert/strict';

const url = process.argv[2] || 'http://127.0.0.1:8765/index.html';
const out = process.argv[3] || 'build/web-startup';
const baseline = process.argv.includes('--baseline');
const profile = mkdtempSync(join(tmpdir(), 'yongan-startup-'));
const chrome = spawn('/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', [
  '--headless=new', '--no-first-run', '--remote-debugging-port=0',
  '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist',
  `--user-data-dir=${profile}`, 'about:blank',
], { stdio: ['ignore', 'ignore', 'pipe'] });
const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
let ws;
try {
  const endpoint = await new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error('Chrome startup timeout')), 15000);
    chrome.stderr.on('data', data => {
      const match = String(data).match(/DevTools listening on (ws:\/\/\S+)/);
      if (match) { clearTimeout(timer); resolve(match[1]); }
    });
    chrome.on('error', reject);
  });
  ws = new WebSocket(endpoint);
  await new Promise(resolve => ws.addEventListener('open', resolve, { once: true }));
  let id = 0;
  const pending = new Map();
  const logs = [];
  ws.addEventListener('message', event => {
    const message = JSON.parse(event.data);
    if (message.id) {
      const request = pending.get(message.id);
      if (request) {
        clearTimeout(request.timer);
        pending.delete(message.id);
        message.error ? request.reject(new Error(JSON.stringify(message.error))) : request.resolve(message.result);
      }
    } else if (message.method === 'Runtime.consoleAPICalled') {
      logs.push(message.params.args.map(a => a.value ?? a.description ?? '').join(' '));
    } else if (message.method === 'Runtime.exceptionThrown') {
      logs.push('EXCEPTION ' + JSON.stringify(message.params.exceptionDetails));
    }
  });
  function send(method, params = {}, sessionId) {
    const requestId = ++id;
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => {
        pending.delete(requestId);
        reject(new Error(`CDP timeout: ${method}`));
      }, 45000);
      pending.set(requestId, { resolve, reject, timer });
      ws.send(JSON.stringify({ id: requestId, method, params, sessionId }));
    });
  }
  const { targetId } = await send('Target.createTarget', { url: 'about:blank' });
  const { sessionId } = await send('Target.attachToTarget', { targetId, flatten: true });
  const S = (method, params) => send(method, params, sessionId);
  await S('Page.enable');
  await S('Runtime.enable');
  await S('Emulation.setDeviceMetricsOverride', { width: 390, height: 844, deviceScaleFactor: 3, mobile: true });
  await S('Emulation.setTouchEmulationEnabled', { enabled: true, maxTouchPoints: 5 });
  await S('Page.addScriptToEvaluateOnNewDocument', { source: `
    window.audioAllocations = [];
    const create = BaseAudioContext.prototype.createBuffer;
    BaseAudioContext.prototype.createBuffer = function(channels, frames, rate) {
      window.audioAllocations.push({channels, frames, rate, seconds: frames/rate, bytes: channels*frames*4});
      return create.call(this, channels, frames, rate);
    };
    window.contextLost = false;
    document.addEventListener('webglcontextlost', () => window.contextLost = true, true);
  ` });
  const evaluate = async expression => {
    const result = await S('Runtime.evaluate', { expression, returnByValue: true });
    if (result.exceptionDetails) throw new Error(JSON.stringify(result.exceptionDetails));
    return result.result.value;
  };
  const started = Date.now();
  await S('Page.navigate', { url });
  let ready = false;
  for (let i = 0; i < 60; i++) {
    await sleep(1000);
    ready = await evaluate(`(() => {
      const s = document.getElementById('status'), c = document.querySelector('canvas');
      return Boolean(c && c.width > 0 && (!s || getComputedStyle(s).display === 'none'));
    })()`);
    if (ready) break;
    if (i % 10 === 9) console.log('Waiting for title:', i + 1, 'polls', logs.slice(-3));
  }
  if (!ready) {
    const diagnostic = await evaluate(`({audio: window.audioAllocations, status: document.getElementById('status')?.textContent, body: document.body.innerText})`);
    writeFileSync(`${out}.json`, JSON.stringify({ diagnostic, logs }, null, 2));
    console.log(JSON.stringify({ diagnostic, logs }, null, 2));
  }
  assert(ready, 'Title must finish loading');
  const titleSeconds = (Date.now() - started) / 1000;
  await sleep(2000);
  async function screenshot(suffix) {
    const { data } = await S('Page.captureScreenshot', { format: 'png' });
    writeFileSync(`${out}-${suffix}.png`, Buffer.from(data, 'base64'));
  }
  if (process.argv.includes('--language-check')) {
    async function tap(x, y) {
      await S('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x, y, id: 0 }] });
      await S('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
      await sleep(300);
    }
    async function chooseLanguage(locale) {
      // Godot's portrait viewport is 640 logical pixels wide; CDP uses CSS pixels.
      const scale = 390 / 640;
      await tap(577 * scale, 30 * scale);
      await screenshot(`menu-${locale}`);
      await tap(195, 422 + (locale === 'en' ? 26 : -38) * scale);
      assert.equal(await evaluate(`localStorage.getItem('yongan.language')`), locale, 'Language button saves preference');
      await S('Page.reload', { ignoreCache: true });
      await sleep(2000);
      let loaded = false;
      for (let i = 0; i < 30; i++) {
        loaded = await evaluate(`Boolean(document.querySelector('canvas') && !document.getElementById('status'))`);
        if (loaded) break;
        await sleep(1000);
      }
      assert(loaded, 'Reload with saved language finishes');
      assert.equal(await evaluate(`localStorage.getItem('yongan.language')`), locale, 'Language persists on reload');
      await sleep(1800);
      assert.equal(await evaluate('document.title'), locale === 'en' ? 'Yongan Adventure' : '永安探險記', 'Saved language is applied to the running game');
      await screenshot(`${locale}-title`);
    }
    await chooseLanguage('zh_Hant');
    await chooseLanguage('en');
    console.log('PASS: Chinese and English selected through touch UI and persisted through reload');
  }
  await screenshot('title');
  await S('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: 195, y: 420, id: 0 }] });
  await S('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
  await sleep(8000);
  await screenshot('town');
  if (process.argv.includes('--adventure-check')) {
    const readSave = () => evaluate("JSON.parse(localStorage.getItem('yongan.adventure.v1'))");
    const original = await readSave();
    assert.equal(original.version, 1, 'New journey creates a versioned save');
    await S('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: 215, y: 422, id: 0 }] });
    await S('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
    await sleep(1600);
    const checkpoint = await readSave();
    assert.equal(checkpoint.flags.tutorial_walked, true, 'Walking lesson is saved');
    assert.deepEqual(checkpoint.position, [416, 704], 'Safe destination is saved');
    await screenshot('tutorial-step2');
    await S('Page.reload', { ignoreCache: true });
    await sleep(5000);
    assert.equal(await evaluate("Boolean(document.querySelector('canvas') && !document.getElementById('status'))"), true);
    await screenshot('continue-title');
    assert.deepEqual(await readSave(), checkpoint, 'Title does not overwrite saved progress');
    await S('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: 195, y: 768, id: 0 }] });
    await S('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
    await sleep(2200);
    await screenshot('continued-town');
    assert.deepEqual((await readSave()).position, [416, 704], 'Continue restores the safe position');
    assert.equal((await readSave()).flags.tutorial_walked, true, 'Continue retains completed lesson');
    console.log('PASS: real web save, reload, continue and tutorial progress');
    await evaluate("window.originalStorageSet = Storage.prototype.setItem; Storage.prototype.setItem = function() { throw new DOMException('Test quota failure', 'QuotaExceededError'); }");
    await S('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: 195, y: 442, id: 0 }] });
    await S('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
    await sleep(1800);
    assert.deepEqual((await readSave()).position, [416, 704], 'Failed write preserves the last valid save');
    await screenshot('save-unavailable');
    await evaluate('Storage.prototype.setItem = window.originalStorageSet');
    await sleep(1800);
    assert.deepEqual((await readSave()).position, [416, 736], 'Autosave retries successfully after storage recovers');
    console.log('PASS: storage failure preserves checkpoint and recovers');
  }
  if (process.argv.includes('--tap-check')) {
    // Coco's visible shell in the initial portrait camera, above its foot origin.
    await S('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: 255, y: 407, id: 0 }] });
    await S('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
    await sleep(2500);
    await screenshot('tap-coco-dialogue');
    if (process.argv.includes('--dialogue-tap-check')) {
      async function tapDialogue() {
        // Right paper margin remains outside the answer buttons when they appear.
        await S('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: 375, y: 650, id: 0 }] });
        await S('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
        await sleep(250);
      }
      await tapDialogue();
      await screenshot('dialogue-revealed');
      await tapDialogue();
      await tapDialogue();
      await sleep(700);
      await screenshot('dialogue-choices');
      await S('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: 210, y: 650, id: 0 }] });
      await S('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
      await sleep(1600);
      await screenshot('dialogue-answer');
    }
  }
  const state = await evaluate(`({audio: window.audioAllocations, contextLost: window.contextLost,
    canvas: {width: document.querySelector('canvas').width, height: document.querySelector('canvas').height}})`);
  const errors = logs.filter(line => /SCRIPT ERROR|EXCEPTION|ERROR:|Aborted\(|out of memory/i.test(line));
  const report = { emulation: 'Desktop Chromium, 390x844 touch, DPR 3; not real iPhone', titleSeconds, ...state, errors, logs };
  writeFileSync(`${out}.json`, JSON.stringify(report, null, 2) + '\n');
  console.log(JSON.stringify({ titleSeconds, ...state, errors }, null, 2));
  assert.equal(state.contextLost, false, 'WebGL context must survive title and town');
  assert.equal(errors.length, 0, 'No engine/runtime errors');
  if (!baseline) assert(state.audio.every(a => a.seconds < 30), 'BGM must never allocate a whole long-track Web Audio sample');
} finally {
  ws?.close();
  chrome.kill();
  await new Promise(resolve => chrome.once('exit', resolve));
  rmSync(profile, { recursive: true, force: true });
}
