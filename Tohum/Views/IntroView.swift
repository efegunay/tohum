import SwiftUI
import SwiftData
import WidgetKit

/// İlk açılıştaki kısa tanıtım: üç tanıtım sayfası ve istenirse ilk alışkanlıkları seçme.
/// Hesap yok, kayıt yok; her sayfada atlanabilir.
struct IntroView: View {
    static let defaultsKey = "hasSeenIntro"

    static var isForced: Bool {
        ProcessInfo.processInfo.arguments.contains("-uiTestingIntro")
    }

    /// Ekran testlerinde tanıtım yalnızca `-uiTestingIntro` ile gösterilir.
    static var shouldShow: Bool {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-uiTestingIntro") { return true }
        if arguments.contains("-uiTesting") { return false }
        if UserDefaults.standard.bool(forKey: defaultsKey) { return false }
        // Aynı iCloud hesabındaki başka bir cihazda tanıtım görüldüyse yeni cihazda gösterilmez:
        // iCloud içe aktarması bitmeden şablon seçilirse alışkanlıklar ikişer olurdu.
        return !NSUbiquitousKeyValueStore.default.bool(forKey: defaultsKey)
    }

    /// Tanıtım bitti: bu cihazda ve iCloud hesabındaki öteki cihazlarda bir daha gösterilmez.
    static func markSeen() {
        UserDefaults.standard.set(true, forKey: defaultsKey)
        guard !ProcessInfo.processInfo.arguments.contains("-uiTesting"),
              !ProcessInfo.processInfo.arguments.contains("-uiTestingIntro") else { return }
        NSUbiquitousKeyValueStore.default.set(true, forKey: defaultsKey)
    }

    let onFinish: () -> Void
    @Environment(\.modelContext) private var context
    @State private var page = 0
    @State private var picked: Set<String> = []

    private struct Page {
        let symbol: String
        let title: LocalizedStringKey
        let text: LocalizedStringKey
        let points: [(String, LocalizedStringKey)]
    }

    private let pages = [
        Page(symbol: "leaf.fill", title: "Tohum'a hoş geldin",
             text: "Küçük alışkanlıklar ek, her gün işaretle, serinin büyümesini izle.",
             points: [
                ("checkmark.circle", "Yap, say ya da bırak: kitap, su, sigara"),
                ("flame", "Seriler, haftalık hedefler ve rozetler"),
                ("sunrise", "Sabah ve akşam rutinleri"),
             ]),
        Page(symbol: "book.fill", title: "Günlük ve odak",
             text: "Gününü birkaç cümleyle yaz, ruh halini işaretle, odak sayacıyla bir işe dal.",
             points: [
                ("face.smiling", "Ruh hali takvimi ve aylık grafik"),
                ("mic", "Ses notu ve konuşarak yazma"),
                ("timer", "Odak oturumu ve mola önerisi"),
             ]),
        Page(symbol: "lock.fill", title: "Verin sende kalır",
             text: "Hesap yok, abonelik yok. Her şey telefonunda ve kendi iCloud hesabında durur.",
             points: [
                ("square.grid.2x2", "Widget'lar ve kilit ekranı düğmeleri"),
                ("heart", "İstersen Sağlık ile otomatik işaretleme"),
                ("person.2", "Bir alışkanlığı biriyle paylaş"),
             ]),
    ]

    /// Son sayfa: ilk alışkanlıkların seçildiği sayfa.
    private var pickPage: Int { pages.count }

    var body: some View {
        VStack(spacing: 24) {
            HStack {
                Spacer()
                Button("Atla", action: finishWithoutHabits)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("introSkip")
            }
            TabView(selection: $page) {
                ForEach(Array(pages.enumerated()), id: \.offset) { index, item in
                    infoPage(item).tag(index)
                }
                picker.tag(pickPage)
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))

            Button(action: next) {
                nextLabel.frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.green)
            .controlSize(.large)
            .accessibilityIdentifier("introNext")
        }
        .padding(24)
        .frame(maxWidth: 560)
    }

    private var nextLabel: Text {
        if page < pickPage { return Text("Devam") }
        return picked.isEmpty ? Text("Kendim ekleyeceğim") : Text("\(picked.count) alışkanlıkla başla")
    }

    private func infoPage(_ item: Page) -> some View {
        VStack(spacing: 20) {
            Image(systemName: item.symbol)
                .font(.system(size: 64))
                .foregroundStyle(.green)
                .frame(height: 96)
            Text(item.title)
                .font(.title.weight(.semibold))
                .multilineTextAlignment(.center)
            Text(item.text)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(item.points.enumerated()), id: \.offset) { _, point in
                    Label {
                        Text(point.1)
                    } icon: {
                        Image(systemName: point.0).foregroundStyle(.green)
                    }
                    .font(.subheadline)
                }
            }
            .padding(.top, 8)
        }
        .padding(.horizontal, 24)
    }

    private var picker: some View {
        ScrollView {
            VStack(spacing: 16) {
                Text("Nereden başlamak istersin?")
                    .font(.title2.weight(.semibold))
                    .multilineTextAlignment(.center)
                Text("Birkaçını seç, hemen listende olsun. Sonra istediğin gibi değiştirebilirsin.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(HabitTemplate.all) { template in
                        let on = picked.contains(template.id)
                        Button {
                            if on { picked.remove(template.id) } else { picked.insert(template.id) }
                        } label: {
                            Label {
                                Text(verbatim: template.name).lineLimit(1).minimumScaleFactor(0.8)
                            } icon: {
                                Image(systemName: on ? "checkmark.circle.fill" : template.icon)
                            }
                            .font(.subheadline.weight(.medium))
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .padding(.horizontal, 12)
                            .background(on ? Color.green.opacity(0.2) : Color.secondary.opacity(0.1),
                                        in: RoundedRectangle(cornerRadius: 12))
                            .foregroundStyle(on ? Color.green : Color.primary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                        .accessibilityIdentifier("introTemplate-\(template.id)")
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 40)
        }
    }

    private func next() {
        if page < pickPage {
            withAnimation { page += 1 }
        } else {
            addPicked()
            onFinish()
        }
    }

    private func finishWithoutHabits() {
        onFinish()
    }

    /// Seçilen şablonlardan alışkanlıkları oluşturur (şablon sırasıyla).
    private func addPicked() {
        let chosen = HabitTemplate.all.filter { picked.contains($0.id) }
        guard !chosen.isEmpty else { return }
        let existing = (try? context.fetch(FetchDescriptor<Habit>())) ?? []
        var order = (existing.map(\.sortOrder).max() ?? -1) + 1
        // iCloud'dan gelmiş aynı adlı alışkanlık varsa ikincisi eklenmez.
        let existingNames = Set(existing.map { $0.name.lowercased() })
        for template in chosen where !existingNames.contains(template.name.lowercased()) {
            let habit = Habit(name: template.name, icon: template.icon)
            habit.kind = template.kind
            if template.kind == .count {
                habit.targetValue = template.countTarget
                habit.unit = template.unit
            }
            habit.dayPart = template.dayPart
            habit.sortOrder = order
            order += 1
            context.insert(habit)
        }
        try? context.save()
        WidgetCenter.shared.reloadAllTimelines()
    }
}
