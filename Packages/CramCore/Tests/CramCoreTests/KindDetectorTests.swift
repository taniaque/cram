import Testing
@testable import CramCore

@Test func everyKeywordHasItsKind() {
    for word in ["coffee", "lunch", "dinner", "drinks", "drink", "breakfast", "brunch", "tea", "beer"] {
        #expect(KindDetector.detect("COFFEE tomorrow") == .meal)
        #expect(KindDetector.detect("Had \(word) with Amina") == .meal)
    }
    for word in ["call", "called", "phone", "phoned", "video", "zoom", "rang", "spoke"] {
        #expect(KindDetector.detect("\(word) with Amina") == .call)
    }
    for word in ["email", "emailed", "e-mail", "mail", "mailed", "wrote"] {
        #expect(KindDetector.detect("\(word) to Amina") == .email)
    }
    for word in ["met", "meeting", "met up", "visit", "visited", "walk", "together", "workshop", "conference"] {
        #expect(KindDetector.detect("\(word) with Amina") == .meeting)
    }
    #expect(KindDetector.detect("Had tea") == .meal)
    #expect(KindDetector.detect("") == .note)
    #expect(KindDetector.detect("🎉") == .note)
}

@Test func earliestWordWins() {
    #expect(KindDetector.detect("Call. Offered lunch in May") == .call)
    #expect(KindDetector.detect("Lunch, then called") == .meal)
    #expect(KindDetector.detect("Sent email. Met for coffee") == .email)
    #expect(KindDetector.detect("Workshop and drinks") == .meeting)
    #expect(KindDetector.detect("Dinner call") == .meal)
    #expect(KindDetector.detect("Call dinner") == .call)
}

@Test func followUpWordingDoesNotSetTheKind() {
    for text in [
        "Sent the draft. Call back in 2 weeks", "Sent the draft. Remind me about lunch tomorrow",
        "Sent the draft. Follow-up on Friday", "Sent the form. Check back next month",
        "Sent notes. Catch up in a week", "Sent notes. Get back to me tomorrow",
        "Sent notes. Talk again tomorrow", "Sent notes. Speak again tomorrow",
        "Sent notes. Ping in 2 days", "Sent notes. Check in tomorrow",
        "Sent notes. Again tomorrow"
    ] {
        #expect(KindDetector.detect(text) == .note)
    }
    #expect(KindDetector.detect("Call. Call back tomorrow") == .call)
    #expect(KindDetector.detect("Lunch. Ping tomorrow") == .meal)
}

@Test func keywordsAreWholeWords() {
    for text in ["coffeehouse", "recall", "emailedness", "meetings", "coffee2", "2coffee"] {
        #expect(KindDetector.detect(text) == .note)
    }
    #expect(KindDetector.detect("(Coffee), with Amina!") == .meal)
    #expect(KindDetector.detect("coffee\nwith Amina") == .meal)
}
