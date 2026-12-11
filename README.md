# Muskometer

**What's Elon up to today?**

A lightweight native macOS menu bar app that tracks daily **paper gains**. **Elon Musk** (TSLA + SPCX) is the default; click the popover tagline to switch to Mark Zuckerberg, Jeff Bezos, Larry Page, Sergey Brin, Michael Dell, Steve Ballmer, Larry Ellison, or Jensen Huang. Live Yahoo Finance quotes.

🌐 **[muskometer.org](https://muskometer.org)** · 📦 **[github.com/jlgolson/muskometer](https://github.com/jlgolson/muskometer)**

## Install

### Download

1. **[GitHub Releases](https://github.com/jlgolson/muskometer/releases)** — download the latest `Muskometer-<version>.dmg`
2. Open the DMG, drag **Muskometer** to **Applications**
3. Open **Muskometer** from Applications

Step-by-step help: **[docs/INSTALL.md](docs/INSTALL.md)**

In-app updates use Sparkle (**Settings → General → Check for Updates**, or the app menu). The public feed is `https://muskometer.org/appcast.xml`.

### Build from source

Requires macOS 26.0+ and Xcode 26+.

```bash
git clone https://github.com/jlgolson/muskometer.git
cd muskometer
open Muskometer.xcodeproj
```

Select the **Muskometer** scheme, **My Mac**, press **⌘R**.

## Features

- **Menu bar label** — daily paper gain, percent change, split view, or **total worth** for the selected person
- **Trend icon toggle** — optional chart icon beside the label; hide it for text only
- **Popover** — selected person’s ownership total, per-stock price, today’s gain, market status, and sparkline
- **Person picker** — click the tagline (“What’s … up to today?”) to switch among Elon (default), Zuckerberg, Bezos, Page, Brin, Dell, Ballmer, Ellison, and Huang; the choice persists
- **Market-cap parity card** — Elon only: optional “If Tesla had SpaceX's market cap” implied TSLA $/share (toggle in Settings)
- **Auto-refresh** — during regular US trading hours (9:30 AM–4:00 PM ET)
- **Share** — copy an image card or text summary (configurable in Settings)
- **Launch at login** — always-on menu bar utility
- **SEC sync** — Form 4 ownership counts plus companyfacts issuer outstanding for the parity card

## Keyboard shortcuts

| Shortcut | Action |
|----------|--------|
| **⌘R** | Refresh quotes |
| **⌘⇧C** | Copy share (image or text per Settings) |
| **⌘,** | Open Settings |
| **Esc** | Close standalone Settings window (not the in-popover settings sheet) |

## FAQ

**Is this financial advice?**  
No. Muskometer shows illustrative *paper gains* (share count × price change) for entertainment. It is not investment advice, tax guidance, or a real-time trading tool. Not affiliated with Tesla, SpaceX, or Elon Musk. See **[docs/DISCLAIMER.md](docs/DISCLAIMER.md)**.

**Where do share counts come from?**  
**Ownership** defaults are documented per person in **[docs/HOLDINGS.md](docs/HOLDINGS.md)**. For Elon, TSLA/SPCX come from SEC Form 4 reconstruction (direct + trusts; SPCX also counts vested options). Other people use best-effort beneficial-ownership seeds (including trusts/indirect when disclosed). **Issuer outstanding** for the Elon-only market-cap parity card comes from SEC companyfacts (with Oct 2026 cover defaults) and is separate from ownership. Live quotes from Yahoo Finance.

**When does the number update?**  
Quotes auto-refresh only during the **regular US session** (9:30 AM–4:00 PM ET, or early close) using your Settings interval (60–120s, default 90s). Pre-market and post-market are treated as closed. Overnight and on weekends the app sleeps until the next regular open, then refreshes immediately when the session starts; the label shows the last regular close until then (use **Refresh** or **⌘R** to update manually).

**What data does the app collect?**  
Nothing leaves your Mac except HTTPS requests to Yahoo Finance and SEC EDGAR for public market data, plus optional update checks (Sparkle appcast / GitHub Releases). Preferences stay in UserDefaults. See **[docs/PRIVACY.md](docs/PRIVACY.md)**.

## Documentation

| Doc | Description |
|-----|-------------|
| [INSTALL.md](docs/INSTALL.md) | Install guide |
| [HOLDINGS.md](docs/HOLDINGS.md) | Share counts, quotes, and paper-gain math |
| [DISCLAIMER.md](docs/DISCLAIMER.md) | Entertainment-only disclaimer |
| [PRIVACY.md](docs/PRIVACY.md) | Data & privacy |
| [ARCHITECTURE.md](docs/ARCHITECTURE.md) | App structure and data flow |
| [DEVELOPING.md](docs/DEVELOPING.md) | Build, test, and verify locally |
| [RELEASE.md](docs/RELEASE.md) | Maintainer release process |
| [CONTRIBUTING.md](CONTRIBUTING.md) | How to contribute |
| [CHANGELOG.md](CHANGELOG.md) | Release history |
| [SECURITY.md](SECURITY.md) | Security policy |

## Contact

[info@muskometer.org](mailto:info@muskometer.org)

## License

MIT — see [LICENSE](LICENSE). Copyright [Jordan Golson](https://jordangolson.com) / [@jlgolson](https://github.com/jlgolson).

## Disclaimer

Ownership share counts come from SEC Form 4 filings; issuer outstanding for the parity card from companyfacts / cover defaults. Figures are illustrative — not financial advice. Not affiliated with Tesla, SpaceX, or Elon Musk. **[docs/DISCLAIMER.md](docs/DISCLAIMER.md)** · **[docs/HOLDINGS.md](docs/HOLDINGS.md)**
