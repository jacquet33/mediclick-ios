import SwiftUI

/// Términos y privacidad, accesibles desde el login, el alta y "Más".
struct EnlacesLegales: View {
    var body: some View {
        HStack(spacing: 16) {
            Link("Términos", destination: URL(string: "\(APIConfig.baseURL)/terminos.html")!)
            Link("Privacidad", destination: URL(string: "\(APIConfig.baseURL)/privacidad.html")!)
        }
        .font(.footnote.weight(.medium))
        .tint(Color.mediPrimary)
    }
}
