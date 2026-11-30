# README demo

`assets/demo.gif` and `assets/demo.png` are an authored animation, not a screen recording. They are rendered from the Stageshow scene in this folder.

The scene follows the real keyboard closely:

- Every suggestion list is what the Swift engine returns for that exact prefix with the bundled `words.txt`, in the same order, with the Latin fallback last.
- The panel copies `CandidatePanel.swift`: its 210 pt width, header, separator, 18 pt Geeza Pro rows, the selected row's accent fill and the Latin tag.
- The panel appears only when there are two or more suggestions. It sits 6 pt below the caret and stays on screen.
- Space accepts the highlighted suggestion and adds a space. ↓ selects the next suggestion.

The story types `mar7aba`, `7abibi` and `fikritak`, accepting each with Space. Then it types `7ilwa`. Its top suggestion is حلوى (sweets), so ↓ selects حلوة (nice) before Space. The result is "مرحبا حبيبي فكرتك حلوة". ⌘A and Delete clear the page for the next loop.

## Render

You need a Stageshow checkout with its dependencies installed, Google Chrome and `ffmpeg`.

```sh
STAGESHOW=~/.claude/skills/stageshow   # your Stageshow checkout
mkdir -p "$STAGESHOW/examples/arabizi-demo"
cp demo/index.tsx demo/arabizi.css "$STAGESHOW/examples/arabizi-demo/"
(cd "$STAGESHOW" && node_modules/.bin/vite playground --config playground/vite.config.ts --port 5199 --strictPort) &
STAGESHOW_DIR="$STAGESHOW" node demo/record.mjs
```

`record.mjs` steps Stageshow's virtual clock at 25 fps and captures each frame at 2x. It writes a 960 × 688 GIF covering one loop of about 15 s, plus the reduced-motion poster. Set `OUT_DIR` to write somewhere other than `assets/`.

Preview it live at `http://127.0.0.1:5199/?capture=arabizi-demo`.
