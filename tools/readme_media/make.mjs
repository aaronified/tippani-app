// Dresses the frames the screenshots test writes (build/frames/<name>/NN.png) in a Samsung Galaxy S25 Ultra with the
// appscreen tool (https://github.com/yuzu-hub/appscreen, MIT), driven in a headless browser, and joins them into the
// GIFs the README shows. Needs Node with `playwright`, `ffmpeg`, and a checkout of appscreen:
//
//   TIPPANI_SCREENSHOTS=1 flutter test test/screenshots_test.dart --plain-name frames
//   git clone --depth 1 https://github.com/yuzu-hub/appscreen /tmp/appscreen
//   node tools/readme_media/make.mjs /tmp/appscreen
//
// appscreen is a web page: this serves it from the checkout on 127.0.0.1, and the page's three.js comes from a CDN (jsDelivr; cdnjs's copy is
// answered from jsDelivr too), and its Google Fonts are not fetched.
//
// The frames arrive with Android's status bar and gesture handle already on them (test/support/system_bars.dart):
// appscreen has no system bars of its own to switch on, and no hand to hold the phone. So the hero is not appscreen's:
// it is a photograph of a phone in a hand (hand.jpg, CC0, credited in docs/screenshots/CREDITS.md) with the hero frame
// laid over the phone's screen, corner to corner, in the same headless browser.
import { createRequire } from 'node:module';
import { execFileSync } from 'node:child_process';
import { createServer } from 'node:http';
import { createReadStream, existsSync, mkdirSync, readFileSync, readdirSync, statSync } from 'node:fs';
import { extname, join, resolve } from 'node:path';
import https from 'node:https';

const { chromium } = createRequire(import.meta.url)('playwright');
const root = resolve(process.argv[2] ?? '/tmp/appscreen');
const repo = resolve(import.meta.dirname, '../..');
const frames = join(repo, 'build/frames');
const out = join(repo, 'docs/screenshots');
const work = join(repo, 'build/dressed');

// background gradient (the app's own dark brown to its accent), the caption, and which size appscreen exports
const gradient = ['#1b1210', '#7a3b2c'];
const jobs = [
  { name: 'library', size: 'android-phone-hd', headline: 'Your whole library', width: 360, fps: 6 },
  { name: 'listen', size: 'android-phone-hd', headline: 'Listen, anywhere', width: 360, fps: 4 },
  { name: 'quotes', size: 'android-phone-hd', headline: 'Every highlight of a work', width: 360, fps: 5 },
];

const types = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.png': 'image/png', '.svg': 'image/svg+xml', '.glb': 'model/gltf-binary', '.json': 'application/json' };
const server = createServer((req, res) => {
  const f = join(root, decodeURIComponent(req.url.split('?')[0]).replace(/^\/$/, '/index.html'));
  if (!f.startsWith(root) || !existsSync(f) || statSync(f).isDirectory()) { res.writeHead(404).end(); return; }
  res.writeHead(200, { 'content-type': types[extname(f)] ?? 'application/octet-stream' });
  createReadStream(f).pipe(res);
});
await new Promise((ok) => server.listen(0, '127.0.0.1', ok));
const port = server.address().port;

const get = (u) => new Promise((ok, no) => https.get(u, (r) => { const c = []; r.on('data', (d) => c.push(d)); r.on('end', () => ok(Buffer.concat(c))); }).on('error', no));
const three = await get('https://cdn.jsdelivr.net/npm/three@0.128.0/build/three.min.js');
const browser = await chromium.launch({ args: ['--no-sandbox', '--use-gl=swiftshader', '--enable-unsafe-swiftshader'] });

