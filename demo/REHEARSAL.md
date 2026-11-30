# Rehearsal notes

Rendered November 30, 2026 with headless Chrome on macOS 26 (Apple Silicon). The output is 960 × 688 and 25 fps, with 373 frames in one 14.9 s loop. The GIF is 0.88 MB.

## Starting point

The scene started from Stageshow's `close-up` gold: one real window, chrome and all, at a size where its type reads, running off the bottom of the stage. It uses the "stage with gutters" layout: a calm cool ground, the window inset 56 px each side and 28 px from the top, with its foot cropped. The candidate panel is anchored UI, not a satellite. It floats over the window and can cross its right edge, as the real panel crosses window edges.

## Changes from the gold

- The content comes from the product. The panel geometry and colors come from `CandidatePanel.swift`; the selected fill (#006DFE) and the panel ground (#E4E4E4) were sampled from a real capture. The suggestion lists are the Swift engine's output for every prefix.
- The selection change and the per-keystroke panel resize are instant, as `CandidatePanel` rebuilds its rows without animation. Only the panel's open and close fade (0.1 s and 0.14 s) are added.
- The reset is visible: ⌘A selects the text, then Delete clears it, with keycaps shown.

## What was checked

- `film.mjs` contact sheets of the whole loop, plus a sheet of every 12th frame of the rendered GIF. All 25 prefixes show the expected inline preview and panel, and the lone `7` shows no panel.
- The loop seam. The last and first frames match: an empty page with a caret, and the Delete keycap has finished fading.
- The ↓ beat frame by frame. The highlight and the text colors change on the same frame, with no mixed-color frame.
- The poster at 880 px on a dark page and at 358 px in a 390 px phone column. At 358 px the editor text is about 18 px and the suggestion rows about 13 px. The header hint is about 8 px; it is secondary.
- `tsc --noEmit -p playground` reports no errors in this scene. Its only error comes from the unrelated `board` example.

## Gate lines judged intentional

`film.mjs --gate` reports three lines:

- **`uneven inset` on the title bar.** The kit's macOS chrome has a centered "Untitled" title with the traffic lights on the left, like a real document window.
- **`empty pane`, twice.** The page holds one line of text, and the space under it is where the five-row panel opens (`ma`, `mar7a`, `fikri`). Making the stage shorter would cut the panel off. The opening frame is an empty document, by design.

Motion candidates: `jump` and `settle snap` on the panel are its instant resize between prefixes. `handoff shift` on the Latin tag happens when the panel moves from the screen-edge clamp to the caret.

## Not checked

- No `compact` design. A README GIF is one raster, so the 358 px view is the wide design scaled down.
- Light only. The GIF has its own ground, so GitHub's dark theme shows the same light scene.
- Rendering on GitHub itself, including whether it honors the reduced-motion `<picture>` source, was not checked here.
