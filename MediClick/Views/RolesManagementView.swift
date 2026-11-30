import SwiftUI

// MARK: - API Models

struct OrgMember: Decodable, Identifiable {
    let memberId: String
    let organizationId: String?
    let doctorId: String?
    let staffId: String?
    let isOwner: Bool?
    let isActive: Bool?
    let department: String?
    let roomNumber: String?
    let roleId: String?
    let roleCode: String?
    let roleName: String?
    let roleLevel: Int?
    let roleCategory: String?
    let isClinical: Bool?
    let roleIcon: String?
    let roleColor: String?
    let fullName: String?
    let email: String?
    let phone: String?
    let specialty: String?
    let medicalLicense: String?
    
    var id: String { memberId }
    /** Categoría del rol (si el servidor no la manda: titular → dirección, médico → clínico, staff → administrativo) */
    var categoria: String { roleCategory ?? (staffId != nil ? "administrative" : (isOwner == true ? "directive" : "clinical")) }
    
    // CodingKeys removed — APIClient.decoder uses .convertFromSnakeCase
}

struct RoleOption: Decodable, Identifiable {
    let id: String
    let code: String
    let name: String
    let description: String?
    let category: String
    let isClinical: Bool?
    let requiresLicense: Bool?
    let icon: String?
    let color: String?
    
    // CodingKeys removed — APIClient.decoder uses .convertFromSnakeCase
}

// MARK: - Roles Management View

struct RolesManagementView: View {
    @Environment(AuthManager.self) private var auth
    @State private var members: [OrgMember] = []
    @State private var isLoading = true
    @State private var selectedMember: OrgMember?
    @State private var agregando = false
    
    private var orgId: String { auth.activeOrganization?.id ?? "" }
    
    private var grouped: [(String, [OrgMember])] {
        let categories = ["directive", "leadership", "clinical", "administrative", "external"]
        let labels = ["Dirección", "Jefaturas", "Staff clínico", "Administrativo", "Externo"]
        
        return zip(categories, labels).compactMap { cat, label in
            let items = members.filter { $0.categoria == cat }
            return items.isEmpty ? nil : (label, items)
        }
    }
    
    var body: some View {
        ZStack {
            MediBackground()
            
            if isLoading {
                ProgressView().tint(.mediPrimary)
            } else if members.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "person.3")
                        .font(.system(size: 36))
                        .foregroundStyle(Color.mediTextMuted)
                    Text("Sin miembros registrados")
                        .font(.mediBody())
                        .foregroundStyle(Color.mediTextSoft)
                    Button("Sumar al equipo") { agregando = true }.buttonStyle(MediButtonStyle()).frame(maxWidth: 240)
                }
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        // Stats
                        HStack(spacing: 10) {
                            RoleStatPill(value: members.count, label: "Miembros", icon: "person.2.fill", color: .mediPrimary)
                            RoleStatPill(value: members.filter { $0.isClinical == true }.count, label: "Clínicos", icon: "stethoscope", color: .mediSuccess)
                            RoleStatPill(value: members.filter { $0.categoria == "administrative" }.count, label: "Admin", icon: "briefcase.fill", color: .mediWarning)
                        }
                        
                        ForEach(grouped, id: \.0) { label, items in
                            VStack(alignment: .leading, spacing: 10) {
                                MediSectionHeader(title: label, icon: categoryIcon(label))
                                
                                ForEach(items) { member in
                                    Button { selectedMember = member } label: {
                                        MemberRow(member: member)
                                    }
                                    .buttonStyle(MediPressStyle())
                                }
                            }
                            .mediElevated()
                        }
                    }
                    .padding(20)
                }
            }
        }
        .navigationTitle("Equipo y roles")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { agregando = true } label: { Label("Sumar", systemImage: "person.badge.plus") }
            }
        }
        .sheet(isPresented: $agregando) { AgregarMiembroView(orgId: orgId) { Task { await load() } } }
        .sheet(item: $selectedMember) { member in
            MemberDetailSheet(member: member, orgId: orgId) {
                Task { await load() }
            }
        }
        .task { await load() }
    }
    
    private func load() async {
        guard !orgId.isEmpty else { return }
        do {
            let m: [OrgMember] = try await APIClient.shared.get("/api/v1/organizations/\(orgId)/members")
            await MainActor.run { members = m; isLoading = false }
        } catch {
            await MainActor.run { isLoading = false }
        }
    }
    
    private func categoryIcon(_ label: String) -> String {
        switch label {
        case "Dirección": return "crown.fill"
        case "Jefaturas": return "star.fill"
        case "Staff clínico": return "stethoscope"
        case "Administrativo": return "briefcase.fill"
        default: return "person.fill"
        }
    }
}