async function dress(job) {
  const dir = join(frames, job.source ?? job.name);
  const files = readdirSync(dir).filter((f) => f.endsWith('.png')).sort().map((f) => join(dir, f));
  const dest = join(work, job.name);
  mkdirSync(dest, { recursive: true });
  const ctx = await browser.newContext({ viewport: { width: 1500, height: 950 }, acceptDownloads: true });
  const p = await ctx.newPage();
  await p.route(/cdnjs\.cloudflare\.com.*three\.min\.js/, (r) => r.fulfill({ body: three, contentType: 'application/javascript' }));
  await p.route(/fonts\.(googleapis|gstatic)|unpkg/, (r) => r.abort());
  await p.goto(`http://127.0.0.1:${port}/index.html`);
  await p.waitForTimeout(2000);
  await p.setInputFiles('#file-input', files);
  await p.waitForTimeout(2000 + files.length * 150);
  const pick = (sel) => p.dispatchEvent(sel, 'click');
  // the size
  await pick('#output-size-trigger');
  await pick(`#output-size-menu [data-device="${job.size}"]`);
  // the device: 3D, the Samsung
  await pick('[data-tab="screenshot"]');
  await pick('#device-type-selector [data-type="3d"]');
  await p.waitForTimeout(800);
  await pick('#device-3d-selector [data-model="samsung"]');
  if (job.rotateY) {
    await p.$eval('#rotation-3d-y', (el, v) => { el.value = v; el.dispatchEvent(new Event('input', { bubbles: true })); }, String(job.rotateY));
  }
  for (const [id, v] of Object.entries(job.set ?? {})) {
    await pick(/^(headline|text)/.test(id) ? '[data-tab="text"]' : '[data-tab="screenshot"]');
    await p.$eval(`#${id}`, (el, x) => { el.value = x; el.dispatchEvent(new Event('input', { bubbles: true })); el.dispatchEvent(new Event('change', { bubbles: true })); }, String(v));
  }
  // the background
  await pick('[data-tab="background"]');
  const colours = await p.$$('#gradient-stops input[type="color"]');
  for (const [i, c] of gradient.entries()) {
    await colours[i].evaluate((el, v) => { el.value = v; el.dispatchEvent(new Event('input', { bubbles: true })); el.dispatchEvent(new Event('change', { bubbles: true })); }, c);
  }
  if (job.noText) {
    await pick('[data-tab="text"]');
    await pick('#headline-toggle');
  }
  // the caption, on every frame
  await pick('[data-tab="text"]');
  await p.evaluate(() => { showApplyStyleModal(0); });
  await p.click('#apply-style-confirm');
  const items = await p.$$('.screenshot-item');
  for (let i = 0; i < items.length; i++) {
    await (await p.$$('.screenshot-item'))[i].click();
    if (!job.noText) await p.fill('#headline-text', job.headline);
    await p.waitForTimeout(250);
    const [dl] = await Promise.all([p.waitForEvent('download'), p.click('#export-current')]);
    await dl.saveAs(join(dest, `${String(i).padStart(2, '0')}.png`));
  }
  await ctx.close();
  return dest;
}

// The hero: hand.jpg with build/frames/hero/00.png over the screen of the phone in it, the words beside it.
// `screen` is where the four corners of that phone's display are in the photograph (as taken, 1280 wide; hand.jpg is
// kept at 960), clockwise from the top left; the frame is drawn through the one perspective that puts its corners there.
const photo = { file: join(import.meta.dirname, 'hand.jpg'), width: 1280, height: 1707, kept: 960,
  screen: [[435.6, 351], [978.3, 355], [926.5, 1364], [443.4, 1345]] };

// The CSS matrix3d that takes a w by h box (origin at its top left) to the quadrilateral q.
function quadMatrix(w, h, q) {
  const [[x0, y0], [x1, y1], [x2, y2], [x3, y3]] = q;
  const dx1 = x1 - x2, dx2 = x3 - x2, dx3 = x0 - x1 + x2 - x3;
  const dy1 = y1 - y2, dy2 = y3 - y2, dy3 = y0 - y1 + y2 - y3;
  const det = dx1 * dy2 - dx2 * dy1;
  const g = (dx3 * dy2 - dx2 * dy3) / det, k = (dx1 * dy3 - dx3 * dy1) / det;
  const a = x1 - x0 + g * x1, b = x3 - x0 + k * x3, d = y1 - y0 + g * y1, e = y3 - y0 + k * y3;
  // unit square to q, then the box to the unit square
  return `matrix3d(${a / w},${d / w},0,${g / w}, ${b / h},${e / h},0,${k / h}, 0,0,1,0, ${x0},${y0},0,1)`;
}

