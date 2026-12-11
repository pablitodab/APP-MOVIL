import Foundation

/// Reglas del aviso de caducidad de la firma de la app instalada.
///
/// Con un Apple ID gratuito (Sideloadly) el perfil caduca a los 7 días y, a partir de
/// ese momento, iOS deja de abrir la app hasta que se reinstala. La app avisa en Inicio
/// cuando quedan `warningWindow` o menos y programa una notificación local el día antes.
public enum SigningExpiry {
    /// Margen en el que se muestra el aviso en Inicio: 2 días.
    public static let warningWindow: TimeInterval = 2 * 86_400

    /// Hora local a la que llega la notificación del día antes.
    public static let reminderHour = 10

    public enum Status: Equatable, Sendable {
        /// Queda más de `warningWindow`: no se avisa.
        case valid
        /// Quedan `warningWindow` o menos.
        case expiringSoon
        /// Ya ha caducado.
        case expired
    }

    public static func status(expiration: Date, now: Date) -> Status {
        let remaining = expiration.timeIntervalSince(now)
        if remaining <= 0 { return .expired }
        if remaining <= warningWindow { return .expiringSoon }
        return .valid
    }

    /// Momento de la notificación: el día anterior a la caducidad, a las `reminderHour`
    /// (hora local de `calendar`). `nil` si ese momento ya ha pasado: entonces el aviso
    /// de Inicio cubre el caso y una notificación inmediata solo molestaría.
    public static func reminderDate(expiration: Date, now: Date, calendar: Calendar) -> Date? {
        guard let dayBefore = calendar.date(byAdding: .day, value: -1, to: expiration),
              let reminder = calendar.date(bySettingHour: reminderHour, minute: 0, second: 0, of: dayBefore),
              reminder > now
        else { return nil }
        return reminder
    }
}
