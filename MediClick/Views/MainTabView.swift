import SwiftUI

struct MainTabView: View {
    @State private var selectedTab = 0
    /// Al salir de una pestaña se rearma: no queda abierta la ficha del paciente anterior ni la búsqueda
    @State private var vuelta: [Int: Int] = [:]
    @Environment(\.scenePhase) private var fase
    private var plataforma = PlataformaConfig.shared

    var body: some View {
        TabView(selection: $selectedTab) {
            HomeView(selectedTab: $selectedTab)
                .tabItem { Label("Inicio", systemImage: "heart.text.clipboard") }
                .tag(0)

            AgendaView().id("agenda-\(vuelta[1, default: 0])")
                .tabItem { Label("Agenda", systemImage: "calendar.badge.clock") }
                .tag(1)

            PatientsView().id("pacientes-\(vuelta[2, default: 0])")
                .tabItem { Label("Pacientes", systemImage: "person.2.fill") }
                .tag(2)

            if plataforma.recetas {
                PrescriptionsView().id("recetas-\(vuelta[3, default: 0])")
                    .tabItem { Label("Recetas", systemImage: "cross.case.fill") }
                    .tag(3)
            }

            MoreView(selectedTab: $selectedTab).id("mas-\(vuelta[4, default: 0])")
                .tabItem { Label("Más", systemImage: "square.grid.2x2.fill") }
                .tag(4)
        }
        .tint(Color.mediPrimary)
        .sensoryFeedback(.selection, trigger: selectedTab)
        .onChange(of: selectedTab) { anterior, _ in vuelta[anterior, default: 0] += 1 }
        .mediExitoHost()
        .task { await plataforma.cargar(); await WidgetSync.preparar() }
        .onChange(of: fase) { _, f in if f == .active { Task { await plataforma.cargar() } } }

    }
}

// MARK: - Más

/// iOS colapsa las pestañas en "More" cuando hay más de cinco, y eso
/// rompe la navegación interna. Con un menú propio controlamos el
/// comportamiento y además queda lugar para crecer.
struct MoreView: View {
    @Binding var selectedTab: Int
    @Environment(AuthManager.self) private var auth

    @State private var showProfile = false
    @State private var showBookingSettings = false
    @State private var showSchedule = false
    @State private var showNotifications = false
    @State private var confirmarBaja = false
    @State private var dandoDeBaja = false
    @State private var errorBaja: String?

