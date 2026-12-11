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
        XCTAssertEqual(front.filter { $0.muscle == .chest }.count, 2)
        XCTAssertTrue(BodyMap.regions(for: .back).contains { $0.muscle == .hamstrings })
        XCTAssertFalse(front.contains { $0.muscle == .hamstrings })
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
