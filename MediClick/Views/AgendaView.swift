import SwiftUI
import SwiftData

// MARK: - Server Response Models (for sync)

/// Respuesta de GET /api/v1/appointments?date=YYYY-MM-DD
private struct AgendaResponse: Decodable {
    let appointments: [ServerAppointment]
}

private struct ServerAppointment: Decodable {
    let id: String
    let status: String
    let date: String
    let startTime: String
    let endTime: String
    let reason: String?
    let notes: String?
    let isFirstVisit: Bool?
    let patientName: String?
    let patientId: String?
    let patientPhone: String?
    let insuranceProvider: String?
    let insurancePlan: String?
    // No CodingKeys — APIClient.decoder usa .convertFromSnakeCase
    // que ya convierte start_time → startTime automáticamente.
    // CodingKeys manuales con raw values snake_case conflictuaban
    // con esa estrategia, causando que la decodificación falle.
}

// MARK: - AgendaView

struct AgendaView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \LocalAppointment.startTime) private var appointments: [LocalAppointment]
    @State private var selectedDate = Date()
    @State private var displayedMonth = Date()
    @State private var calendarExpanded = true
    @State private var showNewAppointment = false
    @State private var monthTransitionDirection: Edge = .trailing
    @State private var isSyncing = false

    private let calendar = Calendar.current

    private var dayAppointments: [LocalAppointment] {
        appointments.filter { calendar.isDate($0.date, inSameDayAs: selectedDate) }
    }
    
    /// Fechas que tienen al menos un turno (para mostrar dots)
    private var datesWithAppointments: Set<DateComponents> {
        Set(appointments.map { calendar.dateComponents([.year, .month, .day], from: $0.date) })
    }
    
    var body: some View {
        NavigationStack {
            ZStack {
                MediBackground()
                
                VStack(spacing: 0) {
                    // ─── Calendario ────────────────────────────
                    VStack(spacing: 0) {
                        monthHeader
                        weekdayLabels
                        
                        if calendarExpanded {
                            monthGrid
                                .transition(.opacity.combined(with: .move(edge: .top)))
                        } else {
                            weekStrip
                                .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                    .background(
                        Color.white.opacity(0.5)
                            .clipShape(
                                RoundedRectangle(cornerRadius: 20, style: .continuous)
                            )
                            .shadow(color: .mediPrimary.opacity(0.04), radius: 8, y: 4)
                            .padding(.horizontal, 8)
                    )
                    
                    // ─── Separador con fecha seleccionada ──────
                    selectedDateHeader
                    
                    // ─── Lista de turnos ───────────────────────
                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 12) {
                            if dayAppointments.isEmpty {
                                EmptyStateMedi(
                                    icon: "calendar.badge.plus",
                                    title: "Sin turnos",
                                    subtitle: "No hay turnos para este día",
                                    actionTitle: "Agendar turno"
                                ) { showNewAppointment = true }
                                .padding(.top, 40)
                            } else {
                                ForEach(Array(dayAppointments.enumerated()), id: \.element.id) { i, appt in
                                    NavigationLink {
                                        AppointmentDetailView(appointment: appt)
                                    } label: {
                                        AppointmentRowPro(appointment: appt)
                                    }
                                    .buttonStyle(MediPressStyle())
                                    .mediAparecer(i)
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 20)
                    }
                }
            }
            .navigationTitle("Agenda")
            // El calendario queda fijo arriba: con el título grande, al deslizar los turnos tapaba el nombre del mes
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 12) {
                        // Botón Hoy
                        if !calendar.isDateInToday(selectedDate) {
                            Button {
                                withAnimation(.spring(response: 0.35)) {
                                    selectedDate = Date()
                                    displayedMonth = Date()
                                }
                            } label: {
                                Text("Hoy")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(Color.mediCyan)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(Color.mediCyan.opacity(0.12))
                                    .clipShape(Capsule())
                            }
                        }
                        
                        // Botón nuevo turno
                        Button { showNewAppointment = true } label: {
                            ZStack {
                                Circle()
                                    .fill(LinearGradient.mediHero)
                                    .frame(width: 34, height: 34)
                                Image(systemName: "plus")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                            .shadow(color: .mediCyan.opacity(0.4), radius: 8, y: 3)
                        }
                    }
                }
                
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        withAnimation(.spring(response: 0.3)) {
                            calendarExpanded.toggle()
                        }
                    } label: {
                        Image(systemName: calendarExpanded ? "chevron.up.circle" : "chevron.down.circle")
                            .font(.system(size: 20))
                            .foregroundStyle(Color.mediPrimary.opacity(0.6))
                    }
                }
            }
            .sheet(isPresented: $showNewAppointment, onDismiss: {
                Task { await syncAppointments(for: selectedDate) }
            }) {
                NewAppointmentView()
            }
            .task {
                await syncAppointments(for: selectedDate)
            }
            .onChange(of: selectedDate) { _, newDate in
                Task { await syncAppointments(for: newDate) }
            }
            .refreshable {
                await syncAppointments(for: selectedDate)
            }
        }
    }

    // MARK: - Server Sync

    /// Sincroniza turnos desde el servidor para la fecha dada
    private func syncAppointments(for date: Date) async {
        guard !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }

        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        let dateStr = f.string(from: date)
        let cuenta = DatosDeCuenta.actual

        do {
            let response: AgendaResponse = try await APIClient.shared.get(
                "/api/v1/appointments",
                query: ["date": dateStr]
            )

            await MainActor.run {
                // Si mientras tanto se cambió de cuenta, esta respuesta ya no corresponde
                guard let cuenta, cuenta == DatosDeCuenta.actual, DatosDeCuenta.esDe(cuenta) else { return }
                mergeServerAppointments(response.appointments, on: date)
            }
        } catch {
            // Silently fail — the user sees whatever is in local cache
            print("Sync failed: \(error)")
        }
    }

    /// Upsert de turnos del servidor en SwiftData
    @MainActor
    private func mergeServerAppointments(_ serverAppts: [ServerAppointment], on date: Date) {
        let tf = DateFormatter()
        tf.dateFormat = "HH:mm:ss"
        let tfShort = DateFormatter()
        tfShort.dateFormat = "HH:mm"

        // IDs remotos que vienen del server
        let serverIds = Set(serverAppts.compactMap { UUID(uuidString: $0.id) })

        // Buscar appointments locales para este día que tienen remoteId
        let existingLocal = appointments.filter {
            calendar.isDate($0.date, inSameDayAs: date) && $0.remoteId != nil
        }

        for sAppt in serverAppts {
            guard let remoteUUID = UUID(uuidString: sAppt.id) else { continue }

            // Parse times
            let startDate = tf.date(from: sAppt.startTime) ?? tfShort.date(from: sAppt.startTime) ?? date
            let endDate = tf.date(from: sAppt.endTime) ?? tfShort.date(from: sAppt.endTime) ?? date

            // Ajustar fecha+hora para que el Date tenga la fecha correcta
            let startComponents = calendar.dateComponents([.hour, .minute, .second], from: startDate)
            let endComponents = calendar.dateComponents([.hour, .minute, .second], from: endDate)
            let fullStart = calendar.date(bySettingHour: startComponents.hour ?? 0,
                                           minute: startComponents.minute ?? 0,
                                           second: startComponents.second ?? 0,
                                           of: date) ?? date
            let fullEnd = calendar.date(bySettingHour: endComponents.hour ?? 0,
                                         minute: endComponents.minute ?? 0,
                                         second: endComponents.second ?? 0,
                                         of: date) ?? date

            if let existing = existingLocal.first(where: { $0.remoteId == remoteUUID }) {
                // UPDATE: actualizar estado y datos
                existing.status = sAppt.status
                existing.reason = sAppt.reason
                existing.notes = sAppt.notes
                existing.startTime = fullStart
                existing.endTime = fullEnd
                existing.syncStatus = .synced
                existing.lastSyncedAt = Date()
            } else {
                // INSERT: crear nuevo LocalAppointment
                // Buscar o crear paciente
                var patient: LocalPatient? = nil
                if let patientIdStr = sAppt.patientId, let patientUUID = UUID(uuidString: patientIdStr) {
                    // Buscar paciente local por remoteId
                    let descriptor = FetchDescriptor<LocalPatient>(
                        predicate: #Predicate { $0.remoteId == patientUUID }
                    )
                    patient = try? modelContext.fetch(descriptor).first

                    if patient == nil {
                        // Crear paciente mínimo desde datos del server
                        let nameParts = (sAppt.patientName ?? "Paciente").split(separator: " ", maxSplits: 1)
                        let firstName = String(nameParts.first ?? "Paciente")
                        let lastName = nameParts.count > 1 ? String(nameParts.last!) : ""

                        let newPatient = LocalPatient(doctorId: UUID(), firstName: firstName, lastName: lastName)
                        newPatient.remoteId = patientUUID
                        newPatient.phone = sAppt.patientPhone
                        newPatient.insuranceProvider = sAppt.insuranceProvider
                        newPatient.syncStatus = .synced
                        newPatient.lastSyncedAt = Date()
                        modelContext.insert(newPatient)
                        patient = newPatient
                    }
                }

                let newAppt = LocalAppointment(
                    doctorId: UUID(),
                    patient: patient ?? LocalPatient(doctorId: UUID(), firstName: sAppt.patientName ?? "Paciente", lastName: ""),
                    date: date,
                    startTime: fullStart,
                    endTime: fullEnd
                )
                newAppt.remoteId = remoteUUID
                newAppt.status = sAppt.status
                newAppt.reason = sAppt.reason
                newAppt.notes = sAppt.notes
                newAppt.isFirstVisit = sAppt.isFirstVisit ?? false
                newAppt.syncStatus = .synced
                newAppt.lastSyncedAt = Date()

                // Si el paciente no tenía ID remoto, insertar el paciente placeholder también
                if patient == nil {
                    modelContext.insert(newAppt.patient!)
                }
                modelContext.insert(newAppt)
            }
        }

        // DELETE: eliminar turnos locales que ya no existen en el servidor
        for local in existingLocal {
            if let rid = local.remoteId, !serverIds.contains(rid) {
                modelContext.delete(local)
            }
        }

        try? modelContext.save()
    }

    // MARK: - Month Header (< Septiembre 2026 >)
    
    private var monthHeader: some View {
        HStack {
            Button { changeMonth(by: -1) } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.mediPrimary)
                    .frame(width: 36, height: 36)
                    .background(Color.mediPrimary.opacity(0.08))
                    .clipShape(Circle())
            }
            
            Spacer()
            
            Text(monthYearString(from: displayedMonth))
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.mediText)
                .contentTransition(.numericText())
            
            Spacer()
            
            Button { changeMonth(by: 1) } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.mediPrimary)
                    .frame(width: 36, height: 36)
                    .background(Color.mediPrimary.opacity(0.08))
                    .clipShape(Circle())
            }
        }
        .padding(.horizontal, 4)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }
    
    // MARK: - Weekday Labels (Lun Mar Mié ...)
    
    private var weekdayLabels: some View {
        let symbols = ["D", "L", "M", "M", "J", "V", "S"]
        let start = calendar.firstWeekday - 1
        let reordered: [String] = {
            var r: [String] = []
            for i in 0..<7 { r.append(symbols[(start + i) % 7]) }
            return r
        }()
        
        return HStack(spacing: 0) {
            ForEach(Array(reordered.enumerated()), id: \.offset) { _, symbol in
                Text(symbol)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.mediTextMuted)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.bottom, 6)
    }
    
    // MARK: - Month Grid (calendario completo)
    
    private var monthGrid: some View {
        let days = generateMonthDays(for: displayedMonth)
        let rows = days.chunked(into: 7)
        
        return VStack(spacing: 4) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, week in
                HStack(spacing: 0) {
                    ForEach(Array(week.enumerated()), id: \.offset) { _, day in
                        if let date = day {
                            CalendarDayCell(
                                date: date,
                                isSelected: calendar.isDate(date, inSameDayAs: selectedDate),
                                isToday: calendar.isDateInToday(date),
                                isCurrentMonth: calendar.isDate(date, equalTo: displayedMonth, toGranularity: .month),
                                hasAppointments: datesWithAppointments.contains(
                                    calendar.dateComponents([.year, .month, .day], from: date)
                                )
                            ) {
                                withAnimation(.spring(response: 0.25)) {
                                    selectedDate = date
                                }
                            }
                        } else {
                            Color.clear.frame(maxWidth: .infinity, minHeight: 40)
                        }
                    }
                }
            }
        }
        .padding(.bottom, 8)
        .gesture(
            DragGesture(minimumDistance: 50)
                .onEnded { value in
                    if value.translation.width < -50 {
                        changeMonth(by: 1)
                    } else if value.translation.width > 50 {
                        changeMonth(by: -1)
                    }
                }
        )
    }
    
    // MARK: - Week Strip (vista compacta - solo semana actual)
    
    private var weekStrip: some View {
        let weekDates = currentWeekDates()
        
        return HStack(spacing: 6) {
            ForEach(weekDates, id: \.self) { date in
                CalendarDayCell(
                    date: date,
                    isSelected: calendar.isDate(date, inSameDayAs: selectedDate),
                    isToday: calendar.isDateInToday(date),
                    isCurrentMonth: true,
                    hasAppointments: datesWithAppointments.contains(
                        calendar.dateComponents([.year, .month, .day], from: date)
                    )
                ) {
                    withAnimation(.spring(response: 0.25)) {
                        selectedDate = date
                    }
                }
            }
        }
        .padding(.bottom, 8)
    }
    
    // MARK: - Selected Date Header
    
    private var selectedDateHeader: some View {
        HStack(spacing: 8) {
            Image(systemName: "calendar")
                .font(.system(size: 13))
                .foregroundStyle(Color.mediCyan)
            
            Text(selectedDateString)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Color.mediText)
            
            if !dayAppointments.isEmpty {
                Text("·")
                    .foregroundStyle(Color.mediTextMuted)
                Text("\(dayAppointments.count) turno\(dayAppointments.count == 1 ? "" : "s")")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.mediCyan)
            }
            
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }
    
    // MARK: - Helpers
    
    private func changeMonth(by value: Int) {
        withAnimation(.spring(response: 0.35)) {
            if let newMonth = calendar.date(byAdding: .month, value: value, to: displayedMonth) {
                displayedMonth = newMonth
            }
        }
    }
    
    private func monthYearString(from date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_AR")
        f.dateFormat = "MMMM yyyy"
        return f.string(from: date).capitalized
    }
    
    private var selectedDateString: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_AR")
        f.dateFormat = "EEEE d 'de' MMMM"
        let texto = f.string(from: selectedDate)
        return texto.prefix(1).uppercased() + texto.dropFirst()
    }
    
    private func currentWeekDates() -> [Date] {
        guard let weekStart = calendar.dateInterval(of: .weekOfYear, for: selectedDate)?.start else {
            return []
        }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: weekStart) }
    }
    
    /// Generar días del mes incluyendo días vacíos al inicio para alinear columnas
    private func generateMonthDays(for month: Date) -> [Date?] {
        guard let range = calendar.range(of: .day, in: .month, for: month),
              let firstDay = calendar.date(from: calendar.dateComponents([.year, .month], from: month))
        else { return [] }
        
        // Calcular offset: cuántos días en blanco antes del día 1
        let weekday = calendar.component(.weekday, from: firstDay)
        // Ajustar para que lunes = 0
        let firstWeekday = calendar.firstWeekday
        let offset = (weekday - firstWeekday + 7) % 7
        
        var days: [Date?] = Array(repeating: nil, count: offset)
        
        for day in range {
            if let date = calendar.date(byAdding: .day, value: day - 1, to: firstDay) {
                days.append(date)
            }
        }
        
        // Rellenar la última semana para completar la grilla
        while days.count % 7 != 0 {
            days.append(nil)
        }
        
        return days
    }
}

