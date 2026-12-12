"""Replay SEC ownership filings after the reviewed non-Musk snapshots.

One position is a *post*-transaction balance for one class and one owner.
Partial Form 4s can replace known positions but cannot establish a new trust's
identity or explain a reorganization. Leave those to review.
"""

import datetime as dt
import json
import re
import xml.etree.ElementTree as ET
from typing import NamedTuple


class Profile(NamedTuple):
    owner: int
    issuer: int
    symbol: str
    as_of: str
    source: str
    positions: dict


# Positions keyed by class and Form 3/4 nature of ownership. D means direct.
# See docs/HOLDINGS.md for inclusion policies. Proxy totals do not, in general,
# identify individual account balances and cannot be overwritten by one row.
PROFILES = {
    "zuckerberg": Profile(1548760, 1326801, "META", "2026-11-04", "Form 4", {
        ("B", "By CZI Holdings, LLC"): 97_220_640,
        ("B", "By Mark Zuckerberg, Trustee Of The Mark Zuckerberg Trust Dated July 7, 2006"): 3_388_097,
        ("B", "By Chan Zuckerberg Holdings, LLC"): 17_061_801,
        ("B", "By CZI Holdings I, LLC"): 12_000_000,
        ("B", "By Chan Zuckerberg Holdings II, LLC"): 8_663_023,
        ("B", "By Chan Zuckerberg Holdings III, LLC"): 2_783_552,
        ("B", "CZ Management, LLC"): 100,
        ("B", "By Chan Zuckerberg Holdings IV, LLC"): 50_000_000,
        ("B", "By Chan Zuckerberg Holdings V, LLC"): 50_000_000,
        ("B", "By Chan Zuckerberg Holdings VI, LLC"): 40_000_000,
        ("B", "By Chan Zuckerberg Holdings A LLC"): 10_000_000,
        ("B", "By Chan Zuckerberg Holdings VII, LLC"): 50_000_000,
    }),
    "bezos": Profile(1043298, 1018724, "AMZN", "2026-11-13", "Form 4", {
        ("common", "D"): 878_551_932,
    }),
    "page": Profile(1295231, 1652044, "GOOGL", "2026-04-06", "Estimate", {
        ("B", "D"): 389_051_160, ("A", "D"): 0,
        ("C", "D"): 19_513_614 * 20,  # April 2022 Form 4, then July 20-for-1 split.
    }),
    "brin": Profile(1295032, 1652044, "GOOGL", "2026-11-30", "Form 4", {
        ("A", "D"): 37_469, ("B", "D"): 357_863_158, ("C", "D"): 359_101_692,
    }),
    "dell": Profile(908724, 1571996, "DELL", "2025-12-31", "Schedule 13G/A", {
        ("A", "D"): 246_834_081, ("C", "D"): 16_158_273,
    }),
    "ballmer": Profile(902015, 789019, "MSFT", "2014-08-19", "Estimate", {
        ("common", "D"): 319_000_000,
    }),
    "ellison": Profile(901999, 1341439, "ORCL", "2026-09-21", "Proxy", {
        ("common", "D"): 1_158_232_353, ("exercisable", "proxy"): 142_821,
    }),
    "huang": Profile(1197649, 1045810, "NVDA", "2026-11-22", "Form 3", {
        ("common", "D"): 69_754_918,
        ("common", "By Trust"): 467_693_547,
        ("common", "By Irrevocable Trust"): 31_421_011,
        ("common", "By Irrevocable Remainder Trust"): 109_040_602,
        ("common", "By Limited Liability Company 1"): 6_632_667,
        ("common", "By Limited Liability Company 2"): 6_632_667,
        **{("common", f"By Limited Liability Company {n}"): 30_000_000 for n in range(3, 7)},
    }),
}


# Ignore only reviewed non-personal accounts. Unknown identities still stop
# that profile's update. A trustee can report shares without owning them.
EXCLUDED = {
    (1548760, "A", "By Chan Zuckerberg Biohub, Inc."),
    (908724, "C", "By Michael & Susan Dell Foundation"),
    (1295032, "C", "SMB Pacific 2021 Charitable Remainder Unitrust I"),
    (1295032, "C", "SMB Pacific 2021 Charitable Remainder Unitrust II"),
    (1295032, "B", "SMB Pacific 2021 Charitable Remainder Unitrust I"),
    (1295032, "B", "SMB Pacific 2021 Charitable Remainder Unitrust II"),
}


def _date(value):
    if not re.fullmatch(r"\d{4}-\d{2}-\d{2}", value):
        raise ValueError(f"Invalid SEC date {value!r}")
    return dt.date.fromisoformat(value).isoformat()


