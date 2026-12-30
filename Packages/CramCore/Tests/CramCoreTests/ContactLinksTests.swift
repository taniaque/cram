import Foundation
import Testing
@testable import CramCore

@Test func emailLinksEscapeTheAddress() {
    #expect(ContactLinks.email(" mei+notes@example.com ")?.absoluteString == "mailto:mei%2Bnotes@example.com")
    #expect(ContactLinks.email("mei@example.com")?.scheme == "mailto")
    #expect(ContactLinks.email("mei@example.com?subject=hello")?.absoluteString == "mailto:mei@example.com%3Fsubject%3Dhello")
}

@Test func unusableEmailAddressesHaveNoLink() {
    for text in ["", " ", "mei", "@example.com", "mei@", "mei@@example.com", "mei @example.com", "mei@example.com\r\nBcc:other@example.com", "\"mei\"@example.com"] {
        #expect(ContactLinks.email(text) == nil)
    }
    #expect(ContactLinks.email("مريم@example.com")?.scheme == "mailto")
    #expect(ContactLinks.email(String(repeating: "a", count: 2000) + "@example.com")?.scheme == "mailto")
}

@Test func phoneLinksKeepOnlyDigitsAndALeadingPlus() {
    #expect(ContactLinks.phone("+44 20 7946 0000")?.absoluteString == "tel:+442079460000")
    #expect(ContactLinks.phone("020-7946 (0000)")?.absoluteString == "tel:02079460000")
    #expect(ContactLinks.phone("123")?.absoluteString == "tel:123")
    #expect(ContactLinks.phone("+４４ ２０")?.absoluteString == "tel:+%EF%BC%94%EF%BC%94%EF%BC%92%EF%BC%90")
}

@Test func unusablePhoneNumbersHaveNoLink() {
    for text in ["", " ", "+", "call me", "+44+20", "44+20", "1234567890123456", "١٢٣abc", "123\r\n456"] {
        #expect(ContactLinks.phone(text) == nil)
    }
}

@Test func linkedInFormsOpenTheSameSecureProfile() {
    for text in ["in/x", "linkedin.com/in/x", "https://www.linkedin.com/in/x", "http://uk.linkedin.com/in/x", " HTTPS://LINKEDIN.COM/in/x/ "] {
        #expect(ContactLinks.linkedIn(text)?.absoluteString == "https://linkedin.com/in/x", Comment(rawValue: text))
    }
    #expect(ContactLinks.linkedIn("https://uk.linkedin.com/in/mei-tanaka")?.absoluteString == "https://linkedin.com/in/mei-tanaka")
}

@Test func linkedInNeverOpensAnotherSiteOrAnUnusableProfile() {
    for text in [
        "", " ", "example.com/in/x", "https://linkedin.com.evil.example/in/x",
        "https://evil.example/linkedin.com/in/x", "https://evil.example/?next=linkedin.com/in/x",
        "https://user@linkedin.com/in/x", "https://linkedin.com:444/in/x", "ftp://linkedin.com/in/x",
        "https://linkedin.com/company/x", "https://linkedin.com/in/", "https://linkedin.com/in/x/other",
        "https://linkedin.com/in/../x", "https://linkedin.com/in/x y", "in/../x",
    ] {
        #expect(ContactLinks.linkedIn(text) == nil)
    }
    #expect(ContactLinks.linkedIn("in/مريم")?.absoluteString == "https://linkedin.com/in/%D9%85%D8%B1%D9%8A%D9%85")
}
