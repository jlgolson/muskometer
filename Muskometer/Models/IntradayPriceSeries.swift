import Foundation

/// Intraday close bars for one symbol (Yahoo day chart), used to hydrate the sparkline.
struct IntradayPriceSeries: Sendable, Equatable {
    struct Point: Sendable, Equatable {
        let timestamp: Date
        let price: Double
    }

    let symbol: String
    let previousClose: Double
    let points: [Point]
}
