import WidgetKit
import SwiftUI
import Security

// MARK: - Datos

struct Turno: Decodable, Hashable {
    let hora: String
    let paciente: String
    let estado: String
}

struct Resumen: Decodable {
    let fecha: String
    let actualizado: String
    let total: Int
    let confirmados: Int
    let enSala: Int
    let atendidos: Int
    let pendientes: Int
    let proximos: [Turno]

    static let ejemplo = Resumen(fecha: "", actualizado: "09:40", total: 9, confirmados: 6, enSala: 1, atendidos: 3, pendientes: 2,
                                 proximos: [Turno(hora: "10:00", paciente: "Martín R.", estado: "checked_in"),
                                            Turno(hora: "10:30", paciente: "Ana L.", estado: "confirmed"),
                                            Turno(hora: "11:00", paciente: "Jorge I.", estado: "pending"),
                                            Turno(hora: "11:30", paciente: "Sofía P.", estado: "confirmed")])
}

enum Estado {
    case ok(Resumen), sinSesion, sinConexion
}

struct Entrada: TimelineEntry {
    let date: Date
    let estado: Estado
}

enum Fuente {
    static func token() -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "com.mediclick.widget",
                                kSecAttrAccount as String: "widget_token", kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var r: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess, let d = r as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    static func cargar() async -> Estado {
        guard let t = token(), let url = URL(string: "https://tusrecetasmed.com/api/v1/widget/resumen") else { return .sinSesion }
        var req = URLRequest(url: url, timeoutInterval: 15)
        req.setValue(t, forHTTPHeaderField: "x-widget-token")
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            if (resp as? HTTPURLResponse)?.statusCode == 401 { return .sinSesion }
            return .ok(try JSONDecoder().decode(Resumen.self, from: data))
        } catch { return .sinConexion }
    }
}

struct Proveedor: TimelineProvider {
    func placeholder(in context: Context) -> Entrada { Entrada(date: .now, estado: .ok(.ejemplo)) }

    func getSnapshot(in context: Context, completion: @escaping (Entrada) -> Void) {
        if context.isPreview { completion(placeholder(in: context)); return }
        Task { completion(Entrada(date: .now, estado: await Fuente.cargar())) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entrada>) -> Void) {
        Task {
            let e = Entrada(date: .now, estado: await Fuente.cargar())
            // iOS decide el momento exacto; pedimos refrescar cada 15 minutos
            completion(Timeline(entries: [e], policy: .after(.now.addingTimeInterval(15 * 60))))
        }
    }
}

// MARK: - Vistas

private let verde = Color(red: 0.12, green: 0.32, blue: 0.19)
private let verdeClaro = Color(red: 0.18, green: 0.49, blue: 0.31)

private func etiqueta(_ e: String) -> (String, Color) {
    switch e {
    case "confirmed": return ("Confirmó", Color(red: 0.12, green: 0.42, blue: 0.21))
    case "checked_in": return ("En sala", Color(red: 0.04, green: 0.36, blue: 0.68))
    case "in_progress": return ("Atendiendo", Color(red: 0.42, green: 0.18, blue: 0.64))
    case "completed": return ("Atendido", .gray)
    case "no_show": return ("Ausente", .red)
    default: return ("Pendiente", Color(red: 0.6, green: 0.45, blue: 0.05))
    }
}

struct FilaTurno: View {
    let t: Turno
    var body: some View {
        let e = etiqueta(t.estado)
        HStack(spacing: 8) {
            Text(t.hora).font(.system(.subheadline, design: .rounded).weight(.bold)).monospacedDigit()
            Text(t.paciente).font(.subheadline).lineLimit(1)
            Spacer(minLength: 4)
            Text(e.0).font(.caption2.weight(.semibold)).foregroundStyle(e.1)
                .padding(.horizontal, 6).padding(.vertical, 2).background(e.1.opacity(0.12), in: Capsule())
        }
    }
}

struct Encabezado: View {
    let r: Resumen
    var body: some View {
        HStack {
            Label("Hoy", systemImage: "stethoscope").font(.caption.weight(.bold)).foregroundStyle(verdeClaro)
            Spacer()
            Text("\(r.total) turnos").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        }
    }
}

