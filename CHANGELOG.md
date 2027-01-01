# Changelog

All notable changes to Muskometer are documented here.

Format loosely follows [Keep a Changelog](https://keepachangelog.com/). Versioning follows [SemVer](https://semver.org/).

## [Unreleased]

### Changed

- Muskometer has a new Glass M app icon with a bright green chart and a red downswing.

## [0.3.1] - 2026-12-31

### Changed

- Shared images and text now name the person, show when the prices were observed and flag stale quotes. Single-stock text summaries show the gain or loss once.
- Standalone Desktop widgets keep the last successful total for each person and show it with a stale warning if a refresh fails. A change in holdings invalidates that fallback.

### Fixed

- Quotes and charts stay on the same trading day across the close, holidays and weekends. A missed closing refresh keeps the time of the last observation. Intraday records use the Eastern trading date.
- Alerts use the current regular-session gain when enabled. Editing share counts no longer creates a price crossing, and two people's alerts for the same threshold can coexist.
- Milestone celebrations clear if the value drops back into a lower bracket before you open the popover.
- Holdings fields reject misplaced commas that could silently change a share count.

## [0.3.0] - 2026-12-12

### Added

- Open **About** to see how each person’s holdings are calculated and follow links to the SEC filings. You can browse all nine people without changing the menu bar.
- The app and widgets now use a shared holdings file checked against SEC filings each weekday. Save a manual count to pause updates for that person.

### Changed

- Larry Page and Sergey Brin now include both GOOG and GOOGL at their separate prices. Page’s Class C balance and Steve Ballmer’s Microsoft stake are estimates.
- Tesla and SpaceX exclude unearned performance awards. Vested SpaceX and Oracle options count only for the amount above their exercise prices.
- Estimates exclude independent charities, disclaimed holdings and charitable remainder trust principal. Charts and records based on the old calculations may reset.

### Fixed

- Improved quote refreshes, widget caching and keyboard navigation. Copying from other apps with ⇧⌘C is now opt-in.

## [0.2.1] - 2026-12-11

Desktop widgets and a scrubbable today’s chart.

### Added

- **Desktop widgets** — small, medium, and large widgets for today’s paper P/L. Use Edit Widget to pick a person per widget; the menu bar selection stays independent. Small stays glanceable; medium and large include today’s sparkline. Tap opens the menu bar popover when possible

### Changed

- **Sparkline scrub** — hover or drag across the popover sparkline to update Today’s gain/loss, percent, and As-of time for that point; leave the chart to restore the latest values. The static Day’s swing caption is gone. Widget sparklines stay non-interactive
- Version **0.2.1** (build **32**)

## [0.2.0] - 2026-12-10

Track more people from the menu bar — Elon stays the default.

### Added

- **Person picker** — click the popover tagline (“What’s … up to today?”) to switch among Elon Musk (default), Mark Zuckerberg, Jeff Bezos, Larry Page, Sergey Brin, Michael Dell, Steve Ballmer, Larry Ellison, and Jensen Huang. Holdings, quotes, alerts, and charts follow the choice and remember it next launch
- **Ownership seeds** for META, AMZN, GOOGL, DELL, MSFT, ORCL, and NVDA (documented in `docs/HOLDINGS.md`)

### Changed

- **Elon-only extras** — Tesla↔SpaceX market-cap parity and SEC Form 4 auto-sync stay on Elon; other people use seeded share counts without SpaceX UI
- **Today’s chart** — the sparkline fills from the day’s market history on launch (Elon stacks TSLA + SPCX; others use one ticker)
- **Clearer labels** — single-ticker people see “Today”; multi-holding Elon keeps “Combined today”. Sparkline caption is “Day’s swing −$X to +$Y”
- **Steady popover** — switching people while the popover is open no longer slides the window sideways
- Version **0.2.0** (build **31**)

## [0.1.9] - 2026-12-02

More complete Tesla ownership and fresher company share totals.

### Changed

- **Tesla ownership** — counts Form 4 common shares Elon controls and reports, including trusts (**1,123,324,786** by default)
- **Company shares outstanding** — Tesla and SpaceX defaults updated to October 2026 figures for the market-cap parity card
- Version **0.1.9** (build **30**)

## [0.1.8] - 2026-12-02

Popover polish, launch-at-login fix, and in-app updates.

### Fixed

- **Launch at login** — works again after removing the Login Item from System Settings
- **Popover** — restore market-cap parity placement, content-hugging layout, and stronger card contrast
- **Settings** — restore elevated card chrome with a menu picker for sections

### Added

- **Check for Updates** — Settings and the app menu (`https://muskometer.org/appcast.xml`)

### Changed

- Version **0.1.8** (build **29**)

## [0.1.7] - 2026-12-02

Restore the main popover's comparison and chart depth, and improve holdings, refresh, and notification reliability.

### Fixed

- Restore the Tesla/SpaceX comparison above secondary popover details, move ownership methodology into Holdings, and show honest intraday chart depth with range labels, a gradient, and the latest point in both the popover and shared image.

- Reconstruct Form 4 ownership from verified dated TSLA/SPCX buckets, preserving unchanged holdings and explicit zero disposals; reject ambiguous amendments, incomplete coverage, and invalid numeric values. SEC scans and archive requests are bounded and cancellable.
- Deduplicate companyfacts whole-entity outstanding totals and reject conflicting values instead of summing them.
- Commit snapshot, chart, milestone, and threshold observations before delivery awaits; preserve rearm/retry state and bound background gain delivery per person/preset.
- Keep day-close work pending during in-flight or failed delivery and acknowledge only the exact confirmed/terminally skipped record.
- Start quotes independently of SEC, prevent old completions from replacing current state, and bound physical requests across stop/reset/restart.
- Advance the trading clock on failed quotes, finalize close from the last real regular-session sample, preserve stale timestamps, and limit closing recovery before sleeping until the next open.
- Keep the populated popover and embedded Settings within screen height with scrolling content and reachable controls.
- Preserve launch-at-login intent while registration awaits approval without registering again; expose unavailable/error states.
- Treat December 31, 2027 as a regular NYSE trading day.

### Changed

- **Version** — marketing **0.1.7**, build **28**.
- Split subsystem tests while preserving the original baseline; add controlled ownership, concurrency, lifecycle, calendar, and hosted-layout regressions.
- Update architecture/holdings documentation and correct the verification script's bundled Yahoo share-count fixture to TSLA 710,172,677 and SPCX 5,116,475,230.

## [0.1.6] - 2026-09-09

macOS 26 / Liquid Glass hygiene, menu-bar UX polish, share + notification features, and dead-code cleanup.

### Added

- **⌥-click menu-bar cycle** — advance display mode without opening Settings
- **Share parity punchline** — merger card line on image/text share when parity is enabled
- **Gain-alert tap → popover** — threshold notifications open/focus the menu bar window
- **System Share sheet** — Share… beside Copy (`NSSharingServicePicker`)
- **Opt-in day-close summary** — once-per-day paper P&L notification (default off)
- **Outstanding provenance** — bundled default vs SEC companyfacts · as of on parity + Holdings
- **Form 4 ownership toast** — popover delta when SEC sync changes counts; sellable-ownership footnote
- **Stale-data banner** — last-good-quotes affordance beyond menu-bar dimming
- **Signed release preflight** — `scripts/release.sh --preflight` + docs for notarized DMG path

### Changed

- **Deployment** — macOS **26.0**; Liquid Glass cards via `MuskometerGlass`
- **Networking** — ephemeral no-cache session helper
- **App icon** — full-bleed real PNGs; Icon Composer pipeline notes in `design/README.md`
- **Holiday guard** — `holidayTableMaxKeyYear` must match `holidayTableThroughYear`
- **Version** — marketing **0.1.6**, build **27**

### Removed

- Sparkle stub / automatic update delivery mode
- Marshal plan/spec archaeology under `docs/marshal/`

## [0.1.5] - 2026-08-17

Sellable ownership seeds, Cursor outstanding bump, 2028 NYSE calendar, comparison-caption removal, marketing surface refresh.

### Changed

- **Ownership seeds** — TSLA default **710,172,677** (Form 4 `0001104659-26-075213` last direct common); SPCX default **5,116,475,230** (Form 4 `0001628280-26-044069` last-row-wins Class A+B **4,766,475,230** + vested option underlying **350,000,000**)
- **SPCX calculator** — count vested option underlying shares 1:1; ignore remarks-only performance/restricted awards (no 1.302B CEO award addend)
- **Fingerprint remigration** — prior SPCX performance-RSU totals (`6,068,734,060`, `6,068,547,515`, older fingerprints) and TSLA `699,580,882` rewrite to the new seeds on load; SPCX outstanding fingerprint `13,181,779,945` rewrites to **13,571,069,199**
- **Issuer outstanding** — SPCX bundled A+B is 10-Q cover plus Cursor 8-K Class A issuance (`0001628280-26-056945` item (i) 389,289,254); TSLA outstanding unchanged
- **Market calendar** — NYSE holidays and early closes extended through **2028** (official table; no New Year’s Day 2028 session holiday)
- **Docs / Settings** — HOLDINGS sellable-ownership rule and accessions; Settings holdings caption (daily Form 4 + best-effort outstanding); README **⌘⇧C**; PRIVACY remaining prefs; ARCHITECTURE notes comparison is gone
- **Marketing** — `app-capture` / `app-preview` / `og-image` and site copy match the current popover (single Copy, 9:30 next-open, parity card; no Post to X, no comparison line, no “minute by minute, every day”)
- **Version** — marketing **0.1.5**, build **26**

### Removed

- **Comparison captions** — `ComparisonCaptionView`, comparison library/selector/history store, VM debounce API; leftover `comparisonHistoryEntries` UserDefaults keys cleared on settings load and Reset
- **`MergerParityPresentation.currentTSLAPrice`** — unused field after earlier caption tighten

## [0.1.4] - 2026-08-08

Merger market-cap parity card, RTH-only refresh, and small copy fix.

### Added

- **TSLA↔SPCX merger parity card** — main popover shows implied TSLA $/share if Tesla’s market cap matched SpaceX’s (`SPCX Class A price × Class A+B outstanding / TSLA outstanding`)
- **Issuer shares outstanding** — SEC companyfacts (point-in-time only; rejects WASO) with cover-derived defaults; orthogonal to Musk Form 4 ownership
- **Docs** — issuer outstanding vs Form 4 ownership, dual-class SPCX convention, parity formula (HOLDINGS, ARCHITECTURE, PRIVACY, disclaimer, site)

### Fixed

- **Trillion easter egg** — “One Trillion Is the Loneliest Number” spelling (was *Lonliest*)

### Changed

- **Settings** — toggle “Show market-cap parity card” (default on) to hide or show the TSLA↔SPCX parity card in the popover
- **RTH-only product** — auto-refresh, quotes, sparkline, and daily records run only during regular US trading hours (9:30 AM–4:00 PM ET / early close); pre-market and post-market are treated as closed (no extended-hours live trading labels or 180s floor)

## [0.1.3] - 2026-07-08

Correctness and reliability release — holdings, daily records, market hours, Settings, and refresh lifecycle.

### Fixed

- **SPCX ownership** — last Form 4 row wins (including full disposal to zero); preferred series ×50 covered by tests
- **Daily records** — quotable-only peaks/troughs; finalize after post-market (20:00 ET); persist unfinished day extremes across restarts
- **Sparkline** — clear prior-day samples on load and while always-open overnight (off-market VM sync)
- **SEC sync** — accept Form 4/A; scan up to 100 accessions; partial sync no longer overwrites counts; 24h backoff after partial/fail; complete sync can apply zero-share disposal
- **Settings** — share-count fields refresh after SEC so dismiss cannot undo a sync; empty fields restore stored counts
- **Refresh loop** — first open-session quote is immediate after off-market wait (no extra 60–180s delay)
- **Yahoo** — one symbol failure no longer drops the whole batch; prefer Yahoo `marketState` for price field selection
- **Market calendar** — Gregorian + ET defaults; early closes 2026–27; correct 2027 Good Friday (2027-03-26)
- **Launch at login** — soft-approval keeps user intent; re-sync when Settings opens / app becomes active; reset-to-defaults turns it off
- **Notifications** — request alert+sound only when enabling features; denied hint lifecycle fixed
- **Updates** — automatic mode uses GitHub notify checker (Sparkle still a stub until signed builds)
- **Share** — main-actor copy feedback; shortcut consume-on-success/debounce; global hotkey snapshots event fields
- **Currency** — en_US_POSIX formatting with consistent grouping
- **CI** — hard-fail missing sandbox entitlements on Debug product; optional live Yahoo skip in CI
- **Docs** — 0.1.3; extended-hours refresh floors; unsigned package-dmg sandbox honesty; version-scoped release notes

### Changed

- Net-worth jump below $1T → above $2T celebrates the two-trillion milestone
- `TradingDayCalendar` day keys use per-call formatters (thread-safe)

## [0.1.2] - 2026-07-03

Extended-hours release — live pre/post quotes for TSLA and SPCX on identical code paths.

### Added

- **Extended-hours quotes** — pre-market (4:00–9:30 AM ET) and post-market (4:00–8:00 PM ET) for TSLA and SPCX via the same Yahoo API path and price logic
- **`QuotePriceResolver`** — shared session-aware price selection from Yahoo chart meta

### Changed

- Auto-refresh, sparkline, intraday records, and threshold alerts run during extended hours
- UI shows Pre-market / Post-market / Market open instead of freezing at the regular close
- Docs describe TSLA and SPCX quotes identically (removed misleading “price mark” wording)

## [0.1.1] - 2026-07-02

Polish release — smarter off-hours behavior, clearer market-close labels, update notifications, and UI fixes.

### Added

- **Update checker** — optional “Notify of available updates” in Settings → General (default off); manual “Check for Updates Now” with up-to-date / available / error feedback; Sparkle-ready architecture for future one-click installs
- **Intraday sparkline** — combined gain chart in popover and share image (green above $0, red below)
- **Comparison captions** — contextual “today’s gain/loss could…” lines beneath combined total
- **Intraday records** — best/worst paper gain per session (hidden until first completed trading day)
- **Threshold notifications** — configurable gain/loss alerts during market hours
- **Post to X** — open tweet composer with pre-filled summary
- **Share image** — “As of” timestamp in local timezone on exported card
- **Trillion milestones** — celebration overlay when net worth crosses $1T / $2T

### Changed

- **Off-hours refresh** — auto-refresh only while US market is open; sleeps until next session instead of polling Yahoo overnight
- **Market closed label** — shows “As of 4:00 PM ET on July 2” (converted to your local timezone) instead of “Based on prior close”
- **Comparison caption** — gain/loss prefix updates when the day flips from red to green
- **Settings layout** — tabbed settings with auto-sized window; updates live under General
- **Daily records** — renamed from “Daily records” to “Intraday records”

### Fixed

- Sparkline color at breakeven crossings
- Comparison line stuck on “today’s loss” after flipping to a gain

### Notes

- Still unsigned `.dmg` — right-click → Open on first launch. Full auto-update requires a signed build (planned).

## [0.1.0] - 2026-07-01

First public release of Muskometer for macOS. Unsigned `.dmg` on GitHub Releases — right-click → Open on first launch.

### Added

- **Menu bar label** — combined daily paper gain with green/red coloring (e.g. `+$46.6B`)
- **Menu bar display modes** — combined or split dollars/percent, plus total worth across TSLA and SPCX
- **Trend icon toggle** — show or hide the chart icon for text-only menu bar display
- **Popover detail view** — per-stock price, % change, paper gain, combined total, market status
- **Auto-refresh** — configurable 60–120 second interval while US market is open
- **Share** — copy a branded image card to paste in Messages or anywhere
- **Launch at login** — optional background startup via menu bar utility pattern
- **SEC holdings sync** — TSLA and SPCX share counts from Form 4 filings (~6B Class A-equivalent SPCX aggregation)
- **Yahoo Finance integration** — live Nasdaq quotes for TSLA and SPCX
- **Market hours awareness** — 9:30 AM–4:00 PM ET with weekend/holiday handling
- **Settings** — refresh interval, menu bar display mode, trend icon, manual SEC sync
- **Keyboard shortcuts** — ⌘R refresh, ⌘, settings, Esc closes standalone Settings

### Changed

- **In-app disclaimer link** in Settings and popover footers
- **SEC User-Agent** uses bundle version instead of a hardcoded string

### Removed

- Undocumented Zuckerberg/META profile (Musk-only for v0.1.0 launch)

### Notes

- Entertainment only — not financial advice.