    var body: some View {
        NavigationStack {
            ZStack {
                MediBackground()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        // Perfil
                        Button { showProfile = true } label: {
                            HStack(spacing: 14) {
                                if let data = auth.loadProfileImage(), let ui = UIImage(data: data) {
                                    Image(uiImage: ui)
                                        .resizable().scaledToFill()
                                        .frame(width: 56, height: 56)
                                        .clipShape(Circle())
                                        .overlay(Circle().stroke(LinearGradient.mediHero, lineWidth: 2))
                                } else {
                                    MediAvatar(name: auth.fullName.isEmpty ? "Doctor" : auth.fullName, size: 56)
                                }

                                VStack(alignment: .leading, spacing: 3) {
                                    Text("\(auth.prefijo) \(auth.fullName.isEmpty ? "Doctor" : auth.fullName)")
                                        .font(.mediHeadline(16))
                                        .foregroundStyle(Color.mediText)
                                    Text(auth.activeOrganization?.name ?? auth.specialty)
                                        .font(.caption)
                                        .foregroundStyle(Color.mediTextSoft)
                                        .lineLimit(1)
                                }

                                Spacer()

                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundStyle(Color.mediTextMuted)
                            }
                            .mediElevated(padding: 16)
                        }
                        .buttonStyle(MediPressStyle())

                        // Gestión
                        VStack(alignment: .leading, spacing: 4) {
                            MediSectionHeader(title: "Gestión", icon: "briefcase.fill")

                            NavigationLink {
                                SeguimientoView()
                            } label: {
                                MoreRow(icon: "heart.text.square.fill", title: "Seguimiento de pacientes",
                                        subtitle: "Respuestas, avisos y pacientes que vuelven", color: .mediSuccess)
                            }
                            .buttonStyle(MediPressStyle())

                            NavigationLink {
                                WaitlistView()
                            } label: {
                                MoreRow(icon: "bell.badge.fill", title: "Lista de espera",
                                        subtitle: "Pacientes esperando turno", color: .mediCyan)
                            }
                            .buttonStyle(MediPressStyle())

                            NavigationLink {
                                WaitingRoomView()
                            } label: {
                                MoreRow(icon: "chair.lounge.fill", title: "Sala de espera",
                                        subtitle: "Cola de atención en vivo", color: .mediSuccess)
                            }
                            .buttonStyle(MediPressStyle())

                            NavigationLink {
                                RolesManagementView()
                            } label: {
                                MoreRow(icon: "person.3.fill", title: "Equipo y roles",
                                        subtitle: "Gestionar miembros", color: .mediDeep)
                            }
                            .buttonStyle(MediPressStyle())

                        }
                        .mediElevated(padding: 16)

                        // Configuración
                        VStack(alignment: .leading, spacing: 4) {
                            MediSectionHeader(title: "Configuración", icon: "gearshape.fill")

                            NavigationLink {
                                PersonalizarView()
                            } label: {
                                MoreRow(icon: "paintpalette.fill", title: "Personalizá tu app",
                                        subtitle: "Tu foto o logo y los colores del consultorio", color: .mediCyan)
                            }
                            .buttonStyle(MediPressStyle())

                            Button { showSchedule = true } label: {
                                MoreRow(icon: "clock.fill", title: "Mis horarios",
                                        subtitle: "Días y horarios de atención", color: .mediTeal)
                            }
                            .buttonStyle(MediPressStyle())

                            Button { showBookingSettings = true } label: {
                                MoreRow(icon: "link", title: "Reservas online",
                                        subtitle: "Tu enlace para pacientes", color: .mediCyan)
                            }
                            .buttonStyle(MediPressStyle())

                            Button { showNotifications = true } label: {
                                MoreRow(icon: "bell.fill", title: "WhatsApp y avisos",
                                        subtitle: "Confirmaciones y recordatorios automáticos", color: .mediWarning)
                            }
                            .buttonStyle(MediPressStyle())
                        }
                        .mediElevated(padding: 16)

                        // Consultorios
                        if auth.organizations.count > 1 {
                            VStack(alignment: .leading, spacing: 10) {
                                MediSectionHeader(title: "Mis consultorios", icon: "building.2.fill")

                                ForEach(auth.organizations) { org in
                                    Button {
                                        auth.selectOrganization(org)
                                    } label: {
                                        HStack(spacing: 11) {
                                            Circle()
                                                .fill(auth.activeOrganization?.id == org.id
                                                      ? Color.mediSuccess : Color.mediTextMuted.opacity(0.3))
                                                .frame(width: 8, height: 8)
                                            Text(org.name)
                                                .font(.mediCaption(15))
                                                .foregroundStyle(Color.mediText)
                                            Spacer()
                                            if auth.activeOrganization?.id == org.id {
                                                Text("Activo")
                                                    .font(.caption2.weight(.semibold))
                                                    .foregroundStyle(Color.mediSuccess)
                                            }
                                        }
                                        .padding(.vertical, 8)
                                    }
                                    .buttonStyle(MediPressStyle())
                                }
                            }
                            .mediElevated(padding: 16)
                        }

                        Button {
                            auth.logout()
                        } label: {
                            Label("Cerrar sesión", systemImage: "rectangle.portrait.and.arrow.right")
                        }
                        .buttonStyle(MediButtonStyle(isSecondary: true))
                        .padding(.top, 4)

                        Button(role: .destructive) { confirmarBaja = true } label: {
                            if dandoDeBaja { ProgressView() } else {
                                Text("Eliminar mi cuenta").font(.system(size: 14, weight: .medium)).foregroundStyle(Color.mediDanger)
                            }
                        }
                        .buttonStyle(.borderless)
                        .padding(.top, 6)
                        .disabled(dandoDeBaja)
                        if let e = errorBaja {
                            Text(e).font(.caption).foregroundStyle(Color.mediDanger).multilineTextAlignment(.center)
                        }
                        EnlacesLegales()
                            .padding(.top, 6)
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Más")
            .sheet(isPresented: $showProfile) { ProfileView() }
            .sheet(isPresented: $showSchedule) { ScheduleView() }
            .sheet(isPresented: $showBookingSettings) { BookingSettingsView() }
            .sheet(isPresented: $showNotifications) { ReminderSettingsView() }
            .alert("¿Eliminar tu cuenta?", isPresented: $confirmarBaja) {
                Button("Eliminar cuenta", role: .destructive) { Task { await eliminarCuenta() } }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Vas a perder el acceso, tu agenda online se desactiva y se cancela la renovación de tu plan. Por la Ley 26.529, las historias clínicas y recetas que emitiste se conservan de forma segura durante el plazo legal y no se muestran a nadie.")
            }
        }
    }

    private func eliminarCuenta() async {
        struct Req: Encodable { let motivo: String }
        struct Resp: Decodable { let ok: Bool? }
        dandoDeBaja = true
        errorBaja = nil
        do {
            let _: Resp = try await APIClient.shared.post("/api/v1/profile/eliminar-cuenta", body: Req(motivo: "Pedido desde la app de iOS"))
            dandoDeBaja = false
            auth.logout()
        } catch {
            dandoDeBaja = false
            errorBaja = (error as? LocalizedError)?.errorDescription ?? "No se pudo eliminar la cuenta. Escribinos a support@tusrecetasmed.com."
        }
    }
}

struct MoreRow: View {
    let icon: String
    let title: String
    let subtitle: String
    let color: Color

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(LinearGradient.medi([color.opacity(0.18), color.opacity(0.07)]))
                    .frame(width: 40, height: 40)
                    .shadow(color: color.opacity(0.2), radius: 4, y: 2)
                    .shadow(color: Color.black.opacity(0.04), radius: 1, y: 0.5)
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(color)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.mediCaption(15))
                    .foregroundStyle(Color.mediText)
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(Color.mediTextSoft)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.mediTextMuted)
        }
        .padding(.vertical, 10)
    }
}
