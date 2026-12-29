import Foundation
import UIKit
import Observation

@Observable
final class AuthManager {
    var isAuthenticated: Bool = false
    var organizations: [OrgInfo] = []
    var activeOrganization: OrgInfo?
    var isLoading: Bool = false
    var errorMessage: String?
    
    // Doctor data
    var doctorId: String = ""
    var firstName: String = ""
    var lastName: String = ""
    var email: String = ""
    var specialty: String = "Clínica médica"
    var medicalLicense: String = ""
    var avatarUrl: String?
    /// "Dr.", "Dra." u "Od." (lo elige el profesional)
    var prefijo: String = UserDefaults.standard.string(forKey: "title_prefix") ?? "Dr."
    
    var fullName: String { "\(firstName) \(lastName)".trimmingCharacters(in: .whitespaces) }
    
    struct OrgInfo: Identifiable, Codable, Equatable {
        let id: String
        let orgDoctorId: String
        let name: String
        let type: String
        let role: String
    }
    
    init() {
        if KeychainHelper.load(key: "access_token") != nil {
            isAuthenticated = true
            restoreDoctorData()
            // Sesiones guardadas por versiones anteriores sin el identificador del médico
            if doctorId.isEmpty, let m = DatosDeCuenta.medico {
                doctorId = m
                UserDefaults.standard.set(m, forKey: "doctor_id")
            }
        }
    }
    
    // MARK: - Login
    
