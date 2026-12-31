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
- **Share** — copy an image card or text summary with the person's name, quote time and a warning if the last refresh failed
- **Desktop widgets** — choose a person for each widget. Standalone widgets keep the last successful total and mark it stale if they can't refresh.
- **Alerts** — choose gain and loss thresholds per person or enable a closing summary in Settings
- **Launch at login** — always-on menu bar utility
- **Holdings** — one shared GitHub file with SEC-based updates for all nine people and issuer totals for the parity card

## Keyboard shortcuts

| Shortcut | Action |
|----------|--------|
| **⌘R** | Refresh quotes |
| **⌘⇧C** | Copy the configured image or text. Enable global copying in Settings → Sharing to use this shortcut in other apps. |
| **⌘,** | Open Settings |
| **← / →** | Inspect an earlier or later point when the chart has focus |
| **Esc** | Return to live values while inspecting the chart, or close standalone Settings |

## FAQ

**Is this financial advice?**  
No. Muskometer shows illustrative *paper gains* for entertainment. It is not investment advice, tax guidance, or a real-time trading tool. Not affiliated with Tesla, SpaceX, or Elon Musk. See **[docs/DISCLAIMER.md](docs/DISCLAIMER.md)**.

**Where do share counts come from?**  
See [how we calculate this](#how-we-calculate-this) for each person’s numbers and sources. GitHub Actions checks public SEC filings. The app and widget fetch one shared file. The estimates include personal trusts and vested options, and exclude independent charities, disclaimed shares and unearned performance awards. Some estimates rely on older disclosures. The Elon-only parity card uses separate company-wide totals. Live quotes come from Yahoo Finance.

**When does the number update?**  
Quotes auto-refresh only during the **regular US session** (9:30 AM–4:00 PM ET, or early close) using your Settings interval (60–120s, default 90s). Pre-market and post-market are treated as closed. Overnight and on weekends the app sleeps until the next regular open, then refreshes immediately when the session starts; the label shows the last regular close until then (use **Refresh** or **⌘R** to update manually).

**What data does the app collect?**  
Nothing leaves your Mac except HTTPS requests to Yahoo Finance for prices and GitHub for the public holdings file, plus optional Sparkle update checks at muskometer.org and downloads from GitHub Releases. Preferences stay in UserDefaults. See **[docs/PRIVACY.md](docs/PRIVACY.md)**.

## How we calculate this

Open **About** in the popover or **Settings → Holdings → How we calculate this** to see the starting positions and open the underlying SEC filings. The About picker lets you look up anyone without changing whose gains appear in the menu bar.

Muskometer estimates the daily change in the value of **selected public holdings**. The figures below are the starting positions reviewed December 12, 2026. In **Settings → Holdings**, check the date for each symbol. A fresh download can still contain an old disclosure.

For each ticker, we calculate the position’s value at the latest regular-session price and at the previous close. Today’s gain is the difference. We add the dollar changes across tickers and divide by the combined previous-close value for the percentage. We use the same holdings at both prices, so the result measures price movement and excludes cash from sales, dividends, taxes and debt.

- **Shares** are valued at the quoted price. We count direct shares and identified personal or family trusts. We leave out independent charities, explicitly disclaimed positions and the principal of charitable remainder trusts.
- **Vested options** contribute their [intrinsic value](https://www.optionseducation.org/optionsoverview/options-pricing). Each is worth the stock price minus its exercise price, with a minimum of zero. We exclude time value and unearned performance awards. For example, a call with a $10 strike contributes $2 of gain when the stock goes from $9 to $12. A share contributes $3.
- **Share classes** with their own tickers get their own quotes. For Alphabet, Class A and convertible Class B use GOOGL. Nonvoting Class C uses GOOG. We multiply each class by its own price before adding the values.

### Elon Musk

**Tesla · TSLA** — 699,580,882 shares. The [Form 4](https://www.sec.gov/Archives/edgar/data/1318605/000110465926075213/xslF345X06/tm2618092-2_4seq1.xml) shows 710,172,677 direct shares and 413,152,109 trust shares. We subtract 423,743,904 unearned shares from the 2025 award. That matches [Tesla’s proxy, footnote 2](https://www.sec.gov/Archives/edgar/data/1318605/000110465926116700/tm267596-1_def14a.htm). The older performance award was earned, though a service condition still applies.

**SpaceX · SPCX** — 849,494,440 Class A and 3,916,980,790 Class B shares, plus [350,000,000 vested options at $8.3998](https://www.sec.gov/Archives/edgar/data/1494730/000162828026044069/wk-form4_1781740812.xml). The 5,116,475,230 total already includes those options. Above the strike, exercising would cost $2,939,930,000. The [Schedule 13G](https://www.sec.gov/Archives/edgar/data/1181412/000110465926095936/xslSCHEDULE_13G_X02/primary_doc.xml) also lists 1,302,072,285 unearned shares that we exclude.

### Mark Zuckerberg

**Meta · META** — 341,117,213 shares across 12 Class B accounts, each convertible to Class A at 1:1. His [November 4 Form 4](https://www.sec.gov/Archives/edgar/data/1326801/000095010326017123/xslF345X06/ownership.xml) says he has no financial interest in the Biohub’s 1,220,703 Class A shares, so we exclude those.

### Jeff Bezos

**Amazon · AMZN** — 878,551,932 direct shares after the November 13 gifts. [Footnote 2](https://www.sec.gov/Archives/edgar/data/1018724/000101872426000044/xslF345X06/wk-form4_1794864240.xml) disclaims ownership of 5,087,266 additional shares held through trusts and their LLC.

### Larry Page

**Alphabet · GOOGL** — 389,051,160 Class B shares in the [April 2026 proxy](https://www.sec.gov/Archives/edgar/data/1652044/000130817926000342/goog-20260424.htm).

**Alphabet · GOOG** — **390,272,280 estimated Class C shares**. His [April 2022 Form 4](https://www.sec.gov/Archives/edgar/data/1652044/000120919122025250/xslF345X03/doc4.xml) reported 19,513,614. We multiplied by 20 for the [July 2022 split](https://www.sec.gov/Archives/edgar/data/1652044/000165204423000016/goog-20221231.htm). The newer proxy covers the voting classes and does not confirm this Class C balance.

### Sergey Brin

**Alphabet · GOOGL and GOOG** — 37,469 Class A plus 357,863,158 direct Class B shares give 357,900,627 GOOGL equivalents. The [November 30 Form 4](https://www.sec.gov/Archives/edgar/data/1295032/000119312526485643/xslF345X06/ownership.xml) also reports 359,101,692 direct GOOG shares. Two charitable remainder trusts each hold 172,700 shares of each of Classes B and C. We exclude both trusts’ principal.

### Michael Dell

**Dell Technologies · DELL** — 262,992,354 shares. [Schedule 13G/A, Item 4](https://www.sec.gov/Archives/edgar/data/1571996/000112329226000125/xslSCHEDULE_13G_X02/primary_doc.xml) identifies 246,834,081 convertible Class A shares and 16,158,273 personal Class C shares. The [April proxy](https://www.sec.gov/Archives/edgar/data/1571996/000119312526226734/d132444ddef14a.htm) includes an additional 2,682,335 foundation shares that we exclude.

### Steve Ballmer

**Microsoft · MSFT** — **319 million estimated shares**. His [August 2014 Form 4](https://www.sec.gov/Archives/edgar/data/902015/000159180714000002/xslF345X03/edgar.xml) reported 333,254,734. [Bloomberg](https://www.bloomberg.com/billionaires/profiles/steven-a-ballmer/) estimates he sold about 14 million to help buy the Clippers. We use the rounded estimate. No recent Microsoft filing confirms the current balance.

### Larry Ellison

**Oracle · ORCL** — 1,158,232,353 shares plus 142,821 options at $280.07, totaling 1,158,375,174 share equivalents. The [September proxy](https://www.sec.gov/Archives/edgar/data/1341439/000119312526402816/orcl-20260925.htm) includes options exercisable within 60 days. We exclude [223,099 restricted units](https://www.sec.gov/Archives/edgar/data/1341439/000134143926000103/xslF345X06/form4.xml) that first vest in October 2027.

### Jensen Huang

**NVIDIA · NVDA** — 811,175,412 shares. The [December 2 Form 3](https://www.sec.gov/Archives/edgar/data/1197649/000119764926000015/xslF345X06/wk-form3_1796262602.xml) lists 69,754,918 direct shares plus 741,420,494 across family trusts and LLCs. We exclude the separate Huang Foundation, in which the [proxy](https://www.sec.gov/Archives/edgar/data/1045810/000104581026000036/nvda-20260512.htm) reports no personal financial interest.

See [holdings and sources](docs/HOLDINGS.md) for filing reconciliation, automatic updates, manual overrides and the separate company-wide share counts used for market-cap parity.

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

Share counts include estimates based on public filings. The parity card uses separate company-wide totals. Figures are illustrative — not financial advice. Not affiliated with Tesla, SpaceX, or Elon Musk. **[docs/DISCLAIMER.md](docs/DISCLAIMER.md)** · **[docs/HOLDINGS.md](docs/HOLDINGS.md)**