def _field(element, path):
    items = element.findall(path)
    if len(items) != 1 or not (items[0].text or "").strip():
        raise ValueError(f"Missing or ambiguous {path}")
    return " ".join(items[0].text.split())


def _shares(value):
    if not re.fullmatch(r"[0-9]{1,12}(?:\.0+)?", value):
        raise ValueError(f"Invalid share balance {value!r}")
    return int(value.split(".")[0])


# Most recent *person* filing checked on 2026-12-12. These are coverage
# markers, including filings for other issuers, not necessarily seed sources.
# A missing marker is an error: a truncated feed must not resurrect defaults.
REVIEWED = {
    "zuckerberg": "0000950103-26-017123",
    "bezos": "0001018724-26-000044",
    "page": "0001652044-23-000027",
    "brin": "0001193125-26-485643",
    "dell": "0001193125-26-429152",
    "ballmer": "0000950170-25-058893",
    "ellison": "0001341439-26-000103",
    "huang": "0001197649-26-000015",
}


def _filings(profile, marker, get):
    data = json.loads(get(f"https://data.sec.gov/submissions/CIK{profile.owner:010d}.json"))
    if int(data["cik"]) != profile.owner:
        raise ValueError("Wrong reporting person in SEC submissions")
    recent = data["filings"]["recent"]
    columns = [recent[name] for name in ("filingDate", "accessionNumber", "form", "primaryDocument")]
    if any(not isinstance(col, list) or len(col) != len(columns[0]) for col in columns):
        raise ValueError("Incomplete SEC submissions columns")
    if columns[1].count(marker) != 1:
        raise ValueError("SEC history no longer covers the reviewed snapshot; rebase it")
    seen = set()
    cutoff = columns[1].index(marker)
    if any(date > columns[0][cutoff] for date in columns[0][cutoff:]):
        raise ValueError("Newer SEC filings appear behind the reviewed filing")
    rows = list(zip(*columns))[:cutoff]
    if [r[0] for r in rows] != sorted((r[0] for r in rows), reverse=True):
        raise ValueError("Unordered SEC filing history")
    for filed, acc, form, path in reversed(rows):
        _date(filed)
        if not isinstance(form, str) or not form or form != form.strip():
            raise ValueError("Missing SEC filing type")
        if form not in (
            "3", "3/A", "4", "4/A", "5", "5/A",
            "SCHEDULE 13G", "SCHEDULE 13G/A", "SCHEDULE 13D", "SCHEDULE 13D/A",
        ):
            continue
        if acc in seen or len(seen) >= 100 or not re.fullmatch(r"[0-9]{10}-[0-9]{2}-[0-9]{6}", acc):
            raise ValueError(f"Unexpected filing or excessive history at {acc}; review baseline")
        seen.add(acc)
        filename = path.split("/")[-1]
        if not re.fullmatch(r"[A-Za-z0-9_-][A-Za-z0-9_.-]*\.xml", filename):
            raise ValueError(f"{acc} needs review: no ownership XML")
        url = f"https://www.sec.gov/Archives/edgar/data/{profile.owner}/{acc.replace('-', '')}/{filename}"
        root = ET.fromstring(get(url))
        for element in root.iter():
            element.tag = element.tag.split("}")[-1]
        yield filed, acc, form, root


def _row_notes(root, row):
    refs = {el.get("id") for el in row.iter("footnoteId") if el.get("id")}
    notes = []
    for note in root.findall("footnotes/footnote"):
        if note.get("id") in refs:
            notes.append(" ".join("".join(note.itertext()).lower().split()))
    if len(notes) != len(refs):
        raise ValueError("Unresolved reference to an ownership footnote")
    return " ".join(notes)


