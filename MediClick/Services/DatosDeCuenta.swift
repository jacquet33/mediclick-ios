import SwiftUI
import SwiftData

/// Los pacientes y turnos que se guardan en el teléfono son de UNA cuenta y UN consultorio.
/// Al entrar con otra cuenta (o cambiar de consultorio) se borran las copias locales y se vuelven a bajar.
/// Nunca borra nada del servidor.
/// PDF temporal para ver o compartir
enum ArchivoPDF {
    struct Invalido: LocalizedError { var errorDescription: String? { "El archivo llegó incompleto. Intentá de nuevo." } }

    static func guardar(_ data: Data, nombre: String) throws -> URL {
        guard data.starts(with: Data("%PDF".utf8)) else { throw Invalido() }
        let limpio = nombre.components(separatedBy: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_- ")).inverted).joined()
            .trimmingCharacters(in: .whitespaces).replacingOccurrences(of: " ", with: "_")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(limpio).pdf")
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }
}

enum DatosDeCuenta {
    private static let marca = "datos_locales_de"

    /// Médico con sesión iniciada: sale del propio token de acceso (campo "sub"), que siempre lo trae.
    static var medico: String? {
        guard let token = KeychainHelper.load(key: "access_token") else { return nil }
        let partes = token.split(separator: ".")
        guard partes.count == 3 else { return nil }
        var b = partes[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b.count % 4 != 0 { b += "=" }
        guard let d = Data(base64Encoded: b),
              let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let sub = j["sub"] as? String, !sub.isEmpty else { return nil }
        return sub.lowercased()
    }

    /// Cuenta + consultorio con sesión iniciada; nil si no hay sesión
    static var actual: String? {
        guard let medico else { return nil }
        return "\(medico)|\(UserDefaults.standard.string(forKey: "active_org_id") ?? "")".lowercased()
    }

    static func esDe(_ cuenta: String) -> Bool { UserDefaults.standard.string(forKey: marca) == cuenta }

    /// Deja las copias locales listas para esta cuenta. Lanza error si no se pudieron limpiar.
    @MainActor
    static func preparar(_ cuenta: String, _ context: ModelContext) throws {
        guard !esDe(cuenta) else { return }
        try borrarCopias(context)
        UserDefaults.standard.set(cuenta, forKey: marca)
    }

    /// Borra los PDF que quedan en el teléfono al compartir historias, recetas y comprobantes
    static func borrarArchivosTemporales() {
        let fm = FileManager.default
        for u in (try? fm.contentsOfDirectory(at: fm.temporaryDirectory, includingPropertiesForKeys: nil)) ?? [] where u.pathExtension.lowercased() == "pdf" {
            try? fm.removeItem(at: u)
        }
    }

    /// Borra las copias del teléfono (no toca el servidor)
    @MainActor
    static func borrarCopias(_ context: ModelContext) throws {
        UserDefaults.standard.removeObject(forKey: marca)
        try borrar(LocalPatient.self, context)      // arrastra turnos, historias, recetas y chats
        try borrar(LocalAppointment.self, context)
        try borrar(LocalMedicalRecord.self, context)
        try borrar(LocalPrescription.self, context)
        try borrar(LocalPrescriptionItem.self, context)
        try borrar(LocalConversation.self, context)
        try borrar(LocalMessage.self, context)
        try borrar(LocalNotification.self, context)
        try borrar(LocalDoctor.self, context)
    }

    @MainActor
    private static func borrar<T: PersistentModel>(_ tipo: T.Type, _ context: ModelContext) throws {
        for x in try context.fetch(FetchDescriptor<T>()) { context.delete(x) }
        try context.save()
    }

    // MARK: - Pacientes

    private struct Pagina: Decodable { let data: [Remoto]; let total: Int }
    private struct Remoto: Decodable {
        let id: UUID
        let firstName: String?
        let lastName: String?
        let dni: String?
        let cuil: String?
        let phone: String?
        let email: String?
        let dateOfBirth: String?
        let gender: String?
        let insuranceProvider: String?
        let insuranceNumber: String?
        let allergies: [String]?
        let chronicConditions: [String]?
    }

    /// Baja del servidor la lista completa de pacientes del consultorio activo y completa la del teléfono
    @MainActor
    static func bajarPacientes(_ cuenta: String, _ context: ModelContext) async {
        var pagina = 1
        while pagina <= 200 {
            guard let r: Pagina = try? await APIClient.shared.get("/api/v1/patients", query: ["page": "\(pagina)", "limit": "100"]),
                  !Task.isCancelled, actual == cuenta, esDe(cuenta) else { return }
            var locales: [UUID: LocalPatient] = [:]
            for p in (try? context.fetch(FetchDescriptor<LocalPatient>())) ?? [] { if let id = p.remoteId { locales[id] = p } }
            for s in r.data {
                let p: LocalPatient
                if let ya = locales[s.id] { p = ya } else {
                    p = LocalPatient(doctorId: UUID(), firstName: "", lastName: "")
                    p.remoteId = s.id
                    context.insert(p)
                    locales[s.id] = p
                }
                p.firstName = s.firstName ?? ""
                p.lastName = s.lastName ?? ""
                p.dni = s.dni
                p.cuil = s.cuil
                p.phone = s.phone
                p.email = s.email
                p.dateOfBirth = s.dateOfBirth.flatMap { DateFormatter.dateOnly.date(from: String($0.prefix(10))) }
                p.gender = s.gender ?? "not_specified"
                p.insuranceProvider = s.insuranceProvider
                p.insuranceNumber = s.insuranceNumber
                p.allergies = s.allergies ?? []
                p.chronicConditions = s.chronicConditions ?? []
                p.syncStatus = .synced
                p.lastSyncedAt = Date()
            }
            try? context.save()
            if r.data.isEmpty || pagina * 100 >= r.total { return }
            pagina += 1
        }
    }

    // MARK: - Turnos

    private struct Turno: Decodable {
        let id: UUID
        let status: String
        let date: String
        let startTime: String
        let endTime: String
        let reason: String?
        let notes: String?
        let isFirstVisit: Bool?
        let patientId: UUID?
        let patientName: String?
        let patientPhone: String?
        let insuranceProvider: String?
    }

    /// Baja los turnos del último mes y los próximos 6, para que Inicio y el calendario se vean completos sin tocar cada día
    @MainActor
    static func bajarTurnos(_ cuenta: String, _ context: ModelContext) async {
        let cal = Calendar.current
        let hoy = cal.startOfDay(for: Date())
        guard let desde = cal.date(byAdding: .day, value: -31, to: hoy), let hasta = cal.date(byAdding: .day, value: 183, to: hoy) else { return }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        guard let remotos: [Turno] = try? await APIClient.shared.get("/api/v1/appointments", query: ["from": f.string(from: desde), "to": f.string(from: hasta)]),
              !Task.isCancelled, actual == cuenta, esDe(cuenta) else { return }

        var pacientes: [UUID: LocalPatient] = [:]
        for p in (try? context.fetch(FetchDescriptor<LocalPatient>())) ?? [] { if let id = p.remoteId { pacientes[id] = p } }
        var locales: [UUID: LocalAppointment] = [:]
        for a in (try? context.fetch(FetchDescriptor<LocalAppointment>())) ?? [] { if let id = a.remoteId { locales[id] = a } }

        func momento(_ dia: Date, _ hora: String) -> Date {
            let h = hora.split(separator: ":").compactMap { Int($0) }
            return cal.date(bySettingHour: h.first ?? 0, minute: h.count > 1 ? h[1] : 0, second: 0, of: dia) ?? dia
        }

        for t in remotos {
            guard let dia = f.date(from: String(t.date.prefix(10))) else { continue }
            let turno: LocalAppointment
            if let ya = locales[t.id] { turno = ya } else {
                if t.status == "cancelled" { continue }
                let paciente: LocalPatient
                if let pid = t.patientId, let p = pacientes[pid] { paciente = p } else {
                    let partes = (t.patientName ?? "Paciente").split(separator: " ", maxSplits: 1).map(String.init)
                    paciente = LocalPatient(doctorId: UUID(), firstName: partes.first ?? "Paciente", lastName: partes.count > 1 ? partes[1] : "")
                    paciente.remoteId = t.patientId
                    paciente.phone = t.patientPhone
                    paciente.insuranceProvider = t.insuranceProvider
                    paciente.syncStatus = .synced
                    context.insert(paciente)
                    if let pid = t.patientId { pacientes[pid] = paciente }
                }
                turno = LocalAppointment(doctorId: UUID(), patient: paciente, date: dia, startTime: dia, endTime: dia)
                turno.remoteId = t.id
                context.insert(turno)
                locales[t.id] = turno
            }
            turno.date = dia
            turno.startTime = momento(dia, t.startTime)
            turno.endTime = momento(dia, t.endTime)
            turno.status = t.status
            turno.reason = t.reason
            turno.notes = t.notes
            turno.isFirstVisit = t.isFirstVisit ?? false
            turno.syncStatus = .synced
            turno.lastSyncedAt = Date()
        }
        try? context.save()
    }

    /// Pacientes primero, así los turnos se enlazan con su ficha
    @MainActor
    static func bajarTodo(_ cuenta: String, _ context: ModelContext) async {
        await bajarPacientes(cuenta, context)
        await bajarTurnos(cuenta, context)
    }
}

/// Muestra la app recién cuando las copias del teléfono son de la cuenta que inició sesión.
struct SoloMisDatos<Contenido: View>: View {
    @Environment(AuthManager.self) private var auth
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var fase
    @ViewBuilder var contenido: () -> Contenido
    @State private var lista: String?
    @State private var error = false

