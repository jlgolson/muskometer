# Holdings and quotes

Muskometer tracks paper gains for a **selected person**. Elon Musk is the default. The popover tagline (“What’s … up to today?”) is a **Person** menu that switches whose holdings and quotes drive the menu bar and popover. The choice persists across launches.

Ownership means **beneficial ownership the person controls and reports** — direct common plus trusts/indirect holdings when disclosed. It is **not** limited to freely sellable shares.

## People and default share counts

Defaults below are best-effort seeds used until a successful SEC sync (Elon) or until you override them in Settings → Holdings. Sources are named so the numbers stay honest when filings move.

| Person | Ticker(s) | Default shares | Source (seed) |
|--------|-----------|----------------|---------------|
| **Elon Musk** (default) | TSLA, SPCX | see [Elon detail](#elon-musk-tsla--spcx) | SEC Form 4 reconstruction |
| **Mark Zuckerberg** | META | 341,117,213 | Form 4 `0000950103-26-017123` (period 2026-11-04): Class A+B with pecuniary interest; excludes Biohub Class A marked no pecuniary interest |
| **Jeff Bezos** | AMZN | 883,639,198 | Form 4 `0001018724-26-000044` (filed 2026-11-16): direct 878,551,932 + indirect trusts 5,087,266 |
| **Larry Page** | GOOGL | 389,051,160 | Alphabet DEF 14A as of 2026-04-06: Class B (1:1 with GOOGL quote) |
| **Sergey Brin** | GOOGL | 358,246,027 | Form 4 `0001193125-26-485643` (period 2026-11-30): Class A 37,469 + Class B direct/trust 358,208,558. Class C Capital Stock on that filing is omitted (separate GOOG quote) |
| **Michael Dell** | DELL | 265,674,689 | Schedule 13G/A `0001123292-26-000125` (as of 2025-12-31): Class A 246,834,081 + Class C 16,158,273 + foundation Class C 2,682,335 (Class A converts 1:1 into DELL) |
| **Steve Ballmer** | MSFT | 319,000,000 | Last MSFT Form 4 (2014-08-19) reported 333,254,734; seed subtracts ~14M Clippers-financing sales commonly cited after that filing. No later MSFT Form 4 |
| **Larry Ellison** | ORCL | 1,158,375,174 | Oracle DEF 14A as of 2026-09-21 beneficial total (includes 142,821 options exercisable within 60 days) |
| **Jensen Huang** | NVDA | 811,175,412 | Form 3 correction as of 2026-11-22: direct 69,754,918 + trusts/LLCs 741,420,494 |

Reporting-person CIKs (EDGAR): Musk `0001494730`, Zuckerberg `0001548760`, Bezos `0001043298`, Page `0001295231`, Brin `0001295032`, Dell `0000908724`, Ballmer `0000902015`, Ellison `0000901999`, Huang `0001197649`.

**SEC Form 4 auto-sync** currently reconstructs **Elon only** (verified TSLA/SPCX anchors). Other people keep bundled defaults (or your overrides) and do not crawl EDGAR on a timer. You can still edit share counts in Settings.

## Elon Musk (TSLA + SPCX)

Share counts come from Elon Musk's **SEC Form 4** filings. The app checks EDGAR once per day and reconstructs each ticker from verified baseline buckets plus later dated Form 4/4A observations, scanning back through both anchors. Defaults below are **Form 4 beneficial ownership he controls and reports** — direct common plus trust/indirect common (including restricted awards on the Form 4). This can differ from the Schedule 13G / DEF 14A beneficial table, and it is **not** limited to freely sellable shares.

| Ticker | Default (until SEC sync) | How it's derived |
|--------|--------------------------|------------------|
| **TSLA** | 1,123,324,786 | Form 4 `0001104659-26-075213` (period 2026-06-16): last direct (`D`) common **710,172,677** + trust (`I` By Trust) **413,152,109** |
| **SPCX** | 5,116,475,230 | Form 4 `0001628280-26-044069`: last-row-wins Class A+B tables **4,766,475,230** + vested option underlying **350,000,000** |

**TSLA aggregation** — Tesla Form 4 common stock he reports as beneficially owned: direct and trust/indirect buckets. Derivative rows (options) are ignored. Undated trust holding rows are treated as of the filing date. Direct restricted CEO awards in the Form 4 post-transaction amount are included. The Schedule 13G / DEF 14A table (**699,580,882**) excludes the 2025 CEO Performance Award and is **not** the app metric.

**SPCX aggregation** — SpaceX filings split holdings across Class A, Class B, preferred series, trusts, and derivative tables. Muskometer:

- Keeps Class A and Class B common 1:1 in separate buckets identified by normalized security class, direct/indirect ownership, and ownership nature. Option buckets also include exact strike and expiration identity.
- Applies absolute post-transaction balances by effective date. Document order resolves same-day transactions within one ordinary filing; later filings do not erase unchanged buckets. Trusted anchor holding rows without transaction dates use the anchor filing date, not its earlier report period.
- Converts leftover preferred series to Class A-equivalent (series A/B preferred × 50 per filing footnotes; IPO conversion already zeroed preferred on the June 17 filing).
- **Adds** vested option underlying shares when `securityTitle` contains `"option"` (the live row is **350,000,000** Class B, Form 4 F8 / Form 3 F4: fully vested and exercisable, strike $8.3998, expire 2031-02-11).
- **Does not** add unvested performance-based restricted Class B named only in remarks (SpaceX CEO Award **1,000,000,000** + AI CEO Award **302,072,285** ≈ **1.302B** total). Those can be voted but are not included until milestones and continued employment.

The 350M options are marked at the Class A last price (Class B converts 1:1). Unpaid strike (~$8.3998 × 350M ≈ **$2.94B**) is **ignored** — paper gain is `shares × Δprice` with the same path as common stock; strike is a constant and does not change the daily swing.

**Dated reconstruction** — A Class A sale changes that bucket while preserving Class B, other trusts, and vested options. Each run starts from the immutable anchors, so replay is idempotent. Historical amendments cannot replace newer balances; an amendment must uniquely identify its original bucket/date before a correction applies. Explicit zero is a valid disposal. Unknown identities, conflicting same-day filings, missing dates, malformed/nonintegral/overflowing quantities, and incomplete relevant documents remain unresolved instead of becoming zero or silently restoring baseline counts. The SPCX anchor was filed June 17 despite its February report date.

**Partial sync and bounds** — Finding a ticker is insufficient: the scan must reach and validate both anchors, within 100 Form 4/4A accessions, 10 unique archive pages, and 10,000 relevant observations. Missing coverage or ambiguous ownership omits the affected ticker. If the result lacks either ticker, AppSettings keeps both prior counts and records the attempt so auto-retry waits about 24 hours. Network failures use the same backoff. **Sync from SEC now** forces a retry. Requests are paced and cancellable; the full request budget is 211, including submission metadata and filing indexes/XML.

**Overrides** — Share counts can be edited manually in Settings; overrides persist until the next successful SEC sync updates them (Elon) or until you change them again.

## Live prices

Quotes come from Yahoo Finance (`query1.finance.yahoo.com`) for the selected person’s tickers. Quotes auto-refresh only during the **regular US session** (9:30 AM–4:00 PM ET, or early close). The Settings interval (60–120s, default **90s**) applies throughout RTH. Pre-market and post-market are treated as closed. At the end of an observed regular session, the app attempts one closing fetch and allows one bounded recovery attempt on failure. Overnight and on weekends it sleeps until the next regular open and refreshes promptly; manual refresh still works. A failed close finalizes the day from the last real regular-session observation, keeps its timestamp and stale status, and labels it as last observed rather than a newly received closing price. SEC synchronization (Elon) runs independently of quote polling.

## Paper gain math

```
paperGain = shareCount × (currentPrice − previousClose)
```

Combined paper gain is the sum across the selected person’s tickers. Combined **percent** change is portfolio-weighted on prior close value — not a simple average of the tickers.

Figures are **illustrative** — not financial advice.

## Issuer outstanding vs Form 4 ownership (Elon / parity card)

Muskometer tracks **two different share numbers** for Tesla and SpaceX:

| Concept | What it measures | Source | Used for |
|---------|------------------|--------|----------|
| **Form 4 ownership** | Musk’s Form 4 holdings (TSLA: direct + trust common; SPCX: Class A-equivalent tables + vested options) | SEC Form 4 XML (daily EDGAR walk) | Paper gain, portfolio worth, stock rows |
| **Issuer outstanding** | Company-wide shares outstanding (mcap base) | SEC companyfacts (`data.sec.gov` XBRL) with cover-derived bundled defaults | Merger market-cap parity card only |

These paths are independent: Form 4 ownership never writes issuer outstanding, and companyfacts never overwrites Form 4 share counts. Outstanding sync is best-effort on the same ~24h SEC cadence; a companyfacts miss leaves prior or default outstanding in place and does not fail Form 4.

| Ticker | Default outstanding | Derivation |
|--------|---------------------|------------|
| **TSLA** | 3,952,757,946 | `dei:EntityCommonStockSharesOutstanding`, end 2026-10-15 (10-Q / companyfacts, accn `0001628280-26-066775`) |
| **SPCX** | 13,581,063,709 | Q3 10-Q cover as of 2026-10-15 (accession `0001628280-26-066880`): Class A **8,246,541,218** + Class B **5,334,522,491**. Cover already includes the earlier Cursor Class A issuance. |

companyfacts for SPCX CIK `0001181412` still has no usable single-entity DEI outstanding total; weighted-average shares are rejected, so prior or cover defaults remain. Endpoint contents can change.

Repeated whole-entity companyfacts totals are deduplicated by the selected period/filing group, retaining accession and form metadata. Equal original/amendment values count once; conflicting values remain unresolved, and an ambiguous DEI result cannot fall back to an older GAAP total.

Settings → Reset to defaults reseeds both ownership and outstanding to bundled values for the **current** person. Weighted-average / EPS share counts (WASO) are **rejected** for mcap — if companyfacts only exposes those, the app keeps the prior or cover default.

### Dual-class SPCX market cap

SpaceX has dual-class common stock. For market-cap parity the app uses:

```
SPCX market cap ≈ Class A Yahoo price × (Class A + Class B outstanding)
```

Class B is super-voting but economically equivalent per share for this toy. The Yahoo **Class A** last price is multiplied by the **A+B** outstanding total (not Class A alone, not fully diluted options/RSUs).

### Implied TSLA at SPCX market-cap parity

The main popover card **“If Tesla had SpaceX’s market cap”** answers: what would one TSLA share be worth if Tesla’s company market cap equaled SpaceX’s?

```
SPCX mcap     = SPCX Class A price × SPCX (A+B) outstanding
TSLA mcap     = TSLA price × TSLA outstanding
implied TSLA  = SPCX mcap / TSLA outstanding
```

The card is **illustrative market-cap parity only** — not a merger announcement, fairness opinion, deal model, or investment advice. It is shown **only for Elon** (and only when a required quote leg is present and inputs pass basic guards). Defaults-only outstanding still shows the card for Elon.

See [DISCLAIMER.md](DISCLAIMER.md).
