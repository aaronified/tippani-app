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
// appscreen has no system bars of its own to switch on. The hero is a still of the phone lying on a desk: appscreen's
// 3D device tilted, on desk.jpg, as the GIFs are (drawn by desk.py, so it carries no licence).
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
  { name: 'hero', source: 'hero', custom: [2160, 810], noText: true, rotateX: -38, rotateY: 0, rotateZ: 14, set: { 'screenshot-scale': 78, 'screenshot-y': 66, 'screenshot-x': 70 },
    headline: 'Tippani', still: true },
  { name: 'quotes', size: 'android-phone-hd', headline: 'Every highlight of a work', width: 360, fps: 5 },
];

// every picture lies on the same desk
for (const j of jobs) j.bgImage ??= join(import.meta.dirname, 'desk.jpg');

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
  await pick(`#output-size-menu [data-device="${job.custom ? 'custom' : job.size}"]`);
  if (job.custom) {
    await p.fill('#custom-width', String(job.custom[0]));
    await p.fill('#custom-height', String(job.custom[1]));
    await p.dispatchEvent('#custom-height', 'change');
  }
  // the device: 3D, the Samsung
  await pick('[data-tab="screenshot"]');
  await pick('#device-type-selector [data-type="3d"]');
  await p.waitForTimeout(800);
  await pick('#device-3d-selector [data-model="samsung"]');
  for (const [axis, v] of [['x', job.rotateX], ['y', job.rotateY], ['z', job.rotateZ]]) {
    if (!v) continue;
    await p.$eval(`#rotation-3d-${axis}`, (el, v) => { el.value = v; el.dispatchEvent(new Event('input', { bubbles: true })); }, String(v));
  }
  for (const [id, v] of Object.entries(job.set ?? {})) {
    await pick(/^(headline|text)/.test(id) ? '[data-tab="text"]' : '[data-tab="screenshot"]');
    await p.$eval(`#${id}`, (el, x) => { el.value = x; el.dispatchEvent(new Event('input', { bubbles: true })); el.dispatchEvent(new Event('change', { bubbles: true })); }, String(v));
  }
  // the background
  await pick('[data-tab="background"]');
  if (job.bgImage) {
    await pick('#bg-type-selector [data-type="image"]');
    await p.setInputFiles('#bg-image-input', job.bgImage);
    await p.waitForTimeout(800);
  }
  const colours = job.bgImage ? [] : await p.$$('#gradient-stops input[type="color"]');
  for (const [i, c] of gradient.entries()) {
    if (!colours[i]) continue;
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

mkdirSync(out, { recursive: true });
for (const job of jobs.filter((j) => !process.env.JOB || j.name === process.env.JOB)) {
  if (!existsSync(join(frames, job.source ?? job.name))) { console.log(`no frames for ${job.name}`); continue; }
  const dest = await dress(job);
  if (job.still) {
    // appscreen centres the phone and has no sideways text, so it draws a canvas half as wide again; the left 1440 pixels
    // put the phone on the right, and the words go on the left over the same desk
    const jpg = join(out, `${job.name}.jpg`);
    const wide = `data:image/png;base64,${readFileSync(join(dest, '00.png')).toString('base64')}`;
    const font = `data:font/ttf;base64,${readFileSync(join(repo, 'assets/fonts/Inter.ttf')).toString('base64')}`;
    const page = await browser.newPage({ viewport: { width: 1440, height: 810 } });
    await page.setContent(`<!doctype html><style>
      @font-face { font-family: Inter; src: url(${font}); font-weight: 100 900; }
      body { margin: 0; width: 1440px; height: 810px; overflow: hidden; position: relative; font-family: Inter; color: #fff; background: #1b1210; }
      img { position: absolute; left: 0; top: 0; width: 2160px; height: 810px; }
      h1 { position: absolute; left: 96px; top: 200px; margin: 0; font-size: 128px; font-weight: 700; letter-spacing: -3px; }
      p { position: absolute; left: 100px; top: 392px; margin: 0; font-size: 46px; line-height: 64px; font-weight: 500; opacity: .92; }
    </style><img src="${wide}"><h1>Tippani</h1><p>Your highlights,<br>quotes and notes,<br>in your pocket.</p>`);
    await page.evaluate(() => document.fonts.ready);
    await page.screenshot({ path: jpg, type: 'jpeg', quality: 86 });
    await page.close();
    console.log('wrote', jpg, statSync(jpg).size);
    continue;
  }
  const gif = join(out, `${job.name}.gif`);
  execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-framerate', String(job.fps), '-i', join(dest, '%02d.png'),
    '-vf', `scale=${job.width}:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=128[p];[b][p]paletteuse=dither=bayer:bayer_scale=4`, '-loop', '0', gif]);
  console.log('wrote', gif, statSync(gif).size);
}
await browser.close();
server.close();