// MARK: - Member Row

struct MemberRow: View {
    let member: OrgMember
    
    var body: some View {
        HStack(spacing: 12) {
            MediAvatar(name: member.fullName ?? "?", size: 40)
            
            VStack(alignment: .leading, spacing: 3) {
                Text(member.fullName ?? "Sin nombre")
                    .font(.mediCaption(15))
                    .foregroundStyle(Color.mediText)
                
                HStack(spacing: 6) {
                    if let spec = member.specialty, !spec.isEmpty {
                        Text(spec)
                            .font(.caption)
                            .foregroundStyle(Color.mediTextSoft)
                    }
                    if let mp = member.medicalLicense, !mp.isEmpty {
                        Text("MP \(mp)")
                            .font(.caption)
                            .foregroundStyle(Color.mediTextMuted)
                    }
                }
            }
            
            Spacer()
            
            VStack(alignment: .trailing, spacing: 4) {
                MediBadge(member.roleName ?? "Miembro", color: roleColor(member.categoria))
                if member.isOwner == true {
                    Text("Propietario")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Color.mediDeep)
                }
            }
        }
        .padding(.vertical, 4)
    }
    
    func roleColor(_ category: String) -> Color {
        switch category {
        case "directive": return .mediDeep
        case "leadership": return .mediSuccess
        case "clinical": return .mediCyan
        case "administrative": return .mediWarning
        default: return .mediTextMuted
        }
    }
}

// MARK: - Role Stat Pill

struct RoleStatPill: View {
    let value: Int
    let label: String
    let icon: String
    let color: Color
    
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundStyle(color)
            Text("\(value)")
                .font(.mediNumber(18))
                .foregroundStyle(Color.mediText)
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Color.mediTextSoft)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(color.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(color.opacity(0.12), lineWidth: 1))
    }
}

// MARK: - Member Detail / Change Role Sheet

struct MemberDetailSheet: View {
    let member: OrgMember
    let orgId: String
    var onChanged: (() -> Void)?
    
    @Environment(\.dismiss) private var dismiss
    @State private var roles: [RoleOption] = []
    @State private var selectedRoleCode: String
    @State private var isSaving = false
    @State private var isLoading = true
    
    init(member: OrgMember, orgId: String, onChanged: (() -> Void)? = nil) {
        self.member = member
        self.orgId = orgId
        self.onChanged = onChanged
        _selectedRoleCode = State(initialValue: member.roleCode ?? "")
    }
    
