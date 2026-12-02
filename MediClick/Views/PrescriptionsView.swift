import SwiftUI
import SwiftData

struct PrescriptionsView: View {
    @Query(sort: \LocalPrescription.issuedAt, order: .reverse) private var prescriptions: [LocalPrescription]
    @Environment(\.modelContext) private var modelContext
    @State private var showNew = false
    @State private var searchText = ""
    private var plataforma = PlataformaConfig.shared
    
    var filtered: [LocalPrescription] {
        if searchText.isEmpty { return prescriptions }
        return prescriptions.filter {
            $0.diagnosis.localizedCaseInsensitiveContains(searchText) ||
            ($0.patient?.fullName ?? "").localizedCaseInsensitiveContains(searchText)
        }
    }
    
    var body: some View {
        NavigationStack {
            ZStack {
                MediBackground()
                
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 12) {
                        if !plataforma.recetas {
                            RecetasProximamente()
                                .mediAparecer(0)
                        }
                        if prescriptions.isEmpty && plataforma.recetas {
                            EmptyStateMedi(
                                icon: "cross.case.fill",
                                title: "Sin recetas",
                                subtitle: "Las recetas emitidas aparecerán acá",
                                actionTitle: "Emitir receta"
                            ) { showNew = true }
                            .padding(.top, 60)
                        } else {
                            ForEach(Array(filtered.enumerated()), id: \.element.id) { i, rx in
                                NavigationLink {
                                    PrescriptionDetailView(prescription: rx)
                                } label: {
                                    PrescriptionCardPro(prescription: rx)
                                }
                                .buttonStyle(MediPressStyle())
                                .mediAparecer(i)
                                .mediScrollReveal()
                            }
                        }
                    }
                    .padding(20)
                }
                .searchable(text: $searchText, prompt: "Buscar receta o paciente")
                .refreshable { await plataforma.cargar(); await RecetasSync.sincronizar(modelContext) }
            }
            .task { await RecetasSync.sincronizar(modelContext) }
            .navigationTitle("Recetas")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showNew = true } label: {
                        ZStack {
                            if plataforma.recetas {
                                Circle().fill(LinearGradient.mediHero).frame(width: 34, height: 34)
                            } else {
                                Circle().fill(Color.gray.opacity(0.35)).frame(width: 34, height: 34)
                            }
                            Image(systemName: "plus").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                        }
                        .shadow(color: plataforma.recetas ? .mediCyan.opacity(0.4) : .clear, radius: 8, y: 3)
                    }
                    .disabled(!plataforma.recetas)
                    .accessibilityHint(plataforma.recetas ? "" : "La receta electrónica todavía no está habilitada")
                }
            }
            .sheet(isPresented: $showNew) { NewPrescriptionView() }
        }
    }
}

/// Aviso mientras la receta electrónica no está habilitada en la plataforma.
struct RecetasProximamente: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "clock.badge.checkmark.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(Color.mediWarning)
                    .symbolEffect(.pulse, options: .repeating)
                Text("La receta electrónica llega en los próximos días")
                    .font(.mediHeadline(16))
                    .foregroundStyle(Color.mediText)
            }
            Text("Estamos completando la inscripción de TusRecetasMed en el registro nacional del Ministerio de Salud (ReNaPDiS). Apenas esté aprobada se habilita sola acá, sin actualizar la app.")
                .font(.mediCaption(14))
                .foregroundStyle(Color.mediTextSoft)
            Text("Mientras tanto podés usar turnos, agenda, pacientes, historia clínica y avisos por WhatsApp.")
                .font(.mediCaption(13))
                .foregroundStyle(Color.mediTextSoft)
            Label("Emitir receta", systemImage: "doc.badge.plus")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Color.gray.opacity(0.4))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .accessibilityLabel("Emitir receta, todavía no disponible")
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.mediSurface)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.mediWarning.opacity(0.5), lineWidth: 1))
    }
}

struct PrescriptionCardPro: View {
    let prescription: LocalPrescription
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(LinearGradient.medi(MediStatus.gradient(for: prescription.status)))
                        .frame(width: 40, height: 40)
                    Image(systemName: "pills.fill")
                        .font(.system(size: 17))
                        .foregroundStyle(.white)
                }
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(prescription.items?.first?.medicationName ?? "Receta")
                        .font(.mediHeadline(15))
                        .foregroundStyle(Color.mediText)
                    Text(prescription.diagnosis)
                        .font(.caption)
                        .foregroundStyle(Color.mediTextSoft)
                        .lineLimit(1)
                }
                
                Spacer()
                
                MediBadge(MediStatus.label(for: prescription.status),
                          color: MediStatus.color(for: prescription.status))
            }
            
            if let item = prescription.items?.first {
                HStack(spacing: 6) {
                    Image(systemName: "clock.arrow.circlepath").font(.caption2)
                    Text("\(item.frequency)\(item.duration.map { " · \($0)" } ?? "")")
                        .font(.caption)
                }
                .foregroundStyle(Color.mediTextSoft)
            }
            
            Divider().overlay(Color.mediPrimary.opacity(0.1))
            
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "person.fill").font(.caption2)
                        .foregroundStyle(Color.mediTextSoft)
                    Text(prescription.patient?.fullName ?? "")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color.mediText)
                }
                Spacer()
                if let code = prescription.verificationCode {
                    Text(code)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color.mediPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.mediPrimary.opacity(0.08))
                        .clipShape(Capsule())
                }
            }
        }
        .mediElevated(padding: 16)
    }
}

struct PrescriptionDetailView: View {
    let prescription: LocalPrescription
    @State private var isLoadingPdf = false
    @State private var pdfURL: URL?
    @State private var showShareSheet = false
    @State private var pdfError: String?
    @State private var repetir = false
    
