//
//  TextDirection.swift
//  Kelmteen
//

import SwiftUI

extension String {
    /// Whether the text reads right to left, judged by its first letter (Arabic, Hebrew…).
    /// Notes follow their own language, not the app's: an Arabic note stays right-aligned
    /// in the English UI, and an English note stays left-aligned in the Arabic UI.
    var isRightToLeft: Bool {
        for scalar in unicodeScalars where scalar.properties.isAlphabetic {
            switch scalar.value {
            case 0x0590...0x08FF, 0xFB1D...0xFDFF, 0xFE70...0xFEFF: return true
            default: return false
            }
        }
        return false
    }

    /// Replaces Arabic-Indic and other non-ASCII digits ("٠١٠٠") with 0–9, so phone numbers
    /// and codes typed on an Arabic keyboard work and look the same as everyone else's.
    // Nonisolated so phone parsing (which also runs off the main actor, for contacts) can use it.
    nonisolated var westernDigits: String {
        String(map { character in
            guard !character.isASCII, let value = character.wholeNumberValue, (0...9).contains(value) else {
                return character
            }
            return Character(String(value))
        })
    }

    /// Keeps a left-to-right run (like a phone number) in order inside Arabic sentences.
    var leftToRightIsolated: String {
        "\u{2066}\(self)\u{2069}"
    }
}

extension View {
    /// Lays out a note's text in its own direction. Empty text follows the app's direction.
    func noteTextDirection(_ text: String) -> some View {
        modifier(NoteTextDirection(text: text))
    }
}

private struct NoteTextDirection: ViewModifier {
    let text: String
    @Environment(\.layoutDirection) private var appDirection

    func body(content: Content) -> some View {
        let direction: LayoutDirection = text.isEmpty
            ? appDirection
            : (text.isRightToLeft ? .rightToLeft : .leftToRight)
        content
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .environment(\.layoutDirection, direction)
    }
}
