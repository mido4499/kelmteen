//
//  NotesWidget.swift
//  NotesWidget
//
//  Created by Ahmed Shaheen on 11/10/26.
//

import AppIntents
import WidgetKit
import SwiftUI

struct NoteEntry: TimelineEntry {
    let date: Date
    let note: WidgetNote?
    /// Other unexpired notes exist, so the widget shows the "2+" bubble and the flip arrow.
    var hasMoreNotes = false
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> NoteEntry {
        NoteEntry(date: .now, note: WidgetNote.samples[0])
    }

    func getSnapshot(in context: Context, completion: @escaping (NoteEntry) -> Void) {
        // The widget gallery shows a sample so people can see what they're adding.
        if context.isPreview {
            completion(NoteEntry(date: .now, note: WidgetNote.samples[0]))
            return
        }
        let notes = WidgetNoteStore.savedNotes()
        let note = notes.isEmpty ? nil : notes[WidgetNoteStore.shownIndex(in: notes)]
        completion(NoteEntry(date: .now, note: note, hasMoreNotes: notes.count > 1))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NoteEntry>) -> Void) {
        Task {
            let now = Date.now
            // A push from the server reloads the widget right away when a note is sent; checking
            // in every 30 minutes is the backup if a push doesn't arrive.
            let nextCheck = now.addingTimeInterval(30 * 60)
            // Flipping only changes which saved note is shown, so it skips the network.
            let notes = WidgetNoteStore.consumeFlip()
                ? WidgetNoteStore.savedNotes(at: now)
                : await WidgetNoteStore.fetchNotes(at: now)
            guard !notes.isEmpty else {
                completion(Timeline(entries: [NoteEntry(date: now, note: nil)], policy: .after(nextCheck)))
                return
            }
            let note = notes[WidgetNoteStore.shownIndex(in: notes)]
            let hasMoreNotes = notes.count > 1

            // An entry every 15 minutes keeps "6 min. ago" fresh until the next check, which
            // also clears the note once its 24 hours are up.
            let entries = [now, now.addingTimeInterval(15 * 60)]
                .filter { $0 < note.expiresAt }
                .map { NoteEntry(date: $0, note: note, hasMoreNotes: hasMoreNotes) }
            completion(Timeline(entries: entries, policy: .after(min(nextCheck, note.expiresAt))))
        }
    }
}

/// Receives the push token WidgetKit creates for this widget and passes it to the server,
/// which uses it to reload the widget when a new note is sent.
struct NotesWidgetPushHandler: WidgetPushHandler {
    func pushTokenDidChange(_ pushInfo: WidgetPushInfo, widgets: [WidgetInfo]) {
        Task { await WidgetNoteStore.savePushToken(pushInfo.token) }
    }
}

struct NotesWidget: Widget {
    let kind = "NotesWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            // Follows the language chosen in the app (Arabic by default), not the phone's.
            NotesWidgetView(entry: entry)
                .environment(\.locale, WidgetLanguage.current.locale)
                .environment(\.layoutDirection, WidgetLanguage.current.layoutDirection)
        }
        .configurationDisplayName("Notes")
        .description("The latest note from your friends.")
        .pushHandler(NotesWidgetPushHandler.self)
        .supportedFamilies([
            .systemSmall, .systemMedium, .systemLarge,
            .accessoryRectangular, .accessoryCircular, .accessoryInline
        ])
    }
}

// MARK: - Views

struct NotesWidgetView: View {
    let entry: NoteEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        content
            // Tapping a note (anywhere but the arrow) opens Write with its sender selected.
            .widgetURL(entry.note?.replyURL)
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryRectangular:
            LockScreenRectangularView(note: entry.note, date: entry.date)
                .containerBackground(.clear, for: .widget)
        case .accessoryCircular:
            LockScreenCircularView(note: entry.note)
                .containerBackground(.clear, for: .widget)
        case .accessoryInline:
            LockScreenInlineView(note: entry.note)
                .containerBackground(.clear, for: .widget)
        default:
            if let note = entry.note {
                HomeScreenNoteView(note: note, hasMoreNotes: entry.hasMoreNotes, date: entry.date, family: family)
                    // Notes always use the sender's assigned color.
                    .containerBackground(note.color, for: .widget)
            } else {
                HomeScreenEmptyView()
                    .containerBackground(Color.lightBackground, for: .widget)
            }
        }
    }
}

/// Home Screen widget from the Figma "Small Widget" / "Large Widget" frames.
private struct HomeScreenNoteView: View {
    let note: WidgetNote
    let hasMoreNotes: Bool
    let date: Date
    let family: WidgetFamily

