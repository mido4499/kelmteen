//
//  ShowNextNoteIntent.swift
//  NotesWidget
//

import AppIntents
import WidgetKit

/// The widget's arrow: shows the next received note without opening the app.
struct ShowNextNoteIntent: AppIntent {
    static let title: LocalizedStringResource = "Show Next Note"
    // Only used by the widget's button, not offered in Shortcuts.
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        WidgetNoteStore.advanceFlip()
        // WidgetKit reloads the widget after a button's intent finishes.
        return .result()
    }
}
