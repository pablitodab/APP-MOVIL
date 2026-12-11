import Foundation

/// Búsqueda del historial de entrenamientos por nombre o por fecha.
///
/// La fecha se puede escribir como se diga en español: "11 dic", "11 de diciembre",
/// "diciembre", "viernes", "11/12", "11/12/2026", "2026". Se compara desde el inicio de cada
/// palabra, para que "1 dic" no encuentre el 11 de diciembre.
public struct WorkoutSearch: Sendable {
    public let query: String
    private let key: String
    private let calendar: Calendar

    public init(query: String, calendar: Calendar) {
        self.query = query
        self.key = Self.normalize(query)
        self.calendar = calendar
    }

    public var isEmpty: Bool { key.isEmpty }

    /// `names`: nombre del entreno y de sus ejercicios.
    public func matches(names: [String], date: Date) -> Bool {
        guard !isEmpty else { return true }
        if names.contains(where: { Self.containsAtWordStart(Self.normalize($0), key) }) { return true }
        return dateTexts(date).contains { Self.containsAtWordStart($0, key) }
    }

    /// Formas de escribir la fecha, ya normalizadas.
    func dateTexts(_ date: Date) -> [String] {
        let patterns = [
            "EEEE d 'de' MMMM 'de' yyyy",
            "EEEE d MMM yyyy",
            "MMMM yyyy",
            "d/M/yyyy",
            "dd/MM/yyyy",
            "d/M/yy",
            "dd/MM/yy",
            "yyyy/MM/dd",
        ]
        return patterns.map { pattern in
            let formatter = DateFormatter()
            formatter.calendar = calendar
            formatter.locale = calendar.locale ?? Locale(identifier: "es_ES")
            formatter.timeZone = calendar.timeZone
            formatter.dateFormat = pattern
            return Self.normalize(formatter.string(from: date))
        }
    }

    /// Minúsculas, sin tildes, "-" y "." como "/", sin puntos de abreviatura y un solo espacio.
    static func normalize(_ text: String) -> String {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es_ES"))
        var result = ""
        for character in folded {
            switch character {
            case "-": result.append("/")
            case ".": // "dic." o "11.12.2026"
                result.append(result.last?.isNumber == true ? "/" : " ")
            case ",": result.append(" ")
            default: result.append(character)
            }
        }
        return result.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static func containsAtWordStart(_ text: String, _ key: String) -> Bool {
        (" " + text).contains(" " + key)
    }
}