    var body: some View {
        ZStack {
            MediBackground()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    // Header
                    VStack(spacing: 12) {
                        ZStack {
                            Circle().fill(LinearGradient.medi(MediStatus.gradient(for: prescription.status)))
                                .frame(width: 70, height: 70)
                            Image(systemName: "cross.case.fill")
                                .font(.system(size: 30))
                                .foregroundStyle(.white)
                        }
                        .shadow(color: MediStatus.color(for: prescription.status).opacity(0.4), radius: 12, y: 5)
                        
                        Text(prescription.patient?.fullName ?? "Paciente")
                            .font(.mediTitle(21))
                            .foregroundStyle(Color.mediText)
                        MediBadge(MediStatus.label(for: prescription.status),
                                  color: MediStatus.color(for: prescription.status))
                    }
                    .frame(maxWidth: .infinity)
                    .mediElevated(padding: 20)
                    
                    // Botones de acción: PDF + Compartir código
                    HStack(spacing: 12) {
                        Button {
                            Task { await downloadPdf() }
                        } label: {
                            HStack(spacing: 8) {
                                if isLoadingPdf {
                                    ProgressView().tint(.white)
                                } else {
                                    Image(systemName: "doc.text.fill")
                                }
                                Text("Ver PDF")
                            }
                            .font(.mediCaption(14))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(LinearGradient.medi([.mediCyan, .mediSky]))
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .shadow(color: .mediCyan.opacity(0.3), radius: 8, y: 3)
                        }
                        .disabled(isLoadingPdf)
                        
                        Button {
                            Task { await downloadAndShare() }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "square.and.arrow.up")
                                Text("Compartir")
                            }
                            .font(.mediCaption(14))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(LinearGradient.medi([.mediPrimary, .mediDeep]))
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .shadow(color: .mediPrimary.opacity(0.3), radius: 8, y: 3)
                        }
                    }
                    .mediElevated(padding: 14)
                    
                    if let pdfError {
                        Text(pdfError)
                            .font(.caption)
                            .foregroundStyle(Color.mediDanger)
                            .frame(maxWidth: .infinity)
                    }
                    
                    VStack(alignment: .leading, spacing: 12) {
                        MediSectionHeader(title: "Diagnóstico", icon: "stethoscope")
                        Text(prescription.diagnosis)
                            .font(.body)
                            .foregroundStyle(Color.mediText)
                        if let code = prescription.diagnosisCode {
                            MediBadge("CIE-10: \(code)", color: .mediPrimary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .mediElevated()
                    
                    VStack(alignment: .leading, spacing: 14) {
                        MediSectionHeader(title: "Medicamentos", icon: "pills.fill")
                        ForEach(prescription.items ?? [], id: \.id) { item in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(item.medicationName)
                                    .font(.mediHeadline(15))
                                    .foregroundStyle(Color.mediText)
                                HStack(spacing: 8) {
                                    MediBadge(item.dosage, color: .mediCyan)
                                    Text(item.frequency)
                                        .font(.caption)
                                        .foregroundStyle(Color.mediTextSoft)
                                }
                                if let duration = item.duration {
                                    Text("Duración: \(duration)")
                                        .font(.caption)
                                        .foregroundStyle(Color.mediTextMuted)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(Color.mediBgSoft.opacity(0.5))
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                    .mediElevated()
                    
                    VStack(spacing: 12) {
                        MediSectionHeader(title: "Verificación", icon: "checkmark.seal.fill")
                        if let code = prescription.verificationCode {
                            Text(code)
                                .font(.system(size: 22, weight: .bold, design: .monospaced))
                                .foregroundStyle(LinearGradient.medi([.mediPrimary, .mediDeep]))
                                .padding(.vertical, 12)
                                .frame(maxWidth: .infinity)
                                .background(Color.mediBgSoft.opacity(0.6))
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        MediInfoRow(icon: "calendar", label: "Emitida", value: prescription.issuedAt.formatted(date: .abbreviated, time: .omitted))
                        MediInfoRow(icon: "calendar.badge.exclamationmark", label: "Vence", value: prescription.expiresAt.formatted(date: .abbreviated, time: .omitted))
                    }
                    .mediElevated()
                }
                .padding(20)
            }
        }
        .navigationTitle("Receta")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { repetir = true } label: { Label("Repetir", systemImage: "arrow.triangle.2.circlepath") }
                    .disabled(!PlataformaConfig.shared.recetas)
                    .foregroundStyle(Color.mediTeal)
                    .disabled(prescription.patient == nil)
            }
        }
        .sheet(isPresented: $repetir) { NewPrescriptionView(prefill: RxPrefill(desde: prescription)) }
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showShareSheet) {
            if let pdfURL {
                ShareSheet(items: [pdfURL])
            }
        }
    }
    
    // MARK: - PDF Actions
    
    private func downloadPdf() async {
        isLoadingPdf = true
        pdfError = nil
        
        // Si no tiene remoteId, sincronizar primero
        if prescription.remoteId == nil {
            let synced = await syncToServer()
            if !synced { return }
        }
        
        guard let serverId = prescription.remoteId?.uuidString.lowercased() else {
            await MainActor.run { pdfError = "No se pudo sincronizar"; isLoadingPdf = false }
            return
        }
        
        do {
            let data = try await APIClient.shared.download("/api/v1/prescriptions/\(serverId)/pdf")
            let url = savePdfToTemp(data)
            await MainActor.run {
                pdfURL = url
                isLoadingPdf = false
                if url != nil { showShareSheet = true }
            }
        } catch {
            if (error as? APIError)?.requiresLogin == true { return }
            await MainActor.run {
                pdfError = "No se pudo descargar el PDF. Intentá de nuevo."
                isLoadingPdf = false
            }
        }
    }

