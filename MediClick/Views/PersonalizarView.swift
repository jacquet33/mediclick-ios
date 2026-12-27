import SwiftUI
import PhotosUI

/// "Personalizá tu app": foto o logo y colores del consultorio.
/// Lo mismo se ve en la app, en el portal web y en la página de turnos de los pacientes.
struct PersonalizarView: View {
    @Environment(AuthManager.self) private var auth
    @Environment(\.dismiss) private var dismiss
    @State private var item: PhotosPickerItem?
    @State private var primario: Color = TemaApp.shared.primario
    @State private var fondo: Color = TemaApp.shared.fondo
    @State private var elegida: String? = TemaApp.shared.primarioHex
    @State private var guardando = false
    @State private var aviso: String?
    var alTerminar: (() -> Void)? = nil

    var body: some View {
        ZStack {
            fondo.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    vistaPrevia
                    seccionFoto
                    seccionColores
                    if let aviso {
                        Text(aviso).font(.footnote).foregroundStyle(Color.mediTextSoft).multilineTextAlignment(.center)
                    }
                    Button {
                        Task { await guardar() }
                    } label: {
                        if guardando { ProgressView().tint(.white) } else { Text(alTerminar == nil ? "Guardar" : "Guardar y seguir") }
                    }
                    .buttonStyle(MediButtonStyle())
                    .disabled(guardando)
                    Text("Tus pacientes ven la misma foto y los mismos colores en tu página de turnos.")
                        .font(.caption).foregroundStyle(Color.mediTextMuted).multilineTextAlignment(.center)
                }
                .padding(20)
            }
        }
        .navigationTitle("Personalizá tu app")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: item) { _, it in
            Task {
                if let d = try? await it?.loadTransferable(type: Data.self) {
                    await MainActor.run { auth.saveProfileImage(d); aviso = "✓ Foto actualizada" }
                }
            }
        }
    }

    // Mini inicio con los colores elegidos
    private var vistaPrevia: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Buen día,").font(.mediCaption(13)).foregroundStyle(.white.opacity(0.85))
                    Text(auth.firstName.isEmpty ? "Hola" : auth.firstName).font(.mediTitle(22)).foregroundStyle(.white)
                }
                Spacer()
                fotoCirculo(44)
            }
            HStack(spacing: 8) {
                ForEach(["8 turnos", "5 confirmados", "2 en sala"], id: \.self) { t in
                    Text(t).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 9).padding(.vertical, 5)
                        .background(.white.opacity(0.18), in: Capsule())
                }
            }
        }
        .padding(18)
        .background(LinearGradient(colors: [claro(primario), primario, oscuro(primario)], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: primario.opacity(0.3), radius: 16, y: 8)
        .animation(.snappy, value: elegida)
    }

    private var seccionFoto: some View {
        HStack(spacing: 14) {
            fotoCirculo(64)
            VStack(alignment: .leading, spacing: 4) {
                Text("Tu foto o el logo del consultorio").font(.mediHeadline(15)).foregroundStyle(Color.mediText)
                PhotosPicker(selection: $item, matching: .images) {
                    Label(auth.loadProfileImage() == nil ? "Elegir imagen" : "Cambiar imagen", systemImage: "photo")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(primario)
                }
            }
            Spacer()
        }
        .mediElevated(padding: 16)
    }

    private var seccionColores: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Colores").font(.mediHeadline(15)).foregroundStyle(Color.mediText)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 74), spacing: 10)], spacing: 10) {
                ForEach(TemaApp.paletas, id: \.self) { p in
                    Button {
                        elegida = p.primario
                        primario = Color(hex: p.primario ?? "1E3A5F")
                        fondo = Color(hex: p.fondo ?? "F5F7FB")
                    } label: {
                        VStack(spacing: 6) {
                            ZStack {
                                Circle().fill(Color(hex: p.fondo ?? "F5F7FB")).frame(width: 40, height: 40)
                                Circle().fill(Color(hex: p.primario ?? "1E3A5F")).frame(width: 26, height: 26)
                            }
                            .overlay(Circle().stroke(elegida == p.primario ? Color.mediText : Color.mediBorder, lineWidth: elegida == p.primario ? 2.5 : 1))
                            Text(p.nombre).font(.system(size: 10.5, weight: .medium)).foregroundStyle(Color.mediTextSoft).lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            Divider()
            ColorPicker("Color de tu marca", selection: $primario, supportsOpacity: false)
                .onChange(of: primario) { _, c in if let h = hex(c), h != "1E3A5F" { elegida = h } }
            ColorPicker("Fondo", selection: $fondo, supportsOpacity: false)
        }
        .font(.subheadline)
        .mediElevated(padding: 16)
    }

    @ViewBuilder private func fotoCirculo(_ t: CGFloat) -> some View {
        if let d = auth.loadProfileImage(), let ui = UIImage(data: d) {
            Image(uiImage: ui).resizable().scaledToFill().frame(width: t, height: t).clipShape(Circle())
                .overlay(Circle().stroke(.white.opacity(0.6), lineWidth: 2))
        } else {
            MediAvatar(name: auth.fullName.isEmpty ? "Doctor" : auth.fullName, size: t)
        }
    }

    private func hex(_ c: Color) -> String? {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard UIColor(c).getRed(&r, green: &g, blue: &b, alpha: &a) else { return nil }
        return String(format: "%02X%02X%02X", Int(round(max(0, min(1, r)) * 255)), Int(round(max(0, min(1, g)) * 255)), Int(round(max(0, min(1, b)) * 255)))
    }
    private func claro(_ c: Color) -> Color { Color(uiColor: UIColor(c).ajustar(brillo: 1.25, saturacion: 0.8)) }
    private func oscuro(_ c: Color) -> Color { Color(uiColor: UIColor(c).ajustar(brillo: 0.72)) }

    private func guardar() async {
        guardando = true; defer { guardando = false }
        // La paleta de TusRecetasMed se guarda como "sin personalizar"
        let p = (elegida == nil || hex(primario) == "1E3A5F") ? nil : hex(primario)
        if let e = await TemaApp.shared.guardar(primario: p, fondo: hex(fondo)) { aviso = e; return }
        aviso = "✓ Listo. Tu app ya tiene tus colores."
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        if let alTerminar { alTerminar() }
    }
}
