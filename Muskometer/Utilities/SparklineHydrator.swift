import Foundation

/// Builds combined paper-gain sparkline samples from per-symbol intraday closes.
enum SparklineHydrator {
    /// `paperGain_t = Σ shareCount_i × (price_i,t − previousClose_i)`.
    /// Timestamps are unioned with forward-filled prices so multi-ticker people (Elon) stay aligned.
    static func combinedSamples(
        holdings: [(symbol: String, shareCount: Int64)],
        seriesBySymbol: [String: IntradayPriceSeries]
    ) -> [GainSample] {
        guard !holdings.isEmpty else { return [] }
        guard holdings.allSatisfy({
            guard let series = seriesBySymbol[$0.symbol] else { return false }
            return series.previousClose > 0 && !series.points.isEmpty
        }) else {
            return []
        }

        var allTimes = Set<Date>()
        for holding in holdings {
            for point in seriesBySymbol[holding.symbol]!.points {
                allTimes.insert(point.timestamp)
            }
        }

        var lastPrice: [String: Double] = [:]
        var nextIndex: [String: Int] = Dictionary(
            uniqueKeysWithValues: holdings.map { ($0.symbol, 0) }
        )
        var samples: [GainSample] = []
        samples.reserveCapacity(allTimes.count)

        for timestamp in allTimes.sorted() {
            for holding in holdings {
                let series = seriesBySymbol[holding.symbol]!
                var index = nextIndex[holding.symbol]!
                let points = series.points
                while index < points.count, points[index].timestamp <= timestamp {
                    lastPrice[holding.symbol] = points[index].price
                    index += 1
                }
                nextIndex[holding.symbol] = index
            }

            guard holdings.allSatisfy({ lastPrice[$0.symbol] != nil }) else { continue }

            var combined = 0.0
            for holding in holdings {
                let previousClose = seriesBySymbol[holding.symbol]!.previousClose
                combined += Double(holding.shareCount) * (lastPrice[holding.symbol]! - previousClose)
            }
            samples.append(GainSample(timestamp: timestamp, combinedPaperGain: combined))
        }

        return samples
    }
}
