import Foundation
import Testing
@testable import AlliesCore

@Suite struct LinkedInExportTests {
    private let header = "First Name,Last Name,URL,Email Address,Company,Position,Connected On\n"

    @Test func readsNotesAndFindsHeaderInAnyOrder() throws {
        let csv = """
        Notes:
        "An exported paragraph, with a comma"
        EMAIL ADDRESS,Position,URL,First Name,Company,Last Name,Connected On
        amina@example.com,Investment   director,https://www.linkedin.com/in/amina,Amina,Baobab Growth,Okello,01 Jan 2026
        ,,,,,
        jonas@example.com,Engineer,https://www.linkedin.com/in/jonas,Jonas,Lindqvist Works,Lindqvist,02 Jan 2026
        """
        let candidates = try LinkedInExport.read(Data(csv.utf8))
        #expect(candidates == [
            ImportCandidate(
                name: "Amina Okello", role: "Investment director", organisation: "Baobab Growth",
                emails: ["amina@example.com"], linkedIn: "https://www.linkedin.com/in/amina"
            ),
            ImportCandidate(
                name: "Jonas Lindqvist", role: "Engineer", organisation: "Lindqvist Works",
                emails: ["jonas@example.com"], linkedIn: "https://www.linkedin.com/in/jonas"
            )
        ])
        #expect(candidates.allSatisfy { $0.phones.isEmpty })
    }

    @Test func requiredNamesCanBeTheOnlyColumns() throws {
        let csv = "Notes:\n\"paragraph\"\n\nlAsTnAmE,FIRST   NAME\nOkello,  Amina  \n,\n"
        #expect(try LinkedInExport.read(Data(csv.utf8)) == [ImportCandidate(name: "Amina Okello")])
    }

    @Test func acceptsUTF8WithAByteOrderMark() throws {
        var bytes = Array(header.utf8)
        bytes.insert(contentsOf: [0xEF, 0xBB, 0xBF], at: 0)
        bytes.append(contentsOf: "Amina,Okello,,,,,\n".utf8)
        #expect(try LinkedInExport.read(Data(bytes)) == [ImportCandidate(name: "Amina Okello")])
    }

    @Test func acceptsUTF16WithEitherByteOrderMark() throws {
        let csv = header + "Amina,Okello,https://example.com/a@b,amina@example.com,Baobab,Director, today \n"
        #expect(try LinkedInExport.read(utf16Data(csv, bigEndian: false)) == [
            ImportCandidate(
                name: "Amina Okello", role: "Director", organisation: "Baobab",
                emails: ["amina@example.com"], linkedIn: "https://example.com/a@b"
            )
        ])
        #expect(try LinkedInExport.read(utf16Data(csv, bigEndian: true)) == [
            ImportCandidate(
                name: "Amina Okello", role: "Director", organisation: "Baobab",
                emails: ["amina@example.com"], linkedIn: "https://example.com/a@b"
            )
        ])
    }

    @Test func fallsBackToWindows1252() throws {
        let csv = "Notes: caf\u{E9}\n\n" + header + "Élodie,Åberg,,,,Researcher\n"
        var bytes: [UInt8] = []
        for scalar in csv.unicodeScalars {
            if scalar == "É" {
                bytes.append(0xC9)
            } else if scalar == "é" {
                bytes.append(0xE9)
            } else if scalar == "Å" {
                bytes.append(0xC5)
            } else {
                bytes.append(contentsOf: String(scalar).utf8)
            }
        }
        let candidates = try LinkedInExport.read(Data(bytes))
        #expect(candidates.map(\.name) == ["Élodie Åberg"])
        #expect(candidates.map(\.role) == ["Researcher"])
    }

    @Test func reportsMissingHeadersEmptyExportsAndNonText() {
        #expect(throws: LinkedInExport.Problem.noHeader) {
            try LinkedInExport.read(Data("Notes:\nAmina,Okello\n".utf8))
        }
        #expect(throws: LinkedInExport.Problem.empty) {
            try LinkedInExport.read(Data((header + ",,,,,,\n").utf8))
        }
        #expect(throws: LinkedInExport.Problem.notText) {
            try LinkedInExport.read(Data([0x81, 0x8D, 0x8F, 0x90, 0x9D]))
        }
        #expect(throws: LinkedInExport.Problem.notText) {
            try LinkedInExport.read(Data([0xFF, 0xFE, 0x41]))
        }
    }

    @Test func fileProblemsHaveOnePlainSentence() {
        let cases: [(LinkedInExport.Problem, String)] = [
            (.notText, "This file is not a LinkedIn connections file."),
            (.noHeader, "This file is not a LinkedIn connections file."),
            (.empty, "This file has no people in it."),
            (.cutOff, "This file is cut off at the end. Download it from LinkedIn again.")
        ]
        for (problem, sentence) in cases {
            let error = problem as Error
            #expect(error.localizedDescription == sentence)
        }
    }

    @Test func aFileCutOffInsideQuotesIsReportedAndNothingIsRead() throws {
        let cutOff = """
        First Name,Last Name,URL,Email Address,Company,Position
        Amina,Okello,https://www.linkedin.com/in/amina,amina@example.com,Baobab,Director
        Jonas,"Lindqvist
        """
        #expect(throws: LinkedInExport.Problem.cutOff) {
            try LinkedInExport.read(Data(cutOff.utf8))
        }
        // A file without a line break at its end stays valid.
        let withoutBreak = "First Name,Last Name,URL,Email Address,Company,Position\nAmina,Okello,,,,Director"
        #expect(try LinkedInExport.read(Data(withoutBreak.utf8)).map(\.name) == ["Amina Okello"])
    }

    @Test func preservesUnicodeNamesAndCollapsesWindowsLineBreaks() throws {
        let csv = header + "\"  👩🏽‍💻   Sharma  \",\"  שלום  \",,,,  Lead   engineer  ,\r\n"
        #expect(try LinkedInExport.read(Data(csv.utf8)) == [
            ImportCandidate(name: "👩🏽‍💻 Sharma שלום", role: "Lead engineer")
        ])
    }

    private func utf16Data(_ text: String, bigEndian: Bool) -> Data {
        let units = Array(text.utf16)
        var bytes: [UInt8] = bigEndian ? [0xFE, 0xFF] : [0xFF, 0xFE]
        for unit in units {
            if bigEndian {
                bytes.append(contentsOf: [UInt8(unit >> 8), UInt8(unit & 0xFF)])
            } else {
                bytes.append(contentsOf: [UInt8(unit & 0xFF), UInt8(unit >> 8)])
            }
        }
        return Data(bytes)
    }
}
