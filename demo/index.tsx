import { useLayoutEffect, useRef, useState } from 'react'
import { Stage, Window, type Act } from '../../kit'
import './arabizi.css'

// Arabizi, the macOS input method, typing a short Arabic message in a plain
// document window. Beats: mar7aba + Space, 7abibi + Space, fikritak + Space,
// then 7ilwa, where the top suggestion is the wrong word, so Down picks the
// second and Space accepts it. Command-A and Delete clear the page for the
// next loop.
//
// This is an authored illustration, not a screen recording. What is real:
// - Every suggestion list below is the Swift engine's own output
//   (InputSession over Transliterator with the bundled words.txt) for that
//   exact prefix, in order, Latin fallback last.
// - The panel copies CandidatePanel.swift: 210pt minimum width, a 10pt
//   radius, a monospaced 12pt raw-Latin header with "Space · ↑↓ · Esc",
//   a separator, 18pt Geeza Pro rows right-aligned, a 6pt-radius accent fill
//   on the selected row, the Latin row with its tag. It opens 6pt under the
//   caret's left edge and is clamped inside the screen (here, the stage).
// - The panel is shown only with two or more candidates, so a lone "7" stays
//   inline with no panel, as InputSession does.
// - The inline preview is the selected candidate as underlined marked text.
// - Space commits the selection plus a space; Down moves the selection.

const CANDS: Record<string, string[]> = {
  m: ['م', 'm'],
  ma: ['ما', 'مع', 'م', 'مى', 'ma'],
  mar: ['مر', 'مار', 'mar'],
  mar7: ['مرح', 'mar7'],
  mar7a: ['مرحى', 'مرحة', 'مرحا', 'مرح', 'mar7a'],
  mar7ab: ['مرحب', 'mar7ab'],
  mar7aba: ['مرحبا', 'مرحب', 'mar7aba'],
  '7': ['7'],
  '7a': ['حى', 'ح', '7a'],
  '7ab': ['حب', '7ab'],
  '7abi': ['حبي', 'حب', '7abi'],
  '7abib': ['حبيب', 'حبب', '7abib'],
  '7abibi': ['حبيبي', 'حبيب', 'حبب', '7abibi'],
  f: ['ف', 'f'],
  fi: ['في', 'ف', 'fi'],
  fik: ['فيك', 'فك', 'fik'],
  fikr: ['فكر', 'فقر', 'fikr'],
  fikri: ['فكري', 'فكر', 'فقر', 'فيقرع', 'fikri'],
  fikrit: ['فكرت', 'فكرة', 'فقرة', 'fikrit'],
  fikrita: ['فكرت', 'فكرتى', 'fikrita'],
  fikritak: ['فكرتك', 'fikritak'],
  '7i': ['حي', 'ح', '7i'],
  '7il': ['حال', 'حل', 'حيل', '7il'],
  '7ilw': ['حلو', '7ilw'],
  '7ilwa': ['حلوى', 'حلوة', 'حلو', '7ilwa'],
}

const W = 480
const H = 344
// The panel's real minimum width; every header here is shorter than it needs
const PANEL_W = 210
// Clamped inside the screen, as computeOrigin does with visibleFrame
const EDGE = 28
// Row geometry from CandidateRowView: 18pt Arabic rows, 26pt Latin rows, 2pt apart
const ROW_AR = 29
const ROW_LATIN = 26
const ROW_GAP = 2

type S = { text: string; raw: string; sel: number; all: boolean }

const initial: S = { text: '', raw: '', sel: 0, all: false }
const poster: S = { text: 'مرحبا حبيبي فكرتك ', raw: '7ilwa', sel: 1, all: false }

const candsOf = (raw: string) => (raw ? CANDS[raw] ?? [raw] : [])
const isLatin = (c: string, raw: string) => c === raw

