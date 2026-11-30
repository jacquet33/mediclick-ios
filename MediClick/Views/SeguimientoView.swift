import SwiftUI

// MARK: - Modelos

struct SegAlerta: Decodable, Identifiable {
    let id: String; let patientId: String; let paciente: String?; let telefono: String?
    let respuesta: String?; let comentario: String?; let fechaConsulta: String?
}
struct SegRecordatorio: Decodable, Identifiable {
    let id: String; let patientId: String; let paciente: String?; let telefono: String?
    let nota: String?; let avisarAt: String?; let condicion: String?; let estado: String?; let resueltoMotivo: String?
}
struct SegMetricas: Decodable {
    let resumenes: Int?; let resumenesVistos: Int?; let seguimientos: Int?; let respuestas: Int?; let mejor: Int?
    let controlesAvisados: Int?; let volvieron: Int?; let resenasPedidas: Int?
}
struct SegConfig: Codable {
    var activo: Bool; var seguimientoDias: Int; var controlAvisoDias: Int; var resenaUrl: String; var whatsappConectado: Bool?
}
struct SegConsulta: Decodable, Identifiable {
    let id: String; let fecha: String?; let loQueVimos: String?; let indicaciones: String?; let controlFecha: String?
    let resumenEnviadoAt: String?; let resumenError: String?; let vistoAt: String?
    let seguimientoAt: String?; let seguimientoEnviadoAt: String?; let seguimientoRespuesta: String?; let seguimientoComentario: String?
    let controlAvisoAt: String?; let controlAvisadoAt: String?; let controlOmitido: String?; let controlReservadoAt: String?
}
struct SegPaciente: Decodable {
    let paciente: String?; let telefono: String?; let consentimiento: Bool; let consentimientoOrigen: String?
    let consultas: [SegConsulta]; let recordatorios: [SegRecordatorio]
}

enum SegFecha {
    static let isoDia: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f }()
    static let corta: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "es_AR"); f.dateFormat = "EEE d MMM"; return f }()
    static func fecha(_ s: String?) -> Date? {
        guard let s else { return nil }
        if s.count == 10 { return isoDia.date(from: s) }
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: s) ?? ISO8601DateFormatter().date(from: s)
    }
    static func texto(_ s: String?) -> String { fecha(s).map { corta.string(from: $0) } ?? "—" }
}

private let verde = Color(hex: "1F5130")
private let verdeTexto = Color(hex: "3C763D")
private let verdeSuave = Color(hex: "DFF0D8")

// MARK: - Pantalla principal

struct SeguimientoView: View {
    @State private var alertas: [SegAlerta] = []
    @State private var recordatorios: [SegRecordatorio] = []
    @State private var metricas: SegMetricas?
    @State private var cargando = true
    @State private var ajustes = false

    private var avisados: [SegRecordatorio] { recordatorios.filter { $0.estado == "avisado" } }
    private var programados: [SegRecordatorio] { recordatorios.filter { $0.estado == "pendiente" } }

    var body: some View {
        ZStack {
            MediBackground()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    resultados.mediAparecer(0)

                    if cargando && alertas.isEmpty && recordatorios.isEmpty {
                        ProgressView().tint(verdeTexto).padding(30)
                    }

                    if !alertas.isEmpty || !avisados.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            MediSectionHeader(title: "Para contactar", icon: "exclamationmark.bubble.fill")
                            ForEach(alertas) { a in alertaFila(a) }
                            ForEach(avisados) { r in recordatorioFila(r, avisado: true) }
                        }
                        .mediElevated()
                        .mediAparecer(1)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        MediSectionHeader(title: "Recordatorios programados", icon: "bell.badge.fill")
                        if programados.isEmpty {
                            Text("Desde la ficha de un paciente o al cerrar la consulta podés pedir “avisame en un mes si no volvió”.")
                                .font(.system(size: 13)).foregroundStyle(Color.mediTextSoft)
                        }
                        ForEach(programados) { r in recordatorioFila(r, avisado: false) }
                    }
                    .mediElevated()
                    .mediAparecer(2)

