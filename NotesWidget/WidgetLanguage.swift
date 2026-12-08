//
//  WidgetLanguage.swift
//  NotesWidget
//

import SwiftUI

/// The language chosen in the app (see `AppLanguage` in the app target), read from the
/// shared App Group so the widget matches the app. Arabic unless the user picked English.
enum WidgetLanguage: String {
    case arabic = "ar"
    case english = "en"

    static var current: WidgetLanguage {
        UserDefaults(suiteName: WidgetNoteStore.appGroup)?
            .string(forKey: "appLanguage")
            .flatMap(WidgetLanguage.init(rawValue:)) ?? .arabic
    }

    var locale: Locale { Locale(identifier: rawValue) }
    var layoutDirection: LayoutDirection { self == .arabic ? .rightToLeft : .leftToRight }

    /// A translated string in the app's chosen language.
    static func string(_ resource: LocalizedStringResource) -> String {
        var resource = resource
        resource.locale = current.locale
        return String(localized: resource)
    }
}
