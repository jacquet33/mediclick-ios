import SwiftUI
import SwiftData

struct HomeView: View {
    @Environment(AuthManager.self) private var auth
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \LocalAppointment.startTime) private var appointments: [LocalAppointment]
    @Query private var patients: [LocalPatient]
    @Query private var prescriptions: [LocalPrescription]
    @Query private var conversations: [LocalConversation]
    
    @Binding var selectedTab: Int
    @State private var showProfile = false
    @State private var showOrgPicker = false
    @State private var showNotifications = false
    @State private var notificationCount: Int = 0
    
    private var todayAppointments: [LocalAppointment] {
        appointments.filter { Calendar.current.isDateInToday($0.date) && $0.status != "cancelled" }
    }
    private var unreadCount: Int {
        conversations.reduce(0) { $0 + $1.doctorUnreadCount }
    }
    private var activeRx: Int {
        prescriptions.filter { $0.status == "active" }.count
    }
    
    var body: some View {
        NavigationStack {
            ZStack {
                MediBackground()
                
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 22) {
                        // Hero
                        VStack(alignment: .leading, spacing: 14) {
                            HStack(alignment: .top) {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(greeting)
                                        .font(.mediCaption(15))
                                        .foregroundStyle(.white.opacity(0.85))
                                    Text("Dr. \(auth.lastName.isEmpty ? "Doctor" : auth.lastName)")
                                        .font(.mediTitle(28))
                                        .foregroundStyle(.white)
                                }
                                Spacer()
                                Button { showProfile = true } label: {
                                    ZStack {
                                        Circle().fill(.white.opacity(0.2)).frame(width: 54, height: 54)
                                        Circle().stroke(.white.opacity(0.4), lineWidth: 1.5).frame(width: 54, height: 54)
                                        if let data = auth.loadProfileImage(), let ui = UIImage(data: data) {
                                            Image(uiImage: ui).resizable().scaledToFill()
                                                .frame(width: 50, height: 50).clipShape(Circle())
                                        } else {
                                            Image(systemName: "waveform.path.ecg")
                                                .font(.system(size: 23, weight: .medium))
                                                .foregroundStyle(.white)
                                        }
                                    }
                                }
                            }
                            
                            // Org selector
                            if let org = auth.activeOrganization {
                                Button { showOrgPicker = true } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: "building.2.fill")
                                            .font(.system(size: 11))
                                        Text(org.name)
                                            .font(.system(size: 12, weight: .medium))
                                            .lineLimit(1)
                                    }
                                    .foregroundStyle(Color.mediTextSoft)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Color.mediBgSoft)
                                    .clipShape(Capsule())
                                    .overlay(Capsule().stroke(.white.opacity(0.25), lineWidth: 1))
                                }
                            }
                        }
                        .padding(22)
                        .background(ZStack { LinearGradient.mediHero; LinearGradient.mediShine; MediAura() })
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(.white.opacity(0.25), lineWidth: 1))
                        .shadow(color: .mediPrimary.opacity(0.35), radius: 22, y: 10)
                        .mediAparecer(0)
                        
                        // Stats — tappable
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                            Button { selectedTab = 1 } label: {
                                StatCardPro(icon: "calendar.badge.clock", title: "Turnos hoy",
                                            value: "\(todayAppointments.count)", colors: [Color(hex: "2E7240"), Color(hex: "7FB685")])
                            }.buttonStyle(MediPressStyle()).mediAparecer(1)
                            
                            Button { selectedTab = 2 } label: {
                                StatCardPro(icon: "person.2.fill", title: "Pacientes",
                                            value: "\(patients.count)",
                                            colors: [Color(hex: "3C763D"), Color(hex: "275D2B")])
                            }.buttonStyle(MediPressStyle()).mediAparecer(2)
                            
                            Button { selectedTab = 3 } label: {
                                StatCardPro(icon: "cross.case.fill", title: "Recetas",
                                            value: "\(activeRx)", colors: PlataformaConfig.shared.recetas ? [.mediSky, .mediPrimary] : [.gray.opacity(0.6), .gray.opacity(0.4)])
                            }.buttonStyle(MediPressStyle()).mediAparecer(3)
                            
                            Button { selectedTab = 4 } label: {
                                StatCardPro(icon: "message.fill", title: "Mensajes",
                                            value: "\(unreadCount)",
                                            colors: [.mediWarning, Color(red: 0.95, green: 0.55, blue: 0.10)])
                            }.buttonStyle(MediPressStyle()).mediAparecer(4)
                        }
                        
                        // Quick actions
                        VStack(alignment: .leading, spacing: 12) {
                            MediSectionHeader(title: "Acciones rápidas", icon: "bolt.fill")
                            HStack(spacing: 12) {
                                QuickAction(icon: "person.badge.plus", title: "Paciente", colors: [.mediSuccess, .mediCyan]) {
                                    selectedTab = 2
                                }
                                QuickAction(icon: "calendar.badge.plus", title: "Turno", colors: [.mediCyan, .mediSky]) {
                                    selectedTab = 1
                                }
                                QuickAction(icon: "doc.badge.plus", title: PlataformaConfig.shared.recetas ? "Receta" : "Receta · pronto",
                                            colors: PlataformaConfig.shared.recetas ? [.mediSky, .mediPrimary] : [.gray.opacity(0.6), .gray.opacity(0.4)]) {
                                    selectedTab = 3
                                }
                                .opacity(PlataformaConfig.shared.recetas ? 1 : 0.6)
                            }
                        }

                        NavigationLink { SeguimientoView() } label: {
                            HStack(spacing: 14) {
                                Image(systemName: "heart.text.square.fill").font(.system(size: 22)).foregroundStyle(.white)
                                    .frame(width: 48, height: 48).background(LinearGradient.mediHero, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Seguimiento de pacientes").font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.mediText)
                                    Text("Quién respondió, avisos programados y pacientes que vuelven").font(.system(size: 12)).foregroundStyle(Color.mediTextSoft).lineLimit(2)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color(hex: "3C763D"))
                            }
                            .padding(14)
                            .background(Color(hex: "DFF0D8").opacity(0.55), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color(hex: "A8D1AC").opacity(0.6), lineWidth: 0.8))
                        }
                        .buttonStyle(MediPressStyle())
                        .mediAparecer(5)
                        
                        // Appointments
                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                MediSectionHeader(title: "Próximos turnos", icon: "clock.fill")
                                if !todayAppointments.isEmpty {
                                    MediLiveDot()
                                    Button("Ver todos") { selectedTab = 1 }
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(Color.mediPrimary)
                                }
                            }
                            
                            if todayAppointments.isEmpty {
                                EmptyStateMedi(icon: "calendar.badge.checkmark",
                                               title: "Sin turnos hoy",
                                               subtitle: "Tu agenda de hoy está libre")
                                .mediCard()
                            } else {
                                ForEach(Array(todayAppointments.prefix(5).enumerated()), id: \.element.id) { i, appt in
                                    AppointmentRowPro(appointment: appt)
                                        .mediAparecer(i + 6)
                                        .mediScrollReveal()
                                }
                            }
                        }
                    }
                    .padding(20)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 8) {
                        Button { showNotifications = true } label: {
                            ZStack {
                                Circle().fill(LinearGradient.medi([.mediCyan.opacity(0.15), .mediSky.opacity(0.1)]))
                                    .frame(width: 36, height: 36)
                                Image(systemName: "bell.fill")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(LinearGradient.medi([.mediPrimary, .mediDeep]))

                                if notificationCount > 0 {
                                    Text("\(min(notificationCount, 99))")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 2)
                                        .background(Color.mediDanger)
                                        .clipShape(Capsule())
                                        .offset(x: 10, y: -10)
                                }
                            }
                        }

                        Button { showProfile = true } label: {
                            ZStack {
                                Circle().fill(LinearGradient.medi([.mediCyan.opacity(0.15), .mediSky.opacity(0.1)]))
                                    .frame(width: 36, height: 36)
                                Image(systemName: "gearshape.fill")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(LinearGradient.medi([.mediPrimary, .mediDeep]))
                            }
                        }
                    }
                }
            }
            .sheet(isPresented: $showNotifications, onDismiss: { Task { await cargarNoLeidas() } }) { NotificationsView() }
            .task { await cargarNoLeidas() }
            .onReceive(NotificationCenter.default.publisher(for: .nuevaNotificacionPush)) { _ in Task { await cargarNoLeidas() } }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in Task { await cargarNoLeidas() } }
            .sheet(isPresented: $showProfile) { ProfileView() }
            .confirmationDialog("Cambiar consultorio", isPresented: $showOrgPicker, titleVisibility: .visible) {
                ForEach(auth.organizations) { org in
                    Button(org.name) { auth.selectOrganization(org) }
                }
            }
        }
    }
    
    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<12: return "Buenos días"
        case 12..<19: return "Buenas tardes"
        default: return "Buenas noches"
        }
    }
}

