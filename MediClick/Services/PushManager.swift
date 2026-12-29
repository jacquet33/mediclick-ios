import SwiftUI
import UserNotifications
import UIKit

// MARK: - Push Notification Manager

@Observable
final class PushManager: NSObject {
    static let shared = PushManager()
    
    var isAuthorized = false
    var deviceToken: String?
    /// Estado visible en Notificaciones → "Estado en este iPhone" (para saber por qué no llegan)
    var estado: String = "Sin revisar"
    var registradoEnServidor = false
    
    private override init() {
        super.init()
    }
    
    /// Solicitar permiso de notificaciones
    func requestPermission() async {
        let center = UNUserNotificationCenter.current()
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .badge, .sound])
            await MainActor.run {
                isAuthorized = granted
                estado = granted ? "Permiso concedido, esperando a Apple…" : "Permiso denegado en Ajustes del iPhone"
                print("🔔 Push permission granted: \(granted)")
            }
            if granted {
                await MainActor.run {
                    print("🔔 Calling registerForRemoteNotifications...")
                    UIApplication.shared.registerForRemoteNotifications()
                }
                // Wait a bit for the APNs callback to fire
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        } catch {
            print("❌ Push permission error: \(error)")
        }
    }

    /// Llamado desde AppDelegate cuando se recibe el token
    func didRegisterForRemoteNotifications(deviceToken: Data) {
        let token = deviceToken.map { String(format: "%02x", $0) }.joined()
        self.deviceToken = token
        // Persist to UserDefaults so it survives app restarts
        UserDefaults.standard.set(token, forKey: "apns_device_token")
        print("📱 APNs Token received: \(token.prefix(20))...")

        // Enviar al backend
        Task { @MainActor in await uploadToken(token) }
    }
    
    func didFailToRegisterForRemoteNotifications(error: Error) {
        print("❌ Push registration failed: \(error)")
        estado = "Apple no entregó el permiso de notificaciones: \(error.localizedDescription)"
    }
    
    /// Subir token al backend — reintentar si doctor_id aún no está disponible
    @MainActor
    func uploadToken(_ token: String? = nil) async {
        let tok = token ?? deviceToken ?? UserDefaults.standard.string(forKey: "apns_device_token")
        guard let tok else {
            if isAuthorized { await MainActor.run { estado = "Apple todavía no entregó el permiso de notificaciones" } }
            print("⚠️ Push: no device token available yet")
            return
        }
        // Keep in-memory reference current
        if deviceToken == nil { deviceToken = tok }

        // Intentar obtener userId — si no está, reintentar hasta 5 veces con delay
        var userId: String?
        for attempt in 1...5 {
            userId = UserDefaults.standard.string(forKey: "doctor_id")
                ?? UserDefaults.standard.string(forKey: "user_id")
            if userId != nil { break }
            print("⏳ Push: doctor_id not available yet, retry \(attempt)/5...")
            try? await Task.sleep(nanoseconds: UInt64(attempt) * 1_000_000_000) // 1s, 2s, 3s...
        }

        guard let userId else {
            await MainActor.run { estado = "Falta la sesión del médico: cerrá sesión y volvé a entrar" }
            print("❌ Push: doctor_id never became available — token NOT uploaded")
            return
        }

        let userType = UserDefaults.standard.string(forKey: "user_type") ?? "doctor"
        let deviceName = UIDevice.current.name
        let osVersion = UIDevice.current.systemVersion

        struct RegisterBody: Encodable {
            let userType: String
            let userId: String
            let token: String
            let platform: String
            let deviceName: String
            let appVersion: String
            let osVersion: String
        }

        let body = RegisterBody(
            userType: userType,
            userId: userId,
            token: tok,
            platform: "ios",
            deviceName: deviceName,
            appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0",
            osVersion: osVersion
        )

        do {
            struct OkResponse: Decodable { let ok: Bool }
            let _: OkResponse = try await APIClient.shared.post("/api/v1/push/register", body: body)
            print("✅ Push token uploaded for userId=\(userId)")
            await MainActor.run { registradoEnServidor = true; estado = "Activadas en este iPhone" }
        } catch {
            print("❌ Failed to upload push token: \(error)")
            await MainActor.run { estado = "No se pudo registrar el iPhone en el servidor: \(error.localizedDescription)" }
        }
    }
    
    /// Revisa el permiso y manda una notificación de prueba a este iPhone
    func probar() async -> String {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        if settings.authorizationStatus == .denied { return "Las notificaciones están desactivadas. Activalas en Ajustes → TusRecetasMed → Notificaciones." }
        await requestPermission()
        await uploadToken()
        guard registradoEnServidor, let userId = UserDefaults.standard.string(forKey: "doctor_id") else { return estado }
        struct TestBody: Encodable { let userType: String; let userId: String; let title: String; let body: String }
        struct TestResp: Decodable { let sent: Int?; let failed: Int?; let errors: [String]? }
        do {
            let r: TestResp = try await APIClient.shared.post("/api/v1/push/test", body: TestBody(
                userType: UserDefaults.standard.string(forKey: "user_type") ?? "doctor", userId: userId,
                title: "🔔 TusRecetasMed", body: "Las notificaciones funcionan en este iPhone."))
            if (r.sent ?? 0) > 0 { return "Enviada. Si no la ves en unos segundos, revisá el modo Concentración." }
            return "El servidor no pudo enviarla: \(r.errors?.first ?? "sin detalle")"
        } catch { return "No se pudo probar: \(error.localizedDescription)" }
    }

    /// Al cerrar sesión este iPhone deja de recibir avisos de esa cuenta (llevan nombres de pacientes).
    /// Toma el token de acceso antes de que se borre del llavero.
    func darDeBajaAlSalir() {
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
        guard let tok = deviceToken ?? UserDefaults.standard.string(forKey: "apns_device_token"),
              let acceso = KeychainHelper.load(key: "access_token"),
              let url = URL(string: "\(APIConfig.baseURL)/api/v1/push/unregister") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "DELETE"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(acceso)", forHTTPHeaderField: "Authorization")
        req.httpBody = try? JSONEncoder().encode(["token": tok])
        Task { _ = try? await URLSession.shared.data(for: req) }
    }

    /// Desregistrar al hacer logout
    func unregister() async {
        guard let tok = deviceToken ?? UserDefaults.standard.string(forKey: "apns_device_token") else { return }

        struct UnregBody: Encodable { let token: String }
        do {
            struct OkResponse: Decodable { let ok: Bool }
            let _: OkResponse = try await APIClient.shared.post("/api/v1/push/unregister", body: UnregBody(token: tok))
            UserDefaults.standard.removeObject(forKey: "apns_device_token")
            deviceToken = nil
            print("✅ Push token unregistered")
        } catch {
            print("❌ Failed to unregister push token: \(error)")
        }
    }
}

