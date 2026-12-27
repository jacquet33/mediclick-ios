import SwiftUI
import SwiftData
import UIKit
import UserNotifications

// MARK: - AppDelegate for Push Notifications

class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        PushManager.shared.setupCategories()
        return true
    }
    
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        PushManager.shared.didRegisterForRemoteNotifications(deviceToken: deviceToken)
    }
    
    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        PushManager.shared.didFailToRegisterForRemoteNotifications(error: error)
    }
    
    // Notificación recibida en foreground
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        // Con la app abierta también se muestra arriba, y se actualiza la campanita
        await MainActor.run { NotificationCenter.default.post(name: .nuevaNotificacionPush, object: nil) }
        return [.banner, .list, .badge, .sound]
    }
    
    // Usuario tocó la notificación
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let userInfo = response.notification.request.content.userInfo
        let category = response.notification.request.content.categoryIdentifier
        print("📲 Push tapped: category=\(category) data=\(userInfo)")
        await MainActor.run { NotificationCenter.default.post(name: .nuevaNotificacionPush, object: nil) }
        // TODO: navegar a la pantalla correspondiente
    }
}

@main
struct MediClickApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    let modelContainer: ModelContainer
    @State private var authManager = AuthManager()
    @ObservedObject private var segundoFactor = SegundoFactorCenter.shared
    
    init() {
        // ── Navigation bar appearance ──────────────────────────
        let tinta = UIColor(red: 0x1B/255, green: 0x2A/255, blue: 0x20/255, alpha: 1) // #1B2A20
        let crema = UIColor(red: 0xF5/255, green: 0xF8/255, blue: 0xF4/255, alpha: 1) // #F5F8F4
        let textSoft = UIColor(red: 0x4D/255, green: 0x5E/255, blue: 0x51/255, alpha: 1) // #4D5E51

        // Large title (scrolled to top)
        let largeTitleAttrs: [NSAttributedString.Key: Any] = [
            .foregroundColor: tinta,
            .font: UIFont.systemFont(ofSize: 34, weight: .bold),
        ]
        // Inline title (scrolled)
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .foregroundColor: tinta,
            .font: UIFont.systemFont(ofSize: 17, weight: .semibold),
        ]

        let navAppearance = UINavigationBarAppearance()
        navAppearance.configureWithTransparentBackground()
        navAppearance.backgroundColor = crema
        navAppearance.largeTitleTextAttributes = largeTitleAttrs
        navAppearance.titleTextAttributes = titleAttrs

        UINavigationBar.appearance().standardAppearance = navAppearance
        UINavigationBar.appearance().scrollEdgeAppearance = navAppearance
        UINavigationBar.appearance().compactAppearance = navAppearance
        UINavigationBar.appearance().tintColor = tinta

        // ── Search bar placeholder color ───────────────────────
        UITextField.appearance(whenContainedInInstancesOf: [UISearchBar.self]).attributedPlaceholder =
            NSAttributedString(string: " ", attributes: [.foregroundColor: textSoft])
        UITextField.appearance(whenContainedInInstancesOf: [UISearchBar.self]).textColor = tinta

        // ── SwiftData ──────────────────────────────────────────
        do {
            let schema = Schema([
                LocalDoctor.self,
                LocalPatient.self,
                LocalAppointment.self,
                LocalMedicalRecord.self,
                LocalPrescription.self,
                LocalPrescriptionItem.self,
                LocalConversation.self,
                LocalMessage.self,
                LocalNotification.self,
            ])
            let config = ModelConfiguration("MediClick", schema: schema, isStoredInMemoryOnly: false)
            modelContainer = try ModelContainer(for: schema, configurations: [config])
        } catch {
            fatalError("Failed to initialize ModelContainer: \(error)")
        }
    }
    
    /// Bienvenida animada al abrir la app (mínimo ~1,8 s, sin bloquear la carga)
    @State private var intro = true

    var body: some Scene {
        WindowGroup {
            ZStack {
            principal
            if intro {
                MarcaAnimada(texto: "Abriendo TusRecetasMed…")
                    .transition(.opacity.combined(with: .scale(scale: 1.04)))
                    .zIndex(1)
                    .task {
                        try? await Task.sleep(for: .milliseconds(1900))
                        withAnimation(.easeOut(duration: 0.35)) { intro = false }
                    }
            }
            }
            // Al iniciar sesión también aparece la bienvenida mientras carga
            .onChange(of: authManager.isAuthenticated) { _, entro in
                if entro { withAnimation(.easeIn(duration: 0.2)) { intro = true } }
            }
        }
        .modelContainer(modelContainer)
    }

    @ViewBuilder private var principal: some View {
            if authManager.isAuthenticated {
                AccesoApp { MainTabView() }
                    .environment(authManager)
                    .sheet(isPresented: $segundoFactor.visible) { SegundoFactorSheet() }
                    .task {
                        // Pedir permiso de push al loguearse
                        await PushManager.shared.requestPermission()
                        // Re-upload token in case it arrived before login completed
                        await PushManager.shared.uploadToken()
                    }
                    .onReceive(NotificationCenter.default.publisher(for: APIError.sessionExpiredNotification)) { _ in
                        // Sesión expirada → volver al login sin mostrar errores
                        authManager.logout()
                    }
            } else {
                LoginView()
                    .environment(authManager)
            }
    }
}
