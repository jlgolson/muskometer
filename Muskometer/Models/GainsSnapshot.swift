import Foundation

struct HoldingGain: Identifiable, Equatable, Sendable {
    let id: String
    let symbol: String
    let displayName: String
    let shareCount: Int64
    let quote: StockQuote
    var optionCount: Int64 = 0

    private var valuation: HoldingValuation {
        HoldingValuation(symbol: symbol, shareCount: shareCount, optionCount: optionCount)
    }

    var priorCloseValue: Double { valuation.value(at: quote.previousClose) }

    var percentChange: Double {
        priorCloseValue > 0 ? paperGain / priorCloseValue * 100 : 0
    }

    var paperGain: Double {
        valuation.gain(from: quote.previousClose, to: quote.currentPrice)
    }

    var marketValue: Double {
        valuation.value(at: quote.currentPrice)
    }
}

struct GainsSnapshot: Equatable, Sendable {
    let holdings: [HoldingGain]
    let lastUpdated: Date
    let tradingSession: TradingSession

    var marketIsOpen: Bool {
        tradingSession == .regular
    }

    var isQuotable: Bool {
        tradingSession.isQuotable
    }

    var combinedPaperGain: Double {
        holdings.reduce(0) { $0 + $1.paperGain }
    }

    var combinedMarketValue: Double {
        holdings.reduce(0) { $0 + $1.marketValue }
    }

    var priorCloseValue: Double {
        holdings.reduce(0) { $0 + $1.priorCloseValue }
    }

    var combinedPercentChange: Double {
        percentChange(forGain: combinedPaperGain)
    }

    /// Percent change versus prior-close portfolio value for an arbitrary paper gain
    /// (used when scrubbing the intraday sparkline).
    func percentChange(forGain gain: Double) -> Double {
        guard priorCloseValue > 0 else { return 0 }
        return (gain / priorCloseValue) * 100
    }

    var isPositive: Bool {
        combinedPaperGain >= 0
    }
}