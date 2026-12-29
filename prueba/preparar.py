# Solo para las capturas de la tienda: servidor local ficticio e inicio en una pantalla dada. No va a main.
def r(p,a,b):
    s=open(p).read(); assert a in s,(p,a); open(p,'w').write(s.replace(a,b,1))
r('MediClick/Services/APIConfig.swift','https://tusrecetasmed.com','http://localhost:3977')
p='MediClick/MediClickApp.swift'
s=open(p).read(); s=s.replace('                        await PushManager.shared.requestPermission()\n',''); open(p,'w').write(s)
a='                LoginView()\n                    .environment(authManager)\n'
r(p,a,a+'                    .task { try? await Task.sleep(for: .seconds(3)); await authManager.login(email: "demo@demo.com", password: "x") }\n')
r(p,'SoloMisDatos { MainTabView() }','SoloMisDatos { PantallaCaptura() }')
r('MediClick/Views/MainTabView.swift','@State private var selectedTab = 0','@State private var selectedTab = [1: 1, 2: 2][UserDefaults.standard.integer(forKey: "captura")] ?? 0')
open('MediClick/Views/PantallaCaptura.swift','w').write('''import SwiftUI
import SwiftData
struct PantallaCaptura: View {
    @Query(sort: \\LocalPatient.dni) private var pacientes: [LocalPatient]
    var body: some View {
        switch UserDefaults.standard.integer(forKey: "captura") {
        case 3: if let p = pacientes.first { NavigationStack { PatientDetailView(patient: p).navigationTitle("Ficha").navigationBarTitleDisplayMode(.inline) } } else { ProgressView() }
        case 4: NavigationStack { SeguimientoView() }
        default: MainTabView()
        }
    }
}
''')
