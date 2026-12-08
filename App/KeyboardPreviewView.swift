import SwiftUI

/// Demo-only screen (launch argument -demoKeyboard) that shows the ClipVault keyboard UI
/// inside the app, so it can be screenshotted on a simulator.
struct KeyboardPreviewView: View {
    @ObservedObject var store: ClipStore
    @StateObject private var model: KeyboardModel
    @State private var typed = ""

    init(store: ClipStore) {
        self.store = store
        let m = KeyboardModel(store: store)
        m.hasFullAccess = true
        m.showGlobe = false
        _model = StateObject(wrappedValue: m)
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Tin nhắn").font(.headline)
                Text(typed.isEmpty ? "Bấm vào một mục bên dưới để chèn…" : typed)
                    .foregroundStyle(typed.isEmpty ? .secondary : .primary)
                    .frame(maxWidth: .infinity, minHeight: 80, alignment: .topLeading)
                    .padding(10)
                    .background(Color(UIColor.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityIdentifier("typedText")
            }
            .padding()
            Spacer()
            KeyboardView(model: model, store: store, actions: KeyboardActions(
                insert: { typed += $0 },
                copyItem: { _ in },
                deleteBackward: { if !typed.isEmpty { typed.removeLast() } },
                newline: { typed += "\n" },
                space: { typed += " " }
            ))
            .frame(height: 290)
            .background(Color(UIColor.systemGray5))
        }
    }
}
