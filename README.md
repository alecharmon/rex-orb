# rex-orb

A lightweight macOS companion overlay for [Rex](https://rex.superlogical.com) that pins your favorite Rex session as a live circular orb at the top of the Rex sidebar.

## Features

- **Native Rex icons & live status** — loads the target session's actual program glyph directly from Rex's `SuperBlockIcons` bundle (Claude, Pi, Codex, Python, Node, Zsh, etc.) with live working spinner, blocked/attention pulse, and unread dot.
- **One-click & global hotkey jump** — click the orb or press **Hyper + 1** (`⌃⌥⇧⌘1`, configurable) from any app to jump straight to your pinned session.
- **Persistent Rex Lua bridge** — keeps a single connection open to local or remote (`rex hosts`) servers so status updates and session switching stay fast.
- **Right-click session switcher** — switch between any local or remote Rex session, placement style, sidebar width, and bottom spacing on the fly.

## Build & Run

Requires macOS 14+ (Apple Silicon), Xcode Command Line Tools (`swiftc`), and [Rex.app](https://rex.superlogical.com).

```sh
git clone https://github.com/alecharmon/rex-orb.git
cd rex-orb
./build.sh
open RexOrb.app
```

To install into `/Applications`:

```sh
./build.sh --install
open /Applications/RexOrb.app
```

## Configuration

Config is stored at `~/.config/rex/orb.json` (created automatically on first launch):

```json
{
  "alwaysOnTop": false,
  "backgroundColor": "#171923",
  "bottomSpacing": 6,
  "host": "local",
  "hotkey": "hyper+1",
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

After editing `~/.config/rex/orb.json`, right-click the orb → **Reload Config**.

### Tip for `sidebar-top` placement

Because an external overlay cannot push Rex's internal sidebar list downward, `sidebar-top` sits over the top ~78pt of the sidebar. If you want your first real session visible cleanly underneath it, create a blank spacer session (e.g. `orb-spacer`) at index 0 of your local sessions. Alternatively, switch **Placement** to `titlebar-gap` or `top-edge-cap`.

## License

MIT
