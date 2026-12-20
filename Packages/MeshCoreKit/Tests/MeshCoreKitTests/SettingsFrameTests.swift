import CryptoKit
import XCTest
@testable import MeshCoreKit

final class SettingsFrameTests: XCTestCase {
    func testFloodScopeCarriesNameAndDerivedKey() {
        let frame = MeshCoreProtocol.buildSetDefaultFloodScope(name: "#socal")!
        XCTAssertEqual(frame.count, 48)
        XCTAssertEqual(String(decoding: frame[1..<6], as: UTF8.self), "socal")
        XCTAssertEqual(Array(frame[32..<48]), Array(SHA256.hash(data: Data("#socal".utf8)).prefix(16)))
    }

    func testFloodScopeClearAndRefusals() {
        XCTAssertEqual(MeshCoreProtocol.buildSetDefaultFloodScope(name: "")?.count, 1)
        XCTAssertNil(MeshCoreProtocol.buildSetDefaultFloodScope(name: "$private"))
        XCTAssertNil(MeshCoreProtocol.buildSetDefaultFloodScope(name: String(repeating: "a", count: 31)))
    }

    func testContactLinkIsSentAsBytes() {
        XCTAssertEqual(MeshCoreProtocol.buildImportContact(url: "meshcore://11a0FF").map([UInt8].init), [0x12, 0x11, 0xA0, 0xFF])
        XCTAssertNil(MeshCoreProtocol.buildImportContact(url: "meshcore://abc"))
    }

    func testAdvertPublicKeyIsFoundAfterThePath() {
        let key = Data(repeating: 5, count: 32)
        XCTAssertEqual(MeshCoreProtocol.advertPublicKey(Data([0x11, 0x42, 1, 2, 3, 4]) + key), key)
    }
}
