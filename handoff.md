# Seen — Handoff

## Status

**v0.1.5 is shipped.** Release, cask on `main`, and the `execsumo/tap` cask
all carry the same sha256 as the published `Seen-0.1.5.dmg`, so
`brew install --cask execsumo/tap/seen` resolves. There is no known blocking
work or required feature work remaining.

**v0.1.4 is a botched release; do not treat its tag as shipped.** Its workflow
run failed at the cask push four times. One early attempt did complete, so the
v0.1.4 cask reached both `main` and the tap — but a later retry rebuilt the
DMG (a notarized, stapled DMG is not reproducible, so the hash changed),
replaced the release asset, and then died before updating either cask. Both
were left pointing at a sha256 the published asset no longer had. v0.1.5
supersedes it; v0.1.4 was left as-is rather than re-cut.

That failure mode is now designed out — see "Release workflow" below.

**Merged:** the `design/terminal-brutalism` restyle to the "High-Performance
Terminal" system in `DESIGN.md` is complete. It builds clean, tests pass, and
the composed screens (menu, Settings, onboarding) were walked by hand on a
real macOS build and confirmed — see "Verified" below.

The project is a macOS 15+ menu-bar app that captures screenshots and OCR, and
exposes them to AI tools through MCP, a CLI, or raw HTTP over a per-user Unix
socket.

## Review pass (post-v0.1.5, unreleased)

A full review of the codebase landed correctness and robustness fixes on top of
v0.1.5. Builds clean with zero warnings; **71/71** headless tests pass (four
regression tests added). Not yet released — `Seen.version` is unchanged.

**Bugs fixed**

- Settings changes to the save directory never reached in-flight captures:
  `Composition` captured a one-shot config snapshot. `AppSettings` now keeps a
  lock-protected `CaptureConfigBox` that `makeConfigurationProvider()` reads,
  and `saveDirectoryPath` republishes on change (regression test included).
- `seen targets --json` interpolated Swift struct descriptions instead of
  emitting JSON; it now encodes real `{"displays": [...], "apps": [...]}`.
- `seen open` failed silently on a bad config or missing directory and ignored
  `open`'s exit status; it now reports each failure and exits non-zero.
- `HotkeyManager` ignored `InstallEventHandler`/`RegisterEventHotKey` status.
  It now checks both, installs the event handler once, and registers the new
  combo *before* dropping the old one, so a failed re-registration (combo taken
  by another app) leaves the previous hotkey in force instead of silently
  disabling capture.
- `SetupMCPJSON.merge` silently discarded a present-but-wrong `mcpServers`
  value (e.g. a string from a typo) and overwrote it; it now throws
  `SetupError.malformedMCPServers` and leaves the file untouched.
- Atomic writes in `SetupMCPJSON`/`SetupSkill` did not preserve the original
  file mode (0600 → 0644) and leaked the temp file on rename failure; both are
  now fixed (permission test included).
- `UDSHTTPServer` left the socket file behind on stop/failure and swallowed
  malformed requests; it now unlinks the socket on stop/failed and answers 400.
- `SessionManager` counted expired-but-uncollected sessions against the
  concurrency cap; `start()` reaps them first (regression test included).
- `ProcessRunning` blocked a cooperative-pool thread in `waitpid`; the wait now
  runs on a global queue via `withCheckedContinuation`.
- `VisionTextRecognizer` ran Vision's synchronous `perform` inline on the
  cooperative pool; recognition now runs on a background thread via a
  continuation (there is no async `perform` overload — an `await` there is a
  no-op warning).

**Smaller cleanups**

- Zero compiler warnings on a clean build: cleared the `AppState` implicit
  strong-`self` capture (the event Task now captures `coordinator` directly),
  a captured-`var` warning in `ProcessRunning`, and missing `import Combine`
  in three SeenApp files.
