//
//  FriendDetailView.swift
//  Kelmteen
//

import SwiftUI

/// A friend's page: the chat with them, which holds the latest note each of you sent the
/// other in the last 24 hours (Figma screens 5 and 6).
struct FriendDetailView: View {
    let friendID: Person.ID

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var isConfirmingRemoval = false
    @State private var isConfirmingBlock = false
    @State private var isReporting = false
    @State private var blockErrorMessage: String?

    var body: some View {
        if let friend = model.friend(id: friendID) {
            content(for: friend)
        } else {
            ContentUnavailableView("Friend Removed", systemImage: "person.slash")
        }
    }

    private func content(for friend: Person) -> some View {
        let conversation = model.conversation(with: friend)
        let myColor = model.currentUser?.color.color ?? Color.sky

        return ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                Text(friend.name)
                    .font(.largeTitle)
                    .bold()

                if !conversation.contains(where: { $0.senderID == friend.id }) {
                    Text("Nothing from \(friend.firstName) yet today")
                        .font(.footnote)
                }
                if !conversation.contains(where: { $0.senderID != friend.id }) {
                    Text("You haven't sent \(friend.firstName) a note today.")
                        .font(.footnote)
                        .foregroundStyle(Color.ink.opacity(0.6))
                }

                // In the order they were sent, like a chat: theirs on the leading side, yours
                // on the trailing side, each in the sender's color.
                VStack(spacing: 20) {
                    ForEach(conversation) { note in
                        let isMine = note.senderID != friend.id
                        NoteCard(
                            color: isMine ? myColor : friend.color.color,
                            footnote: note.timeLeftDescription,
                            sender: isMine ? model.currentUser : friend,
                            senderLabel: isMine ? "You" : "\(friend.firstName)"
                        ) {
                            Text(note.text)
                                .font(.note(for: note.text))
                                .noteTextDirection(note.text)
                        }
                        // Keeps the card visible on the friend's color, and when both share a color.
                        .shadow(color: .black.opacity(0.12), radius: 12, y: 6)
                        .frame(maxWidth: .infinity, alignment: isMine ? .trailing : .leading)
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(
                            isMine
                                ? "Your note to \(friend.firstName): \(note.text)"
                                : "\(friend.firstName)'s note to you: \(note.text)"
                        )
                    }
                }
                .padding(.top, 14)
                // Leaves room for the Write button.
                .padding(.bottom, 96)
                .animation(.default, value: conversation)
            }
            .foregroundStyle(Color.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
        }
        .background(friend.color.color.ignoresSafeArea())
        .overlay(alignment: .bottomTrailing) {
            Button {
                model.startNote(to: friend)
            } label: {
                Image(systemName: "paperplane")
                    .flipsForRightToLeftLayoutDirection(true)
                    .font(.largeTitle)
                    .foregroundStyle(Color.ink)
                    .padding(6)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.circle)
            .tint(friend.color == model.currentUser?.color ? Color.lightBackground : myColor)
            .accessibilityLabel("Write to \(friend.firstName)")
            .padding(20)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Remove Friend", systemImage: "person.badge.minus", role: .destructive) {
                        isConfirmingRemoval = true
                    }
                    Button("Report", systemImage: "exclamationmark.bubble") {
                        isReporting = true
                    }
                    Button("Block", role: .destructive) {
                        isConfirmingBlock = true
                    }
                } label: {
                    Label("More", systemImage: "ellipsis")
                }
            }
        }
        .confirmationDialog(
            "Remove \(friend.firstName)?",
            isPresented: $isConfirmingRemoval,
            titleVisibility: .visible
        ) {
            Button("Remove Friend", role: .destructive) {
                dismiss()
                model.remove(friend)
            }
        } message: {
            Text("You won't be able to send each other notes anymore.")
        }
        .sheet(isPresented: $isReporting, onDismiss: {
            // The report screen offers to block; if they did, this page is gone.
            if model.friend(id: friendID) == nil {
                dismiss()
            }
        }) {
            ReportView(person: friend)
        }
        .alert("Block \(friend.firstName)?", isPresented: $isConfirmingBlock) {
            Button("Cancel", role: .cancel) {}
            Button("Block", role: .destructive) {
                Task {
                    do {
                        try await model.block(friend)
                        dismiss()
                    } catch {
                        blockErrorMessage = error.userFacingMessage
                    }
                }
            }
        } message: {
            Text("You won't be friends anymore and they can't add you. You can unblock them from Me → Blocked.")
        }
        .alert(
            "Couldn't Block \(friend.firstName)",
            isPresented: Binding(
                get: { blockErrorMessage != nil },
                set: { if !$0 { blockErrorMessage = nil } }
            )
        ) {
            Button("OK") {}
        } message: {
            Text(blockErrorMessage ?? "")
        }
    }
}

#Preview("With a note") {
    let model = AppModel.preview
    NavigationStack {
        FriendDetailView(friendID: model.friends[0].id)
    }
    .environment(model)
}

#Preview("Empty") {
    let model = AppModel.preview
    NavigationStack {
        FriendDetailView(friendID: model.friends[1].id)
    }
    .environment(model)
}
