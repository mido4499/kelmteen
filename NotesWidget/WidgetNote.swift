//
//  WidgetNote.swift
//  NotesWidget
//

import SwiftUI

/// A received note as the widget sees it. The app writes these into the shared App Group
/// (see `WidgetSync` in the app target), so the JSON shape must stay in sync with it.
struct WidgetNote: Codable, Hashable {
    let text: String
    let senderName: String
    let senderInitials: String
    /// The sender's assigned palette color: "sky", "bubblegum" or "sunshine".
    let senderColor: String
    let sentAt: Date
    let expiresAt: Date
    /// The sender's account ID, so tapping the note can open Write with them selected.
    /// Missing in notes saved by older versions.
    var senderID: String? = nil

    var color: Color {
        switch senderColor {
        case "bubblegum": Color.bubblegum
        case "sunshine": Color.sunshine
        default: Color.sky
        }
    }

    /// "6 min. ago", as in the design.
    func sentDescription(relativeTo date: Date) -> String {
        guard date.timeIntervalSince(sentAt) >= 60 else { return WidgetLanguage.string("Just now") }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = WidgetLanguage.current.locale
        formatter.unitsStyle = .short
        return formatter.localizedString(for: sentAt, relativeTo: date)
    }

    var senderFirstName: String {
        senderName.split(separator: " ").first.map(String.init) ?? senderName
    }

    /// Opens the app on Write with this note's sender as the recipient.
    var replyURL: URL? {
        var components = URLComponents()
        components.scheme = "kelmteen"
        components.host = "compose"
        if let senderID {
            components.queryItems = [URLQueryItem(name: "to", value: senderID)]
        }
        return components.url
    }
}

enum WidgetNoteStore {
    static let appGroup = "group.com.ahmedshaheen.kelmteen"
    static let notesKey = "receivedNotes"
    /// Written by the app at sign-in (see WidgetSync); lets the widget read the user's notes.
    static let widgetSecretKey = "widgetSecret"

    // Public values; the server only returns notes for a valid widget secret.
    private static let projectURL = URL(string: "https://slwarapujtjzjtlhdciw.supabase.co")!
    private static let publishableKey = "sb_publishable_OuSLIA4YfvWOaI8B1T-fFw__2cY17Mm"

    /// The unexpired notes saved last, newest first.
    static func savedNotes(at date: Date = .now) -> [WidgetNote] {
        guard let data = UserDefaults(suiteName: appGroup)?.data(forKey: notesKey),
              let notes = try? JSONDecoder().decode([WidgetNote].self, from: data) else { return [] }
        return notes
            .filter { $0.expiresAt > date }
            .sorted { $0.sentAt > $1.sentAt }
    }

    /// The most recent unexpired note the user received.
    static func latestNote(at date: Date = .now) -> WidgetNote? {
        savedNotes(at: date).first
    }

    /// Loads the user's notes from the server, saves them for next time, and returns them
    /// newest first. Falls back to the last saved notes when offline or signed out.
    static func fetchNotes(at date: Date = .now) async -> [WidgetNote] {
        guard let defaults = UserDefaults(suiteName: appGroup),
              let secret = defaults.string(forKey: widgetSecretKey) else {
            return savedNotes(at: date)
        }
        do {
            let data = try await callServer("widget_notes", body: ["secret": secret])
            let notes = try JSONDecoder().decode([ServerNote].self, from: data).map(\.widgetNote)
            defaults.set(try JSONEncoder().encode(notes), forKey: notesKey)
        } catch {
            // Keep showing whatever was saved last.
        }
        return savedNotes(at: date)
    }

    // MARK: Flipping between notes

    private static let flipIndexKey = "flipIndex"
    private static let flipNewestKey = "flipNewest"
    private static let flipPendingKey = "flipPending"

    /// Moves to the next note; called from the widget's arrow (see `ShowNextNoteIntent`).
    static func advanceFlip() {
        guard let defaults = UserDefaults(suiteName: appGroup) else { return }
        defaults.set(defaults.integer(forKey: flipIndexKey) + 1, forKey: flipIndexKey)
        // The reload that follows a flip can use the saved notes instead of the network.
        defaults.set(true, forKey: flipPendingKey)
    }

