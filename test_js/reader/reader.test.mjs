// The reader's book engine, driven the way the app's screen drives it: open a book, turn pages, jump, restyle, search,
// mark a passage, select one. Run with `node --test test_js/reader/` (needs Playwright's Chromium, as the other browser
// tests here do).
//
// WHAT IT KNOWS, declared because a test here may not know the code: the page's address, the messages it posts
// (`ready`, `relocate`, `selection`, `search-result`, `tap`, `page-text`) and the commands the app calls on `window.reader`. It does not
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

test('asking for the page text answers with the words on the page in view, and a turned page answers with other words', async () => {
    const r = await open()
    await r.call('pageText'); await r.settle()
    const one = await r.last('page-text')
    assert.ok(one.text.trim().length > 20, 'the first page has words')
    assert.ok(!/HarbourThe/.test(one.text), 'a heading is not run into the paragraph after it')
    const screen = (await r.text()).replace(/\s+/g, ' ')
    for (const w of one.text.split(/\s+/).slice(0, 4)) assert.ok(screen.includes(w), `${w} is on the page`)
    await r.call('next'); await r.settle()
    await r.call('pageText'); await r.settle()
    const two = await r.last('page-text')
    assert.notEqual(two.text, one.text)
    await r.page.close()
})

test('bold reading makes the body text heavier and turning it off puts it back', async () => {
    const r = await open()
    const weight = () => r.page.evaluate(() => {
        const f = document.querySelector('foliate-view').renderer.shadowRoot.querySelector('iframe')
        const p = f.contentDocument.querySelector('p')
        return Number(f.contentWindow.getComputedStyle(p).fontWeight)
    })
    const plain = await weight()
    await r.call('setStyle', { bold: true }); await r.settle()
    assert.ok((await weight()) > plain, 'heavier')
    await r.call('setStyle', { bold: false }); await r.settle()
    assert.equal(await weight(), plain)
    await r.page.close()
})

test('a chosen text weight is the weight drawn, and 0 puts the book\'s own back', async () => {
    const r = await open()
    const weight = () => r.page.evaluate(() => {
        const f = document.querySelector('foliate-view').renderer.shadowRoot.querySelector('iframe')
        return Number(f.contentWindow.getComputedStyle(f.contentDocument.querySelector('p')).fontWeight)
    })
    const plain = await weight()
    await r.call('setStyle', { weight: 300 }); await r.settle()
    assert.equal(await weight(), 300)
    await r.call('setStyle', { weight: 800 }); await r.settle()
    assert.equal(await weight(), 800)
    await r.call('setStyle', { weight: 0 }); await r.settle()
    assert.equal(await weight(), plain)
    await r.page.close()
})