    private var isLarge: Bool { family == .systemLarge }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text(note.text)
                .font(textFont)
                .foregroundStyle(Color.ink)
                .minimumScaleFactor(0.7)
                .noteTextDirection(note.text)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            HStack(alignment: .bottom) {
                WidgetAvatar(initials: note.senderInitials, color: note.color, size: isLarge ? 52 : 39)
                    .overlay(alignment: .topTrailing) {
                        if hasMoreNotes { MoreNotesBubble() }
                    }
                if family != .systemSmall {
                    Text(note.senderFirstName)
                        .font(isLarge ? .headline : .subheadline)
                        .foregroundStyle(Color.ink)
                        .frame(maxHeight: isLarge ? 52 : 39)
                }
                Spacer(minLength: 4)
                if hasMoreNotes {
                    // Shows the next note in place; the arrow points the reading direction.
                    Button(intent: ShowNextNoteIntent()) {
                        Image(systemName: "arrow.forward.circle.fill")
                            .font(isLarge ? .largeTitle : .title2)
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(Color.ink, .white.opacity(0.7))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(WidgetLanguage.string("Next note"))
                    Spacer(minLength: 4)
                }
                Text(note.sentDescription(relativeTo: date))
                    .font(isLarge ? .callout : .caption2)
                    .foregroundStyle(Color.ink.opacity(0.7))
                    .multilineTextAlignment(.trailing)
            }
        }
    }

    /// Shorter notes get bigger text so the widget never feels empty.
    private var textFont: Font {
        switch (family, note.text.count) {
        case (.systemLarge, ..<40): .largeTitle
        case (.systemLarge, _): .title2
        case (_, ..<24): .title2
        default: .title3
        }
    }
}

private struct HomeScreenEmptyView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "sparkles")
                .font(.title2)
            Spacer()
            Text("No notes yet")
                .font(.headline)
            Text("Notes from friends show up here.")
                .font(.caption)
                .foregroundStyle(Color.ink.opacity(0.7))
        }
        .foregroundStyle(Color.ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

/// Lock Screen widget from the Figma "Lock Screen Widget" frame: a bar, then name, note and time.
private struct LockScreenRectangularView: View {
    let note: WidgetNote?
    let date: Date

    var body: some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 3)
                .frame(width: 5)
                .padding(.vertical, 4)
                .opacity(0.9)

            VStack(alignment: .leading, spacing: 0) {
                if let note {
                    Text(note.senderName)
                        .font(.headline)
                    Text(note.text)
                        .font(.subheadline)
                        .fontWeight(.medium)
                    Text(note.sentDescription(relativeTo: date))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    Text("No notes yet")
                        .font(.headline)
                    Text("Notes from friends show up here.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct LockScreenCircularView: View {
    let note: WidgetNote?

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            if let note {
                Text(note.senderInitials)
                    .font(.title3)
                    .fontWeight(.semibold)
            } else {
                Image(systemName: "sparkles")
                    .font(.title3)
            }
        }
        .accessibilityLabel(note.map { WidgetLanguage.string("Note from \($0.senderName)") } ?? WidgetLanguage.string("No notes yet"))
    }
}

private struct LockScreenInlineView: View {
    let note: WidgetNote?

    var body: some View {
        if let note {
            Label("\(note.senderFirstName): \(note.text)", systemImage: "sparkles")
        } else {
            Label("No notes yet", systemImage: "sparkles")
        }
    }
}

/// The "2+" bubble on the avatar: there are more notes to flip through. It's always "2+",
/// it only says that more notes exist, not how many.
private struct MoreNotesBubble: View {
    var body: some View {
        Text(verbatim: "2+")
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(Color.ink, in: .capsule)
            .overlay { Capsule().strokeBorder(.white, lineWidth: 1) }
            // Sits on the avatar's corner; guides mirror in right-to-left.
            .alignmentGuide(.top) { $0[.top] + 4 }
            .alignmentGuide(.trailing) { $0[.trailing] - 8 }
            .accessibilityLabel(WidgetLanguage.string("More notes"))
    }
}

/// Matches the app's avatar: initials on the sender's color with a light ring.
private struct WidgetAvatar: View {
    let initials: String
    let color: Color
    let size: CGFloat

    var body: some View {
        Circle()
            .fill(color)
            .overlay {
                Text(initials)
                    .font(.system(size: size * 0.38))
                    .foregroundStyle(Color.ink)
            }
            .overlay {
                Circle().strokeBorder(.white.opacity(0.7), lineWidth: 1.5)
            }
            .frame(width: size, height: size)
    }
}

// MARK: - Previews

#Preview("Small", as: .systemSmall) {
    NotesWidget()
} timeline: {
    NoteEntry(date: .now, note: WidgetNote.samples[0], hasMoreNotes: true)
    NoteEntry(date: .now, note: WidgetNote.samples[1])
    NoteEntry(date: .now, note: nil)
}

#Preview("Medium", as: .systemMedium) {
    NotesWidget()
} timeline: {
    NoteEntry(date: .now, note: WidgetNote.samples[1], hasMoreNotes: true)
    NoteEntry(date: .now, note: WidgetNote.samples[0])
}

#Preview("Large", as: .systemLarge) {
    NotesWidget()
} timeline: {
    NoteEntry(date: .now, note: WidgetNote.samples[2], hasMoreNotes: true)
    NoteEntry(date: .now, note: WidgetNote.samples[0])
}

#Preview("Lock Screen", as: .accessoryRectangular) {
    NotesWidget()
} timeline: {
    NoteEntry(date: .now, note: WidgetNote.samples[0])
    NoteEntry(date: .now, note: nil)
}

#Preview("Lock Screen Circle", as: .accessoryCircular) {
    NotesWidget()
} timeline: {
    NoteEntry(date: .now, note: WidgetNote.samples[0])
}
