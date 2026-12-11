import SwiftUI
import GymCore

/// Racha semanal y calendario del periodo elegido: la semana día a día, el mes entero o los
/// doce meses del año. Un punto por día, gris sin entreno y del color de marca con entreno.
/// Las semanas empiezan en lunes.
struct TrainingCalendarCard: View {
    let period: StatsPeriod
    /// Inicio de cada entrenamiento terminado.
    let workoutDates: [Date]
    let calendar: Calendar
    let onPrevious: () -> Void
    let onNext: () -> Void
    /// En la vista anual, al tocar un mes.
    let onSelectMonth: (Date) -> Void

    var body: some View {
        let now = Date.now
        let trainedDays = GymCalendar.trainedDays(workoutDates, calendar: calendar)
        let streak = WeeklyStreak.compute(workoutDates: workoutDates, now: now, calendar: calendar)
        let today = calendar.startOfDay(for: now)

        VStack(alignment: .leading, spacing: Theme.Spacing.l) {
            StreakHeader(streak: streak)
            Divider()
            header(trainedDays: trainedDays)
            switch period.range {
            case .week:
                WeekDotsRow(days: GymCalendar.days(in: period.interval, calendar: calendar), trainedDays: trainedDays, today: today, calendar: calendar)
            case .month:
                if let grid = MonthGrid(containing: period.interval.start, calendar: calendar) {
                    MonthDotsGrid(grid: grid, trainedDays: trainedDays, today: today, calendar: calendar)
                }
            case .year:
                YearGrid(months: period.buckets, trainedDays: trainedDays, today: today, calendar: calendar, onSelect: onSelectMonth)
            }
        }
        .gymCard()
    }

    private func header(trainedDays: Set<Date>) -> some View {
        let count = GymCalendar.days(in: period.interval, calendar: calendar).filter { trainedDays.contains($0) }.count
        return HStack {
            Button(action: onPrevious) {
                Image(systemName: "chevron.left")
                    .frame(width: 36, height: 36)
            }
            .accessibilityLabel("Periodo anterior")

            Spacer()
            VStack(spacing: 2) {
                Text(StatsFormat.periodTitle(period, calendar: calendar))
                    .font(.headline.weight(.bold))
                    .contentTransition(.opacity)
                Text(count == 1 ? "1 día entrenado" : "\(count) días entrenados")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            Spacer()

            Button(action: onNext) {
                Image(systemName: "chevron.right")
                    .frame(width: 36, height: 36)
            }
            .disabled(period.offset >= 0)
            .accessibilityLabel("Periodo siguiente")
        }
        .buttonStyle(.borderless)
    }
}

private struct StreakHeader: View {
    let streak: WeeklyStreak

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "flame.fill")
                .font(.title2)
                .foregroundStyle(streak.current > 0 ? Theme.streak : Color.secondary)
                .frame(width: 44, height: 44)
                .background(
                    (streak.current > 0 ? Theme.streak : Color.secondary).opacity(0.15),
                    in: RoundedRectangle(cornerRadius: 13, style: .continuous)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(streak.current == 1 ? "1 semana seguida" : "\(streak.current) semanas seguidas")
                    .font(.title3.weight(.bold))
                    .contentTransition(.numericText())
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        if streak.current == 0 {
            return "Entrena esta semana para empezar una racha."
        }
        var parts: [String] = []
        if !streak.isCurrentWeekDone {
            parts.append("Entrena esta semana para mantenerla.")
        }
        if streak.longest > streak.current {
            parts.append("Mejor racha: \(streak.longest) semanas.")
        }
        return parts.isEmpty ? "Esta semana ya cuenta." : parts.joined(separator: " ")
    }
}

// MARK: - Semana

private struct WeekDotsRow: View {
    let days: [Date]
    let trainedDays: Set<Date>
    let today: Date
    let calendar: Calendar

    var body: some View {
        let symbols = MonthGrid.weekdaySymbols(calendar: calendar)
        HStack(spacing: 0) {
            ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                VStack(spacing: 6) {
                    Text(symbols.indices.contains(index) ? symbols[index].uppercased() : "")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                    Text(day.formatted(StatsFormat.dateStyle(.dateTime.day(), calendar: calendar)))
                        .font(.subheadline.weight(day == today ? .bold : .regular))
                        .monospacedDigit()
                    DayDot(trained: trainedDays.contains(day), isToday: day == today, isFuture: day > today, size: 14)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement()
                .accessibilityLabel(dayLabel(day, trainedDays: trainedDays, calendar: calendar))
            }
        }
    }
}

// MARK: - Mes

private struct MonthDotsGrid: View {
    let grid: MonthGrid
    let trainedDays: Set<Date>
    let today: Date
    let calendar: Calendar

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

