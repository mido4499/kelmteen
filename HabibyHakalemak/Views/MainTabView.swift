//
//  MainTabView.swift
//  Kelmteen
//

import SwiftUI

struct MainTabView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.displayScale) private var displayScale
    /// The widget tutorial shows once per install, right after the first sign-in.
    @AppStorage("hasSeenWidgetTutorial") private var hasSeenWidgetTutorial = false
    @State private var isShowingWidgetTutorial = false

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.selectedTab) {
            Tab("Write", systemImage: "pencil", value: AppTab.write) {
                ComposeView()
            }
            Tab("Friends", systemImage: "heart", value: AppTab.friends) {
                FriendsView()
            }
            Tab(value: AppTab.account) {
                AccountView()
            } label: {
                Label {
                    Text("Me")
                } icon: {
                    meIcon
                }
            }
        }
        .task {
            // Skip it if the phone already has a Kelmteen widget (e.g. a returning user).
            guard !hasSeenWidgetTutorial else { return }
            if await WidgetTutorialView.isWidgetInstalled() {
                hasSeenWidgetTutorial = true
            } else {
                isShowingWidgetTutorial = true
            }
        }
        .fullScreenCover(isPresented: $isShowingWidgetTutorial) {
            WidgetTutorialView {
                hasSeenWidgetTutorial = true
                isShowingWidgetTutorial = false
            }
        }
    }

    /// The user's own avatar (photo, or initials on their color) for the Me tab. Tab bars
    /// only accept images, so the avatar is drawn into one, kept in full color.
    private var meIcon: Image {
        guard let user = model.currentUser else { return Image(systemName: "person.crop.circle") }
        let renderer = ImageRenderer(content: AvatarView(person: user, size: 28))
        renderer.scale = displayScale
        guard let image = renderer.uiImage else { return Image(systemName: "person.crop.circle") }
        return Image(uiImage: image.withRenderingMode(.alwaysOriginal))
    }
}

#Preview {
    MainTabView()
        .environment(AppModel.preview)
}