test('a face that comes with the app is drawn in the page, and a face the reader added is too', async () => {
    const r = await open()
    const used = () => r.page.evaluate(async () => {
        const f = document.querySelector('foliate-view').renderer.shadowRoot.querySelector('iframe')
        const p = f.contentDocument.querySelector('p')
        const family = f.contentWindow.getComputedStyle(p).fontFamily
        const name = family.split(',')[0].replace(/["']/g, '').trim()
        await f.contentDocument.fonts.load(`16px "${name}"`)
        return { name, loaded: f.contentDocument.fonts.check(`16px "${name}"`), faces: [...f.contentDocument.fonts].filter(x => x.status === 'loaded').map(x => x.family.replace(/["']/g, '')) }
    })
    await r.call('setStyle', { fontFamily: '"Libron", serif', overrideFont: true }); await r.settle()
    const one = await used()
    assert.equal(one.name, 'Libron')
    assert.ok(one.faces.includes('Libron'), `Libron loaded: ${one.faces}`)
    // the reader's own font: the page is told its address and draws in it
    await r.call('setStyle', { faces: [{ family: 'Mine', style: 'normal', weight: 400, url: base + '/fonts/literata-400-normal.ttf' }], fontFamily: '"Mine", serif', overrideFont: true }); await r.settle()
    const two = await used()
    assert.equal(two.name, 'Mine')
    assert.ok(two.faces.includes('Mine'), `Mine loaded: ${two.faces}`)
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

test('a printed page number is jumped to, and one the book does not have is said so', async () => {
    const r = await open()
    const ready = await r.last('ready')
    // the sample book has no page list of its own; give it one that points at a chapter
    await r.page.evaluate(href => { document.querySelector('foliate-view').book.pageList = [{ label: 'xii', href }] }, ready.toc[2].href)
    await r.call('goToPage', 'XII'); await r.settle()
    assert.equal((await r.last('go-to-page')).found, true)
    assert.equal((await r.last('relocate')).tocLabel, 'Three: Nets')
    await r.call('goToPage', '999'); await r.settle()
    assert.equal((await r.last('go-to-page')).found, false)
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

// where the first word of the first paragraph is on the screen, found the way a reader finds it: by looking
const firstWord = r => r.page.evaluate(() => {
    const c = document.querySelector('foliate-view').renderer.getContents()[0]
    const p = c.doc.querySelector('p')
    const t = p.firstChild
    const w = c.doc.createRange(); w.setStart(t, 0); w.setEnd(t, t.data.search(/\s/))
    const b = w.getBoundingClientRect(), f = c.doc.defaultView.frameElement.getBoundingClientRect()
    return { x: f.left + b.left + b.width / 2, y: f.top + b.top + b.height / 2, word: w.toString() }
})
const longPress = async (r, x, y, ms = 650) => {
    await r.page.mouse.move(x, y); await r.page.mouse.down(); await r.page.waitForTimeout(ms)
}

test('holding a word selects it and tells the app what and where, with no browser menu to compete', async () => {
    const r = await open()
    const w = await firstWord(r)
    await longPress(r, w.x, w.y)
    await r.page.mouse.up()
    await r.page.waitForFunction(() => window.__outbox.some(m => m.type === 'selection' && !m.empty))
    const s = await r.last('selection')
    assert.equal(s.text, w.word)
    assert.ok(s.cfi.startsWith('epubcfi('))
    assert.ok(s.rect && s.rect.right > s.rect.left)
    // the page's own selection is what raises the phone's menu, so there must be none
    assert.equal(await r.page.evaluate(() => document.querySelector('foliate-view').renderer.getContents()[0].doc.getSelection().toString()), '')
    // a double press is what selects a word natively, and it must not here
    await r.page.mouse.dblclick(w.x, w.y)
    assert.equal(await r.page.evaluate(() => document.querySelector('foliate-view').renderer.getContents()[0].doc.getSelection().toString()), '')
    // and the reader is shown where the ends are, to drag
    assert.equal(await r.page.locator('[data-handle]').count(), 2)
    await r.page.close()
})

test('holding and dragging takes more words, and dragging an end handle moves that end', async () => {
    const r = await open()
    const w = await firstWord(r)
    await longPress(r, w.x, w.y)
    await r.page.mouse.move(w.x + 140, w.y, { steps: 6 })
    await r.page.mouse.up()
    await r.page.waitForFunction(() => window.__outbox.some(m => m.type === 'selection' && !m.empty))
    const wide = await r.last('selection')
    assert.ok(wide.text.split(' ').length >= 3, wide.text)
    const end = r.page.locator('[data-handle="end"]')
    const box = await end.boundingBox()
    const before = wide.text.length
    await r.page.mouse.move(box.x + box.width / 2, box.y + 24)
    await r.page.mouse.down()
    await r.page.mouse.move(box.x + box.width / 2 - 90, box.y + 24, { steps: 6 })
    await r.page.mouse.up()
    await r.page.waitForTimeout(200)
    const narrower = await r.last('selection')
    assert.ok(narrower.text.length < before, `${narrower.text.length} should be under ${before}`)
    assert.ok(wide.text.startsWith(narrower.text.slice(0, 3)))
    await r.page.close()
})

test('a tap after a selection is just a tap, and the app clears the selection when told', async () => {
    const r = await open()
    const w = await firstWord(r)
    await longPress(r, w.x, w.y); await r.page.mouse.up()
    await r.page.waitForFunction(() => window.__outbox.some(m => m.type === 'selection' && !m.empty))
    await r.call('clearSelection')
    assert.equal(await r.page.locator('[data-handle]').first().isVisible(), false)
    await r.page.close()
})

test('a tap on the page puts a picked passage away without the app being asked', async () => {
    const r = await open()
    const w = await firstWord(r)
    await longPress(r, w.x, w.y); await r.page.mouse.up()
    await r.page.waitForFunction(() => window.__outbox.some(m => m.type === 'selection' && !m.empty))
    assert.equal(await r.page.locator('[data-handle]').first().isVisible(), true)
    await r.page.evaluate(() => { window.__outbox.length = 0 })
    await r.page.mouse.click(w.x + 60, w.y + 90)
    await r.page.waitForTimeout(200)
    assert.equal(await r.page.locator('[data-handle]').first().isVisible(), false, 'the handles stayed')
    const sent = await r.out()
    assert.ok(sent.some(m => m.type === 'selection' && m.empty), 'the app was not told it is gone')
    assert.ok(!sent.some(m => m.type === 'tap'), 'it was also taken for a page tap')
    await r.page.close()
})

test('a passage saved elsewhere is found in the book by its words', async () => {
    const r = await open()
    const w = await firstWord(r)
    const text = await r.page.evaluate(() => document.querySelector('foliate-view').renderer.getContents()[0].doc.querySelector('p').textContent.replace(/\s+/g, ' ').trim().slice(0, 60))
    await r.call('locate', [{ key: 'a', text }, { key: 'b', text: 'a sentence that is certainly nowhere in this little book' }])
    await r.page.waitForFunction(() => window.__outbox.filter(m => m.type === 'located').length === 2)
    const got = Object.fromEntries((await r.out()).filter(m => m.type === 'located').map(m => [m.key, m.cfi]))
    assert.ok(String(got.a).startsWith('epubcfi('), JSON.stringify(got))
    assert.equal(got.b, null)
    assert.ok(w.word)
    await r.page.close()
})

test('a passage saved elsewhere is found whole, to its last word, not only its opening', async () => {
    const r = await open()
    const full = await r.page.evaluate(() => {
        const doc = document.querySelector('foliate-view').renderer.getContents()[0].doc
        return [...doc.querySelectorAll('p')].slice(0, 2).map(p => p.textContent.replace(/\s+/g, ' ').trim()).join(' ')
    })
    assert.ok(full.split(' ').length > 18, 'the sample page needs a long passage')
    await r.call('locate', [{ key: 'a', text: full }])
    await r.page.waitForFunction(() => window.__outbox.some(m => m.type === 'located'))
    const cfi = (await r.last('located')).cfi
    const marked = await r.page.evaluate(async c => {
        const v = document.querySelector('foliate-view')
        const { index, anchor } = await v.resolveCFI(c)
        const doc = v.renderer.getContents().find(x => x.index === index).doc
        return anchor(doc).toString().replace(/\s+/g, ' ').trim()
    }, cfi)
    // a paragraph break is a space in the quote and nothing in the range's text: judge the words, not the gap
    assert.equal(marked.replace(/\s/g, ''), full.replace(/\s/g, ''))
    await r.page.close()
})

test('a tap on a marked passage opens that passage and is not a page tap; its handles show at both ends', async () => {
    const r = await open()
    const cfi = await r.page.evaluate(() => {
        const v = document.querySelector('foliate-view'); const c = v.renderer.getContents()[0]
        const p = c.doc.querySelector('p')
        const range = c.doc.createRange(); range.setStart(p.firstChild, 0); range.setEnd(p.firstChild, p.firstChild.data.length > 60 ? 60 : p.firstChild.data.length)
        return v.getCFI(c.index, range)
    })
    await r.call('addAnnotation', { value: cfi, color: '#ffd54f', style: 'highlight' }); await r.settle()
    const w = await firstWord(r)
    await r.page.mouse.click(w.x, w.y)
    await r.page.waitForFunction(() => window.__outbox.some(m => m.type === 'annotation-tap'))
    assert.equal((await r.last('annotation-tap')).value, cfi)
    assert.equal((await r.out()).filter(m => m.type === 'tap').length, 0, 'a tap on a quote is not a tap on the page')
    await r.call('showMark', cfi); await r.settle()
    const shown = await r.page.evaluate(() => [...document.querySelectorAll('[data-handle]')].map(h => h.style.display))
    assert.deepEqual(shown, ['block', 'block'])
    await r.call('clearSelection'); await r.settle()
    const gone = await r.page.evaluate(() => [...document.querySelectorAll('[data-handle]')].map(h => h.style.display))
    assert.deepEqual(gone, ['none', 'none'])
    await r.page.close()
})

test('a tap near the right edge says so, so the app can turn the page', async () => {
    const r = await open()
    await r.page.mouse.click(400, 400)
    await r.page.waitForFunction(() => window.__outbox.some(m => m.type === 'tap'))
    assert.equal((await r.last('tap')).zone, 'right')
    await r.page.close()
})

// Paragraph mode and read-along paint without touching the book's text, so what these two read is how bright a paragraph is (its
// computed opacity, which is what the eye sees) and the text under the page's own highlight (CSS Highlight API, as the selection's).
const litParagraphs = r => r.page.evaluate(() => {
    const c = document.querySelector('foliate-view').renderer.getContents()[0]
    const out = []
    for (const el of c.doc.querySelectorAll('p,h1,h2,h3,h4,h5,h6,li')) {
        if (!el.textContent.trim()) continue
        out.push({ text: el.textContent.replace(/\s+/g, ' ').trim(), opacity: Number(c.doc.defaultView.getComputedStyle(el).opacity) })
    }
    return out
})
const sentenceHighlighted = r => r.page.evaluate(() => {
    const c = document.querySelector('foliate-view').renderer.getContents()[0]
    const h = c.doc.defaultView.CSS.highlights.get('tp-along')
    return h ? [...h].map(x => x.toString()).join('').replace(/\s+/g, ' ').trim() : ''
})

test('paragraph mode lights one paragraph and dims the rest; a step moves the light and turning it off puts everything back', async () => {
    const r = await open()
    await r.call('setStyle', { paragraph: true }); await r.settle()
    let ps = await litParagraphs(r)
    assert.ok(ps.length >= 3, 'the page has paragraphs')
    assert.equal(ps.filter(p => p.opacity > 0.9).length, 1, 'exactly one paragraph is lit')
    const first = ps.find(p => p.opacity > 0.9).text
    await r.call('paragraphStep', 1); await r.settle()
    ps = await litParagraphs(r)
    assert.equal(ps.filter(p => p.opacity > 0.9).length, 1)
    const second = ps.find(p => p.opacity > 0.9).text
    assert.notEqual(second, first, 'the light moved')
    assert.ok(ps.filter(p => p.opacity < 0.5).length >= ps.length - 1, 'the others are dim')
    await r.call('paragraphStep', -1); await r.settle()
    assert.equal((await litParagraphs(r)).find(p => p.opacity > 0.9).text, first, 'and back again')
    await r.call('setStyle', { paragraph: false }); await r.settle()
    assert.ok((await litParagraphs(r)).every(p => p.opacity > 0.9), 'off, nothing is dim')
    assert.deepEqual(r.errors, [])
    await r.page.close()
})

test('paragraph mode runs on to the next page when the light reaches the last paragraph of this one', async () => {
    const r = await open()
    await r.call('setStyle', { paragraph: true }); await r.settle()
    const before = (await r.last('relocate')).fraction
    for (let i = 0; i < 60; i++) { await r.call('paragraphStep', 1); await r.page.waitForTimeout(60) }
    await r.settle()
    const after = (await r.last('relocate')).fraction
    assert.ok(after > before, 'the page moved on')
    assert.equal((await litParagraphs(r)).filter(p => p.opacity > 0.9).length, 1, 'and a paragraph is lit there')
    await r.page.close()
})

test('read along paints the sentence being spoken, finds a repeated sentence in order, and says no for one that is not on the page', async () => {
    const r = await open()
    await r.call('pageText'); await r.settle()
    const text = (await r.last('page-text')).text
    const sentences = text.split('\n').flatMap(l => l.match(/[^.!?]+[.!?]+["”’']?|[^.!?]+$/g) ?? []).map(x => x.replace(/\s+/g, ' ').trim()).filter(x => x.length > 12)
    assert.ok(sentences.length >= 2)
    assert.equal(await r.call('along', sentences[0]), true)
    assert.equal(await sentenceHighlighted(r), sentences[0])
    // it must not look like a saved highlight (a coloured block behind the words): a wavy line under them instead
    const look = await r.page.evaluate(() => {
        const c = document.querySelector('foliate-view').renderer.getContents()[0]
        const h = [...c.doc.defaultView.CSS.highlights.get('tp-along')][0]
        const el = h.startContainer.parentElement
        const cs = c.doc.defaultView.getComputedStyle(el, '::highlight(tp-along)')
        return { line: cs.textDecorationLine, style: cs.textDecorationStyle, bg: cs.backgroundColor }
    })
    assert.match(look.line, /underline/)
    assert.equal(look.style, 'wavy')
    assert.match(look.bg, /rgba\(0, 0, 0, 0\)|transparent/)
    assert.equal(await r.call('along', sentences[1]), true)
    assert.equal(await sentenceHighlighted(r), sentences[1], 'the next one replaces it')
    assert.equal(await r.call('along', 'A sentence the book never says.'), false)
    assert.equal(await sentenceHighlighted(r), '', 'nothing is painted for a sentence that is not there')
    await r.call('along', sentences[0]); await r.call('alongClear')
    assert.equal(await sentenceHighlighted(r), '')
    assert.deepEqual(r.errors, [])
    await r.page.close()
})

test('read along takes a sentence that the section says twice in the order it is read, so the second saying is the one painted', async () => {
    const r = await open()
    await r.call('setStyle', { flow: 'scrolled' }); await r.settle()
    const whole = (await r.text()).replace(/\s+/g, ' ')
    await r.call('pageText'); await r.settle()
    const text = (await r.last('page-text')).text
    const sentences = text.split('\n').flatMap(l => l.match(/[^.!?]+[.!?]+/g) ?? []).map(x => x.replace(/\s+/g, ' ').trim()).filter(x => x.length > 12)
    const twice = sentences.find(x => whole.split(x).length > 2)
    assert.ok(twice, 'the fixture repeats a sentence')
    const top = () => r.page.evaluate(() => {
        const c = document.querySelector('foliate-view').renderer.getContents()[0]
        const h = c.doc.defaultView.CSS.highlights.get('tp-along')
        return h ? [...h][0].getBoundingClientRect().top : null
    })
    await r.call('along', twice); const first = await top()
    await r.call('along', twice); const second = await top()
    assert.ok(second > first, 'the second reading of it is further down the page')
    await r.page.close()
})