def _position(profile, row, derivative, notes):
    title = _field(row, "securityTitle/value").lower()
    symbol = profile.symbol
    if symbol == "GOOGL" and title == "class c capital stock" and not derivative:
        kind = "C"
    elif symbol in ("META", "GOOGL", "DELL"):
        allowed = ("a", "c") if symbol == "DELL" else ("a", "b")
        if title not in {f"class {letter} common stock" for letter in allowed}:
            raise ValueError(f"Review unfamiliar security {title!r}")
        kind = title[6].upper()
        if derivative:
            underlying = _field(row, "underlyingSecurity/underlyingSecurityTitle/value")
            expected = "Class C Common Stock" if symbol == "DELL" else "Class A Common Stock"
            convertible = "A" if symbol == "DELL" else "B"
            if kind != convertible or underlying != expected:
                raise ValueError("Unrecognized conversion")
    elif title in ("common stock", "common stock, par value $.01 per share") and not derivative:
        kind = "common"
    else:
        raise ValueError(f"Review unfamiliar security {title!r}")
    ownership = _field(row, "ownershipNature/directOrIndirectOwnership/value")
    if ownership == "I":
        name = _field(row, "ownershipNature/natureOfOwnership/value")
        if name == "D":
            raise ValueError("Indirect owner indistinguishable from direct")
        if (profile.owner, kind, name) in EXCLUDED:
            return None
        if symbol == "AMZN" and name == "See Footnote":
            # A generic label is not a stable account identifier. Require the
            # disclaimer on the actual row, not just anywhere in the report.
            if "the reporting person disclaims beneficial ownership of the shares." in notes:
                return None
            raise ValueError("Verify the ownership of the Amazon trust shares")
    elif ownership == "D":
        name = "D"
    else:
        raise ValueError(f"Unknown ownership type {ownership!r}")
    return kind, name


def _balances(profile, root, form, filed):
    if root.tag != "ownershipDocument" or _field(root, "documentType") != form:
        raise ValueError("Unexpected SEC ownership document")
    if int(_field(root, "issuer/issuerCik")) != profile.issuer:
        if (root.findtext("issuer/issuerTradingSymbol") or "").strip().upper() == profile.symbol:
            raise ValueError("Issuer CIK does not match ticker")
        return None  # e.g. Dell also files for other issuers
    ticker = _field(root, "issuer/issuerTradingSymbol").upper()
    if ticker != profile.symbol and not (profile.symbol == "GOOGL" and ticker == "GOOG"):
        raise ValueError("Issuer ticker changed")
    if len(root.findall("reportingOwner")) != 1 or int(_field(
            root, "reportingOwner/reportingOwnerId/rptOwnerCik")) != profile.owner:
        raise ValueError("Wrong or multiple reporting owners")
    if form not in ("3", "4", "5"):
        raise ValueError(f"{form} amendment requires review")
    period = _date(_field(root, "periodOfReport"))
    if period > filed:
        raise ValueError("Report period after filing")
    changes = {}
    seen_rows = False
    for table in ("nonDerivative", "derivative"):
        for row in root.findall(table + "Table/*"):
            seen_rows = True
            if row.tag not in (table + "Transaction", table + "Holding"):
                raise ValueError(f"Unsupported ownership row {row.tag}")
            transaction = row.tag.endswith("Transaction")
            effective = _date(_field(row, "transactionDate/value")) if transaction else period
            if effective < period or effective > filed or (transaction and form == "3"):
                raise ValueError("Invalid transaction date")
            notes = _row_notes(root, row)
            key = _position(profile, row, table == "derivative", notes)
            if key is None:
                continue
            # A post-transaction common-stock balance may already include a
            # performance grant. Require review instead of adding it by default.
            disclosure = notes + " " + " ".join((root.findtext("remarks") or "").lower().split())
            if row.findtext("transactionCoding/transactionCode", "").strip() == "A" or any(
                term in disclosure for term in ("unearned", "performance", "unvested", "restricted stock",
                                                "restricted shares", "disclaims", "no pecuniary interest")
            ):
                raise ValueError("Confirm personal exposure and award vesting")
            balance = _shares(_field(row, "postTransactionAmounts/sharesOwnedFollowingTransaction/value"))
            if key in changes:
                last_date, _, dated = changes[key]
                if not (dated and transaction and last_date <= effective):
                    raise ValueError(f"Conflicting or out-of-order positions for {key}")
            changes[key] = effective, balance, transaction
    if not seen_rows:
        raise ValueError("Empty ownership report")
    return period, changes


