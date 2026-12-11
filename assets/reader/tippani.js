// The book engine of Tippani's reader: foliate-js (MIT, from Readest's fork, see FOLIATE-COMMIT) behind a small
// message bridge. The Flutter screen draws every control; this page draws the book and tells the screen what happened.
//
//   to the screen:  window.Tippani.postMessage(JSON) when the app's WebView provides it, else window.__outbox.push(obj)
//   from the screen: window.reader.<command>(args)  (each returns a promise)
import './view.js'
import { Overlayer } from './overlayer.js'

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
    invert: false,              // dark-mode image inversion for black-on-transparent images
}
let style = { ...defaults }

const css = s => `
    @namespace epub "http://www.idpf.org/2007/ops";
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
}

// ---- selection and taps -------------------------------------------------------------------------------------------
const frameOffset = doc => {
    const f = doc.defaultView?.frameElement
    const r = f?.getBoundingClientRect()
    return { x: r?.left ?? 0, y: r?.top ?? 0 }
}
const reportSelection = (doc, index) => {
    const sel = doc.getSelection()
    if (!sel || sel.isCollapsed || !sel.rangeCount) return send({ type: 'selection', empty: true })
    const range = sel.getRangeAt(0)
    const text = sel.toString().trim()
    if (!text) return send({ type: 'selection', empty: true })
    const o = frameOffset(doc)
    const rects = [...range.getClientRects()]
    const first = rects[0], last = rects[rects.length - 1]
    send({
        type: 'selection', empty: false, text, index,
        cfi: view.getCFI(index, range),
        rect: first && { left: o.x + first.left, top: o.y + first.top, right: o.x + last.right, bottom: o.y + last.bottom },
        section: view.renderer?.page != null ? undefined : undefined,
        tocLabel: view.lastLocation?.tocItem?.label ?? '',
    })
}

const wireDoc = (doc, index) => {
    let down = null
    doc.addEventListener('pointerdown', e => { down = { x: e.clientX, y: e.clientY, t: Date.now() } })
    doc.addEventListener('pointerup', e => {
        const moved = down ? Math.hypot(e.clientX - down.x, e.clientY - down.y) : 0
        const sel = doc.getSelection()
        // a long press or a drag that ends on a selection reports it; a short still press is a tap
        if (sel && !sel.isCollapsed) { setTimeout(() => reportSelection(doc, index), 50); return }
        if (moved > 10 || (e.target.closest?.('a[href]'))) return
        const o = frameOffset(doc)
        const w = window.innerWidth
        const x = e.clientX + o.x
        send({ type: 'tap', x, y: e.clientY + o.y, zone: x < w * 0.3 ? 'left' : x > w * 0.7 ? 'right' : 'center', width: w, height: window.innerHeight })
    })
    doc.addEventListener('selectionchange', () => {
        if (doc.getSelection()?.isCollapsed) send({ type: 'selection', empty: true })
    })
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
            send({
                type: 'relocate', fraction: d.fraction, cfi: d.cfi,
                current: d.location?.current, total: d.location?.total,
                tocLabel: d.tocItem?.label ?? '', tocHref: d.tocItem?.href ?? '',
                page: d.pageItem?.label ?? null,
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
    clearSelection() { for (const { doc } of view?.renderer?.getContents?.() ?? []) doc.getSelection()?.removeAllRanges() },
    async getText() {
        // the text of the page in view, for speaking or a quote of the whole page
        const c = view?.renderer?.getContents?.()?.[0]
        return c?.range?.toString?.() ?? ''
    },
}
let searchRun = 0

const formatOf = s => {
    const m = /\.([a-z0-9]+)(?:$|[?#])/i.exec(s ?? '')
    return (m?.[1] ?? '').toLowerCase()
}

window.reader = reader
send({ type: 'loaded' })
