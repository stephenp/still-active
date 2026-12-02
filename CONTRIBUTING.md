# Contributing / building from source

Requires Xcode 15+ / Swift 5.9+.

```sh
./scripts/build.sh   # → dist/Still Active.app, dist/StillActive.zip, dist/StillActive.dmg
```

To regenerate the app icon (`Resources/AppIcon.icns`): `swift scripts/make-icon.swift`.

For a signed release: `SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" ./scripts/build.sh`, then notarize.

> **Note:** ad-hoc signed builds get a new code signature on every rebuild, so macOS asks for Accessibility again. If a toggle in System Settings looks enabled but doesn't work, remove the entry with "–" and add the app again.

## Releasing
Bump `CFBundleShortVersionString` in `Resources/Info.plist`, build, then:
```sh
gh release create vX.Y.Z dist/StillActive.zip dist/StillActive.dmg --title "vX.Y.Z" --notes "..."
```
Asset names are unversioned on purpose, so the README's `releases/latest/download/...` links always point at the newest build.

## README image
`docs/images/hero.png` is rendered from `docs/marketing/hero.html`. Edit the HTML, then run `./scripts/render-hero.sh` (needs Google Chrome).

## Logs
```sh
log stream --predicate 'subsystem == "io.github.stephenp.StillActive"' --level info
```

## How it works
| Piece | File |
|---|---|
| Key events (private event source, marked so our own blocker ignores them) | `KeySender.swift` |
| Input pause: active `CGEventTap` on its own thread, lets key/mouse releases through, 1.5s safety timeout | `InputBlocker.swift` |
| Focus swap: Accessibility `AXFrontmost` + `activate()`, then restore | `FocusSwapper.swift` |
| Scheduling, skip rules | `AppDelegate.swift` |
| Focus-swap heads-up bubble | `HeadsUpPopover.swift` |
| Menu UI | `MenuController.swift` |
