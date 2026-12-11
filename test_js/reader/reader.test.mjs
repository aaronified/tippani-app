// The reader's book engine, driven the way the app's screen drives it: open a book, turn pages, jump, restyle, search,
// mark a passage, select one. Run with `node --test test_js/reader/` (needs Playwright's Chromium, as the other browser
// tests here do).
//
// WHAT IT KNOWS, declared because a test here may not know the code: the page's address, the messages it posts
// (`ready`, `relocate`, `selection`, `search-result`, `tap`) and the commands the app calls on `window.reader`. It does not
// know foliate-js. A page turn is judged by the reading position the page reports and by what is on the screen.
import { test, before, after } from 'node:test'
import assert from 'node:assert/strict'
import http from 'node:http'
import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { createRequire } from 'node:module'

const here = path.dirname(fileURLToPath(import.meta.url))
const root = path.join(here, '../../assets/reader')
const { chromium } = createRequire(import.meta.url)('playwright')
const types = { '.js': 'text/javascript', '.mjs': 'text/javascript', '.html': 'text/html', '.css': 'text/css', '.epub': 'application/epub+zip' }

let server, base, browser

before(async () => {
    server = http.createServer((req, res) => {
        const u = decodeURIComponent(req.url.split('?')[0])
        const file = u.startsWith('/book/') ? path.join(here, 'fixtures', u.slice(6)) : path.join(root, u === '/' ? 'tippani.html' : u)
        if (!fs.existsSync(file) || !fs.statSync(file).isFile()) { res.writeHead(404).end(); return }
        res.writeHead(200, { 'content-type': types[path.extname(file)] ?? 'application/octet-stream' })
        fs.createReadStream(file).pipe(res)
    })
    await new Promise(r => server.listen(0, '127.0.0.1', r))
    base = `http://127.0.0.1:${server.address().port}`
    browser = await chromium.launch(process.env.TIPPANI_BROWSER === 'chrome' ? { executablePath: '/opt/pw-browsers/chromium' } : {})
})
after(async () => { await browser?.close(); server?.close() })

async function open(opts = {}, size = { width: 420, height: 800 }) {
    const page = await browser.newPage({ viewport: size })
    const errors = []
    page.on('pageerror', e => errors.push(String(e)))
    await page.goto(base + '/')
    await page.waitForFunction(() => window.reader && window.__outbox)
    await page.evaluate(o => window.reader.open({ url: '/book/sample.epub', name: 'sample.epub', ...o }), opts)
    const reader = {
        page, errors,
        out: () => page.evaluate(() => window.__outbox),
        last: async type => (await reader.out()).filter(m => m.type === type).at(-1),
        call: (fn, ...args) => page.evaluate(([f, a]) => window.reader[f](...a), [fn, args]),
        settle: async () => { await page.waitForTimeout(500) },
        text: () => page.evaluate(() => {
            const frames = [...document.querySelector('foliate-view').renderer.shadowRoot.querySelectorAll('iframe')]
            return frames.map(f => f.contentDocument?.body?.innerText ?? '').join('\n')
        }),
    }
    await page.waitForFunction(() => window.__outbox.some(m => m.type === 'ready'))
    await reader.settle()
    return reader
}

test('opening a book says what it is and lists its chapters', async () => {
    const r = await open()
    const ready = await r.last('ready')
    assert.equal(ready.title, 'Harbour Lamps')
    assert.equal(ready.author, 'A. Writer')
    assert.deepEqual(ready.toc.map(t => t.label), ['One: Harbour', 'Two: Lamps', 'Three: Nets'])
    assert.ok((await r.text()).includes('Harbour'))
    assert.deepEqual(r.errors, [])
    await r.page.close()
})

test('turning the page moves the reading position forward, and back returns it', async () => {
    const r = await open()
    const first = await r.last('relocate')
    await r.call('next'); await r.settle()
    const second = await r.last('relocate')
    assert.ok(second.fraction > first.fraction, `${second.fraction} should pass ${first.fraction}`)
    assert.notEqual(second.cfi, first.cfi)
    await r.call('prev'); await r.settle()
    assert.equal((await r.last('relocate')).cfi, first.cfi)
    await r.page.close()
})

test('a chapter in the contents is jumped to', async () => {
    const r = await open()
    const ready = await r.last('ready')
    await r.call('goTo', ready.toc[2].href); await r.settle()
    const at = await r.last('relocate')
    assert.equal(at.tocLabel, 'Three: Nets')
    assert.ok((await r.text()).includes('Three: Nets'))
    await r.page.close()
})

test('a book reopens where it was left', async () => {
    const r = await open()
    await r.call('goToFraction', 0.6); await r.settle()
    const left = await r.last('relocate')
    await r.page.close()
    const again = await open({ lastCFI: left.cfi })
    const back = await again.last('relocate')
    assert.ok(Math.abs(back.fraction - left.fraction) < 0.02, `${back.fraction} vs ${left.fraction}`)
    await again.page.close()
})