                    Text("El resumen, el “¿cómo seguís?” y el aviso de control salen solos desde tu WhatsApp, solo a pacientes que lo aceptaron.")
                        .font(.system(size: 12)).foregroundStyle(Color.mediTextMuted).multilineTextAlignment(.center).padding(.horizontal)
                }
                .padding(16)
            }
            .refreshable { await cargar() }
        }
        .navigationTitle("Seguimiento")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { ajustes = true } label: { Image(systemName: "slider.horizontal.3") }
            }
        }
        .sheet(isPresented: $ajustes) { SeguimientoAjustesView() }
        .task { await cargar() }
    }

    private var resultados: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Pacientes que volvieron").font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.85))
                    Text("gracias al aviso de control · 90 días").font(.system(size: 11)).foregroundStyle(.white.opacity(0.65))
                }
                Spacer()
                MediContador(valor: metricas?.volvieron ?? 0, font: .system(size: 40, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }
            HStack(spacing: 8) {
                mini("\(metricas?.resumenes ?? 0)", "resúmenes", "\(metricas?.resumenesVistos ?? 0) abiertos")
                mini("\(metricas?.respuestas ?? 0)", "respuestas", "\(metricas?.mejor ?? 0) mejor")
                mini("\(metricas?.controlesAvisados ?? 0)", "avisos control", "\(metricas?.resenasPedidas ?? 0) reseñas")
            }
        }
        .padding(18)
        .background(ZStack { LinearGradient.mediHero; MediAura() })
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: verde.opacity(0.3), radius: 18, y: 8)
    }

    private func mini(_ v: String, _ t: String, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(v).font(.system(size: 20, weight: .bold, design: .rounded)).foregroundStyle(.white)
            Text(t).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.85))
            Text(sub).font(.system(size: 10)).foregroundStyle(.white.opacity(0.6))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func alertaFila(_ a: SegAlerta) -> some View {
        let (ico, txt, color): (String, String, Color) = a.respuesta == "peor" ? ("arrow.down.heart.fill", "Está peor", .mediDanger)
            : a.respuesta == "igual" ? ("equal.circle.fill", "Sigue igual", .mediWarning) : ("text.bubble.fill", "Escribió", verdeTexto)
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: ico).font(.system(size: 18)).foregroundStyle(color)
                .frame(width: 38, height: 38).background(color.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text(a.paciente ?? "Paciente").font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.mediText)
                Text("\(txt) · consulta del \(SegFecha.texto(a.fechaConsulta))").font(.system(size: 12)).foregroundStyle(Color.mediTextSoft)
                if let c = a.comentario, !c.isEmpty { Text("“\(c)”").font(.system(size: 13)).foregroundStyle(Color.mediText) }
                HStack(spacing: 8) {
                    if let t = a.telefono, !t.isEmpty { botonWa(t) }
                    Button("Ya lo contacté") { Task { await accion("/api/v1/seguimiento/alertas/\(a.id)/revisado"); withAnimation { alertas.removeAll { $0.id == a.id } } } }
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(verde)
                        .padding(.horizontal, 12).padding(.vertical, 7).background(verdeSuave, in: Capsule())
                }
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
    }

    private func recordatorioFila(_ r: SegRecordatorio, avisado: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: avisado ? "bell.and.waves.left.and.right.fill" : "clock.fill").font(.system(size: 16)).foregroundStyle(verdeTexto)
                .frame(width: 38, height: 38).background(verdeSuave, in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text(r.paciente ?? "Paciente").font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.mediText)
                Text(avisado ? (r.nota ?? "No volvió ni escribió") : "\(SegFecha.texto(r.avisarAt))\(r.condicion == "si_no_volvio" ? " · solo si no volvió" : "")\(r.nota.map { " · \($0)" } ?? "")")
                    .font(.system(size: 12)).foregroundStyle(Color.mediTextSoft)
                HStack(spacing: 8) {
                    if avisado, let t = r.telefono, !t.isEmpty { botonWa(t) }
                    Button(avisado ? "Listo" : "Cancelar") {
                        Task { await accion("/api/v1/seguimiento/recordatorios/\(r.id)/\(avisado ? "hecho" : "cancelar")"); withAnimation { recordatorios.removeAll { $0.id == r.id } } }
                    }
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(avisado ? verde : Color.mediTextSoft)
                    .padding(.horizontal, 12).padding(.vertical, 7).background(avisado ? verdeSuave : Color.mediBgSoft, in: Capsule())
                }
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
    }

    private func botonWa(_ t: String) -> some View {
        Button { WhatsAppHelper.open(phone: t, message: "") } label: {
            Label("WhatsApp", systemImage: "message.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                .padding(.horizontal, 12).padding(.vertical, 7).background(Color(hex: "25D366"), in: Capsule())
        }
    }

    private func accion(_ path: String) async {
        struct V: Encodable {}
        let _: EmptyResponse? = try? await APIClient.shared.post(path, body: V())
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private func cargar() async {
        async let a: [SegAlerta]? = try? APIClient.shared.get("/api/v1/seguimiento/alertas")
        async let r: [SegRecordatorio]? = try? APIClient.shared.get("/api/v1/seguimiento/recordatorios")
        async let m: SegMetricas? = try? APIClient.shared.get("/api/v1/seguimiento/metricas?dias=90")
        let (aa, rr, mm) = await (a, r, m)
        await MainActor.run {
            withAnimation(.snappy) { alertas = aa ?? []; recordatorios = rr ?? []; metricas = mm; cargando = false }
        }
    }
}

// MARK: - Ajustes

struct SeguimientoAjustesView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var c = SegConfig(activo: true, seguimientoDias: 7, controlAvisoDias: 14, resenaUrl: "", whatsappConectado: nil)
    @State private var cargado = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Seguimiento por WhatsApp", isOn: $c.activo).tint(verdeTexto)
                    if c.whatsappConectado == false {
                        Label("Conectá el WhatsApp Business del consultorio desde la web", systemImage: "info.circle").font(.footnote).foregroundStyle(Color.mediWarning)
                    }
                } footer: { Text("Al cerrar cada consulta el paciente recibe el resumen; a los días le preguntamos cómo sigue y antes del control le avisamos para que reserve.") }
                Section("Tiempos") {
                    Picker("“¿Cómo seguís?” a los", selection: $c.seguimientoDias) { ForEach([3, 5, 7, 10, 14, 21, 30], id: \.self) { Text("\($0) días").tag($0) } }
                    Picker("Aviso del control", selection: $c.controlAvisoDias) { ForEach([7, 10, 14, 21, 30], id: \.self) { Text("\($0) días antes").tag($0) } }
                }
                Section {
                    TextField("https://g.page/r/…", text: $c.resenaUrl).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                } header: { Text("Link para reseñas (opcional)") } footer: { Text("Se lo mandamos solo a quien responde que está mejor.") }
                if let error { Section { Text(error).foregroundStyle(Color.mediDanger) } }
            }
            .scrollContentBackground(.hidden)
            .background(MediBackground())
            .navigationTitle("Ajustes de seguimiento").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Guardar") { Task { await guardar() } }.disabled(!cargado) }
            }
            .task {
                if let r: SegConfig = try? await APIClient.shared.get("/api/v1/seguimiento/config") { c = r }
                cargado = true
            }
        }
    }

    private func guardar() async {
        do {
            let _: SegConfig = try await APIClient.shared.put("/api/v1/seguimiento/config", body: c)
            MediFeedback.exito("Ajustes guardados"); dismiss()
        } catch { self.error = error.localizedDescription }
    }
}