// MARK: - CalendarDayCell

struct CalendarDayCell: View {
    let date: Date
    let isSelected: Bool
    let isToday: Bool
    let isCurrentMonth: Bool
    let hasAppointments: Bool
    let action: () -> Void
    
    private var dayNumber: String {
        Calendar.current.component(.day, from: date).description
    }
    
    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Text(dayNumber)
                    .font(.system(size: 15, weight: isSelected || isToday ? .bold : .medium, design: .rounded))
                    .foregroundStyle(dayTextColor)
                
                // Dot indicator
                Circle()
                    .fill(hasAppointments
                          ? (isSelected ? .white : Color.mediCyan)
                          : .clear)
                    .frame(width: 5, height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(
                Group {
                    if isSelected {
                        LinearGradient.mediHero
                            .clipShape(Circle())
                    } else if isToday {
                        Circle()
                            .stroke(Color.mediCyan, lineWidth: 1.5)
                    }
                }
                .frame(width: 38, height: 38)
            )
        }
        .buttonStyle(MediPressStyle())
        .opacity(isCurrentMonth ? 1.0 : 0.3)
    }
    
    private var dayTextColor: Color {
        if isSelected { return .white }
        if !isCurrentMonth { return Color.mediTextMuted }
        if isToday { return Color.mediCyan }
        return Color.mediText
    }
}

