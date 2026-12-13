// The book engine of Tippani's reader: foliate-js (MIT, from Readest's fork, see FOLIATE-COMMIT) behind a small
// message bridge. The Flutter screen draws every control; this page draws the book and tells the screen what happened.
//
//   to the screen:  window.Tippani.postMessage(JSON) when the app's WebView provides it, else window.__outbox.push(obj)
//   from the screen: window.reader.<command>(args)  (each returns a promise)
import './view.js'
import { Overlayer } from './overlayer.js'
import * as CFI from './epubcfi.js'

const send = msg => {
    const text = JSON.stringify(msg)
    if (window.Tippani?.postMessage) window.Tippani.postMessage(text)
    else (window.__outbox ||= []).push(msg)
}

const langText = x => {
    if (!x) return ''
    if (typeof x === 'string') return x
    return x[Object.keys(x)[0]] ?? ''
}
const people = c => (Array.isArray(c) ? c : c ? [c] : [])
    .map(p => typeof p === 'string' ? p : langText(p?.name)).filter(Boolean).join(', ')

// ---- the look of a page -------------------------------------------------------------------------------------------
const defaults = {
    flow: 'paginated',          // paginated | scrolled
    fontSize: 18,               // px
    lineHeight: 1.5,
    fontFamily: '',             // '' keeps the book's own
    overrideFont: false,
    justify: true,
    hyphenate: true,
    paragraphSpacing: 0,        // em, added after a paragraph
    letterSpacing: 0,           // em
    wordSpacing: 0,             // em
    textIndent: null,           // em, null keeps the book's
    margin: 24,                 // px, the page's side margins
    marginTop: 40, marginBottom: 40,
    gap: 5,                     // % between columns
    maxColumns: 2,
    maxInline: 720,             // px, the widest a line may be
    bg: '#ffffff', fg: '#1b1b1b', link: '#1a5fb4',
    overrideColors: false,      // paint the book's own colours over with the theme's
    animated: true,
    bold: false,                // a heavier weight for body text
    weight: 0,                  // the body weight, 300-900, 0 = the book's own
    invert: false,              // dark-mode image inversion for black-on-transparent images
    paragraph: false,           // paragraph mode: one paragraph lit, the rest dimmed
}
let style = { ...defaults }

// The faces that come with the app (assets/reader/fonts), and the reader's own, as @font-face rules over the loopback
const BUILTIN_FACES = [['Libron', 'libron'], ['Atkinson Hyperlegible', 'atkinson-hyperlegible'], ['Literata', 'literata']]
const builtinFaces = () => BUILTIN_FACES.flatMap(([family, slug]) => [400, 700].flatMap(weight =>
    ['normal', 'italic'].map(st => ({ family, style: st, weight, url: `${location.origin}/fonts/${slug}-${weight}-${st}.ttf` }))))
const faceCss = f => `@font-face { font-family: "${String(f.family).replace(/["\\]/g, '')}"; font-style: ${f.style === 'italic' ? 'italic' : 'normal'}; font-weight: ${Number(f.weight) || 400}; src: url("${f.url}")${f.format === 'woff2' ? ' format("woff2")' : ''}; font-display: swap; }`

