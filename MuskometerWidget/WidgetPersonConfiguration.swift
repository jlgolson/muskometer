import AppIntents
import WidgetKit

/// People available in Edit Widget. Independent of the menu bar’s current selection.
enum WidgetPersonOption: String, AppEnum, CaseIterable, Sendable {
    case musk
    case zuckerberg
    case bezos
    case page
    case brin
    case dell
    case ballmer
    case ellison
    case huang

    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "Person")
    }

    static var caseDisplayRepresentations: [WidgetPersonOption: DisplayRepresentation] {
        [
            .musk: DisplayRepresentation(title: "Elon Musk"),
            .zuckerberg: DisplayRepresentation(title: "Mark Zuckerberg"),
            .bezos: DisplayRepresentation(title: "Jeff Bezos"),
            .page: DisplayRepresentation(title: "Larry Page"),
            .brin: DisplayRepresentation(title: "Sergey Brin"),
            .dell: DisplayRepresentation(title: "Michael Dell"),
            .ballmer: DisplayRepresentation(title: "Steve Ballmer"),
            .ellison: DisplayRepresentation(title: "Larry Ellison"),
            .huang: DisplayRepresentation(title: "Jensen Huang")
        ]
    }

    var personID: String { rawValue }

    var displayName: String {
        switch self {
        case .musk: return "Elon Musk"
        case .zuckerberg: return "Mark Zuckerberg"
        case .bezos: return "Jeff Bezos"
        case .page: return "Larry Page"
        case .brin: return "Sergey Brin"
        case .dell: return "Michael Dell"
        case .ballmer: return "Steve Ballmer"
        case .ellison: return "Larry Ellison"
        case .huang: return "Jensen Huang"
        }
    }

    var possessiveName: String {
        switch self {
        case .musk: return "Elon's"
        case .zuckerberg: return "Mark's"
        case .bezos: return "Jeff's"
        case .page: return "Page's"
        case .brin: return "Sergey's"
        case .dell: return "Michael's"
        case .ballmer: return "Steve's"
        case .ellison: return "Ellison's"
        case .huang: return "Jensen's"
        }
    }

    var tagline: String {
        switch self {
        case .musk: return "What's Elon up to today?"
        case .zuckerberg: return "What's Mark up to today?"
        case .bezos: return "What's Jeff up to today?"
        case .page: return "What's Page up to today?"
        case .brin: return "What's Sergey up to today?"
        case .dell: return "What's Michael up to today?"
        case .ballmer: return "What's Steve up to today?"
        case .ellison: return "What's Ellison up to today?"
        case .huang: return "What's Jensen up to today?"
        }
    }

    /// Seed holdings when the app hasn’t published a catalog yet (matches TrackedPersonProfile defaults).
    var defaultHoldings: [WidgetHoldingSpec] {
        switch self {
        case .musk:
            return [
                WidgetHoldingSpec(symbol: "TSLA", displayName: "Tesla", shareCount: 1_123_324_786),
                WidgetHoldingSpec(symbol: "SPCX", displayName: "SpaceX", shareCount: 5_116_475_230)
            ]
        case .zuckerberg:
            return [WidgetHoldingSpec(symbol: "META", displayName: "Meta", shareCount: 341_117_213)]
        case .bezos:
            return [WidgetHoldingSpec(symbol: "AMZN", displayName: "Amazon", shareCount: 883_639_198)]
        case .page:
            return [WidgetHoldingSpec(symbol: "GOOGL", displayName: "Alphabet", shareCount: 389_051_160)]
        case .brin:
            return [WidgetHoldingSpec(symbol: "GOOGL", displayName: "Alphabet", shareCount: 358_246_027)]
        case .dell:
            return [WidgetHoldingSpec(symbol: "DELL", displayName: "Dell", shareCount: 265_674_689)]
        case .ballmer:
            return [WidgetHoldingSpec(symbol: "MSFT", displayName: "Microsoft", shareCount: 319_000_000)]
        case .ellison:
            return [WidgetHoldingSpec(symbol: "ORCL", displayName: "Oracle", shareCount: 1_158_375_174)]
        case .huang:
            return [WidgetHoldingSpec(symbol: "NVDA", displayName: "NVIDIA", shareCount: 811_175_412)]
        }
    }
}

/// HIG Edit Widget configuration: pick which person’s paper P/L this widget instance shows.
struct MuskometerWidgetConfigurationIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Muskometer"
    static var description = IntentDescription(
        "Choose whose holdings appear in this widget. Each widget can track a different person."
    )

    @Parameter(title: "Person", default: .musk)
    var person: WidgetPersonOption

    init() {
        self.person = .musk
    }

    init(person: WidgetPersonOption) {
        self.person = person
    }
}