// MARK: - Array Extension

extension Array {
    func chunked(into size: Int) -> [[Element]] {
        stride(from: 0, to: count, by: size).map {
            Array(self[$0..<Swift.min($0 + size, count)])
        }
    }
}

// MARK: - DayChip (kept for backward compatibility)

struct DayChip: View {
    let date: Date
    let isSelected: Bool
    let count: Int
    let action: () -> Void
    
    private var dayName: String { date.formatted(.dateTime.weekday(.abbreviated)).capitalized }
    private var dayNumber: String { date.formatted(.dateTime.day()) }
    private var isToday: Bool { Calendar.current.isDateInToday(date) }
    
    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Text(dayName)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(isSelected ? .white.opacity(0.9) : Color.mediTextSoft)
                Text(dayNumber)
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .foregroundStyle(isSelected ? .white : Color.mediText)
                if count > 0 {
                    Circle()
                        .fill(isSelected ? .white : Color.mediCyan)
                        .frame(width: 5, height: 5)
                } else {
                    Circle().fill(.clear).frame(width: 5, height: 5)
                }
            }
            .frame(width: 52, height: 72)
            .background(
                ZStack {
                    if isSelected {
                        LinearGradient.mediHero
                        LinearGradient.mediShine
                    } else {
                        Color.white.opacity(0.7)
                    }
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(isSelected ? .white.opacity(0.3) : (isToday ? Color.mediCyan.opacity(0.5) : Color.mediPrimary.opacity(0.12)),
                            lineWidth: isToday && !isSelected ? 1.5 : 1)
            )
            .shadow(color: isSelected ? .mediCyan.opacity(0.35) : .mediPrimary.opacity(0.06),
                    radius: isSelected ? 12 : 4, y: isSelected ? 5 : 1)
        }
        .buttonStyle(MediPressStyle())
    }
}

