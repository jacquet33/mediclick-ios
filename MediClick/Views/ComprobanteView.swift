import SwiftUI

/// Cobro de consulta particular + comprobante en PDF para que el paciente pida el reintegro a su obra social o prepaga.
struct ComprobanteView: View {
    var appointmentId: String? = nil
    var patientId: String? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var d: Borrador?
    @State private var cargaError: String?
    @State private var importe = ""
    @State private var fecha = Date()
    @State private var medio = "efectivo"
    @State private var prestacion = "Consulta médica"
    @State private var codigo = ""
    @State private var obraSocial = ""
    @State private var afiliado = ""
    @State private var diagnostico = ""
    @State private var factura = ""
    @State private var cae = ""
    @State private var cuit = ""
    @State private var condicion = "monotributo"
    @State private var domicilio = ""
    @State private var guardando = false
    @State private var error: String?
    @State private var compartir: ShareItem?

    struct Fiscales: Decodable { let cuit: String; let condicionIva: String; let domicilio: String; let completos: Bool }
    struct Existente: Decodable { let id: String; let numero: Int }
    struct Borrador: Decodable {
        let paciente: String; let patientId: String; let obraSocial: String; let nroAfiliado: String; let fecha: String
        let diagnostico: String; let importe: Double?; let prestacion: String; let codigoPrestacion: String
        let fiscales: Fiscales; let existente: Existente?
    }
    struct Creado: Decodable { let id: String; let numero: Int }

    private let medios = [("efectivo", "Efectivo"), ("transferencia", "Transferencia"), ("debito", "Débito"), ("credito", "Crédito"), ("mercadopago", "Mercado Pago")]
    private let verde = Color(hex: "1F5130")

