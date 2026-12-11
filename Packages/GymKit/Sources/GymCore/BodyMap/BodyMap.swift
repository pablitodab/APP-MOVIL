import Foundation

/// Silueta del cuerpo, de frente y de espaldas, dibujada por músculos para el mapa de Progreso.
///
/// Dibujo propio (sin recursos de terceros) en un lienzo de `size` unidades. Cada forma es un
/// trazado SVG reducido (`M`, `L`, `Q`, `C`, `Z` absolutos). Las formas con `mirrored` se definen
/// solo en la mitad izquierda del lienzo y se reflejan para la derecha, así el cuerpo es simétrico.
public enum BodyMap {
    public enum Side: String, CaseIterable, Identifiable, Sendable {
        case front
        case back

        public var id: String { rawValue }

        public var title: String {
            switch self {
            case .front: return "Frente"
            case .back: return "Espalda"
            }
        }
    }

    /// Ancho y alto del lienzo de cada vista.
    public static let size = (width: 200.0, height: 440.0)

    public struct Shape: Sendable {
        public let side: Side
        /// `nil` = parte de la silueta (cabeza, manos, articulaciones...), sin músculo.
        public let muscle: MuscleGroup?
        public let mirrored: Bool
        public let path: String
    }

    /// Una forma ya resuelta: la silueta o un músculo, con su trazado en coordenadas del lienzo.
    public struct Region: Identifiable, Sendable {
        public let id: String
        public let muscle: MuscleGroup?
        public let commands: [PathCommand]
    }

    /// Silueta primero y músculos después, en orden de dibujo.
    public static func regions(for side: Side) -> [Region] {
        var result: [Region] = []
        for (index, shape) in shapes.enumerated() where shape.side == side {
            // Los trazados son constantes del código: un fallo aquí lo detectan los tests.
            guard let commands = try? PathCommand.parse(shape.path) else { continue }
            result.append(Region(id: "\(index)", muscle: shape.muscle, commands: commands))
            if shape.mirrored {
                result.append(Region(id: "\(index)m", muscle: shape.muscle, commands: commands.map { $0.mirrored(width: size.width) }))
            }
        }
        return result.sorted { ($0.muscle == nil ? 0 : 1) < ($1.muscle == nil ? 0 : 1) }
    }

    /// Músculos que tienen zona en el mapa. `fullBody` y `cardio` no la tienen.
    public static var drawableMuscles: Set<MuscleGroup> {
        Set(shapes.compactMap(\.muscle))
    }

