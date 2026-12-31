# Holdings and quotes

Muskometer tracks paper gains for a **selected person**. Elon Musk is the default. The popover tagline (“What’s … up to today?”) is a **Person** menu that switches whose holdings and quotes drive the menu bar and popover. The choice persists across launches.

The app estimates **personal economic exposure** from selected public holdings. Count direct shares, disclosed personal and family trusts, and vested option equivalents. Exclude independent charitable foundations, explicitly disclaimed holdings and unearned performance awards. A trustee can report shares held for others. A charitable remainder trust can pay a beneficiary without giving that person ownership of the full portfolio, so the estimate excludes its principal. See the [IRS explanation of remainder trusts](https://www.irs.gov/charities-non-profits/charitable-remainder-trusts).

These are estimates of daily paper gains. Trust terms and beneficiaries can be private. The app uses the filing’s identified personal accounts as a proxy for exposure. It cannot infer exact entitlements from a trustee’s name or measure the value of a future income stream.

## People and default share counts

Reviewed December 12, 2026. These are bundled starting values. The [shared holdings feed](#shared-holdings-feed) checks all nine reporting people. Prices refresh independently. A recent check can still point to a years-old disclosure.

| Person | Ticker(s) | Default shares | Source (seed) |
|--------|-----------|----------------|---------------|
| **Elon Musk** (default) | TSLA, SPCX | see [Elon detail](#elon-musk-tsla--spcx) | SEC Form 4 reconstruction |
| **Mark Zuckerberg** | META | 341,117,213 | [Form 4](https://www.sec.gov/Archives/edgar/data/1326801/000095010326017123/xslF345X06/ownership.xml) (period 2026-11-04): Class A+B with pecuniary interest; excludes Biohub Class A marked no pecuniary interest |
| **Jeff Bezos** | AMZN | 878,551,932 | [Form 4](https://www.sec.gov/Archives/edgar/data/1018724/000101872426000044/xslF345X06/wk-form4_1794864240.xml) (filed 2026-11-16): direct shares only. Footnote 2 disclaims beneficial ownership of 5,087,266 shares held through trusts and their LLC. |
| **Larry Page** | GOOGL, GOOG | 389,051,160 + 390,272,280 | [Alphabet proxy](https://www.sec.gov/Archives/edgar/data/1652044/000130817926000342/goog-20260424.htm) as of 2026-04-06: Class B (1:1 with GOOGL quote). Class C is an estimate based on the [April 2022 Form 4](https://www.sec.gov/Archives/edgar/data/1652044/000120919122025250/xslF345X03/doc4.xml), adjusted for the [July split](https://www.sec.gov/Archives/edgar/data/1652044/000165204423000016/goog-20221231.htm) of 20 shares for one. |
| **Sergey Brin** | GOOGL, GOOG | 357,900,627 + 359,101,692 | [Form 4](https://www.sec.gov/Archives/edgar/data/1295032/000119312526485643/xslF345X06/ownership.xml) (period 2026-11-30): Class A 37,469 + direct Class B 357,863,158. Separately count 359,101,692 directly held Class C shares as GOOG. Exclude both trusts’ Class B and Class C balances. |
| **Michael Dell** | DELL | 262,992,354 | [Schedule 13G/A, Item 4](https://www.sec.gov/Archives/edgar/data/1571996/000112329226000125/xslSCHEDULE_13G_X02/primary_doc.xml) as of 2025-12-31. Class A 246,834,081 + personal Class C 16,158,273. Class A converts 1:1 into DELL. |
| **Steve Ballmer** | MSFT | 319,000,000 | Last MSFT Form 4 (2014-08-19) reported 333,254,734; seed subtracts ~14M Clippers-financing sales commonly cited after that filing. No later MSFT Form 4 |
| **Larry Ellison** | ORCL | 1,158,375,174 | [Oracle proxy](https://www.sec.gov/Archives/edgar/data/1341439/000119312526402816/orcl-20260925.htm) as of 2026-09-21 beneficial total (includes 142,821 options exercisable within 60 days) |
| **Jensen Huang** | NVDA | 811,175,412 | [Form 3](https://www.sec.gov/Archives/edgar/data/1197649/000119764926000015/xslF345X06/wk-form3_1796262602.xml) as of 2026-11-22: direct 69,754,918 + trusts/LLCs 741,420,494 |

**Michael Dell.** The [April proxy](https://www.sec.gov/Archives/edgar/data/1571996/000119312526226734/d132444ddef14a.htm) corroborates the same personal total after removing 2,682,335 foundation shares from 265,674,689. The foundation’s later filings do not change the personal count. Future Schedule 13G updates must reconcile personal Class A, personal Class C and any foundation position against the reported total. An aggregate alone requires review.

**Steve Ballmer.** The [2014 Form 4](https://www.sec.gov/Archives/edgar/data/902015/000159180714000002/xslF345X03/edgar.xml) is a historical balance. [Bloomberg’s estimate](https://www.bloomberg.com/billionaires/profiles/steven-a-ballmer/) accounts for an estimated sale to help finance the Clippers purchase. The app rounds this estimate to 319 million.

Reporting-person CIKs (EDGAR): Musk `0001494730`, Zuckerberg `0001548760`, Bezos `0001043298`, Page `0001295231`, Brin `0001295032`, Dell `0000908724`, Ballmer `0000902015`, Ellison `0000901999`, Huang `0001197649`.

## Shared holdings feed

GitHub Actions checks the SEC after each US weekday and writes one [JSON file](https://raw.githubusercontent.com/jlgolson/muskometer/holdings-data/holdings.json) on the separate `holdings-data` branch. The app and widget download that file over HTTPS. They never need to send a person selection to GitHub or contact EDGAR. Each sandbox keeps one validated document up to 32 KiB and normally checks at most daily. Concurrent requests share a download. The app applies the selected person’s numbers and the widget can update independently.

**Settings → Holdings** shows the source and date. Saved manual edits pause updates for that person until you explicitly replace the edits or reset. A widget with App Group access can honor the menu bar’s overrides. A standalone widget uses public counts. The app migrates prior bundled balances once for Musk, Bezos, Brin and Dell and clears charts and records based on those totals. Explicit manual overrides are preserved. Version 3 requires both Alphabet tickers and the option count for each reviewed grant. The upgrade discards chart and record history calculated under the previous valuation rules. A manual edit to an option-bearing ticker treats the entered count as ordinary shares until the next explicit sync or reset.

The publisher checks SEC submissions against reviewed reporting people, issuers and filing baselines. Each person has a separate record, even when two people share a ticker. GOOG and GOOGL have independent effective dates. A disclosure about one class leaves the other class unchanged. A filing can report a single trust or share class. Only recognized balances can replace the corresponding parts of a total. New awards, novel vehicles, ambiguous amendments, missing history and incomplete disclosures can require human review. A failed profile retains its previous check date while other profiles can advance. A partial run flags a failed workflow for investigation. A first publication must validate all nine people. The client rejects malformed documents, older revisions and future dates. The app also keeps its prior count if the latest run could not verify this person or the file is at least a week old.

A check date is distinct from the date of the underlying position. Private sales and grants may be undisclosed. Proxy and estimate baselines still require periodic review, especially for inactive insiders, changes in option eligibility, and where only a proxy discloses a complete total. A new filing is never assumed to replace every account.

## Elon Musk (TSLA + SPCX)

The publisher reconstructs Musk’s Form 4 balances and excludes unearned performance shares from both companies. On December 12, 2026, the [EDGAR submissions feed](https://data.sec.gov/submissions/CIK0001494730.json) showed June 17 as his latest Form 4 filing date. The production parser returned both defaults below. Settings distinguishes the date of the check from the filing dates.

| Ticker | Default (until SEC sync) | How it's derived |
|--------|--------------------------|------------------|
| **TSLA** | 699,580,882 | [Tesla Form 4](https://www.sec.gov/Archives/edgar/data/1318605/000110465926075213/xslF345X06/tm2618092-2_4seq1.xml) (period 2026-06-16): last direct (`D`) common **710,172,677** − unearned **423,743,904** + trust (`I` By Trust) **413,152,109** |
| **SPCX** | 5,116,475,230 | [SpaceX Form 4](https://www.sec.gov/Archives/edgar/data/1181412/000162828026044069/xslF345X06/wk-form4_1781740812.xml): last-row-wins Class A+B tables **4,766,475,230** + vested option underlying **350,000,000** |

**TSLA aggregation** — Reconcile direct and trust holdings separately. Ignore derivative rows. Deduct the unearned 2025 award once from the latest direct balance. The [Tesla proxy, footnote 2](https://www.sec.gov/Archives/edgar/data/1318605/000110465926116700/tm267596-1_def14a.htm) confirms the resulting **699,580,882**. That includes 286,428,773 net shares from the exercised 2018 award, which met its performance conditions and still carries a service condition. Review the exclusion if any tranche is earned or forfeited.

**SPCX aggregation** — SpaceX filings split holdings across Class A, Class B, preferred series, trusts, and derivative tables. Muskometer:

- Keeps Class A and Class B common 1:1 in separate buckets identified by normalized security class, direct/indirect ownership, and ownership nature. Option buckets also include exact strike and expiration identity.
- Applies absolute post-transaction balances by effective date. Document order resolves same-day transactions within one ordinary filing; later filings do not erase unchanged buckets. Trusted anchor holding rows without transaction dates use the anchor filing date, not its earlier report period.
- Converts leftover preferred series to Class A-equivalent (series A/B preferred × 50 per filing footnotes; IPO conversion already zeroed preferred on the June 17 filing).
- **Adds** vested option underlying shares when `securityTitle` contains `"option"` (the live row is **350,000,000** Class B, Form 4 F8 / Form 3 F4: fully vested and exercisable, strike $8.3998, expire 2031-02-11).
- **Does not** add unvested performance-based restricted Class B named only in remarks (SpaceX CEO Award **1,000,000,000** + AI CEO Award **302,072,285** ≈ **1.302B** total). The [August Schedule 13G](https://www.sec.gov/Archives/edgar/data/1181412/000110465926095936/xslSCHEDULE_13G_X02/primary_doc.xml) includes those 1,302,072,285 shares, bringing its total to 6,418,547,515. They remain excluded while unearned. Review the accounting when these awards change.

The option count is part of the share-equivalent total. Only the remaining options carry an exercise cost. If a filing reports an exercise into common stock, the total can stay unchanged while the option count falls. The app recomputes the position in that case too.

**Dated reconstruction** — A Class A sale changes that bucket while preserving Class B, other trusts, and vested options. Each run starts from the immutable anchors, so replay is idempotent. Historical amendments cannot replace newer balances; an amendment must uniquely identify its original bucket/date before a correction applies. Explicit zero is a valid disposal. Unknown identities, conflicting same-day filings, missing dates, malformed/nonintegral/overflowing quantities, and incomplete relevant documents remain unresolved instead of becoming zero or silently restoring baseline counts. The SPCX anchor was filed June 17 despite its February report date.

**Coverage limits** — Both Musk tickers must reconcile for publication. The scan must validate both anchors within 100 unique Form 4 or 4/A accessions, 10 archive pages and 10,000 observations. Renew the anchors before 99 newer filings push either one out of range. The full budget is 211 requests with pacing and cancellation checks. Review grants, splits, changes to award terms and any new ownership categories against the original filings. A change in vesting without a matching filing cannot be inferred automatically.

**Pre-merge check** — Pull requests that touch the holdings workflow or its inputs run the filing tests with read-only permissions. On branches in this repository the runner also builds and validates a complete live snapshot in temporary storage. This does not publish the file.

**Publisher operation** — Merge the workflow to `main` and run **Update public holdings** once before shipping a client. The workflow needs permission to write the data branch. Confirm the public URL returns a valid document and check workflow failures. For a local end-to-end run with no publication, use the following commands.

```sh
mkdir -p build
python3 -B -m unittest discover -s scripts -p 'test_*holdings.py'
bash scripts/check-sec.sh --generate build/holdings.json
bash scripts/check-sec.sh --validate build/holdings.json
```

Pass `--previous build/holdings.json` after a different output path to test an incremental run. With no arguments the script prints Musk’s live totals and available companyfacts. Check issuer outstanding totals against each quarterly or annual cover, particularly when companyfacts lacks a combined Class A and B total. The award adjustment affects personal holdings only.

## Valuing positions

For a stock price `P`, a total of `N` share equivalents, `Q` vested options and an exercise price `K`, the value is `(N − Q) × P + Q × max(P − K, 0)`. We use the same formula for live quotes, previous-close values, intraday history and widgets. Time value, dividends, taxes and debt are excluded.

The reviewed SpaceX grant has a strike of $8.3998. Above it, 350 million options cost $2,939,930,000 to exercise. Oracle’s 142,821 options carry a $280.07 strike. Below the applicable strike, only ordinary shares contribute to the position’s intrinsic value. An unrecognized grant or an ambiguous change needs a filing review.

GOOGL and GOOG use separate quotes. The publisher keeps their source dates separate even when a transaction updates just one of them. A full breakdown with individual sources appears in the [README](../README.md#how-we-calculate-this).

## Live prices

Quotes come from Yahoo Finance (`query1.finance.yahoo.com`) for the selected person’s tickers. Quotes auto-refresh only during the **regular US session** (9:30 AM–4:00 PM ET, or early close). The Settings interval (60–120s, default **90s**) applies throughout RTH. Pre-market and post-market are treated as closed. At the end of an observed regular session, the app attempts one closing fetch and allows one bounded recovery attempt on failure. Overnight and on weekends it sleeps until the next regular open and refreshes promptly; manual refresh still works. A failed close finalizes the day from the last real regular-session observation, keeps its timestamp and stale status, and labels it as last observed rather than a newly received closing price. Holdings checks run independently of price downloads.

The app and widget check each timestamped Yahoo quote and each chart point against the same Eastern trading date. Before the open, on weekends and on holidays, that date is the most recent trading day. For example, Friday's chart can accompany Friday's close on Monday morning. Once Monday's prices arrive, Friday's chart disappears even if Monday's chart is unavailable.

When the widget runs without the app's shared catalog, it saves one successful total per person. If a later refresh fails, it shows the saved total with its original time and a **Stale data** warning. The holdings, option counts and valuation rules must still match.

## Paper gain math

```
value(P) = ordinaryShares × P + vestedOptions × max(P − exercisePrice, 0)
paperGain = value(currentPrice) − value(previousClose)
```

Combined paper gain is the sum across the selected person’s tickers. Combined **percent** change is portfolio-weighted on prior close value — not a simple average of the tickers.

Figures are **illustrative** — not financial advice.

## Issuer outstanding vs Form 4 ownership (Elon / parity card)

Muskometer tracks **two different share numbers** for Tesla and SpaceX:

| Concept | What it measures | Source | Used for |
|---------|------------------|--------|----------|
| **Form 4 ownership** | Musk’s Form 4 holdings (TSLA: direct + trust common less unearned performance shares; SPCX: Class A-equivalent tables + vested options) | Form 4 balances in the GitHub feed | Paper gain, portfolio worth, stock rows |
| **Issuer outstanding** | Company-wide shares outstanding (mcap base) | SEC companyfacts (`data.sec.gov` XBRL) with cover-derived bundled defaults | Merger market-cap parity card only |

These paths are independent: Form 4 ownership never writes issuer outstanding, and companyfacts never overwrites Form 4 share counts. Missing companyfacts leave prior or default totals in place.

| Ticker | Default outstanding | Derivation |
|--------|---------------------|------------|
| **TSLA** | 3,952,757,946 | `dei:EntityCommonStockSharesOutstanding`, end 2026-10-15 ([Tesla 10-Q](https://www.sec.gov/Archives/edgar/data/1318605/000162828026066775/tsla-20260930.htm)) |
| **SPCX** | 13,581,063,709 | [SpaceX 10-Q cover](https://www.sec.gov/Archives/edgar/data/1181412/000162828026066880/spcx-20260930.htm) as of 2026-10-15: Class A **8,246,541,218** + Class B **5,334,522,491**. Cover already includes the earlier Cursor Class A issuance. |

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
