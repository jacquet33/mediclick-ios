import Foundation
import Security
import WidgetKit

/// Conecta el widget de la pantalla de inicio: pide al servidor un token de solo lectura (solo la agenda de hoy)
/// y lo deja en el llavero compartido con la extensión del widget.
enum WidgetSync {
    static let servicio = "com.mediclick.widget"
    static let clave = "widget_token"

    private struct Resp: Decodable { let token: String }

    /// Si el widget todavía no tiene token, lo pide y recarga los widgets. Silencioso si falla.
    static func preparar() async {
        if leer() != nil { WidgetCenter.shared.reloadAllTimelines(); return }
        do {
            let r: Resp = try await APIClient.shared.post("/api/v1/widget/token")
            guardar(r.token)
            WidgetCenter.shared.reloadAllTimelines()
        } catch {}
    }

    /// Al cerrar sesión: el widget deja de mostrar datos
    static func olvidar() {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: servicio, kSecAttrAccount as String: clave]
        SecItemDelete(q as CFDictionary)
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func leer() -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: servicio, kSecAttrAccount as String: clave,
                                kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var r: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess, let d = r as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    private static func guardar(_ token: String) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: servicio, kSecAttrAccount as String: clave]
        SecItemDelete(base as CFDictionary)
        var add = base
        add[kSecValueData as String] = Data(token.utf8)
        // El widget se actualiza con el iPhone bloqueado: tiene que poder leerlo después del primer desbloqueo
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }
}
