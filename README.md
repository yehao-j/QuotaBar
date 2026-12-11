<div align="center">

<img src="Assets/icon.png" alt="QuotaBar" width="112" height="112">

# QuotaBar

**Every AI coding limit, at a glance — in the menu bar, the notch, at the screen's edge or on the desktop.**

[![Release](https://img.shields.io/github/v/release/QuotaBar/QuotaBar?color=6ee02b&label=release)](https://github.com/QuotaBar/QuotaBar/releases/latest)
[![Downloads](https://img.shields.io/endpoint?url=https%3A%2F%2Fquota.bar%2Fstats%2Fbadge.json)](https://quota.bar/)
[![Stars](https://img.shields.io/github/stars/QuotaBar/QuotaBar?style=flat&color=f5c518&label=stars)](https://github.com/QuotaBar/QuotaBar/stargazers)
[![Last commit](https://img.shields.io/github/last-commit/QuotaBar/QuotaBar?color=black&label=last%20commit)](https://github.com/QuotaBar/QuotaBar/commits/main)
[![Commit activity](https://img.shields.io/github/commit-activity/m/QuotaBar/QuotaBar?color=black&label=commits)](https://github.com/QuotaBar/QuotaBar/graphs/commit-activity)
[![CI](https://github.com/QuotaBar/QuotaBar/actions/workflows/ci.yml/badge.svg)](https://github.com/QuotaBar/QuotaBar/actions/workflows/ci.yml)
[![macOS](https://img.shields.io/badge/macOS-14%2B-black)](https://github.com/QuotaBar/QuotaBar/releases/latest)
[![License](https://img.shields.io/badge/license-MIT-black)](LICENSE)

QuotaBar is a macOS menu-bar app that shows how much of each AI coding service's quota
you have used, when each window resets, and roughly what it has cost — for thirty-five
providers, read and worked out on your own Mac. No account, no telemetry.

[Download](https://github.com/QuotaBar/QuotaBar/releases/latest) ·
[Website](https://quota.bar) ·
[Changelog](CHANGELOG.en.md) ·
[Architecture](ARCHITECTURE.md)

**English** · [简体中文](README.zh-CN.md)

</div>

---

## Install

```bash
brew tap gentpan/tap
brew trust gentpan/tap      # Homebrew 6 gates third-party taps
brew install --cask quotabar
```

Or download the `.dmg` from [Releases](https://github.com/QuotaBar/QuotaBar/releases/latest)
and drag `QuotaBar.app` into `/Applications`. Builds are signed with a Developer ID
certificate and notarized by Apple, so Gatekeeper opens them without a detour.

Requires macOS 14 (Sonoma) or later. Apple Silicon and Intel. The interface is in
English and Simplified Chinese and follows the system language unless you pick one.

## Recent updates

<!-- changelog:start -->
<!-- Generated from CHANGELOG.en.md by Scripts/sync_changelog.py. Do not edit by hand. -->

Latest release **0.6.8** (2026-11-29) · **25** changes in development · [full changelog](CHANGELOG.en.md)

<details open>
<summary><b>2026-12-05</b> · Unreleased · 1 added · 1 fixed</summary>

**Added**

- "Print receipt" at the top right of the spend card: today's, yesterday's or the last 30 days' spend as a till receipt, itemizing every model under each CLI with its tokens and dollars, the totals, and every limit window of each provider, nothing folded away, fed down out of a receipt printer a line at a time, and torn off when copied, saved or shared. The QuotaBar mark heads it, each CLI and provider carries its logo in black, and model names are set in OpenMono; a nickname typed on the printer is printed as the customer. It prints on grainy thermal paper with a QR code to quota.bar at the foot. The printer can print one CLI on its own, as a market receipt or a bistro bill, or, for a single CLI, a boarding pass flying to it or a cinema ticket showing it; a red stamp across the totals is optional: picked from the figures (billion club, squeezed dry, 3 AM code, model hopper…) or chosen from titles and in-jokes such as Token Muncher, Human GPU, LGTM and You're Absolutely Right. Sharing tears the receipt off and holds it up on its own, tilting after the pointer with a foil sheen, over buttons for X, Weibo, WeChat, Telegram, AirDrop, saving and more.

**Fixed**

- The Antigravity card shows the Gemini weekly limit again: Google's quota summary no longer returns the Gemini group, so Gemini was down to a single 5-hour row. Without `agy` installed, the Antigravity CLI that T3 Code downloads is now read too, and a group not used yet no longer shows a reset in 1970.

</details>

<details>
<summary><b>2026-12-04</b> · Unreleased · 1 changed</summary>

**Changed**

- The Nous Portal card no longer shows top-up, rollover or total usable rows when they are empty, so there is no row of $0.00.

</details>

<details>
<summary><b>2026-12-03</b> · Unreleased · 2 fixed · 1 changed</summary>

**Fixed**

- With only the Claude desktop app and no separate `claude` command installed, an expired Claude sign-in now renews on its own instead of staying on old figures with "could not find `claude`".
- The hint over the menu-bar icon ("click for usage, right-click for the menu") shows again on hover; every move onto or off the icon used to raise an error and it never appeared.

**Changed**

- Antigravity's plan chip reads just Ultra or Pro, without "Google AI", so the side dock no longer cuts the title short.

</details>

<!-- changelog:end -->

## Activity

<p align="center">
  <img src="Assets/readme/activity.svg" alt="Commits per day over the last 26 weeks" width="760">
</p>

<p align="center">
  <a href="https://star-history.com/#QuotaBar/QuotaBar&Date">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/svg?repos=QuotaBar/QuotaBar&type=Date&theme=dark">
      <img alt="Star history" src="https://api.star-history.com/svg?repos=QuotaBar/QuotaBar&type=Date" width="760">
    </picture>
  </a>
</p>

## Supported services

<p align="center">
  <img src="Assets/readme/providers-en.png" alt="The services QuotaBar reads" width="820">
</p>

QuotaBar reads each service from a sign-in you already have and shows what matters: the plan, how much of each window is used, when it resets, and the estimated spend — all read and worked out on your Mac.

- **Signed-in CLIs and apps are read on their own**, with nothing to paste: Codex, Claude, Cursor, Grok, Antigravity, OpenCode Go, Kimi Code, z.ai (via ZCode), MiniMax (via MiniMax Code), Qoder, Qoder CN, GitHub Copilot, Windsurf, Kiro, Trae CN, Cline, Kilo Code, Zed, JetBrains AI, Augment, Amp, Factory Droid, Volcengine Ark (via `arkcli`) and Nous Portal (via Hermes Agent). Some sign-ins live in the macOS keychain — Claude Code's, Cursor's, Qoder's, Zed's, Grok Bot's and the Claude Console's — so macOS asks once: press **Allow keychain access** and choose Always Allow.
- **Paste a key or cookie** for a service read that way: DeepSeek, OpenRouter, Manus, Qwen, Alibaba Coding Plan, Zhipu GLM, Xiaomi MiMo, SiliconFlow, Warp, Claude Platform and OpenAI API. A provider read by key or cookie can keep several — a company key and a personal one — and its card switches between them.

Qoder CN reuses the `qodercn login` session to read account Credits; turn it on under Settings → Providers (a fresh install turns it on when the CLI is signed in). The card also shows input and output tokens reported by local sessions today. Hosted models may report only Credits. [Qoder CN usage documentation](https://docs.qoder.cn/en/cli/sdk/cost-usage)

Services marked *experimental* are built from the providers' own consoles and CLIs and not yet checked against a live account; Settings labels them.

## Where the numbers show

**Menu bar and panel**
- The menu bar can show several providers at once. In Settings → Menu Bar, use the arrows
  to set their left-to-right order and the switches to choose which appear. Expand a
  provider to pick one of eleven meter styles, a percentage, or a logo alone. For usage
  figures, choose whether to show a small logo to the left and whether figures show
  quota used or remaining. You can also show only the app logo or hide QuotaBar from the menu bar.
- The glyph splits a **short** horizon (5-hour, rolling) from a **long** one (weekly,
  billing cycles), because collapsing them hides which limit is actually near.
- Click it for the panel: a spend card on top — spend, tokens or cost per million
  tokens, for today, yesterday or 30 days, split by CLI — then one card per provider
  with its two most important windows; the rest, the trend, 30-day spend and the status
  page fold out beneath.
- Click any percentage to flip between used and left, any reset time between a countdown
  and the clock. Right-click a card to copy it as an image.
- `Esc` closes, `⌘R` refreshes everything, `⌘,` opens Settings. A global hotkey can open
  it from anywhere.

**Notch island** — on notched Macs the figures sit either side of the notch. Hover to open
three pages (limits, usage, overview) with four chart styles. A soft glow turns amber and
red as a limit nears, and the island peeks out on its own the first time one crosses the
warning line. The light runs while a read is in flight, on hover and near a limit; *Light
always running* keeps it on, at about 8% of a core.

**Edge dock** — hides until the pointer reaches the screen edge. Double-click a window
(5-hour, weekly, a model's own) to choose what its ring shows.

**Desktop cards** — as many as you like, sitting on the desktop below your windows or
kept above them: big figure, gauge, spend trend, day by day, provider grid, closest to the
limit, and the classic list, each in small, medium or large. Drag to move, double-click
for the panel, right-click to change style, size or provider.

With two screens, choose which one the island, dock and cards appear on.

**iPhone** — QuotaBar for iPhone (iOS 26+, free on the App Store) shows the same readings
as cards and home- and lock-screen widgets. Turn on Settings → iPhone → *Send readings to
iPhone*; only results leave the Mac, end-to-end encrypted in your private iCloud. A phone
on another iCloud account can pair through Quota Run instead.

## Pace, alerts and spend

- **Pace.** A thin tick on every bar marks where even use would be by now. A window on
  course to finish tight says so; one on course to run out shows a flame and when.
- **Alerts.** Warning and critical thresholds, plus *almost out*, *cutting it close* and
  *will run out* — each fires once per crossing and once per reset period.
- **Resets.** QuotaBar reads a provider again the moment a window resets, and marks it
  in that provider's colour: the dock slides out and sweeps the ring full with a card
  beside it, the island opens a "limit reset" banner, the menu-bar glyph refills with a
  sheen, and the row says it just reset; a notification follows if the window had been
  used past 90%.
- **Spend.** Estimated locally from Claude Code, Codex CLI and OpenCode session logs, in
  dollars or one of ten other currencies at daily reference rates, counting all tokens or
  input and output only. QuotaBar keeps its own day-by-model archive, so the figures do
  not shrink when a CLI prunes old logs.
- **Usage page.** A year heatmap and volume chart in Settings.
- **Share card.** Your last 7 days, 30 days, 3 months, year or all time, by API value or
  tokens; the card turns black past $1,000 and blue past $10,000. 4:5, 1:1 or 9:16, saved
  as a 1080-pixel PNG or copied.
- **Print receipt.** The spend card prints today's, yesterday's or 30 days' spend as a till
  receipt — every model under each CLI, the totals and every limit window — with a few paper
  styles, an optional stamp, and copy, save or share.
- **Service status.** The providers' own status pages, judged by the coding components —
  Claude Code, the Codex CLI — with 30 days of history in Settings.

## Your data

Automatic providers reuse the session your CLI already created — the app never asks for a
password. Manually entered tokens go to the **macOS login keychain**, never to a file.
Preferences live in `~/.config/quotabar/config.json` (mode `0600`) and contain no
secrets. There is no analytics and no telemetry. With iPhone sync on, only the readings
leave the Mac — end-to-end encrypted in your private iCloud, or sealed for Quota Run —
never a credential.

QuotaBar connects only to:

- the usage endpoints of the providers you turn on, with your own session or key;
- their public status pages, such as `status.claude.com`;
- `open.er-api.com`, once a day, for exchange rates;
- `quota.bar`, to check for and download updates, and when you send feedback. A check carries the app version and, like any web request, your IP address; quota.bar keeps only a salted hash of it to count active installs and deletes the raw logs after seven days. No usage data is sent;
- GitHub, for updates when quota.bar cannot be reached, and to fetch model prices (LiteLLM's catalog).

With a proxy set (HTTP, HTTPS or SOCKS5), all of it goes through the proxy. Your usage is
never sent to a server of ours. While a screen share or recording is on, QuotaBar can
hide the figures and leave only its mark in the menu bar.

## For other tools

Turn on **Local API** in Settings → General and QuotaBar serves JSON on this Mac only:

```bash
curl http://127.0.0.1:6736/v1/limits   # every window, percent and reset
curl http://127.0.0.1:6736/v1/spend    # dollars and tokens: today, yesterday, 30 days
```

No credentials, no account names. From a terminal, the same limits without the app open:

```bash
/Applications/QuotaBar.app/Contents/MacOS/QuotaBar --json          # cached up to five minutes
/Applications/QuotaBar.app/Contents/MacOS/QuotaBar --json --force  # ask every provider now
```

## First run

1. On a fresh install QuotaBar turns on only the providers whose tools it finds signed in
   on this Mac, and a welcome card in the panel says how many.
2. Automatic providers need the sign-in their tool already keeps — a CLI such as
   `codex`, `claude`, `grok`, `gh`, `kimi`, `opencode`, `qodercn`, `cline`, `kilo`,
   `kiro-cli`, `arkcli`, `auggie` or `hermes`, or an app such as Antigravity, Cursor,
   Windsurf, ZCode, MiniMax Code, Qoder, Trae CN, Zed or JetBrains.
3. Manual providers: open Settings → **Providers**, paste the token described under the
   row, then **Test connection** — it bypasses every cache and asks the source directly.

The panel refreshes every 2, 5, 15 or 30 minutes, on wake, and when the network comes back;
the footer's button refreshes everything at once. Upgrading from a build that stored
credentials in `config.json`? They are moved into the keychain on first launch and erased
from the file.

## Build & run

Requires macOS 14+ to run, and a **full Xcode toolchain with the macOS 26 SDK** (Xcode 26
or newer) to build — CommandLineTools alone lacks the SwiftUI macro plugin, so the build
fails on `@State`.

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer   # or Xcode-beta.app
swift build && swift test
UNIVERSAL=0 ./Scripts/package_app.sh   # QuotaBar.app in place; without UNIVERSAL=0, Intel too
open QuotaBar.app
# Or build, replace /Applications/QuotaBar.app, and launch in one step:
UNIVERSAL=0 ./Scripts/install_local.sh
# Fast loop while developing: incremental debug build, then run the binary
./Scripts/dev.sh
```

The app is a menu-bar agent, so there is little to screenshot. Render the surfaces
off-screen instead — CI runs the first two as smoke tests. Add `--lang en` or `--lang zh`
to render one language:

```bash
.build/debug/QuotaBar --snapshot ./snapshots             # panel, dock, notch strip
.build/debug/QuotaBar --settings-preview ./settings      # every settings section, both languages
.build/debug/QuotaBar --icon-preview ./icons             # all eleven menu-bar styles
.build/debug/QuotaBar --island-preview ./island          # island pages and chart styles
.build/debug/QuotaBar --widget-concepts ./cards          # every desktop card, every size
```

Glass, vibrancy and springs only exist on screen — `ImageRenderer` draws none of them.
For those, open the real thing:

```bash
.build/debug/QuotaBar --settings-window about
.build/debug/QuotaBar --panel-window
QUOTABAR_DOCK_TRACE=1 QUOTABAR_DOCK_SLIDE=2 ./QuotaBar.app/Contents/MacOS/QuotaBar
```

For a single provider: `QuotaBar --provider claude`; for the status pages:
`QuotaBar --status`.

## Distribution

Developer ID only, not the App Store — the sandbox forbids reading `~/.codex`,
`~/.claude` and another app's keychain item, which is the entire feature set.

`package_app.sh` picks its signing tier automatically:

| What you have | What others get |
|---|---|
| Nothing | Ad-hoc signature — runs on your Mac only. Others see *"QuotaBar is damaged"*. |
| Developer ID certificate | Hardened runtime. Others see *"Apple cannot check it for malicious software"*. |
| Certificate + notarization | Gatekeeper accepts it — the normal *"downloaded from the internet"* prompt. |

Store a notarization credential once (needs an
[app-specific password](https://appleid.apple.com)):

```bash
xcrun notarytool store-credentials QuotaBar \
  --apple-id you@example.com --team-id <YOUR_TEAM_ID>
export NOTARY_PROFILE=QuotaBar   # package_app.sh and release.sh default to GiantAccel
```

The scripts read the profile name from `NOTARY_PROFILE`, so export it to the name you
stored before building or releasing.

### Cutting a release

```bash
./Scripts/release.sh
```

Notarizes, staples, zips with `ditto` (which preserves the ticket), builds a signed and
notarized `.dmg`, computes both SHA-256s, and writes a ready-to-commit Homebrew cask to
`dist/quotabar.rb`. It **refuses to produce a release if Gatekeeper still rejects the
bundle**, so a half-signed build cannot reach users by accident. The app updates itself
only from a download signed by this app's developer and notarized by Apple.

## Spend estimates

Computed locally from `~/.claude/projects/**/*.jsonl`,
`~/.codex/sessions/**/rollout-*.jsonl` (and archived `.jsonl.zst`) and OpenCode's own
database, priced from a live
catalog that matches exact model ids. They are an estimate for orientation, **not a
bill** — they cannot see plan-included usage, discounts, or anything that happened
outside these CLIs.

Two things are easy to get wrong here and are pinned by tests: Claude Code writes the
same assistant turn into every session file that replays it (deduplicated on
`message.id` + `requestId`), and Codex reports `input_tokens` inclusive of
`cached_input_tokens` (not double-charged).

## Architecture

- `Sources/QuotaModel` — the readings, pace, formatting and localisation shared with the
  iPhone app.
- `Sources/QuotaCore` — provider protocol, HTTP helpers, config and keychain store,
  credential readers, cost estimator and usage archive, pricing catalog, status pages,
  updater, one file per provider group.
- `Sources/QuotaCloud` and `Sources/QuotaRelay` — the same readings to the iPhone through
  the owner's private iCloud database, or sealed for Quota Run.
- `Sources/QuotaBar` — the Mac app: an AppKit status item and panels hosting SwiftUI — usage
  store, menu-bar glyph, panel, settings, notch island, edge dock, desktop cards, share
  card, receipt, local API.
- `iOS` — QuotaBar for iPhone and its widgets, built from `iOS/QuotaBar.xcodeproj` against
  the same package.
- `Tests/QuotaCoreTests` — parser fixtures, cost regressions, config migration, updater
  verification. Everything testable lives in QuotaCore.
- The website and the Quota Run service live in separate repositories.

Adding a provider, and every design decision worth knowing before changing one:
[ARCHITECTURE.md](ARCHITECTURE.md). Every change to the app is logged, dated, in
[CHANGELOG.en.md](CHANGELOG.en.md) (English) and [CHANGELOG.md](CHANGELOG.md) (Chinese).

## Acknowledgements

QuotaBar builds on these open-source projects and this typeface. Thank you.

| Project | Author | License | What QuotaBar took |
|---|---|---|---|
| [codex-island](https://github.com/ericjypark/codex-island) | Eric Park | MIT | The notch island's look and motion |
| [OpenUsage](https://github.com/robinebers/openusage) | Robin Ebers | MIT | The menu panel, pace hints and the share card |
| [CodexBar](https://github.com/steipete/CodexBar) | Peter Steinberger | MIT | How providers report their usage; QuotaBar is a clean-room Swift implementation inspired by it |
| [theSVG](https://github.com/GLINCKER/thesvg) | thesvg.org | MIT | The vector masters of the provider logos, kept in `Assets/logos-src-*.svg` |
| [Instrument Sans](https://github.com/Instrument/instrument-sans) | The Instrument Sans Project Authors | SIL OFL 1.1 | The typeface of the QuotaBar wordmark and the website |

QuotaBar is an independent third-party app. It is not affiliated with, endorsed by, or
sponsored by Anthropic, OpenAI, Cursor, Google, xAI, GitHub, X or any other company it
mentions. Their names and logos belong to their respective owners.

## License

MIT — see [LICENSE](LICENSE).
