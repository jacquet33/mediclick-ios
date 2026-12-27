import SwiftUI

/// Pantalla de bienvenida: el logo aparece, "TusRecetas" se arma letra por letra
/// y "Med" queda bailando mientras carga (al abrir la app y al iniciar sesión).
struct MarcaAnimada: View {
    var texto: String = "Preparando tu consultorio…"

    private let palabra = Array("TusRecetas")
    private let med = Array("Med")
    private let verdeMed = Color(hex: "5FA86B")   // el logo conserva su verde

    @State private var logo = false
    @State private var letras = 0
    @State private var medVisible = false
    @State private var bailando = false
    @State private var puntos = false
    @Environment(\.accessibilityReduceMotion) private var sinMovimiento

    var body: some View {
        ZStack {
            RadialGradient(colors: [.white, Color(hex: "F1F4FA"), Color(hex: "E6ECF6")], center: UnitPoint(x: 0.5, y: 0.38), startRadius: 0, endRadius: 520)
                .ignoresSafeArea()
            VStack(spacing: 0) {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: "3F7A4D"), Color(hex: "1F5130")], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 84, height: 84)
                    .overlay(Image(systemName: "plus").font(.system(size: 38, weight: .heavy)).foregroundStyle(.white))
                    .shadow(color: Color(hex: "1F5130").opacity(0.28), radius: 18, y: 12)
                    .scaleEffect(logo ? 1 : 0.2)
                    .rotationEffect(.degrees(logo ? 0 : -25))
                    .opacity(logo ? 1 : 0)
                    .padding(.bottom, 26)

                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    ForEach(Array(palabra.enumerated()), id: \.offset) { i, c in
                        Text(String(c))
                            .foregroundStyle(Color(hex: "16233A"))
                            .opacity(i < letras ? 1 : 0)
                            .offset(y: i < letras ? 0 : 22)
                    }
                    ForEach(Array(med.enumerated()), id: \.offset) { i, c in
                        Text(String(c))
                            .foregroundStyle(verdeMed)
                            .scaleEffect(medVisible ? 1 : 0.3)
                            .opacity(medVisible ? 1 : 0)
                            .offset(y: bailando ? -8 + CGFloat(i) * 2 : 0)
                            .rotationEffect(.degrees(bailando ? (i % 2 == 0 ? -6 : 6) : 0))
                            .animation(sinMovimiento ? nil : .easeInOut(duration: 0.55).repeatForever(autoreverses: true).delay(Double(i) * 0.12), value: bailando)
                    }
                }
                .font(.system(size: 40, weight: .heavy, design: .rounded))
                .tracking(-1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("TusRecetasMed")

                HStack(spacing: 8) {
                    ForEach(0..<3) { i in
                        Circle().fill(verdeMed).frame(width: 9, height: 9)
                            .offset(y: puntos ? -7 : 0)
                            .opacity(puntos ? 1 : 0.35)
                            .animation(sinMovimiento ? nil : .easeInOut(duration: 0.5).repeatForever(autoreverses: true).delay(Double(i) * 0.15), value: puntos)
                    }
                }
                .padding(.top, 34)
                .opacity(medVisible ? 1 : 0)

                Text(texto)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Color(hex: "7A8599"))
                    .padding(.top, 14)
                    .opacity(medVisible ? 1 : 0)
            }
        }
        .task { await animar() }
    }

    @MainActor
    private func animar() async {
        withAnimation(.spring(response: 0.6, dampingFraction: 0.6)) { logo = true }
        try? await Task.sleep(for: .milliseconds(350))
        for i in 1...palabra.count {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.55)) { letras = i }
            try? await Task.sleep(for: .milliseconds(55))
        }
        try? await Task.sleep(for: .milliseconds(80))
        withAnimation(.spring(response: 0.45, dampingFraction: 0.5)) { medVisible = true }
        try? await Task.sleep(for: .milliseconds(450))
        bailando = true
        puntos = true
    }
}

#Preview { MarcaAnimada() }
