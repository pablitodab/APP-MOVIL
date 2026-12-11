import SwiftUI
import Combine
import UIKit
import HealthKit
import GymCore

/// Diagnóstico de la integración con Salud: con qué firma se instaló la app,
/// qué dice HealthKit y el error exacto al pedir permisos.
///
/// Existe porque con instalaciones por Sideloadly/AltStore el fallo típico (perfil
/// sin HealthKit) es invisible: Salud no muestra la hoja de permisos ni lista la app
/// en Fuentes, y desde fuera parece un "permiso denegado".
struct HealthDiagnosticsView: View {
    @Environment(\.openURL) private var openURL
    @State private var report = HealthDiagnosticsReport()

    var body: some View {
        GymForm {
            verdictSection
            if report.mode == .shortcuts {
                shortcutsSection
                importsSection
            }
            signingSection
            healthSection

            Section {
                Button {
                    Task { await report.requestAuthorization() }
                } label: {
                    Label("Pedir permiso a Salud ahora", systemImage: "heart.text.square")
                }
                .disabled(report.isRequesting || !report.healthDataAvailable)

                if let result = report.requestResult {
                    Text(result)
                        .font(.footnote.monospaced())
                        .textSelection(.enabled)
                }
            } footer: {
                Text("Si todo está bien, aparece la hoja de permisos de Salud. Si no aparece, aquí se ve el error exacto que devuelve HealthKit.")
            }

            Section {
                Button {
                    UIPasteboard.general.string = report.plainText
                } label: {
                    Label("Copiar informe", systemImage: "doc.on.doc")
                }
            }
        }
        .navigationTitle("Diagnóstico de Salud")
        .navigationBarTitleDisplayMode(.inline)
        .task { await report.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: .healthBridgeDidChange)) { _ in
            Task { await report.refresh() }
        }
    }

    // MARK: Secciones

    @ViewBuilder
    private var verdictSection: some View {
        if let verdict = report.verdict {
            Section {
                Label {
                    Text(verdict.message)
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: verdict.isProblem ? "exclamationmark.triangle.fill" : "checkmark.seal.fill")
                        .foregroundStyle(verdict.isProblem ? .orange : .green)
                }
            }
        }
    }

    private var signingSection: some View {
        Section("Firma de la instalación") {
            LabeledContent("Versión de la app", value: report.appVersion)
            LabeledContent("Bundle ID", value: report.bundleIdentifier)
            switch report.profile {
            case .none:
                Text("Comprobando…").foregroundStyle(.secondary)
            case .success(.none):
                Text("Sin perfil de aprovisionamiento (simulador o IPA sin firmar).")
                    .foregroundStyle(.secondary)
            case .success(let profile?):
                LabeledContent("HealthKit en el perfil") {
                    Text(profile.grantsHealthKit ? "Sí" : "No")
                        .foregroundStyle(profile.grantsHealthKit ? .green : .red)
                        .bold()
                }
                if let team = profile.teamName {
                    LabeledContent("Equipo", value: team)
                }
                if let appID = profile.appIdentifier {
                    LabeledContent("App ID", value: appID)
                }
                if let expiration = profile.expirationDate {
                    LabeledContent("Caduca", value: expiration.formatted(date: .abbreviated, time: .shortened))
                }
                LabeledContent("Entitlements", value: profile.entitlementKeys.joined(separator: "\n"))
                    .font(.footnote)
            case .failure(let error):
                Text("No se pudo leer el perfil: \(error.localizedDescription)")
                    .foregroundStyle(.red)
            }
        }
    }

    private var shortcutsSection: some View {
        Section {
            LabeledContent("Últimos datos recibidos") {
                if let last = report.bridge?.lastImportAt {
                    Text(last, format: .relative(presentation: .named))
                } else {
                    Text("Nunca").foregroundStyle(.orange)
                }
            }
            LabeledContent("Días con datos", value: "\(report.bridge?.days.count ?? 0)")
            if let weight = report.bridge?.bodyMass {
                LabeledContent("Peso", value: "\(weight.kg.formatted(.number.precision(.fractionLength(0...1)))) kg")
            }
            LabeledContent("Entrenamientos pendientes de enviar", value: "\(report.bridge?.pendingWorkouts.count ?? 0)")
            LabeledContent("Última confirmación de «Registrar entrenamiento»") {
                if let last = report.bridge?.confirmedWorkouts.last {
                    VStack(alignment: .trailing) {
                        Text(last.confirmedAt, format: .relative(presentation: .named))
                        Text(last.loggedSample)
                            .font(.caption.monospaced())
                            .lineLimit(3)
                            .textSelection(.enabled)
                    }
                } else {
                    Text("Ninguna").foregroundStyle(.secondary)
                }
            }
            Button {
                openURL(HealthShortcuts.runURL(HealthShortcuts.importName))
            } label: {
                Label("Ejecutar «\(HealthShortcuts.importName)»", systemImage: "arrow.down.heart")
            }
            Button {
                openURL(HealthShortcuts.runURL(HealthShortcuts.exportName))
            } label: {
                Label("Ejecutar «\(HealthShortcuts.exportName)»", systemImage: "arrow.up.heart")
            }
        } header: {
            Text("Salud vía Atajos")
        } footer: {
            Text("Los atajos deben llamarse exactamente «\(HealthShortcuts.importName)» y «\(HealthShortcuts.exportName)». Pasos en el README del proyecto, sección \"Salud con Atajos\".")
        }
    }

    /// Cómo llegó cada dato la última vez: con «Orígenes» (sin duplicados) o sumado por
    /// Atajos. Es la forma de saber, sin ver el atajo, si los pasos pueden salir inflados.
    private var importsSection: some View {
        Section {
            ForEach(HealthDiagnosticsReport.importMetrics, id: \.metric) { item in
                let info = report.bridge?.importInfo(for: item.metric)
                VStack(alignment: .leading, spacing: 4) {
                    LabeledContent(item.title) {
                        Text(HealthDiagnosticsReport.modeLabel(info))
                            .foregroundStyle(info?.mayDoubleCount(item.metric) == true ? .orange : .secondary)
                    }
                    if let info {
                        if info.mayDoubleCount(item.metric) {
                            Label("Se suman el iPhone y el Apple Watch: sale más que en Salud.", systemImage: "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                        Text(HealthDiagnosticsReport.detail(info))
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
            }
        } header: {
            Text("Cómo llega cada dato")
        } footer: {
            Text("«Sin duplicados» = el atajo manda las muestras sueltas con su origen y la app cuenta como Salud. «Sumado por Atajos» = búsqueda agrupada por día: con iPhone y Apple Watch a la vez, pasos, distancia y kcal activas salen inflados.")
        }
    }

    private var healthSection: some View {
        Section("HealthKit") {
            LabeledContent("Salud disponible", value: report.healthDataAvailable ? "Sí" : "No")
            LabeledContent("Estado de la solicitud", value: report.requestStatus ?? "Comprobando…")
            LabeledContent("Escritura de entrenamientos", value: report.workoutSharing ?? "Comprobando…")
        }
    }
}

/// Recoge los datos del diagnóstico. Habla con HealthKit directamente (sin pasar por
/// `HealthService`) para ver los errores tal cual, sin traducir.
@MainActor
@Observable
final class HealthDiagnosticsReport {
    struct Verdict {
        let message: String
        let isProblem: Bool
    }

    let bundleIdentifier = Bundle.main.bundleIdentifier ?? "—"
    /// Con el número de build, que coincide con el del artefacto GymTracker-ipa-N.
    let appVersion = AppVersion.display
    let healthDataAvailable = HKHealthStore.isHealthDataAvailable()
    let mode = AppDependencies.shared.healthMode
    private(set) var bridge: HealthBridgeState? = nil
    private(set) var profile: Result<ProvisioningProfile?, Error>? = nil
    private(set) var requestStatus: String? = nil
    private(set) var workoutSharing: String? = nil
    private(set) var requestResult: String? = nil
    private(set) var isRequesting = false

    private let store = HKHealthStore()

    /// Datos del puente que se muestran en «Cómo llega cada dato».
    static let importMetrics: [(metric: HealthBridgeMetric, title: String)] = [
        (.steps, "Pasos"),
        (.distanceKm, "Distancia"),
        (.activeKcal, "Kcal activas"),
        (.basalKcal, "Kcal en reposo"),
        (.bodyMassKg, "Peso"),
    ]

    static func modeLabel(_ info: HealthImportInfo?) -> String {
        switch info?.mode {
        case .samples?: return "Sin duplicados"
        case .dailyTotals?: return "Sumado por Atajos"
        case nil: return "Sin datos desde esta versión"
        }
    }

    static func detail(_ info: HealthImportInfo) -> String {
        var parts = [
            info.at.formatted(date: .abbreviated, time: .shortened),
            "\(info.received) valores",
        ]
        if !info.sources.isEmpty {
            parts.append(info.sources.joined(separator: " > "))
        }
        if !info.examples.isEmpty {
            parts.append("p. ej. " + info.examples.map { "«\($0)»" }.joined(separator: " "))
        }
        return parts.joined(separator: " · ")
    }

    func refresh() async {
        profile = Result { try ProvisioningProfile.embedded() }
        bridge = await AppDependencies.shared.bridgeStore.snapshot()
        guard healthDataAvailable else {
            requestStatus = "Salud no disponible"
            workoutSharing = "—"
            return
        }
        workoutSharing = Self.describe(store.authorizationStatus(for: HealthKitTypes.workout))
        do {
            let status = try await store.statusForAuthorizationRequest(
                toShare: HealthKitTypes.share,
                read: HealthKitTypes.read
            )
            requestStatus = Self.describe(status)
        } catch {
            requestStatus = Self.describe(error)
        }
    }

    func requestAuthorization() async {
        isRequesting = true
        defer { isRequesting = false }
        do {
            try await store.requestAuthorization(toShare: HealthKitTypes.share, read: HealthKitTypes.read)
            requestResult = "OK: HealthKit aceptó la solicitud."
        } catch {
            requestResult = Self.describe(error)
        }
        await refresh()
    }

    var verdict: Verdict? {
        guard case .success(let loaded) = profile else { return nil }
        if let loaded, !loaded.grantsHealthKit {
            if bridge?.lastImportAt != nil {
                return Verdict(
                    message: "La firma no incluye HealthKit (Apple ID gratuito), así que la app usa Salud a través de Atajos, y ya está recibiendo datos.",
                    isProblem: false
                )
            }
            return Verdict(
                message: "La firma no incluye HealthKit (Apple ID gratuito), así que la app usa Salud a través de Atajos. Falta crear los atajos «\(HealthShortcuts.importName)» y «\(HealthShortcuts.exportName)» y ejecutarlos una vez.",
                isProblem: true
            )
        }
        if let requestResult, requestResult.localizedCaseInsensitiveContains("entitlement") {
            return Verdict(
                message: "HealthKit dice que a la app le falta el entitlement de Salud. Hay que reinstalar con una firma que incluya HealthKit.",
                isProblem: true
            )
        }
        if loaded?.grantsHealthKit == true {
            return Verdict(
                message: "La firma incluye HealthKit. Si no ves datos, revisa los permisos en Ajustes > Salud > Acceso a datos y dispositivos > GymTracker.",
                isProblem: false
            )
        }
        return nil
    }

    /// Texto para pegar en un mensaje y compartir el diagnóstico.
    var plainText: String {
        var lines = ["Diagnóstico de Salud — GymTracker", "Versión: \(appVersion)", "Bundle ID: \(bundleIdentifier)"]
        switch profile {
        case .success(let loaded?):
            lines.append("Perfil: \(loaded.name ?? "—") · equipo \(loaded.teamName ?? "—")")
            lines.append("App ID: \(loaded.appIdentifier ?? "—")")
            lines.append("HealthKit en el perfil: \(loaded.grantsHealthKit ? "sí" : "no")")
            lines.append("Entitlements: \(loaded.entitlementKeys.joined(separator: ", "))")
        case .success(.none):
            lines.append("Perfil: ninguno")
        case .failure(let error):
            lines.append("Perfil: error \(error.localizedDescription)")
        case .none:
            break
        }
        lines.append("Modo: \(mode == .shortcuts ? "Atajos" : mode == .healthKit ? "HealthKit" : "sin Salud")")
        if let bridge {
            lines.append("Atajos: último envío \(bridge.lastImportAt?.formatted() ?? "nunca") · \(bridge.days.count) días · peso \(bridge.bodyMass.map { "\($0.kg) kg" } ?? "—") · \(bridge.pendingWorkouts.count) entrenos pendientes")
            for item in Self.importMetrics {
                let info = bridge.importInfo(for: item.metric)
                var line = "\(item.title): \(Self.modeLabel(info))"
                if let info {
                    line += " · " + Self.detail(info)
                }
                lines.append(line)
            }
            if let last = bridge.confirmedWorkouts.last {
                lines.append("Última confirmación: \(last.confirmedAt.formatted()) · «\(last.loggedSample)»")
            } else {
                lines.append("Última confirmación: ninguna")
            }
        }
        lines.append("Salud disponible: \(healthDataAvailable ? "sí" : "no")")
        lines.append("Estado de la solicitud: \(requestStatus ?? "—")")
        lines.append("Escritura de entrenamientos: \(workoutSharing ?? "—")")
        if let requestResult {
            lines.append("Resultado al pedir permiso: \(requestResult)")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: Utilidades

    private static func describe(_ error: Error) -> String {
        let nsError = error as NSError
        return "Error \(nsError.domain) \(nsError.code): \(nsError.localizedDescription)"
    }

    private static func describe(_ status: HKAuthorizationRequestStatus) -> String {
        switch status {
        case .shouldRequest: return "Pendiente de pedir"
        case .unnecessary: return "Ya se pidió"
        case .unknown: return "Desconocido"
        @unknown default: return "Desconocido (\(status.rawValue))"
        }
    }

    private static func describe(_ status: HKAuthorizationStatus) -> String {
        switch status {
        case .notDetermined: return "Sin decidir"
        case .sharingDenied: return "Denegada"
        case .sharingAuthorized: return "Permitida"
        @unknown default: return "Desconocido (\(status.rawValue))"
        }
    }
}
