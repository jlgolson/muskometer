import Foundation

struct TrackedHoldingSpec: Identifiable, Sendable, Equatable {
    let id: String
    let symbol: String
    let displayName: String
    let defaultShareCount: Int64

    /// Options are included in the total share equivalents. Their disclosed
    /// strike is local. Only the remaining units can change via the feed.
    var defaultOptionCount: Int64 {
        switch symbol {
        case "SPCX": 350_000_000
        case "ORCL": 142_821
        default: 0
        }
    }

    static func exercisePrice(for symbol: String) -> Double {
        switch symbol {
        case "SPCX": 8.3998
        case "ORCL": 280.07
        default: 0
        }
    }

    /// Issuer (company) CIK for companyfacts outstanding sync — not the person Form 4 CIK.
    let issuerCIKPadded: String?
}

struct TrackedPersonProfile: Identifiable, Sendable, Equatable {
    let id: String
    let displayName: String
    let possessiveName: String
    let tagline: String
    let secCIKPadded: String
    var secCIKNumeric: String { String(secCIKPadded.drop(while: { $0 == "0" })) }
    let holdingSpecs: [TrackedHoldingSpec]

    var expectedSymbols: Set<String> {
        Set(holdingSpecs.map(\.symbol))
    }

    /// Tesla↔SpaceX market-cap parity is Elon-only chrome.
    var supportsMergerMarketCapParity: Bool {
        expectedSymbols.isSuperset(of: ["TSLA", "SPCX"])
    }

    static let registry: [TrackedPersonProfile] = [
        .musk,
        .zuckerberg,
        .bezos,
        .page,
        .brin,
        .dell,
        .ballmer,
        .ellison,
        .huang
    ]

    static let musk = TrackedPersonProfile(
        id: "musk",
        displayName: "Elon Musk",
        possessiveName: "Elon's",
        tagline: "What's Elon up to today?",
        secCIKPadded: "0001494730",
        holdingSpecs: [
            TrackedHoldingSpec(
                id: "tsla",
                symbol: "TSLA",
                displayName: "Tesla",
                defaultShareCount: TSLAHoldings.defaultShareCount,
                issuerCIKPadded: "0001318605"
            ),
            TrackedHoldingSpec(
                id: "spcx",
                symbol: "SPCX",
                displayName: "SpaceX",
                defaultShareCount: SPCXHoldings.defaultShareCount,
                issuerCIKPadded: "0001181412"
            )
        ]
    )

    static let zuckerberg = TrackedPersonProfile(
        id: "zuckerberg",
        displayName: "Mark Zuckerberg",
        possessiveName: "Mark's",
        tagline: "What's Mark up to today?",
        secCIKPadded: "0001548760",
        holdingSpecs: [
            TrackedHoldingSpec(
                id: "meta",
                symbol: "META",
                displayName: "Meta",
                // Form 4 0000950103-26-017123 (period 2026-11-04): Class A+B buckets
                // with pecuniary interest (excludes Biohub Class A with no pecuniary interest).
                defaultShareCount: 341_117_213,
                issuerCIKPadded: "0001326801"
            )
        ]
    )

    static let bezos = TrackedPersonProfile(
        id: "bezos",
        displayName: "Jeff Bezos",
        possessiveName: "Jeff's",
        tagline: "What's Jeff up to today?",
        secCIKPadded: "0001043298",
        holdingSpecs: [
            TrackedHoldingSpec(
                id: "amzn",
                symbol: "AMZN",
                displayName: "Amazon",
                // Form 4 0001018724-26-000044 (filed 2026-11-16): direct 878,551,932
                // excluding 5,087,266 trust shares for which Bezos disclaims ownership.
                defaultShareCount: 878_551_932,
                issuerCIKPadded: "0001018724"
            )
        ]
    )

    static let page = TrackedPersonProfile(
        id: "page",
        displayName: "Larry Page",
        possessiveName: "Page's",
        tagline: "What's Page up to today?",
        secCIKPadded: "0001295231",
        holdingSpecs: [
            TrackedHoldingSpec(
                id: "googl-page",
                symbol: "GOOGL",
                displayName: "Alphabet A/B",
                // Alphabet DEF 14A as of 2026-04-06: 389,051,160 Class B (1:1 with GOOGL).
                defaultShareCount: 389_051_160,
                issuerCIKPadded: "0001652044"
            ),
            TrackedHoldingSpec(
                id: "goog-page",
                symbol: "GOOG",
                displayName: "Alphabet C",
                // April 19, 2022 Form 4 residual 19,513,614 × July 2022 split of 20:1.
                defaultShareCount: 390_272_280,
                issuerCIKPadded: "0001652044"
            )
        ]
    )

