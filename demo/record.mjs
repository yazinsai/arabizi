#!/usr/bin/env node
// Renders the Stageshow scene in this folder to assets/demo.gif and
// assets/demo.png. See demo/README.md for setup.
//
// The page runs on Stageshow's virtual clock, so every frame is stepped
// exactly 1/FPS apart and the GIF is the same on every render.
import { execFileSync } from 'node:child_process'
import { mkdirSync, readdirSync, rmSync, statSync } from 'node:fs'
import { homedir, tmpdir } from 'node:os'
import { join, resolve } from 'node:path'
import { pathToFileURL } from 'node:url'

const SKILL = resolve(process.env.STAGESHOW_DIR ?? join(homedir(), '.claude/skills/stageshow'))
const URL_BASE = process.env.STAGESHOW_URL ?? 'http://127.0.0.1:5199'
const NAME = process.env.STAGESHOW_EXAMPLE ?? 'arabizi-demo'
const FPS = 25
const SCALE = 2
const ASSETS = resolve(process.env.OUT_DIR ?? join(import.meta.dirname, '../assets'))
const frames = join(tmpdir(), 'arabizi-demo-frames')

// installVirtualClock() as a plain script the page runs before anything loads
const { build } = await import(pathToFileURL(join(SKILL, 'node_modules/esbuild/lib/main.js')).href)
const bundled = await build({
  stdin: { contents: "export { installVirtualClock } from './kit/clock'", resolveDir: SKILL, loader: 'ts' },
  bundle: true, format: 'iife', globalName: '__ssClockLib', write: false,
})
const clockScript = `${bundled.outputFiles[0].text};__ssClockLib.installVirtualClock({ fps: ${FPS}, epoch: 0 });`

const { launch } = await import(pathToFileURL(join(SKILL, 'scripts/browser.mjs')).href)
const browser = await launch()

async function open(reduced) {
  const context = await browser.newContext({ viewport: { width: 1000, height: 800 }, deviceScaleFactor: SCALE, reducedMotion: reduced ? 'reduce' : 'no-preference' })
  const page = await context.newPage()
  if (!reduced) await page.addInitScript(clockScript)
  await page.goto(`${URL_BASE}/?capture=${NAME}`)
  await page.waitForSelector('.ss-stage')
  return page
}

const step = (page) => page.evaluate(() => window.__stageshow.clock.step(1))
const mark = (page) => page.evaluate(() => document.querySelector('.ss-stage')?.getAttribute('data-mark'))

// Poster: the reduced-motion still
{
  const page = await open(true)
  await page.waitForTimeout(800)
  await page.locator('.ss-stage').screenshot({ path: join(ASSETS, 'demo.png') })
  await page.context().close()
}

// GIF: one loop, from the script's first mark to the next loop's first mark
const page = await open(false)
rmSync(frames, { recursive: true, force: true })
mkdirSync(frames, { recursive: true })
for (let i = 0; i < FPS * 10 && (await mark(page)) !== 'start'; i++) await step(page)
if ((await mark(page)) !== 'start') throw new Error('the script never reached its start mark')
// A clip, not an element shot: element shots wait on animation frames, which
// only move when this script steps the clock
const clip = await page.locator('.ss-stage').boundingBox()
let n = 0
// The script marks 'start', then later beats; the next 'start' is the seam
let later = false
for (;;) {
  const m = await mark(page)
  if (m !== 'start') later = true
  else if (later) break
  await page.screenshot({ clip, path: join(frames, `f${String(n++).padStart(4, '0')}.png`) })
  if (n > FPS * 40) throw new Error('no loop seam within 40s')
  await step(page)
}
await browser.close()
console.log(`${n} frames, ${(n / FPS).toFixed(2)}s`)

const gif = join(ASSETS, 'demo.gif')
execFileSync('ffmpeg', [
  '-loglevel', 'error', '-y', '-framerate', String(FPS), '-i', join(frames, 'f%04d.png'),
  '-filter_complex', '[0]split[a][b];[a]palettegen=max_colors=128:stats_mode=full[p];[b][p]paletteuse=dither=none:diff_mode=rectangle',
  '-loop', '0', gif,
])
console.log(`${gif}: ${(statSync(gif).size / 1e6).toFixed(2)} MB, ${readdirSync(frames).length} frames`)
