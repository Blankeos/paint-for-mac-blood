// The steps of new.txt, for the page of the old app. Counts the script's own work for each picture: the handler of the event and
// what it does before the next picture. Styling, layout, painting and WebKit's other processes come on top of that and are not in it.
const out = [];
const real = window.requestAnimationFrame.bind(window);
let work = 0;
window.requestAnimationFrame = (f) => real((t) => { const s = performance.now(); f(t); work += performance.now() - s; });
const png = [];
const toBlob = HTMLCanvasElement.prototype.toBlob;
HTMLCanvasElement.prototype.toBlob = function (f, ...rest) { const s = performance.now(); return toBlob.call(this, (b) => { png.push(performance.now() - s); f(b); }, ...rest); };
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
const frame = () => new Promise((r) => real(() => real(r)));
const canvas = () => document.querySelector('.paint-canvas');
const point = (type, x, y) => (window.held && window.held.isConnected && type !== 'pointerdown' ? window.held : (window.held = document.elementFromPoint(x, y))).dispatchEvent(new PointerEvent(type, { clientX: x, clientY: y, button: 0, buttons: type === 'pointerup' ? 0 : 1, pointerId: 1, bubbles: true, cancelable: true }));
const key = (k, more = {}) => document.body.dispatchEvent(new KeyboardEvent('keydown', { key: k, bubbles: true, cancelable: true, ...more }));
const drag = async (...p) => { point('pointerdown', ...p[0]); for (const q of p.slice(1)) { point('pointermove', ...q); await frame(); } point('pointerup', ...p.at(-1)); await frame(); };
const press = async (sel) => { document.querySelector(sel).click(); await wait(120); };
const wheel = (dx, dy, ctrlKey) => canvas().dispatchEvent(new WheelEvent('wheel', { deltaX: dx, deltaY: dy, ctrlKey, clientX: 610, clientY: 500, bubbles: true, cancelable: true }));
const worked = () => webkit.messageHandlers.work.postMessage(0);
const say = (name, took, cpu) => { took.sort((a, b) => a - b); const n = took.length, us = (x) => Math.round(x * 1000); out.push(`${name} n=${n} mean=${us(took.reduce((a, b) => a + b, 0) / n)} median=${us(took[n >> 1])} p95=${us(took[Math.floor(n * 0.95)])} worst=${us(took[n - 1])}${cpu ? ' cpu=' + Math.round(cpu / n) : ''}`); };
async function glide(name, n, step) {
  const took = [], from = await worked();
  for (let i = 0; i < n; i++) { work = 0; const s = performance.now(); step(i); const own = performance.now() - s; await frame(); took.push(own + work); }
  say(name, took, (await worked()) - from);
}
const stroke = (i) => point('pointermove', 610 + Math.sin(i * 0.11) * 160, 500 + Math.cos(i * 0.11 * 0.7) * 120);
const zoom = (i) => wheel(0, i % 60 < 30 ? -11.82 : 11.82, true);
async function round(size, strokes, times, pngs) {
  key('b'); await wait(300);
  point('pointerdown', 610, 500); await glide(`${size}-stroke`, strokes, stroke); point('pointerup', 610, 500); await wait(500);
  await glide(`${size}-scroll`, 120, () => wheel(-2, -3, false)); key('0', { metaKey: true }); await wait(100);
  await glide(`${size}-zoom`, 120, zoom); key('0', { metaKey: true }); await wait(100);
  key('g'); await wait(100);
  const r = canvas().getBoundingClientRect();
  // The corner of the paper, wherever it is: the first colour that is not the desk's, along the diagonal of what fits.
  const [px, py] = window.corner;
  await glide(`${size}-fill`, times, (i) => { document.querySelectorAll('.swatch')[i % 2 ? 6 : 4].click(); point('pointerdown', px, py); point('pointerup', px, py); });
  await glide(`${size}-undo`, times, (i) => key('z', { metaKey: true, shiftKey: i % 2 === 1 }));
  await glide(`${size}-rotate`, times, () => document.querySelector('[aria-label="Rotate image right"]').click());
  // The page writes a PNG by itself after every change, to show its size. That is the time taken here.
  png.length = 0;
  for (let i = 0; i < pngs; i++) { key('z', { metaKey: true, shiftKey: i % 2 === 1 }); const had = png.length; for (let k = 0; k < 200 && png.length === had; k++) await wait(10); }
  say(`${size}-png`, [...png]);
}
window.corner = [162, 250];
await round('small', 120, 40, 20);
key('n', { metaKey: true }); await wait(300);
const fields = document.querySelectorAll('.text-input');
for (const [f, v] of [[fields[0], '3000'], [fields[1], '2000']]) { f.value = v; f.dispatchEvent(new InputEvent('input', { bubbles: true })); }
await wait(100); await press('.btn-primary'); await wait(500);
key('b'); await drag([300, 400], [500, 500], [700, 420]);
for (let i = 1; i < 4; i++) { await press('[aria-label="Add layer"]'); await drag([300, 400 + 20 * i], [500, 500 + 20 * i], [700, 420 + 20 * i]); }
await wait(500);
out.push(document.querySelector('.statusbar, footer')?.innerText.replace(/\s+/g, ' ') + ' layers=' + document.querySelectorAll('.layer-row').length + ' clock=' + crossOriginIsolated);
window.corner = [162, 262];
if (window.only !== 'layers') await round('large', 120, 12, 8);
return out.join('\n');