    static let brin = TrackedPersonProfile(
        id: "brin",
        displayName: "Sergey Brin",
        possessiveName: "Sergey's",
        tagline: "What's Sergey up to today?",
        secCIKPadded: "0001295032",
        holdingSpecs: [
            TrackedHoldingSpec(
                id: "googl-brin",
                symbol: "GOOGL",
                displayName: "Alphabet A/B",
                // Form 4 0001193125-26-485643 (period 2026-11-30): Class A 37,469
                // + 357,863,158 directly held Class B. Exclude charitable remainder
                // trust principal and separately quoted Class C (GOOG).
                defaultShareCount: 357_900_627,
                issuerCIKPadded: "0001652044"
            ),
            TrackedHoldingSpec(
                id: "goog-brin",
                symbol: "GOOG",
                displayName: "Alphabet C",
                // Nov 30, 2026 Form 4 direct Class C balance, excluding both unitrusts.
                defaultShareCount: 359_101_692,
                issuerCIKPadded: "0001652044"
            )
        ]
    )

    static let dell = TrackedPersonProfile(
        id: "dell",
        displayName: "Michael Dell",
        possessiveName: "Michael's",
        tagline: "What's Michael up to today?",
        secCIKPadded: "0000908724",
        holdingSpecs: [
            TrackedHoldingSpec(
                id: "dell",
                symbol: "DELL",
                displayName: "Dell",
                // Schedule 13G/A 0001123292-26-000125 (as of 2025-12-31): Class A
                // 246,834,081 + personal Class C 16,158,273. Exclude the foundation.
                // (Class A converts 1:1 into Class C / DELL).
                defaultShareCount: 262_992_354,
                issuerCIKPadded: "0001571996"
            )
        ]
    )

    static let ballmer = TrackedPersonProfile(
        id: "ballmer",
        displayName: "Steve Ballmer",
        possessiveName: "Steve's",
        tagline: "What's Steve up to today?",
        secCIKPadded: "0000902015",
        holdingSpecs: [
            TrackedHoldingSpec(
                id: "msft",
                symbol: "MSFT",
                displayName: "Microsoft",
                // Last MSFT Form 4 (2014-08-19): 333,254,734. Best-effort seed subtracts
                // ~14M Clippers-financing sales commonly cited after that filing.
                defaultShareCount: 319_000_000,
                issuerCIKPadded: "0000789019"
            )
        ]
    )

    static let ellison = TrackedPersonProfile(
        id: "ellison",
        displayName: "Larry Ellison",
        possessiveName: "Ellison's",
        tagline: "What's Ellison up to today?",
        secCIKPadded: "0000901999",
        holdingSpecs: [
            TrackedHoldingSpec(
                id: "orcl",
                symbol: "ORCL",
                displayName: "Oracle",
                // Oracle DEF 14A as of 2026-09-21: 1,158,375,174 beneficial
                // (includes 142,821 options exercisable within 60 days).
                defaultShareCount: 1_158_375_174,
                issuerCIKPadded: "0001341439"
            )
        ]
    )

    static let huang = TrackedPersonProfile(
        id: "huang",
        displayName: "Jensen Huang",
        possessiveName: "Jensen's",
        tagline: "What's Jensen up to today?",
        secCIKPadded: "0001197649",
        holdingSpecs: [
            TrackedHoldingSpec(
                id: "nvda",
                symbol: "NVDA",
                displayName: "NVIDIA",
                // Form 3 correction as of 2026-11-22: direct 69,754,918 + trusts/LLCs
                // 741,420,494 = 811,175,412.
                defaultShareCount: 811_175_412,
                issuerCIKPadded: "0001045810"
            )
        ]
    )

    // Used only on upgrade. Key by person because Page and Brin share GOOGL.
    var priorInclusiveShares: Int64? {
        switch id {
        case "bezos": 883_639_198
        case "brin": 358_246_027
        case "dell": 265_674_689
        default: nil
        }
    }

    static func profile(for id: String) -> TrackedPersonProfile {
        registry.first { $0.id == id } ?? .musk
    }
}
