import SwiftUI

/// La app es solo para cuentas con plan pago: el alta y el pago se hacen en la web.
/// Consulta GET /api/v1/app/acceso al abrir y cada vez que la app vuelve a primer plano.
struct AccesoApp<Contenido: View>: View {
    @Environment(AuthManager.self) private var auth
    @Environment(\.scenePhase) private var fase
    @ViewBuilder var contenido: () -> Contenido

    private enum Estado: Equatable { case revisando, permitido, bloqueado(String, matricula: Bool) }
    @State private var estado: Estado = UserDefaults.standard.bool(forKey: "app_acceso_ok") ? .permitido : .revisando

    private struct Resp: Decodable { let permitido: Bool; let motivo: String?; let code: String?; let diasPrueba: Int? }

    var body: some View {
        Group {
            switch estado {
            case .permitido: contenido()
            case .revisando:
                MarcaAnimada()
            case .bloqueado(let motivo, let matricula):
                SinPlanView(motivo: motivo, matricula: matricula) { await revisar() } salir: { auth.logout() }
            }
        }
        .task { await revisar() }
        .onChange(of: fase) { _, f in if f == .active { Task { await revisar() } } }
    }

    @MainActor
    private func revisar() async {
        do {
            let r: Resp = try await APIClient.shared.get("/api/v1/app/acceso")
            UserDefaults.standard.set(r.permitido, forKey: "app_acceso_ok")
            UserDefaults.standard.set(r.diasPrueba ?? 0, forKey: "dias_prueba")
            if r.permitido {
                // Foto y colores del consultorio, por si se cambiaron en la web
                Task { await auth.refrescarFoto() }
                Task { await TemaApp.shared.cargar() }
            }
            withAnimation(.snappy) {
                estado = r.permitido ? .permitido : .bloqueado(r.motivo ?? "Tu cuenta no tiene un plan activo.", matricula: r.code == "matricula_en_revision")
            }
        } catch {
            // Sin conexión: si ya estaba habilitada se sigue usando; si no, se muestra el aviso
            if estado == .revisando { estado = .bloqueado("No pudimos verificar tu plan. Revisá tu conexión e intentá de nuevo.", matricula: false) }
        }
    }
}

private struct SinPlanView: View {
    let motivo: String
    let matricula: Bool
    let reintentar: () async -> Void
    let salir: () -> Void
    @State private var revisando = false

    var body: some View {
        ZStack {
            MediBackground()
            VStack(spacing: 18) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 54))
                    .foregroundStyle(LinearGradient.medi([.mediCyan, .mediSky]))
                    .symbolEffect(.bounce, value: revisando)
                Text(matricula ? "Tu cuenta está bloqueada hasta verificar tu matrícula" : "Activá tu plan para usar la app")
                    .font(.mediHeadline(20))
                    .foregroundStyle(Color.mediText)
                    .multilineTextAlignment(.center)
                Text(motivo)
                    .font(.mediCaption(15))
                    .foregroundStyle(Color.mediTextSoft)
                    .multilineTextAlignment(.center)
                Button {
                    Task { revisando = true; await reintentar(); revisando = false }
                } label: {
                    if revisando { ProgressView().tint(.white) } else { Label(matricula ? "Revisar de nuevo" : "Ya lo activé, revisar de nuevo", systemImage: "arrow.clockwise") }
                }
                .buttonStyle(MediButtonStyle())
                Button("Cerrar sesión", action: salir)
                    .buttonStyle(MediButtonStyle(isSecondary: true))
            }
            .padding(28)
            .mediAparecer(0)
        }
    }
}
