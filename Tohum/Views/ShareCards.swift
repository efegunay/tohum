import SwiftUI
import UniformTypeIdentifiers

/// Paylaşılabilir kart: görüntü yalnızca paylaşma anında çizilir.
struct ShareCard: Transferable {
    let render: @MainActor @Sendable () -> UIImage?

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { card in
            let image = await MainActor.run { card.render() }
            guard let data = image?.pngData() else { throw CocoaError(.fileWriteUnknown) }
            return data
        }
        .suggestedFileName("Tohum.png")
    }

    @MainActor
    static func image<Content: View>(of content: Content) -> UIImage? {
        let renderer = ImageRenderer(content: content)
        renderer.scale = 3
        return renderer.uiImage
    }
}

/// Kartların ortak zemini: uygulama ikonuyla aynı yeşil.
private struct CardBackground: View {
    var body: some View {
        LinearGradient(
            colors: [Color(red: 0.24, green: 0.66, blue: 0.40), Color(red: 0.10, green: 0.42, blue: 0.28)],
            startPoint: .topLeading, endPoint: .bottomTrailing
        )
    }
}

private struct CardFooter: View {
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "leaf.fill")
            Text(verbatim: "Tohum")
        }
        .font(.system(size: 15, weight: .semibold, design: .rounded))
        .foregroundStyle(.white.opacity(0.85))
    }
}

/// Bir alışkanlığın serisini gösteren kare kart.
struct StreakCardView: View {
    let name: String
    let icon: String
    let streak: Int
    let longest: Int
    var isQuit = false

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 72, height: 72)
                .background(.white.opacity(0.18), in: Circle())
            Text(verbatim: name)
                .font(.system(size: 22, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(2)
                .multilineTextAlignment(.center)
            Text(verbatim: "\(streak)")
                .font(.system(size: 96, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
            Text(isQuit ? "gündür uzak duruyorum" : "günlük seri")
                .font(.system(size: 20, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.9))
            if longest > streak {
                Text("En uzun seri: \(longest) gün")
                    .font(.system(size: 15, design: .rounded))
                    .foregroundStyle(.white.opacity(0.75))
            }
            Spacer(minLength: 0)
            CardFooter()
        }
        .padding(28)
        .frame(width: 360, height: 450)
        .background(CardBackground())
    }
}

/// Yıl özetinin paylaşım kartı.
struct YearCardView: View {
    let review: YearReview

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(verbatim: "\(review.year)")
                .font(.system(size: 64, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text("Yılım, Tohum'da")
                .font(.system(size: 20, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.9))

            VStack(alignment: .leading, spacing: 12) {
                line("checkmark.circle.fill", Text("\(review.totalCompletions) kez işaretledim"))
                line("calendar", Text("\(review.activeDays) gün en az bir alışkanlık yaptım"))
                if review.bestStreak > 1 {
                    line("flame.fill", Text("En uzun serim \(review.bestStreak) gün"))
                }
                if let habit = review.topHabit {
                    line(review.topHabitIcon ?? "star.fill", Text("En çok: \(habit)"))
                }
                if review.focusMinutes > 0 {
                    line("timer", Text("\(FocusSummary.durationText(minutes: review.focusMinutes)) odaklandım"))
                }
                if review.journalEntries > 0 {
                    line("book.fill", Text("\(review.journalEntries) gün günlük yazdım"))
                }
            }
            .padding(.top, 8)
            Spacer(minLength: 0)
            CardFooter()
        }
        .padding(28)
        .frame(width: 360, height: 450, alignment: .leading)
        .background(CardBackground())
    }

    private func line(_ symbol: String, _ text: Text) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol)
                .frame(width: 22)
            text
        }
        .font(.system(size: 17, weight: .medium, design: .rounded))
        .foregroundStyle(.white)
    }
}
