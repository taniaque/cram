import Foundation

public struct ImportCandidate: Hashable, Sendable {
    public var name: String
    public var role: String
    public var organisation: String
    public var emails: [String]
    public var phones: [String]
    public var linkedIn: String

    public init(
        name: String, role: String = "", organisation: String = "",
        emails: [String] = [], phones: [String] = [], linkedIn: String = ""
    ) {
        self.name = name
        self.role = role
        self.organisation = organisation
        self.emails = emails
        self.phones = phones
        self.linkedIn = linkedIn
    }
}

public enum LinkedInExport {
    public enum Problem: Error, Equatable { case notText, noHeader, empty }

    public static func read(_ data: Data) throws -> [ImportCandidate] {
        let text = try decode(data)
        let rows = CSV.parse(text)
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
        if bytes.starts(with: [0xFF, 0xFE]) {
            guard bytes.count.isMultiple(of: 2) else { throw Problem.notText }
            var codeUnits: [UInt16] = []
            codeUnits.reserveCapacity((bytes.count - 2) / 2)
            var index = 2
            while index < bytes.count {
                codeUnits.append(UInt16(bytes[index]) | (UInt16(bytes[index + 1]) << 8))
                index += 2
            }
            return String(decoding: codeUnits, as: UTF16.self)
        }
        if bytes.starts(with: [0xFE, 0xFF]) {
            guard bytes.count.isMultiple(of: 2) else { throw Problem.notText }
            var codeUnits: [UInt16] = []
            codeUnits.reserveCapacity((bytes.count - 2) / 2)
            var index = 2
            while index < bytes.count {
                codeUnits.append((UInt16(bytes[index]) << 8) | UInt16(bytes[index + 1]))
                index += 2
            }
            return String(decoding: codeUnits, as: UTF16.self)
        }
        if let text = String(data: data, encoding: .utf8) { return text }
        if let text = String(data: data, encoding: .windowsCP1252) { return text }
        throw Problem.notText
    }

    private static func collapsed(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