// MARK: - Appointment Detail

struct AppointmentDetailView: View {
    let appointment: LocalAppointment
    @Environment(\.modelContext) private var modelContext
    @State private var cerrandoConsulta = false
    @State private var comprobante = false
    
    var body: some View {
        ZStack {
            MediBackground()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    // Header
                    VStack(spacing: 12) {
                        MediAvatar(name: appointment.patient?.fullName ?? "?", size: 64)
                        Text(appointment.patient?.fullName ?? "Paciente")
                            .font(.mediTitle(21))
                            .foregroundStyle(Color.mediText)
                        MediBadge(MediStatus.label(for: appointment.status),
                                  color: MediStatus.color(for: appointment.status))
                    }
                    .frame(maxWidth: .infinity)
                    .mediElevated(padding: 20)
                    
                    VStack(spacing: 12) {
                        MediSectionHeader(title: "Detalle del turno", icon: "calendar")
                        MediInfoRow(icon: "calendar", label: "Fecha", value: appointment.date.formatted(date: .long, time: .omitted))
                        MediInfoRow(icon: "clock.fill", label: "Hora", value: appointment.formattedStartTime)
                        if let reason = appointment.reason {
                            MediInfoRow(icon: "cross.case.fill", label: "Motivo", value: reason)
                        }
                        if appointment.isFirstVisit {
                            MediInfoRow(icon: "star.fill", label: "Tipo", value: "Primera visita")
                        }
                    }
                    .mediElevated()
                    
                    // Contacto rápido
                    if let phone = appointment.patient?.phone, !phone.isEmpty {
                        HStack(spacing: 10) {
                            Link(destination: URL(string: "tel:\(phone)")!) {
                                Label("Llamar", systemImage: "phone.fill")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(Color.mediSuccess)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .background(Color.mediSuccess.opacity(0.1))
                                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            }

                            Button {
                                let msg = WhatsAppHelper.appointmentMessage(
                                    patientName: appointment.patient?.fullName ?? "",
                                    date: appointment.date.formatted(date: .long, time: .omitted),
                                    time: appointment.formattedStartTime
                                )
                                WhatsAppHelper.open(phone: phone, message: msg)
                            } label: {
                                Label("WhatsApp", systemImage: "message.fill")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(Color(hex: "25D366"))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .background(Color(hex: "25D366").opacity(0.1))
                                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            }
                        }
                        .mediElevated(padding: 14)
                    }

                    VStack(spacing: 10) {
                        if appointment.status == "pending_payment" {
                            HStack(spacing: 8) {
                                Image(systemName: "creditcard.fill")
                                    .foregroundStyle(Color.mediWarning)
                                Text("Esperando seña del paciente")
                                    .font(.caption)
                                    .foregroundStyle(Color.mediWarning)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(12)
                            .background(Color.mediWarning.opacity(0.08))
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        if appointment.status == "pending_approval" {
                            Button {
                                Task { await changeApptStatus(appointment, to: "confirmed") }
                            } label: {
                                Label("Aprobar turno", systemImage: "checkmark.circle.fill")
                            }
                            .buttonStyle(MediButtonStyle(colors: [.mediSuccess]))
                        }
                        if appointment.status == "pending" {
                            Button {
                                Task { await changeApptStatus(appointment, to: "confirmed") }
                            } label: {
                                Label("Confirmar turno", systemImage: "checkmark.circle.fill")
                            }
                            .buttonStyle(MediButtonStyle(colors: [.mediSuccess]))
                        }
                        if appointment.status == "confirmed" {
                            Button {
                                Task { await changeApptStatus(appointment, to: "in_progress") }
                            } label: {
                                Label("Iniciar consulta", systemImage: "play.circle.fill")
                            }
                            .buttonStyle(MediButtonStyle())
                        }
                        if appointment.status == "in_progress" {
                            Button {
                                if appointment.remoteId != nil { cerrandoConsulta = true }
                                else { Task { await changeApptStatus(appointment, to: "completed") } }
                            } label: {
                                Label("Finalizar consulta", systemImage: "checkmark.seal.fill")
                            }
                            .buttonStyle(MediButtonStyle(colors: [.mediSuccess]))
                        }
                        if appointment.status == "completed", appointment.remoteId != nil {
                            Button { comprobante = true } label: {
                                Label("Comprobante para reintegro", systemImage: "doc.text.fill")
                            }
                            .buttonStyle(MediButtonStyle())
                            Button { cerrandoConsulta = true } label: {
                                Label("Resumen y seguimiento", systemImage: "heart.text.square")
                            }
                            .buttonStyle(MediButtonStyle(isSecondary: true))
                        }
                        if appointment.status != "cancelled" && appointment.status != "completed" {
                            Button {
                                Task { await changeApptStatus(appointment, to: "cancelled") }
                            } label: {
                                Label("Cancelar turno", systemImage: "xmark.circle")
                            }
                            .buttonStyle(MediButtonStyle(isSecondary: true))
                        }
                    }
                    .padding(.top, 4)
                }
                .padding(20)
            }
        }
        .navigationTitle("Turno")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $comprobante) {
            ComprobanteView(appointmentId: appointment.remoteId?.uuidString.lowercased())
        }
        .sheet(isPresented: $cerrandoConsulta) {
            CierreConsultaView(appointmentId: appointment.remoteId?.uuidString.lowercased() ?? "", nombre: appointment.patient?.fullName ?? "") { hecho in
                if hecho { withAnimation(.snappy) { appointment.status = "completed" }; try? modelContext.save() }
            }
        }
    }
    
    private func changeApptStatus(_ appt: LocalAppointment, to status: String) async {
        struct StatusUpdate: Encodable { let status: String }
        do {
            let _: EmptyResponse = try await APIClient.shared.put(
                "/api/v1/appointments/\(appt.remoteId?.uuidString ?? "")/status",
                body: StatusUpdate(status: status)
            )
            await MainActor.run {
                withAnimation(.snappy) { appt.status = status }
                try? modelContext.save()
                MediFeedback.exito("Turno actualizado", MediStatus.label(for: status))
            }
        } catch {
            // silently fail
        }
    }
}


