import CryptoKit
import XCTest
@testable import PokeTracker

final class SyncChannelTests: XCTestCase {
    func testPairCodeAndConfirmation() throws {
        let a = SyncHandshake(), b = SyncHandshake()
        let first = Curve25519.Signing.PrivateKey().publicKey.rawRepresentation
        let second = Curve25519.Signing.PrivateKey().publicKey.rawRepresentation
        let left = try a.pair(role: .initiator, peer: b.publicKey, commit: a.commitment,
                              initiatorIdentity: first, responderIdentity: second)
        let right = try b.pair(role: .responder, peer: a.publicKey, commit: a.commitment,
                               initiatorIdentity: first, responderIdentity: second)
        XCTAssertEqual(left.code.count, 6)
        XCTAssertEqual(left.code, right.code)
        let message = Data(#"{"type":"pair-confirm","accept":true}"#.utf8)
        let frame = try left.channel.frame(message)
        XCTAssertEqual(try SyncFrame.length(frame.prefix(4)), message.count + 16)
        XCTAssertEqual(try right.channel.open(frame.dropFirst(4)), message)
        XCTAssertThrowsError(try b.pair(role: .responder, peer: a.publicKey, commit: b.commitment,
                                        initiatorIdentity: first, responderIdentity: second))
    }

    func testSessionDirectionsAndCounters() throws {
        let a = SyncHandshake(), b = SyncHandshake()
        let first = Data(repeating: 1, count: 16), second = Data(repeating: 2, count: 16)
        let left = try a.session(role: .initiator, peer: b.publicKey, initiatorNonce: first, responderNonce: second)
        let right = try b.session(role: .responder, peer: a.publicKey, initiatorNonce: first, responderNonce: second)
        let message = Data(#"{"type":"ping"}"#.utf8)
        let one = try left.frame(message), two = try left.frame(message)
        let reply = try right.frame(message)
        XCTAssertThrowsError(try a.session(role: .initiator, peer: b.publicKey, initiatorNonce: first, responderNonce: second))
        XCTAssertNotEqual(one, two)
        XCTAssertNotEqual(one, reply)
        XCTAssertEqual(try right.open(one.dropFirst(4)), message)
        XCTAssertEqual(try right.open(two.dropFirst(4)), message)
        XCTAssertEqual(try left.open(reply.dropFirst(4)), message)
        XCTAssertThrowsError(try right.open(one.dropFirst(4)))
    }

    func testLengthLimits() throws {
        XCTAssertThrowsError(try SyncFrame.length(Data([0, 0, 1])))
        XCTAssertThrowsError(try SyncFrame.length(Data([0, 0, 0, 0])))
        XCTAssertThrowsError(try SyncFrame.length(Data([1, 0, 0, 1])))
        XCTAssertEqual(try SyncFrame.length(Data([1, 0, 0, 0])), SyncFrame.maximum)
    }
}
