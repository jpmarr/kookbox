// Drives a real (headed, GPU) Chrome over CDP for the FX spike.
// usage: node cdp.mjs <mode> <url> <out> [width height]
//   shot  – wait, screenshot to <out>.png
//   input – tap buttons, drag-scroll the queue, tap empty space; screenshots <out>-*.png
//   trace – record a DevTools timeline for 10 s; frame summary to <out>.json
//   bench – load with autorun and wait for the results POST (server writes the file)
import { spawn } from 'node:child_process';
import { mkdtempSync, writeFileSync, readdirSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const [mode, url, out, w = '430', h = '900'] = process.argv.slice(2);
const port = 9333;
const chrome = spawn('/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', [
  `--remote-debugging-port=${port}`,
  `--user-data-dir=${mkdtempSync(join(tmpdir(), 'fxchrome-'))}`,
  '--no-first-run', '--no-default-browser-check',
  '--disable-backgrounding-occluded-windows', '--disable-renderer-backgrounding',
  `--window-size=${w},${h}`, 'about:blank',
], { stdio: 'ignore' });

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let target;
for (let i = 0; i < 50 && !target; i++) {
  await sleep(200);
  try {
    const list = await (await fetch(`http://127.0.0.1:${port}/json`)).json();
    target = list.find((t) => t.type === 'page');
  } catch {}
}
const ws = new WebSocket(target.webSocketDebuggerUrl);
await new Promise((r) => ws.addEventListener('open', r));
let id = 0;
const pending = new Map();
const listeners = [];
const logs = [];
ws.addEventListener('message', (ev) => {
  const msg = JSON.parse(ev.data);
  if (msg.id && pending.has(msg.id)) {
    pending.get(msg.id)(msg);
    pending.delete(msg.id);
  } else if (msg.method) {
    if (msg.method === 'Runtime.consoleAPICalled')
      logs.push(`${msg.params.type}: ${msg.params.args.map((a) => a.value ?? a.description).join(' ')}`);
    if (msg.method === 'Runtime.exceptionThrown') logs.push(`exception: ${msg.params.exceptionDetails.text}`);
    if (msg.method === 'Log.entryAdded') logs.push(`${msg.params.entry.level}: ${msg.params.entry.text}`);
    listeners.forEach((l) => l(msg));
  }
});
const send = (method, params = {}) =>
  new Promise((resolve) => {
    const n = ++id;
    pending.set(n, resolve);
    ws.send(JSON.stringify({ id: n, method, params }));
  });

await send('Runtime.enable');
await send('Log.enable');
await send('Page.enable');
await send('Page.bringToFront');

const shot = async (file) => {
  const r = await send('Page.captureScreenshot', { format: 'png' });
  writeFileSync(file, Buffer.from(r.result.data, 'base64'));
};
const evaluate = async (expr) => (await send('Runtime.evaluate', { expression: expr, returnByValue: true })).result.result.value;
const mouse = (type, x, y) => send('Input.dispatchMouseEvent', { type, x, y, button: 'left', clickCount: 1 });
const tap = async (x, y) => {
  await mouse('mousePressed', x, y);
  await sleep(60);
  await mouse('mouseReleased', x, y);
  await sleep(250);
};

await send('Page.navigate', { url });
await sleep(7000);
const [vw, vh] = await evaluate('[innerWidth, innerHeight]');
const info = { mode, url, viewport: [vw, vh], crossOriginIsolated: await evaluate('crossOriginIsolated') };

if (mode === 'shot') {
  await shot(`${out}.png`);
} else if (mode === 'input') {
  await shot(`${out}-0-before.png`);
  const by = vh - 12 - 26;
  await tap(vw * 0.25, by);
  await tap(vw * 0.25, by);
  await tap(vw * 0.75, by);
  await mouse('mousePressed', vw / 2, vh * 0.6);
  for (let i = 1; i <= 10; i++) {
    await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x: vw / 2, y: vh * 0.6 - i * 25, button: 'left', buttons: 1 });
    await sleep(16);
  }
  await mouse('mouseReleased', vw / 2, vh * 0.6 - 250);
  await sleep(150);
  await shot(`${out}-1-after-drag.png`);
  await tap(vw / 2, vh * 0.45);
  await sleep(120);
  await shot(`${out}-2-burst.png`);
} else if (mode === 'trace') {
  const events = [];
  listeners.push((m) => {
    if (m.method === 'Tracing.dataCollected') events.push(...m.params.value);
  });
  const done = new Promise((r) => listeners.push((m) => m.method === 'Tracing.tracingComplete' && r()));
  await send('Tracing.start', {
    categories: 'devtools.timeline,disabled-by-default-devtools.timeline.frame,benchmark,cc',
    transferMode: 'ReportEvents',
  });
  await sleep(10000);
  await send('Tracing.end');
  await done;
  const count = (name) => events.filter((e) => e.name === name).length;
  const pipeline = events.filter((e) => e.name === 'PipelineReporter' && e.ph === 'b');
  const states = {};
  for (const e of pipeline) {
    const s = e.args?.chrome_frame_reporter?.state ?? 'unknown';
    states[s] = (states[s] ?? 0) + 1;
  }
  info.trace = {
    seconds: 10,
    pipelineReporterStates: states,
    droppedFrame: count('DroppedFrame'),
    beginFrame: count('BeginFrame'),
    drawFrame: count('DrawFrame'),
    events: events.length,
  };
} else if (mode === 'bench') {
  const dir = out;
  const before = new Set(readdirSync(dir));
  for (let i = 0; i < 400; i++) {
    await sleep(1000);
    const added = readdirSync(dir).filter((f) => !before.has(f));
    if (added.length) {
      info.results = added;
      break;
    }
  }
  await shot(join(dir, `${(info.results?.[0] ?? 'timeout').replace('.json', '')}.png`));
}

info.logs = logs;
console.log(JSON.stringify(info, null, 2));
if (mode === 'trace') writeFileSync(`${out}.json`, JSON.stringify(info, null, 2));
ws.close();
chrome.kill();
process.exit(0);