// MARK: - New Appointment

struct NewAppointmentView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \LocalPatient.lastName) private var patients: [LocalPatient]
    
    @State private var selectedPatient: LocalPatient?
    @State private var date = Date()
    // Próximo cuarto de hora con al menos 15 min de margen (antes era "ahora" y el servidor lo rechazaba por pasado)
    @State private var startTime = NewAppointmentView.proximoHorario()
    @State private var reason = ""
    @State private var isFirstVisit = false
    @State private var diasAtencion: Set<Int>? = nil
    @State private var diasBloqueados: Set<String> = []
    @State private var errorTexto: String?
    @State private var conflictoTexto: String?

    static func proximoHorario(desde ahora: Date = Date()) -> Date {
        let cal = Calendar.current
        let base = ahora.addingTimeInterval(15 * 60)
        let m = cal.component(.minute, from: base)
        let redondeo = (15 - m % 15) % 15
        let d = cal.date(byAdding: .minute, value: redondeo, to: base) ?? base
        return cal.date(bySetting: .second, value: 0, of: d) ?? d
    }

    /// Formato fijo (sin depender del reloj de 12 h ni del calendario del teléfono)
    private static func fmt(_ formato: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = .current
        f.dateFormat = formato
        return f
    }
    
    var body: some View {
        NavigationStack {
            ZStack {
                MediBackground()
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        VStack(spacing: 14) {
                            MediSectionHeader(title: "Paciente", icon: "person.fill")
                            Menu {
                                ForEach(patients) { p in
                                    Button(p.fullName) { selectedPatient = p }
                                }
                            } label: {
                                HStack {
                                    Image(systemName: "person.circle.fill")
                                        .foregroundStyle(Color.mediPrimary)
                                    Text(selectedPatient?.fullName ?? "Seleccionar paciente")
                                        .foregroundStyle(selectedPatient == nil ? Color.mediTextMuted : Color.mediText)
                                    Spacer()
                                    Image(systemName: "chevron.down")
                                        .font(.caption)
                                        .foregroundStyle(Color.mediPrimary)
                                }
                                .padding(16)
                                .background(Color.white.opacity(0.7))
                                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .stroke(Color.mediPrimary.opacity(0.15), lineWidth: 1)
                                )
                            }
                        }
                        .mediElevated(padding: 18)
                        
                        VStack(spacing: 14) {
                            MediSectionHeader(title: "Fecha y hora", icon: "calendar.badge.clock")
                            // Solo se pueden elegir los días en que el médico atiende (el resto aparece en gris)
                            MediDayPicker(selection: $date, weekdays: diasAtencion, blocked: diasBloqueados)
                            DatePicker("Hora", selection: $startTime, displayedComponents: .hourAndMinute)
                                .tint(Color.mediPrimary)
                                .foregroundStyle(Color.mediText)
                            Toggle("Primera visita", isOn: $isFirstVisit)
                                .tint(Color.mediCyan)
                                .foregroundStyle(Color.mediText)
                        }
                        .mediElevated(padding: 18)
                        
                        VStack(spacing: 14) {
                            MediSectionHeader(title: "Motivo", icon: "cross.case.fill")
                            MediTextField(icon: "text.alignleft", placeholder: "Motivo de la consulta", text: $reason)
                        }
                        .mediElevated(padding: 18)
                        
                        if let errorTexto {
                            Label(errorTexto, systemImage: "exclamationmark.triangle.fill")
                                .font(.subheadline)
                                .foregroundStyle(Color.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        Button {
                            createAppointment()
                        } label: {
                            if isSaving { ProgressView() } else { Label("Crear turno", systemImage: "calendar.badge.plus") }
                        }
                        .buttonStyle(MediButtonStyle())
                        .disabled(selectedPatient == nil || isSaving)
                        .opacity(selectedPatient == nil ? 0.6 : 1)
                        if selectedPatient == nil {
                            Text(patients.isEmpty ? "Todavía no hay pacientes cargados en el teléfono. Agregá uno o actualizá la lista de Pacientes." : "Elegí un paciente para crear el turno.")
                                .font(.footnote)
                                .foregroundStyle(Color.mediTextMuted)
                        }
                    }
                    .padding(20)
                }
            }
            .task { await cargarDias() }
            .alert("Se superpone con otro turno", isPresented: Binding(get: { conflictoTexto != nil }, set: { if !$0 { conflictoTexto = nil } })) {
                Button("Agendar igual") { createAppointment(forzar: true) }
                Button("Elegir otro horario", role: .cancel) {}
            } message: {
                Text(conflictoTexto ?? "")
            }
            .navigationTitle("Nuevo turno")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }.foregroundStyle(Color.mediPrimary)
                }
            }
        }
    }
    
    @State private var isSaving = false

    /// Días con atención según la agenda del médico; si hoy no atiende, preselecciona el próximo día hábil.
    private func cargarDias() async {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        let hasta = Calendar.current.date(byAdding: .day, value: 180, to: Date()) ?? Date()
        guard let d: DiasAtencion = try? await APIClient.shared.get("/api/v1/schedules/days", query: ["from": f.string(from: Date()), "to": f.string(from: hasta)]),
              !d.weekdays.isEmpty else { return }
        await MainActor.run {
            diasAtencion = Set(d.weekdays)
            diasBloqueados = Set(d.blockedDates)
            let picker = MediDayPicker(selection: .constant(date), weekdays: diasAtencion, blocked: diasBloqueados)
            if !picker.habilitado(Calendar.current.startOfDay(for: date)), let p = picker.primerDiaHabil() { date = p }
        }
    }

    private func createAppointment(forzar: Bool = false) {
        guard let patient = selectedPatient else { return }
        errorTexto = nil
        guard let patientServerId = patient.remoteId?.uuidString else {
            errorTexto = "Este paciente todavía no se sincronizó con el servidor. Esperá unos segundos y probá de nuevo."
            return
        }
        // La fecha elegida con la hora elegida
        let cal = Calendar.current
        let hm = cal.dateComponents([.hour, .minute], from: startTime)
        let inicio = cal.date(bySettingHour: hm.hour ?? 0, minute: hm.minute ?? 0, second: 0, of: date) ?? date
        if inicio < Date() {
            errorTexto = "Ese horario ya pasó. Elegí una hora más adelante."
            return
        }
        let fin = cal.date(byAdding: .minute, value: 30, to: inicio) ?? inicio
        if !cal.isDate(fin, inSameDayAs: inicio) {
            errorTexto = "El turno tiene que terminar el mismo día."
            return
        }
        isSaving = true

        Task {
            struct CreateApptReq: Encodable {
                let patientId: String
                let date: String
                let startTime: String
                let endTime: String
                let reason: String?
                let isFirstVisit: Bool
                let forceCreate: Bool?
            }
            struct CreateApptResp: Decodable { let id: String }

            let req = CreateApptReq(
                patientId: patientServerId,
                date: Self.fmt("yyyy-MM-dd").string(from: inicio),
                startTime: Self.fmt("HH:mm").string(from: inicio),
                endTime: Self.fmt("HH:mm").string(from: fin),
                reason: reason.isEmpty ? "Consulta" : reason,
                isFirstVisit: isFirstVisit,
                forceCreate: forzar ? true : nil
            )

            do {
                let resp: CreateApptResp = try await APIClient.shared.post("/api/v1/appointments", body: req)

                await MainActor.run {
                    let appt = LocalAppointment(doctorId: UUID(), patient: patient, date: inicio, startTime: inicio, endTime: fin)
                    appt.remoteId = UUID(uuidString: resp.id)
                    appt.reason = reason.isEmpty ? "Consulta" : reason
                    appt.isFirstVisit = isFirstVisit
                    appt.syncStatus = .synced
                    modelContext.insert(appt)
                    try? modelContext.save()
                    MediFeedback.exito("Turno agendado", "\(patient.fullName) · \(req.startTime) hs")
                    dismiss()
                }
            } catch {
                await MainActor.run {
                    isSaving = false
                    if !forzar, let e = error as? APIError, case .server(409, let m) = e {
                        conflictoTexto = (m ?? "El médico ya tiene un turno en ese horario.") + "\n¿Querés agendarlo igual?"
                    } else {
                        // Antes el error se perdía y el botón no hacía nada
                        errorTexto = (error as? LocalizedError)?.errorDescription ?? "No se pudo crear el turno. Probá de nuevo."
                    }
                }
            }
        }
    }
}

// MARK: - Reusable Empty State

struct EmptyStateMedi: View {
    let icon: String
    let title: String
    let subtitle: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil
    @State private var rebote = 0
    
    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(LinearGradient.medi([.mediCyan.opacity(0.18), .mediSky.opacity(0.06)]))
                    .frame(width: 96, height: 96)
                Image(systemName: icon)
                    .font(.system(size: 38, weight: .light))
                    .foregroundStyle(LinearGradient.medi([.mediCyan, .mediSky]))
                    .symbolEffect(.bounce, value: rebote)
            }
            .onAppear { rebote += 1 }
            .mediAparecer(0)
            Text(title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.mediText)
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(Color.mediTextSoft)
                .multilineTextAlignment(.center)
            
            if let actionTitle, let action {
                Button(action: action) {
                    Label(actionTitle, systemImage: "plus.circle.fill")
                }
                .buttonStyle(MediButtonStyle())
                .frame(maxWidth: 240)
                .padding(.top, 6)
            }
        }
        .padding(30)
    }
}