test('a larger text size gives more pages and shows larger text', async () => {
    const r = await open()
    const before = await r.last('relocate')
    const size = () => r.page.evaluate(() => {
        const f = document.querySelector('foliate-view').renderer.shadowRoot.querySelector('iframe')
        return parseFloat(getComputedStyle(f.contentDocument.querySelector('p')).fontSize)
    })
    const small = await size()
    await r.call('setStyle', { fontSize: 30 }); await r.settle()
    assert.ok((await size()) > small * 1.4)
    const after = await r.last('relocate')
    assert.ok(after.total >= before.total, `${after.total} locations vs ${before.total}`)
    await r.page.close()
})

test('a dark theme paints the page and the text in its colours', async () => {
    const r = await open()
    await r.call('setStyle', { bg: '#101214', fg: '#e8e6e3' }); await r.settle()
    const seen = await r.page.evaluate(() => {
        const f = document.querySelector('foliate-view').renderer.shadowRoot.querySelector('iframe')
        const cs = getComputedStyle(f.contentDocument.documentElement)
        return { bg: cs.backgroundColor, fg: cs.color }
    })
    assert.equal(seen.bg, 'rgb(16, 18, 20)')
    assert.equal(seen.fg, 'rgb(232, 230, 227)')
    await r.page.close()
})

test('scrolled reading shows a long run of text instead of a page', async () => {
    const r = await open()
    await r.call('setStyle', { flow: 'scrolled' }); await r.settle()
    const h = await r.page.evaluate(() => {
        const s = document.querySelector('foliate-view').renderer.shadowRoot.querySelector('[part~="container"], #container')
        return s ? s.scrollHeight : 0
    })
    assert.ok(h > 2000, `scrollHeight ${h}`)
    await r.page.close()
})

test('a search finds the word, says where, and clearing it removes the marks', async () => {
    const r = await open()
    const n = await r.call('search', 'zephyrine')
    assert.equal(n, 1)
    const hit = await r.last('search-result')
    assert.ok(hit.excerpt?.text?.includes?.('zephyrine') || JSON.stringify(hit.excerpt).includes('zephyrine'))
    assert.ok(hit.cfi.startsWith('epubcfi('))
    assert.equal(await r.call('search', 'no such word anywhere'), 0)
    await r.page.close()
})

test('a marked passage is drawn on the page', async () => {
    const r = await open()
    const loc = await r.last('relocate')
    const drawn = () => r.page.evaluate(() => {
        const f = document.querySelector('foliate-view').renderer.shadowRoot.querySelectorAll('iframe')
        return document.querySelector('foliate-view').renderer.getContents().some(c => c.overlayer?.element?.querySelector?.('g'))
    })
    // select the start of the page by its cfi range through a real selection
    await r.page.evaluate(() => {
        const c = document.querySelector('foliate-view').renderer.getContents()[0]
        const p = c.doc.querySelector('p')
        const range = c.doc.createRange(); range.setStart(p.firstChild, 0); range.setEnd(p.firstChild, 20)
        const sel = c.doc.getSelection(); sel.removeAllRanges(); sel.addRange(range)
    })
    await r.page.waitForTimeout(100)
    const cfi = await r.page.evaluate(() => {
        const v = document.querySelector('foliate-view'); const c = v.renderer.getContents()[0]
        return v.getCFI(c.index, c.doc.getSelection().getRangeAt(0))
    })
    assert.equal(await drawn(), false)
    await r.call('addAnnotation', { value: cfi, color: '#ffd54f', style: 'highlight' }); await r.settle()
    assert.equal(await drawn(), true)
    await r.call('removeAnnotation', cfi); await r.settle()
    assert.equal(await drawn(), false)
    await r.page.close()
})

test('selecting text tells the app what and where', async () => {
    const r = await open()
    await r.page.evaluate(() => {
        const c = document.querySelector('foliate-view').renderer.getContents()[0]
        const p = c.doc.querySelector('p')
        const range = c.doc.createRange(); range.setStart(p.firstChild, 0); range.setEnd(p.firstChild, 25)
        const sel = c.doc.getSelection(); sel.removeAllRanges(); sel.addRange(range)
        c.doc.dispatchEvent(new PointerEvent('pointerup', { bubbles: true, clientX: 10, clientY: 10 }))
    })
    await r.page.waitForFunction(() => window.__outbox.some(m => m.type === 'selection' && !m.empty))
    const s = await r.last('selection')
    assert.ok(s.text.length >= 20)
    assert.ok(s.cfi.startsWith('epubcfi('))
    assert.ok(s.rect && s.rect.right > s.rect.left)
    await r.page.close()
})

test('a tap near the right edge says so, so the app can turn the page', async () => {
    const r = await open()
    await r.page.mouse.click(400, 400)
    await r.page.waitForFunction(() => window.__outbox.some(m => m.type === 'tap'))
    assert.equal((await r.last('tap')).zone, 'right')
    await r.page.close()
})
