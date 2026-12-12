"""Offline tests of mixed SEC histories, partial positions and rejected filings."""

import json
import unittest

if __package__:
    from . import other_holdings as holdings
else:
    import other_holdings as holdings


def row(shares, title="Common Stock", owner=None, date="2026-12-14", underlying=None):
    table = "derivative" if underlying else "nonDerivative"
    tag = table + ("Transaction" if date else "Holding")
    nature = f"<natureOfOwnership><value>{owner}</value></natureOfOwnership>" if owner else ""
    when = f"<transactionDate><value>{date}</value></transactionDate>" if date else ""
    conversion = f"""<underlyingSecurity><underlyingSecurityTitle><value>{underlying}</value>
                     </underlyingSecurityTitle></underlyingSecurity>""" if underlying else ""
    return f"""<{tag}><securityTitle><value>{title}</value></securityTitle>{when}{conversion}
        <ownershipNature><directOrIndirectOwnership><value>{"I" if owner else "D"}</value>
        </directOrIndirectOwnership>{nature}</ownershipNature>
        <postTransactionAmounts><sharesOwnedFollowingTransaction><value>{shares}</value>
        </sharesOwnedFollowingTransaction></postTransactionAmounts></{tag}>"""


def report(person, common="", derivative="", form="4", date="2026-12-14"):
    p = holdings.PROFILES[person]
    return f"""<ownershipDocument><documentType>{form}</documentType>
        <periodOfReport>{date}</periodOfReport>
        <issuer><issuerCik>{p.issuer:010d}</issuerCik><issuerTradingSymbol>{p.symbol}</issuerTradingSymbol></issuer>
        <reportingOwner><reportingOwnerId><rptOwnerCik>{p.owner:010d}</rptOwnerCik></reportingOwnerId></reportingOwner>
        <nonDerivativeTable>{common}</nonDerivativeTable><derivativeTable>{derivative}</derivativeTable>
        </ownershipDocument>"""


def feed(person=None, documents=()):
    def get(url):
        for key, p in holdings.PROFILES.items():
            if url == f"https://data.sec.gov/submissions/CIK{p.owner:010d}.json":
                data = {"accessionNumber": [holdings.REVIEWED[key]], "filingDate": ["2026-12-01"],
                        "form": ["4"], "primaryDocument": ["xslF345X06/ownership.xml"]}
                if key == person:
                    for i, (form, _) in enumerate(documents):
                        data["accessionNumber"].insert(0, f"0000000001-26-{i:06d}")
                        data["form"].insert(0, form)
                        data["primaryDocument"].insert(0, "xslF345X06/ownership.xml")
                        data["filingDate"].insert(0, "2026-12-16")
                return json.dumps({"cik": str(p.owner), "filings": {"recent": data}}).encode()
        for i, (_, xml) in enumerate(documents):
            cik = holdings.PROFILES[person].owner
            if url == f"https://www.sec.gov/Archives/edgar/data/{cik}/000000000126{i:06d}/ownership.xml":
                return xml.encode()
        raise AssertionError("Unexpected SEC request: " + url)
    return get