// MARK: - Nuevo recordatorio

struct NuevoRecordatorioView: View {
    let patientId: String
    var nombre: String = ""
    var onDone: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @State private var dias: Int? = 30
    @State private var fecha = Date().addingTimeInterval(30 * 86400)
    @State private var soloSiNoVuelve = true
    @State private var nota = ""
    @State private var guardando = false
    @State private var error: String?
    private let opciones: [(String, Int?)] = [("1 semana", 7), ("2 semanas", 14), ("1 mes", 30), ("3 meses", 90), ("6 meses", 180), ("Fecha…", nil)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Avisame sobre").font(.system(size: 13)).foregroundStyle(Color.mediTextMuted)
                        Text(nombre).font(.system(size: 22, weight: .semibold)).foregroundStyle(Color.mediText)
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        MediSectionHeader(title: "¿Cuándo?", icon: "calendar")
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)], spacing: 8) {
                            ForEach(opciones, id: \.0) { op in
                                let on = dias == op.1
                                Button { withAnimation(.snappy) { dias = op.1 } ; UISelectionFeedbackGenerator().selectionChanged() } label: {
                                    Text(op.0).font(.system(size: 14, weight: .semibold)).frame(maxWidth: .infinity).padding(.vertical, 11)
                                        .background(on ? AnyShapeStyle(LinearGradient.mediHero) : AnyShapeStyle(Color.white), in: Capsule())
                                        .foregroundStyle(on ? .white : Color.mediTextSoft)
                                        .overlay(Capsule().stroke(Color.mediBorder.opacity(on ? 0 : 0.7), lineWidth: 0.8))
                                }
                                .buttonStyle(MediPressStyle())
                            }
                        }
                        if dias == nil {
                            DatePicker("Fecha", selection: $fecha, in: Date().addingTimeInterval(86400)..., displayedComponents: .date)
                                .environment(\.locale, Locale(identifier: "es_AR"))
                        }
                    }
                    .mediElevated()
                    VStack(alignment: .leading, spacing: 10) {
                        Toggle(isOn: $soloSiNoVuelve) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Solo si no volvió").font(.system(size: 15, weight: .semibold))
                                Text("Si antes saca turno o te escribe por WhatsApp, no te molestamos.").font(.system(size: 12)).foregroundStyle(Color.mediTextMuted)
                            }
                        }
                        .tint(verdeTexto)
                        TextField("Nota (opcional): ej. revisar análisis de tiroides", text: $nota, axis: .vertical)
                            .lineLimit(2...4).padding(12).background(Color.mediBgSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .mediElevated()
                    if let error { Text(error).font(.system(size: 13)).foregroundStyle(Color.mediDanger) }
                    Button { Task { await guardar() } } label: {
                        HStack { if guardando { ProgressView().tint(.white) }; Image(systemName: "bell.badge"); Text("Programar aviso") }
                    }
                    .buttonStyle(MediButtonStyle())
                    .disabled(guardando)
                    Text("Te llega como notificación al celular a las 10 de la mañana.").font(.system(size: 12)).foregroundStyle(Color.mediTextMuted).frame(maxWidth: .infinity)
                }
                .padding(20)
            }
            .background(MediBackground())
            .navigationTitle("Recordatorio").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } } }
        }
    }

    private func guardar() async {
        struct B: Encodable { let patientId: String; let enDias: Int?; let fecha: String?; let nota: String; let soloSiNoVuelve: Bool }
        guardando = true; defer { guardando = false }
        do {
            let _: EmptyResponse = try await APIClient.shared.post("/api/v1/seguimiento/recordatorios",
                body: B(patientId: patientId, enDias: dias, fecha: dias == nil ? SegFecha.isoDia.string(from: fecha) : nil, nota: nota, soloSiNoVuelve: soloSiNoVuelve))
            MediFeedback.exito("Aviso programado"); onDone(); dismiss()
        } catch { self.error = error.localizedDescription; UINotificationFeedbackGenerator().notificationOccurred(.error) }
    }
}