    private var cuenta: String {
        "\(DatosDeCuenta.medico ?? "")|\(auth.activeOrganization?.id ?? UserDefaults.standard.string(forKey: "active_org_id") ?? "")".lowercased()
    }

    var body: some View {
        Group {
            if lista == cuenta {
                contenido()
            } else if error {
                VStack(spacing: 16) {
                    Text("No pudimos preparar los datos de tu cuenta").font(.headline).multilineTextAlignment(.center)
                    Button("Reintentar") { Task { await preparar() } }.buttonStyle(MediButtonStyle())
                    Button("Cerrar sesión") { auth.logout() }.buttonStyle(MediButtonStyle(isSecondary: true))
                }
                .padding(28)
            } else {
                MarcaAnimada()
            }
        }
        .task(id: cuenta) { await preparar() }
        .onChange(of: fase) { _, f in
            if f == .active, lista == cuenta { Task { await DatosDeCuenta.bajarTodo(cuenta, context) } }
        }
    }

    @MainActor
    private func preparar() async {
        let c = cuenta
        DatosDeCuenta.borrarArchivosTemporales()
        guard DatosDeCuenta.medico != nil else { return }   // se está cerrando la sesión
        error = false
        // Un ciclo para que se cierren las pantallas que muestran los datos anteriores
        await Task.yield()
        do { try DatosDeCuenta.preparar(c, context) } catch { self.error = true; return }
        lista = c
        await DatosDeCuenta.bajarTodo(c, context)
    }
}
