import Foundation
import Testing
@testable import AlliesCore

@Test func recordDatesMatchFoundationAcrossFixedMilliseconds() throws {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    formatter.timeZone = TimeZone(secondsFromGMT: 0)
    let seconds: [Double] = [
        0, 0.001, 0.123, 0.999, 1_767_225_600, 1_790_000_000, 1_790_000_000.123,
        1_790_000_000.456, 1_790_000_000.999, 2_147_483_647.001, 4_102_444_800.25,
        253_402_300_799.999
    ]
    for second in seconds {
        let date = Date(timeIntervalSince1970: second)
        let data = try RecordCoding.encoder.encode(date)
        let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: CharacterSet(charactersIn: "\""))
        #expect(text == formatter.string(from: date), "\(second): \(text)")
        let decoded = try RecordCoding.decoder.decode(Date.self, from: data)
        #expect(decoded.timeIntervalSince1970 == date.timeIntervalSince1970)
    }
}

@Test func recordDatesRejectImpossibleCalendarValues() {
    for text in [
        "2027-02-29T10:00:00.000Z", "1900-02-29T10:00:00.000Z", "2027-04-31T10:00:00.000Z",
        "2027-13-01T10:00:00.000Z", "2027-00-01T10:00:00.000Z", "2027-01-00T10:00:00.000Z",
        "2027-01-01T24:00:00.000Z", "2027-01-01T10:60:00.000Z", "2027-01-01T10:00:60.000Z",
        "0000-01-01T10:00:00.000Z", "2027-01-01T10:00:00.00Z", "not a date"
    ] {
        let data = Data("\"\(text)\"".utf8)
        #expect(throws: (any Error).self) { try RecordCoding.decoder.decode(Date.self, from: data) }
    }
}

@Test func backupErrorsHaveOwnerFacingDescriptions() {
    #expect(BackupError.notABackup.errorDescription == "This file is not an Allies backup.")
    #expect(BackupError.damaged.errorDescription == "This backup is damaged and could not be read.")
    #expect(BackupError.newerVersion(2).errorDescription == "This backup comes from a newer version of Allies. Update Allies, then try again.")
    #expect(LibraryError.newerVersion(2).errorDescription == "This library comes from a newer version of Allies. Update Allies, then try again.")
}

@Test func backupReadsHeadersBeforeCheckingTheBody() {
    #expect(throws: BackupError.notABackup) { try Backup(data: Data("[]".utf8)) }
    #expect(throws: BackupError.notABackup) { try Backup(data: Data("{\"format\": 3}".utf8)) }
    #expect(throws: BackupError.damaged) { try Backup(data: Data("{\"format\":\"allies-backup\",\"version\":\"1\"}".utf8)) }
    #expect(throws: BackupError.newerVersion(9)) {
        try Backup(data: Data("{\"format\":\"allies-backup\",\"version\":9}".utf8))
    }
}
