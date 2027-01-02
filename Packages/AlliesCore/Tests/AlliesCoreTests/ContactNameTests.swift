import Testing
@testable import AlliesCore

@Suite struct ContactNameTests {
    @Test func theMiddleNameIsPartOfTheName() {
        // Before, only given and family were read, so this came out as "Jan Berg".
        #expect(ContactName.full(given: "Jan", middle: "van den", family: "Berg") == "Jan van den Berg")
        #expect(ContactName.full(given: "Paul", middle: "Henry", family: "Ashby") == "Paul Henry Ashby")
    }

    @Test func aSuffixStaysOnlyWhenItIsPartOfTheName() {
        for suffix in ["Jr.", "Sr", "iii", "IV"] {
            #expect(ContactName.full(given: "Paul", family: "Ashby", suffix: " \(suffix) ") == "Paul Ashby \(suffix)")
        }
        for suffix in ["PhD", "MBA", "M.D.", ""] {
            #expect(ContactName.full(given: "Paul", family: "Ashby", suffix: suffix) == "Paul Ashby")
        }
        #expect(ContactName.full(given: " ", family: "", suffix: "Jr.").isEmpty)
    }

    @Test func chineseJapaneseAndKoreanNamesBeginWithTheFamily() {
        #expect(ContactName.full(given: "美玲", family: "李") == "李美玲")
        #expect(ContactName.full(given: "さくら", family: "佐々木") == "佐々木さくら")
        #expect(ContactName.full(given: "민준", family: "김") == "김민준")
        #expect(ContactName.full(given: "", family: "李") == "李")
    }

    @Test func namesInOtherLettersKeepTheirOrder() {
        #expect(ContactName.full(given: "Mei", family: "李") == "Mei 李")
        #expect(ContactName.full(given: "ポール", family: "アシュビー") == "ポール アシュビー")
        #expect(ContactName.full(given: "سارة", family: "الحربي") == "سارة الحربي")
        #expect(ContactName.full(given: "👩🏽‍💻", family: "Sharma") == "👩🏽‍💻 Sharma")
    }

    @Test func emptyPartsAndOddSpacesLeaveNoGap() {
        #expect(ContactName.full(given: "", family: "Berg") == "Berg")
        #expect(ContactName.full(given: "Jan", family: "") == "Jan")
        #expect(ContactName.full(given: "", family: "").isEmpty)
        #expect(ContactName.full(given: "  Jan\t", middle: "  van   den ", family: " Berg\r\n") == "Jan van den Berg")
        #expect(ContactName.full(given: "Paul", middle: "Henry\u{00A0}James", family: "Ashby") == "Paul Henry James Ashby")
    }
}
