import Foundation

/// Pure resolver for holdings share-count text fields (Settings → Holdings).
///
/// On apply, empty fields restore the stored count (no error) so the UI never
/// shows a blank field while math still uses the previous holdings value.
/// Invalid non-empty input also restores the stored count and surfaces an error.
enum ShareCountTextInput {
    enum Resolution: Equatable {
        /// Parsed positive whole number — apply and show canonical text.
        case accepted(Int64)
        /// Empty or invalid — keep stored count; restore field text; optional error.
        case restore(storedCount: Int64, errorMessage: String?)
    }

    static let invalidInputMessage = "Enter a positive whole number like 1000 or 1,000."

    static func resolve(rawText: String, storedCount: Int64) -> Resolution {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            return .restore(storedCount: storedCount, errorMessage: nil)
        }

        // Accept ungrouped digits and the same US grouping used for display.
        // A misplaced comma must not silently turn a decimal like 1,5 into 15.
        if text.wholeMatch(of: #/[0-9]+|[0-9]{1,3}(,[0-9]{3})+/#) != nil,
           let count = Int64(text.replacingOccurrences(of: ",", with: "")), count > 0 {
            return .accepted(count)
        }

        return .restore(storedCount: storedCount, errorMessage: invalidInputMessage)
    }
}