    static let shapes: [Shape] = [
        Shape(side: .front, muscle: nil, mirrored: false, path: "M100,6 C112,6 121,17 121,31 C121,46 112,57 100,57 C88,57 79,46 79,31 C79,17 88,6 100,6 Z"),
        Shape(side: .front, muscle: nil, mirrored: false, path: "M89,50 L111,50 L113,78 L87,78 Z"),
        Shape(side: .front, muscle: nil, mirrored: false, path: "M66,78 C82,73 92,71 100,71 C108,71 118,73 134,78 C142,96 141,118 138,134 C134,160 128,185 129,205 C132,220 134,234 134,246 L66,246 C66,234 68,220 71,205 C72,185 66,160 62,134 C59,118 58,96 66,78 Z"),
        Shape(side: .front, muscle: nil, mirrored: true, path: "M68,79 C54,78 44,86 41,104 C39,125 37,148 36,170 L57,173 C59,150 61,128 64,110 Z"),
        Shape(side: .front, muscle: nil, mirrored: true, path: "M36,166 L57,169 C57,195 51,222 47,248 L32,248 C30,222 32,193 36,166 Z"),
        Shape(side: .front, muscle: nil, mirrored: true, path: "M32,244 L47,244 C50,257 47,272 40,280 C33,275 29,259 32,244 Z"),
        Shape(side: .front, muscle: nil, mirrored: true, path: "M66,228 C78,236 90,238 100,238 L99,256 C98,285 97,310 96,332 C96,360 94,386 93,412 L81,412 C79,386 76,360 76,334 C71,300 65,266 66,228 Z"),
        Shape(side: .front, muscle: nil, mirrored: true, path: "M81,409 L94,409 L96,430 L75,430 C75,421 78,415 81,409 Z"),
        Shape(side: .back, muscle: nil, mirrored: false, path: "M100,6 C112,6 121,17 121,31 C121,46 112,57 100,57 C88,57 79,46 79,31 C79,17 88,6 100,6 Z"),
        Shape(side: .back, muscle: nil, mirrored: false, path: "M89,50 L111,50 L113,78 L87,78 Z"),
        Shape(side: .back, muscle: nil, mirrored: false, path: "M66,78 C82,73 92,71 100,71 C108,71 118,73 134,78 C142,96 141,118 138,134 C134,160 128,185 129,205 C132,220 134,234 134,246 L66,246 C66,234 68,220 71,205 C72,185 66,160 62,134 C59,118 58,96 66,78 Z"),
        Shape(side: .back, muscle: nil, mirrored: true, path: "M68,79 C54,78 44,86 41,104 C39,125 37,148 36,170 L57,173 C59,150 61,128 64,110 Z"),
        Shape(side: .back, muscle: nil, mirrored: true, path: "M36,166 L57,169 C57,195 51,222 47,248 L32,248 C30,222 32,193 36,166 Z"),
        Shape(side: .back, muscle: nil, mirrored: true, path: "M32,244 L47,244 C50,257 47,272 40,280 C33,275 29,259 32,244 Z"),
        Shape(side: .back, muscle: nil, mirrored: true, path: "M66,228 C78,236 90,238 100,238 L99,256 C98,285 97,310 96,332 C96,360 94,386 93,412 L81,412 C79,386 76,360 76,334 C71,300 65,266 66,228 Z"),
        Shape(side: .back, muscle: nil, mirrored: true, path: "M81,409 L94,409 L96,430 L75,430 C75,421 78,415 81,409 Z"),
        Shape(side: .front, muscle: .trapezius, mirrored: true, path: "M89,62 C86,70 80,75 72,78 L90,79 Z"),
        Shape(side: .front, muscle: .shoulders, mirrored: true, path: "M66,80 C54,80 45,88 43,104 C47,111 53,113 59,111 C61,99 65,91 71,85 Z"),
        Shape(side: .front, muscle: .chest, mirrored: true, path: "M73,84 C82,80 92,80 99,82 L99,117 C90,124 78,124 67,117 C63,108 64,95 73,84 Z"),
        Shape(side: .front, muscle: .biceps, mirrored: true, path: "M45,113 C50,117 56,117 60,114 C60,135 58,153 55,165 C49,167 43,166 39,163 C40,145 42,128 45,113 Z"),
        Shape(side: .front, muscle: .forearms, mirrored: true, path: "M38,172 L56,174 C55,196 51,220 47,242 L33,242 C32,220 33,196 38,172 Z"),
        Shape(side: .front, muscle: .abs, mirrored: true, path: "M99,123 L99,207 C93,211 87,209 85,205 L83,129 C88,127 94,125 99,123 Z"),
        Shape(side: .front, muscle: .abs, mirrored: true, path: "M80,128 L82,200 C76,195 72,180 69,162 C67,146 67,134 71,124 Z"),
        Shape(side: .front, muscle: .abductors, mirrored: true, path: "M68,216 C69,226 70,236 70,246 C68,244 66,238 66,230 Z"),
        Shape(side: .front, muscle: .quadriceps, mirrored: true, path: "M68,234 C78,243 87,250 93,256 C95,280 94,305 92,326 C86,334 80,334 77,328 C73,300 68,268 68,234 Z"),
        Shape(side: .front, muscle: .adductors, mirrored: true, path: "M95,253 C97,250 99,247 99,246 L98,268 C97,284 96,298 95,310 C96,290 96,270 95,253 Z"),
        Shape(side: .front, muscle: .calves, mirrored: true, path: "M78,344 C81,338 85,338 87,344 L86,398 L82,398 C79,380 77,360 78,344 Z"),
        Shape(side: .front, muscle: .calves, mirrored: true, path: "M89,344 C91,338 94,338 96,344 C97,362 95,380 92,398 L89,398 Z"),
        Shape(side: .back, muscle: .trapezius, mirrored: true, path: "M100,56 L89,64 C84,72 76,77 67,80 C80,86 90,100 100,140 Z"),
        Shape(side: .back, muscle: .shoulders, mirrored: true, path: "M66,80 C54,80 45,88 43,104 C47,111 53,113 59,111 C61,99 65,91 71,85 Z"),
        Shape(side: .back, muscle: .back, mirrored: true, path: "M71,92 C82,100 92,118 98,148 L98,168 C90,178 81,188 75,195 C70,178 65,150 63,124 C63,110 65,100 71,92 Z"),
        Shape(side: .back, muscle: .lowerBack, mirrored: true, path: "M99,170 L99,212 L82,212 C81,206 79,201 77,197 C85,189 92,180 99,170 Z"),
        Shape(side: .back, muscle: .triceps, mirrored: true, path: "M45,113 C50,117 56,117 60,114 C60,135 58,153 55,165 C49,167 43,166 39,163 C40,145 42,128 45,113 Z"),
        Shape(side: .back, muscle: .forearms, mirrored: true, path: "M38,172 L56,174 C55,196 51,220 47,242 L33,242 C32,220 33,196 38,172 Z"),
        Shape(side: .back, muscle: .abductors, mirrored: true, path: "M70,203 C78,200 87,203 93,212 L71,214 Z"),
        Shape(side: .back, muscle: .glutes, mirrored: true, path: "M99,215 L99,250 C90,258 77,256 71,247 C67,237 67,226 70,216 Z"),
        Shape(side: .back, muscle: .hamstrings, mirrored: true, path: "M72,258 C80,263 90,263 97,258 C97,285 95,308 92,326 C86,331 80,331 78,326 C75,305 72,281 72,258 Z"),
        Shape(side: .back, muscle: .calves, mirrored: true, path: "M79,338 C84,333 90,333 95,338 C97,355 96,372 92,386 C88,390 84,390 81,386 C78,372 77,355 79,338 Z"),    ]
}