// MARK: - Notification Categories & Actions

extension PushManager {
    func setupCategories() {
        let viewAction = UNNotificationAction(identifier: "VIEW", title: "Ver", options: .foreground)
        let dismissAction = UNNotificationAction(identifier: "DISMISS", title: "Descartar", options: .destructive)
        
        let appointmentCategory = UNNotificationCategory(
            identifier: "appointment_reminder",
            actions: [viewAction, dismissAction],
            intentIdentifiers: []
        )
        
        let messageCategory = UNNotificationCategory(
            identifier: "new_message",
            actions: [viewAction],
            intentIdentifiers: []
        )
        
        let cancelledCategory = UNNotificationCategory(
            identifier: "appointment_cancelled",
            actions: [viewAction],
            intentIdentifiers: []
        )
        
        let prescriptionCategory = UNNotificationCategory(
            identifier: "prescription_ready",
            actions: [viewAction],
            intentIdentifiers: []
        )

        let newBookingCategory = UNNotificationCategory(
            identifier: "NEW_APPOINTMENT",
            actions: [viewAction],
            intentIdentifiers: []
        )

        let bookingRequestCategory = UNNotificationCategory(
            identifier: "BOOKING_REQUEST",
            actions: [viewAction],
            intentIdentifiers: []
        )

        let newPatientCategory = UNNotificationCategory(
            identifier: "NEW_PATIENT",
            actions: [viewAction],
            intentIdentifiers: []
        )

        let slotReleasedCategory = UNNotificationCategory(
            identifier: "slot_released",
            actions: [viewAction],
            intentIdentifiers: []
        )

        UNUserNotificationCenter.current().setNotificationCategories([
            appointmentCategory, messageCategory, cancelledCategory, prescriptionCategory,
            newBookingCategory, bookingRequestCategory, newPatientCategory, slotReleasedCategory,
        ])
    }
}
