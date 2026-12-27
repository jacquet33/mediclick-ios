import SwiftUI

// ═══════════════════════════════════════════════════════════
// MediClick Design System v3 — Warm, elegant, serene
// Palette (dic 2026): Azul profundo #1E3A5F + coral #F2785C
// ═══════════════════════════════════════════════════════════

// MARK: - Colors

extension Color {
    // Verde muy claro — base background (50%)
    static var mediBg: Color { TemaApp.shared.fondo }   // color de fondo del consultorio
    static let mediBgSoft   = Color(hex: "EBF0F8")
    static let mediSurface  = Color.white
    // Verde gris — borders/surfaces (15%)
    static let mediBorder   = Color(hex: "E3E8F1")

    // Verde casi negro — text & dark elements (15%)
    static let mediText     = Color(hex: "16233A")
    static let mediTextSoft = Color(hex: "4E5A6E")
    static let mediTextMuted = Color(hex: "7A8599")

    // Verde éxito — accent (texto #2D6CB5 sobre #E3EDFA)
    static let mediTeal     = Color(hex: "2D6CB5")
    static let mediTealSoft = Color(hex: "E3EDFA")
    
    // Semantic
    static let mediDanger   = Color(hex: "EF4444")
    static let mediDangerSoft = Color(hex: "FEF2F2")
    static let mediWarning  = Color(hex: "F59E0B")
    static let mediWarningSoft = Color(hex: "FEF3C7")
    static let mediSuccess  = Color(hex: "1F8A5B")
    static let mediSuccessSoft = Color(hex: "E2F4EA")
    
    // Legacy aliases (backward compat — point to new values)
    static var mediPrimary: Color { TemaApp.shared.primario }   // color principal del consultorio
    static var mediDeep: Color { TemaApp.shared.profundo }
    static let mediCyan     = Color(hex: "F2785C")   // Lavanda
    static let mediSky      = Color(hex: "F9B4A2")   // Lavanda
    
    // Hex initializer
    init(hex: String) {
        let h = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: h).scanHexInt64(&int)
        let r, g, b: UInt64
        switch h.count {
        case 6: (r, g, b) = (int >> 16, int >> 8 & 0xFF, int & 0xFF)
        default: (r, g, b) = (0, 0, 0)
        }
        self.init(red: Double(r)/255, green: Double(g)/255, blue: Double(b)/255)
    }
}

// MARK: - Typography

extension Font {
    static func mediTitle(_ size: CGFloat = 24) -> Font {
        .system(size: size, weight: .medium, design: .default)
    }
    static func mediHeadline(_ size: CGFloat = 17) -> Font {
        .system(size: size, weight: .medium, design: .default)
    }
    static func mediBody(_ size: CGFloat = 15) -> Font {
        .system(size: size, weight: .regular, design: .default)
    }
    static func mediCaption(_ size: CGFloat = 13) -> Font {
        .system(size: size, weight: .medium, design: .default)
    }
    static func mediNumber(_ size: CGFloat = 24) -> Font {
        .system(size: size, weight: .medium, design: .default)
    }
    static func mediMono(_ size: CGFloat = 13) -> Font {
        .system(size: size, weight: .regular, design: .monospaced)
    }
}

// MARK: - Background

struct MediBackground: View {
    var body: some View {
        ZStack(alignment: .top) {
            Color.mediBg
            // Resplandor verde suave arriba
            RadialGradient(colors: [TemaApp.shared.suave.opacity(0.9), Color.mediBg.opacity(0)], center: .topLeading, startRadius: 0, endRadius: 420)
                .frame(height: 420)
            RadialGradient(colors: [Color(hex: "F9B4A2").opacity(0.25), .clear], center: .topTrailing, startRadius: 0, endRadius: 300)
                .frame(height: 300)
        }
        .ignoresSafeArea()
    }
}

// MARK: - Card Modifier

struct MediCard: ViewModifier {
    var padding: CGFloat = 16
    
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(Color.mediSurface)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(Color.mediBorder.opacity(0.7), lineWidth: 0.6)
            )
            .shadow(color: Color(hex: "1E3A5F").opacity(0.07), radius: 14, y: 6)
            .mediScrollReveal()
    }
}