    /// Whether this reload comes from a flip (and clears the flag).
    static func consumeFlip() -> Bool {
        guard let defaults = UserDefaults(suiteName: appGroup) else { return false }
        let isFlip = defaults.bool(forKey: flipPendingKey)
        defaults.set(false, forKey: flipPendingKey)
        return isFlip
    }

    /// Which note to show. Flipping cycles through them; a new note arriving jumps back to it.
    static func shownIndex(in notes: [WidgetNote]) -> Int {
        guard notes.count > 1, let defaults = UserDefaults(suiteName: appGroup) else { return 0 }
        let newest = notes[0].sentAt.timeIntervalSince1970
        if defaults.double(forKey: flipNewestKey) != newest {
            defaults.set(newest, forKey: flipNewestKey)
            defaults.set(0, forKey: flipIndexKey)
        }
        return defaults.integer(forKey: flipIndexKey) % notes.count
    }

    /// Reports a new push token to the server so note pushes reach this widget.
    static func savePushToken(_ token: Data) async {
        guard let secret = UserDefaults(suiteName: appGroup)?.string(forKey: widgetSecretKey) else { return }
        let hex = token.map { String(format: "%02x", $0) }.joined()
        _ = try? await callServer("set_widget_push_token", body: ["secret": secret, "push_token": hex])
    }

    /// Calls a server function with the publishable key and returns the response body.
    private static func callServer(_ function: String, body: [String: String]) async throws -> Data {
        var request = URLRequest(url: projectURL.appending(path: "rest/v1/rpc/\(function)"))
        request.httpMethod = "POST"
        request.setValue(publishableKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let status = (response as? HTTPURLResponse)?.statusCode, (200..<300).contains(status) else {
            throw URLError(.badServerResponse)
        }
        return data
    }
}

/// A row from the server's `widget_notes` function. Times are seconds since 1970.
private struct ServerNote: Decodable {
    let noteText: String
    /// Optional until the server's `widget_notes` includes it everywhere.
    let senderID: String?
    let senderName: String
    let senderColor: String
    let sentAt: Double
    let expiresAt: Double

    enum CodingKeys: String, CodingKey {
        case noteText = "note_text"
        case senderID = "sender_id"
        case senderName = "sender_name"
        case senderColor = "sender_color"
        case sentAt = "sent_at"
        case expiresAt = "expires_at"
    }

    var widgetNote: WidgetNote {
        let initials = senderName.split(separator: " ")
            .prefix(2)
            .compactMap(\.first)
            .map { String($0).uppercased() }
            // Keeps Arabic initials as separate letters (matches Person.initials in the app).
            .joined(separator: "\u{200C}")
        return WidgetNote(
            text: noteText,
            senderName: senderName,
            senderInitials: initials,
            senderColor: senderColor,
            sentAt: Date(timeIntervalSince1970: sentAt),
            expiresAt: Date(timeIntervalSince1970: expiresAt),
            senderID: senderID
        )
    }
}

extension WidgetNote {
    static let samples: [WidgetNote] = [
        WidgetNote(text: "Coffee later?", senderName: "Ahmed Wael", senderInitials: "AW",
                   senderColor: "sky", sentAt: .now.addingTimeInterval(-6 * 60),
                   expiresAt: .now.addingTimeInterval(18 * 60 * 60)),
        WidgetNote(text: "Good luck on your exams! You've got this, I'm so proud of you.",
                   senderName: "Lily Light", senderInitials: "LL", senderColor: "bubblegum",
                   sentAt: .now.addingTimeInterval(-2 * 60 * 60),
                   expiresAt: .now.addingTimeInterval(22 * 60 * 60)),
        WidgetNote(text: "Thinking of you today. Call me when you're out of class, I have so much to tell you about the trip!",
                   senderName: "Maya Adam", senderInitials: "MA", senderColor: "sunshine",
                   sentAt: .now.addingTimeInterval(-30 * 60),
                   expiresAt: .now.addingTimeInterval(23 * 60 * 60))
    ]
}
