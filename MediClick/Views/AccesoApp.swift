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
    @State private var confirmarBaja = false
    @State private var dandoDeBaja = false
    @State private var errorBaja: String?

    var body: some View {
        ZStack {
            MediBackground()
            VStack(spacing: 18) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 54))
                    .foregroundStyle(LinearGradient.medi([.mediCyan, .mediSky]))
                    .symbolEffect(.bounce, value: revisando)
                Text(matricula ? "Tu cuenta está bloqueada hasta verificar tu matrícula" : "Tu cuenta no está activa")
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
                    if revisando { ProgressView().tint(.white) } else { Label("Revisar de nuevo", systemImage: "arrow.clockwise") }
                }
                .buttonStyle(MediButtonStyle())
                Button("Cerrar sesión", action: salir)
                    .buttonStyle(MediButtonStyle(isSecondary: true))
                // También con la cuenta bloqueada se tiene que poder eliminar (App Store 5.1.1)
                Button(role: .destructive) { confirmarBaja = true } label: {
                    if dandoDeBaja { ProgressView() } else {
                        Text("Eliminar mi cuenta").font(.system(size: 14, weight: .medium)).foregroundStyle(Color.mediDanger)
                    }
                }
                .buttonStyle(.borderless)
                .disabled(dandoDeBaja)
                if let e = errorBaja {
                    Text(e).font(.caption).foregroundStyle(Color.mediDanger).multilineTextAlignment(.center)
                }
                EnlacesLegales()
            }
            .padding(28)
            .mediAparecer(0)
        }
        .alert("¿Eliminar tu cuenta?", isPresented: $confirmarBaja) {
            Button("Eliminar cuenta", role: .destructive) { Task { await eliminarCuenta() } }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Vas a perder el acceso y tu agenda online se desactiva. Si emitiste historias clínicas, se conservan de forma segura por la Ley 26.529.")
        }
    }

    @MainActor
    private func eliminarCuenta() async {
        struct Req: Encodable { let motivo: String }
        struct Resp: Decodable { let ok: Bool? }
        dandoDeBaja = true
        errorBaja = nil
        defer { dandoDeBaja = false }
        do {
            let _: Resp = try await APIClient.shared.post("/api/v1/profile/eliminar-cuenta", body: Req(motivo: "Pedido desde la app de iOS"))
            salir()
        } catch {
            errorBaja = (error as? LocalizedError)?.errorDescription ?? "No se pudo eliminar la cuenta. Escribinos a support@tusrecetasmed.com."
        }
    }
}
