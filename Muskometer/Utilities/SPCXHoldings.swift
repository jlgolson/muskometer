import Foundation

/// Default SPCX share count and migration for prior app versions.
enum SPCXHoldings {
    /// June 17 Form 4 tables + vested 350M options; no remarks performance shares.
    static let defaultShareCount: Int64 = 5_116_475_230

    private static let legacyScaledDefault: Int64 = 60_685_475
    private static let legacySingleRowParse: Int64 = 842_091_670
    private static let legacyMisparseLastRow: Int64 = 7_402_770
    /// Last-row-wins tables + performance shares, no vested options.
    private static let legacyPartialAggregateDefault: Int64 = 6_068_547_515
    /// Prior bundled default (tables + performance shares, no vested options).
    private static let legacyBundledWithPerformanceRSUs: Int64 = 6_068_734_060

    static func migrateStoredShareCount(_ stored: Int64) -> Int64 {
        switch stored {
        case legacyScaledDefault,
             legacySingleRowParse,
             legacyMisparseLastRow,
             legacyPartialAggregateDefault,
             legacyBundledWithPerformanceRSUs:
            return defaultShareCount
        default:
            return stored
        }
    }
}

/// Tesla reports the unearned 2025 award inside the direct Form 4 balance.
enum TSLAHoldings {
    /// Form 4 0001104659-26-075213, footnote F2. The earlier exercised option
    /// shares in F1 met their performance conditions and remain in the total.
    static let unearnedPerformanceShares: Int64 = 423_743_904
    static let defaultShareCount: Int64 = 710_172_677 - unearnedPerformanceShares + 413_152_109

    /// Prior Form 4 default included all twelve unearned tranches.
    private static let legacyGrossDefault: Int64 = 1_123_324_786
    /// Prior Form 4 last-direct-only seed (excluded trust).
    private static let legacyDirectOnlyDefault: Int64 = 710_172_677

    static func migrateStoredShareCount(_ stored: Int64) -> Int64 {
        switch stored {
        case legacyGrossDefault, legacyDirectOnlyDefault:
            return defaultShareCount
        default:
            return stored
        }
    }
}