    var body: some View {
        NavigationStack {
            ZStack {
                MediBackground()
                
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        // Profile header
                        VStack(spacing: 12) {
                            MediAvatar(name: member.fullName ?? "?", size: 64)
                            
                            Text(member.fullName ?? "Sin nombre")
                                .font(.mediTitle(20))
                                .foregroundStyle(Color.mediText)
                            
                            if let spec = member.specialty, !spec.isEmpty {
                                Text(spec)
                                    .font(.subheadline)
                                    .foregroundStyle(Color.mediTextSoft)
                            }
                            
                            HStack(spacing: 16) {
                                if let email = member.email {
                                    Label(email, systemImage: "envelope")
                                        .font(.caption)
                                        .foregroundStyle(Color.mediTextMuted)
                                }
                                if let mp = member.medicalLicense {
                                    Label("MP \(mp)", systemImage: "doc.text")
                                        .font(.caption)
                                        .foregroundStyle(Color.mediTextMuted)
                                }
                            }
                            
                            MediBadge(member.roleName ?? "Miembro", color: .mediPrimary)
                        }
                        .frame(maxWidth: .infinity)
                        .mediElevated(padding: 20)
                        
                        // Role selector
                        if isLoading {
                            ProgressView().tint(.mediPrimary).padding()
                        } else {
                            VStack(alignment: .leading, spacing: 12) {
                                MediSectionHeader(title: "Cambiar rol", icon: "arrow.triangle.2.circlepath")
                                
                                ForEach(roles) { role in
                                    let isSelected = role.code == selectedRoleCode
                                    Button {
                                        withAnimation(.easeInOut(duration: 0.15)) {
                                            selectedRoleCode = role.code
                                        }
                                    } label: {
                                        HStack(spacing: 12) {
                                            Image(systemName: role.icon ?? "person.fill")
                                                .font(.system(size: 16))
                                                .foregroundStyle(isSelected ? .white : Color.mediTextSoft)
                                                .frame(width: 36, height: 36)
                                                .background(
                                                    isSelected
                                                    ? Color.mediTeal
                                                    : Color.mediBgSoft
                                                )
                                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                            
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(role.name)
                                                    .font(.mediCaption(14))
                                                    .foregroundStyle(isSelected ? Color.mediPrimary : Color.mediText)
                                                if let desc = role.description {
                                                    Text(desc)
                                                        .font(.caption2)
                                                        .foregroundStyle(Color.mediTextMuted)
                                                        .lineLimit(2)
                                                }
                                            }
                                            
                                            Spacer()
                                            
                                            if isSelected {
                                                Image(systemName: "checkmark.circle.fill")
                                                    .foregroundStyle(Color.mediPrimary)
                                            }
                                        }
                                        .padding(10)
                                        .background(isSelected ? Color.mediCyan.opacity(0.06) : Color.clear)
                                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                .stroke(isSelected ? Color.mediCyan.opacity(0.3) : Color.clear, lineWidth: 1)
                                        )
                                    }
                                    .buttonStyle(MediPressStyle())
                                }
                            }
                            .mediElevated()
                        }
                        
                        if selectedRoleCode != member.roleCode {
                            Button {
                                Task { await changeRole() }
                            } label: {
                                if isSaving {
                                    ProgressView().tint(.white)
                                } else {
                                    Label("Guardar cambio de rol", systemImage: "checkmark.circle.fill")
                                }
                            }
                            .buttonStyle(MediButtonStyle())
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                        }
                    }
                    .padding(20)
                }
                .animation(.easeInOut(duration: 0.2), value: selectedRoleCode)
            }
            .navigationTitle("Miembro")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { dismiss() }
                        .foregroundStyle(Color.mediPrimary)
                }
            }
            .task { await loadRoles() }
        }
    }
    
    private func loadRoles() async {
        do {
            let r: [RoleOption] = try await APIClient.shared.get("/api/v1/roles")
            await MainActor.run { roles = r; isLoading = false }
        } catch {
            await MainActor.run { isLoading = false }
        }
    }
    
    private func changeRole() async {
        isSaving = true
        do {
            struct RoleBody: Encodable { let roleCode: String }
            let _: OrgMember = try await APIClient.shared.put(
                "/api/v1/organizations/\(orgId)/members/\(member.id)/role",
                body: RoleBody(roleCode: selectedRoleCode)
            )
            await MainActor.run {
                onChanged?()
                dismiss()
            }
        } catch {
            await MainActor.run { isSaving = false }
        }
    }
}

// MARK: - Sumar al equipo (secretaría con acceso propio o invitación a otro médico)

