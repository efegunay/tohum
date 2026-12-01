import AppIntents

/// Kısayollar uygulamasında ve Siri'de hazır gelen komutlar. Kullanıcı bir şey kurmadan çalışır.
struct TohumShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: MarkHabitIntent(),
            phrases: [
                "\(.applicationName) uygulamasında \(\.$habit) alışkanlığını tamamla",
                "\(.applicationName) uygulamasında \(\.$habit) işaretle",
                "\(.applicationName) ile \(\.$habit) tamamla",
                "\(.applicationName) alışkanlığımı tamamla",
            ],
            shortTitle: "Alışkanlığı tamamla",
            systemImageName: "checkmark.circle"
        )
        AppShortcut(
            intent: RemainingHabitsIntent(),
            phrases: [
                "\(.applicationName) uygulamasında bugün ne kaldı",
                "\(.applicationName) bugün ne kaldı",
                "\(.applicationName) bugün kalanlar",
            ],
            shortTitle: "Bugün kalanlar",
            systemImageName: "list.bullet"
        )
    }
}
