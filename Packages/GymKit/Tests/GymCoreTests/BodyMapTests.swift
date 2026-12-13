import XCTest
@testable import GymCore

final class BodyMapTests: XCTestCase {
    func testEveryShapeParses() {
        for shape in BodyMap.shapes {
            XCTAssertNoThrow(try PathCommand.parse(shape.path), shape.path)
        }
    }

    func testShapesStayInsideCanvas() throws {
        for shape in BodyMap.shapes {
            for command in try PathCommand.parse(shape.path) {
                for point in command.points {
                    XCTAssertTrue((0...BodyMap.size.width).contains(point.x), shape.path)
                    XCTAssertTrue((0...BodyMap.size.height).contains(point.y), shape.path)
                }
            }
        }
    }

    func testMirroredShapesAreDrawnOnTheLeftHalf() throws {
        for shape in BodyMap.shapes where shape.mirrored {
            for command in try PathCommand.parse(shape.path) {
                for point in command.points {
                    XCTAssertLessThanOrEqual(point.x, BodyMap.size.width / 2, shape.path)
                }
            }
        }
    }

    func testEveryLocalizedMuscleHasARegion() {
        let expected = Set(MuscleGroup.allCases).subtracting([.fullBody, .cardio])
        XCTAssertEqual(BodyMap.drawableMuscles, expected)
    }

    func testRegionsDrawSilhouetteFirstAndMirror() {
        let front = BodyMap.regions(for: .front)
        let firstMuscle = try? XCTUnwrap(front.firstIndex { $0.muscle != nil })
        XCTAssertTrue(front[..<(firstMuscle ?? 0)].allSatisfy { $0.muscle == nil })
        XCTAssertTrue(front[(firstMuscle ?? 0)...].allSatisfy { $0.muscle != nil })
        XCTAssertEqual(front.filter { $0.muscle == .upperChest }.count, 2)
        XCTAssertTrue(BodyMap.regions(for: .back).contains { $0.group == .hamstrings })
        XCTAssertFalse(front.contains { $0.group == .hamstrings })
    }

    func testEveryAnatomicalMuscleIsDrawn() {
        let drawn = Set(BodyMap.shapes.compactMap(\.muscle))
        XCTAssertEqual(drawn, Set(BodyMap.Muscle.allCases))
    }

    func testMusclesAreSplitFinerThanGroups() {
        func muscles(of group: MuscleGroup) -> Set<BodyMap.Muscle> {
            Set(BodyMap.Muscle.allCases.filter { $0.group == group })
        }
        XCTAssertEqual(muscles(of: .shoulders), [.anteriorDeltoid, .lateralDeltoid, .posteriorDeltoid])
        // Bíceps con sus dos cabezas y tríceps con sus tres: el braquial se dibuja, pero en gris.
        XCTAssertEqual(muscles(of: .biceps), [.bicepsLong, .bicepsShort])
        XCTAssertEqual(muscles(of: .triceps), [.tricepsLong, .tricepsLateral, .tricepsMedial])
        XCTAssertNil(BodyMap.Muscle.brachialis.group)
        XCTAssertEqual(muscles(of: .chest), [.upperChest, .lowerChest, .pectoralAbdominal])
        XCTAssertEqual(muscles(of: .trapezius), [.upperTrapezius, .middleTrapezius, .lowerTrapezius])
        XCTAssertTrue(muscles(of: .back).isSuperset(of: [.rhomboids, .teresMinor, .teresMajor]))
        XCTAssertTrue(muscles(of: .quadriceps).isSuperset(of: [.rectusFemoris, .vastusLateralis, .vastusMedialis]))
        XCTAssertTrue(muscles(of: .back).contains(.latissimus))
        XCTAssertNil(BodyMap.Muscle.tibialisAnterior.group)
        XCTAssertNil(BodyMap.Muscle.sternocleidomastoid.group)
        XCTAssertNil(BodyMap.Muscle.peroneusLongus.group)
    }

    func testDisplayNamesAreUnique() {
        let names = BodyMap.Muscle.allCases.map(\.displayName)
        XCTAssertEqual(Set(names).count, names.count)
    }

    func testParserRejectsUnknownCommands() {
        XCTAssertThrowsError(try PathCommand.parse("M0,0 A1,1 0 0 1 2,2"))
        XCTAssertThrowsError(try PathCommand.parse("M0"))
        XCTAssertEqual(try PathCommand.parse("M1,2 L3,4 Z"), [.move(x: 1, y: 2), .line(x: 3, y: 4), .close])
    }

    func testMirror() {
        XCTAssertEqual(PathCommand.line(x: 30, y: 5).mirrored(width: 200), .line(x: 170, y: 5))
    }
}
