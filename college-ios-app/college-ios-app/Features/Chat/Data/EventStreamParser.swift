//
//  EventStreamParser.swift
//  college-ios-app
//

import Foundation

nonisolated struct EventFrame: Equatable, Sendable {
    let name: String
    let data: String
}

nonisolated struct EventStreamParser: Sendable {
    private var line: [UInt8] = []
    private var name = ""
    private var data: [String] = []

    mutating func feed(_ byte: UInt8) -> EventFrame? {
        guard byte == 0x0A else {
            line.append(byte)
            return nil
        }
        if line.last == 0x0D { line.removeLast() }
        defer { line.removeAll(keepingCapacity: true) }
        return consume(String(decoding: line, as: UTF8.self))
    }

    private mutating func consume(_ text: String) -> EventFrame? {
        guard !text.isEmpty else {
            defer {
                name = ""
                data = []
            }
            guard !data.isEmpty else { return nil }
            return EventFrame(name: name.isEmpty ? "message" : name, data: data.joined(separator: "\n"))
        }
        guard !text.hasPrefix(":") else { return nil }

        let parts = text.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        var value = parts.count > 1 ? String(parts[1]) : ""
        if value.hasPrefix(" ") { value.removeFirst() }

        switch parts[0] {
        case "event": name = value
        case "data": data.append(value)
        default: break
        }
        return nil
    }
}