async function hero() {
  const frame = join(frames, 'hero/00.png');
  if (!existsSync(frame)) { console.log('no frame for hero'); return; }
  const uri = (f, type) => `data:${type};base64,${readFileSync(f).toString('base64')}`;
  const [fw, fh] = [412, 806];
  const scale = 0.62, top = -125, W = 1440, H = 810;
  const left = W - photo.width * scale;
  // eased (smoothstep) ramps in and out, so the photo melts into the background on both sides instead of showing a band or a cut
  const ramp = (from, to, up) => Array.from({ length: 17 }, (_, i) => { const t = i / 16, v = t * t * (3 - 2 * t);
    return `rgba(0,0,0,${(up ? v : 1 - v).toFixed(3)}) ${(from + (to - from) * t).toFixed(1)}%`; }).join(',');
  const fade = `linear-gradient(90deg, ${ramp(0, 30, true)}, ${ramp(80, 100, false)})`;
  const html = `<!doctype html><style>
    @font-face { font-family: Inter; src: url(${uri(join(repo, 'assets/fonts/Inter.ttf'), 'font/ttf')}); font-weight: 100 900; }
    body { margin: 0; width: ${W}px; height: ${H}px; overflow: hidden; position: relative; font-family: Inter; color: #fff;
      background: linear-gradient(135deg, ${gradient[0]}, ${gradient[1]}); }
    .photo { position: absolute; left: ${left}px; top: ${top}px; width: ${photo.width}px; height: ${photo.height}px;
      transform-origin: 0 0; transform: scale(${scale});
      -webkit-mask-image: ${fade}; mask-image: ${fade}; }
    .photo > img { position: absolute; left: 0; top: 0; width: 100%; height: 100%; }
    .photo > .screen { width: ${fw}px; height: ${fh}px; transform-origin: 0 0; border-radius: 26px;
      transform: ${quadMatrix(fw, fh, photo.screen)}; }
    /* the room behind the hand, turned down so the phone is what is looked at */
    .dim { position: absolute; inset: 0; background: radial-gradient(ellipse 46% 78% at ${left + 700 * scale}px 52%, transparent 55%, rgba(27,18,16,.78) 100%); }
    h1 { position: absolute; left: 96px; top: 200px; margin: 0; font-size: 128px; font-weight: 700; letter-spacing: -3px; }
    p { position: absolute; left: 100px; top: 392px; margin: 0; font-size: 46px; line-height: 64px; font-weight: 500; opacity: .92; }
  </style>
  <div class="photo"><img src="${uri(photo.file, 'image/jpeg')}"><img class="screen" src="${uri(frame, 'image/png')}"></div>
  <div class="dim"></div>
  <h1>Tippani</h1><p>Your highlights,<br>quotes and notes,<br>in your pocket.</p>`;
  const ctx = await browser.newContext({ viewport: { width: W, height: H } });
  const p = await ctx.newPage();
  await p.setContent(html);
  await p.evaluate(() => document.fonts.ready);
  await p.waitForTimeout(300);
  const file = join(out, 'hero.jpg');
  await p.screenshot({ path: file, type: 'jpeg', quality: 84 });
  await ctx.close();
  console.log('wrote', file, statSync(file).size);
}

mkdirSync(out, { recursive: true });
if (!process.env.JOB || process.env.JOB === 'hero') await hero();
for (const job of jobs.filter((j) => !process.env.JOB || j.name === process.env.JOB)) {
  if (!existsSync(join(frames, job.source ?? job.name))) { console.log(`no frames for ${job.name}`); continue; }
  const dest = await dress(job);
  const gif = join(out, `${job.name}.gif`);
  execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-framerate', String(job.fps), '-i', join(dest, '%02d.png'),
    '-vf', `scale=${job.width}:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=128[p];[b][p]paletteuse=dither=bayer:bayer_scale=4`, '-loop', '0', gif]);
  console.log('wrote', gif, statSync(gif).size);
}
await browser.close();
server.close();