struct AgregarMiembroView: View {
    let orgId: String
    var onDone: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var tipo = 0
    @State private var nombre = ""
    @State private var apellido = ""
    @State private var email = ""
    @State private var telefono = ""
    @State private var clave = ""
    @State private var rol = "secretaria"
    @State private var guardando = false
    @State private var error: String?
    @State private var listo: String?
    private let roles = [("secretaria", "Secretaria"), ("recepcionista", "Recepción"), ("administrador", "Administración"), ("facturacion", "Facturación"), ("enfermero", "Enfermería")]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Picker("", selection: $tipo) { Text("Secretaría / staff").tag(0); Text("Otro médico").tag(1) }
                        .pickerStyle(.segmented)
                    if let listo {
                        Label(listo, systemImage: "checkmark.circle.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color(hex: "3C763D"))
                            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(hex: "DFF0D8"), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    if tipo == 0 {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Va a poder gestionar turnos y agenda. No ve historias clínicas.").font(.system(size: 13)).foregroundStyle(Color.mediTextSoft)
                            HStack(spacing: 10) {
                                MediTextField(label: "Nombre", placeholder: "", text: $nombre)
                                MediTextField(label: "Apellido", placeholder: "", text: $apellido)
                            }
                            MediTextField(label: "Email", placeholder: "secretaria@…", text: $email).keyboardType(.emailAddress).textInputAutocapitalization(.never)
                            MediTextField(label: "Teléfono", placeholder: "", text: $telefono).keyboardType(.phonePad)
                            MediTextField(label: "Contraseña inicial", placeholder: "mínimo 8 caracteres", text: $clave).textInputAutocapitalization(.never)
                            Picker("Rol", selection: $rol) { ForEach(roles, id: \.0) { Text($0.1).tag($0.0) } }
                                .pickerStyle(.menu).tint(Color(hex: "1F5130"))
                            Text("Entra en la app o en tusrecetasmed.com/portal con ese email y contraseña.").font(.system(size: 12)).foregroundStyle(Color.mediTextMuted)
                        }
                        .mediElevated()
                    } else {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Le mandamos una invitación por mail para sumarse a tu consultorio con su propia cuenta y su agenda.").font(.system(size: 13)).foregroundStyle(Color.mediTextSoft)
                            MediTextField(label: "Email del médico", placeholder: "dra.perez@…", text: $email).keyboardType(.emailAddress).textInputAutocapitalization(.never)
                        }
                        .mediElevated()
                    }
                    if let error { Text(error).font(.system(size: 13)).foregroundStyle(Color.mediDanger) }
                    Button { Task { await guardar() } } label: {
                        HStack { if guardando { ProgressView().tint(.white) }; Text(tipo == 0 ? "Crear acceso" : "Enviar invitación") }
                    }
                    .buttonStyle(MediButtonStyle()).disabled(guardando)
                }
                .padding(20)
            }
            .background(MediBackground())
            .navigationTitle("Sumar al equipo").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } } }
        }
    }

    private func guardar() async {
        error = nil; listo = nil
        let mail = email.trimmingCharacters(in: .whitespaces).lowercased()
        guard mail.contains("@"), mail.contains(".") else { error = "Ingresá un email válido"; return }
        if tipo == 0 {
            guard !nombre.trimmingCharacters(in: .whitespaces).isEmpty, !apellido.trimmingCharacters(in: .whitespaces).isEmpty else { error = "Completá nombre y apellido"; return }
            guard clave.count >= 8 else { error = "La contraseña tiene que tener al menos 8 caracteres"; return }
        }
        guardando = true; defer { guardando = false }
        do {
            if tipo == 0 {
                struct B: Encodable { let firstName: String; let lastName: String; let email: String; let phone: String; let password: String; let roleCode: String }
                let _: EmptyResponse = try await APIClient.shared.post("/api/v1/organizations/\(orgId)/members/staff",
                    body: B(firstName: nombre, lastName: apellido, email: mail, phone: telefono, password: clave, roleCode: rol))
                listo = "Listo: \(nombre) ya puede entrar con \(mail)."
                nombre = ""; apellido = ""; email = ""; telefono = ""; clave = ""
            } else {
                struct B: Encodable { let email: String; let role: String }
                let _: EmptyResponse = try await APIClient.shared.post("/api/v1/organizations/\(orgId)/invite", body: B(email: mail, role: "doctor"))
                listo = "Invitación enviada a \(mail)."
                email = ""
            }
            MediFeedback.exito("Equipo actualizado")
            onDone()
        } catch { self.error = error.localizedDescription; UINotificationFeedbackGenerator().notificationOccurred(.error) }
    }
}
