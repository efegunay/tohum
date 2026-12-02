import SwiftUI
import UIKit

extension View {
    /// Klavyenin üstüne "klavyeyi kapat" düğmesi koyar.
    /// Sayı klavyesinde (decimalPad) "Return" tuşu olmadığından bu düğme olmadan klavye kapanmaz.
    /// Kaydırınca kapanma bilerek eklenmedi: form bir alana kendiliğinden kaydırınca klavye de kapanıyordu.
    func keyboardDismissable() -> some View {
        toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button {
                        UIApplication.shared.sendAction(
                            #selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    } label: {
                        Image(systemName: "keyboard.chevron.compact.down")
                    }
                    .accessibilityLabel(Text("Klavyeyi kapat"))
                    .accessibilityIdentifier("dismissKeyboard")
                }
            }
    }
}
