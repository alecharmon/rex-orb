# rex-orb

A lightweight macOS companion overlay for [Rex](https://rex.superlogical.com) that pins your favorite Rex session as a live circular orb at the top of the Rex sidebar.

<p align="center">
  <img src="docs/orb.png" width="380" alt="rex-orb showing a live session orb above the Rex sidebar session list">
</p>

## Features

- **Native Rex icons & live status** — loads the target session's actual program glyph directly from Rex's `SuperBlockIcons` bundle (Claude, Pi, Codex, Python, Node, Zsh, etc.) with live working spinner, blocked/attention pulse, and unread dot.
- **One-click & global hotkey jump** — click the orb or press **Hyper + 1** (`⌃⌥⇧⌘1`, configurable) from any app to jump straight to your pinned session.
- **Persistent Rex Lua bridge** — keeps a single connection open to local or remote (`rex hosts`) servers so status updates and session switching stay fast.
- **Right-click session switcher** — switch between any local or remote Rex session, placement style, sidebar width, and bottom spacing on the fly.
- **Launch at Login** — right-click the orb → **Launch at Login** (uses `SMAppService`, macOS 13+).

## Install

Requires macOS 14+ and [Rex.app](https://rex.superlogical.com). Releases ship a universal binary (arm64 + x86_64).

### Homebrew (recommended)

```sh
brew install --cask alecharmon/tap/rex-orb
```

Homebrew 7+ asks you to trust third-party taps once before installing. If the install refuses to load the cask, run:

```sh
brew trust alecharmon/tap
```

The release is ad-hoc signed rather than notarized, and Homebrew's postflight clears the download's quarantine flag for you. If macOS still says the app "cannot be opened because the developer cannot be verified", clear it manually:

```sh
xattr -dr com.apple.quarantine /Applications/RexOrb.app
```

Upgrade and uninstall with Homebrew as usual:

```sh
brew upgrade --cask rex-orb
brew uninstall --cask rex-orb
```

Your settings in `~/.config/rex/orb.json` are never touched by the cask, so an uninstall and reinstall keeps your target session. Delete that file yourself for a clean slate.

### Build from source

Requires Xcode Command Line Tools (`xcode-select --install` for `swiftc`, `lipo`, `codesign`).

```sh
git clone https://github.com/alecharmon/rex-orb.git
cd rex-orb
./build.sh --help
./build.sh --arch universal --zip   # -> dist/rex-orb-<version>-universal.zip
./build.sh --install
open /Applications/RexOrb.app
```

| Flag | Effect |
| --- | --- |
| `--arch arm64\|x86_64\|universal` | Build target (default: host arch) |
| `--install` | Copy the built app to `/Applications` |
| `--zip` | Zip to `dist/` with a `.sha256` (used by releases) |
| `--uninstall` | Remove `/Applications/RexOrb.app` (keeps config) |
| `--version` / `--help` | Print version / help |

`MACOS_MIN` overrides the minimum macOS version (default `14.0`). The version comes from the `VERSION` file and is stamped into `Info.plist` (`CFBundleShortVersionString` and `CFBundleVersion`); every build is ad-hoc codesigned.

## Usage

- **Click the orb** — jump to the pinned session.
- **Hotkey** — `Hyper + 1` (`⌃⌥⇧⌘1`) works from any app; change it with `hotkey` in the config.
- **Right-click the orb** — switch sessions (local and remote `rex hosts`), placement, sidebar width, spacing under the orb, keep-on-top, reload config, or **Quit**.

RexOrb is a menu-bar accessory app with no Dock icon, so right-click → **Quit Rex Orb** is the normal way to stop it.

## Configuration

Config is stored at `~/.config/rex/orb.json` (created automatically on first launch):

```json
{
  "alwaysOnTop": false,
  "backgroundColor": "#171923",
  "bottomSpacing": 6,
  "host": "local",
  "hotkey": "hyper+1",
  "launchAtLogin": false,
  "orbSize": 42,
  "placement": "sidebar-top",
  "session": "",
  "sidebarWidth": 238,
  "titlebarOffset": 34
}
```

| Key | Description |
| --- | --- |
| `host` | `"local"` or any host label from `rex hosts` |
| `session` | Session label or `session:...` ID (empty picks the first session) |
| `hotkey` | Global shortcut (e.g. `"hyper+1"`, `"cmd+shift+1"`, `"ctrl+opt+a"`, or `""` to disable) |
| `placement` | `"sidebar-top"`, `"titlebar-gap"`, or `"top-edge-cap"` |
| `bottomSpacing` | Extra spacing in points underneath the orb/label (`0`–`32+`) |
| `orbSize` | Diameter of the circular orb in points (default `42`) |
| `sidebarWidth` | Width of your Rex sidebar in points (default `238`) |
| `titlebarOffset` | Top offset below Rex's window titlebar in points (default `34`) |
| `backgroundColor` | Hex fill matching your Rex sidebar theme (default `"#171923"`) |
| `alwaysOnTop` | Keep orb visible even when switching away from Rex |
| `launchAtLogin` | Start RexOrb when you log in, via `SMAppService` (or right-click → **Launch at Login**) |

After editing `~/.config/rex/orb.json`, right-click the orb → **Reload Config**.

### Tip for `sidebar-top` placement

Because an external overlay cannot push Rex's internal sidebar list downward, `sidebar-top` sits over the top ~78pt of the sidebar. If you want your first real session visible cleanly underneath it, create a blank spacer session (e.g. `orb-spacer`) at index 0 of your local sessions. Alternatively, switch **Placement** to `titlebar-gap` or `top-edge-cap`.

## Troubleshooting

- **The hotkey does nothing** — another app may already own `Hyper + 1`. Pick a different `hotkey` in the config and choose **Reload Config**, or set `hotkey` to `""` to disable it.
- **Quitting** — there is no Dock icon. Right-click the orb → **Quit Rex Orb**.
- **The orb disappears** — it hides whenever Rex is not the frontmost app. Untick/disable that by setting `alwaysOnTop` to `true` (right-click → **Keep Visible Over Other Apps**).
- **Status looks stale** — right-click → **Reconnect** restarts the Rex bridge.
- **Remote sessions** — set `host` to a label from `rex hosts`. Switching to a remote session costs one round-trip over that host's transport (Tailscale/SSH), so local sessions switch noticeably faster.

## Requirements

- macOS 14 (Sonoma) or newer, Apple Silicon
- [Rex.app](https://rex.superlogical.com) running locally, with the `rex` CLI available (the app finds it inside `Rex.app` or on `PATH`)

## Releases

Versions live in the `VERSION` file. Pushing a tag `vX.Y.Z` that matches it triggers `.github/workflows/release.yml`, which builds `--arch universal`, publishes a GitHub Release with `rex-orb-X.Y.Z-universal.zip` plus its `.sha256`, and bumps the cask.

The cask lives in [`alecharmon/homebrew-tap`](https://github.com/alecharmon/homebrew-tap). The workflow only rewrites its `version` and `sha256` lines, so the quarantine postflight, requirements, `uninstall` stanza and caveats stay intact. That bump runs when a `TAP_TOKEN` secret (PAT with `contents:write` on the tap) exists; otherwise edit the two lines by hand.

## License

MIT
