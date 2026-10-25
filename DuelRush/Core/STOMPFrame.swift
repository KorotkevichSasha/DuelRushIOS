import Foundation

public struct STOMPFrame: Equatable {
    public let command: String
    public let headers: [String: String]
    public let body: String

    public init(command: String, headers: [String: String] = [:], body: String = "") {
        self.command = command
        self.headers = headers
        self.body = body
    }

    private static func escape(_ value: String) -> String {
        value.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\r", with: "\\r")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: ":", with: "\\c")
    }

    private static func unescape(_ value: String) -> String? {
        var result = "", escaped = false
        for char in value {
            if escaped {
                switch char {
                case "n": result.append("\n")
                case "r": result.append("\r")
                case "c": result.append(":")
                case "\\": result.append("\\")
                default: return nil
                }
                escaped = false
            } else if char == "\\" { escaped = true }
            else { result.append(char) }
        }
        return escaped ? nil : result
    }

    public var encoded: String {
        let escapeHeaders = command != "CONNECT" && command != "CONNECTED"
        var effectiveHeaders = headers
        if !body.isEmpty { effectiveHeaders["content-length"] = String(body.utf8.count) }
        let lines = effectiveHeaders.sorted { $0.key < $1.key }.map {
            escapeHeaders ? "\(Self.escape($0.key)):\(Self.escape($0.value))" : "\($0.key):\($0.value)"
        }
        return ([command] + lines).joined(separator: "\n") + "\n\n" + body + "\0"
    }

    // Buffer at the WebSocket layer: messages may contain several frames or partial frames.
    public static func parse(_ raw: String) -> STOMPFrame? {
        let raw = String(raw.drop(while: { $0 == "\n" || $0 == "\r" }))
        let delimiters = [raw.range(of: "\r\n\r\n"), raw.range(of: "\n\n")].compactMap { $0 }
        guard let split = delimiters.min(by: { $0.lowerBound < $1.lowerBound }) else { return nil }
        let header = raw[..<split.lowerBound].replacingOccurrences(of: "\r\n", with: "\n")
        let lines = header.split(separator: "\n", omittingEmptySubsequences: false)
        guard let first = lines.first, !first.isEmpty else { return nil }
        let command = String(first)
        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { return nil }
            let key = String(line[..<colon])
            let value = String(line[line.index(after: colon)...])
            let escapeHeaders = command != "CONNECT" && command != "CONNECTED"
            guard let decodedKey = escapeHeaders ? unescape(key) : key,
                  let decodedValue = escapeHeaders ? unescape(value) : value else { return nil }
            if headers[decodedKey] == nil {
                headers[decodedKey] = decodedValue
            }
        }
        var body = String(raw[split.upperBound...])
        if body.hasSuffix("\0") { body.removeLast() }
        return STOMPFrame(command: command, headers: headers, body: body)
    }
}

public enum STOMPDecodingError: Error { case tooLarge, invalidFrame }

/// Buffer UTF-8 bytes, not fragments of decoded strings: a WebSocket message can split a scalar or STOMP frame.
public struct STOMPStreamDecoder {
    private var buffer = Data()
    public let maximumBytes: Int
    public init(maximumBytes: Int = 2_000_000) { self.maximumBytes = maximumBytes }

    public mutating func append(_ data: Data) throws -> [STOMPFrame] {
        guard data.count <= maximumBytes, buffer.count <= maximumBytes - data.count else {
            throw STOMPDecodingError.tooLarge
        }
        buffer.append(data)
        var frames: [STOMPFrame] = []
        while !buffer.isEmpty {
            // STOMP heartbeat bytes precede the next frame and do not belong to its body.
            while let first = buffer.first, first == 10 || first == 13 { buffer.removeFirst() }
            guard !buffer.isEmpty else { break }
            let crlf = buffer.range(of: Data([13, 10, 13, 10]))
            let lf = buffer.range(of: Data([10, 10]))
            guard let delimiter = [crlf, lf].compactMap({ $0 }).min(by: { $0.lowerBound < $1.lowerBound }) else { break }
            let bodyStart = delimiter.upperBound
            guard let header = String(data: buffer[..<bodyStart], encoding: .utf8),
                  let parsedHeader = STOMPFrame.parse(header) else { throw STOMPDecodingError.invalidFrame }
            let terminator: Data.Index
            if let lengthText = parsedHeader.headers["content-length"] {
                guard let length = Int(lengthText), length >= 0, length <= maximumBytes else {
                    throw STOMPDecodingError.invalidFrame
                }
                guard buffer.distance(from: bodyStart, to: buffer.endIndex) > length else { break }
                terminator = buffer.index(bodyStart, offsetBy: length)
                guard buffer[terminator] == 0 else { throw STOMPDecodingError.invalidFrame }
            } else {
                guard let index = buffer[bodyStart...].firstIndex(of: 0) else { break }
                terminator = index
            }
            let end = buffer.index(after: terminator)
            guard let raw = String(data: buffer[..<end], encoding: .utf8), let frame = STOMPFrame.parse(raw) else {
                throw STOMPDecodingError.invalidFrame
            }
            frames.append(frame)
            buffer.removeSubrange(..<end)
        }
        return frames
    }
}
