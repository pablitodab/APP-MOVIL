import Foundation

/// Silueta del cuerpo, de frente y de espaldas, dibujada por músculos anatómicos para el mapa de Progreso.
///
/// Dibujo propio (sin recursos de terceros) en un lienzo de `size` unidades. Cada forma es un
/// trazado SVG reducido (`M`, `L`, `Q`, `C`, `Z` absolutos). Las formas con `mirrored` se definen
/// solo en la mitad izquierda del lienzo y se reflejan para la derecha, así el cuerpo es simétrico.
///
/// El mapa separa más músculos de los que guarda la app (deltoides anterior, lateral y posterior,
/// pectoral superior e inferior...). Cada `Muscle` se pinta con el color de su `MuscleGroup`, así
/// no cambia nada de lo guardado ni de la copia de seguridad.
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
        public let muscle: Muscle?
        public let mirrored: Bool
        public let path: String
    }

    /// Una forma ya resuelta: la silueta o un músculo, con su trazado en coordenadas del lienzo.
    public struct Region: Identifiable, Sendable {
        public let id: String
        public let muscle: Muscle?
        public let commands: [PathCommand]

        /// Grupo con el que se pinta; `nil` en la silueta y en los músculos sin grupo.
        public var group: MuscleGroup? { muscle?.group }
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

    /// Grupos que tienen zona en el mapa. `fullBody` y `cardio` no la tienen.
    public static var drawableMuscles: Set<MuscleGroup> {
        Set(shapes.compactMap { $0.muscle?.group })
    }

    static let shapes: [Shape] = {
        var result: [Shape] = []
        for side in Side.allCases {
            result += silhouette.map { Shape(side: side, muscle: nil, mirrored: $0.mirrored, path: $0.path) }
        }
        result += frontMuscles.map { Shape(side: .front, muscle: $0.muscle, mirrored: true, path: $0.path) }
        result += backMuscles.map { Shape(side: .back, muscle: $0.muscle, mirrored: true, path: $0.path) }
        return result
    }()

    /// Músculos anatómicos que se dibujan. Cada uno pertenece a un `MuscleGroup` (el que guarda la app)
    /// o a ninguno (`nil`): esos se ven siempre en gris porque ningún grupo de la app los entrena.
    public enum Muscle: String, CaseIterable, Identifiable, Sendable {
        case sternocleidomastoid
        case sternohyoid
        case splenius
        case upperTrapezius
        case middleTrapezius
        case lowerTrapezius
        case anteriorDeltoid
        case lateralDeltoid
        case posteriorDeltoid
        case upperChest
        case lowerChest
        case pectoralAbdominal
        case serratus
        case obliques
        case rectusAbdominis
        case bicepsLong
        case bicepsShort
        case brachialis
        case tricepsLong
        case tricepsLateral
        case tricepsMedial
        case brachioradialis
        case pronatorTeres
        case flexorCarpiRadialis
        case flexorCarpiUlnaris
        case extensorCarpiRadialis
        case extensorDigitorum
        case extensorCarpiUlnaris
        case rhomboids
        case infraspinatus
        case teresMinor
        case teresMajor
        case latissimus
        case erectorSpinae
        case gluteusMedius
        case tensorFasciaeLatae
        case gluteusMaximus
        case rectusFemoris
        case vastusLateralis
        case vastusMedialis
        case sartorius
        case pectineus
        case adductorLongus
        case gracilis
        case adductorMagnus
        case bicepsFemoris
        case semitendinosus
        case semimembranosus
        case gastrocnemius
        case soleus
        case tibialisAnterior
        case extensorDigitorumLongus
        case peroneusLongus
        case iliotibialBand

        public var id: String { rawValue }

        public var displayName: String {
            switch self {
            case .sternocleidomastoid: return "Esternocleidomastoideo"
            case .sternohyoid: return "Esternohioideo"
            case .splenius: return "Esplenio"
            case .upperTrapezius: return "Trapecio superior"
            case .middleTrapezius: return "Trapecio medio"
            case .lowerTrapezius: return "Trapecio inferior"
            case .anteriorDeltoid: return "Deltoides anterior"
            case .lateralDeltoid: return "Deltoides lateral"
            case .posteriorDeltoid: return "Deltoides posterior"
            case .upperChest: return "Pectoral superior"
            case .lowerChest: return "Pectoral medio"
            case .pectoralAbdominal: return "Pectoral inferior"
            case .serratus: return "Serrato anterior"
            case .obliques: return "Oblicuos"
            case .rectusAbdominis: return "Recto abdominal"
            case .bicepsLong: return "Bíceps (cabeza larga)"
            case .bicepsShort: return "Bíceps (cabeza corta)"
            case .brachialis: return "Braquial"
            case .tricepsLong: return "Tríceps (cabeza larga)"
            case .tricepsLateral: return "Tríceps (cabeza lateral)"
            case .tricepsMedial: return "Tríceps (cabeza medial)"
            case .brachioradialis: return "Braquiorradial"
            case .pronatorTeres: return "Pronador redondo"
            case .flexorCarpiRadialis: return "Flexor radial del carpo"
            case .flexorCarpiUlnaris: return "Flexor cubital del carpo"
            case .extensorCarpiRadialis: return "Extensor radial del carpo"
            case .extensorDigitorum: return "Extensor de los dedos"
            case .extensorCarpiUlnaris: return "Extensor cubital del carpo"
            case .rhomboids: return "Romboides"
            case .infraspinatus: return "Infraespinoso"
            case .teresMinor: return "Redondo menor"
            case .teresMajor: return "Redondo mayor"
            case .latissimus: return "Dorsal ancho"
            case .erectorSpinae: return "Erectores (lumbares)"
            case .gluteusMedius: return "Glúteo medio"
            case .tensorFasciaeLatae: return "Tensor de la fascia lata"
            case .gluteusMaximus: return "Glúteo mayor"
            case .rectusFemoris: return "Recto femoral"
            case .vastusLateralis: return "Vasto lateral"
            case .vastusMedialis: return "Vasto medial"
            case .sartorius: return "Sartorio"
            case .pectineus: return "Pectíneo"
            case .adductorLongus: return "Aductor largo"
            case .gracilis: return "Grácil"
            case .adductorMagnus: return "Aductor mayor"
            case .bicepsFemoris: return "Bíceps femoral"
            case .semitendinosus: return "Semitendinoso"
            case .semimembranosus: return "Semimembranoso"
            case .gastrocnemius: return "Gemelos"
            case .soleus: return "Sóleo"
            case .tibialisAnterior: return "Tibial anterior"
            case .extensorDigitorumLongus: return "Extensor largo de los dedos"
            case .peroneusLongus: return "Peroneo largo"
            case .iliotibialBand: return "Cintilla iliotibial"
            }
        }

        /// Grupo de la app con el que se pinta. `nil` = siempre en gris.
        public var group: MuscleGroup? {
            switch self {
            case .sternocleidomastoid, .sternohyoid, .splenius, .brachialis, .tibialisAnterior, .extensorDigitorumLongus, .peroneusLongus, .iliotibialBand: return nil
            case .upperTrapezius, .middleTrapezius, .lowerTrapezius: return .trapezius
            case .anteriorDeltoid, .lateralDeltoid, .posteriorDeltoid: return .shoulders
            case .upperChest, .lowerChest, .pectoralAbdominal: return .chest
            case .serratus, .obliques, .rectusAbdominis: return .abs
            case .bicepsLong, .bicepsShort: return .biceps
            case .tricepsLong, .tricepsLateral, .tricepsMedial: return .triceps
            case .brachioradialis, .pronatorTeres, .flexorCarpiRadialis, .flexorCarpiUlnaris, .extensorCarpiRadialis, .extensorDigitorum, .extensorCarpiUlnaris: return .forearms
            case .rhomboids, .infraspinatus, .teresMinor, .teresMajor, .latissimus: return .back
            case .erectorSpinae: return .lowerBack
            case .gluteusMedius, .tensorFasciaeLatae: return .abductors
            case .gluteusMaximus: return .glutes
            case .rectusFemoris, .vastusLateralis, .vastusMedialis, .sartorius: return .quadriceps
            case .pectineus, .adductorLongus, .gracilis, .adductorMagnus: return .adductors
            case .bicepsFemoris, .semitendinosus, .semimembranosus: return .hamstrings
            case .gastrocnemius, .soleus: return .calves
            }
        }
    }

    /// Silueta común a las dos vistas: (trazado, reflejado).
    private static let silhouette: [(path: String, mirrored: Bool)] = [
        ("M100,7 C110,7 117,15 117,28 C117,36 115,43 111,48 C108,52 104,54 100,54 C96,54 92,52 89,48 C85,43 83,36 83,28 C83,15 90,7 100,7 Z", false), // cabeza
        ("M88,44 L100,44 L100,76 L84,76 C87,66 88,56 88,44 Z", true), // cuello
        ("M100,70 L89,62 C84,70 76,74 64,77 C52,78 42,84 38,94 C36,103 38,112 44,118 L62,114 C63,130 66,143 68,156 C70,168 69,178 67,188 C64,198 62,208 63,221 L100,231 Z", true), // tronco
        ("M40,98 C34,115 31,139 31,164 L54,166 C57,152 60,136 62,115 Z", true), // brazo
        ("M31,160 C26,173 24,191 25,212 L26,229 L38,229 C46,212 54,190 55,165 Z", true), // antebrazo
        ("M26,225 L38,226 C40,236 38,249 33,263 C30,268 24,268 22,263 C20,249 22,236 26,225 Z", true), // mano
        ("M64,196 C60,213 59,259 70,330 C66,352 69,376 79,408 L93,408 C96,380 100,358 95,334 C97,288 99,259 99,234 L100,226 L100,196 Z", true), // pierna
        ("M79,404 L93,404 L96,428 C90,433 80,433 74,428 C74,418 77,411 79,404 Z", true), // pie
    ]

    /// Músculos de la vista front, en orden de dibujo. Todos se definen en la mitad izquierda y se reflejan.
    private static let frontMuscles: [(muscle: Muscle, path: String)] = [
        (.sternocleidomastoid, "M90,46 L93,46 C94,56 96,65 97,72 L96,78 L93,78 C93,68 92,57 90,46 Z"),
        (.sternohyoid, "M97.5,54 L100,54 L100,76 L98.5,76 Z"),
        (.upperTrapezius, "M88,51 C86,63 78,71 64,77 L96,79 C93,70 91,62 89,52 Z"),
        (.anteriorDeltoid, "M66,78 C61,78 55,79 50,81 C46,92 44,108 45,124 C52,116 57,106 60,97 C62,90 64,84 66,78 Z"),
        (.lateralDeltoid, "M50,81 C44,83 40,88 38,94 C36,103 38,115 45,124 C44,108 46,92 50,81 Z"),
        (.upperChest, "M67,80 L99,80 L99,93 C87,92 73,95 61,100 C63,92 65,86 67,80 Z"),
        (.lowerChest, "M61,100 C73,95 87,92 99,93 L99,107 C88,110 74,110 62,107 C61,105 60,103 61,100 Z"),
        (.pectoralAbdominal, "M62,107 C74,110 88,110 99,107 L99,116 C88,121 72,120 63,111 Z"),
        (.serratus, "M62,113 C65,116 70,119 75,120 L73,125 C69,124 65,121 63,119 Z"),
        (.serratus, "M63,121 C66,125 70,127 74,128 L72,133 C68,132 65,130 64,127 Z"),
        (.serratus, "M64,130 C67,133 70,136 73,136 L71,141 C68,140 66,138 65,136 Z"),
        (.obliques, "M86,122 L87,176 C88,186 90,193 92,200 C84,198 76,193 71,186 C71,176 70,165 68,151 C67,146 67,143 67,140 L72,142 L74,135 L75,128 L77,122 C80,122 83,122 86,122 Z"),
        (.rectusAbdominis, "M99,119 L99,136 L87,136 C86,130 86,126 87,120 C91,120 95,119 99,119 Z"),
        (.rectusAbdominis, "M99,138 L99,154 L86,155 C86,149 86,144 87,139 Z"),
        (.rectusAbdominis, "M99,156 L99,172 L87,173 C86,167 86,162 86,157 Z"),
        (.rectusAbdominis, "M99,175 L99,211 C95,211 92,206 90,200 C89,191 88,183 88,176 Z"),
        (.bicepsLong, "M46,129 C50,123 53,117 55,113 C52,130 50,148 49,163 C46,163 43,162 41,160 C41,149 43,138 46,129 Z"),
        (.bicepsShort, "M55,113 C56,111 56.5,110 57,110 C59,112 61,115 62,118 C61,134 59,148 55,161 C53,162 51,163 49,163 C50,148 52,130 55,113 Z"),
        (.brachialis, "M38,113 C40,121 43,126 46,130 C43,140 41,151 41,160 L32,162 C32,147 34,128 38,113 Z"),
        (.brachioradialis, "M33,164 C38,164 42,166 44,168 C40,182 35,203 30,225 L26,225 C24,210 24,191 27,178 C29,171 31,166 33,164 Z"),
        (.flexorCarpiRadialis, "M44.5,169 L50,167 C47,185 40,206 33.5,225 L30.5,225 C35,203 40,182 44.5,169 Z"),
        (.flexorCarpiUlnaris, "M50,167 C52,166.5 54,166.5 55,167 C55,184 46,206 37,225 L33.5,225 C40,206 47,185 50,167 Z"),
        (.pronatorTeres, "M45,169 C49,168 52,168 55,168 C52,176 46,184 40,190 C41,184 43,176 45,169 Z"),
        (.tensorFasciaeLatae, "M70,188 C66,197 62.5,210 61.5,222 C61,230 61.5,236 63,242 C66,228 69,210 71.5,192 Z"),
        (.vastusLateralis, "M63,242 C65,238 67,232 68.5,226 C68.5,234 68.5,240 68.5,248 C68.5,268 72,292 75.5,310 C76.5,316 78,322 79,327 C77,330 74,331 71.5,329 C65.5,306 61,276 61,258 C61,252 62,247 63,242 Z"),
        (.rectusFemoris, "M72,206 C74,210 75.5,215 76.5,221 C80,240 84,256 85,270 C86,288 84,306 80.5,322 C78,320 76.5,316 75.5,310 C72,292 68.5,268 68.5,248 C68.5,232 70,218 72,206 Z"),
        (.gracilis, "M99,242 C99,262 98.5,282 97.5,300 L96,300 C95.5,290 95,282 94.5,276 C96.5,265 98,254 99,242 Z"),
        (.adductorLongus, "M90,213 C93.5,217 96.5,220 99,223 L99,240 C97.5,254 95.5,266 93.5,276 C91.5,264 89,252 87.5,240 C88,231 89,222 90,213 Z"),
        (.pectineus, "M75.5,197 C80,203 85,208 90,213 C89,222 88,231 87.5,240 C85.5,234 83.5,226 82,220 C79.5,212 77.5,204 75.5,197 Z"),
        (.sartorius, "M70.5,189 C72,190 73.5,191 74.5,193 C79,214 86,244 92,272 C95,288 97,306 97,330 L94,333 C94,312 92,294 89,278 C83,250 76,222 70.5,193 Z"),
        (.vastusMedialis, "M86,280 C89,286 92,296 93.5,308 C94.5,318 93.5,326 90.5,331 C87,333 83,331 81,326 C83,316 85,302 86,280 Z"),
        (.tibialisAnterior, "M75,339 C79,339 82,341 85,344 C85,362 85,384 87,402 L84.5,402 C81,386 78,368 76,352 C75.5,347 75.2,343 75,339 Z"),
        (.extensorDigitorumLongus, "M72,338 C73,338 74,338.5 75,339 C75.5,356 78.5,380 82.5,404 L80.5,404 C77,384 74,362 72.6,348 C72.3,344 72.1,341 72,338 Z"),
        (.peroneusLongus, "M70,336 C67.5,348 67,358 68,366 L72.3,366 C71.8,355 71.2,345 70,336 Z"),
        (.soleus, "M68,368 L72.5,368 C73.8,380 76.5,392 80,404 L78,404 C73,392 69.5,380 68,368 Z"),
        (.gastrocnemius, "M89,338 C95,341 100,350 100,362 C100,372 97,380 93,386 C90,374 88,360 88,348 C88,344 88,341 89,338 Z"),
        (.peroneusLongus, "M70,336 C67.5,348 67,360 68.5,372 C70,382 73,393 77,404 L79,404 C76,392 73.5,380 72.5,368 C71.5,356 71.5,346 70,336 Z"),
        (.soleus, "M93,388 C96,381 98,374 98,368 C99,382 97,395 94,404 L91,404 C91,398 92,393 93,388 Z"),
    ]

    /// Músculos de la vista back, en orden de dibujo. Todos se definen en la mitad izquierda y se reflejan.
    private static let backMuscles: [(muscle: Muscle, path: String)] = [
        (.splenius, "M90,44 L100,44 L100,54 L93,57 C92,52 91,48 90,44 Z"),
        (.upperTrapezius, "M100,54 L93,57 C90,64 82,71 64,77 C72,83 80,86 88,88 C92,86 96,84 100,84 Z"),
        (.middleTrapezius, "M100,86 C96,86 92,88 88,89 C82,88 76,86 67,82 C75,90 81,99 86,110 C91,111 96,112 100,113 Z"),
        (.lowerTrapezius, "M86,110 C91,111 96,112 100,113 L100,164 C95,144 90,124 86,110 Z"),
        (.lateralDeltoid, "M50,81 C44,83 40,88 38,94 C36,103 38,115 45,124 C44,108 46,92 50,81 Z"),
        (.posteriorDeltoid, "M66,78 C61,78 55,79 50,81 C46,92 44,108 45,124 C52,116 57,106 60,97 C62,90 64,84 66,78 Z"),
        (.infraspinatus, "M68,85 C75,86 82,90 85,97 C87,103 86,108 83,111 C76,111 69,107 62,103 C63,96 65,90 68,85 Z"),
        (.teresMinor, "M62,104 C69,108 76,112 83,112 C84,113 83.5,115 82.5,116 C76,116 69,113 62,109 Z"),
        (.teresMajor, "M62,110 C69,114 76,117 82.5,117.5 C78,121 71,125 63,126 C61,120 61,115 62,110 Z"),
        (.latissimus, "M63,126 C71,126 78,121 83,116 C89,120 94,131 99,148 L99,161 C92,170 82,178 73,185 C70,173 69,160 68,150 C66,141 64,133 63,126 Z"),
        (.rhomboids, "M85.5,98 C86.5,103 86.5,107 86,110 C88,116 89.8,122 91,128 C88.5,127 86,125.5 84,124 C83.2,121.5 82.8,119.5 82.5,117.5 C83.5,115.5 84,113 83,111 C84.5,107 85.5,103 85.5,98 Z"),
        (.erectorSpinae, "M99,151 L99,193 C95,195 91,195 87,193 C85,181 85,170 87,160 C91,157 95,155 99,151 Z"),
        (.obliques, "M69,165 C70,173 71,181 72,188 L86,192 C85,188 84,185 82,180 C79,182 76,184 73,186 C71,179 70,171 69,165 Z"),
        (.tricepsLateral, "M38,113 C40,121 43,126 46,130 C47,141 46,151 44,156 C39,154 35,150 33,143 C33,132 35,122 38,113 Z"),
        (.tricepsLong, "M46,130 C50,123 54,115 57,110 C59,112 61,115 62,118 C62,132 59,145 55,156 C51,158 47,158 45,156 C47,149 48,139 46,130 Z"),
        (.tricepsMedial, "M33,145 C36,151 40,155 45,158 C49,160 53,160 55,158 L54,163 C47,164 39,164 32,162 C32,156 32,151 33,145 Z"),
        (.brachioradialis, "M33,164 C35,164 37,164.5 38.5,165 C35,182 31,203 28,225 L26,225 C24,210 24,191 27,178 C29,171 31,166 33,164 Z"),
        (.extensorCarpiRadialis, "M38.5,165 C40.5,166 42.5,167 44,168 C40,182 35,203 30,225 L28,225 C31,203 35,182 38.5,165 Z"),
        (.extensorDigitorum, "M44.5,169 L50,167 C47,185 40,206 33.5,225 L30.5,225 C35,203 40,182 44.5,169 Z"),
        (.extensorCarpiUlnaris, "M50,167 C52,166.5 54,166.5 55,167 C55,184 46,206 37,225 L33.5,225 C40,206 47,185 50,167 Z"),
        (.gluteusMedius, "M72,188 C80,188 88,190 95,195 C87,198 77,201 66,205 C66,198 68,192 72,188 Z"),
        (.gluteusMaximus, "M95,195 L99,196 L99,228 C92,238 80,238 71,228 C66,221 64,213 65,206 C76,203 86,199 95,195 Z"),
        (.iliotibialBand, "M61.5,236 C60,262 62,296 70,328 L72.5,328 C67,300 64.5,268 65,240 Z"),
        (.adductorMagnus, "M93.5,244 C95.5,242 97.5,240 99,238 C99,252 98,266 96.5,280 C95.5,272 94.5,256 93.5,244 Z"),
        (.gracilis, "M99,252 C99,276 98,300 96,322 C95.5,328 95,332 94.5,335 L92.5,335 C94,318 96,296 97,276 C97.5,266 98.3,258 99,252 Z"),
        (.vastusLateralis, "M65,240 C70,241 75,242 80,244 C77,256 72,270 66.5,288 C64.5,272 64.5,256 65,240 Z"),
        (.bicepsFemoris, "M80,244 C82,245 84,246 85.5,247 C84.5,262 82,282 79.5,300 C78.5,312 77.5,322 76,331 C74.5,332 73,331 72,329 C69,316 67.5,302 66.5,288 C72,270 77,256 80,244 Z"),
        (.semimembranosus, "M93.5,262 C95.5,278 95.5,300 93.5,318 C92.5,326 91.5,331 90.5,334 L88.5,334 C89.5,320 91,300 92,282 C92.5,275 93,268 93.5,262 Z"),
        (.semitendinosus, "M85.5,247 C88,247 91,246 93,245 C93,268 91,292 89,312 C88.5,320 88,327 87.5,334 C86,335 84.5,334 84,332 C83,318 82.5,300 83.5,284 C84.5,270 85.5,258 85.5,247 Z"),
        (.soleus, "M73,368 C76,382 82,390 88,390 C93,390 97,384 98,376 C97,390 95,398 93,404 L82,404 C78,394 75,382 73,368 Z"),
        (.gastrocnemius, "M75,340 C79,335 84,334 87,337 L87,384 C82,385 78,380 75,370 C72,360 72,348 75,340 Z"),
        (.gastrocnemius, "M88,337 C92,334 96,336 98,342 C100,354 99,368 96,380 C93,387 90,388 88,386 Z"),
    ]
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