struct Mensaje: View {
    let icono: String, texto: String
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icono).font(.title2).foregroundStyle(verdeClaro)
            Text(texto).font(.caption).multilineTextAlignment(.center).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct VistaWidget: View {
    @Environment(\.widgetFamily) var familia
    let entrada: Entrada

    var body: some View {
        switch entrada.estado {
        case .sinSesion:
            if familia == .accessoryInline { Text("TusRecetasMed: abrí la app") }
            else { Mensaje(icono: "person.crop.circle.badge.questionmark", texto: "Abrí TusRecetasMed e iniciá sesión") }
        case .sinConexion:
            if familia == .accessoryInline { Text("TusRecetasMed: sin conexión") }
            else { Mensaje(icono: "wifi.slash", texto: "Sin conexión. Se actualiza solo.") }
        case .ok(let r):
            contenido(r)
        }
    }

    @ViewBuilder func contenido(_ r: Resumen) -> some View {
        let prox = r.proximos.first
        switch familia {
        case .accessoryInline:
            if let p = prox { Text("\(p.hora) · \(p.paciente)") } else { Text("Sin más turnos hoy") }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text("Próximo turno").font(.caption2.weight(.semibold))
                if let p = prox { Text("\(p.hora) · \(p.paciente)").font(.headline).lineLimit(1) } else { Text("Sin más turnos").font(.headline) }
                Text("\(r.total) hoy · \(r.confirmados) confirmados").font(.caption2)
            }
        case .accessoryCircular:
            VStack(spacing: 0) { Text("\(r.total)").font(.title2.weight(.bold)); Text("hoy").font(.caption2) }
        case .systemSmall:
            VStack(alignment: .leading, spacing: 4) {
                Encabezado(r: r)
                Spacer(minLength: 2)
                if let p = prox {
                    Text("Próximo").font(.caption2).foregroundStyle(.secondary)
                    Text(p.hora).font(.system(size: 30, weight: .heavy, design: .rounded)).foregroundStyle(verde).monospacedDigit()
                    Text(p.paciente).font(.subheadline.weight(.semibold)).lineLimit(1)
                } else {
                    Text("Sin más turnos hoy").font(.subheadline.weight(.semibold))
                }
                Spacer(minLength: 2)
                Text("✓ \(r.confirmados) confirmados").font(.caption2).foregroundStyle(.secondary)
            }
        default:
            let cuantos = familia == .systemMedium ? 3 : 7
            VStack(alignment: .leading, spacing: familia == .systemMedium ? 5 : 8) {
                Encabezado(r: r)
                if familia != .systemMedium {
                    HStack(spacing: 8) {
                        dato("\(r.confirmados)", "Confirmados")
                        dato("\(r.enSala)", "En sala")
                        dato("\(r.atendidos)", "Atendidos")
                    }
                }
                if r.proximos.isEmpty {
                    Spacer()
                    Text("Sin más turnos hoy").font(.subheadline.weight(.semibold))
                    Spacer()
                } else {
                    ForEach(Array(r.proximos.prefix(cuantos)), id: \.self) { FilaTurno(t: $0) }
                    Spacer(minLength: 0)
                }
                Text("Actualizado \(r.actualizado)").font(.caption2).foregroundStyle(.tertiary)
            }
        }
    }

    func dato(_ v: String, _ l: String) -> some View {
        VStack(spacing: 0) {
            Text(v).font(.title3.weight(.bold)).foregroundStyle(verde)
            Text(l).font(.caption2).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity).padding(.vertical, 6).background(verdeClaro.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
    }
}

// MARK: - Widget

struct AgendaHoyWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AgendaHoy", provider: Proveedor()) { e in
            VistaWidget(entrada: e).containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Agenda de hoy")
        .description("Tu próximo turno, quién confirmó y quién está en la sala de espera.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline, .accessoryCircular])
    }
}

@main
struct TusRecetasMedWidgets: WidgetBundle {
    var body: some Widget { AgendaHoyWidget() }
}
