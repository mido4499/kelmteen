//
//  KelmteenApp.swift
//  Kelmteen
//
//  Created by Ahmed Shaheen on 11/8/26.
//

import SwiftUI

@main
struct KelmteenApp: App {
    @State private var model = AppModel()
    /// Set once, on the first-launch language screen.
    @AppStorage(AppLanguage.storageKey, store: AppLanguage.store) private var language: AppLanguage = .arabic
    /// The language the screens are showing. It's fixed for the whole launch, except right
    /// after the first-launch choice, when it follows `language`.
    @State private var activeLanguage: AppLanguage

    init() {
        let language = AppLanguage.syncWithLaunchLanguage()
        language.applyToUIKit()
        _activeLanguage = State(initialValue: language)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(model)
                .appLanguage(activeLanguage)
                .onChange(of: language) {
                    // Only the first-launch language screen changes this. It has no navigation
                    // bar or tabs, so everything after it is created in the new direction.
                    language.applySystemWide()
                    language.applyToUIKit()
                    withAnimation(.easeInOut(duration: 0.25)) {
                        activeLanguage = language
                    }
                }
        }
    }
}