    private func downloadAndShare() async {
        await downloadPdf()
    }
    
    /// Sincroniza paciente + receta al servidor. Retorna true si OK.
    private func syncToServer() async -> Bool {
        struct CreatePatientReq: Encodable {
            let firstName: String; let lastName: String
            let phone: String?; let email: String?; let dni: String?
        }
        struct CreatePatientResp: Decodable { let id: String }
        struct CreateRxRequest: Encodable {
            let patientId: String; let diagnosis: String
            let diagnosisCode: String?; let notes: String?
            let items: [CreateRxItem]
        }
        struct CreateRxItem: Encodable {
            let medicationName: String; let dosage: String?
            let frequency: String?; let duration: String?; let quantity: Int?
        }
        struct CreateRxResponse: Decodable {
            let id: String; let verificationCode: String?
            // CodingKeys removed — APIClient.decoder uses .convertFromSnakeCase
        }
        
        guard let patient = prescription.patient else {
            await MainActor.run { pdfError = "Sin paciente asociado"; isLoadingPdf = false }
            return false
        }
        
        do {
            // 1. Sincronizar paciente si no tiene remoteId
            var patientServerId = patient.remoteId?.uuidString
            if patientServerId == nil {
                let pReq = CreatePatientReq(
                    firstName: patient.firstName, lastName: patient.lastName,
                    phone: patient.phone, email: patient.email, dni: patient.dni
                )
                let pResp: CreatePatientResp = try await APIClient.shared.post("/api/v1/patients", body: pReq)
                await MainActor.run {
                    patient.remoteId = UUID(uuidString: pResp.id)
                    patient.syncStatus = .synced
                    try? patient.modelContext?.save()
                }
                patientServerId = pResp.id
            }
            
            guard let pid = patientServerId else {
                await MainActor.run { pdfError = "Error sincronizando paciente"; isLoadingPdf = false }
                return false
            }
            
            // 2. Sincronizar receta
            let request = CreateRxRequest(
                patientId: pid,
                diagnosis: prescription.diagnosis,
                diagnosisCode: prescription.diagnosisCode,
                notes: nil,
                items: (prescription.items ?? []).map { item in
                    CreateRxItem(
                        medicationName: item.medicationName,
                        dosage: item.dosage, frequency: item.frequency,
                        duration: item.duration, quantity: nil
                    )
                }
            )
            
            let response: CreateRxResponse = try await APIClient.shared.post("/api/v1/prescriptions", body: request)
            await MainActor.run {
                prescription.remoteId = UUID(uuidString: response.id)
                if let code = response.verificationCode { prescription.verificationCode = code }
                prescription.syncStatus = .synced
                try? prescription.modelContext?.save()
            }
            return true
        } catch {
            if (error as? APIError)?.requiresLogin == true { return false }
            let motivo = (error as? LocalizedError)?.errorDescription ?? "No se pudo sincronizar. Intentá de nuevo."
            await MainActor.run {
                pdfError = motivo.contains("dosis") ? motivo + ". Tocá Repetir para emitirla de nuevo con la dosis." : motivo
                isLoadingPdf = false
            }
            return false
        }
    }
    
    private func savePdfToTemp(_ data: Data) -> URL? {
        let patientName = prescription.patient?.fullName.replacingOccurrences(of: " ", with: "_") ?? "receta"
        let fileName = "Receta_\(patientName)_\(Date.now.formatted(.dateTime.day().month().year())).pdf"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        do {
            try data.write(to: url)
            return url
        } catch {
            return nil
        }
    }
    
}

// ShareSheet is defined in BatchDetailView.swift

// MARK: - Template Picker Sheet

struct TemplatePickerSheet: View {
    let templates: [NewPrescriptionView.RxTemplate]
    var onSelect: (NewPrescriptionView.RxTemplate) -> Void
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            ZStack {
                MediBackground()
                
                if templates.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 32))
                            .foregroundStyle(Color.mediTextMuted)
                        Text("No hay plantillas cargadas")
                            .font(.system(size: 14))
                            .foregroundStyle(Color.mediTextSoft)
                        Text("Armá una receta y tocá «Guardar como plantilla» para reutilizarla.")
                            .font(.system(size: 12))
                            .foregroundStyle(Color.mediTextMuted)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 40)
                    }
                } else {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 8) {
                            ForEach(templates) { t in
                                Button {
                                    onSelect(t)
                                    dismiss()
                                } label: {
                                    HStack(spacing: 12) {
                                        ZStack {
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .fill(Color.mediTealSoft)
                                                .frame(width: 36, height: 36)
                                            Image(systemName: "doc.text")
                                                .font(.system(size: 15))
                                                .foregroundStyle(Color.mediTeal)
                                        }
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(t.name)
                                                .font(.system(size: 14, weight: .medium))
                                                .foregroundStyle(Color.mediText)
                                            if let cat = t.category {
                                                Text(cat)
                                                    .font(.system(size: 12))
                                                    .foregroundStyle(Color.mediTextMuted)
                                            }
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 11))
                                            .foregroundStyle(Color.mediTextMuted)
                                    }
                                    .padding(12)
                                    .background(Color.mediSurface)
                                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.mediBorder, lineWidth: 0.5))
                                }
                                .buttonStyle(MediPressStyle())
                            }
                        }
                        .padding(20)
                    }
                }
            }
            .navigationTitle("Plantillas")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { dismiss() }.foregroundStyle(Color.mediTeal)
                }
            }
        }
    }
}

