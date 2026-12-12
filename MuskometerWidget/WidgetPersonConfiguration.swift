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

    private var profile: TrackedPersonProfile { .profile(for: personID) }
    var displayName: String { profile.displayName }
    var possessiveName: String { profile.possessiveName }
    var tagline: String { profile.tagline }
    var defaultHoldings: [WidgetHoldingSpec] { profile.widgetDefaults }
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