- Hotkey recording monitor passes modifier-less keystrokes through instead of
  swallowing them; onboarding scene is a `Window` (not `WindowGroup`); the
  1s/0.5s permission tickers are `@State`-held publishers instead of being
  rebuilt on every re-render; missing `import Combine` warnings cleared; the
  `hotkeyModifiers` default test asserted 4352 while the code (and
  `ARCHITECTURE.md`) intend 6400 (⌃⌥⌘) — the test was wrong and is fixed.
- `seen capture --app --display 1` (etc.) silently preferred one target flag;
  conflicting flags now error instead of capturing something other than what
  was asked for.
- `SetupSkill`'s dev-path walk-up could pick a stale *installed* skill from an
  ancestor directory (e.g. `~/.claude/skills/seen`) as the source; the skill
  is now only accepted at a repo root (marked by `.git`/`Package.swift`)
  (regression test included).
- `Hotkey.keyName` covered letters/digits/F-keys only; punctuation, brackets,
  and keypad combos rendered as "Key41"-style chips. Map extended (US ANSI).
- Menu "Capture Now" swallowed capture/push errors via `try?`; failures are
  now logged the way the hotkey path logs them (the menu closes on action, so
  an in-menu error state would never be seen).

**Reviewed and deliberately left alone**

- Relaunch race (new instance binds the socket while the old still holds it):
  `start()` unlinks any existing socket before binding and nothing unlinks on
  quit, so the new instance always wins the path.
- `seen setup` overwriting a differing `seen` MCP entry: matches the documented
  contract in `docs/api.md` ("applied or already current").
- `Unmanaged.passUnretained(self)` as Carbon `userData`: safe while
  `Composition` retains `HotkeyManager` for process lifetime (now documented
  in the code).
- Session 3-strike failure ending without a distinct signal: each failure
  already emits `.captureFailed` before `sessionEnded`, and a distinct end
  reason would be an API contract change (new `SessionInfo` field or event),
  so it is deferred rather than slipped into a review pass.

## Verified

- 67/67 headless tests pass; builds were clean with zero warnings.
- Release workflow, signing, notarization, Homebrew cask publication, and DMG
  checksums were verified for v0.1.3.
- MCP works end-to-end over stdio, including inline image results.
- Screen Recording permission onboarding and the quit/reopen flow were tested
  against a real grant cycle.
- All-display and window-target captures work. App-target capture is the only
  capture target not explicitly verified in a live run.
- `seen setup` supports Claude Code, Codex, Cursor, and Antigravity, including
  MCP configuration merging and skill installation.
- The working tree was clean on `main` at the last handoff review.

## Resume here — `design/terminal-brutalism`

The 2026-08-29 restyle to `DESIGN.md` was authored on Linux, where the macOS SDK
does not exist, so it has never been type-checked, linked, or rendered.

**What changed**

- `SeenApp/DesignSystem.swift` rewritten: the old "Paper" language is gone.
  Dark-only palette, JetBrains Mono type scale, 1px borders, 0px radii, tonal
  depth instead of shadows. New components: `StatusTag` (was `StatusPill`),
  `HRule`, `InfoNote`, `CommandLineText`, `BlockCursor`, `Marker`,
  `TerminalSegmented`, `Terminal{Primary,Secondary}ButtonStyle` (were
  `Paper*ButtonStyle`), `MenuBarRowLabel`.
- `MenuContent`, `SettingsView`, `OnboardingView`, `SeenApp` updated to match.
  Windows were widened for mono's advance: menu 280→340, settings 660×480→720×540,
  onboarding 420×340→460×440.
- `Picker(.segmented)` in Destination replaced by `TerminalSegmented` — the
  system control cannot be squared off. Same binding, same three options.
- `NSApplication.appearance` pinned to `.darkAqua`; each root view also sets
  `.preferredColorScheme(.dark)`.
