import SwiftUI
import UIKit

extension Notification.Name {
    /// Notificación push que llegó con la app abierta: se muestra con el aviso propio de TusRecetasMed
    static let avisoEmergente = Notification.Name("avisoEmergente")
}

/// Aviso emergente propio: baja desde arriba con el logo, un rebote y vibración suave.
/// Se toca para cerrarlo o se va solo a los 4,5 segundos.
struct AvisoEmergenteHost: ViewModifier {
    @State private var aviso: (titulo: String, texto: String)?
    @State private var visible = false
    @State private var latido = false
    @State private var cierre: Task<Void, Never>?

    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            if let a = aviso, visible {
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(LinearGradient(colors: [Color(hex: "3F7A4D"), Color(hex: "1F5130")], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 42, height: 42)
                        .overlay(Image(systemName: "plus").font(.system(size: 19, weight: .heavy)).foregroundStyle(.white))
                        .scaleEffect(latido ? 1.08 : 1)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 0) {
                            Text("TusRecetas").foregroundStyle(Color.mediText)
                            Text("Med").foregroundStyle(Color(hex: "5FA86B"))
                            Spacer()
                            Text("ahora").font(.system(size: 11)).foregroundStyle(Color.mediTextMuted)
                        }
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        Text(a.titulo).font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.mediText).lineLimit(1)
                        if !a.texto.isEmpty {
                            Text(a.texto).font(.system(size: 13.5)).foregroundStyle(Color.mediTextSoft).lineLimit(2)
                        }
                    }
                }
                .padding(14)
                .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(alignment: .leading) {
                    // franja coral a la izquierda: sello propio
                    RoundedRectangle(cornerRadius: 2).fill(Color(hex: "F2785C")).frame(width: 4, height: 34).padding(.leading, 5)
                }
                .shadow(color: Color(hex: "1E3A5F").opacity(0.22), radius: 22, y: 10)
                .padding(.horizontal, 12)
                .padding(.top, 6)
                .transition(.move(edge: .top).combined(with: .opacity).combined(with: .scale(scale: 0.92, anchor: .top)))
                .onTapGesture { cerrar() }
                .gesture(DragGesture(minimumDistance: 8).onEnded { v in if v.translation.height < 0 { cerrar() } })
                .zIndex(10)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .avisoEmergente)) { n in
            let t = n.userInfo?["titulo"] as? String ?? "Novedad"
            let x = n.userInfo?["texto"] as? String ?? ""
            mostrar(t, x)
        }
    }

    private func mostrar(_ t: String, _ x: String) {
        cierre?.cancel()
        aviso = (t, x)
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        withAnimation(.spring(response: 0.45, dampingFraction: 0.68)) { visible = true }
        withAnimation(.easeInOut(duration: 0.35).repeatCount(3, autoreverses: true).delay(0.3)) { latido = true }
        cierre = Task {
            try? await Task.sleep(for: .seconds(4.5))
            if !Task.isCancelled { await MainActor.run { cerrar() } }
        }
    }

    private func cerrar() {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { visible = false }
        latido = false
    }
}

extension View {
    func avisoEmergente() -> some View { modifier(AvisoEmergenteHost()) }
}
