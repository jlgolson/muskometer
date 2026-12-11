import Foundation

enum StockPriceServiceError: LocalizedError {
    case invalidResponse
    case missingSymbol(String)
    case networkError(underlying: Error)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Received an invalid response from Yahoo Finance."
        case .missingSymbol(let symbol):
            return "No quote data found for \(symbol)."
        case .networkError(let underlying):
            return underlying.localizedDescription
        }
    }
}

protocol StockPriceServiceProtocol: Sendable {
    func fetchQuotes(for symbols: [String]) async throws -> [StockQuote]
    /// Day chart closes (e.g. 5m bars) keyed by symbol for sparkline hydration.
    func fetchIntradaySeries(for symbols: [String]) async throws -> [String: IntradayPriceSeries]
}

extension StockPriceServiceProtocol {
    /// Default: no intraday history (tests / stubs).
    func fetchIntradaySeries(for symbols: [String]) async throws -> [String: IntradayPriceSeries] {
        [:]
    }
}