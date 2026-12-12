import AppKit
import SwiftUI

enum ShareImageExporter {
    @MainActor
    static func shareItems(
        snapshot: GainsSnapshot,
        profile: TrackedPersonProfile,
        format: ShareFormat,
        intradaySamples: [GainSample] = [],
        parity: MergerParityPresentation? = nil
    ) -> [Any] {
        switch format {
        case .image:
            guard let image = renderImage(
                snapshot: snapshot,
                profile: profile,
                intradaySamples: intradaySamples,
                parity: parity
            ) else {
                return []
            }
            return [image]
        case .text:
            return [GainSummaryFormatter.format(snapshot, parity: parity)]
        }
    }

    @MainActor
    static func copyToPasteboard(
        snapshot: GainsSnapshot,
        profile: TrackedPersonProfile,
        format: ShareFormat,
        intradaySamples: [GainSample] = [],
        parity: MergerParityPresentation? = nil,
        pasteboard: NSPasteboard = .general
    ) -> Bool {
        // Finish rendering before taking ownership of the pasteboard.
        switch format {
        case .image:
            guard let image = renderImage(snapshot: snapshot, profile: profile,
                                          intradaySamples: intradaySamples, parity: parity),
                  image.tiffRepresentation != nil else { return false }
            pasteboard.clearContents()
            return pasteboard.writeObjects([image])
        case .text:
            let text = GainSummaryFormatter.format(snapshot, parity: parity)
            pasteboard.clearContents()
            return pasteboard.setString(text, forType: .string)
        }
    }

    #if DEBUG
    @MainActor
    static func renderPNGData(
        snapshot: GainsSnapshot,
        profile: TrackedPersonProfile,
        intradaySamples: [GainSample] = [],
        parity: MergerParityPresentation? = nil
    ) -> Data? {
        guard let image = renderImage(
            snapshot: snapshot,
            profile: profile,
            intradaySamples: intradaySamples,
            parity: parity
        ) else {
            return nil
        }

        guard let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let png = bitmap.representation(using: .png, properties: [:]) else {
            return nil
        }

        return png
    }
    #endif

    @MainActor
    private static func renderImage(
        snapshot: GainsSnapshot,
        profile: TrackedPersonProfile,
        intradaySamples: [GainSample],
        parity: MergerParityPresentation?
    ) -> NSImage? {
        let renderer = ImageRenderer(
            content: ShareCardView(
                snapshot: snapshot,
                profile: profile,
                intradaySamples: intradaySamples,
                parity: parity
            )
        )
        renderer.scale = 2
        return renderer.nsImage
    }
}