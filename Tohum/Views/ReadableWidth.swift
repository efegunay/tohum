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
        content
            .contentMargins(.horizontal, inset, for: .scrollContent)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    /// Dar ekranda 0: sistemin kendi kenar boşluğuna yalnızca fazladan boşluk eklenir.
    private var inset: CGFloat {
        guard sizeClass == .regular, width > maxWidth else { return 0 }
        return (width - maxWidth) / 2
    }
}
