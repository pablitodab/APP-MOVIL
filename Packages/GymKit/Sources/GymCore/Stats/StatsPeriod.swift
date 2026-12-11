import Foundation

/// Rango de tiempo de la pantalla de estadísticas y la agrupación de sus barras.
public enum StatsRange: String, CaseIterable, Identifiable, Sendable {
    /// Semana natural (lunes a domingo), una barra por día.
    case week
    /// Mes natural, una barra por día.
    case month
    /// Año natural (enero a diciembre), una barra por mes.
    case year

    public var id: String { rawValue }

    /// Unidad de cada barra del gráfico.
    public var bucketComponent: Calendar.Component {
        switch self {
        case .week, .month: return .day
        case .year: return .month
        }
    }
}

/// Un periodo concreto de un `StatsRange`: el actual (`offset == 0`) o uno anterior (`offset < 0`).
public struct StatsPeriod: Equatable, Sendable {
    public let range: StatsRange
    public let offset: Int
    /// Intervalo completo `[inicio, fin)`, incluidos los días que aún no han llegado.
    public let interval: DateInterval
    /// Intervalos de cada barra, en orden y sin huecos.
    public let buckets: [DateInterval]

    public init?(range: StatsRange, offset: Int = 0, now: Date, calendar: Calendar) {
        guard let interval = Self.interval(for: range, offset: offset, now: now, calendar: calendar) else { return nil }
        self.range = range
        self.offset = offset
        self.interval = interval
        self.buckets = Self.buckets(of: interval, component: range.bucketComponent, calendar: calendar)
    }

    public var isCurrent: Bool { offset == 0 }

    /// Parte del periodo que ya ha empezado: `[inicio, min(fin, fin de hoy))`.
    /// `nil` si el periodo es entero futuro. Es lo que se pide a Salud.
    public func elapsedInterval(now: Date, calendar: Calendar) -> DateInterval? {
        guard let endOfToday = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) else { return nil }
        let end = min(interval.end, endOfToday)
        guard end > interval.start else { return nil }
        return DateInterval(start: interval.start, end: end)
    }

    /// Días transcurridos del periodo (hoy incluido). Divisor de las medias diarias.
    public func elapsedDayCount(now: Date, calendar: Calendar) -> Int {
        guard let elapsed = elapsedInterval(now: now, calendar: calendar) else { return 0 }
        return GymCalendar.days(in: elapsed, calendar: calendar).count
    }

    /// El periodo inmediatamente anterior del mismo rango.
    public func previous(now: Date, calendar: Calendar) -> StatsPeriod? {
        StatsPeriod(range: range, offset: offset - 1, now: now, calendar: calendar)
    }

    /// Tramo de `previous` comparable con lo transcurrido de este periodo.
    ///
    /// Un periodo pasado se compara entero con el anterior. El periodo en curso se compara con
    /// los mismos días del anterior: el jueves, lunes a jueves frente a lunes a jueves de la semana
    /// pasada (no frente a la semana entera, que siempre saldría peor). `nil` si este periodo aún
    /// no ha empezado.
    public func comparableInterval(of previous: StatsPeriod, now: Date, calendar: Calendar) -> DateInterval? {
        guard let elapsed = elapsedInterval(now: now, calendar: calendar) else { return nil }
        if elapsed.end >= interval.end { return previous.interval }
        let days = elapsedDayCount(now: now, calendar: calendar)
        guard let end = calendar.date(byAdding: .day, value: days, to: previous.interval.start) else { return nil }
        return DateInterval(start: previous.interval.start, end: min(end, previous.interval.end))
    }

    /// Índice de la barra que contiene `date`, o `nil` si está fuera del periodo.
    public func bucketIndex(for date: Date) -> Int? {
        guard date >= interval.start, date < interval.end else { return nil }
        return buckets.firstIndex { date >= $0.start && date < $0.end }
    }

    private static func interval(for range: StatsRange, offset: Int, now: Date, calendar: Calendar) -> DateInterval? {
        switch range {
        case .week:
            guard let anchor = calendar.date(byAdding: .weekOfYear, value: offset, to: now) else { return nil }
            return calendar.dateInterval(of: .weekOfYear, for: anchor)
        case .month:
            guard let anchor = calendar.date(byAdding: .month, value: offset, to: now) else { return nil }
            return calendar.dateInterval(of: .month, for: anchor)
        case .year:
            guard let anchor = calendar.date(byAdding: .year, value: offset, to: now) else { return nil }
            return calendar.dateInterval(of: .year, for: anchor)
        }
    }

    private static func buckets(of interval: DateInterval, component: Calendar.Component, calendar: Calendar) -> [DateInterval] {
        var result: [DateInterval] = []
        var current = interval.start
        while current < interval.end {
            guard let next = calendar.date(byAdding: component, value: 1, to: current), next > current else { break }
            result.append(DateInterval(start: current, end: min(next, interval.end)))
            current = next
        }
        return result
    }
}