def _schedule(profile, root, filed, form):
    """Reconcile Dell’s personal A and C positions to the disclosed gross total."""
    if int(_field(root, ".//issuerCik")) != profile.issuer:
        return None
    if profile.symbol != "DELL" or form not in ("SCHEDULE 13G", "SCHEDULE 13G/A"):
        raise ValueError("Confirm schedule ownership definition against profile")
    if (_field(root, "headerData/submissionType") != form
            or int(_field(root, "headerData/filerInfo/filer/filerCredentials/cik")) != profile.owner):
        raise ValueError("Wrong schedule or filer")
    cusip = _field(root, ".//issuerCusipNumber" if root.find(".//issuerCusips") is not None else ".//issuerCusip")
    if cusip != "24703L202":
        raise ValueError("Unexpected Dell share class")
    cover = "formData/coverPageHeaderReportingPersonDetails/"
    if _field(root, cover + "reportingPersonName") != "Michael S. Dell":
        raise ValueError("Not Michael Dell's individual schedule")
    date = _field(root, ".//eventDateRequiresFilingThisStatement")
    effective = dt.datetime.strptime(date, "%m/%d/%Y").date().isoformat()
    if effective > filed:
        raise ValueError("Future schedule date")
    total = _shares(_field(root, cover + "reportingPersonBeneficiallyOwnedAggregateNumberOfShares"))
    # Dell's Item 4 separately identifies his Class A and Class C shares
    # and the foundation's Class C shares. Never treat a bare aggregate as
    # personal or carry forward a fixed deduction from a previous filing.
    amount = _field(root, ".//item4/amountBeneficiallyOwned")
    number = r"([0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)"
    match = re.fullmatch(
        number + r" Amount beneficially owned includes \(a\) " + number +
        r" shares of Class A Common Stock and \(b\) " + number +
        r" shares of Class C Common Stock held of record by the reporting person"
        r"(?: plus \(c\) " + number + r" shares of Class C Common Stock held by the Michael & Susan Dell Foundation)?"
        r"\.{1,2}(?: Each share of Class A Common Stock is convertible into an equal number of shares of Class C Common Stock at any time\.)?"
        r"(?: Assumes the conversion of the Class A Common Stock referred to above into shares of Class C Common Stock\.)?",
        amount, re.IGNORECASE)
    if not match:
        raise ValueError("Dell Item 4 needs a verified personal share breakdown")
    stated, a, c, foundation = (_shares(n.replace(",", "")) for n in match.groups("0"))
    if total != stated or total != a + c + foundation:
        raise ValueError("Dell schedule totals disagree")
    return effective, {("A", "D"): a, ("C", "D"): c}


def _refresh_one(person, profile, get):
    positions = profile.positions.copy()
    source = profile.source
    dates = {profile.symbol: profile.as_of}
    if profile.symbol == "GOOGL":
        dates["GOOG"] = "2022-04-19" if person == "page" else profile.as_of

    def ticker(key):
        return "GOOG" if profile.symbol == "GOOGL" and key[0] == "C" else profile.symbol
    for filed, accession, form, root in _filings(profile, REVIEWED[person], get):
        try:
            if form.startswith("SCHEDULE"):
                snapshot = _schedule(profile, root, filed, form)
                if snapshot is None:
                    continue
                effective, personal = snapshot
                if effective <= dates[profile.symbol]:
                    raise ValueError("Schedule overlaps an existing position")
                positions = personal
                source, dates[profile.symbol] = form.replace("SCHEDULE", "Schedule"), effective
                continue

            report = _balances(profile, root, form, filed)
            if report is None:
                continue
            period, changes = report
            if not changes:
                continue
            if any(period <= dates[ticker(key)] for key in changes):
                raise ValueError("Overlapping or backdated filing")
            if form == "3" and set(changes) != set(positions):
                raise ValueError("Form 3 differs from known ownership structure")
            for key, (_, balance, _) in changes.items():
                if key not in positions:
                    raise ValueError(f"Unrecognized position {key}")
                positions[key] = balance
            source = f"Form {form}"
            for key, (effective, _, _) in changes.items():
                symbol = ticker(key)
                dates[symbol] = max(dates[symbol], effective)
            if person == "ellison" or (person == "page" and (
                    dates["GOOG"] == "2022-04-19" or dates["GOOGL"] == profile.as_of)):
                source = "Estimate"
        except ValueError as error:
            raise ValueError(f"Review {profile.symbol} {accession}: {error}") from error
    shares = dict.fromkeys(dates, 0)
    for key, count in positions.items():
        shares[ticker(key)] += count
    # A recognized post-transaction balance of zero is a real disposal.
    # Missing rows and unknown accounts have already failed above.
    if any(not 0 <= count <= 100_000_000_000 for count in shares.values()):
        raise ValueError(f"Review unexpected totals {shares}")
    row = {"shares": shares, "asOf": dates, "source": source}
    if person == "ellison":
        row["optionShares"] = {"ORCL": positions[("exercisable", "proxy")]}
    return row


def refresh(get, on_error=None) -> dict[str, dict]:
    """Return independently verified profiles. Without a callback, fail fast."""
    results = {}
    for person, profile in PROFILES.items():
        try:
            results[person] = _refresh_one(person, profile, get)
        except Exception as error:
            if on_error is None:
                raise
            on_error(person, error)
    return results
