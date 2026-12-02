import SwiftUI

extension View {
    /// iPad gibi geniş ekranlarda listeyi okunur bir genişlikte ortalar;
    /// iPhone'da (dar ekran) hiçbir şey değiştirmez.
    func readableWidth(_ maxWidth: CGFloat = 720) -> some View {
        modifier(ReadableWidth(maxWidth: maxWidth))
    }
}

private struct ReadableWidth: ViewModifier {
    let maxWidth: CGFloat
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        Group {
            // Dar ekranda kenar boşluğuna hiç dokunulmaz: 0 vermek bile listenin
            // yuvarlak köşeli kart görünümünü bozup kenardan kenara yayıyor.
            if let inset {
                content.contentMargins(.horizontal, inset, for: .scrollContent)
            } else {
                content
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    private var inset: CGFloat? {
        guard sizeClass == .regular, width > maxWidth else { return nil }
        return (width - maxWidth) / 2
    }
}
