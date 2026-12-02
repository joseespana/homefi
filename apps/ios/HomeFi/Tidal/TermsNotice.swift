import SwiftUI

/// The personal-use notice and its "I understand and accept" box, shown before connecting Tidal
/// (the sign-in card and, once, to accounts signed in before the notice existed).
/// Same text and version as Android (`tidal_terms`, `TIDAL_TERMS_VERSION`).
struct TermsNotice: View {
    @Binding var checked: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView {
                Text("HomeFi is an independent project, not affiliated with or endorsed by TIDAL. It requires your own paid TIDAL subscription. It is for personal, non-commercial use only: listening to and keeping copies, for yourself and on your own devices, of music your subscription gives you access to. Do not share, sell, upload or distribute the files, and do not use them in public or commercial settings. You are responsible for complying with TIDAL's terms and your country's copyright laws. If you cancel your subscription, delete what you downloaded.", tableName: "Browse")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            }
            .frame(maxHeight: 220)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))

            // the whole row toggles it; the box itself only shows the state
            Button {
                checked.toggle()
                Haptics.selection()
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: checked ? "checkmark.square.fill" : "square")
                        .font(.title3)
                        .foregroundStyle(checked ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    Text("I understand and accept", tableName: "Browse").foregroundStyle(.primary)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(checked ? [.isSelected] : [])
        }
    }
}

/// Signed in before the notice existed (or before its text changed): accept it to keep going, or
/// sign out. Nothing is lost either way; the library and downloads stay.
struct TermsDialog: View {
    @Environment(TidalStore.self) private var tidal
    @State private var checked = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    TermsNotice(checked: $checked)
                    Button {
                        tidal.acceptTerms()
                    } label: {
                        Text("Continue", tableName: "Browse").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(!checked)
                    LoadingButton(role: .destructive) {
                        await tidal.logout()
                    } label: {
                        Text("Sign out of Tidal", tableName: "Browse").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }
                .padding()
            }
            .navigationTitle(Text("Before you keep using Tidal", tableName: "Browse"))
            .navigationBarTitleDisplayMode(.inline)
        }
        .interactiveDismissDisabled()
    }
}

extension View {
    /// Asks an account signed in before the notice existed to accept it (Android's `TermsDialog` in
    /// the root). Put on the root view; it covers everything until the user accepts or signs out.
    func tidalTermsGate() -> some View { modifier(TermsGate()) }
}

private struct TermsGate: ViewModifier {
    @Environment(TidalStore.self) private var tidal

    func body(content: Content) -> some View {
        content.sheet(isPresented: Binding(
            get: { tidal.account != nil && !tidal.termsAccepted },
            set: { _ in }
        )) {
            TermsDialog()
        }
    }
}
