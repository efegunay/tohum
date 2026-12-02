import SwiftUI

/// İlk açılıştaki kısa tanıtım: üç sayfa, hesap yok, istenirse hemen atlanır.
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
        return !UserDefaults.standard.bool(forKey: defaultsKey)
    }

    let onFinish: () -> Void
    @State private var page = 0

    private struct Page {
        let symbol: String
        let title: LocalizedStringKey
        let text: LocalizedStringKey
    }

    private let pages = [
        Page(symbol: "leaf.fill", title: "Tohum'a hoş geldin",
             text: "Küçük alışkanlıklar ek, her gün işaretle, serinin büyümesini izle."),
        Page(symbol: "book.fill", title: "Günlük ve odak",
             text: "Gününü birkaç cümleyle yaz, ruh halini işaretle, odak sayacıyla bir işe dal."),
        Page(symbol: "lock.fill", title: "Verin sende kalır",
             text: "Hesap yok, abonelik yok. Her şey telefonunda ve kendi iCloud hesabında durur."),
    ]

    var body: some View {
        VStack(spacing: 24) {
            HStack {
                Spacer()
                Button("Atla", action: onFinish)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("introSkip")
            }
            TabView(selection: $page) {
                ForEach(Array(pages.enumerated()), id: \.offset) { index, item in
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
                    }
                    .padding(.horizontal, 32)
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))

            Button {
                if page < pages.count - 1 {
                    withAnimation { page += 1 }
                } else {
                    onFinish()
                }
            } label: {
                (page < pages.count - 1 ? Text("Devam") : Text("Başla"))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.green)
            .controlSize(.large)
            .accessibilityIdentifier("introNext")
        }
        .padding(24)
    }
}
