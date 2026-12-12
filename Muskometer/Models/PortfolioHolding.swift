import Foundation

struct PortfolioHolding: Identifiable, Equatable, Sendable {
    let id: String
    let symbol: String
    let displayName: String
    let shareCount: Int64
    var optionCount: Int64 = 0
}

/// Intrinsic value of exercisable calls plus ordinary shares. Totals include
/// the underlying units once. No time premium or hypothetical taxes.
struct HoldingValuation {
    let symbol: String
    let shareCount: Int64
    let optionCount: Int64

    func value(at price: Double) -> Double {
        let strike = TrackedHoldingSpec.exercisePrice(for: symbol)
        return Double(shareCount - optionCount) * price + Double(optionCount) * max(0, price - strike)
    }

    func gain(from close: Double, to price: Double) -> Double {
        let strike = TrackedHoldingSpec.exercisePrice(for: symbol)
        if optionCount == 0 || min(price, close) >= strike {
            return Double(shareCount) * (price - close)
        }
        let optionChange = max(0, price - strike) - max(0, close - strike)
        return Double(shareCount - optionCount) * (price - close) + Double(optionCount) * optionChange
    }
}