struct QuickAction: View {
    let icon: String
    let title: String
    let colors: [Color]
    let action: () -> Void
    @State private var rebote = 0
    
    var body: some View {
        Button { rebote += 1; action() } label: {
            VStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(LinearGradient.medi(colors.map { $0.opacity(0.15) }))
                        .frame(width: 52, height: 52)
                    Image(systemName: icon)
                        .font(.system(size: 21, weight: .medium))
                        .foregroundStyle(LinearGradient.medi(colors))
                        .symbolEffect(.bounce, value: rebote)
                }
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.mediText)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(Color.white.opacity(0.8))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(LinearGradient.mediBorder, lineWidth: 1))
            .shadow(color: .mediPrimary.opacity(0.08), radius: 10, y: 4)
        }
        .buttonStyle(MediPressStyle())
    }
}

struct StatCardPro: View {
    let icon: String
    let title: String
    let value: String
    let colors: [Color]
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill((colors.first ?? .mediTeal).opacity(0.1))
                    .frame(width: 32, height: 32)
                Image(systemName: icon)
                    .font(.system(size: 14))
                    .foregroundStyle(colors.first ?? .mediTeal)
            }
            Group {
                if let n = Int(value) {
                    MediContador(valor: n)
                } else {
                    Text(value).font(.system(size: 24, weight: .medium))
                }
            }
            .foregroundStyle(Color.mediText)
            Text(title)
                .font(.system(size: 11))
                .foregroundStyle(Color.mediTextMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.mediSurface)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.mediBorder, lineWidth: 0.5))
    }
}

