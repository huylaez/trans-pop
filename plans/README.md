# Plans

One Markdown file per upcoming feature. This table is the only place that tracks status.

Statuses: `planned` → `in progress (<current milestone>)` → `done`, or `dropped`.

| # | Plan | Summary | Status |
|---|---|---|---|
| 1 | [ocr-region-translate.md](ocr-region-translate.md) | ⌥⇧D: drag a box around text that can't be selected; ScreenCaptureKit + Vision OCR, then the usual popup. Screen Recording permission, per-permission menu items and Settings rows, macOS 27 pane names. | done (shipped in 0.3, 2026-12-01; decisions in `DESIGN.md` → "6. Translate a screen area") |
| 2 | [grammar-fix.md](grammar-fix.md) | ⌥G fixes the grammar of the selection, ⌥⇧G of a screen area, on the Mac with Apple Intelligence (Foundation Models) or an optional custom LLM (user's URL, key, model), spelling-only fallback with `NSSpellChecker`; popup marks the changes, Copy / Replace. | planned |