struct NewPrescriptionView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \LocalPatient.lastName) private var patients: [LocalPatient]
    
    @State private var selectedPatient: LocalPatient?
    @State private var diagnosis = ""
    @State private var diagnosisCode = ""
    @State private var daysValid = 30
    @State private var validaDesde = Date()
    
    // Medication items (multiple)
    @State private var medications: [MedItem] = []
    @State private var showPatientPicker = false
    @State private var showMedSearch = false
    
    // Templates
    @State private var templates: [RxTemplate] = []
    @State private var showTemplates = false
    @State private var showGuardarPlantilla = false
    @State private var emitiendo = false
    @State private var errorEmision: String?
    @State private var intento = false
    @State private var errorHaptico = 0
    @State private var editarPaciente = false

    // Repetir una receta anterior
    private let prefill: RxPrefill?
    @State private var prefillAplicado = false

    init(prefill: RxPrefill? = nil) {
        self.prefill = prefill
    }
    
    struct MedItem: Identifiable {
        let id = UUID()
        var name = ""
        var genericName = ""
        var amount = ""
        var unit = "mg"
        var frequency = "Cada 8 horas"
        var duration = "7 días"
        var customFrequency = ""
        var customDuration = ""
        var pharmaceuticalForm = ""
        var presentation = ""
        var coberturaPami: String? = nil
        var delCatalogo = false
    }
    
    struct RxTemplate: Decodable, Identifiable {
        let id: String
        let name: String
        let category: String?
        let diagnosis: String?
        let diagnosisCode: String?
        let items: [RxTemplateItem]?
        
        // CodingKeys removed — APIClient.decoder uses .convertFromSnakeCase
    }
    struct RxTemplateItem: Decodable {
        let medicationName: String?
        let dosage: String?
        let frequency: String?
        let duration: String?
        let quantity: Int?
        // CodingKeys removed — APIClient.decoder uses .convertFromSnakeCase
    }
    
    static let units = ["mg", "g", "ml", "gotas", "comp.", "cáps.", "sobres", "ampollas", "puffs", "UI", "mcg", "cucharaditas"]
    static let frequencies = ["Cada 4 horas", "Cada 6 horas", "Cada 8 horas", "Cada 12 horas", "Cada 24 horas",
                              "1 vez al día", "2 veces al día", "3 veces al día",
                              "En ayunas", "Antes de dormir",
                              "Cada 48 horas", "1 vez por semana",
                              "Según necesidad", "Otro"]
    static let durations = ["3 días", "5 días", "7 días", "10 días", "14 días", "21 días",
                            "30 días", "60 días", "90 días", "Uso continuo", "Otro"]
    static let pharmaForms = ["Comprimido", "Comprimido recubierto", "Cápsula", "Gragea",
                              "Jarabe", "Suspensión", "Solución", "Gotas",
                              "Crema", "Pomada", "Gel", "Ungüento",
                              "Inyectable", "Ampolla", "Supositorio", "Óvulo",
                              "Aerosol", "Inhalador", "Parche", "Sobre"]
    
    var body: some View {
        NavigationStack {
            ZStack {
                MediBackground()
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        // Template selector
                        Button { loadTemplates() } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "doc.on.doc")
                                    .font(.system(size: 14))
                                Text("Usar plantilla")
                                    .font(.system(size: 14, weight: .medium))
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11))
                            }
                            .foregroundStyle(Color.mediTeal)
                            .padding(14)
                            .background(Color.mediTealSoft)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.mediTeal.opacity(0.2), lineWidth: 0.5))
                        }
                        
                        // Paciente
                        VStack(spacing: 12) {
                            MediSectionHeader(title: "Paciente", icon: "person.fill")
                            Button { showPatientPicker = true } label: {
                                HStack {
                                    Image(systemName: "magnifyingglass")
                                        .foregroundStyle(Color.mediTeal)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(selectedPatient?.fullName ?? "Buscar paciente por nombre o DNI")
                                            .foregroundStyle(selectedPatient == nil ? Color.mediTextMuted : Color.mediText)
                                        if let p = selectedPatient, let dni = p.dni {
                                            Text("DNI \(dni)").font(.system(size: 12)).foregroundStyle(Color.mediTextMuted)
                                        }
                                    }
                                    Spacer()
                                    Text(selectedPatient == nil ? "Buscar" : "Cambiar")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(Color.mediTeal)
                                }
                                .padding(14)
                                .background(Color.mediBgSoft)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.mediBorder, lineWidth: 0.5))
                            }
                            .mediErrorBorde(errorPaciente != nil)
                            if let e = errorPaciente {
                                MediFieldError(mensaje: e)
                                if selectedPatient != nil {
                                    Button { editarPaciente = true } label: {
                                        Label("Completar datos del paciente", systemImage: "square.and.pencil")
                                            .font(.system(size: 13, weight: .semibold))
                                    }
                                    .foregroundStyle(Color.mediTeal)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            if let p = selectedPatient {
                                CoberturaCard(patient: p)
                            }
                        }
                        .mediElevated()
                        .animation(.snappy, value: errorPaciente)
                        
                        // Diagnóstico
                        VStack(spacing: 12) {
                            MediSectionHeader(title: "Diagnóstico", icon: "stethoscope")
                            MediTextField(label: "Diagnóstico", icon: "text.alignleft", placeholder: "Ej: Faringitis aguda", text: $diagnosis,
                                          error: ver(MediValida.diagnostico(diagnosis), diagnosis))
                            MediTextField(label: "Código CIE-10 (opcional)", icon: "number", placeholder: "Ej: J02.9", text: $diagnosisCode,
                                          error: MediValida.cie10(diagnosisCode))
                        }
                        .mediElevated()
                        
                        // Medicamentos
                        ForEach($medications) { $med in
                            VStack(spacing: 12) {
                                HStack(alignment: .top) {
                                    if med.delCatalogo {
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(med.name).font(.system(size: 17, weight: .bold)).foregroundStyle(Color.mediText)
                                            HStack(spacing: 6) {
                                                Text([med.name == med.genericName ? nil : med.genericName, med.presentation.isEmpty ? nil : med.presentation].compactMap { $0 }.joined(separator: " · "))
                                                    .font(.system(size: 13)).foregroundStyle(Color.mediTextMuted)
                                                if esPami, let c = med.coberturaPami { ChipCobertura(texto: "PAMI \(c)") }
                                            }
                                        }
                                    } else {
                                        MediSectionHeader(title: "Medicamento", icon: "pills.fill")
                                    }
                                    Spacer()
                                    Button {
                                        withAnimation { medications.removeAll { $0.id == med.id } }
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: 20))
                                            .foregroundStyle(Color.mediDanger.opacity(0.6))
                                    }
                                    .accessibilityLabel("Quitar medicamento")
                                }
                                
                                MediTextField(label: "Nombre", icon: "pills", placeholder: "Ej: Amoxicilina", text: $med.name,
                                              error: intento && MediValida.limpio(med.name).isEmpty ? "Completá el nombre del medicamento" : nil)
                                
                                // Dosis: cantidad + unidad
                                HStack(spacing: 8) {
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text("CANTIDAD")
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundStyle(Color.mediTextMuted)
                                            .tracking(0.3)
                                        TextField("500", text: $med.amount)
                                            .font(.system(size: 15))
                                            .keyboardType(.decimalPad)
                                            .padding(14)
                                            .background(Color.mediBgSoft)
                                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.mediBorder, lineWidth: 0.5))
                                            .mediErrorBorde(ver(MediValida.cantidad(med.amount), med.amount) != nil)
                                    }
                                    .frame(maxWidth: .infinity)
                                    
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text("UNIDAD")
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundStyle(Color.mediTextMuted)
                                            .tracking(0.3)
                                        Menu {
                                            ForEach(Self.units, id: \.self) { u in
                                                Button(u) { med.unit = u }
                                            }
                                        } label: {
                                            HStack {
                                                Text(med.unit)
                                                    .font(.system(size: 15))
                                                    .foregroundStyle(Color.mediText)
                                                Spacer()
                                                Image(systemName: "chevron.down")
                                                    .font(.system(size: 10))
                                                    .foregroundStyle(Color.mediTextMuted)
                                            }
                                            .padding(14)
                                            .background(Color.mediBgSoft)
                                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.mediBorder, lineWidth: 0.5))
                                        }
                                    }
                                    .frame(maxWidth: .infinity)
                                }
                                
                                MediFieldError(mensaje: ver(MediValida.cantidad(med.amount), med.amount))

                                // Frecuencia
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("FRECUENCIA")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(Color.mediTextMuted)
                                        .tracking(0.3)
                                    Menu {
                                        ForEach(Self.frequencies, id: \.self) { f in
                                            Button(f) { med.frequency = f }
                                        }
                                    } label: {
                                        HStack {
                                            Image(systemName: "clock")
                                                .font(.system(size: 14))
                                                .foregroundStyle(Color.mediTeal)
                                            Text(med.frequency)
                                                .font(.system(size: 15))
                                                .foregroundStyle(Color.mediText)
                                            Spacer()
                                            Image(systemName: "chevron.down")
                                                .font(.system(size: 10))
                                                .foregroundStyle(Color.mediTextMuted)
                                        }
                                        .padding(14)
                                        .background(Color.mediBgSoft)
                                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.mediBorder, lineWidth: 0.5))
                                    }
                                }
                                if med.frequency == "Otro" {
                                    MediTextField(icon: "clock", placeholder: "Frecuencia personalizada", text: $med.customFrequency,
                                                  error: intento ? MediValida.textoLibre(med.customFrequency, campo: "frecuencia") : nil)
                                }
                                
                                // Duración
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("DURACIÓN")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(Color.mediTextMuted)
                                        .tracking(0.3)
                                    Menu {
                                        ForEach(Self.durations, id: \.self) { d in
                                            Button(d) { med.duration = d }
                                        }
                                    } label: {
                                        HStack {
                                            Image(systemName: "calendar")
                                                .font(.system(size: 14))
                                                .foregroundStyle(Color.mediTeal)
                                            Text(med.duration)
                                                .font(.system(size: 15))
                                                .foregroundStyle(Color.mediText)
                                            Spacer()
                                            Image(systemName: "chevron.down")
                                                .font(.system(size: 10))
                                                .foregroundStyle(Color.mediTextMuted)
                                        }
                                        .padding(14)
                                        .background(Color.mediBgSoft)
                                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.mediBorder, lineWidth: 0.5))
                                    }
                                }
                                if med.duration == "Otro" {
                                    MediTextField(icon: "calendar", placeholder: "Duración personalizada", text: $med.customDuration,
                                                  error: intento ? MediValida.textoLibre(med.customDuration, campo: "duración") : nil)
                                }

                                // Nombre genérico (DCI) — Ley 25.649
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("NOMBRE GENÉRICO (DCI)")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(Color.mediTextMuted)
                                        .tracking(0.3)
                                    TextField("Ej: Ibuprofeno", text: $med.genericName)
                                        .font(.system(size: 15))
                                        .padding(14)
                                        .background(Color.mediBgSoft)
                                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.mediBorder, lineWidth: 0.5))
                                }

                                HStack(spacing: 12) {
                                    // Forma farmacéutica
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text("FORMA FARM.")
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundStyle(Color.mediTextMuted)
                                            .tracking(0.3)
                                        Menu {
                                            ForEach(Self.pharmaForms, id: \.self) { form in
                                                Button(form) { med.pharmaceuticalForm = form }
                                            }
                                        } label: {
                                            HStack {
                                                Text(med.pharmaceuticalForm.isEmpty ? "Seleccionar" : med.pharmaceuticalForm)
                                                    .font(.system(size: 15))
                                                    .foregroundStyle(med.pharmaceuticalForm.isEmpty ? Color.mediTextMuted : Color.mediText)
                                                Spacer()
                                                Image(systemName: "chevron.down")
                                                    .font(.system(size: 10))
                                                    .foregroundStyle(Color.mediTextMuted)
                                            }
                                            .padding(14)
                                            .background(Color.mediBgSoft)
                                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.mediBorder, lineWidth: 0.5))
                                        }
                                    }
                                    .frame(maxWidth: .infinity)

                                    // Presentación
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text("PRESENTACIÓN")
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundStyle(Color.mediTextMuted)
                                            .tracking(0.3)
                                        TextField("Ej: Blister x 20", text: $med.presentation)
                                            .font(.system(size: 15))
                                            .padding(14)
                                            .background(Color.mediBgSoft)
                                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.mediBorder, lineWidth: 0.5))
                                    }
                                    .frame(maxWidth: .infinity)
                                }
                            }
                            .mediElevated()
                        }
                        
                        if medications.isEmpty {
                            Text("Todavía no agregaste medicamentos a esta receta.")
                                .font(.system(size: 14))
                                .foregroundStyle(Color.mediTextMuted)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }

                        // Agregar medicamento: buscador del catálogo oficial
                        Button { showMedSearch = true } label: {
                            Label("Agregar medicamento", systemImage: "plus")
                                .font(.system(size: 16, weight: .semibold))
                        }
                        .buttonStyle(MediButtonStyle())
                        
                        // Fecha de inicio de vigencia (Res. 2214/2025)
                        DatePicker("Válida desde", selection: $validaDesde, in: Calendar.current.startOfDay(for: Date())..., displayedComponents: .date)
                            .font(.system(size: 14))
                            .foregroundStyle(Color.mediText)
                            .tint(Color.mediPrimary)
                            .padding(14)
                            .background(Color.mediSurface)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.mediBorder, lineWidth: 0.5))

                        // Validez
                        HStack {
                            Text("Validez: \(daysValid) días")
                                .font(.system(size: 14))
                                .foregroundStyle(Color.mediText)
                            Spacer()
                            Stepper("", value: $daysValid, in: 1...365, step: 15)
                                .labelsHidden()
                        }
                        .padding(14)
                        .background(Color.mediSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.mediBorder, lineWidth: 0.5))
                        
                        Button {
                            withAnimation(.snappy) { intento = true; errorEmision = nil }
                            if faltante != nil { errorHaptico += 1 } else { Task { await save() } }
                        } label: {
                            if emitiendo {
                                HStack(spacing: 8) { ProgressView().tint(.white); Text("Emitiendo…") }
                            } else {
                                Label("Emitir receta", systemImage: "doc.badge.plus")
                            }
                        }
                        .buttonStyle(MediButtonStyle())
                        .disabled(emitiendo)
                        .sensoryFeedback(.error, trigger: errorHaptico)

                        if let aviso = errorEmision ?? (intento ? faltante.map { "Falta corregir: " + $0 } : nil) {
                            Label(aviso, systemImage: errorEmision == nil ? "info.circle" : "exclamationmark.triangle.fill")
                                .font(.system(size: 13))
                                .foregroundStyle(errorEmision == nil ? Color.mediTextSoft : Color.mediDanger)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .transition(.opacity)
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle(prefill == nil ? "Nueva receta" : "Repetir receta")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }.foregroundStyle(Color.mediTeal)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { loadTemplates() } label: { Label("Usar plantilla", systemImage: "doc.on.doc") }
                        Button { showGuardarPlantilla = true } label: { Label("Guardar como plantilla", systemImage: "square.and.arrow.down") }
                            .disabled(!medications.contains { !$0.name.isEmpty })
                    } label: { Image(systemName: "ellipsis.circle") }
                        .foregroundStyle(Color.mediTeal)
                }
            }
            .onAppear { aplicarPrefill() }
            .sheet(isPresented: $showGuardarPlantilla) {
                GuardarPlantillaSheet { nombre, categoria in
                    NuevaPlantillaRequest(
                        name: nombre, category: categoria,
                        diagnosis: diagnosis.isEmpty ? nil : diagnosis,
                        diagnosisCode: diagnosisCode.isEmpty ? nil : diagnosisCode,
                        items: medications.filter { !$0.name.isEmpty }.map { m in
                            NuevaPlantillaRequest.Item(
                                medicationName: m.name,
                                dosage: m.amount.isEmpty ? nil : "\(m.amount) \(m.unit)",
                                frequency: m.frequency == "Otro" ? m.customFrequency : m.frequency,
                                duration: m.duration == "Otro" ? m.customDuration : m.duration)
                        })
                }
            }
            .sheet(isPresented: $editarPaciente) {
                if let p = selectedPatient { NewPatientView(editar: p) }
            }
            .sheet(isPresented: $showPatientPicker) {
                PatientPickerSheet(patients: patients.filter { $0.isActive }) { p in selectedPatient = p }
            }
            .fullScreenCover(isPresented: $showMedSearch) {
                MedicamentoSearchSheet(esPami: esPami, onSelect: { sel in
                    var m = MedItem()
                    m.genericName = capitalizarPrimera(sel.droga)
                    m.name = sel.marca ?? m.genericName
                    m.presentation = sel.presentacion ?? ""
                    m.pharmaceuticalForm = sel.forma ?? ""
                    m.coberturaPami = sel.coberturaPami
                    m.delCatalogo = true
                    withAnimation { medications.append(m) }
                }, onManual: { texto in
                    var m = MedItem()
                    m.name = texto
                    m.genericName = texto
                    withAnimation { medications.append(m) }
                })
            }
            .sheet(isPresented: $showTemplates) {
                TemplatePickerSheet(templates: templates) { t in
                    applyTemplate(t)
                }
            }
        }
    }
    
    private var esPami: Bool {
        let os = (selectedPatient?.insuranceProvider ?? "").lowercased()
        return os.contains("pami") || os.contains("inssjp")
    }

    private func loadTemplates() {
        Task {
            do {
                let t: [RxTemplate] = try await APIClient.shared.get("/api/v1/prescription-templates")
                await MainActor.run {
                    templates = t
                    showTemplates = true
                }
            } catch {
                showTemplates = true // show empty
            }
        }
    }
    
    private func aplicarPrefill() {
        guard let p = prefill, !prefillAplicado else { return }
        prefillAplicado = true
        selectedPatient = p.patient
        diagnosis = p.diagnosis
        diagnosisCode = p.diagnosisCode ?? ""
        medications = p.items.map { i in
            var m = MedItem()
            m.name = i.name
            m.genericName = i.genericName ?? ""
            m.presentation = i.presentation ?? ""
            m.pharmaceuticalForm = i.pharmaceuticalForm ?? ""
            // La dosis guardada es "500 mg": se separa en cantidad y unidad si la unidad es conocida
            let partes = i.dosage.split(separator: " ", maxSplits: 1).map(String.init)
            if partes.count == 2, Self.units.contains(partes[1]) { m.amount = partes[0]; m.unit = partes[1] } else { m.amount = i.dosage }
            if Self.frequencies.contains(i.frequency) { m.frequency = i.frequency } else if !i.frequency.isEmpty { m.frequency = "Otro"; m.customFrequency = i.frequency }
            if let d = i.duration, !d.isEmpty {
                if Self.durations.contains(d) { m.duration = d } else { m.duration = "Otro"; m.customDuration = d }
            }
            return m
        }
    }

    private func applyTemplate(_ t: RxTemplate) {
        diagnosis = t.diagnosis ?? ""
        diagnosisCode = t.diagnosisCode ?? ""
        if let items = t.items, !items.isEmpty {
            medications = items.map { item in
                var med = MedItem()
                med.name = item.medicationName ?? ""
                if let d = item.dosage { med.amount = d }
                if let f = item.frequency { med.frequency = f }
                if let dur = item.duration { med.duration = dur }
                return med
            }
        }
    }
    
    private func ver(_ e: String?, _ valor: String) -> String? { (intento || !valor.isEmpty) ? e : nil }

    /// Problema con el paciente elegido (DNI / CUIL obligatorios para la receta electrónica).
    private var errorPaciente: String? {
        guard let p = selectedPatient else { return intento ? "Elegí el paciente" : nil }
        if MediValida.dni(p.dni ?? "", obligatorio: true) != nil { return "\(p.fullName) no tiene un DNI válido cargado" }
        let cuilCargado = MediValida.digitos(p.cuil ?? "")
        if !cuilCargado.isEmpty {
            if let e = MediValida.cuil(cuilCargado, dni: p.dni ?? "") { return e }
        } else if MediValida.cuilDesdeDni(p.dni ?? "", sexo: p.gender) == nil {
            return "Falta el CUIL o el sexo de \(p.fullName)"
        }
        return nil
    }

    /// Qué le falta a la receta para poder emitirse (mismas reglas que el servidor).
    private var faltante: String? {
        guard let p = selectedPatient else { return "Elegí el paciente" }
        _ = p
        if let e = errorPaciente { return e }
        if let e = MediValida.diagnostico(diagnosis) { return e }
        if let e = MediValida.cie10(diagnosisCode) { return e }
        let meds = medications.filter { !MediValida.limpio($0.name).isEmpty }
        if meds.isEmpty { return "Agregá al menos un medicamento" }
        if medications.contains(where: { MediValida.limpio($0.name).isEmpty }) { return "Completá el nombre del medicamento o quitalo" }
        for (i, m) in meds.enumerated() {
            let n = meds.count > 1 ? " (medicamento \(i + 1))" : ""
            if let e = MediValida.cantidad(m.amount) { return e + n }
            if m.frequency == "Otro", MediValida.limpio(m.customFrequency).isEmpty { return "Completá la frecuencia" + n }
            if m.duration == "Otro", MediValida.limpio(m.customDuration).isEmpty { return "Completá la duración" + n }
        }
        return nil
    }

    /// Emite la receta en el servidor y recién ahí la guarda en el teléfono,
    /// así nunca queda una receta local que la farmacia no pueda validar.
    private func save() async {
        guard faltante == nil, let patient = selectedPatient else { return }
        emitiendo = true
        errorEmision = nil

        struct PacienteReq: Encodable { let firstName: String; let lastName: String; let phone: String?; let email: String?; let dni: String? }
        struct IdResp: Decodable { let id: String }
        struct ItemReq: Encodable {
            let medicationName: String; let genericName: String?; let dosage: String; let frequency: String
            let duration: String?; let pharmaceuticalForm: String?; let presentation: String?
        }
        struct RecetaReq: Encodable { let patientId: String; let diagnosis: String; let diagnosisCode: String?; let notes: String?; let startsAt: String; let expiresInDays: Int; let items: [ItemReq] }
        struct RecetaResp: Decodable { let id: String; let verificationCode: String? }

        let meds = medications.filter { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }
        func dosis(_ m: MedItem) -> String { "\(m.amount.trimmingCharacters(in: .whitespaces)) \(m.unit)" }
        func frec(_ m: MedItem) -> String { m.frequency == "Otro" ? m.customFrequency : m.frequency }
        func dur(_ m: MedItem) -> String { m.duration == "Otro" ? m.customDuration : m.duration }

        do {
            var pid = patient.remoteId?.uuidString
            if pid == nil {
                let r: IdResp = try await APIClient.shared.post("/api/v1/patients", body: PacienteReq(
                    firstName: patient.firstName, lastName: patient.lastName,
                    phone: patient.phone, email: patient.email, dni: patient.dni))
                patient.remoteId = UUID(uuidString: r.id)
                patient.syncStatus = .synced
                pid = r.id
            }
            let req = RecetaReq(
                patientId: pid ?? "",
                diagnosis: diagnosis.trimmingCharacters(in: .whitespaces),
                diagnosisCode: diagnosisCode.isEmpty ? nil : MediValida.limpio(diagnosisCode).uppercased(),
                notes: nil,
                startsAt: DateFormatter.dateOnly.string(from: validaDesde),
                expiresInDays: daysValid,
                items: meds.map { m in
                    ItemReq(medicationName: m.name, genericName: m.genericName.isEmpty ? nil : m.genericName,
                            dosage: dosis(m), frequency: frec(m), duration: dur(m).isEmpty ? nil : dur(m),
                            pharmaceuticalForm: m.pharmaceuticalForm.isEmpty ? nil : m.pharmaceuticalForm,
                            presentation: m.presentation.isEmpty ? nil : m.presentation)
                })
            let resp: RecetaResp = try await APIClient.shared.post("/api/v1/prescriptions", body: req)

            let expiresAt = Calendar.current.date(byAdding: .day, value: daysValid, to: max(validaDesde, Date())) ?? Date()
            let rx = LocalPrescription(doctorId: UUID(), patient: patient, diagnosis: diagnosis, expiresAt: expiresAt)
            rx.diagnosisCode = diagnosisCode.isEmpty ? nil : MediValida.limpio(diagnosisCode).uppercased()
            rx.remoteId = UUID(uuidString: resp.id)
            rx.verificationCode = resp.verificationCode ?? ("MC-" + String(UUID().uuidString.prefix(8)).uppercased())
            rx.syncStatus = .synced
            for m in meds {
                let item = LocalPrescriptionItem(prescription: rx, medicationName: m.name, dosage: dosis(m), frequency: frec(m))
                item.duration = dur(m).isEmpty ? nil : dur(m)
                item.genericName = m.genericName.isEmpty ? nil : m.genericName
                item.pharmaceuticalForm = m.pharmaceuticalForm.isEmpty ? nil : m.pharmaceuticalForm
                item.presentation = m.presentation.isEmpty ? nil : m.presentation
                modelContext.insert(item)
            }
            modelContext.insert(rx)
            try? modelContext.save()
            emitiendo = false
            MediFeedback.exito("Receta emitida", "\(patient.fullName) la recibe con su código QR")
            dismiss()
        } catch {
            emitiendo = false
            if (error as? APIError)?.requiresLogin == true { return }
            withAnimation(.snappy) {
                errorEmision = (error as? LocalizedError)?.errorDescription ?? "No se pudo emitir la receta. Intentá de nuevo."
            }
        }
    }

    private func syncPrescriptionToServer(_ rx: LocalPrescription, items: [LocalPrescriptionItem], patient: LocalPatient) async {
        struct CreateRxRequest: Encodable {
            let patientId: String
            let diagnosis: String
            let diagnosisCode: String?
            let notes: String?
            let items: [CreateRxItem]
        }
        struct CreateRxItem: Encodable {
            let medicationName: String
            let genericName: String?
            let dosage: String?
            let frequency: String?
            let duration: String?
            let quantity: Int?
            let pharmaceuticalForm: String?
            let presentation: String?
        }
        struct CreateRxResponse: Decodable {
            let id: String
            let verificationCode: String?
            // CodingKeys removed — APIClient.decoder uses .convertFromSnakeCase
        }

        let patientServerId = patient.remoteId?.uuidString ?? patient.id.uuidString
        
        let request = CreateRxRequest(
            patientId: patientServerId,
            diagnosis: rx.diagnosis,
            diagnosisCode: rx.diagnosisCode,
            notes: nil,
            items: items.map { item in
                CreateRxItem(
                    medicationName: item.medicationName,
                    genericName: item.genericName,
                    dosage: item.dosage,
                    frequency: item.frequency,
                    duration: item.duration,
                    quantity: nil,
                    pharmaceuticalForm: item.pharmaceuticalForm,
                    presentation: item.presentation
                )
            }
        )
        
        do {
            let response: CreateRxResponse = try await APIClient.shared.post("/api/v1/prescriptions", body: request)
            // Guardar el remoteId para que el PDF funcione
            await MainActor.run {
                rx.remoteId = UUID(uuidString: response.id)
                if let code = response.verificationCode {
                    rx.verificationCode = code
                }
                try? modelContext.save()
            }
            print("✅ Prescription synced: \(response.id)")
        } catch {
            print("❌ Prescription sync failed: \(error) — will retry later")
        }
    }
}
