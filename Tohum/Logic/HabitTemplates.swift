import Foundation

/// Hazır alışkanlık şablonu: formu tek dokunuşla doldurur, kullanıcı sonra değiştirebilir.
struct HabitTemplate: Identifiable, Equatable {
    let id: String
    let name: String
    let icon: String
    var kind: HabitKind = .check
    var countTarget: Double = 0
    var unit: String = ""
    var dayPart: DayPart?

    static var all: [HabitTemplate] {
        [
            HabitTemplate(id: "water", name: String(localized: "Su iç"), icon: "drop",
                          kind: .count, countTarget: 8, unit: String(localized: "bardak")),
            HabitTemplate(id: "read", name: String(localized: "Kitap oku"), icon: "book", dayPart: .evening),
            HabitTemplate(id: "walk", name: String(localized: "Yürüyüş yap"), icon: "figure.run"),
            HabitTemplate(id: "meditate", name: String(localized: "Meditasyon"), icon: "brain.head.profile", dayPart: .morning),
            HabitTemplate(id: "journal", name: String(localized: "Günlük yaz"), icon: "pencil", dayPart: .evening),
            HabitTemplate(id: "sleep", name: String(localized: "Erken yat"), icon: "bed.double", dayPart: .evening),
            HabitTemplate(id: "fruit", name: String(localized: "Meyve ye"), icon: "fork.knife"),
            HabitTemplate(id: "sugar", name: String(localized: "Şekeri bırak"), icon: "leaf", kind: .quit),
        ]
    }
}