// Legacy alias
struct MediElevatedCard: ViewModifier {
    var padding: CGFloat = 16
    var radius: CGFloat = 22
    
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(Color.mediSurface)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(Color.mediBorder.opacity(0.7), lineWidth: 0.6)
            )
            .shadow(color: Color(hex: "1E3A5F").opacity(0.07), radius: 14, y: 6)
            .mediScrollReveal()
    }
}

extension View {
    func mediCard(padding: CGFloat = 16) -> some View {
        modifier(MediCard(padding: padding))
    }
    func mediElevated(padding: CGFloat = 16) -> some View {
        modifier(MediElevatedCard(padding: padding))
    }
}

// MARK: - Button Style

struct MediButtonStyle: ButtonStyle {
    var colors: [Color] = [.mediPrimary]
    var isSecondary: Bool = false
    
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .frame(maxWidth: .infinity, minHeight: 52)
            .background {
                if isSecondary { Color(hex: "E3EDFA") }
                else if colors.count > 1 || colors.first != .mediPrimary { LinearGradient.medi(colors.count > 1 ? colors : [colors[0], colors[0].opacity(0.85)]) }
                else { LinearGradient.mediHero }
            }
            .foregroundStyle(isSecondary ? Color(hex: "1E3A5F") : .white)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(isSecondary ? Color(hex: "F9B4A2").opacity(0.6) : .white.opacity(0.18), lineWidth: 0.8))
            .shadow(color: isSecondary ? .clear : Color(hex: "1E3A5F").opacity(0.28), radius: 12, y: 6)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.6), value: configuration.isPressed)
            .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.7), trigger: configuration.isPressed) { _, apretado in apretado }
    }
}

// Lavanda button for medical actions
struct MediTealButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .medium))
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(LinearGradient.medi([Color(hex: "2D6CB5"), Color(hex: "1E3A5F")]))
            .foregroundStyle(.white)
            .clipShape(Capsule())
            .shadow(color: Color(hex: "1E3A5F").opacity(0.25), radius: 10, y: 5)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.6), value: configuration.isPressed)
            .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.7), trigger: configuration.isPressed) { _, apretado in apretado }
    }
}

// MARK: - Avatar

struct MediAvatar: View {
    let name: String
    var size: CGFloat = 36
    var color: Color = .mediTeal
    
    private var initials: String {
        name.split(separator: " ")
            .prefix(2)
            .compactMap { $0.first.map(String.init) }
            .joined()
            .uppercased()
    }
    
    var body: some View {
        ZStack {
            Circle()
                .fill(color == .mediTeal ? AnyShapeStyle(LinearGradient.mediHero) : AnyShapeStyle(color))
                .frame(width: size, height: size)
                .overlay(Circle().stroke(Color(hex: "E3EDFA"), lineWidth: size > 40 ? 3 : 2))
            Text(initials)
                .font(.system(size: size * 0.35, weight: .medium))
                .foregroundStyle(.white)
        }
    }
}

// MARK: - Badge

struct MediBadge: View {
    let text: String
    var color: Color = .mediTeal
    
    private var bgColor: Color {
        if color == .mediTeal || color == .mediCyan || color == .mediSky { return .mediTealSoft }
        if color == .mediDanger { return .mediDangerSoft }
        if color == .mediWarning { return .mediWarningSoft }
        if color == .mediSuccess { return .mediSuccessSoft }
        return Color.mediBgSoft
    }
    
    init(_ text: String, color: Color = .mediTeal) {
        self.text = text
        self.color = color
    }
    
    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(bgColor)
            .foregroundStyle(color == .mediPrimary || color == .mediDeep ? .mediTextSoft : color)
            .clipShape(Capsule())
            .contentTransition(.interpolate)
            .animation(.snappy, value: text)
    }
}

// MARK: - Section Header

struct MediSectionHeader: View {
    let title: String
    var icon: String = ""
    
