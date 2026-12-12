import AppKit
import SwiftUI

/// Sources for the bundled estimates. Never present a synced or manually
/// entered balance as a figure from the original filing.
struct CalculationNote: Identifiable {
    struct Source: Identifiable {
        let title: String
        let url: URL
        var id: URL { url }

        init(_ title: String, _ path: String) {
            self.title = title
            self.url = URL(string: path.hasPrefix("https://") ? path : "https://www.sec.gov/Archives/edgar/data/" + path)!
        }
    }

    let symbol: String
    let explanation: String
    let sources: [Source]
    var id: String { symbol }

    static let byPerson: [String: [CalculationNote]] = [
        "musk": [
            CalculationNote(symbol: "TSLA",
                explanation: "413,152,109 trust shares plus 710,172,677 direct shares, less 423,743,904 unearned performance shares. The exercised 2018 award met its performance conditions.",
                sources: [
                    Source("Tesla Form 4 · June 17, 2026", "1318605/000110465926075213/xslF345X06/tm2618092-2_4seq1.xml"),
                    Source("Tesla proxy · Ownership, footnote 2", "1318605/000110465926116700/tm267596-1_def14a.htm")
                ]),
            CalculationNote(symbol: "SPCX",
                explanation: "849,494,440 Class A and 3,916,980,790 Class B shares, plus 350,000,000 vested options at $8.3998. We exclude 1,302,072,285 unearned performance shares.",
                sources: [
                    Source("SpaceX Form 4 · June 17, 2026", "1181412/000162828026044069/xslF345X06/wk-form4_1781740812.xml"),
                    Source("SpaceX Schedule 13G · Item 4", "1181412/000110465926095936/xslSCHEDULE_13G_X02/primary_doc.xml"),
                    Source("SpaceX option strike · Original XML", "1494730/000162828026044069/wk-form4_1781740812.xml")
                ]),
        ],
        "zuckerberg": [
            CalculationNote(symbol: "META",
                explanation: "Twelve Class B accounts convert one for one into Class A. We exclude the Biohub’s 1,220,703 shares because Zuckerberg reports no financial interest in them.",
                sources: [
                    Source("Meta Form 4 · November 4, 2026", "1326801/000095010326017123/xslF345X06/ownership.xml")
                ]),
        ],
        "bezos": [
            CalculationNote(symbol: "AMZN",
                explanation: "The direct balance follows the November gifts. Bezos disclaims beneficial ownership of 5,087,266 additional shares held through trusts and their LLC.",
                sources: [
                    Source("Amazon Form 4 · November 13, 2026, footnote 2", "1018724/000101872426000044/xslF345X06/wk-form4_1794864240.xml")
                ]),
        ],
        "page": [
            CalculationNote(symbol: "GOOGL",
                explanation: "Class B shares convert one for one into Class A. We use the Class A quote for the balance in Alphabet’s voting stock table.",
                sources: [
                    Source("Alphabet proxy · April 6, 2026", "1652044/000130817926000342/goog-20260424.htm")
                ]),
            CalculationNote(symbol: "GOOG",
                explanation: "Estimate from April 2022. Page reported 19,513,614 Class C shares before the 20-for-1 split. The newer proxy does not confirm the Class C balance.",
                sources: [
                    Source("Alphabet Form 4 · April 19, 2022", "1652044/000120919122025250/xslF345X03/doc4.xml"),
                    Source("Alphabet Form 10-K · July 2022 stock split", "1652044/000165204423000016/goog-20221231.htm")
                ]),
        ],
        "brin": [
            CalculationNote(symbol: "GOOGL",
                explanation: "37,469 Class A and 357,863,158 direct Class B shares. We exclude the principal of two charitable remainder trusts.",
                sources: [
                    Source("Alphabet Form 4 · November 30, 2026", "1295032/000119312526485643/xslF345X06/ownership.xml")
                ]),
            CalculationNote(symbol: "GOOG",
                explanation: "We price direct Class C shares separately. The two trusts’ 345,400 Class C shares are excluded from this balance. Both classes appear in the Form 4 above.",
                sources: []),
        ],
        "dell": [
            CalculationNote(symbol: "DELL",
                explanation: "246,834,081 Class A and 16,158,273 personal Class C shares. We exclude 2,682,335 shares held by the Michael & Susan Dell Foundation.",
                sources: [
                    Source("Dell Schedule 13G/A · Item 4", "1571996/000112329226000125/xslSCHEDULE_13G_X02/primary_doc.xml"),
                    Source("Dell proxy · April 27, 2026, footnote 2", "1571996/000119312526226734/d132444ddef14a.htm")
                ]),
        ],
        "ballmer": [
            CalculationNote(symbol: "MSFT",
                explanation: "Estimate only. Ballmer reported 333,254,734 shares in August 2014. Bloomberg estimates he sold about 14 million to help buy the Clippers. We round the result to 319 million.",
                sources: [
                    Source("Microsoft Form 4 · August 19, 2014", "902015/000159180714000002/xslF345X03/edgar.xml"),
                    Source("Bloomberg’s estimate", "https://www.bloomberg.com/billionaires/profiles/steven-a-ballmer/")
                ]),
        ],
        "ellison": [
            CalculationNote(symbol: "ORCL",
                explanation: "1,158,232,353 shares plus 142,821 options at $280.07. The proxy includes options exercisable within 60 days. We exclude 223,099 restricted units that first vest in October 2027.",
                sources: [
                    Source("Oracle proxy · September 21, 2026, footnote 2", "1341439/000119312526402816/orcl-20260925.htm"),
                    Source("Oracle Form 4 · October 15, 2026", "1341439/000134143926000103/xslF345X06/form4.xml")
                ]),
        ],
        "huang": [
            CalculationNote(symbol: "NVDA",
                explanation: "69,754,918 direct shares plus 741,420,494 held through family trusts and LLCs. The December correction identifies the owners of four LLCs. We exclude the separate Huang Foundation.",
                sources: [
                    Source("NVIDIA Form 3 · December 2, 2026", "1197649/000119764926000015/xslF345X06/wk-form3_1796262602.xml"),
                    Source("NVIDIA proxy · Foundation disclosure", "1045810/000104581026000036/nvda-20260512.htm")
                ]),
        ],
    ]
}

