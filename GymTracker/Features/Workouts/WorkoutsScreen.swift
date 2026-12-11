import SwiftUI
import SwiftData
import GymCore
import GymData

/// Pestaña "Entrenamiento": empezar o continuar un entrenamiento, lo que toca hoy según el
/// plan, las plantillas y los últimos entrenos (con acceso al historial completo). El
/// catálogo de ejercicios está en su propia pestaña.
struct WorkoutsScreen: View {
    @Environment(\.modelContext) private var context
    @Environment(WorkoutLauncher.self) private var launcher
    @Query(filter: #Predicate<Workout> { $0.endedAt == nil }, sort: \Workout.startedAt, order: .reverse)
    private var inProgress: [Workout]
    @Query(filter: #Predicate<Workout> { $0.endedAt != nil }, sort: \Workout.startedAt, order: .reverse)
    private var finished: [Workout]

    @State private var path = NavigationPath()
    @State private var creatingTemplate = false
    @State private var signingExpiry = SigningExpiryMonitor.installed()

    var body: some View {
        NavigationStack(path: $path) {
            GymList {
                SigningExpirySection(monitor: signingExpiry)

                Section {
                    Group {
                        if let current = inProgress.first {
                            ActiveWorkoutBanner(workout: current) { launcher.presented = current }
                        } else {
                            StartWorkoutCard(
                                week: weekSummary,
                                lastWorkout: finished.first,
                                onStart: { start(template: nil) },
                                onRepeat: { start(template: $0) }
                            )
                        }
                    }
                    .plainListRow()
                }

                PlanSection(
                    finished: finished,
                    canStart: inProgress.isEmpty,
                    onStart: { start(from: $0) },
                    onEdit: { path.append(WorkoutRoute.plan) }
                )

                TemplatesSection(
                    canStart: inProgress.isEmpty,
                    onStart: { start(from: $0) },
                    onOpen: { path.append(WorkoutRoute.template($0)) },
                    onShowAll: { path.append(WorkoutRoute.templates) },
                    onCreate: { creatingTemplate = true }
                )

                RecentWorkoutsSection(workouts: finished) { path.append(WorkoutRoute.history) }
            }
            .refreshesSigningExpiry(signingExpiry)
            .navigationTitle("Entrenamiento")
            .settingsButton()
            .workoutRouteDestinations(path: $path)
            .newTemplateAlert(isPresented: $creatingTemplate) { name in
                path.append(WorkoutRoute.template(WorkoutTemplate.create(named: name, in: context)))
            }
            #if DEBUG
            .task {
                if ScreenshotMode.opensActiveWorkout, launcher.presented == nil { launcher.presented = inProgress.first }
                if ScreenshotMode.opensPlan, path.isEmpty { path.append(WorkoutRoute.plan) }
                if ScreenshotMode.opensHistory, path.isEmpty { path.append(WorkoutRoute.history) }
            }
            #endif
        }
    }

    /// Entrenamientos terminados en la semana actual (lunes a domingo).
    private var weekSummary: WeekSummary {
        let calendar = GymCalendar.make()
        guard let week = calendar.dateInterval(of: .weekOfYear, for: .now) else { return WeekSummary(count: 0, seconds: 0) }
        let thisWeek = finished.filter { week.contains($0.startedAt) }
        return WeekSummary(count: thisWeek.count, seconds: thisWeek.compactMap(\.duration).reduce(0, +))
    }

    private func start(template: Workout?) {
        if launcher.start(template: template, in: context) { path = NavigationPath() }
    }

    private func start(from template: WorkoutTemplate) {
        if launcher.start(from: template, in: context) { path = NavigationPath() }
    }
}

private struct WeekSummary {
    let count: Int
    let seconds: TimeInterval
}

/// Tarjeta de inicio: resumen de la semana, empezar y repetir el último entrenamiento.
private struct StartWorkoutCard: View {
    let week: WeekSummary
    let lastWorkout: Workout?
    let onStart: () -> Void
    let onRepeat: (Workout) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.l) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("ESTA SEMANA")
                        .font(.caption.weight(.bold))
                        .tracking(0.8)
                        .foregroundStyle(.white.opacity(0.75))
                    Text(weekTitle)
                        .font(.title2.weight(.bold))
                        .contentTransition(.numericText())
                    if week.seconds > 0 {
                        Text("\(WorkoutFormat.duration(week.seconds)) entrenando")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.85))
                    }
                }
                Spacer()
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9))
                    .accessibilityHidden(true)
            }

            VStack(spacing: Theme.Spacing.s) {
                Button(action: onStart) {
                    Label("Empezar entrenamiento", systemImage: "play.fill")
                }
                .buttonStyle(PrimaryActionButtonStyle(onTintedBackground: true))

                if let lastWorkout {
                    Button {
                        onRepeat(lastWorkout)
                    } label: {
                        Label("Repetir \(lastWorkout.displayTitle)", systemImage: "arrow.clockwise")
                            .lineLimit(1)
                    }
                    .buttonStyle(SecondaryActionButtonStyle(onTintedBackground: true))
                    .accessibilityHint("Empieza con los mismos ejercicios y las series de la última vez")
                }
            }
        }
        .foregroundStyle(.white)
        .padding(Theme.Spacing.l + 4)
        .background(BrandGradientBackground())
    }

    private var weekTitle: String {
        switch week.count {
        case 0: return "Aún sin entrenar"
        case 1: return "1 entreno"
        default: return "\(week.count) entrenos"
        }
    }
}

/// Tarjeta del entrenamiento en curso con su cronómetro.
private struct ActiveWorkoutBanner: View {
    let workout: Workout
    let onContinue: () -> Void

    var body: some View {
        Button(action: onContinue) {
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                HStack {
                    LiveBadge()
                    Spacer()
                    Text("\(workout.exercises.count) ej. · \(workout.totals.workingSets) series")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white.opacity(0.85))
                }
                Text(workout.displayTitle)
                    .font(.title2.weight(.bold))
                    .lineLimit(1)
                Text(workout.startedAt, style: .timer)
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Label("Continuar", systemImage: "arrow.up.forward")
                    .font(.headline)
                    .foregroundStyle(Theme.accentFill)
                    .frame(maxWidth: .infinity, minHeight: Theme.primaryButtonHeight)
                    .background(.white, in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
            }
            .foregroundStyle(.white)
            .padding(Theme.Spacing.l + 4)
            .background(BrandGradientBackground())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Entrenamiento en curso: \(workout.displayTitle). Continuar")
    }
}

/// Indicador "EN CURSO" con un punto que late.
private struct LiveBadge: View {
    @State private var pulsing = false

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(.white)
                .frame(width: 8, height: 8)
                .opacity(pulsing ? 0.3 : 1)
                .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: pulsing)
            Text("EN CURSO")
                .font(.caption.weight(.bold))
                .tracking(0.8)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(.white.opacity(0.2), in: Capsule())
        .onAppear { pulsing = true }
    }
}

#Preview("Con datos") {
    WorkoutsScreen()
        .modelContainer(PreviewData.container)
        .environment(WorkoutLauncher())
}

#Preview("Vacío") {
    WorkoutsScreen()
        .modelContainer(try! GymPersistence.makeContainer(inMemory: true))
        .environment(WorkoutLauncher())
}