    var body: some View {
        HStack(spacing: 8) {
            if !icon.isEmpty {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color(hex: "2D6CB5"))
                    .frame(width: 24, height: 24)
                    .background(Color(hex: "E3EDFA"), in: Circle())
            }
            Text(title.uppercased())
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.mediTextMuted)
                .tracking(0.5)
            Spacer()
        }
    }
}

// MARK: - Info Row

struct MediInfoRow: View {
    let icon: String
    let label: String
    let value: String
    
    var body: some View {
        HStack {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 13))
                    .foregroundStyle(Color.mediTextMuted)
                    .frame(width: 18)
                Text(label)
                    .font(.system(size: 13))
                    .foregroundStyle(Color.mediTextSoft)
            }
            Spacer()
            Text(value)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.mediText)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Text Field

struct MediTextField: View {
    var label: String = ""
    var icon: String = ""
    var placeholder: String = ""
    @Binding var text: String
    var isSecure: Bool = false
    var error: String? = nil
    @FocusState private var isFocused: Bool
    
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !label.isEmpty {
                Text(label)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.mediTextMuted)
                    .textCase(.uppercase)
                    .tracking(0.3)
            }
            
            HStack(spacing: 10) {
                if !icon.isEmpty {
                    Image(systemName: icon)
                        .font(.system(size: 15))
                        .foregroundStyle(isFocused ? Color.mediTeal : Color.mediTextMuted)
                        .frame(width: 20)
                }
                
                if isSecure {
                    SecureField("", text: $text, prompt: Text(placeholder).foregroundColor(.mediTextMuted))
                        .focused($isFocused)
                        .foregroundStyle(Color.mediText)
                } else {
                    TextField("", text: $text, prompt: Text(placeholder).foregroundColor(.mediTextMuted))
                        .focused($isFocused)
                        .foregroundStyle(Color.mediText)
                }
            }
            .font(.system(size: 15))
            .padding(15)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: isFocused ? Color(hex: "2D6CB5").opacity(0.15) : .clear, radius: 8)
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(error != nil ? Color.mediDanger : (isFocused ? Color.mediTeal : Color.mediBorder),
                            lineWidth: error != nil ? 1.2 : (isFocused ? 1 : 0.5))
            )
            .animation(.easeOut(duration: 0.15), value: isFocused)
            MediFieldError(mensaje: error)
        }
        .animation(.snappy, value: error)
    }
}

// MARK: - Status Helpers

struct MediStatus {
    static func color(for status: String) -> Color {
        switch status {
        case "confirmed": return .mediTeal
        case "pending": return .mediWarning
        case "pending_payment": return .mediWarning
        case "pending_approval": return .mediWarning
        case "checked_in": return .mediSuccess
        case "completed": return .mediTextMuted
        case "in_progress": return .mediTeal
        case "cancelled": return .mediDanger
        case "no_show": return .mediDanger
        case "active", "vigente": return .mediSuccess
        case "expired": return .mediTextMuted
        default: return .mediTextMuted
        }
    }

    static func label(for status: String) -> String {
        switch status {
        case "confirmed": return "Confirmado"
        case "pending": return "Pendiente"
        case "pending_payment": return "Esperando seña"
        case "pending_approval": return "Por aprobar"
        case "checked_in": return "En sala"
        case "completed": return "Atendido"
        case "in_progress": return "En curso"
        case "cancelled": return "Cancelado"
        case "no_show": return "Ausente"
        case "active", "vigente": return "Vigente"
        case "expired": return "Vencida"
        default: return status.capitalized
        }
    }
    
    static func gradient(for status: String) -> [Color] {
        [color(for: status)]
    }
}

// MARK: - Legacy Gradient Compat

extension LinearGradient {
    static func medi(_ colors: [Color] = [.mediTeal]) -> LinearGradient {
        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    static var mediHero: LinearGradient { medi([TemaApp.shared.claro, TemaApp.shared.primario, TemaApp.shared.profundo]) }
    static var mediBorder: LinearGradient { medi([Color.mediBorder]) }  // Arena rosada
    static var mediShine: LinearGradient {
        LinearGradient(colors: [.white.opacity(0.08), .clear], startPoint: .top, endPoint: .bottom)
    }
}

// MARK: - AnyShapeStyle compat (removed - use concrete types instead)
