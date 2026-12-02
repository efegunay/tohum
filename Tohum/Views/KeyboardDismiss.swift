import SwiftUI
import UIKit

extension View {
    /// Klavyeyi kapatmanın iki yolu: formu aşağı kaydırmak ve klavyenin üstündeki düğme.
    /// Sayı klavyesinde (decimalPad) "Return" tuşu olmadığından bu düğme olmadan klavye kapanmaz.
    func keyboardDismissable() -> some View {
        scrollDismissesKeyboard(.interactively)
            .toolbar {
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