async function script(a: Act<S>) {
  a.mark('start')
  let text = ''
  const accept = async (raw: string, sel: number) => {
    await a.key('space')
    text += CANDS[raw][sel] + ' '
    await a.set({ text, raw: '', sel: 0 })
  }

  await a.wait(700)
  a.mark('type')
  await a.type('raw', 'mar7aba', { interval: 105 })
  await a.wait(750)
  await accept('mar7aba', 0)
  await a.wait(300)

  await a.type('raw', '7abibi', { interval: 100 })
  await a.wait(550)
  await accept('7abibi', 0)
  await a.wait(300)

  await a.type('raw', 'fikritak', { interval: 95 })
  await a.wait(450)
  await accept('fikritak', 0)
  await a.wait(300)

  // The top suggestion is the sweet (حلوى); Down picks "nice" (حلوة)
  await a.type('raw', '7ilwa', { interval: 105 })
  await a.wait(1000)
  await a.key('down')
  await a.set({ sel: 1 })
  a.mark('pick')
  await a.wait(1300)
  await accept('7ilwa', 1)
  a.mark('done')
  await a.wait(2100)

  // A seen reset: select all, delete
  await a.key('cmd+a')
  await a.set({ all: true })
  await a.wait(500)
  await a.key('backspace')
  text = ''
  await a.set({ text: '', all: false })
  // Long enough for the Delete keycap to fade before the seam
  await a.wait(900)
}

export default function ArabiziDemo() {
  return (
    <Stage width={W} height={H} initial={initial} poster={poster} script={script} play="loop" greys="cool" keys="bottom-left" className="az">
      {(s) => <Scene s={s} />}
    </Stage>
  )
}

function Scene({ s }: { s: S }) {
  const cands = candsOf(s.raw)
  const marked = s.raw ? cands[s.sel] : ''
  const open = cands.length > 1

  const rootRef = useRef<HTMLDivElement>(null)
  const caretRef = useRef<HTMLSpanElement>(null)
  const [at, setAt] = useState({ x: W - EDGE - PANEL_W, y: 130 })
  useLayoutEffect(() => {
    const root = rootRef.current
    const caret = caretRef.current
    if (!root || !caret || !open) return
    const r = root.getBoundingClientRect()
    const c = caret.getBoundingClientRect()
    const k = r.width / root.offsetWidth || 1
    const x = Math.round(Math.min((c.left - r.left) / k, W - EDGE - PANEL_W))
    const y = Math.round((c.bottom - r.top) / k + 6)
    if (x !== at.x || y !== at.y) setAt({ x, y })
  })

  return (
    <div ref={rootRef} className="az-screen">
      <Window title="Untitled" className="az-win" body={{ className: 'az-body' }}>
        <div className="az-doc" dir="rtl">
          <span className="az-text" data-all={s.all || undefined}>{s.text}</span>
          {marked && <span className="az-marked" data-typing>{marked}</span>}
          <span ref={caretRef} key={s.text + s.raw + s.sel} className="az-caret" data-hidden={s.all || undefined} data-typing />
        </div>
      </Window>
      <Panel raw={s.raw} cands={cands} sel={s.sel} open={open} at={at} />
    </div>
  )
}

function Panel({ raw, cands, sel, open, at }: { raw: string; cands: string[]; sel: number; open: boolean; at: { x: number; y: number } }) {
  // While it fades out it keeps what it last showed
  const last = useRef({ raw, cands, sel })
  if (open) last.current = { raw, cands, sel }
  const v = last.current
  const heights = v.cands.map((c) => (isLatin(c, v.raw) ? ROW_LATIN : ROW_AR))
  const top = heights.slice(0, v.sel).reduce((sum, h) => sum + h + ROW_GAP, 0)

  return (
    <div className="az-panel" data-open={open || undefined} style={{ left: at.x, top: at.y, width: PANEL_W }} aria-hidden={!open}>
      <div className="az-head">
        <span className="az-raw" data-typing>{v.raw}</span>
        <span className="az-hint">Space · ↑↓ · Esc</span>
      </div>
      <div className="az-rule" />
      <div className="az-rows" data-typing>
        <div className="az-hl" style={{ transform: `translateY(${top}px)`, height: heights[v.sel] }} />
        {v.cands.map((c, i) =>
          isLatin(c, v.raw) ? (
            <div key={v.raw + i} className="az-row az-row--latin" data-sel={i === v.sel || undefined}>
              <span className="az-latin">{c}</span>
              <span className="az-tag">Latin</span>
            </div>
          ) : (
            <div key={v.raw + i} className="az-row" data-sel={i === v.sel || undefined}>
              <span className="az-ar" dir="rtl">{c}</span>
            </div>
          ),
        )}
      </div>
    </div>
  )
}
