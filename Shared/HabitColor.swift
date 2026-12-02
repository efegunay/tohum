import SwiftUI

/// Alışkanlığın rengi. Veritabanına `rawValue` (`Habit.colorName`) yazılır.
enum HabitColor: String, CaseIterable, Identifiable {
    case green, teal, blue, indigo, purple, pink, red, orange, yellow, brown

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .green: .green
        case .teal: .teal
        case .blue: .blue
        case .indigo: .indigo
        case .purple: .purple
        case .pink: .pink
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .brown: .brown
        }
    }

    var label: String {
        switch self {
        case .green: String(localized: "Yeşil")
        case .teal: String(localized: "Turkuaz")
        case .blue: String(localized: "Mavi")
        case .indigo: String(localized: "Çivit")
        case .purple: String(localized: "Mor")
        case .pink: String(localized: "Pembe")
        case .red: String(localized: "Kırmızı")
        case .orange: String(localized: "Turuncu")
        case .yellow: String(localized: "Sarı")
        case .brown: String(localized: "Kahverengi")
        }
    }
}

extension Habit {
    /// Bilinmeyen ya da boş ad yeşile düşer.
    var color: Color { (HabitColor(rawValue: colorName) ?? .green).color }
}

/// Formda seçilebilen simgeler.
enum HabitIcons {
    static let all = [
        "leaf", "book", "figure.run", "drop", "bed.double", "fork.knife", "brain.head.profile", "pencil",
        "figure.walk", "dumbbell", "bicycle", "figure.yoga", "heart", "pills", "cup.and.saucer", "carrot",
        "music.note", "paintbrush", "graduationcap", "laptopcomputer", "phone.down", "nosign", "sun.max", "moon.stars",
        "sparkles", "house", "cart", "banknote", "person.2", "pawprint", "camera", "globe",
    ]
}
