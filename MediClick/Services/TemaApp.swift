import SwiftUI
import UIKit

/// Identidad del consultorio dentro de la app: color principal y fondo.
/// Son los mismos colores de la página de turnos del consultorio (booking_settings.tema),
/// así el médico ve su marca en la app, en el portal y en la página que ven sus pacientes.
@Observable
final class TemaApp {
    static let shared = TemaApp()

    private(set) var primarioHex: String?
    private(set) var fondoHex: String?
    private(set) var nombreConsultorio: String?

    /// Paletas listas (las mismas que en la web)
    struct Paleta: Hashable { let nombre: String; let primario: String?; let fondo: String? }
    static let paletas: [Paleta] = [
        Paleta(nombre: "TusRecetasMed", primario: nil, fondo: nil), Paleta(nombre: "Celeste", primario: "7B93E6", fondo: "FBF6F3"),
        Paleta(nombre: "Azul", primario: "2F6FB5", fondo: "F3F7FC"), Paleta(nombre: "Lavanda", primario: "8B78C9", fondo: "F8F6FC"),
        Paleta(nombre: "Turquesa", primario: "1F9C9A", fondo: "F2FAF9"), Paleta(nombre: "Rosa", primario: "D46A8C", fondo: "FDF5F7"),
        Paleta(nombre: "Terracota", primario: "C46A45", fondo: "FBF5F1"), Paleta(nombre: "Grafito", primario: "3F4A56", fondo: "F5F6F8"),
    ]

    private init() {
        primarioHex = UserDefaults.standard.string(forKey: "tema_primario")
        fondoHex = UserDefaults.standard.string(forKey: "tema_fondo")
        nombreConsultorio = UserDefaults.standard.string(forKey: "tema_nombre")
    }

    var personalizado: Bool { primarioHex != nil }

    func aplicar(primario: String?, fondo: String?) {
        primarioHex = TemaApp.limpiar(primario)
        fondoHex = primarioHex == nil ? nil : TemaApp.limpiar(fondo)
        UserDefaults.standard.set(primarioHex, forKey: "tema_primario")
        UserDefaults.standard.set(fondoHex, forKey: "tema_fondo")
    }

    static func limpiar(_ h: String?) -> String? {
        guard let h else { return nil }
        let s = h.replacingOccurrences(of: "#", with: "").uppercased()
        return s.count == 6 && s.allSatisfy(\.isHexDigit) ? s : nil
    }

    /// Trae los colores del consultorio desde el servidor (al abrir la app)
    func cargar() async {
        guard let data = try? await APIClient.shared.download("/api/v1/booking/tema"),
              let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        let t = j["tema"] as? [String: Any]
        let nombre = j["nombre"] as? String
        await MainActor.run {
            aplicar(primario: t?["primario"] as? String, fondo: t?["fondo"] as? String)
            nombreConsultorio = nombre
            UserDefaults.standard.set(nombre, forKey: "tema_nombre")
        }
    }

    /// Guarda los colores en el consultorio: se ven en la app, el portal y la página de turnos
    func guardar(primario: String?, fondo: String?) async -> String? {
        struct Tema: Encodable { let primario: String; let fondo: String }
        struct Body: Encodable { let tema: Tema? }
        struct Ok: Decodable {}
        let p = TemaApp.limpiar(primario), f = TemaApp.limpiar(fondo) ?? "F5F7FB"
        do {
            let _: Ok = try await APIClient.shared.put("/api/v1/booking/settings",
                                                     body: Body(tema: p.map { Tema(primario: "#" + $0, fondo: "#" + f) }))
            await MainActor.run { aplicar(primario: p, fondo: p == nil ? nil : f) }
            return nil
        } catch {
            return "No se pudieron guardar los colores. Revisá tu conexión."
        }
    }

    // MARK: colores derivados
    var primario: Color { primarioHex.map { Color(hex: $0) } ?? Color(hex: "1E3A5F") }
    var profundo: Color { primarioHex.map { Color(uiColor: UIColor(Color(hex: $0)).ajustar(brillo: 0.72)) } ?? Color(hex: "14294A") }
    var claro: Color { primarioHex.map { Color(uiColor: UIColor(Color(hex: $0)).ajustar(brillo: 1.25, saturacion: 0.8)) } ?? Color(hex: "2D5B8F") }
    var fondo: Color { fondoHex.map { Color(hex: $0) } ?? Color(hex: "F5F7FB") }
    var suave: Color { primarioHex.map { Color(hex: $0).opacity(0.12) } ?? Color(hex: "E3EDFA") }
}

extension UIColor {
    func ajustar(brillo: CGFloat, saturacion: CGFloat = 1) -> UIColor {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard getHue(&h, saturation: &s, brightness: &b, alpha: &a) else { return self }
        return UIColor(hue: h, saturation: min(1, s * saturacion), brightness: min(1, b * brillo), alpha: a)
    }
}
