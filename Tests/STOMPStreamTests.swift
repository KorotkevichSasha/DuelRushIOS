import XCTest
@testable import DuelRushCore

final class STOMPStreamTests: XCTestCase {
    func testEveryByteFragmentPreservesUnicodeAndMultipleFrames() throws {
        let first = STOMPFrame(command: "MESSAGE", body: #"{"username":"Саша😀"}"#)
        let second = STOMPFrame(command: "CONNECTED", headers: ["version": "1.2"])
        let transport = Data(("\n" + first.encoded + "\r\n" + second.encoded).utf8)
        var decoder = STOMPStreamDecoder(), frames: [STOMPFrame] = []
        for byte in transport { frames += try decoder.append(Data([byte])) }
        XCTAssertEqual(frames.count, 2); XCTAssertEqual(frames[0].body, first.body)
        XCTAssertEqual(frames[0].headers["content-length"], String(first.body.utf8.count))
        XCTAssertEqual(frames[1].command, "CONNECTED")
    }
    func testContentLengthPreservesEmbeddedNullAndWhitespace() throws {
        var decoder = STOMPStreamDecoder()
        let body = "line\r\n\r\n\0tail\n\n"
        let frames = try decoder.append(Data(STOMPFrame(command: "MESSAGE", body: body).encoded.utf8))
        XCTAssertEqual(frames.first?.body, body)
    }
    func testCRLFAndFrameWithoutLength() throws {
        var decoder = STOMPStreamDecoder()
        let frames = try decoder.append(Data("\nMESSAGE\r\ndestination:/queue/test\r\n\r\nhello\0\n".utf8))
        XCTAssertEqual(frames.first?.body, "hello"); XCTAssertEqual(frames.first?.headers["destination"], "/queue/test")
    }
    func testInvalidLengthTerminatorAndBoundedBuffer() {
        var negative = STOMPStreamDecoder(), invalidTerminator = STOMPStreamDecoder(), bounded = STOMPStreamDecoder(maximumBytes: 5)
        XCTAssertThrowsError(try negative.append(Data("MESSAGE\ncontent-length:-1\n\nx\0".utf8)))
        XCTAssertThrowsError(try invalidTerminator.append(Data("MESSAGE\ncontent-length:1\n\nxx\0".utf8)))
        XCTAssertThrowsError(try bounded.append(Data("123456".utf8)))
        XCTAssertNil(STOMPFrame.parse("MESSAGE\nbad:unknown\\xescape\n\n{}\0"))
    }
}
