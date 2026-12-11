import SwiftUI
import GymCore

/// Mapa del cuerpo y series efectivas por músculo del periodo elegido en Progreso.
///
/// Cada músculo entrenado sale en el mapa con su color, y su barra usa el mismo color, así
/// la lista hace de leyenda. En la vista semanal muestra el total de la semana; en el resto,
/// la media por semana (con el total debajo). Tocar un músculo despliega sus ejercicios.
struct MuscleSetsCard: View {
    let stats: MuscleSetStats
    let calendar: Calendar

    @State private var expanded: Set<String> = []

    private var isWeekly: Bool { stats.period.range == .week }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            header

            BodyMapView(trained: Set(stats.rows.compactMap(\.muscle)))

            if let offMap = offMapNote {
                Text(offMap)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if stats.isEmpty {
                Text("Sin series efectivas en este periodo")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 60)
            } else {
                VStack(spacing: Theme.Spacing.xs) {
                    ForEach(stats.rows) { row in
                        rowView(row)
                    }
                    if let unassigned = stats.unassigned {
                        rowView(unassigned)
                    }
                }
            }

            Text("Sin calentamientos. Izquierda y derecha cuentan como una serie. Cada serie cuenta para todos los músculos de su ejercicio.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .gymCard()
        .onChange(of: stats.period) { expanded = [] }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label("Músculos trabajados", systemImage: "figure.strengthtraining.traditional")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.accentColor)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        let total = stats.totalSets == 1 ? "1 serie efectiva" : "\(stats.totalSets) series efectivas"
        if isWeekly { return "\(total) \(stats.period.isCurrent ? "esta semana" : "en la semana")" }
        let weeks = StatsFormat.number(stats.weekCount, fractionDigits: stats.weekCount < 10 ? 1 : 0, calendar: calendar)
        return "Media por semana · \(total) en \(weeks) semanas"
    }

    /// Músculos con series que no tienen zona en el mapa (cuerpo completo, cardio).
    private var offMapNote: String? {
        let names = stats.rows.compactMap(\.muscle).filter { !BodyMap.drawableMuscles.contains($0) }.map(\.displayName)
        guard !names.isEmpty else { return nil }
        return "\(names.joined(separator: " y ")) no tiene\(names.count > 1 ? "n" : "") zona en el mapa: sus series salen solo en la lista."
    }

    // MARK: - Filas

    @ViewBuilder
    private func rowView(_ row: MuscleSetStats.Row) -> some View {
        let isExpanded = expanded.contains(row.id)
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Button {
                withAnimation(.snappy(duration: 0.2)) {
                    if isExpanded { expanded.remove(row.id) } else { expanded.insert(row.id) }
                }
            } label: {
                HStack(spacing: Theme.Spacing.s) {
                    Text(row.muscle?.displayName ?? "Sin músculo")
                        .font(.subheadline)
                        .foregroundStyle(row.muscle == nil ? Color.secondary : Color.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(width: 104, alignment: .leading)

                    bar(fraction: fraction(of: row), color: row.muscle?.mapColor)

                    Text(value(of: row))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .frame(minWidth: 36, alignment: .trailing)

                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                }
                .frame(minHeight: 32)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(accessibilityLabel(of: row))
            .accessibilityHint(isExpanded ? "Oculta los ejercicios" : "Muestra los ejercicios")

            if isExpanded {
                breakdown(row)
                    .transition(.opacity)
            }
        }
    }

    /// `color == nil`: ejercicios sin músculo, en gris.
    private func bar(fraction: Double, color: Color?) -> some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.fieldBackground)
                Capsule()
                    .fill(color.map { AnyShapeStyle($0.gradient) } ?? AnyShapeStyle(Color.secondary.opacity(0.5)))
                    .frame(width: max(6, proxy.size.width * fraction))
            }
        }
        .frame(height: 10)
        .accessibilityHidden(true)
    }

    private func breakdown(_ row: MuscleSetStats.Row) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(row.exercises) { exercise in
                HStack {
                    Text(exercise.name)
                        .lineLimit(1)
                    Spacer()
                    Text(exercise.sets == 1 ? "1 serie" : "\(exercise.sets) series")
                        .monospacedDigit()
                }
            }
            if !isWeekly {
                Text("Total en el periodo: \(row.totalSets)")
                    .foregroundStyle(.tertiary)
            }
            if row.muscle == nil {
                Text("Asigna músculos a estos ejercicios desde la pestaña Ejercicios.")
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.leading, 104 + Theme.Spacing.s)
        .padding(.bottom, Theme.Spacing.xs)
    }

    // MARK: - Valores

    private func fraction(of row: MuscleSetStats.Row) -> Double {
        guard stats.maxSetsPerWeek > 0 else { return 0 }
        return min(1, row.setsPerWeek / stats.maxSetsPerWeek)
    }

    /// Total de la semana (entero) o media semanal con un decimal.
    private func value(of row: MuscleSetStats.Row) -> String {
        if isWeekly { return "\(row.totalSets)" }
        return StatsFormat.number(row.setsPerWeek, fractionDigits: 1, calendar: calendar)
    }

    private func accessibilityLabel(of row: MuscleSetStats.Row) -> String {
        let name = row.muscle?.displayName ?? "Sin músculo asignado"
        if isWeekly { return "\(name), \(row.totalSets) series" }
        return "\(name), \(value(of: row)) series por semana, \(row.totalSets) en total"
    }
}
