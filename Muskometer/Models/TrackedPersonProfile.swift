import Foundation

enum HoldingParseStrategy: String, Sendable, Codable {
    case directBeneficial
    case spcxAggregate
}

struct TrackedHoldingSpec: Identifiable, Sendable, Equatable {
    let id: String
    let symbol: String
    let displayName: String
    let defaultShareCount: Int64
    let parseStrategy: HoldingParseStrategy
    /// Issuer (company) CIK for companyfacts outstanding sync — not the person Form 4 CIK.
    let issuerCIKPadded: String?
}

struct TrackedPersonProfile: Identifiable, Sendable, Equatable {
    let id: String
    let displayName: String
    let possessiveName: String
    let tagline: String
    let secCIKPadded: String
    let secCIKNumeric: String
    let holdingSpecs: [TrackedHoldingSpec]

    var expectedSymbols: Set<String> {
        Set(holdingSpecs.map(\.symbol))
    }

    /// Tesla↔SpaceX market-cap parity is Elon-only chrome.
    var supportsMergerMarketCapParity: Bool {
        expectedSymbols.isSuperset(of: ["TSLA", "SPCX"])
    }

    /// True when every holding has a verified Form 4 reconstruction anchor.
    var supportsSECForm4Reconstruction: Bool {
        holdingSpecs.allSatisfy { OwnershipAnchor.all[$0.symbol] != nil }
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
        secCIKNumeric: "1494730",
        holdingSpecs: [
            TrackedHoldingSpec(
                id: "tsla",
                symbol: "TSLA",
                displayName: "Tesla",
                defaultShareCount: TSLAHoldings.defaultShareCount,
                parseStrategy: .directBeneficial,
                issuerCIKPadded: "0001318605"
            ),
            TrackedHoldingSpec(
                id: "spcx",
                symbol: "SPCX",
                displayName: "SpaceX",
                defaultShareCount: 5_116_475_230,
                parseStrategy: .spcxAggregate,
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
        secCIKNumeric: "1548760",
        holdingSpecs: [
            TrackedHoldingSpec(
                id: "meta",
                symbol: "META",
                displayName: "Meta",
                // Form 4 0000950103-26-017123 (period 2026-11-04): Class A+B buckets
                // with pecuniary interest (excludes Biohub Class A with no pecuniary interest).
                defaultShareCount: 341_117_213,
                parseStrategy: .directBeneficial,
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
        secCIKNumeric: "1043298",
        holdingSpecs: [
            TrackedHoldingSpec(
                id: "amzn",
                symbol: "AMZN",
                displayName: "Amazon",
                // Form 4 0001018724-26-000044 (filed 2026-11-16): direct 878,551,932
                // + indirect trusts 5,087,266.
                defaultShareCount: 883_639_198,
                parseStrategy: .directBeneficial,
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
        secCIKNumeric: "1295231",
        holdingSpecs: [
            TrackedHoldingSpec(
                id: "googl-page",
                symbol: "GOOGL",
                displayName: "Alphabet",
                // Alphabet DEF 14A as of 2026-04-06: 389,051,160 Class B (1:1 with GOOGL).
                defaultShareCount: 389_051_160,
                parseStrategy: .directBeneficial,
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
        secCIKNumeric: "1295032",
        holdingSpecs: [
            TrackedHoldingSpec(
                id: "googl-brin",
                symbol: "GOOGL",
                displayName: "Alphabet",
                // Form 4 0001193125-26-485643 (period 2026-11-30): Class A 37,469
                // + Class B direct/trust 358,208,558 (GOOGL 1:1). Class C Capital Stock
                // also reported on that Form 4 is omitted here (separate GOOG quote).
                defaultShareCount: 358_246_027,
                parseStrategy: .directBeneficial,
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
        secCIKNumeric: "908724",
        holdingSpecs: [
            TrackedHoldingSpec(
                id: "dell",
                symbol: "DELL",
                displayName: "Dell",
                // Schedule 13G/A 0001123292-26-000125 (as of 2025-12-31): Class A
                // 246,834,081 + Class C 16,158,273 + foundation Class C 2,682,335
                // (Class A converts 1:1 into Class C / DELL).
                defaultShareCount: 265_674_689,
                parseStrategy: .directBeneficial,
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
        secCIKNumeric: "902015",
        holdingSpecs: [
            TrackedHoldingSpec(
                id: "msft",
                symbol: "MSFT",
                displayName: "Microsoft",
                // Last MSFT Form 4 (2014-08-19): 333,254,734. Best-effort seed subtracts
                // ~14M Clippers-financing sales commonly cited after that filing.
                defaultShareCount: 319_000_000,
                parseStrategy: .directBeneficial,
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
        secCIKNumeric: "901999",
        holdingSpecs: [
            TrackedHoldingSpec(
                id: "orcl",
                symbol: "ORCL",
                displayName: "Oracle",
                // Oracle DEF 14A as of 2026-09-21: 1,158,375,174 beneficial
                // (includes 142,821 options exercisable within 60 days).
                defaultShareCount: 1_158_375_174,
                parseStrategy: .directBeneficial,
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
        secCIKNumeric: "1197649",
        holdingSpecs: [
            TrackedHoldingSpec(
                id: "nvda",
                symbol: "NVDA",
                displayName: "NVIDIA",
                // Form 3 correction as of 2026-11-22: direct 69,754,918 + trusts/LLCs
                // 741,420,494 = 811,175,412.
                defaultShareCount: 811_175_412,
                parseStrategy: .directBeneficial,
                issuerCIKPadded: "0001045810"
            )
        ]
    )

    static func profile(for id: String) -> TrackedPersonProfile {
        registry.first { $0.id == id } ?? .musk
    }
}
