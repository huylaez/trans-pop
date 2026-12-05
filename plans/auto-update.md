# Plan: check for updates and auto-update

Status is tracked in [README.md](README.md).

## Goal

TransPop finds out when a new release is out and, when the user clicks Update Now, installs it and relaunches, with permissions kept. Everything lives in Settings, off by default and never asked about; a known update adds one item to the menu bar menu and is never pushed while the user works (decided 2026-12-05). Built with Apple frameworks only (Foundation, Security, AppKit), for a build that is not notarized and is signed with the project's own certificate (`DESIGN.md` → "Release signing").

## Why it works without an Apple Developer ID

- **No Gatekeeper prompt for updates.** "Open Anyway" comes from the quarantine attribute that browsers add to downloads. A file the app downloads itself with `URLSession` has none (TransPop doesn't set `LSFileQuarantineEnabled` and isn't sandboxed), so the updated app opens like the installed one. Users still pass Gatekeeper once, on the first manual install. To be confirmed in U3.
- **Permissions carry over.** Accessibility and Screen Recording are keyed to the designated requirement, `identifier "local.transpop.TransPop" and certificate leaf = H"2cfd3c…"`, the same for every release signed by `scripts/make-dmg.sh`.
- **The download is checked against the certificate, not against GitHub.** Before anything is replaced, the new app must satisfy that exact requirement. Someone who could change the release files (a taken-over account, a swapped asset) still can't sign with the certificate's private key, which is only in the maintainer's keychain. HTTPS protects the download in transit; the signature decides.

## Check

- **Source:** `GET https://api.github.com/repos/huynguyen-swe/trans-pop/releases/latest` (drafts and pre-releases are never "latest"). Read `tag_name` (`v0.4.1` → `0.4.1`), `html_url`, `body` (release notes) and the asset named `TransPop.dmg` (`browser_download_url`, `size`). Header `User-Agent: TransPop/<version>` (GitHub requires one) and `Accept: application/vnd.github+json`; no token. Unauthenticated limit: 60 requests an hour per IP, far above one a week.
- **Compare** `CFBundleShortVersionString` numerically, part by part (`0.4.10` > `0.4.9`); only a higher version counts. Anything unreadable (no tag, no DMG asset, not JSON) is "couldn't check", never an update.
- **When:**
  - **Check for Updates** button in Settings, any time.
  - Automatically only when the user turns on "Check for updates automatically" in Settings (**off by default**; no first-launch question, no prompt to turn it on). Then about once a week, with **no timer** (decided 2026-12-05): the date of the last check is stored, and the app checks only at two moments it is woken for anyway, when 7 days have passed since that date: 1 minute after launch (every login with Launch at login), and 1 minute after the Mac wakes from sleep (`NSWorkspace.didWakeNotification`). Between them nothing runs; idle stays as measured for 0.4.1. A Mac that neither sleeps nor restarts for weeks checks at its next wake or launch, which is fine for updates.
- **Skip This Version** stores the version; automatic checks don't show it again, the button does.
- An update found is kept (version, notes URL, asset) until it is installed, skipped or superseded, so Settings can show it whenever it opens.
- Debug builds check (to test the UI) but never install: their signature is the developer's own.

## UI

A new **Updates** section in Settings (after General), plus one menu bar menu item while an update is known. No window of its own, no notification, no badge on the icon: nothing appears until the user opens the menu or Settings.

**Menu bar menu:** while an update is known and not skipped, "Update to TransPop ‹version›…" sits right above "Settings…" (after the separator below the actions), not at the top, so the actions stay where they are. Clicking it opens Settings scrolled to the Updates section, where Update Now and Skip This Version are. The item goes away once the update is installed or skipped. In practice it appears after an automatic check (a manual check runs in Settings, where the update already shows).

**Settings → Updates:**

| Row | Control |
|---|---|
| Check for updates automatically | Toggle, **off**. Subtitle: "Once a week, TransPop asks GitHub for the latest release. Updates are installed only when you click Update Now." |
| Status line + **Check for Updates** | "Last checked ‹date›." / "Checking…" / "TransPop ‹version› is the latest version." / "Couldn't check for updates (‹reason›)." |

