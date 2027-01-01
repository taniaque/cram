import Foundation

public enum LinkedInExport {
    public enum Problem: Error, Equatable, LocalizedError {
        case notText, noHeader, empty, cutOff

        public var errorDescription: String? {
            switch self {
            case .notText, .noHeader: "This file is not a LinkedIn connections file."
            case .empty: "This file has no people in it."
            case .cutOff: "This file is cut off at the end. Download it from LinkedIn again."
            }
        }
    }

    public static func read(_ data: Data) throws -> [ImportCandidate] {
        let text = try decode(data)
        let rows: [[String]]
        do {
            rows = try CSV.parse(text)
        } catch is CSV.Error {
            throw Problem.cutOff
        }
        let requiredHeaders = ["firstname", "lastname"]

        for (rowIndex, row) in rows.enumerated() {
            var columns: [String: Int] = [:]
            for (index, value) in row.enumerated() {
                let key = collapsed(value).lowercased().filter { !$0.isWhitespace }
                if columns[key] == nil { columns[key] = index }
            }
            guard requiredHeaders.allSatisfy({ columns[$0] != nil }) else { continue }

            var candidates: [ImportCandidate] = []
            for dataRow in rows.dropFirst(rowIndex + 1) {
                func value(_ header: String) -> String {
                    guard let index = columns[header], dataRow.indices.contains(index) else { return "" }
                    return collapsed(dataRow[index])
                }

                let name = [value("firstname"), value("lastname")]
                    .filter { !$0.isEmpty }
                    .joined(separator: " ")
                guard !name.isEmpty else { continue }

                candidates.append(ImportCandidate(
                    name: name,
                    role: value("position"),
                    organisation: value("company"),
                    emails: [value("emailaddress")].filter { !$0.isEmpty },
                    phones: [],
                    linkedIn: value("url")
                ))
            }
            guard !candidates.isEmpty else { throw Problem.empty }
            return candidates
        }
        throw Problem.noHeader
    }

    private static func decode(_ data: Data) throws -> String {
        let bytes = [UInt8](data)
        if bytes.starts(with: [0xFF, 0xFE]) { return try utf16(bytes, bigEndian: false) }
        if bytes.starts(with: [0xFE, 0xFF]) { return try utf16(bytes, bigEndian: true) }
        if let text = String(data: data, encoding: .utf8) { return text }
        if let text = String(data: data, encoding: .windowsCP1252) { return text }
        throw Problem.notText
    }

    /// UTF-16 behind its two-byte byte order mark.
    private static func utf16(_ bytes: [UInt8], bigEndian: Bool) throws -> String {
        guard bytes.count.isMultiple(of: 2) else { throw Problem.notText }
        var codeUnits: [UInt16] = []
        codeUnits.reserveCapacity((bytes.count - 2) / 2)
        var index = 2
        while index < bytes.count {
            let first = UInt16(bytes[index]), second = UInt16(bytes[index + 1])
            codeUnits.append(bigEndian ? (first << 8) | second : first | (second << 8))
            index += 2
        }
        return String(decoding: codeUnits, as: UTF16.self)
    }

    private static func collapsed(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