/// Orden de un trazado SVG reducido, en coordenadas absolutas.
public enum PathCommand: Equatable, Sendable {
    case move(x: Double, y: Double)
    case line(x: Double, y: Double)
    case quad(cx: Double, cy: Double, x: Double, y: Double)
    case cubic(c1x: Double, c1y: Double, c2x: Double, c2y: Double, x: Double, y: Double)
    case close

    public struct ParseError: Error, Equatable {
        public let message: String
    }

    /// Lee "M10,20 L30,40 C... Z". Solo órdenes absolutas `M L Q C Z`.
    public static func parse(_ text: String) throws -> [PathCommand] {
        var commands: [PathCommand] = []
        var tokens = tokenize(text)[...]

        func numbers(_ count: Int, for letter: Character) throws -> [Double] {
            var values: [Double] = []
            for _ in 0..<count {
                guard let token = tokens.first, let value = Double(token) else {
                    throw ParseError(message: "Faltan coordenadas tras \(letter)")
                }
                values.append(value)
                tokens = tokens.dropFirst()
            }
            return values
        }

        while let token = tokens.first {
            tokens = tokens.dropFirst()
            guard token.count == 1, let letter = token.first, letter.isLetter else {
                throw ParseError(message: "Se esperaba una orden y llegó «\(token)»")
            }
            switch letter {
            case "M":
                let v = try numbers(2, for: letter)
                commands.append(.move(x: v[0], y: v[1]))
            case "L":
                let v = try numbers(2, for: letter)
                commands.append(.line(x: v[0], y: v[1]))
            case "Q":
                let v = try numbers(4, for: letter)
                commands.append(.quad(cx: v[0], cy: v[1], x: v[2], y: v[3]))
            case "C":
                let v = try numbers(6, for: letter)
                commands.append(.cubic(c1x: v[0], c1y: v[1], c2x: v[2], c2y: v[3], x: v[4], y: v[5]))
            case "Z":
                commands.append(.close)
            default:
                throw ParseError(message: "Orden no admitida: \(letter)")
            }
        }
        return commands
    }

    private static func tokenize(_ text: String) -> [String] {
        var tokens: [String] = []
        var current = ""
        func flush() {
            if !current.isEmpty { tokens.append(current) }
            current = ""
        }
        for character in text {
            if character.isLetter {
                flush()
                tokens.append(String(character))
            } else if character == "," || character.isWhitespace {
                flush()
            } else {
                current.append(character)
            }
        }
        flush()
        return tokens
    }

    /// Reflejo horizontal en un lienzo de ancho `width`.
    public func mirrored(width: Double) -> PathCommand {
        switch self {
        case .move(let x, let y): return .move(x: width - x, y: y)
        case .line(let x, let y): return .line(x: width - x, y: y)
        case .quad(let cx, let cy, let x, let y): return .quad(cx: width - cx, cy: cy, x: width - x, y: y)
        case .cubic(let c1x, let c1y, let c2x, let c2y, let x, let y):
            return .cubic(c1x: width - c1x, c1y: c1y, c2x: width - c2x, c2y: c2y, x: width - x, y: y)
        case .close: return .close
        }
    }

    /// Puntos (finales y de control) de la orden.
    public var points: [(x: Double, y: Double)] {
        switch self {
        case .move(let x, let y), .line(let x, let y): return [(x, y)]
        case .quad(let cx, let cy, let x, let y): return [(cx, cy), (x, y)]
        case .cubic(let c1x, let c1y, let c2x, let c2y, let x, let y): return [(c1x, c1y), (c2x, c2y), (x, y)]
        case .close: return []
        }
    }
}