    func login(email: String, password: String) async {
        await MainActor.run { isLoading = true; errorMessage = nil }
        
        do {
            let body: [String: String] = ["email": email, "password": password]
            let data = try JSONSerialization.data(withJSONObject: body)
            
            var request = URLRequest(url: URL(string: "\(APIConfig.baseURL)/api/v1/auth/login")!)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = data
            
            let (responseData, response) = try await URLSession.shared.data(for: request)
            
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                throw AuthError.invalidCredentials
            }
            
            let json = try JSONSerialization.jsonObject(with: responseData) as? [String: Any]
            try await processLoginResponse(json)
            
        } catch {
            await MainActor.run {
                errorMessage = "Email o contraseña incorrectos"
                isLoading = false
            }
        }
    }
    
    private func processLoginResponse(_ json: [String: Any]?) async throws {
        if let accessToken = json?["accessToken"] as? String,
           let refreshToken = json?["refreshToken"] as? String {
            KeychainHelper.save(key: "access_token", value: accessToken)
            KeychainHelper.save(key: "refresh_token", value: refreshToken)
        }
        
        let orgs: [OrgInfo]
        if let orgArray = json?["organizations"] as? [[String: Any]] {
            orgs = orgArray.compactMap { o in
                guard let id = (o["org_id"] as? String) ?? (o["orgId"] as? String),
                      let name = (o["org_name"] as? String) ?? (o["name"] as? String)
                else { return nil }
                return OrgInfo(
                    id: id,
                    orgDoctorId: (o["org_doctor_id"] as? String) ?? "",
                    name: name,
                    type: (o["org_type"] as? String) ?? (o["type"] as? String) ?? "individual",
                    role: (o["role"] as? String) ?? "doctor"
                )
            }
        } else {
            orgs = []
        }

        let doc = json?["doctor"] as? [String: Any]
        // El login manda "user_id"; el alta manda "id". El token siempre trae el mismo dato.
        let dId = (doc?["id"] as? String) ?? (doc?["user_id"] as? String) ?? DatosDeCuenta.medico ?? ""
        let fName = (doc?["first_name"] as? String) ?? (doc?["firstName"] as? String) ?? ""
        let lName = (doc?["last_name"] as? String) ?? (doc?["lastName"] as? String) ?? ""
        let mail = doc?["email"] as? String ?? ""
        let spec = doc?["specialty"] as? String ?? "Clínica médica"
        let lic = (doc?["medical_license"] as? String) ?? (doc?["medicalLicense"] as? String) ?? ""
        let avatar = (doc?["avatar_url"] as? String) ?? (doc?["avatarUrl"] as? String)
        let pref = (doc?["title_prefix"] as? String) ?? (doc?["titlePrefix"] as? String)
        
        await MainActor.run {
            self.doctorId = dId
            self.firstName = fName
            self.lastName = lName
            self.email = mail
            self.specialty = spec
            self.medicalLicense = lic
            self.avatarUrl = avatar
            if let pref, !pref.isEmpty { self.prefijo = pref; UserDefaults.standard.set(pref, forKey: "title_prefix") }
            self.organizations = orgs
            self.activeOrganization = orgs.first
            if let first = orgs.first {
                UserDefaults.standard.set(first.id, forKey: "active_org_id")
            }
            self.isAuthenticated = true
            self.isLoading = false
            self.persistDoctorData()
            UserDefaults.standard.set(dId, forKey: "doctor_id")
        }
    }
    

    // MARK: - Alta de médico (igual que tusrecetasmed.com/medicos)

    struct RefepsCheck: Decodable {
        let consultado: Bool
        let encontrado: Bool
        let esMedico: Bool
        let matriculaVigente: Bool
    }

    struct RegistroMedico {
        var prefijo: String            // "Dr." | "Dra."
        var nombre: String
        var apellido: String
        var dni: String
        var email: String
        var celular: String
        var password: String
        var tipoMatricula: String      // "MP" | "MN"
        var provincia: String
        var matricula: String
        var especialidad: String
        var fotoDni: Data?             // JPEG, frente (obligatoria)
        var fotoDniDorso: Data?        // JPEG, dorso (obligatoria)
        var fotoCredencial: Data?      // JPEG (opcional)
    }

    /// ¿El DNI figura como médico en REFEPS (SISA)? nil si no se pudo consultar
    func consultarRefeps(dni: String) async -> RefepsCheck? {
        let d = dni.filter(\.isNumber)
        guard d.count >= 7, var comps = URLComponents(string: "\(APIConfig.baseURL)/api/v1/verification/refeps") else { return nil }
        comps.queryItems = [URLQueryItem(name: "dni", value: d)]
        guard let url = comps.url, let res = try? await URLSession.shared.data(from: url),
              (res.1 as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONDecoder().decode(RefepsCheck.self, from: res.0)
    }

    /// Crea la cuenta, envía DNI + matrícula para verificar y deja la sesión iniciada. Devuelve un error legible o nil.
    func registrarMedico(_ r: RegistroMedico) async -> String? {
        guard r.fotoDni != nil, r.fotoDniDorso != nil else { return "Subí las dos fotos de tu DNI: frente y dorso." }
        await MainActor.run { isLoading = true; errorMessage = nil }
        defer { Task { @MainActor in self.isLoading = false } }
        func post(_ path: String, _ body: [String: Any], method: String = "POST", token: String? = nil, org: String? = nil) async throws -> (Int, [String: Any]?) {
            var req = URLRequest(url: URL(string: "\(APIConfig.baseURL)\(path)")!)
            req.httpMethod = method
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            if let token { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
            if let org { req.setValue(org, forHTTPHeaderField: "x-organization-id") }
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (data, resp) = try await URLSession.shared.data(for: req)
            return ((resp as? HTTPURLResponse)?.statusCode ?? 0, try? JSONSerialization.jsonObject(with: data) as? [String: Any])
        }
        func mensaje(_ j: [String: Any]?) -> String {
            if let m = j?["message"] as? String { return m }
            if let l = j?["message"] as? [String] { return l.joined(separator: ", ") }
            if let e = j?["errors"] as? [String] { return e.joined(separator: ", ") }
            return "No se pudo crear la cuenta. Intentá de nuevo."
        }
        do {
            let telefono = r.celular.filter(\.isNumber)
            let (st, json) = try await post("/api/v1/auth/register", [
                "email": r.email.trimmingCharacters(in: .whitespaces).lowercased(), "password": r.password,
                "firstName": r.nombre.trimmingCharacters(in: .whitespaces), "lastName": r.apellido.trimmingCharacters(in: .whitespaces),
                "phone": telefono.isEmpty ? "" : "+54" + telefono, "medicalLicense": r.matricula.trimmingCharacters(in: .whitespaces),
                "specialty": r.especialidad,
            ])
            guard st == 200 || st == 201, let token = json?["accessToken"] as? String else { return mensaje(json) }
            let org = ((json?["organizations"] as? [[String: Any]])?.first?["org_id"] as? String)
            var verif: [String: Any] = [
                "dni": r.dni.filter(\.isNumber), "licenseType": r.tipoMatricula, "medicalLicense": r.matricula,
                "specialty": r.especialidad,
            ]
            if r.tipoMatricula == "MP" { verif["province"] = r.provincia }
            if let f = r.fotoDni { verif["dniDocument"] = "data:image/jpeg;base64," + f.base64EncodedString() }
            if let f = r.fotoDniDorso { verif["dniDocumentBack"] = "data:image/jpeg;base64," + f.base64EncodedString() }
            if let f = r.fotoCredencial { verif["document"] = "data:image/jpeg;base64," + f.base64EncodedString() }
            // La cuenta ya existe: si falla el envío de las fotos se entra igual y se completa desde la web
            let (vs, vj) = (try? await post("/api/v1/verification", verif, token: token, org: org)) ?? (599, ["message": "no se pudieron enviar las fotos"])
            _ = try? await post("/api/v1/profile", ["titlePrefix": r.prefijo], method: "PUT", token: token, org: org)
            try await processLoginResponse(json)
            if vs >= 400 { return "Cuenta creada. Falta verificar la matrícula: \(mensaje(vj)). Completalo en tusrecetasmed.com/portal." }
            return nil
        } catch {
            return "Sin conexión. Revisá internet e intentá de nuevo."
        }
    }

    // MARK: - OAuth
    
    func loginWithApple(identityToken: String, authorizationCode: String,
                        fullName: PersonNameComponents?, email: String?) async {
        await MainActor.run { isLoading = true; errorMessage = nil }
        
        do {
            var body: [String: Any] = [
                "identityToken": identityToken,
                "authorizationCode": authorizationCode,
                "soloExistente": true
            ]
            if let name = fullName {
                body["fullName"] = ["givenName": name.givenName ?? "", "familyName": name.familyName ?? ""]
            }
            if let email { body["email"] = email }
            
            let data = try JSONSerialization.data(withJSONObject: body)
            var request = URLRequest(url: URL(string: "\(APIConfig.baseURL)/api/v1/auth/apple")!)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = data
            
            let (responseData, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                let msg = (try? JSONSerialization.jsonObject(with: responseData) as? [String: Any])?["message"] as? String
                throw NSError(domain: "apple", code: 1, userInfo: [NSLocalizedDescriptionKey: msg ?? "Error con Apple Sign-In"])
            }
            let json = try JSONSerialization.jsonObject(with: responseData) as? [String: Any]
            try await processLoginResponse(json)
        } catch {
            await MainActor.run {
                errorMessage = (error as NSError).domain == "apple" ? (error as NSError).localizedDescription : "Error con Apple Sign-In"
                isLoading = false
            }
        }
    }
    
    /// Google: OAuth con PKCE en ASWebAuthenticationSession (cliente iOS, sin secreto) → id_token → /api/v1/auth/google
    func loginWithGoogle() async {
        await MainActor.run { isLoading = true; errorMessage = nil }
        do {
            let idToken = try await GoogleOAuth.idToken()
            var request = URLRequest(url: URL(string: "\(APIConfig.baseURL)/api/v1/auth/google")!)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: ["idToken": idToken, "intent": "doctor", "soloExistente": true])
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                let msg = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["message"]
                throw NSError(domain: "google", code: 1, userInfo: [NSLocalizedDescriptionKey: (msg as? String) ?? "No se pudo ingresar con Google"])
            }
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            try await processLoginResponse(json)
        } catch GoogleOAuth.Cancelado.cancelado {
            await MainActor.run { isLoading = false }
        } catch {
            await MainActor.run {
                errorMessage = (error as NSError).localizedDescription
                isLoading = false
            }
        }
    }
    
    // MARK: - Session
    
    func logout() {
        WidgetSync.olvidar()
        PushManager.shared.darDeBajaAlSalir()
        DatosDeCuenta.borrarArchivosTemporales()
        KeychainHelper.delete(key: "access_token")
        KeychainHelper.delete(key: "refresh_token")
        KeychainHelper.delete(key: "segundo_factor")
        UserDefaults.standard.removeObject(forKey: "doctor_data")
        // La foto y los colores son de esta cuenta: no quedan para el próximo que inicie sesión
        for k in ["profile_image", "title_prefix", "tema_primario", "tema_fondo", "tema_nombre", "dias_prueba", "primeros_pasos", "pp_personalizar", "pp_horarios", "pp_link", "doctor_id", "active_org_id", "app_acceso_ok"] { UserDefaults.standard.removeObject(forKey: k) }
        TemaApp.shared.aplicar(primario: nil, fondo: nil)
        isAuthenticated = false
        organizations = []
        activeOrganization = nil
        doctorId = ""
        firstName = ""; lastName = ""; email = ""; medicalLicense = ""; avatarUrl = nil
    }
    
    func selectOrganization(_ org: OrgInfo) {
        activeOrganization = org
        UserDefaults.standard.set(org.id, forKey: "active_org_id")
    }

    /// El APIClient lee esto para saber si la sesión sigue viva
    var hasValidSession: Bool {
        KeychainHelper.load(key: "access_token") != nil
    }
    
    // MARK: - Profile image
    
    /// Guarda la foto o logo en el celular y la sube al servidor, así se ve también en la web
    /// y en la página de turnos que ven los pacientes.
    func saveProfileImage(_ data: Data) {
        guard let jpeg = AuthManager.achicar(data) else { return }
        UserDefaults.standard.set(jpeg, forKey: "profile_image")
        let url = "data:image/jpeg;base64," + jpeg.base64EncodedString()
        avatarUrl = url
        persistDoctorData()
        Task { await subirFoto(url) }
    }

    /// Foto o logo del profesional: la del servidor (la cargada en la web o por el administrador) o la elegida en el celular
    func loadProfileImage() -> Data? {
        if let a = avatarUrl, a.hasPrefix("data:image"), let coma = a.firstIndex(of: ","),
           let d = Data(base64Encoded: String(a[a.index(after: coma)...])) { return d }
        return UserDefaults.standard.data(forKey: "profile_image")
    }

    /// Cuadrada de hasta 640 px y menos de ~280 KB (el servidor acepta hasta 400 KB en base64)
    static func achicar(_ data: Data) -> Data? {
        guard let img = UIImage(data: data) else { return nil }
        let lado = min(img.size.width, img.size.height)
        let recorte = CGRect(x: (img.size.width - lado) / 2, y: (img.size.height - lado) / 2, width: lado, height: lado)
        let destino = min(640, lado)
        let r = UIGraphicsImageRenderer(size: CGSize(width: destino, height: destino))
        let out = r.image { _ in
            img.draw(in: CGRect(x: -recorte.minX * destino / lado, y: -recorte.minY * destino / lado,
                                width: img.size.width * destino / lado, height: img.size.height * destino / lado))
        }
        var q: CGFloat = 0.82
        var d = out.jpegData(compressionQuality: q)
        while let x = d, x.count > 280_000, q > 0.3 { q -= 0.12; d = out.jpegData(compressionQuality: q) }
        return d
    }

    private func subirFoto(_ dataUrl: String) async {
        struct Body: Encodable { let avatarUrl: String }
        struct Ok: Decodable {}
        let _: Ok? = try? await APIClient.shared.put("/api/v1/profile", body: Body(avatarUrl: dataUrl))
    }

    /// Trae del servidor la foto actual (por si la cambió en la web o se la cargó el administrador)
    func refrescarFoto() async {
        guard isAuthenticated, let data = try? await APIClient.shared.download("/api/v1/profile"),
              let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        let doc = (j["doctor"] as? [String: Any]) ?? j
        let av = (doc["avatar_url"] as? String) ?? (doc["avatarUrl"] as? String)
        let pref = (doc["title_prefix"] as? String) ?? (doc["titlePrefix"] as? String)
        await MainActor.run {
            if let pref, !pref.isEmpty, pref != self.prefijo { self.prefijo = pref; UserDefaults.standard.set(pref, forKey: "title_prefix") }
            if av != self.avatarUrl { self.avatarUrl = av; self.persistDoctorData() }
        }
    }
    
    // MARK: - Persistence
    
    private func persistDoctorData() {
        let dict: [String: Any] = [
            "doctorId": doctorId, "firstName": firstName, "lastName": lastName,
            "email": email, "specialty": specialty, "medicalLicense": medicalLicense,
            "avatarUrl": avatarUrl ?? "",
            "organizations": organizations.map {
                ["id": $0.id, "orgDoctorId": $0.orgDoctorId, "name": $0.name, "type": $0.type, "role": $0.role]
            }
        ]
        if let data = try? JSONSerialization.data(withJSONObject: dict) {
            UserDefaults.standard.set(data, forKey: "doctor_data")
        }
    }
    
    private func restoreDoctorData() {
        guard let data = UserDefaults.standard.data(forKey: "doctor_data"),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return }
        
        doctorId = dict["doctorId"] as? String ?? ""
        firstName = dict["firstName"] as? String ?? ""
        lastName = dict["lastName"] as? String ?? ""
        email = dict["email"] as? String ?? ""
        specialty = dict["specialty"] as? String ?? "Clínica médica"
        medicalLicense = dict["medicalLicense"] as? String ?? ""
        let av = dict["avatarUrl"] as? String
        avatarUrl = (av?.isEmpty ?? true) ? nil : av
        
        if let orgArray = dict["organizations"] as? [[String: String]] {
            organizations = orgArray.compactMap { o in
                guard let id = o["id"], let name = o["name"] else { return nil }
                return OrgInfo(id: id, orgDoctorId: o["orgDoctorId"] ?? "",
                               name: name, type: o["type"] ?? "individual", role: o["role"] ?? "doctor")
            }
            let savedId = UserDefaults.standard.string(forKey: "active_org_id")
            activeOrganization = organizations.first { $0.id == savedId } ?? organizations.first
            if let active = activeOrganization {
                UserDefaults.standard.set(active.id, forKey: "active_org_id")
            }
        }
    }
    
    var needsLicense: Bool { medicalLicense.isEmpty || medicalLicense.hasPrefix("PENDING_") }
    
    func updateLicense(license: String, specialty: String) async {
        guard let token = KeychainHelper.load(key: "access_token") else { return }
        do {
            let body: [String: String] = ["medicalLicense": license, "specialty": specialty]
            let data = try JSONSerialization.data(withJSONObject: body)
            var request = URLRequest(url: URL(string: "\(APIConfig.baseURL)/api/v1/profile")!)
            request.httpMethod = "PUT"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            request.httpBody = data
            _ = try await URLSession.shared.data(for: request)
            await MainActor.run {
                self.medicalLicense = license
                self.specialty = specialty
                self.persistDoctorData()
            }
        } catch { }
    }
}

enum AuthError: Error, LocalizedError {
    case invalidCredentials
    case networkError
    var errorDescription: String? {
        switch self {
        case .invalidCredentials: return "Email o contraseña incorrectos"
        case .networkError: return "Error de conexión"
        }
    }
}