    var body: some View {
        NavigationStack {
            Group {
                if let cargaError { Text(cargaError).foregroundStyle(Color.mediDanger).padding() }
                else if let d { formulario(d) }
                else { ProgressView().tint(verde).frame(maxWidth: .infinity, maxHeight: .infinity) }
            }
            .background(MediBackground())
            .navigationTitle("Comprobante para reintegro").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } } }
            .sheet(item: $compartir) { s in ShareSheet(items: [s.url]) }
        }
        .task { await cargar() }
    }

    @ViewBuilder private func formulario(_ d: Borrador) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(d.paciente).font(.system(size: 22, weight: .semibold)).foregroundStyle(Color.mediText)
                    Text("Registrá lo que cobraste y compartí el comprobante para que pida el reintegro a su obra social o prepaga.")
                        .font(.system(size: 13)).foregroundStyle(Color.mediTextSoft)
                }
                if let ex = d.existente {
                    HStack {
                        Label("Ya tiene el comprobante N° \(String(format: "%06d", ex.numero))", systemImage: "checkmark.seal.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color(hex: "3C763D"))
                        Spacer()
                        Button("Ver PDF") { Task { await pdf(ex.id, ex.numero) } }.font(.system(size: 13, weight: .semibold))
                    }
                    .padding(14).background(Color(hex: "DFF0D8"), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                if !d.fiscales.completos {
                    VStack(alignment: .leading, spacing: 10) {
                        MediSectionHeader(title: "Tus datos fiscales (una sola vez)", icon: "building.columns.fill")
                        MediTextField(label: "CUIT", placeholder: "20-12345678-3", text: $cuit).keyboardType(.numberPad)
                        Picker("Condición", selection: $condicion) {
                            Text("Monotributo").tag("monotributo"); Text("Resp. inscripto").tag("responsable_inscripto"); Text("Exento").tag("exento")
                        }.pickerStyle(.segmented)
                        MediTextField(label: "Domicilio del consultorio", placeholder: "Calle 123, Ciudad", text: $domicilio)
                    }
                    .mediElevated()
                }
                VStack(alignment: .leading, spacing: 12) {
                    MediSectionHeader(title: "Cobro", icon: "banknote.fill")
                    HStack(spacing: 10) {
                        MediTextField(label: "Importe", placeholder: "25000", text: $importe).keyboardType(.decimalPad)
                        DatePicker("", selection: $fecha, displayedComponents: .date).labelsHidden().environment(\.locale, Locale(identifier: "es_AR"))
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(medios, id: \.0) { m in
                                let on = medio == m.0
                                Button { withAnimation(.snappy) { medio = m.0 } } label: {
                                    Text(m.1).font(.system(size: 13, weight: .semibold)).padding(.horizontal, 14).padding(.vertical, 8)
                                        .background(on ? AnyShapeStyle(LinearGradient.mediHero) : AnyShapeStyle(Color.white), in: Capsule())
                                        .foregroundStyle(on ? .white : Color.mediTextSoft)
                                        .overlay(Capsule().stroke(Color.mediBorder.opacity(on ? 0 : 0.7), lineWidth: 0.8))
                                }.buttonStyle(MediPressStyle())
                            }
                        }
                    }
                }
                .mediElevated()
                VStack(alignment: .leading, spacing: 12) {
                    MediSectionHeader(title: "Prestación", icon: "stethoscope")
                    MediTextField(label: "Prestación", placeholder: "Consulta médica", text: $prestacion)
                    HStack(spacing: 10) {
                        MediTextField(label: "Código (opc.)", placeholder: "42.01.01", text: $codigo)
                        MediTextField(label: "N° afiliado", placeholder: "", text: $afiliado)
                    }
                    MediTextField(label: "Obra social / prepaga", placeholder: "OSDE, Swiss Medical…", text: $obraSocial)
                    MediTextField(label: "Diagnóstico (opcional)", placeholder: "Algunas prepagas lo piden", text: $diagnostico)
                    DisclosureGroup("N° de factura C (ARCA)") {
                        VStack(spacing: 10) {
                            MediTextField(label: "N° de factura", placeholder: "00002-00000045", text: $factura)
                            MediTextField(label: "CAE", placeholder: "76123456789012", text: $cae).keyboardType(.numberPad)
                            Text("La factura C la emitís en ARCA. Muchas obras sociales piden las dos cosas.").font(.system(size: 11)).foregroundStyle(Color.mediTextMuted)
                        }.padding(.top, 8)
                    }
                    .font(.system(size: 14, weight: .semibold)).tint(verde)
                }
                .mediElevated()
                if let error { Text(error).font(.system(size: 13)).foregroundStyle(Color.mediDanger) }
                Button { Task { await guardar(d) } } label: {
                    HStack { if guardando { ProgressView().tint(.white) }; Image(systemName: "doc.text.fill"); Text("Guardar y compartir comprobante") }
                }
                .buttonStyle(MediButtonStyle()).disabled(guardando)
            }
            .padding(20)
        }
    }

    private func cargar() async {
        var q: [String: String?] = [:]
        if let appointmentId { q["appointmentId"] = appointmentId } else { q["patientId"] = patientId }
        do {
            let b: Borrador = try await APIClient.shared.get("/api/v1/cobros/borrador", query: q)
            await MainActor.run {
                d = b
                if let i = b.importe { importe = i.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(i)) : String(i) }
                prestacion = b.prestacion; codigo = b.codigoPrestacion; obraSocial = b.obraSocial; afiliado = b.nroAfiliado; diagnostico = b.diagnostico
                if let f = SegFecha.isoDia.date(from: b.fecha) { fecha = f }
                cuit = b.fiscales.cuit; condicion = b.fiscales.condicionIva; domicilio = b.fiscales.domicilio
            }
        } catch { await MainActor.run { cargaError = error.localizedDescription } }
    }

    private func guardar(_ d: Borrador) async {
        let imp = Double(importe.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")) ?? 0
        guard imp > 0 else { error = "Ingresá el importe cobrado"; UINotificationFeedbackGenerator().notificationOccurred(.error); return }
        guardando = true; error = nil
        defer { guardando = false }
        do {
            if !d.fiscales.completos {
                struct F: Encodable { let cuit: String; let condicionIva: String; let domicilio: String }
                let _: EmptyResponse = try await APIClient.shared.put("/api/v1/cobros/fiscales", body: F(cuit: cuit, condicionIva: condicion, domicilio: domicilio))
            }
            struct B: Encodable {
                let patientId: String; let appointmentId: String?; let importe: Double; let fecha: String; let medioPago: String
                let prestacion: String; let codigoPrestacion: String; let obraSocial: String; let nroAfiliado: String; let diagnostico: String
                let facturaNumero: String; let facturaCae: String
            }
            let r: Creado = try await APIClient.shared.post("/api/v1/cobros", body: B(
                patientId: d.patientId, appointmentId: appointmentId, importe: imp, fecha: SegFecha.isoDia.string(from: fecha), medioPago: medio,
                prestacion: prestacion, codigoPrestacion: codigo, obraSocial: obraSocial, nroAfiliado: afiliado, diagnostico: diagnostico,
                facturaNumero: factura, facturaCae: cae))
            MediFeedback.exito("Comprobante N° \(String(format: "%06d", r.numero))")
            await pdf(r.id, r.numero)
        } catch { self.error = error.localizedDescription; UINotificationFeedbackGenerator().notificationOccurred(.error) }
    }

    private func pdf(_ id: String, _ numero: Int) async {
        do {
            let data = try await APIClient.shared.download("/api/v1/cobros/\(id)/pdf")
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("Comprobante_\(String(format: "%06d", numero)).pdf")
            try data.write(to: url)
            await MainActor.run { compartir = ShareItem(url: url) }
        } catch { await MainActor.run { self.error = error.localizedDescription } }
    }
}