const css = s => `
    @namespace epub "http://www.idpf.org/2007/ops";
    ${[...builtinFaces(), ...(s.faces ?? [])].map(faceCss).join('\n    ')}
    html {
        color-scheme: ${isDark(s.bg) ? 'dark' : 'light'};
        ${s.fontSize ? `font-size: ${s.fontSize}px !important;` : ''}
        background: ${s.bg} !important;
        color: ${s.fg} !important;
        ${s.letterSpacing ? `letter-spacing: ${s.letterSpacing}em;` : ''}
        ${s.wordSpacing ? `word-spacing: ${s.wordSpacing}em;` : ''}
    }
    body { background: transparent !important; color: inherit !important; }
    a:any-link { color: ${s.link} !important; }
    ${s.bold ? 'body, p, li, blockquote, dd, span { font-weight: 600 !important; }' : ''}
    ${!s.bold && s.weight ? `body, p, li, blockquote, dd, span { font-weight: ${s.weight} !important; }` : ''}
    ${s.fontFamily ? `html, body, p, li, blockquote, dd, div, span, h1, h2, h3, h4, h5, h6 { ${s.overrideFont ? 'font-family: ' + s.fontFamily + ' !important;' : ''} }
    html { font-family: ${s.fontFamily}; }` : ''}
    ${s.overrideColors ? `* { color: ${s.fg} !important; background-color: transparent !important; border-color: currentColor !important; }
    a:any-link, a:any-link * { color: ${s.link} !important; }` : ''}
    p, li, blockquote, dd {
        line-height: ${s.lineHeight};
        text-align: ${s.justify ? 'justify' : 'start'};
        -webkit-hyphens: ${s.hyphenate ? 'auto' : 'manual'};
        hyphens: ${s.hyphenate ? 'auto' : 'manual'};
        -webkit-hyphenate-limit-before: 3;
        -webkit-hyphenate-limit-after: 2;
        hanging-punctuation: allow-end last;
        widows: 2;
        ${s.textIndent != null ? `text-indent: ${s.textIndent}em;` : ''}
    }
    p { ${s.paragraphSpacing ? `margin-block-end: ${s.paragraphSpacing}em !important;` : ''} }
    [align="left"] { text-align: left; }
    [align="right"] { text-align: right; }
    [align="center"] { text-align: center; }
    [align="justify"] { text-align: justify; }
    pre { white-space: pre-wrap !important; }
    img { max-width: 100%; height: auto; }
    ${s.invert ? 'img { mix-blend-mode: difference; filter: invert(1) hue-rotate(180deg); }' : ''}
    aside[epub|type~="endnote"], aside[epub|type~="footnote"], aside[epub|type~="note"], aside[epub|type~="rearnote"] { display: none; }
`
function isDark(hex) {
    const m = /^#?([0-9a-f]{6})$/i.exec(hex ?? '')
    if (!m) return false
    const n = parseInt(m[1], 16)
    const l = (0.2126 * (n >> 16) + 0.7152 * ((n >> 8) & 255) + 0.0722 * (n & 255)) / 255
    return l < 0.5
}

let view = null
let annotations = new Map() // cfi -> {value, color, style, note}
let stack = [] // history

const applyStyle = () => {
    if (!view?.renderer) return
    const r = view.renderer
    document.documentElement.style.setProperty('--bg', style.bg)
    r.setAttribute('flow', style.flow)
    r.setAttribute('gap', `${style.gap}%`)
    r.setAttribute('margin-top', `${style.marginTop}px`)
    r.setAttribute('margin-bottom', `${style.marginBottom}px`)
    r.setAttribute('margin-left', `${style.margin}px`)
    r.setAttribute('margin-right', `${style.margin}px`)
    r.setAttribute('max-inline-size', `${style.maxInline}px`)
    r.setAttribute('max-column-count', String(style.maxColumns))
    if (style.animated) r.setAttribute('animated', ''); else r.removeAttribute('animated')
    r.setStyles?.(css(style))
    paraSet(!!style.paragraph)
}