- JetBrains Mono Regular/Medium/SemiBold/Bold (OFL 2.304) added under
  `Sources/SeenApp/Resources/Fonts`, declared via `.copy` in `Package.swift`,
  and copied to `Contents/Resources/Fonts` by `scripts/bundle.sh`. `SeenFonts`
  registers them with `CTFontManagerRegisterFontsForURL` at first font
  resolution and falls back to the system monospace face if they are missing.

**Verified**

- **On macOS (Darwin 25.5.0, arm64):** `swift build` completes clean — no
  errors, no warnings — and `swift run SeenTests` is 67/67. The restyle
  type-checks and links.
- On Linux, where the branch was authored: `swiftc -parse -swift-version 6`
  over `Sources/SeenApp` is clean, `Package.swift` parses, `bash -n
  scripts/bundle.sh` passes.
- A mechanical conformance check against `DESIGN.md` passes 29/29 — every
  colour in the token block traces to a value in `DESIGN.md`, every named type
  step matches the spec's frontmatter (size, weight, line height, letter
  spacing), spacing sits on the 4px baseline, and there is no `cornerRadius`,
  `RoundedRectangle`, `Capsule`, `.shadow`, or proportional font left in
  `Sources/SeenApp`.
- An intra-module check confirms all 45 `SeenTheme`/`SeenType`/`SeenFonts`
  member references resolve and all 62 call sites of the 24 in-module
  components match their synthesised memberwise initialisers.
- `./scripts/bundle.sh --no-install` builds and signs clean with the Developer
  ID identity, and `Seen.app/Contents/Resources/Fonts/` contains all four
  JetBrainsMono TTFs plus OFL.txt. The bundle launches and runs.
- `swift scripts/FontCheck.swift build/Seen.app` **passes on macOS**: all four
  faces register, the name "JetBrains Mono" resolves to JetBrains Mono with no
  fallback, each weight maps to a distinct real face (Regular/Medium/SemiBold/
  Bold, not one face synthesised four ways), and i/W/0/l all advance 60.0pt at
  100pt — exactly 0.6em. Re-run it after any change to the font pipeline.

**Verified visually — the design system**

`scripts/DesignProof.swift` was rendered on macOS (1960x2658 @2x) and the image
inspected. Confirmed against `DESIGN.md`:

- Type is genuinely JetBrains Mono — the dotted zero and slab-serifed `l` are
  visible — across all six named steps, each clearly distinct.
- Near-black ground throughout. Every corner square; no rounded shape, no
  capsule, no shadow, nothing rendering in light mode.
- 1px borders read clearly against the ground and carry the hierarchy, with the
  tonal ladder (base / sunken / elevated / raised / high) legible as depth.
- Amber `#FFB46E` reads as the primary action colour: the filled button with
  near-black `#4B2800` text, the selected segmented cell, the accented menu row,
  the app mark. The secondary button is a 1px border with no fill, as specified.
- The code block renders green `$` and blue path on the sunken ground; the
  `> ` marker replaces the icon bullet; status tags are sharp tinted boxes.

**Known behaviour: ligatures are on.** JetBrains Mono ships programming
ligatures and they are enabled by default, which suits the spec's stated "IDE
aesthetic" but means `CommandLineText` renders a path containing `->`, `!=`, or
`<=` as a ligature glyph rather than the literal characters. Left as-is
deliberately; if literal fidelity matters more than the IDE look for that one
component, build its font from an `NSFontDescriptor` with common ligatures
disabled rather than turning them off system-wide.

**Verified: the composed screens**

A human click-through against a real `./scripts/bundle.sh --no-install` build
confirmed `MenuContent`, `SettingsView`, and `OnboardingView` render correctly
in the restyled system — no clipping in the tight spots (onboarding two-button
row, Hotkey pane's key-chip row, Permissions row's trailing tag + button
column), AppKit-drawn surfaces (folder picker, Capture App submenu) honour the
pinned dark appearance, and motion (Hotkey pane's block cursor, menu-bar status
square pulse) behaves as designed.