struct AppointmentRowPro: View {
    let appointment: LocalAppointment
    
    var body: some View {
        HStack(spacing: 14) {
            VStack(spacing: 3) {
                Image(systemName: "clock.fill").font(.system(size: 10))
                Text(appointment.formattedStartTime)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
            }
            .foregroundStyle(.white)
            .frame(width: 58, height: 52)
            .background(ZStack {
                LinearGradient.medi(MediStatus.gradient(for: appointment.status))
                LinearGradient.mediShine
            })
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: MediStatus.color(for: appointment.status).opacity(0.3), radius: 8, y: 3)
            
            VStack(alignment: .leading, spacing: 5) {
                Text(appointment.patient?.fullName ?? "Paciente")
                    .font(.mediHeadline(15))
                    .foregroundStyle(Color.mediText)
                HStack(spacing: 5) {
                    Image(systemName: "cross.case.fill").font(.system(size: 9))
                    Text(appointment.reason ?? "Consulta").font(.caption).lineLimit(1)
                }
                .foregroundStyle(Color.mediTextSoft)
            }
            
            Spacer()
            
            MediBadge(MediStatus.label(for: appointment.status),
                      color: MediStatus.color(for: appointment.status))
        }
        .mediElevated(padding: 14)
    }
}


extension HomeView {
    /// Cantidad de notificaciones sin leer para la campanita
    func cargarNoLeidas() async {
        struct R: Decodable { let unread: Int }
        if let r: R = try? await APIClient.shared.get("/api/v1/notifications/unread-count") {
            await MainActor.run { notificationCount = r.unread }
        }
    }
}

extension Notification.Name {
    static let nuevaNotificacionPush = Notification.Name("nuevaNotificacionPush")
}