    var body: some View {
        let symbols = MonthGrid.weekdaySymbols(calendar: calendar)
        let cells = grid.weeks.flatMap { $0 }

        VStack(spacing: 8) {
            LazyVGrid(columns: columns, spacing: 0) {
                ForEach(symbols.indices, id: \.self) { index in
                    Text(symbols[index].uppercased())
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityHidden(true)

            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(cells.indices, id: \.self) { index in
                    if let day = cells[index] {
                        DayDot(trained: trainedDays.contains(day), isToday: day == today, isFuture: day > today)
                            .accessibilityElement()
                            .accessibilityLabel(dayLabel(day, trainedDays: trainedDays, calendar: calendar))
                    } else {
                        Color.clear
                            .frame(height: 22)
                            .accessibilityHidden(true)
                    }
                }
            }
        }
    }
}

// MARK: - Año

/// Doce meses en miniatura; tocar uno abre su vista mensual.
private struct YearGrid: View {
    /// Intervalo de cada mes del año.
    let months: [DateInterval]
    let trainedDays: Set<Date>
    let today: Date
    let calendar: Calendar
    let onSelect: (Date) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: Theme.Spacing.m), count: 3)

    var body: some View {
        LazyVGrid(columns: columns, spacing: Theme.Spacing.l) {
            ForEach(months, id: \.start) { month in
                Button {
                    onSelect(month.start)
                } label: {
                    MiniMonth(month: month, trainedDays: trainedDays, today: today, calendar: calendar)
                }
                .buttonStyle(.plain)
                .disabled(month.start > today)
            }
        }
    }
}

private struct MiniMonth: View {
    let month: DateInterval
    let trainedDays: Set<Date>
    let today: Date
    let calendar: Calendar

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)

    var body: some View {
        let cells = MonthGrid(containing: month.start, calendar: calendar).map { $0.weeks.flatMap { $0 } } ?? []
        let trainedCount = cells.compactMap { $0 }.filter { trainedDays.contains($0) }.count
        let isCurrent = month.contains(today)

        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Text(StatsFormat.capitalized(month.start.formatted(StatsFormat.dateStyle(.dateTime.month(.abbreviated), calendar: calendar))))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(isCurrent ? Color.accentColor : Color.primary)
                Spacer(minLength: 0)
                if trainedCount > 0 {
                    Text("\(trainedCount)")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            LazyVGrid(columns: columns, spacing: 3) {
                ForEach(cells.indices, id: \.self) { index in
                    if let day = cells[index] {
                        Circle()
                            .fill(trainedDays.contains(day) ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(Color(.systemGray4)))
                            .frame(width: 6, height: 6)
                            .opacity(day > today ? 0.4 : 1)
                    } else {
                        Color.clear.frame(width: 6, height: 6)
                    }
                }
            }
        }
        .padding(Theme.Spacing.s)
        .background(Theme.fieldBackground.opacity(0.5), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement()
        .accessibilityLabel(accessibilityLabel(trainedCount: trainedCount))
        .accessibilityHint("Abre el mes")
    }

    private func accessibilityLabel(trainedCount: Int) -> String {
        let name = month.start.formatted(StatsFormat.dateStyle(.dateTime.month(.wide), calendar: calendar))
        return trainedCount == 1 ? "\(name), 1 día entrenado" : "\(name), \(trainedCount) días entrenados"
    }
}

// MARK: - Comunes

private func dayLabel(_ day: Date, trainedDays: Set<Date>, calendar: Calendar) -> String {
    let date = day.formatted(StatsFormat.dateStyle(.dateTime.day().month(.wide), calendar: calendar))
    return trainedDays.contains(day) ? "\(date), entrenado" : "\(date), sin entreno"
}

private struct DayDot: View {
    let trained: Bool
    let isToday: Bool
    let isFuture: Bool
    var size: CGFloat = 12

    var body: some View {
        Circle()
            .fill(trained ? AnyShapeStyle(Color.accentColor.gradient) : AnyShapeStyle(Color(.systemGray4)))
            .frame(width: trained ? size : size - 2, height: trained ? size : size - 2)
            .shadow(color: trained ? Color.accentColor.opacity(0.45) : .clear, radius: 3)
            .opacity(isFuture ? 0.4 : 1)
            .frame(width: size + 10, height: size + 10)
            .overlay {
                if isToday {
                    Circle().strokeBorder(Color.accentColor, lineWidth: 1.5)
                }
            }
    }
}

#Preview {
    let calendar = GymCalendar.make()
    let dates = [-1, -3, -8, -10, -16, -40, -70].compactMap { calendar.date(byAdding: .day, value: $0, to: .now) }
    return ScrollView {
        VStack {
            ForEach(StatsRange.allCases) { range in
                if let period = StatsPeriod(range: range, now: .now, calendar: calendar) {
                    TrainingCalendarCard(period: period, workoutDates: dates, calendar: calendar, onPrevious: {}, onNext: {}, onSelectMonth: { _ in })
                }
            }
        }
        .padding()
    }
    .background(Theme.screenBackground)
}