When an update is known, the status line becomes "TransPop ‹version› is available (you have ‹current›). Release notes ↗" (opens the release page, so the app doesn't render Markdown) with **Update Now** · **Skip This Version**. Closing Settings is "later"; nothing installs without the click.

- Installing: progress in place of the buttons ("Downloading… 3.1 of 5.8 MB", "Checking the signature…", "Installing…"), with Cancel until the replace step starts. The app then relaunches.
- Any failure: "Couldn't install the update (‹reason›)." with **Download ↗** (opens the release page) so the user can install it by hand.

## Install

1. Download `TransPop.dmg` with a `URLSession` download task into a fresh folder under `~/Library/Caches/local.transpop.TransPop/Updates/`. Check the size against the asset's `size`.
2. Mount it read-only and hidden: `hdiutil attach -nobrowse -readonly -noautoopen -mountrandom <tmp> <dmg>` (`Process`, the tool ships with macOS). Find `TransPop.app` at the volume root.
3. Copy it with `ditto` into a replacement folder on the same volume as the installed app (`FileManager.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: Bundle.main.bundleURL, create: true)`), then detach the image.
4. **Verify the copy**, refusing on any failure:
   - `SecStaticCodeCreateWithPath` + `SecStaticCodeCheckValidity` with flags `kSecCSStrictValidate | kSecCSCheckAllArchitectures | kSecCSCheckNestedCode` and the requirement above (`SecRequirementCreateWithString`). The requirement string lives in one Swift constant; a unit test checks it against `CERTIFICATE_SHA1` in `scripts/make-dmg.sh`, so the two can't drift.
   - `CFBundleIdentifier` is `local.transpop.TransPop` and `CFBundleShortVersionString` equals the release's version and is higher than the running one (no downgrades).
5. Replace: `FileManager.replaceItemAt(Bundle.main.bundleURL, withItemAt: newApp)`, an atomic swap on the same volume. The running process keeps its already-loaded code.
6. Relaunch: start `/bin/sh -c 'while kill -0 <pid> 2>/dev/null; do sleep 0.2; done; open "<path>"'` detached, then `NSApp.terminate`. The new app starts once the old one has quit, so the hotkeys and the menu bar item are never registered twice.
7. Clean up the download and staging folders, on success and failure, and on the next launch.

**Only offered when it can work**; otherwise Settings shows **Download ↗** (release page) instead of Update Now:

- The app isn't writable by the user (`FileManager.isWritableFile` on the bundle and its folder), e.g. installed by another admin account. No authorization prompt (a privileged helper is out of scope).
- The app runs translocated (its path is under `/private/var/folders/…/AppTranslocation/`, i.e. it was opened from the DMG or Downloads with quarantine). Settings says to move TransPop to Applications first.
- Debug builds.

## Privacy

- Out of the box TransPop never contacts GitHub. A request goes to `api.github.com` only when the user clicks Check for Updates, or once a week after turning on automatic checks: GitHub sees the IP and the `User-Agent` (app version). Nothing else; no ID, no settings, no text.
- The download comes from GitHub's release storage, only after Update Now. README → Privacy and `DESIGN.md` say so.

## Self-tests

Debug-only, like the others:

- `--selftest-update-check`: runs a check against GitHub and prints the release found and the comparison.
- `--selftest-update-install <TransPop.dmg> --into <folder>`: runs steps 2–5 against a local DMG and a copy of the app in `<folder>`, printing each step. Used to test a real install without publishing a release.

## Milestones

1. **U1 Check.**
   - Release lookup, version comparison, the weekly schedule behind the toggle, Skip This Version, the stored update.
   - The Settings Updates section (without Update Now) and the menu bar item that opens it.
   - Unit tests: version comparison (`0.4.10` > `0.4.9`, equal, older, junk), release JSON parsing (missing tag, missing asset, pre-release fields ignored), schedule (no timer and no request while the toggle is off, a check at launch and on wake only when 7 days have passed since the last one, none before, skip honored only for automatic checks), the menu item shown only for a known, unskipped update.
2. **U2 Install.**
   - Download with progress and Cancel, mount, copy, verify, replace, relaunch, cleanup; the fallbacks to Download.
   - Unit tests: the requirement constant matches `scripts/make-dmg.sh`; verification refuses an ad hoc signed app, an app signed with another certificate, a wrong bundle ID, a lower or equal version, a tampered bundle (a resource changed after signing); translocated and read-only paths fall back to Download.
3. **U3 Measure and ship.**
   - With `--selftest-update-install`: a DMG from `scripts/make-dmg.sh` installs over a copy of the current release; the new app has no quarantine attribute (`xattr -l`), opens without a Gatekeeper prompt, keeps Accessibility and Screen Recording (⌥D and ⌥⇧D work without touching System Settings). On the M4 (macOS 27) and the M2 (macOS 26).
   - Idle CPU and wakeups unchanged with automatic checks on (as measured for 0.4.1).
   - `DESIGN.md`: a new section "10. Updates" (check, install, verification, fallbacks, privacy) and the Settings table; README: Privacy and Settings. Release 0.5. Its notes say updates from 0.5 on can install themselves from Settings; 0.5 itself is installed by hand.
   - First real end-to-end run: 0.5 updating to the next release.

## Decided (2026-12-05)

- Automatic checks are off by default, and the app never asks whether to turn them on. When on, they run about once a week, at launch or wake only (no timer).
- Everything is in Settings: the toggle, Check for Updates, and an available update with Update Now and Skip This Version.
- A known update adds "Update to TransPop ‹version›…" to the menu bar menu, right above "Settings…"; it opens Settings at the Updates section. No window of its own, notification or badge.
- Nothing installs without Update Now; there is no install-automatically option.
- Release notes are a link to the release page, not rendered in the app.
