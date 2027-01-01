import Testing
@testable import AlliesCore

@Suite struct CSVTests {
    @Test func emptyInputAndByteOrderMark() throws {
        #expect(try CSV.parse("") == [])
        #expect(try CSV.parse("\u{FEFF}") == [])
        #expect(try CSV.parse("\u{FEFF}a,b") == [["a", "b"]])
    }

    @Test func quotedFieldsEscapedQuotesAndEmbeddedLineBreaks() throws {
        let text = "one,\"two,three\",\"four\"\"five\",\"six\r\nseven\"\r\n"
        #expect(try CSV.parse(text) == [["one", "two,three", "four\"five", "six\r\nseven"]])
    }

    @Test func acceptsAllLineEndingsAndMissingFinalBreak() throws {
        #expect(try CSV.parse("a,b\r\nc,d\ne,f\rg,h") == [["a", "b"], ["c", "d"], ["e", "f"], ["g", "h"]])
        #expect(try CSV.parse("a,b\n") == [["a", "b"]])
        #expect(try CSV.parse("\n") == [[""]])
        #expect(try CSV.parse("\"\"") == [[""]])
    }

    @Test func unclosedQuoteAtTheEndIsReported() throws {
        #expect(throws: CSV.Error.cutOff) { try CSV.parse("first,\"second,third\nfourth") }
        #expect(throws: CSV.Error.cutOff) { try CSV.parse("\"unclosed") }
        #expect(throws: CSV.Error.cutOff) { try CSV.parse("a,b,\"cut off mid row") }
        // A file that merely has no line break at its end stays valid.
        #expect(try CSV.parse("a,b\nc,d") == [["a", "b"], ["c", "d"]])
        #expect(try CSV.parse("a,\"b\"") == [["a", "b"]])
        #expect(try CSV.parse("a,b\n") == [["a", "b"]])
        #expect(try CSV.parse("a,\"b\nc\"") == [["a", "b\nc"]])
    }

    @Test func handlesUnicodeEmptyFieldsAndLongText() throws {
        #expect(try CSV.parse("👩🏽‍💻,\"שלום,עולם\",,مرحبا") == [["👩🏽‍💻", "שלום,עולם", "", "مرحبا"]])
        let long = String(repeating: "x", count: 10 * 1024 * 1024)
        #expect(try CSV.parse(long) == [[long]])
    }
}
