import SwiftUI
import GymCore

/// Silueta anatómica de frente y de espaldas. Cada músculo se pinta con el color de su grupo si
/// el grupo tiene series en el periodo.
struct BodyMapView: View {
    /// Músculos con series en el periodo. Los demás se ven en gris.
    let trained: Set<MuscleGroup>

    var body: some View {
        HStack(spacing: Theme.Spacing.l) {
            ForEach(BodyMap.Side.allCases) { side in
                VStack(spacing: Theme.Spacing.xs) {
                    BodyFigure(side: side, trained: trained)
                        .aspectRatio(BodyMap.size.width / BodyMap.size.height, contentMode: .fit)
                    Text(side.title)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 300)
        .accessibilityElement()
        .accessibilityLabel(accessibilityLabel)
    }

    private var accessibilityLabel: String {
        let names = MuscleGroup.canonical(trained.intersection(BodyMap.drawableMuscles)).map(\.displayName)
        return names.isEmpty ? "Mapa del cuerpo sin músculos entrenados" : "Mapa del cuerpo. Entrenados: " + names.joined(separator: ", ")
    }
}

private struct BodyFigure: View {
    let side: BodyMap.Side
    let trained: Set<MuscleGroup>

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / BodyMap.size.width, size.height / BodyMap.size.height)
            let offsetX = (size.width - BodyMap.size.width * scale) / 2
            let transform = CGAffineTransform(translationX: offsetX, y: 0).scaledBy(x: scale, y: scale)

            for region in BodyMap.regions(for: side) {
                let path = Path(region.commands).applying(transform)
                guard region.muscle != nil else {
                    context.fill(path, with: .color(Self.silhouette))
                    continue
                }
                // Cada músculo anatómico se pinta con el color de su grupo; sin grupo, siempre gris.
                let fill = region.group.flatMap { trained.contains($0) ? $0.mapColor : nil } ?? Self.idleMuscle
                context.fill(path, with: .color(fill))
                // Línea del color de la tarjeta entre músculos vecinos.
                context.stroke(path, with: .color(Theme.cardBackground), style: StrokeStyle(lineWidth: max(0.55, 0.9 * scale), lineJoin: .round))
            }
        }
    }

    // En oscuro, grises azulados más claros que el fondo de la tarjeta: con los grises del
    // sistema el dibujo se fundía con la tarjeta y no se distinguían los músculos.
    private static let silhouette = Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: 0x33344A) : .systemGray5 })
    private static let idleMuscle = Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: 0x5C5D70) : .systemGray3 })
}

private extension Path {
    init(_ commands: [PathCommand]) {
        self.init()
        for command in commands {
            switch command {
            case .move(let x, let y):
                move(to: CGPoint(x: x, y: y))
            case .line(let x, let y):
                addLine(to: CGPoint(x: x, y: y))
            case .quad(let cx, let cy, let x, let y):
                addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: cx, y: cy))
            case .cubic(let c1x, let c1y, let c2x, let c2y, let x, let y):
                addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: c1x, y: c1y), control2: CGPoint(x: c2x, y: c2y))
            case .close:
                closeSubpath()
            }
        }
    }
}

extension MuscleGroup {
    /// Color propio de cada músculo en el mapa y en sus barras. Paleta fija a propósito
    /// (no del tema): cada músculo debe distinguirse de sus vecinos en claro y en oscuro.
    /// Sin violetas, para no confundirse con el color de marca del modo oscuro.
    var mapColor: Color {
        switch self {
        case .chest: return Color(hex: 0xEF4444)
        case .back: return Color(hex: 0x3B82F6)
        case .trapezius: return Color(hex: 0x14B8A6)
        case .shoulders: return Color(hex: 0xF97316)
        case .biceps: return Color(hex: 0x22C55E)
        case .triceps: return Color(hex: 0x22D3EE)
        case .forearms: return Color(hex: 0xB45309)
        case .abs: return Color(hex: 0xFACC15)
        case .lowerBack: return Color(hex: 0xF59E0B)
        case .glutes: return Color(hex: 0xF43F5E)
        case .quadriceps: return Color(hex: 0x84CC16)
        case .hamstrings: return Color(hex: 0xEC4899)
        case .adductors: return Color(hex: 0x0EA5E9)
        case .abductors: return Color(hex: 0xFB923C)
        case .calves: return Color(hex: 0x2DD4BF)
        case .fullBody: return Color(hex: 0x94A3B8)
        case .cardio: return Color(hex: 0xFB7185)
        }
    }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

private extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

#Preview {
    BodyMapView(trained: [.chest, .shoulders, .triceps, .quadriceps, .glutes, .back])
        .padding()
        .gymCard()
        .padding()
        .background(Theme.screenBackground)
}
