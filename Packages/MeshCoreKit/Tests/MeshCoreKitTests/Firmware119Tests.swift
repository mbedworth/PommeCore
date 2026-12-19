import XCTest
@testable import MeshCoreKit

final class Firmware119Tests: XCTestCase {

    @MainActor
    private func session() -> RemoteDeviceSession {
        let s = RemoteDeviceSession(contact: Contact(publicKey: Data((0..<32).map { _ in UInt8.random(in: 0...255) }),
                                                     name: "test"))
        s.settings = [:]
        return s
    }

    @MainActor
    private func run(_ command: String, _ reply: String, on s: RemoteDeviceSession) {
        s.commandSent(command)
        s.responseReceived(reply)
    }

    @MainActor
    func testToggleStateReadsWholeWords() {
        XCTAssertEqual(RemoteDeviceSession.toggleState(from: "off, continuous"), false)
        XCTAssertEqual(RemoteDeviceSession.toggleState(from: "off, periodic (60s)"), false)
        XCTAssertEqual(RemoteDeviceSession.toggleState(from: "on, active, no fix, continuous"), true)
        XCTAssertEqual(RemoteDeviceSession.toggleState(from: "on - Immediate effect"), true)
        XCTAssertEqual(RemoteDeviceSession.toggleState(from: "1"), true)
        XCTAssertNil(RemoteDeviceSession.toggleState(from: "Unknown command"))
    }

    @MainActor
    func testRefusedChangeKeepsOldValue() {
        let s = session()
        s.settings["guest.password"] = "Old"
        run("set guest.password Admin1", "Error, must differ from admin and ro passwords", on: s)
        XCTAssertEqual(s.settings["guest.password"], "Old")
        XCTAssertEqual(s.lastRefusal, "Error, must differ from admin and ro passwords")
    }

    @MainActor
    func testRefusedAdminPasswordIsReported() {
        let s = session()
        run("password guest1", "Error, must differ from guest and ro passwords", on: s)
        XCTAssertNotNil(s.lastRefusal)
    }

    @MainActor
    func testRefusedToggleAndScopeKeepOldValue() {
        let s = session()
        run("powersaving on", "Board not supported", on: s)
        run("region default nowhere", "Err - unknown region", on: s)
        XCTAssertNil(s.settings["powersaving"])
        XCTAssertNil(s.settings["region default"])
    }

    @MainActor
    func testAcceptedValuesKeepCaseAndSpaces() {
        let s = session()
        run("set guest.password AbC", "OK", on: s)
        run("set name Hilltop Relay", "OK", on: s)
        XCTAssertEqual(s.settings["guest.password"], "AbC")
        XCTAssertEqual(s.settings["name"], "Hilltop Relay")
        XCTAssertNil(s.lastRefusal)
    }

    func testMeshPocketGetsItsOwnBoard() {
        let boards = ["heltec_meshpocket_v2", "Mesh_pocket"]
        XCTAssertEqual(FirmwareBoardMatch.suggestedBoard(manufacturer: "Heltec MeshPocket", boards: boards), "Mesh_pocket")
        XCTAssertEqual(FirmwareBoardMatch.suggestedBoard(manufacturer: "Heltec MeshPocket V2", boards: boards), "heltec_meshpocket_v2")
        XCTAssertNil(FirmwareBoardMatch.suggestedBoard(manufacturer: "Heltec MeshPocket", boards: ["heltec_meshpocket_v2"]))
        XCTAssertNil(FirmwareBoardMatch.suggestedBoard(manufacturer: "", boards: boards))
    }
}
