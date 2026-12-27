import SwiftUI

/// Se muestra una vez, apenas el profesional crea su cuenta desde la app:
/// en 3 pasos deja el consultorio listo para recibir turnos.
struct PrimerosPasosView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("pp_personalizar") private var hechoPersonalizar = false
    @AppStorage("pp_horarios") private var hechoHorarios = false
    @AppStorage("pp_link") private var hechoLink = false
    @State private var abrir: Paso?

    enum Paso: String, Identifiable { case personalizar, horarios, link; var id: String { rawValue } }

    var body: some View {
        NavigationStack {
            ZStack {
                MediBackground()
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        VStack(spacing: 8) {
                            Text("🎁 7 días gratis").font(.system(size: 13, weight: .bold))
                                .padding(.horizontal, 12).padding(.vertical, 6)
                                .background(Color.mediCyan.opacity(0.15), in: Capsule()).foregroundStyle(Color.mediCyan)
                            Text("¡Bienvenido/a! Dejemos tu consultorio listo").font(.mediTitle(22)).foregroundStyle(Color.mediText)
                                .multilineTextAlignment(.center)
                            Text("Ya creamos tu agenda y tu página de turnos. Son 3 pasos de un minuto.")
                                .font(.subheadline).foregroundStyle(Color.mediTextSoft).multilineTextAlignment(.center)
                        }
                        .padding(.bottom, 6)
                        fila(.personalizar, "paintpalette.fill", "Tu foto y tus colores", "Así te ven tus pacientes", hechoPersonalizar)
                        fila(.horarios, "clock.fill", "Tus horarios de atención", "Días, horas y duración de cada turno", hechoHorarios)
                        fila(.link, "link", "Tu link de turnos", "Compartilo en Instagram o WhatsApp", hechoLink)
                        Button(listo ? "¡Listo, empezar!" : "Lo hago después") { dismiss() }
                            .buttonStyle(MediButtonStyle(isSecondary: !listo))
                            .padding(.top, 8)
                    }
                    .padding(20)
                }
            }
            .sheet(item: $abrir) { p in
                switch p {
                case .personalizar:
                    NavigationStack { PersonalizarView(alTerminar: { hechoPersonalizar = true; abrir = nil }) }
                case .horarios:
                    ScheduleView().onDisappear { hechoHorarios = true }
                case .link:
                    BookingSettingsView().onDisappear { hechoLink = true }
                }
            }
        }
    }

    private var listo: Bool { hechoPersonalizar && hechoHorarios && hechoLink }

    private func fila(_ p: Paso, _ icono: String, _ titulo: String, _ sub: String, _ hecho: Bool) -> some View {
        Button { abrir = p } label: {
            HStack(spacing: 14) {
                Image(systemName: hecho ? "checkmark" : icono)
                    .font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(hecho ? AnyShapeStyle(Color.mediSuccess) : AnyShapeStyle(LinearGradient.mediHero),
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(titulo).font(.mediHeadline(16)).foregroundStyle(Color.mediText)
                    Text(sub).font(.caption).foregroundStyle(Color.mediTextSoft)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(Color.mediTextMuted)
            }
            .mediElevated(padding: 16)
        }
        .buttonStyle(MediPressStyle())
    }
}

/// Cartel chico en Inicio durante la prueba gratis (sin precios ni links de pago)
struct AvisoPrueba: View {
    @AppStorage("dias_prueba") private var dias = 0
    var body: some View {
        if dias > 0 {
            HStack(spacing: 10) {
                Text("🎁").font(.system(size: 20))
                VStack(alignment: .leading, spacing: 1) {
                    Text("Prueba gratis de 7 días").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.mediText)
                    Text(dias == 1 ? "Te queda 1 día para usar todo sin cargo." : "Te quedan \(dias) días para usar todo sin cargo.")
                        .font(.caption).foregroundStyle(Color.mediTextSoft)
                }
                Spacer()
            }
            .padding(14)
            .background(Color.mediCyan.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.mediCyan.opacity(0.35), lineWidth: 1))
        }
    }
}
