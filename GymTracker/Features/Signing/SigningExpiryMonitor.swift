import Foundation
import Observation
import OSLog
import UserNotifications
import GymCore

private let logger = Logger(subsystem: "com.pablitodab.gymtracker", category: "signing")

/// Caducidad de la firma de la app instalada: estado para el aviso de Inicio y
/// notificación local del día antes.
///
/// La fecha sale del perfil embebido (`embedded.mobileprovision`). Sin perfil o sin fecha
/// (simulador, TestFlight, perfil ilegible) no hay nada que avisar y no se pide permiso.
/// Cada reinstalación con Sideloadly trae un perfil nuevo, así que la notificación se
/// reprograma cada vez que la app vuelve a primer plano.
@MainActor
@Observable
final class SigningExpiryMonitor {
    static let reminderIdentifier = "signing-expiry-reminder"

    let expiration: Date?
    private(set) var now = Date.now
    /// `nil` hasta la primera consulta a los ajustes de notificaciones.
    private(set) var authorization: UNAuthorizationStatus? = nil

    init(expiration: Date?) {
        self.expiration = expiration
    }

    /// Monitor con la fecha de caducidad de la instalación actual.
    static func installed() -> SigningExpiryMonitor {
        SigningExpiryMonitor(expiration: installedExpiration)
    }

    /// El perfil no cambia mientras la app está abierta: se lee una sola vez.
    private static let installedExpiration: Date? = {
        #if DEBUG
        if let hours = ScreenshotMode.signingExpiresInHours {
            return Date.now.addingTimeInterval(hours * 3600)
        }
        if ScreenshotMode.isEnabled { return nil }
        #endif
        do {
            return try ProvisioningProfile.embedded()?.expirationDate
        } catch {
            logger.error("No se pudo leer el perfil para la caducidad: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }()

    var status: SigningExpiry.Status? {
        expiration.map { SigningExpiry.status(expiration: $0, now: now) }
    }

    /// Se ofrece activar el aviso solo mientras la firma es válida y iOS aún no ha
    /// preguntado: si ya caduca en breve, el aviso de Inicio basta.
    var offersReminder: Bool {
        status == .valid && authorization == .notDetermined
    }

    /// Actualiza el estado y reprograma (o retira) la notificación.
    func refresh() async {
        now = .now
        guard let expiration else { return }
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        authorization = settings.authorizationStatus

        center.removePendingNotificationRequests(withIdentifiers: [Self.reminderIdentifier])
        guard Self.canNotify(settings.authorizationStatus),
              let date = SigningExpiry.reminderDate(expiration: expiration, now: now, calendar: .current)
        else { return }

        let content = UNMutableNotificationContent()
        content.title = "La firma de GymTracker caduca mañana"
        content.body = "Caduca el \(expiration.formatted(date: .abbreviated, time: .shortened)). "
            + "Reinstala el IPA con Sideloadly antes para poder seguir abriendo la app. No la borres: instala encima."
        content.sound = .default
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let request = UNNotificationRequest(
            identifier: Self.reminderIdentifier,
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        )
        do {
            try await center.add(request)
        } catch {
            logger.error("No se pudo programar el aviso de caducidad: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Pide permiso de notificaciones (solo tras pulsar «Activar aviso») y programa el aviso.
    func requestPermission() async {
        do {
            _ = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        } catch {
            logger.error("Fallo al pedir permiso de notificaciones: \(error.localizedDescription, privacy: .public)")
        }
        await refresh()
    }

    private static func canNotify(_ status: UNAuthorizationStatus) -> Bool {
        switch status {
        case .authorized, .provisional, .ephemeral: return true
        case .denied, .notDetermined: return false
        @unknown default: return false
        }
    }
}