// MARK: - Sección dentro de la ficha del paciente

struct PacienteSeguimientoSection: View {
    let patientId: String
    let nombre: String
    @State private var datos: SegPaciente?
    @State private var nuevo = false
    @State private var comprobante = false
    @State private var mensaje: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                MediSectionHeader(title: "Seguimiento", icon: "heart.text.square.fill")
                Button { nuevo = true } label: {
                    Label("Avisame", systemImage: "bell.badge").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 12).padding(.vertical, 7).background(LinearGradient.mediHero, in: Capsule())
                }
                .buttonStyle(MediPressStyle())
            }
            Button { comprobante = true } label: {
                Label("Comprobante para reintegro", systemImage: "doc.text.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color(hex: "1F5130"))
                    .frame(maxWidth: .infinity).padding(.vertical, 10).background(Color(hex: "DFF0D8"), in: Capsule())
            }
            .buttonStyle(MediPressStyle())
            if let d = datos {
                HStack(spacing: 6) {
                    Image(systemName: d.consentimiento ? "checkmark.shield.fill" : "shield.slash").foregroundStyle(d.consentimiento ? verdeTexto : Color.mediTextMuted)
                    Text(d.consentimiento ? "Aceptó recibir resumen y seguimiento por WhatsApp" : "Todavía no aceptó el seguimiento por WhatsApp (se marca al cerrar la consulta)")
                        .font(.system(size: 12)).foregroundStyle(Color.mediTextSoft)
                }
                ForEach(d.recordatorios.filter { $0.estado == "pendiente" || $0.estado == "avisado" }) { r in
                    HStack(spacing: 10) {
                        Image(systemName: r.estado == "avisado" ? "bell.fill" : "clock").foregroundStyle(verdeTexto)
                        Text(r.estado == "avisado" ? "Te avisamos: \(r.nota ?? "no volvió")" : "Aviso el \(SegFecha.texto(r.avisarAt))\(r.condicion == "si_no_volvio" ? " si no volvió" : "")")
                            .font(.system(size: 13)).foregroundStyle(Color.mediText)
                        Spacer()
                        Button { Task { await post("/api/v1/seguimiento/recordatorios/\(r.id)/\(r.estado == "avisado" ? "hecho" : "cancelar")") } } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(Color.mediTextMuted)
                        }
                    }
                    .padding(10).background(verdeSuave.opacity(0.6), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                if d.consultas.isEmpty {
                    Text("Cuando cierres una consulta con resumen, acá vas a ver qué se le mandó, si lo abrió y cómo sigue.")
                        .font(.system(size: 13)).foregroundStyle(Color.mediTextMuted)
                }
                ForEach(d.consultas) { c in consulta(c) }
                if let mensaje { Text(mensaje).font(.system(size: 12)).foregroundStyle(verdeTexto) }
            } else {
                ProgressView().tint(verdeTexto).frame(maxWidth: .infinity)
            }
        }
        .mediElevated()
        .sheet(isPresented: $nuevo) { NuevoRecordatorioView(patientId: patientId, nombre: nombre) { Task { await cargar() } } }
        .sheet(isPresented: $comprobante) { ComprobanteView(patientId: patientId) }
        .task { await cargar() }
    }

    private func consulta(_ c: SegConsulta) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Consulta del \(SegFecha.texto(c.fecha))").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.mediText)
                Spacer()
                if let r = c.seguimientoRespuesta {
                    MediBadge(r == "mejor" ? "Está mejor" : r == "igual" ? "Sigue igual" : r == "peor" ? "Está peor" : "Respondió",
                              color: r == "mejor" ? .mediSuccess : r == "peor" ? .mediDanger : .mediWarning)
                }
            }
            if let v = c.loQueVimos, !v.isEmpty { Text(v).font(.system(size: 13)).foregroundStyle(Color.mediTextSoft).lineLimit(3) }
            if let i = c.indicaciones, !i.isEmpty { Text("📋 \(i)").font(.system(size: 13)).foregroundStyle(Color.mediTextSoft).lineLimit(3) }
            if let com = c.seguimientoComentario, !com.isEmpty { Text("“\(com)”").font(.system(size: 13)).foregroundStyle(Color.mediText) }
            HStack(spacing: 6) {
                paso("Resumen", c.resumenEnviadoAt != nil ? (c.vistoAt != nil ? "abierto" : "enviado") : (c.resumenError != nil ? "pendiente" : "—"), ok: c.resumenEnviadoAt != nil)
                paso("¿Cómo seguís?", c.seguimientoEnviadoAt != nil ? (c.seguimientoRespuesta != nil ? "respondió" : "enviado") : (c.seguimientoAt != nil ? SegFecha.texto(c.seguimientoAt) : "—"), ok: c.seguimientoEnviadoAt != nil)
                paso("Control", c.controlReservadoAt != nil ? "volvió ✓" : c.controlAvisadoAt != nil ? "avisado" : c.controlOmitido == "ya_tenia_turno" ? "ya tenía turno" : (c.controlFecha.map { SegFecha.texto($0) } ?? "—"), ok: c.controlReservadoAt != nil || c.controlAvisadoAt != nil)
            }
            if c.seguimientoRespuesta == nil {
                Button { Task { await ahora(c.id) } } label: {
                    Label("Preguntarle ahora cómo sigue", systemImage: "paperplane.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(verde)
                        .padding(.horizontal, 12).padding(.vertical, 7).background(verdeSuave, in: Capsule())
                }
                .buttonStyle(MediPressStyle())
            }
        }
        .padding(12)
        .background(Color.mediBg, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.mediBorder.opacity(0.6), lineWidth: 0.6))
    }

    private func paso(_ t: String, _ v: String, ok: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(t).font(.system(size: 10, weight: .medium)).foregroundStyle(Color.mediTextMuted)
            Text(v).font(.system(size: 12, weight: .semibold)).foregroundStyle(ok ? verdeTexto : Color.mediTextSoft).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(ok ? verdeSuave.opacity(0.7) : Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func cargar() async {
        if let d: SegPaciente = try? await APIClient.shared.get("/api/v1/seguimiento/paciente/\(patientId)") {
            await MainActor.run { withAnimation(.snappy) { datos = d } }
        }
    }

    private func post(_ path: String) async {
        struct V: Encodable {}
        let _: EmptyResponse? = try? await APIClient.shared.post(path, body: V())
        await cargar()
    }

    private func ahora(_ id: String) async {
        struct V: Encodable {}
        struct R: Decodable { let programado: String? }
        do {
            let r: R = try await APIClient.shared.post("/api/v1/seguimiento/consulta/\(id)/seguimiento-ahora", body: V())
            await MainActor.run { mensaje = r.programado == "ahora" ? "✓ Le estamos preguntando cómo sigue por WhatsApp." : "✓ Se lo preguntamos mañana a partir de las 9." }
            MediFeedback.exito("Seguimiento enviado")
            await cargar()
        } catch { await MainActor.run { mensaje = error.localizedDescription } }
    }
}