class RefreshTests(unittest.TestCase):
    def test_registry(self):
        results = holdings.refresh(feed())
        self.assertEqual({k: v["shares"] for k, v in results.items()}, {
            "zuckerberg": {"META": 341_117_213}, "bezos": {"AMZN": 878_551_932},
            "page": {"GOOGL": 389_051_160, "GOOG": 390_272_280}, "brin": {"GOOGL": 357_900_627, "GOOG": 359_101_692},
            "dell": {"DELL": 262_992_354}, "ballmer": {"MSFT": 319_000_000},
            "ellison": {"ORCL": 1_158_375_174}, "huang": {"NVDA": 811_175_412},
        })
        self.assertEqual(results["ballmer"]["source"], "Estimate")

    def test_full_disposal_is_distinct_from_omitted_positions(self):
        xml = report("bezos", row(0))
        result = holdings.refresh(feed("bezos", [("4", xml)]))
        self.assertEqual(result["bezos"]["shares"], {"AMZN": 0})

    def test_new_balances(self):
        cases = [
            ("bezos", row(10) + row(7), "", 7),
            ("huang", row(0, owner="By Limited Liability Company 1"), "", 804_542_745),
            ("zuckerberg", row(99, "Class A Common Stock", "By Chan Zuckerberg Biohub, Inc."),
             row(0, "Class B Common Stock", "CZ Management, LLC", underlying="Class A Common Stock"), 341_117_113),
            ("brin", row(100, "Class A Common Stock") + row(5000, "Class C Capital Stock"),
             row(1000, "Class B Common Stock", underlying="Class A Common Stock"), 1_100),
            ("page", "", row(123, "Class B Common Stock", underlying="Class A Common Stock"), 123),
            ("dell", row(200, "Class C Common Stock"), "", 246_834_281),
            ("ellison", row(1_000_000_000), "", 1_000_142_821),
            ("ballmer", row(222_222_222), "", 222_222_222),
        ]
        for person, common, derivative, count in cases:
            with self.subTest(person=person):
                data = feed(person, [("4", report(person, common, derivative))])
                result = holdings.refresh(data)[person]
                self.assertEqual(result["asOf"][holdings.PROFILES[person].symbol], "2026-12-14")
                expected = {holdings.PROFILES[person].symbol: count}
                if person == "brin":
                    expected["GOOG"] = 5000
                elif person == "page":
                    expected["GOOG"] = 390_272_280
                self.assertEqual(result["shares"], expected)
                self.assertEqual(holdings.refresh(data)[person], result)

    def test_alphabet_independent_dates_and_class_c_exclusions(self):
        page = holdings.refresh(feed())["page"]
        self.assertEqual(page["asOf"], {"GOOGL": "2026-04-06", "GOOG": "2022-04-19"})
        self.assertEqual(page["source"], "Estimate")
        xml = report("brin", row(80, "Class C Capital Stock") +
                     row(123, "Class C Capital Stock", "SMB Pacific 2021 Charitable Remainder Unitrust II"))
        updated = holdings.refresh(feed("brin", [("4", xml)]))["brin"]
        self.assertEqual(updated["shares"], {"GOOGL": 357_900_627, "GOOG": 80})
        self.assertEqual(updated["asOf"], {"GOOGL": "2026-11-30", "GOOG": "2026-12-14"})
        xml = report("page", row(0, "Class A Common Stock"))
        updated = holdings.refresh(feed("page", [("4", xml)]))["page"]
        self.assertEqual(updated["asOf"]["GOOG"], "2022-04-19")
        self.assertEqual(updated["shares"]["GOOG"], 390_272_280)
        self.assertEqual(holdings.refresh(feed())["ellison"]["optionShares"], {"ORCL": 142_821})

    def test_ignores_unrelated_issuer(self):
        other = report("dell", row(50)).replace("0001571996", "0001105497").replace("DELL", "OTHER")
        self.assertEqual(holdings.refresh(feed("dell", [("4", other)])), holdings.refresh(feed()))

    def test_form3_must_cover_every_personal_position(self):
        # Bezos has one included account. Dell requires both Class A and C.
        complete = report("bezos", row(10, date=None), form="3")
        self.assertEqual(holdings.refresh(feed("bezos", [("3", complete)]))["bezos"]["shares"], {"AMZN": 10})
        incomplete = report("dell", row(10, "Class C Common Stock", date=None), form="3")
        with self.assertRaisesRegex(ValueError, "differs from known ownership structure"):
            holdings.refresh(feed("dell", [("3", incomplete)]))

    def test_rejects_ambiguous_or_partial_history(self):
        good = report("bezos", row(10))
        for bad in [
            report("bezos", row(10) + row(5, owner="By new trust")),
            report("bezos", row(10) + row(3, title="Preferred Stock")),
            report("bezos", row(10, date=None) + row(7, date=None)),
            report("bezos", row(1.5)), report("bezos", row(-1)),
            report("bezos", row(7), form="4/A"),
            good.replace("0001043298", "0001295032"),
            good.replace("0001018724", "0001105497"),
            good.replace("AMZN", "META"), good.replace("2026-12-14", "2026-10-10"),
            good.replace("2026-12-14", "2026-12-20"), report("bezos"),
        ]:
            with self.subTest(xml=bad), self.assertRaises(ValueError):
                form = bad.split("<documentType>")[1].split("<")[0]
                holdings.refresh(feed("bezos", [(form, bad)]))
        with self.assertRaises(ValueError):
            holdings.refresh(feed("bezos", [("4", good), ("4", report("bezos", row(20)))]))

    def test_errors_are_local_and_never_restore_defaults(self):
        def broken(url):
            if "1043298" in url:
                raise OSError("SEC unavailable")
            return feed()(url).replace(holdings.REVIEWED["brin"].encode(), b"wrong")
        with self.assertRaises(OSError):
            holdings.refresh(broken)
        errors = {}
        results = holdings.refresh(broken, errors.__setitem__)
        self.assertEqual(set(errors), {"bezos", "brin"})
        self.assertIsInstance(errors["bezos"], OSError)
        self.assertEqual(set(results), set(holdings.PROFILES) - set(errors))

    def test_excluded_accounts_never_change_personal_counts(self):
        for person, common, derivative in [
            ("dell", row(77, "Class C Common Stock", "By Michael &amp; Susan Dell Foundation"), ""),
            ("brin", "", row(22, "Class B Common Stock", "SMB Pacific 2021 Charitable Remainder Unitrust I",
                            underlying="Class A Common Stock")),
        ]:
            xml = report(person, common, derivative)
            self.assertEqual(holdings.refresh(feed(person, [("4", xml)])), holdings.refresh(feed()))

    def test_bezos_disclaimer_must_be_linked_to_the_indirect_row(self):
        trust = row(444, owner="See Footnote").replace("</natureOfOwnership>", '<footnoteId id="F2"/></natureOfOwnership>')
        note = '<footnotes><footnote id="F2">The reporting person disclaims beneficial ownership of the shares.</footnote></footnotes>'
        xml = report("bezos", row(100) + trust).replace("</ownershipDocument>", note + "</ownershipDocument>")
        self.assertEqual(holdings.refresh(feed("bezos", [("4", xml)]))["bezos"]["shares"], {"AMZN": 100})
        for invalid in [xml.replace('id="F2"', 'id="F1"', 1), xml.replace("disclaims", "claims")]:
            with self.assertRaises(ValueError):
                holdings.refresh(feed("bezos", [("4", invalid)]))

    def test_new_performance_awards_or_disclaimers_require_review(self):
        common = row(999)
        for xml in [
            report("ballmer", common.replace("</securityTitle>",
                "</securityTitle><transactionCoding><transactionCode>A</transactionCode></transactionCoding>")),
            report("ballmer", common).replace("</ownershipDocument>",
                "<remarks>Includes unearned performance shares.</remarks></ownershipDocument>"),
            report("ballmer", common.replace("</securityTitle>", '<footnoteId id="F1"/></securityTitle>')).replace(
                "</ownershipDocument>", '<footnotes><footnote id="F1">The reporting person disclaims beneficial ownership.</footnote></footnotes></ownershipDocument>'),
        ]:
            with self.assertRaisesRegex(ValueError, "personal exposure"):
                holdings.refresh(feed("ballmer", [("4", xml)]))

    def test_schedule(self):
        xml = """<edgarSubmission xmlns="http://www.sec.gov/edgar/schedule13g">
          <headerData><submissionType>SCHEDULE 13G/A</submissionType>
          <filerInfo><filer><filerCredentials><cik>0000908724</cik></filerCredentials></filer></filerInfo></headerData>
          <formData><coverPageHeader><eventDateRequiresFilingThisStatement>12/14/2026</eventDateRequiresFilingThisStatement>
          <issuerInfo><issuerCik>0001571996</issuerCik><issuerCusip>24703L202</issuerCusip></issuerInfo></coverPageHeader>
          <coverPageHeaderReportingPersonDetails><reportingPersonName>Michael S. Dell</reportingPersonName>
          <reportingPersonBeneficiallyOwnedAggregateNumberOfShares>10000</reportingPersonBeneficiallyOwnedAggregateNumberOfShares>
          </coverPageHeaderReportingPersonDetails>
          <items><item4><amountBeneficiallyOwned>10,000 Amount beneficially owned includes (a) 6,000 shares of Class A Common Stock and (b) 3,000 shares of Class C Common Stock held of record by the reporting person plus (c) 1,000 shares of Class C Common Stock held by the Michael &amp; Susan Dell Foundation.</amountBeneficiallyOwned></item4></items>
          </formData></edgarSubmission>"""
        def fetch(content):
            return holdings.refresh(feed("dell", [("SCHEDULE 13G/A", content)]))["dell"]
        self.assertEqual(fetch(xml)["shares"], {"DELL": 9_000})
        different = xml.replace("3,000", "2,500").replace("1,000", "1,500")
        self.assertEqual(fetch(different)["shares"], {"DELL": 8_500})
        no_charity = xml.split(" plus (c)")[0] + ".</amountBeneficiallyOwned>" + xml.split("</amountBeneficiallyOwned>")[1]
        self.assertEqual(fetch(no_charity.replace("3,000", "4,000"))["shares"], {"DELL": 10_000})
        bare = xml.split(" Amount beneficially")[0] + "</amountBeneficiallyOwned>" + xml.split("</amountBeneficiallyOwned>")[1]
        for bad in [bare, xml.replace("1,000", "400"), xml.replace("10000", "9000"), xml.replace("0000908724", "0000902015"),
                    xml.replace("Michael S. Dell", "Someone else")]:
            with self.assertRaises(ValueError):
                fetch(bad)


if __name__ == "__main__":
    unittest.main()
