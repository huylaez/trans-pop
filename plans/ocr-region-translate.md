# Plan: translate a screen area (OCR)

Status is tracked in [README.md](README.md). Shipped in 0.3; the decisions that still apply are in `DESIGN.md` → "6. Translate a screen area", which wins where this plan differs (e.g. Vision's document recognizer instead of own line joining, TransPop staying active while the popup is open).

## Goal

Translate text that can't be selected (images, videos, scanned PDFs, games, text inside pictures) by dragging a box around it.

- New hotkey **⌥⇧D** (configurable): drag a rectangle on screen → TransPop reads the text in it → the usual popup shows the translation under the area.
- **⌥D is unchanged**: it translates the selection, and with nothing selected it still shows "No text selected." It does not fall back to OCR or to reading the element under the pointer.

## Flow

1. Press ⌥⇧D.
2. If Screen Recording access is missing: ask for it (see "Permissions") and stop.
3. A full-screen overlay appears on every screen: slightly dimmed, crosshair cursor. Drag to draw the area; the size is shown next to it. Esc or a click without dragging cancels.
4. The area is captured with ScreenCaptureKit, **in memory only** (never written to disk), excluding TransPop's own windows.
5. Vision reads the text on the Mac (`RecognizeDocumentsRequest`: paragraphs with lines already joined; see `DESIGN.md` → "6. Translate a screen area").
6. The text goes through the existing pipeline: `TextPreprocessor` → `TranslationService` (direction rules, engines, fallback, chunking, cache, dictionary for single words).
7. The popup opens directly under the captured area (`PopupAnchor.selection` with the area's rect): "Reading text…" → "Translating…" → translation. Nothing found → "No text found in the selected area."
8. The captured image is released as soon as recognition finishes.

## Components

| File (new) | Responsibility |
|---|---|
| `Capture/RegionSelectionOverlay.swift` | One borderless overlay window per screen, above other windows; draws the dimmed backdrop and the rectangle; reports the chosen rect in screen coordinates; Esc / click cancels |
| `Capture/ScreenAreaCapture.swift` | `SCShareableContent` + `SCScreenshotManager.captureImage(contentFilter:configuration:)` for the rect at the screen's scale; excludes TransPop windows; returns a `CGImage` |
| `Capture/TextRecognizer.swift` | Vision document request, recognition languages, paragraphs joined with blank lines |
| `Capture/ScreenRecordingPermission.swift` | `CGPreflightScreenCaptureAccess` / `CGRequestScreenCaptureAccess`, opening the Screen Recording pane |

Changes to existing code: second hotkey in `HotKeyCenter` (it registers one today), a "Translate screen area" shortcut row in Settings, new popup states, debug self-test flag for the OCR path.

## Text recognition

- Supported by Vision here (`.accurate`, macOS 27): en, fr, it, de, es, pt, zh-Hans, zh-Hant, yue, ko, ja, ru, uk, th, **vi**, ar, tr, id, cs, da, nl, no/nb/nn, ms, pl, ro, sv, fi, hi, mr. Not supported among TransPop's languages: Greek, Hebrew, Hungarian, Khmer, Lao, Filipino.
- `recognitionLanguages`: the "Translate from" language when set; with Detect language, `automaticallyDetectsLanguage = true`. Use language correction.
- Joining: done by Vision's `RecognizeDocumentsRequest` (macOS 26), which returns paragraphs in reading order with lines joined (no spaces for Chinese/Japanese). Replaces the planned own joining code; checked on rendered English, Vietnamese and Japanese text.
- When From is set to a language Vision can't read, say so in the popup instead of returning garbage.

## Permissions

- **Screen Recording** is separate from Accessibility and only needed for ⌥⇧D. Nothing asks for it until the user presses ⌥⇧D the first time.
- First use: `CGRequestScreenCaptureAccess()` shows the system prompt. Denied or not yet granted → popup: "TransPop needs Screen Recording access to read text in a screen area." + "Open System Settings ↗" (Privacy & Security → Screen & System Audio Recording).
- macOS may only apply a new Screen Recording grant after the app restarts; if capture still fails right after granting, the popup says to quit and reopen TransPop.
- Menu bar menu: one item per **missing** permission, each opening its own pane; granted permissions show no item, so with both granted the menu has none.
  - "Grant Accessibility access…" (as today) when Accessibility is missing → system prompt (first time) + the Accessibility pane.
  - "Grant Screen Recording access…" when Screen Recording is missing **and** ⌥⇧D has been used at least once (remembered in `UserDefaults`) → system prompt (first time) + the Screen & System Audio Recording pane. Users who only use ⌥D never see it.
  - Items are re-checked every time the menu opens.
- Pane names differ by macOS version: on macOS 27 the Accessibility permission is listed as **"Device Control and Data Access"** (System Settings string key `ACCESSIBILITY`; same permission, same APIs and pane URL), and Screen Recording as **"Screen & System Audio Recording"**. User-facing text that names a pane must use the name of the running macOS version.
- Settings, later phase: replace the single "Accessibility access" row with a **Permissions** section, one row per permission, each with its status, its own button, and a short note of what needs it:
  - Accessibility — "Needed to read selected text (⌥D)."
  - Screen Recording — "Needed to read text in a screen area (⌥⇧D)."

## Privacy and resources

- The captured image stays in memory and is released after recognition; recognition runs on the Mac. Only the recognized text is sent to the translation engine, exactly like selected text.
- Release builds log nothing (`AppLog` / `RequestTrace`).
- No third-party dependencies: ScreenCaptureKit, Vision, AppKit only.
- Overlay windows exist only while selecting; nothing runs in the background between uses.

## Milestones

1. **O1 Permission + hotkey:** second hotkey ⌥⇧D, Screen Recording check/request, permission popup. Done when: first ⌥⇧D shows the system prompt; with access denied the popup explains and opens the right pane.
2. **O2 Area selection:** overlay on all screens, drag / Esc / cancel, rect in screen coordinates. Done when: works on multiple screens and over full-screen apps.
3. **O3 Capture + OCR:** ScreenCaptureKit capture of the rect, Vision recognition, joining. Done when: text from an image and a paused video is read correctly in English and Vietnamese; nothing is written to disk.
4. **O4 Translate + popup:** pipeline and popup under the area, new states. Done when: single words show the Dictionary button; long text is chunked.
5. **O5 Settings:** "Translate screen area" shortcut row; then the Permissions section with one row per permission.
6. **Permission wording:** rename user-facing text that names the Accessibility pane (menu item, Settings row, popup message, README, `DESIGN.md`) to the running macOS version's pane name ("Device Control and Data Access" on macOS 27). Deferred until this feature on purpose.
7. Update `DESIGN.md`, README, tests and mockups.

## Open questions

- Show the recognized text somewhere (e.g. a small "Recognized text" line) so a wrong translation can be traced to an OCR error?
- Default shortcut ⌥⇧D: check it doesn't clash with common apps; Option+Shift-only shortcuts registered fine in the ⌥D test, but verify on macOS 26.