// ---- selection and taps -------------------------------------------------------------------------------------------
// THE PAGE DRAWS ITS OWN SELECTION. A native one makes Android raise its own menu (Translate, Copy, Select all) over the
// app's, and a WebView offers no way to turn that off, so the text is made unselectable, a long press picks a word, and
// the two handles are drawn here and dragged here. The range is painted with the CSS highlight API and reported the way a
// native selection used to be.
const frameOffset = doc => {
    const f = doc.defaultView?.frameElement
    const r = f?.getBoundingClientRect()
    return { x: r?.left ?? 0, y: r?.top ?? 0 }
}
const WORD = /[\p{L}\p{N}\p{M}'’-]/u
let cur = null // { doc, index, range }
let handles = null

const caretAt = (doc, x, y) => {
    const p = doc.caretPositionFromPoint?.(x, y)
    if (p) return { node: p.offsetNode, offset: p.offset }
    const r = doc.caretRangeFromPoint?.(x, y)
    return r ? { node: r.startContainer, offset: r.startOffset } : null
}
const wordAt = (doc, x, y) => {
    const c = caretAt(doc, x, y)
    if (!c || c.node?.nodeType !== 3) return null
    const t = c.node.data
    let a = Math.min(c.offset, t.length), b = a
    while (a > 0 && WORD.test(t[a - 1])) a--
    while (b < t.length && WORD.test(t[b])) b++
    if (a === b) return null
    const r = doc.createRange(); r.setStart(c.node, a); r.setEnd(c.node, b)
    return r
}

const paint = () => {
    for (const { doc } of view?.renderer?.getContents?.() ?? []) doc.defaultView?.CSS?.highlights?.delete('tp-sel')
    if (!cur) return
    const w = cur.doc.defaultView
    if (w?.CSS?.highlights && w.Highlight) w.CSS.highlights.set('tp-sel', new w.Highlight(cur.range))
}
const ensureHandles = () => {
    if (handles) return handles
    const root = document.createElement('div')
    root.style.cssText = 'position:fixed;inset:0;pointer-events:none;z-index:20'
    const mk = which => {
        const h = document.createElement('div')
        h.dataset.handle = which
        h.style.cssText = 'position:absolute;width:44px;height:44px;margin:-8px 0 0 -22px;pointer-events:auto;touch-action:none;display:none'
        const dot = document.createElement('div')
        dot.style.cssText = 'position:absolute;left:14px;top:16px;width:16px;height:16px;border-radius:50%;background:#3d7bd9;box-shadow:0 0 0 2px #fff'
        h.append(dot)
        h.addEventListener('pointerdown', e => {
            e.preventDefault(); h.setPointerCapture(e.pointerId)
            h.dataset.drag = '1'
        })
        h.addEventListener('pointermove', e => {
            if (h.dataset.drag !== '1' || !cur) return
            const o = frameOffset(cur.doc)
            // aim a little above the finger, so the line being picked is not hidden under it
            const c = caretAt(cur.doc, e.clientX - o.x, e.clientY - o.y - 26)
            if (!c) return
            const r = cur.range
            const edge = r.cloneRange()
            if (which === 'start') {
                edge.collapse(false) // the far end: the new start has to fall before it
                if (edge.comparePoint(c.node, c.offset) !== -1) return
                r.setStart(c.node, c.offset)
            } else {
                edge.collapse(true)
                if (edge.comparePoint(c.node, c.offset) !== 1) return
                r.setEnd(c.node, c.offset)
            }
            paint(); placeHandles()
        })
        const end = () => { if (h.dataset.drag === '1') { h.dataset.drag = ''; reportSelection() } }
        h.addEventListener('pointerup', end); h.addEventListener('pointercancel', end)
        root.append(h)
        return h
    }
    handles = { root, start: mk('start'), end: mk('end') }
    document.body.append(root)
    return handles
}
const placeHandles = () => {
    if (!cur) { if (handles) handles.start.style.display = handles.end.style.display = 'none'; return }
    const hs = ensureHandles(), o = frameOffset(cur.doc)
    const rects = [...cur.range.getClientRects()].filter(r => r.width > 0)
    const first = rects[0], last = rects[rects.length - 1]
    if (!first) return
    hs.start.style.display = hs.end.style.display = 'block'
    hs.start.style.left = `${o.x + first.left}px`; hs.start.style.top = `${o.y + first.bottom}px`
    hs.end.style.left = `${o.x + last.right}px`; hs.end.style.top = `${o.y + last.bottom}px`
}
const setSelection = (doc, index, range) => { cur = { doc, index, range }; paint(); placeHandles() }
const dropSelection = (tell = true) => {
    if (!cur) return
    cur = null; paint(); placeHandles()
    if (tell) send({ type: 'selection', empty: true })
}

const reportSelection = () => {
    if (!cur) return send({ type: 'selection', empty: true })
    const { doc, index, range } = cur
    const text = range.toString().replace(/\s+/g, ' ').trim()
    if (!text) return dropSelection()
    const o = frameOffset(doc)
    const rects = [...range.getClientRects()].filter(r => r.width > 0)
    const first = rects[0], last = rects[rects.length - 1]
    let cfi = ''
    try { cfi = view.getCFI(index, range) } catch (e) { send({ type: 'selection-failed', message: String(e?.message ?? e) }) }
    // with no place to keep it or nowhere to put the menu a passage cannot be marked: drop it rather than leave it half picked
    if (!cfi || !first) return dropSelection()
    send({
        type: 'selection', empty: false, text, index,
        cfi,
        rect: { left: o.x + first.left, top: o.y + first.top, right: o.x + last.right, bottom: o.y + last.bottom },
        tocLabel: view.lastLocation?.tocItem?.label ?? '',
    })
}

const HOLD_MS = 420
const wireDoc = (doc, index) => {
    const st = doc.createElement('style')
    st.textContent = `html, body, * { -webkit-user-select: none !important; user-select: none !important; -webkit-touch-callout: none !important; -webkit-tap-highlight-color: transparent; }
        ::highlight(tp-sel) { background-color: rgba(61, 123, 217, 0.38); }
        ::highlight(tp-along) { background-color: transparent; text-decoration: underline wavy #e0245e; text-decoration-thickness: 2px; text-underline-offset: 4px; }
        html.tp-para .tp-leaf { opacity: 0.18; transition: opacity 0.15s; }
        html.tp-para .tp-leaf.tp-here { opacity: 1; }`
    doc.head.append(st)
    paraMark(doc)
    doc.addEventListener('contextmenu', e => e.preventDefault())

    let down = null, timer = 0, picking = false, anchor = null
    doc.addEventListener('pointerdown', e => {
        down = { x: e.clientX, y: e.clientY }
        picking = false
        clearTimeout(timer)
        if (e.target.closest?.('a[href]')) return
        timer = setTimeout(() => {
            const w = wordAt(doc, down.x, down.y)
            if (!w) return
            picking = true
            anchor = { node: w.startContainer, offset: w.startOffset }
            setSelection(doc, index, w)
        }, HOLD_MS)
    })
    doc.addEventListener('pointermove', e => {
        if (!down) return
        const moved = Math.hypot(e.clientX - down.x, e.clientY - down.y)
        if (!picking) { if (moved > 10) clearTimeout(timer); return }
        // after the long press, dragging carries the far end along
        const c = caretAt(doc, e.clientX, e.clientY)
        if (!c || !anchor) return
        const r = doc.createRange()
        const probe = doc.createRange(); probe.setStart(c.node, c.offset); probe.collapse(true)
        const a = doc.createRange(); a.setStart(anchor.node, anchor.offset); a.collapse(true)
        if (probe.compareBoundaryPoints(Range.START_TO_START, a) >= 0) { r.setStart(anchor.node, anchor.offset); r.setEnd(c.node, c.offset) }
        else { r.setStart(c.node, c.offset); r.setEnd(anchor.node, anchor.offset) }
        setSelection(doc, index, r)
    })
    // a drag after a long press is not a page swipe
    doc.addEventListener('touchmove', e => { if (picking) e.preventDefault() }, { passive: false })
    const finish = e => {
        clearTimeout(timer)
        const moved = down ? Math.hypot(e.clientX - down.x, e.clientY - down.y) : 0
        const wasPicking = picking
        picking = false
        if (wasPicking) { reportSelection(); down = null; return }
        down = null
        // a tap while a passage is picked puts the picking away here, so it never waits on the app having heard of it
        if (cur && !cur.mark && moved <= 10) { dropSelection(); return }
        if (moved > 10 || e.target.closest?.('a[href]')) return
        // a tap on a marked passage opens that passage (the click that follows says so); it is not a tap on the page
        const onMark = view?.renderer?.getContents?.().some(c => {
            if (c.doc !== doc) return false
            const [key] = c.overlayer?.hitTest?.({ x: e.clientX, y: e.clientY }) ?? []
            return key && !String(key).startsWith('foliate-search:')
        })
        if (onMark) return
        const o = frameOffset(doc)
        const w = window.innerWidth
        const x = e.clientX + o.x
        send({ type: 'tap', x, y: e.clientY + o.y, zone: x < w * 0.3 ? 'left' : x > w * 0.7 ? 'right' : 'center', width: w, height: window.innerHeight })
    }
    doc.addEventListener('pointerup', finish)
    doc.addEventListener('pointercancel', e => { clearTimeout(timer); if (picking) { picking = false; reportSelection() } down = null })
    doc.addEventListener('keydown', e => key(e))
}

const key = e => {
    const k = e.key
    if (k === 'ArrowLeft') view?.goLeft()
    else if (k === 'ArrowRight') view?.goRight()
    else if (k === 'PageDown' || k === ' ') view?.next()
    else if (k === 'PageUp') view?.prev()
}
document.addEventListener('keydown', key)

// ---- the commands -------------------------------------------------------------------------------------------------
const tocOf = (items, depth = 0) => (items ?? []).flatMap(t => [
    { label: (t.label ?? '').trim(), href: t.href, depth },
    ...tocOf(t.subitems, depth + 1),
])

// ---- paragraph mode -----------------------------------------------------------------------------------------------
// One paragraph at full strength and the rest of the page dimmed; a tap forward or back moves the light by a paragraph and
// turns the page when it runs off the end. A "leaf" is a block with no block inside it, so a dimmed quote around a paragraph
// cannot hold the paragraph down (opacity multiplies down a tree).
const LEAF = 'p,li,blockquote,dd,dt,h1,h2,h3,h4,h5,h6,div,figcaption,pre'
let para = { on: false, el: null, dir: 1 }
const leavesOf = doc => [...(doc.body?.querySelectorAll(LEAF) ?? [])].filter(el => !el.querySelector(LEAF) && el.textContent.trim())
const paraMark = doc => {
    if (!para.on) return
    doc.documentElement.classList.add('tp-para')
    for (const el of leavesOf(doc)) el.classList.add('tp-leaf')
}
const paraLight = el => {
    if (para.el) para.el.classList.remove('tp-here')
    para.el = el
    el?.classList.add('tp-here')
}
const paraFollow = () => {
    // after a page turn: keep the light where it is if it is still on the page, else put it on the first (or, going back,
    // the last) paragraph that is
    if (para.el?.isConnected && seen?.intersectsNode(para.el)) return
    for (const c of view?.renderer?.getContents?.() ?? []) {
        const on = leavesOf(c.doc).filter(el => !seen || seen.intersectsNode(el))
        const el = para.dir < 0 ? on.at(-1) : on[0]
        if (el) { paraLight(el); return }
    }
}
const paraSet = on => {
    if (on === para.on) return
    para.on = on
    for (const c of view?.renderer?.getContents?.() ?? []) {
        if (on) paraMark(c.doc)
        else {
            c.doc.documentElement.classList.remove('tp-para')
            for (const el of c.doc.querySelectorAll('.tp-leaf')) el.classList.remove('tp-leaf', 'tp-here')
        }
    }
    para.el = null
    if (on) { para.dir = 1; paraFollow() }
}
// ---- read along ---------------------------------------------------------------------------------------------------
// The sentence being spoken is painted (the CSS highlight API, like the selection, so no mark is saved and nothing is
// touched in the book). Each sentence is looked for after the last one found, so a repeated line is the right one.
let alongPos = 0
const alongClear = () => {
    for (const { doc } of view?.renderer?.getContents?.() ?? []) doc.defaultView?.CSS?.highlights?.delete('tp-along')
}
const squash = t => t.replace(/\s+/g, ' ')
const findSentence = (doc, needle, from) => {
    const walker = doc.createTreeWalker(doc.body, NodeFilter.SHOW_TEXT)
    // a squashed copy of the text with, for each of its characters, the node and offset it came from
    let hay = ''
    const at = []
    for (let n = walker.nextNode(); n; n = walker.nextNode()) {
        const t = n.nodeValue
        for (let i = 0; i < t.length; i++) {
            const ch = /\s/.test(t[i]) ? ' ' : t[i]
            if (ch === ' ' && hay.endsWith(' ')) continue
            hay += ch
            at.push([n, i])
        }
    }
    const i = hay.indexOf(needle, from)
    if (i < 0) return null
    const r = doc.createRange()
    r.setStart(...at[i])
    const [en, eo] = at[i + needle.length - 1]
    r.setEnd(en, eo + 1)
    return { range: r, end: i + needle.length }
}

const reader = {
    async open({ url, name, lastCFI, style: s }) {
        if (s) style = { ...style, ...s }
        view?.remove()
        view = document.createElement('foliate-view')
        document.body.append(view)
        try {
            const res = await fetch(url)
            if (!res.ok) throw new Error(`HTTP ${res.status}`)
            const blob = await res.blob()
            await view.open(new File([blob], name ?? url.split('/').pop(), { type: blob.type }))
        } catch (e) {
            send({ type: 'error', message: String(e?.message ?? e) })
            throw e
        }
        view.addEventListener('relocate', e => {
            const d = e.detail
            seen = d.range ?? null
            noteBookFont()
            dropSelection(false)
            alongPos = 0
            if (para.on) paraFollow()
            send({
                type: 'relocate', fraction: d.fraction, cfi: d.cfi,
                current: d.location?.current, total: d.location?.total,
                tocLabel: d.tocItem?.label ?? '', tocHref: d.tocItem?.href ?? '',
                page: d.pageItem?.label ?? null, bookFont,
                atStart: d.fraction <= 0.0001, atEnd: d.fraction >= 0.9999,
            })
        })
        view.addEventListener('load', e => { wireDoc(e.detail.doc, e.detail.index) })
        view.addEventListener('create-overlay', e => {
            for (const a of annotations.values()) view.addAnnotation(a).catch(() => {})
        })
        view.addEventListener('draw-annotation', e => {
            const { draw, annotation } = e.detail
            const fn = { highlight: Overlayer.highlight, underline: Overlayer.underline, squiggly: Overlayer.squiggly,
                outline: Overlayer.outline, strikethrough: Overlayer.strikethrough }[annotation.style ?? 'highlight']
            draw(fn ?? Overlayer.highlight, { color: annotation.color ?? '#ffd54f' })
        })
        view.addEventListener('show-annotation', e => {
            send({ type: 'annotation-tap', value: e.detail.value, note: annotations.get(e.detail.value)?.note ?? '' })
        })
        view.addEventListener('link', e => {
            const { href } = e.detail
            if (/^[a-z][a-z0-9+.-]*:/i.test(href) && !href.startsWith('blob:')) {
                e.preventDefault()
                send({ type: 'external-link', href })
            }
        })
        view.addEventListener('external-link', e => { e.preventDefault(); send({ type: 'external-link', href: e.detail.href }) })

        const { book } = view
        applyStyle()
        await view.init({ lastLocation: lastCFI || null, showTextStart: false })
        const md = book.metadata ?? {}
        send({
            type: 'ready',
            title: langText(md.title), author: people(md.author), language: [].concat(md.language ?? [])[0] ?? '',
            dir: book.dir ?? 'ltr', publisher: langText(md.publisher),
            toc: tocOf(book.toc), sections: view.getSectionFractions(),
            pageList: !!book.pageList?.length, fixedLayout: book.rendition?.layout === 'pre-paginated',
            format: formatOf(name ?? url),
        })
        return true
    },
    next: () => view?.next(), prev: () => view?.prev(),
    goLeft: () => view?.goLeft(), goRight: () => view?.goRight(),
    goTo: target => view?.goTo(target),
    goToFraction: f => view?.goToFraction(f),
    // the book's own page numbers (an EPUB page-list): go to the page printed with this label
    goToPage(label) {
        const want = String(label ?? '').trim().toLowerCase()
        const item = view?.book?.pageList?.find(p => String(p.label ?? '').trim().toLowerCase() === want)
        if (item?.href) view.goTo(item.href)
        send({ type: 'go-to-page', found: !!item?.href, label: String(label ?? '') })
        return !!item?.href
    },
    back: () => view?.history.back(), forward: () => view?.history.forward(),
    setStyle(s) { style = { ...style, ...s }; applyStyle(); return true },
    getStyle: () => style,
    async addAnnotation(a) {
        annotations.set(a.value, a)
        return view?.addAnnotation(a)
    },
    async removeAnnotation(value) {
        const a = annotations.get(value)
        annotations.delete(value)
        if (a) return view?.deleteAnnotation(a)
    },
    async setAnnotations(list) {
        for (const a of [...annotations.values()]) await view?.deleteAnnotation(a).catch(() => {})
        annotations = new Map(list.map(a => [a.value, a]))
        for (const a of list) await view?.addAnnotation(a).catch(() => {})
        return true
    },
    async search(query, opts = {}) {
        if (!view || !query) return 0
        let n = 0
        const run = ++searchRun
        for await (const r of view.search({ query, matchCase: !!opts.matchCase, wholeWords: !!opts.wholeWords, matchDiacritics: !!opts.matchDiacritics })) {
            if (run !== searchRun) return n
            if (r === 'done') break
            if (r.subitems) {
                for (const s of r.subitems) { n++; send({ type: 'search-result', cfi: s.cfi, excerpt: s.excerpt, label: r.label ?? '' }) }
            } else if (r.progress != null) send({ type: 'search-progress', progress: r.progress })
        }
        send({ type: 'search-done', count: n })
        return n
    },
    clearSearch() { searchRun++; view?.clearSearch() },
    // moves the lit paragraph by one (1 forward, -1 back), turning the page when it runs off the end
    async paragraphStep(dir) {
        if (!view || !para.on) return false
        para.dir = dir < 0 ? -1 : 1
        const doc = para.el?.ownerDocument
        const list = doc ? leavesOf(doc) : []
        const i = para.el ? list.indexOf(para.el) : -1
        const next = list[i + para.dir]
        if (!next) { para.el = null; await (para.dir > 0 ? view.next() : view.prev()); paraFollow(); return true }
        paraLight(next)
        if (!seen?.intersectsNode(next)) await view.renderer.scrollToAnchor(next)
        return true
    },
    // paints the sentence being read aloud; false when it is not on the page in view
    along(text) {
        alongClear()
        const needle = squash(String(text ?? '')).trim()
        if (!needle || !view) return false
        for (const c of view.renderer.getContents?.() ?? []) {
            const hit = findSentence(c.doc, needle, alongPos)
            if (!hit) continue
            alongPos = hit.end
            const w = c.doc.defaultView
            if (w?.CSS?.highlights && w.Highlight) w.CSS.highlights.set('tp-along', new w.Highlight(hit.range))
            return true
        }
        return false
    },
    alongClear() { alongPos = 0; alongClear(); return true },
    clearSelection() { dropSelection(false) },
    // Puts the handles at both ends of a marked passage, so the reader can drag either to make it longer or shorter. The new
    // extent is reported as a `selection` when a handle is let go.
    async showMark(cfi) {
        if (!view) return false
        try {
            const { index, anchor } = await view.resolveCFI(cfi)
            const c = view.renderer.getContents().find(x => x.index === index)
            if (!c) return false
            setSelection(c.doc, index, anchor(c.doc))
            cur.mark = true // an open quote: a tap away from it is the app's to answer
            return true
        } catch (e) { return false }
    },
    // Finds where each passage sits in this edition, by the text itself, so a quote saved from anywhere can be drawn here
    // and opened from the notes list. Answers one `located` message per passage; `cfi` is null where the text is not found.
    async locate(items) {
        // the first words find where the passage starts and the last words where it ends, so the whole of it is marked
        // and not only its opening
        const first = async q => {
            for await (const r of view.search({ query: q, matchCase: false, wholeWords: false, matchDiacritics: false })) {
                if (r === 'done') break
                const hit = r.subitems?.[0]
                if (hit) return hit.cfi
            }
            return null
        }
        const lastAfter = async (q, start) => {
            let tries = 0
            for await (const r of view.search({ query: q, matchCase: false, wholeWords: false, matchDiacritics: false })) {
                if (r === 'done' || ++tries > 40) break
                const hit = r.subitems?.[0]
                if (hit && CFI.compare(hit.cfi, start) > 0) return hit.cfi
            }
            return null
        }
        for (const { key, text } of items ?? []) {
            const words = String(text ?? '').replace(/\s+/g, ' ').trim().split(' ')
            const q = words.slice(0, 9).join(' ')
            let cfi = null
            if (q.length >= 8 && view) {
                try {
                    cfi = await first(q)
                    view.clearSearch?.()
                    if (cfi && words.length > 18) {
                        const end = await lastAfter(words.slice(-9).join(' '), cfi)
                        view.clearSearch?.()
                        if (end) cfi = CFI.buildRange(cfi, end)
                    }
                } catch (e) { /* a passage that cannot be searched is simply not found */ }
                view.clearSearch?.()
            }
            send({ type: 'located', key, cfi })
        }
        return true
    },
    // the page in view as text, for reading aloud: answered as a message because a command's value is not sent back
    async pageText() {
        send({ type: 'page-text', text: await reader.getText() })
        return true
    },
    async getText() {
        // the text of the page in view, for speaking or a quote of the whole page
        return textOf(seen)
    },
}
// The words of a range with a break wherever a block (heading, paragraph, list item) ends: Range.toString() runs a heading
// into the paragraph after it ("HarbourThe lamps"), which a voice would say as one word.
const BLOCK = 'P,H1,H2,H3,H4,H5,H6,LI,DIV,BLOCKQUOTE,TR,TD,TH,DT,DD,FIGCAPTION,SECTION,ARTICLE,PRE'
const textOf = range => {
    if (!range) return ''
    const root = range.commonAncestorContainer
    const doc = root.ownerDocument ?? root
    const walker = doc.createTreeWalker(root.nodeType === 3 ? root.parentNode : root, NodeFilter.SHOW_TEXT)
    const parts = []
    let block = null
    for (let n = walker.nextNode(); n; n = walker.nextNode()) {
        if (!range.intersectsNode(n)) continue
        let t = n.nodeValue
        if (n === range.endContainer) t = t.slice(0, range.endOffset)
        if (n === range.startContainer) t = t.slice(range.startOffset)
        const b = n.parentElement?.closest(BLOCK) ?? null
        if (b !== block && parts.length) parts.push('\n')
        block = b
        parts.push(t)
    }
    return parts.join('').replace(/[ \t\r\f]+/g, ' ').replace(/ ?\n ?/g, '\n').replace(/\n+/g, '\n').trim()
}
let bookFont = ''
// The typeface the book itself asks for, named for the font list ("Book's own · Garamond"). Read only while the reader's own
// choice is not painted over it, or it would name that choice.
const noteBookFont = () => {
    if (style.fontFamily) return
    try {
        const c = view?.renderer?.getContents?.()?.[0]
        const f = c?.doc?.defaultView?.getComputedStyle(c.doc.body).fontFamily ?? ''
        const first = f.split(',')[0].trim().replace(/^["']|["']$/g, '')
        bookFont = /^(serif|sans-serif|monospace|system-ui|cursive|fantasy)$/i.test(first) ? '' : first
    } catch (e) { /* the name is a nicety */ }
}
let searchRun = 0
let seen = null // the range of the page in view, as the last relocate gave it

const formatOf = s => {
    const m = /\.([a-z0-9]+)(?:$|[?#])/i.exec(s ?? '')
    return (m?.[1] ?? '').toLowerCase()
}

window.reader = reader
send({ type: 'loaded' })