struct CalculationAboutSection: View {
    let settings: AppSettings
    @Binding var personID: String

    private var profile: TrackedPersonProfile { .profile(for: personID) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                if let icon = NSApplication.shared.applicationIconImage {
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: 46, height: 46)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("About Muskometer")
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)
                    Text("\(AppVersion.displayString) · © 2026 Jordan Golson")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Link("muskometer.org", destination: AppURLs.website)
                    Link("info@muskometer.org", destination: AppURLs.contact)
                }
                .font(.callout)
            }

            Divider()
            Text("How we calculate this")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text("Today’s gain is the change in the value of the same holdings since the previous close. We use Yahoo Finance prices for each ticker and divide the combined gain by the previous closing value for the percentage.")
                .fixedSize(horizontal: false, vertical: true)

            Picker("Person", selection: $personID) {
                ForEach(TrackedPersonProfile.registry) { person in
                    Text(person.displayName).tag(person.id)
                }
            }
            .pickerStyle(.menu)
            .accessibilityHint("Changes the explanation only.")
            .frame(maxWidth: 300, alignment: .leading)

            if settings.usesManualHoldings(for: personID) {
                Label("You’re using manual counts. The filings below explain the original estimates.", systemImage: "pencil")
                    .font(.callout)
            }

            ForEach(CalculationNote.byPerson[personID] ?? []) { note in
                if let spec = profile.holdingSpecs.first(where: { $0.symbol == note.symbol }) {
                    holding(spec, note: note)
                }
            }

            if profile.holdingSpecs.contains(where: { $0.defaultOptionCount > 0 }) {
                Text("At each price, a vested option contributes the amount above its exercise price, or zero if the stock is below it. The count includes the options once. We exclude time value and unearned awards.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let url = URL(string: "https://www.sec.gov/edgar/browse/?CIK=\(profile.secCIKPadded)&owner=only") {
                Link("Browse \(profile.displayName)’s SEC filings", destination: url)
            }
            Text("The linked filings explain the starting estimates. New disclosures can change the counts. These estimates cover selected holdings only.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
    }

    private func holding(_ spec: TrackedHoldingSpec, note: CalculationNote) -> some View {
        let current = settings.shareCount(for: spec.symbol, personID: personID)
        let options = settings.optionCount(for: spec.symbol, personID: personID)
        let changed = current != spec.defaultShareCount || options != spec.defaultOptionCount
        return VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("\(spec.displayName) · \(spec.symbol)")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text(current.formatted())
                    .font(.headline.monospacedDigit())
                    .accessibilityLabel("\(current.formatted()) \(options > 0 ? "share equivalents" : "shares")")
            }
            if options > 0 {
                Text("\((current - options).formatted()) shares + \(options.formatted()) vested options")
                    .font(.callout.monospacedDigit())
            }
            if changed {
                Text("Starting estimate of \(spec.defaultShareCount.formatted())")
                    .font(.callout.weight(.medium))
            }
            Text(note.explanation)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            ForEach(note.sources) { source in
                Link(destination: source.url) {
                    Label(source.title, systemImage: "arrow.up.right.square")
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .muskometerGlassCard(cornerRadius: MuskometerGlass.compactCornerRadius)
    }
}

/// Reuse the same content in the standard macOS About window and the
/// menu bar popover. Browsing another person's sources is local to the view.
struct AboutView: View {
    let settings: AppSettings
    @State private var personID: String

    init(settings: AppSettings) {
        self.settings = settings
        _personID = State(initialValue: settings.selectedPersonID)
    }

    var body: some View {
        ScrollView {
            CalculationAboutSection(settings: settings, personID: $personID)
                .padding(8)
        }
        .frame(width: 560, height: 530)
    }
}

struct OpenAboutWindowButton: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("About Muskometer") {
            NSApp.activate(ignoringOtherApps: true)
            openWindow(id: "about")
        }
    }
}
