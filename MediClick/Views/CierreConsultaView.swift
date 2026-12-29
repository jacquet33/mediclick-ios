import SwiftUI

/// Cierre de la consulta: lo que vimos, indicaciones y próximo control.
/// El paciente recibe por WhatsApp un aviso con link al resumen (sin datos de salud en el mensaje),
/// a los días un "¿cómo seguís?" y, antes del control, un aviso para reservar.
struct CierreConsultaView: View {
    let appointmentId: String
    var nombre: String = ""
    var onDone: (Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var cargando = true
    @State private var datos: Datos?
    @State private var loQueVimos = ""
    @State private var indicaciones = ""
    @State private var control: Date? = nil
    @State private var enviar = true
    @State private var consentimiento = false
    @State private var telefono = ""
    @State private var recordar: Int = 0
    @State private var guardando = false
    @State private var error: String?

    struct Config: Decodable { let activo: Bool?; let seguimientoDias: Int?; let controlAvisoDias: Int?; let whatsappConectado: Bool? }
    struct Previo: Decodable { let loQueVimos: String?; let indicaciones: String?; let controlFecha: String?; let resumenEnviadoAt: String?; let vistoAt: String? }
    struct Datos: Decodable { let paciente: String?; let telefono: String?; let consentimiento: Bool; let consentimientoOrigen: String?; let config: Config; let seguimiento: Previo? }
    struct Resultado: Decodable { let ok: Bool?; let resumenEnviado: Bool?; let error: String? }
    struct Cuerpo: Encodable {
        let loQueVimos: String; let indicaciones: String; let controlFecha: String?
        let enviar: Bool; let consentimiento: Bool; let telefono: String?; let recordarEnDias: Int?
    }

    private static let iso: DateFormatter = { let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f }()
    private let opciones: [(String, Int?)] = [("Sin control", nil), ("1 mes", 30), ("3 meses", 90), ("6 meses", 180), ("1 año", 365)]

    private var yaEnviado: Bool { datos?.seguimiento?.resumenEnviadoAt != nil }
    private var puedeEnviar: Bool { (datos?.config.whatsappConectado ?? false) && (datos?.config.activo ?? true) }
    private var vacio: Bool { loQueVimos.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && indicaciones.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && control == nil }

    var body: some View {
        NavigationStack {
            Group {
                if cargando {
                    ProgressView().tint(.mediTeal).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if datos == nil {
                    // Sin los datos del turno no se muestra el formulario: guardarlo vacío pisaría un resumen ya cargado
                    VStack(spacing: 14) {
                        Text(error ?? "No pudimos cargar la consulta").font(.system(size: 15)).foregroundStyle(Color.mediTextSoft).multilineTextAlignment(.center)
                        Button("Reintentar") { cargando = true; error = nil; Task { await cargar() } }.buttonStyle(MediButtonStyle())
                    }
                    .padding(28).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    formulario
                }
            }
            .background(Color.mediBg.ignoresSafeArea())
            .navigationTitle("Cerrar consulta")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss(); onDone(false) } }
            }
        }
        .task { await cargar() }
    }

    private var formulario: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(datos?.paciente ?? nombre).font(.system(size: 22, weight: .semibold)).foregroundStyle(Color.mediText)
                    Text("El paciente recibe por WhatsApp un aviso con un link al resumen. Los datos de salud no van en el mensaje.")
                        .font(.system(size: 13)).foregroundStyle(Color.mediTextSoft)
                }
                .mediAparecer(0)

                campo("Lo que vimos", texto: $loQueVimos, placeholder: "Ej.: Control de presión. Valores en rango, buena evolución.", alto: 80).mediAparecer(1)
                campo("Indicaciones", texto: $indicaciones, placeholder: "Ej.: Seguir con enalapril 10 mg cada 12 h. Volver antes si hay dolor de cabeza fuerte.", alto: 110).mediAparecer(2)

                VStack(alignment: .leading, spacing: 8) {
                    etiqueta("Próximo control")
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(opciones, id: \.0) { op in
                                let activo = op.1 == nil ? control == nil : control.map { abs($0.timeIntervalSince(enDias(op.1!))) < 86400 } ?? false
                                Button {
                                    withAnimation(.snappy) { control = op.1.map(enDias) }
                                    UISelectionFeedbackGenerator().selectionChanged()
                                } label: {
                                    Text(op.0).font(.system(size: 13, weight: .semibold))
                                        .padding(.horizontal, 14).padding(.vertical, 8)
                                        .background(activo ? Color.mediPrimary : Color.mediSurface)
                                        .foregroundStyle(activo ? Color.white : Color.mediTextSoft)
                                        .clipShape(Capsule())
                                        .overlay(Capsule().stroke(Color.mediBorder.opacity(activo ? 0 : 0.6), lineWidth: 1))
                                }
                                .buttonStyle(MediPressStyle())
                            }
                        }
                    }
                    if let c = control {
                        DatePicker("Fecha", selection: Binding(get: { c }, set: { control = $0 }), in: Date().addingTimeInterval(86400)..., displayedComponents: .date)
                            .environment(\.locale, Locale(identifier: "es_AR"))
                            .font(.system(size: 14))
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .mediAparecer(3)

                VStack(alignment: .leading, spacing: 8) {
                    etiqueta("Avisarme si no vuelve")
                    Picker("Avisarme si no vuelve", selection: $recordar) {
                        Text("No").tag(0); Text("1 mes").tag(30); Text("3 meses").tag(90); Text("6 meses").tag(180)
                    }
                    .pickerStyle(.segmented)
                    if recordar > 0 {
                        Text("Si en ese tiempo no saca turno ni te escribe, te llega una notificación.").font(.system(size: 12)).foregroundStyle(Color.mediTextMuted)
                    }
                }
                .mediAparecer(4)

                whatsapp.mediAparecer(5)

                if let error {
                    Text(error).font(.system(size: 13)).foregroundStyle(Color.mediDanger)
                        .transition(.opacity)
                }

                VStack(spacing: 10) {
                    Button { Task { await guardar(conEnvio: true) } } label: {
                        HStack { if guardando { ProgressView().tint(.white) }; Text(yaEnviado ? "Guardar cambios" : (puedeEnviar && enviar ? "Finalizar y enviar" : "Finalizar consulta")) }
                    }
                    .buttonStyle(MediButtonStyle(colors: [.mediSuccess]))
                    .disabled(guardando)
                    if !yaEnviado {
                        Button("Solo finalizar, sin resumen") { Task { await guardar(conEnvio: false) } }
                            .buttonStyle(MediButtonStyle(isSecondary: true))
                            .disabled(guardando)
                    }
                }
                .padding(.top, 4)
            }
            .padding(20)
        }
    }

    @ViewBuilder private var whatsapp: some View {
        VStack(alignment: .leading, spacing: 10) {
            if yaEnviado {
                Label(datos?.seguimiento?.vistoAt != nil ? "Resumen enviado · el paciente ya lo abrió" : "Resumen enviado por WhatsApp", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.mediSuccess)
                Text("Si cambiás el texto, el link muestra la versión nueva.").font(.system(size: 12)).foregroundStyle(Color.mediTextMuted)
            } else if !puedeEnviar {
                Label((datos?.config.whatsappConectado ?? false) ? "El seguimiento por WhatsApp está desactivado" : "Conectá el WhatsApp Business del consultorio desde la web para enviar el resumen",
                      systemImage: "info.circle")
                    .font(.system(size: 13)).foregroundStyle(Color.mediTextSoft)
            } else {
                Toggle(isOn: $enviar.animation(.snappy)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Enviar por WhatsApp").font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.mediText)
                        Text("Resumen hoy · “¿Cómo seguís?” a los \(datos?.config.seguimientoDias ?? 7) días · aviso \(datos?.config.controlAvisoDias ?? 14) días antes del control")
                            .font(.system(size: 12)).foregroundStyle(Color.mediTextMuted)
                    }
                }
                .tint(.mediSuccess)
                if enviar {
                    TextField("Celular del paciente", text: $telefono)
                        .keyboardType(.phonePad)
                        .font(.system(size: 15))
                        .padding(10).background(Color.mediBgSoft).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    if datos?.consentimiento == true {
                        Label(datos?.consentimientoOrigen == "reserva" ? "El paciente lo aceptó al reservar el turno" : "El paciente lo aceptó en el consultorio", systemImage: "checkmark.shield")
                            .font(.system(size: 12)).foregroundStyle(Color.mediTextSoft)
                    } else {
                        Toggle(isOn: $consentimiento) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("El paciente aceptó recibirlo por WhatsApp").font(.system(size: 13, weight: .medium)).foregroundStyle(Color.mediText)
                                Text("Queda registrado (Ley 25.326). Puede darse de baja respondiendo BAJA.").font(.system(size: 11)).foregroundStyle(Color.mediTextMuted)
                            }
                        }
                        .tint(.mediSuccess)
                    }
                }
            }
        }
        .padding(14)
        .background(Color.mediSurface)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.mediBorder.opacity(0.5), lineWidth: 1))
    }

    private func etiqueta(_ t: String) -> some View {
        Text(t).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.mediTextMuted).textCase(.uppercase)
    }

    private func campo(_ titulo: String, texto: Binding<String>, placeholder: String, alto: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            etiqueta(titulo)
            ZStack(alignment: .topLeading) {
                if texto.wrappedValue.isEmpty {
                    Text(placeholder).font(.system(size: 15)).foregroundStyle(Color.mediTextMuted).padding(.horizontal, 5).padding(.vertical, 8)
                }
                TextEditor(text: texto).font(.system(size: 15)).scrollContentBackground(.hidden).frame(minHeight: alto)
            }
            .padding(8)
            .background(Color.mediSurface)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.mediBorder.opacity(0.6), lineWidth: 1))
        }
    }

    private func enDias(_ n: Int) -> Date { Calendar.current.date(byAdding: .day, value: n, to: Calendar.current.startOfDay(for: Date())) ?? Date() }

    private func cargar() async {
        do {
            let d: Datos = try await APIClient.shared.get("/api/v1/seguimiento/turno/\(appointmentId)")
            await MainActor.run {
                datos = d
                loQueVimos = d.seguimiento?.loQueVimos ?? ""
                indicaciones = d.seguimiento?.indicaciones ?? ""
                control = d.seguimiento?.controlFecha.flatMap { Self.iso.date(from: $0) }
                telefono = d.telefono ?? ""
                cargando = false
            }
        } catch {
            await MainActor.run { self.error = error.localizedDescription; cargando = false }
        }
    }

    private func guardar(conEnvio: Bool) async {
        await MainActor.run { error = nil }
        let mandar = conEnvio && !yaEnviado && puedeEnviar && enviar
        if mandar && datos?.consentimiento != true && !consentimiento {
            await MainActor.run { withAnimation { error = "Marcá que el paciente aceptó recibirlo por WhatsApp, o desactivá el envío." }; UINotificationFeedbackGenerator().notificationOccurred(.error) }
            return
        }
        await MainActor.run { guardando = true }
        defer { Task { @MainActor in guardando = false } }
        do {
            if vacio {
                if conEnvio { await MainActor.run { withAnimation { error = "Completá al menos un campo, o tocá “Solo finalizar”." } }; return }
                struct S: Encodable { let status: String }
                let _: EmptyResponse = try await APIClient.shared.put("/api/v1/appointments/\(appointmentId)/status", body: S(status: "completed"))
                await MainActor.run { MediFeedback.exito("Consulta finalizada"); dismiss(); onDone(true) }
                return
            }
            let cuerpo = Cuerpo(loQueVimos: loQueVimos, indicaciones: indicaciones, controlFecha: control.map { Self.iso.string(from: $0) },
                                enviar: mandar, consentimiento: consentimiento, telefono: mandar ? telefono : nil, recordarEnDias: recordar > 0 ? recordar : nil)
            let r: Resultado = try await APIClient.shared.post("/api/v1/seguimiento/turno/\(appointmentId)", body: cuerpo)
            await MainActor.run {
                if mandar && r.resumenEnviado != true {
                    MediFeedback.exito("Consulta cerrada", "El WhatsApp sale en unos minutos")
                } else {
                    MediFeedback.exito("Consulta cerrada", mandar ? "Resumen enviado por WhatsApp" : nil)
                }
                dismiss(); onDone(true)
            }
        } catch {
            await MainActor.run { withAnimation { self.error = error.localizedDescription }; UINotificationFeedbackGenerator().notificationOccurred(.error) }
        }
    }
}
