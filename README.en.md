# Window Gardener for macOS

A little black cat in a straw hat and mint sweater lives on the top edge of your windows and looks after a row of flowers on the windowsill.

Native macOS implementation: Swift + AppKit + CoreGraphics. **A single ~11 MB `.app`, no installer, no third-party dependencies, no system permissions** (no Accessibility, no Screen Recording, no network access).

![standing on the ledge](docs/shot-ledge.png)

> A native macOS port of [buyicxp/window-gardener](https://github.com/buyicxp/window-gardener) (Windows / C++ / Win32, MIT).
> Artwork, animation design and gameplay spec all come from the original project and are used under its MIT license.

---

## What it does

- **Perches on windows**: sits on the top edge of any window; follows drags, resizes and closes frame by frame
- **Windowsill garden**: a row of flowers sized to the window, 8 species × 3 stages (sprout → half → bloom) — **they only grow after you water them**
- **Does its own gardening**: figures out which plant is thirsty, walks over and waters it (watering can / tail-wrapped can / leg-lift, three animations in rotation), and loosens the soil
- **Full climbing chain**: fall → squashed landing → walk back to the window → leap and grab the corner → climb the side wall → pull itself over the ledge
- **Interaction**: hover to make it stop and be petted (two reactions alternate); press and drag to pick it up and swing it (pendulum physics + blended poses); let go and it either drops or gets flung
- **Eye tracking**: its pupils follow your cursor (locked on up close, drifting back when you move away)
- **Butterflies**: blooming flowers attract butterflies; the cat crouches, stares, pounces, swats and jumps for them
- **Plant your own**: right-click a flower to change species (8 kinds) or remove it; right-click bare grass to plant a new one
- **The grass stays with the window**: when the cat is dropped onto the desktop or the Dock, the garden stays where it was
- **It always comes back**: after falling to the bottom of the screen it walks to the side of the Dock and climbs back up — and occasionally a butterfly carries it up

## Requirements

- macOS 13 or later (developed and tested on macOS 27 / Apple Silicon)
- Building needs Xcode or the Command Line Tools (`swiftc`)

## Download

Grab the package for your chip from [Releases](https://github.com/Batac/window-gardener-mac/releases):

| Chip | File |
|---|---|
| Universal (runs on both Apple Silicon and Intel) | `window-gardener-macos-universal.zip` |
| Apple Silicon (M1 / M2 / M3 / M4…) | `window-gardener-macos-arm64.zip` |
| Intel (x86_64) | `window-gardener-macos-x86_64.zip` |

The same release also carries the **original Windows build** published by the upstream author: `window-gardener-v1.1-win64.exe` (mirrored unmodified; copyright and license belong to [buyicxp/window-gardener](https://github.com/buyicxp/window-gardener)).

Unzip and drag `窗口园丁.app` (Window Gardener) into `/Applications`.

**The app is not code-signed or notarized**, so Gatekeeper will block the first launch. Right-click → Open, or:

```bash
xattr -dr com.apple.quarantine "/Applications/窗口园丁.app"
```

## Build from source

```bash
git clone https://github.com/Batac/window-gardener-mac.git
cd window-gardener-mac
./build.sh
```

`build.sh` compiles both architectures, combines them with `lipo` into a universal binary, and packages three zips (with SHA-256 checksums):

```
dist/window-gardener-macos-universal.zip
dist/window-gardener-macos-arm64.zip
dist/window-gardener-macos-x86_64.zip
```

## Usage

| Action | Effect |
|---|---|
| Double-click | The cat appears on the top edge of the frontmost window |
| Press and hold the cat | Pick it up (it swings like a pendulum); release to drop or fling |
| Hover over the cat | It stops and lets you pet it |
| Right-click the cat | Settings: cat size / grass density / flower size (live) |
| Right-click a flower or bare grass | Change species, remove it, or plant a new one |
| Menu bar icon | Settings, pause, reset this row, return to the nearest window, release a butterfly, quit |
| `⌥⌘P` / `⌥⌘Q` | Pause / quit |

Config file: `~/Library/Application Support/WindowGardener/config.json` (the three sliders and a per-app flower bed).

## Differences from the Windows version

| Case | Behaviour |
|---|---|
| Window flush against the menu bar (very common on macOS) | There is no room above the window, so the cat stands on the **inside** top edge (on the title bar) and the garden is hidden — no green stripe across someone's toolbar |
| Window with room above | Same as Windows: stands on the outside edge, garden grows above it, bottom corners clipped to the window's rounded corners |
| No window to stand on | Drops to the top edge of the Dock; **the garden stays on the window it belongs to** |
| Dropped beside the Dock | Falls to the bottom of the screen → walks to the side of the Dock → climbs up (about 30% of the time a butterfly carries it up instead) |
| Traffic-light buttons | The cat stays out of the leftmost 90 px so it never blocks them |
| Window hidden behind another | Cat and garden hide together and reappear when uncovered |
| System tray | macOS has none — a **menu bar icon** is used instead |

## Known limitations

- **Window position lags by about one frame**: `CGWindowList` itself trails the window server by one commit (measured: right after `setFrame`, a query returns the previous position; it catches up within 50 ms). Going lower would require Accessibility permissions and AX notifications, which means an extra permission prompt — not done.
- **Full-screen apps / Stage Manager**: only the generic `canJoinAllSpaces` / `fullScreenAuxiliary` behaviour, no special handling.
- **Multiple displays**: coordinates and edge clamping use the screen containing the window, but this hasn't been verified on a real multi-monitor setup.
- **The Dock's width is not exposed** by any public API (the system only reports a full-screen Dock window), so the drop-zone heuristic uses a fraction of the screen width.
- No auto-update.

## Development

```
Sources/
  main.swift     entry point
  App.swift      menu bar, settings panel, flower picker, hotkeys, single instance, config
  Core.swift     screen coordinate conversion, CGWindowList enumeration and selection
  Art.swift      asset loading, scaling, mirroring, per-pixel hit testing, eye drawing
  Render.swift   transparent overlay windows, canvas composition, garden rendering
  Ticker.swift   main loop (NSTimer 60 Hz by default, CVDisplayLink behind a flag)
  Pet.swift      engine: state machine, climbing, dragging, garden, butterflies
Resources/art/   26 action groups / 114 frames + 24 plants + 4 butterflies
Tools/           dev helpers: a dummy ledge window, synthetic mouse events
```

### Debug channel

```bash
WG_DEBUG=1 ./dist/arm64/窗口园丁.app/Contents/MacOS/WindowGardener
```

- `WG_DEBUG=1`: print one status line per second (fps, frame interval, cat position/state)
- `WG_SANDBOX=1`: open a fixed test ledge so you can watch it offline
- `WG_CAT=1.6` / `WG_PLANT=1.4` / `WG_LAWN=0.8`: override the saved scale values
- `WG_CONFIG=/tmp/x.json`: use a different config path
- `WG_TICK=timer|displaylink`: switch the main loop implementation

With `WG_DEBUG` on, write a line into `/tmp/wg_cmd.txt` to drive it:

| Command | Effect |
|---|---|
| `pin <app name>` / `unpin` | Pin the target to a window (or release it) |
| `drop` / `throw` | Drop it onto the desktop / fling it |
| `below` / `belowride` | Drop it beside the Dock; the latter forces the butterfly ride |
| `thirsty` / `water` | Dry out the flowers / water them right now |
| `bfly` | Release a butterfly |
| `plantmenu` / `species <0-7>` | Open the flower picker / change species directly |
| `reset` | Reset this row of flowers |
| `panel` | Toggle the settings panel |
| `dragtest` / `swingtest` | Scripted drag / swing |
| `nowin` / `nowinend` | Pretend no window exists / restore |
| `pause` / `quit` | Pause / quit |

## License

MIT — see [LICENSE](LICENSE).

- Gameplay, animation design and artwork: [buyicxp/window-gardener](https://github.com/buyicxp/window-gardener) (MIT)
- macOS implementation: this project

Not affiliated with Apple. The Chinese name "窗口园丁" is inherited from the original project.
