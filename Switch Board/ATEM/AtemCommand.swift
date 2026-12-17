import Foundation

/// One command block inside an ATEM packet: a four-character name and its payload.
/// Integers are big-endian throughout the protocol.
nonisolated struct AtemCommand: Equatable, Sendable {
    let name: String
    let payload: [UInt8]

    init(_ name: String, _ payload: [UInt8] = []) {
        self.name = name
        self.payload = payload
    }

    /// Builds a payload of a fixed size, zero-filled, with the given fields written into it.
    init(_ name: String, size: Int, _ fill: (inout PayloadWriter) -> Void) {
        var writer = PayloadWriter(size: size)
        fill(&writer)
        self.init(name, writer.bytes)
    }

    /// The block as it goes on the wire: length, two unused bytes, name, payload.
    var encoded: [UInt8] {
        let length = payload.count + 8
        return [UInt8(length >> 8), UInt8(length & 0xff), 0, 0] + Array(name.utf8.prefix(4)) + payload
    }

    /// Splits a packet body into its command blocks. Stops at the first malformed block.
    static func decode(_ body: [UInt8]) -> [AtemCommand] {
        var commands: [AtemCommand] = []
        var offset = 0
        while offset + 8 <= body.count {
            let length = Int(body[offset]) << 8 | Int(body[offset + 1])
            guard length >= 8, offset + length <= body.count else { break }
            let name = String(decoding: body[(offset + 4)..<(offset + 8)], as: UTF8.self)
            commands.append(AtemCommand(name, Array(body[(offset + 8)..<(offset + length)])))
            offset += length
        }
        return commands
    }
}

nonisolated struct PayloadWriter {
    private(set) var bytes: [UInt8]

    init(size: Int) { bytes = Array(repeating: 0, count: size) }

    mutating func u8(_ value: Int, at offset: Int) { bytes[offset] = UInt8(truncatingIfNeeded: value) }
    mutating func flag(_ value: Bool, at offset: Int) { bytes[offset] = value ? 1 : 0 }
    mutating func u16(_ value: Int, at offset: Int) { write(value, count: 2, at: offset) }
    mutating func i32(_ value: Int, at offset: Int) { write(value, count: 4, at: offset) }
    mutating func i64(_ value: Int64, at offset: Int) { write(Int(value), count: 8, at: offset) }
    mutating func text(_ value: String, at offset: Int) {
        for (index, byte) in value.utf8.enumerated() { bytes[offset + index] = byte }
    }

    private mutating func write(_ value: Int, count: Int, at offset: Int) {
        for index in 0..<count {
            bytes[offset + index] = UInt8(truncatingIfNeeded: value >> (8 * (count - 1 - index)))
        }
    }
}

/// Bounds-checked reads: a payload that is shorter than expected (older or newer firmware) reads as zero.
nonisolated struct PayloadReader {
    let bytes: [UInt8]

    init(_ bytes: [UInt8]) { self.bytes = bytes }

    var count: Int { bytes.count }
    func u8(_ offset: Int) -> Int { offset < bytes.count ? Int(bytes[offset]) : 0 }
    func flag(_ offset: Int) -> Bool { u8(offset) != 0 }
    func u16(_ offset: Int) -> Int { u8(offset) << 8 | u8(offset + 1) }
    func i16(_ offset: Int) -> Int { Int(Int16(truncatingIfNeeded: u16(offset))) }
    func i8(_ offset: Int) -> Int { Int(Int8(truncatingIfNeeded: u8(offset))) }
    func u32(_ offset: Int) -> Int { u16(offset) << 16 | u16(offset + 2) }
    func i32(_ offset: Int) -> Int { Int(Int32(truncatingIfNeeded: u32(offset))) }
    func i64(_ offset: Int) -> Int64 { Int64(truncatingIfNeeded: u32(offset) << 32 | u32(offset + 4)) }

    /// A fixed-length, null-terminated string. The ATEM leaves old memory after the null.
    func string(_ offset: Int, length: Int) -> String {
        guard offset < bytes.count else { return "" }
        let slice = bytes[offset..<min(offset + length, bytes.count)]
        return String(decoding: slice.prefix { $0 != 0 }, as: UTF8.self)
    }
}
