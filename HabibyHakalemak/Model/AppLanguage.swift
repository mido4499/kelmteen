//
//  AppLanguage.swift
//  Kelmteen
//

import SwiftUI
import UIKit
import WidgetKit

/// The app's language. People choose it once, on the first screen (Arabic first). After that
/// it never changes while the app is running: Me → Language opens iOS Settings, where
/// changing it makes iOS relaunch the app in the new language. Switching at launch is the
/// only way the back arrow, swipe-back, tab bar and other system parts reliably follow.
///
/// The choice is saved as the app's iOS language and in the App Group for the widget.
enum AppLanguage: String, CaseIterable, Identifiable {
    case arabic = "ar"
    case english = "en"

    static let storageKey = "appLanguage"
    static let chosenKey = "hasChosenLanguage"
    static let store = UserDefaults(suiteName: WidgetSync.appGroup) ?? .standard

    /// The language iOS launched the app in. Follows Settings → Kelmteen → Language.
    static var launched: AppLanguage {
        Bundle.main.preferredLocalizations.first == AppLanguage.english.rawValue ? .english : .arabic
    }

    /// Called at launch: once a language has been chosen, iOS's per-app setting is the source
    /// of truth (it may have been changed in Settings), so copy it for the widget.
    static func syncWithLaunchLanguage() -> AppLanguage {
        guard store.bool(forKey: chosenKey) else { return current }
        let language = launched
        if store.string(forKey: storageKey) != language.rawValue {
            store.set(language.rawValue, forKey: storageKey)
            WidgetCenter.shared.reloadAllTimelines()
        }
        return language
    }

    static var current: AppLanguage {
        store.string(forKey: storageKey).flatMap(AppLanguage.init(rawValue:)) ?? .arabic
    }

    var id: Self { self }
    var locale: Locale { Locale(identifier: rawValue) }
    var layoutDirection: LayoutDirection { self == .arabic ? .rightToLeft : .leftToRight }

    /// The language's own name, shown untranslated so people can always find theirs.
    var nativeName: String {
        switch self {
        case .arabic: "العربية"
        case .english: "English"
        }
    }

    /// Saves the choice for iOS-drawn text (alerts, permission prompts) and refreshes the widget.
    func applySystemWide() {
        UserDefaults.standard.set([rawValue], forKey: "AppleLanguages")
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Sets the reading direction for UIKit-based parts of the app: the tab bar, navigation bar
    /// (back arrow, swipe-back gesture, large titles), lists, menus and search bars. They ignore
    /// SwiftUI's layout direction and would otherwise follow the language the app launched in.
    /// Only views created afterwards pick it up, so call this before rebuilding the screens.
    func applyToUIKit() {
        let attribute: UISemanticContentAttribute = self == .arabic ? .forceRightToLeft : .forceLeftToRight
        UIView.appearance().semanticContentAttribute = attribute
        UINavigationBar.appearance().semanticContentAttribute = attribute
        UITabBar.appearance().semanticContentAttribute = attribute
        UISearchBar.appearance().semanticContentAttribute = attribute
    }
}

extension String {
    /// Like `String(localized:)`, but in the app's chosen language rather than the phone's.
    init(appLocalized resource: LocalizedStringResource) {
        var resource = resource
        resource.locale = AppLanguage.current.locale
        self.init(localized: resource)
    }
}

extension View {
    /// Applies the app's language and its reading direction to everything below.
    func appLanguage(_ language: AppLanguage) -> some View {
        environment(\.locale, language.locale)
            .environment(\.layoutDirection, language.layoutDirection)
    }
}
