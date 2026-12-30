import Testing
@testable import CramCore

@Suite struct CSVTests {
    @Test func emptyInputAndByteOrderMark() {
        #expect(CSV.parse("") == [])
        #expect(CSV.parse("\u{FEFF}") == [])
        #expect(CSV.parse("\u{FEFF}a,b") == [["a", "b"]])
    }

    @Test func quotedFieldsEscapedQuotesAndEmbeddedLineBreaks() {
        let text = "one,\"two,three\",\"four\"\"five\",\"six\r\nseven\"\r\n"
        #expect(CSV.parse(text) == [["one", "two,three", "four\"five", "six\r\nseven"]])
    }

    @Test func acceptsAllLineEndingsAndMissingFinalBreak() {
        #expect(CSV.parse("a,b\r\nc,d\ne,f\rg,h") == [["a", "b"], ["c", "d"], ["e", "f"], ["g", "h"]])
        #expect(CSV.parse("a,b\n") == [["a", "b"]])
        #expect(CSV.parse("\n") == [[""]])
        #expect(CSV.parse("\"\"") == [[""]])
    }

    @Test func unclosedQuoteKeepsTheRemainder() {
        #expect(CSV.parse("first,\"second,third\nfourth") == [["first", "second,third\nfourth"]])
    }

    @Test func handlesUnicodeEmptyFieldsAndLongText() {
        #expect(CSV.parse("👩🏽‍💻,\"שלום,עולם\",,مرحبا") == [["👩🏽‍💻", "שלום,עולם", "", "مرحبا"]])
        let long = String(repeating: "x", count: 10 * 1024 * 1024)
        #expect(CSV.parse(long) == [[long]])
    }
}