One follow-up landed from the click-through: the save-directory row in
Settings → General used `CommandLineText` (a green `$` prompt and blue path in
`SeenType.code` at 14px), which is styled for terminal/code output per
`DESIGN.md`, not a plain path readout. Replaced with an unprefixed path in
`SeenTheme.Term.dim` at 12px, same monospace/bordered/sunken-background
treatment.

## Non-blocking caveats

- The Developer ID auto-detection fix in `scripts/bundle.sh` landed, but has
  not been exercised locally on a real Mac. Release signing itself is verified.
- `Seen.version` is hand-maintained; update it when cutting the next release.
- `seen` human-readable output is functional but somewhat raw.
- App-target capture remains worth checking if that capture mode matters.

## Optional future enhancements

These are deliberately not required for the current release:

- Loopback HTTP/TCP support for clients that cannot use stdio or Unix sockets.
- Launch at login.
- A dedicated app icon asset.
- WebP encoding and evidence-based format checks for additional harnesses.

## Development notes

- Build and test with:
  ```sh
  swift build
  swift run SeenTests
  ```
- Build/install the app with `./scripts/bundle.sh` or use
  `./scripts/bundle.sh --no-install`.
- `docs/api.md` is the normative API/CLI/MCP contract; update it before
  changing those surfaces.
- `ARCHITECTURE.md` is the design reference.
- No Xcode project is used; Swift Package Manager and Command Line Tools are
  sufficient.

### Release workflow

Two invariants hold the Homebrew casks and the published DMG together. Both
exist because a notarized, stapled DMG is **not byte-reproducible**: rebuilding
the same version yields a different sha256 every time.

1. **A published asset is never replaced.** The upload step passes
   `overwrite_files: false`, so `action-gh-release` skips an asset that already
   exists rather than deleting and re-uploading it. Whatever was published first
   for a given version stands permanently. Without this, any run that replaced
   an asset and then failed before the casks were updated left both casks
   describing a file that no longer existed — how v0.1.4 broke `brew install`.
2. **The casks describe the published asset, not the local build.** The
   `Resolve published asset checksum` step downloads the release asset back and
   hashes *that*; the cask edit uses `steps.published.outputs.sha256`, never
   `steps.meta.outputs.sha256` (this run's build). On a retry of an
   already-published version the two differ, and the step logs both before
   proceeding with the published one.

Together these make a re-run idempotent: it converges on the asset that is
actually downloadable instead of drifting away from it. If a version's asset is
ever genuinely wrong, the fix is to cut a new version — not to re-run, which
will now deliberately keep the existing asset.

The cask commit is also retried against a freshly fetched `main` (see the loop
in `Commit and push cask update`), because `actions/checkout` leaves the runner
on the tag's commit, which is usually behind `main` by the time the job gets
there.

### Release secrets

`.github/workflows/release.yml` uses five repo secrets: `APPLE_CERTIFICATE`
and `APPLE_CERTIFICATE_PASSWORD` (Developer ID import), `APPLE_API_KEY`,
`APPLE_API_KEY_ID` and `APPLE_API_ISSUER_ID` (notarization), plus `GH_PAT`.

`GH_PAT` is **account-wide**: it carries write access to every `execsumo`
repo, not just this one and the tap. The tap's `AGENTS.md` used to describe it
as a fine-grained token scoped to `execsumo/homebrew-tap` alone; that was never
true of the token actually in use. Treat it as a credential that grants write
to the whole account when deciding where it may be referenced, and prefer
narrowing it to a per-project fine-grained PAT.

Note that the cask push to *this* repo's `main` does not actually depend on
`GH_PAT`. `actions/checkout` leaves an `http.https://github.com/.extraheader`
credential in the local git config that applies to every github.com URL, so
the `git remote set-url origin https://execsumo:${GH_PAT}@...` line is
decorative there — the push authenticates as `GITHUB_TOKEN`, which the job
already grants `contents: write`. `GH_PAT` is load-bearing only for the tap
step, which clones a *different* repo into a fresh directory the extraheader
does not cover.
