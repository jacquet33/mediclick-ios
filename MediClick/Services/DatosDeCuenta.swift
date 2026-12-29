import SwiftUI
import SwiftData

/// Los pacientes y turnos que se guardan en el teléfono son de UNA cuenta y UN consultorio.
/// Al entrar con otra cuenta (o cambiar de consultorio) se borran las copias locales y se vuelven a bajar.
/// Nunca borra nada del servidor.
enum DatosDeCuenta {
    private static let marca = "datos_locales_de"

    /// Cuenta + consultorio con sesión iniciada; nil si no hay sesión
    static var actual: String? {
        guard KeychainHelper.load(key: "access_token") != nil,
              let doctor = UserDefaults.standard.string(forKey: "doctor_id"), !doctor.isEmpty else { return nil }
        return "\(doctor)|\(UserDefaults.standard.string(forKey: "active_org_id") ?? "")".lowercased()
    }

    static func esDe(_ cuenta: String) -> Bool { UserDefaults.standard.string(forKey: marca) == cuenta }

    /// Deja las copias locales listas para esta cuenta. Lanza error si no se pudieron limpiar.
    @MainActor
    static func preparar(_ cuenta: String, _ context: ModelContext) throws {
        guard !esDe(cuenta) else { return }
        try borrarCopias(context)
        UserDefaults.standard.set(cuenta, forKey: marca)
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
}

/// Muestra la app recién cuando las copias del teléfono son de la cuenta que inició sesión.
struct SoloMisDatos<Contenido: View>: View {
    @Environment(AuthManager.self) private var auth
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var fase
    @ViewBuilder var contenido: () -> Contenido
    @State private var lista: String?
    @State private var error = false

    private var cuenta: String { "\(auth.doctorId)|\(auth.activeOrganization?.id ?? "")".lowercased() }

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
            if f == .active, lista == cuenta { Task { await DatosDeCuenta.bajarPacientes(cuenta, context) } }
        }
    }

    @MainActor
    private func preparar() async {
        let c = cuenta
        error = false
        // Un ciclo para que se cierren las pantallas que muestran los datos anteriores
        await Task.yield()
        do { try DatosDeCuenta.preparar(c, context) } catch { self.error = true; return }
        lista = c
        await DatosDeCuenta.bajarPacientes(c, context)
    }
}
