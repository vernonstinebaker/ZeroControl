import XCTest
@testable import ZeroControlMac

final class GatewayDiscoveryModelTests: XCTestCase {
    func testMakeGateway() {
        let gw = GatewayDiscoveryModel.makeGateway(id: "test", name: "Test", host: "test.local", port: 42617)
        XCTAssertEqual(gw.id, "test")
        XCTAssertEqual(gw.name, "Test")
        XCTAssertEqual(gw.url, "http://test.local:42617")
    }

    func testValidatedURL() {
        XCTAssertNotNil(GatewayDiscoveryModel.validatedURL("http://zeroclaw.local:42617"))
        XCTAssertNotNil(GatewayDiscoveryModel.validatedURL("https://192.168.1.10:42617"))
        XCTAssertNil(GatewayDiscoveryModel.validatedURL(""))
        XCTAssertNil(GatewayDiscoveryModel.validatedURL("not a url"))
        XCTAssertNil(GatewayDiscoveryModel.validatedURL("ftp://bad"))
    }

    func testDiscoveredGatewayEquality() {
        let a = GatewayDiscoveryModel.makeGateway(id: "gw1", name: "gw1", host: "gw1.local", port: 42617)
        let b = GatewayDiscoveryModel.makeGateway(id: "gw1", name: "gw1", host: "gw1.local", port: 42617)
        let c = GatewayDiscoveryModel.makeGateway(id: "gw2", name: "gw2", host: "gw2.local", port: 42617)
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, c)
    }
}
