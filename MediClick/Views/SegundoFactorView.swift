import SwiftUI

/// Doble factor para recetar (Disp. 1/2025 DNSISA). Cuando el servidor responde 428 "segundo_factor",
/// el cliente HTTP pide el código acá y reintenta. La sesión se guarda en el llavero y el servidor
/// la cierra tras 30 minutos sin uso.
@MainActor
final class SegundoFactorCenter: ObservableObject {
    static let shared = SegundoFactorCenter()
    nonisolated static let clave = "segundo_factor"

    @Published var visible = false
    private var esperando: [CheckedContinuation<Bool, Never>] = []

    /// Muestra la hoja y espera a que el médico confirme (true) o cancele (false)
    func pedir() async -> Bool {
        await withCheckedContinuation { c in
            esperando.append(c)
            visible = true
        }
    }

    func terminar(_ ok: Bool) {
        visible = false
        let lista = esperando
        esperando = []
        lista.forEach { $0.resume(returning: ok) }
    }

    nonisolated static func cerrarSesion() {
        KeychainHelper.delete(key: clave)
    }
}

struct SegundoFactorSheet: View {
    @ObservedObject var center = SegundoFactorCenter.shared
    @State private var codigo = ""
    @State private var estado: Estado?
    @State private var error: String?
    @State private var enviando = false
    @State private var verificando = false
    @FocusState private var foco: Bool

    struct Estado: Decodable { let totpActivo: Bool; let email: String?; let inactividadMin: Int? }
    struct Verificado: Decodable { let sesion: String }
    struct Codigo: Encodable { let codigo: String }

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(Color.mediPrimary)
                    .padding(.top, 12)
                Text("Confirmá que sos vos")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                Text(estado?.totpActivo == true
                     ? "Ingresá el código de 6 números de tu app de autenticación."
                     : "Te mandamos un código a \(estado?.email ?? "tu email"). Vale 10 minutos.")
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)

                TextField("000000", text: $codigo)
                    .keyboardType(.numberPad)
                    .textContentType(.oneTimeCode)
                    .font(.system(size: 30, weight: .semibold, design: .monospaced))
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 12)
                    .background(Color.mediSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.mediBorder, lineWidth: 1))
                    .focused($foco)
                    .onChange(of: codigo) { _, v in
                        let d = String(v.filter(\.isNumber).prefix(6))
                        if d != v { codigo = d }
                        if d.count == 6 { Task { await verificar() } }
                    }
                    .padding(.horizontal, 32)
                    .accessibilityLabel("Código de verificación")

                if let error {
                    Text(error).font(.system(size: 14)).foregroundStyle(.red).multilineTextAlignment(.center).padding(.horizontal)
                }

                Button {
                    Task { await verificar() }
                } label: {
                    if verificando { ProgressView().tint(.white) } else { Text("Confirmar").font(.system(size: 17, weight: .semibold)) }
                }
                .buttonStyle(MediButtonStyle())
                .disabled(codigo.count != 6 || verificando)
                .padding(.horizontal, 32)

                Button(estado?.totpActivo == true ? "Mandame un código por mail" : "Reenviar código") {
                    Task { await mandar() }
                }
                .font(.system(size: 15))
                .disabled(enviando)

                Text("La sesión para recetar se cierra sola tras \(estado?.inactividadMin ?? 30) minutos sin uso.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                Spacer()
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { center.terminar(false) }
                }
            }
        }
        .task { await cargar() }
        .interactiveDismissDisabled()
    }

    private func cargar() async {
        codigo = ""; error = nil
        estado = try? await APIClient.shared.get("/api/v1/segundo-factor")
        if estado?.totpActivo != true { await mandar() }
        foco = true
    }

    private func mandar() async {
        enviando = true
        defer { enviando = false }
        do {
            let _: EmptyResponse = try await APIClient.shared.post("/api/v1/segundo-factor/codigo")
            error = nil
        } catch {
            self.error = (error as? LocalizedError)?.errorDescription ?? "No se pudo mandar el código"
        }
    }

    private func verificar() async {
        guard codigo.count == 6, !verificando else { return }
        verificando = true
        defer { verificando = false }
        do {
            let r: Verificado = try await APIClient.shared.post("/api/v1/segundo-factor/verificar", body: Codigo(codigo: codigo))
            KeychainHelper.save(key: SegundoFactorCenter.clave, value: r.sesion)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            center.terminar(true)
        } catch {
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            codigo = ""
            self.error = (error as? LocalizedError)?.errorDescription ?? "El código no es correcto"
        }
    }
}
