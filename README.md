<div align="center">

<img src="icon_1024.png" width="120" alt="ClaudeNetMon" />

# ClaudeNetMon

**A tiny macOS HUD that tells you the _truth_ about your proxy path to the Claude API.**

Floating desktop widget **or** menu-bar item · quiet when healthy, colored only when it matters.

</div>

---

## Why

If you run **Claude Code** (or any Claude API app) through a proxy — e.g. **Clash Verge / mihomo** with a US exit node from mainland China — you've probably seen Claude **retry** for no obvious reason while your proxy "looks fine".

The catch: a normal latency ping (a 1-byte packet) can come back in ~270 ms while the **real request to `api.anthropic.com` takes 3+ seconds** because the long cross-Pacific link drops packets during the TLS handshake and large request bodies. The ping is green; your requests still time out and retry.

**ClaudeNetMon measures what actually matters**: the real **TTFB to `api.anthropic.com`** through your current proxy node — the same path Claude uses — so it goes orange/red _before_ you start seeing retries.

## What it shows

```
●  cheese                3.0 s        ← exit node · real Anthropic TTFB
   2 conn   ↓0B ↑1.5M    偏慢·易重试   ← active Claude conns, throughput, verdict
```

| Element | Meaning |
|---|---|
| Status dot / color | 🟢 healthy · 🟠 slow (retry-prone) · 🔴 very slow / unreachable · ⚪️ idle |
| Node | The proxy exit node Claude is **actually** using (read live from mihomo) |
| Delay | **Real TTFB to api.anthropic.com** via that node (not a node ping) |
| conn / ↓↑ | Active Claude↔Anthropic connections and their live throughput |

Thresholds (tunable in `feed.py`): `≤2.2s` healthy · `2.2–3.5s` slow · `>3.5s` bad.

## Two display modes

- **Desktop floating** — a small translucent card, top-right, always on top, draggable.
- **Menu bar** — a waveform icon + the latency, that adapts to your menu bar (white/dark) and only colors on trouble.

Right-click the card (or click the menu-bar item) to switch modes; the choice is remembered.

## Requirements

- macOS 14+
- **Xcode Command Line Tools** (`swiftc`, `sips`, `iconutil` — all system-provided): `xcode-select --install`
- A **mihomo / Clash Verge Rev** instance exposing the control API over its unix socket
  (default expected at `/tmp/verge/verge-mihomo.sock`; see Configuration).

## Build & run

```bash
git clone https://github.com/purrsZ/claude-netmon.git
cd claude-netmon
./build.sh          # draws the icon, compiles, assembles ClaudeNetMon.app
open ClaudeNetMon.app
```

`./build.sh` is self-contained — it regenerates the icon and the `.app` from source.

### Auto-start at login (optional)

```bash
APP="$PWD/ClaudeNetMon.app"
cat > ~/Library/LaunchAgents/local.zwh.claudenetmon.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>local.zwh.claudenetmon</string>
  <key>ProgramArguments</key><array><string>$APP/Contents/MacOS/ClaudeNetMon</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
  <key>ProcessType</key><string>Interactive</string>
</dict></plist>
PLIST
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/local.zwh.claudenetmon.plist
```

It runs at login and relaunches on crash, but **not** after you choose "Quit".

## Configuration

All knobs live at the top of [`feed.py`](feed.py):

| Var | Default | Notes |
|---|---|---|
| `SOCK` | `/tmp/verge/verge-mihomo.sock` | mihomo external-controller unix socket |
| `PROBE_URL` | `https://api.anthropic.com/` | the host whose real TTFB is measured |
| `PROBE_EVERY` | `10.0` | seconds between real probes (only hits the domain root) |
| `OK_MAX` / `WARN_MAX` | `2.2` / `3.5` | green/orange/red TTFB thresholds (seconds) |

The menu-bar icon size/weight is in `menuBarImage()` in [`HUD.swift`](HUD.swift).

## How it works

- **`feed.py`** reads the live connection table from mihomo over its unix socket to find the
  *actual* exit node and Claude's connections, and runs a background `curl` probe that times the
  real TTFB to `api.anthropic.com` (same path Claude takes). It prints one JSON line per tick.
- **`HUD.swift`** (AppKit, single file) is an `LSUIElement` app that reads those JSON lines and
  renders either the floating panel or the menu-bar item. The menu-bar content is drawn into a
  template image so it adapts to light/dark menu bars and only takes color on warning/error.

## Notes & limits

- Built and tuned for **Clash Verge Rev / mihomo** with a single SOCKS/HTTP proxy node. The node
  and latency are read live, so switching nodes in Verge is reflected automatically.
- The real fix for cross-Pacific retries is usually to **run Claude Code on a US box** (e.g. over
  `mosh`) so the heavy request traffic stays US-local. ClaudeNetMon won't make a bad link good — it
  just stops lying to you about when the link is bad.
- Unsigned local build; launch with `open ClaudeNetMon.app` (no notarization).

## License

MIT — see [LICENSE](LICENSE).
