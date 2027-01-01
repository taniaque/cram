import Testing
@testable import AlliesCore

@Test func everyKeywordHasItsKind() {
    #expect(KindDetector.detect("COFFEE tomorrow") == .meal)
    for word in ["coffee", "lunch", "dinner", "drinks", "drink", "breakfast", "brunch", "tea", "beer"] {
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
    for text in ["coffeehouse", "recall", "emailedness", "coffee2", "2coffee"] {
        #expect(KindDetector.detect(text) == .note)
    }
    #expect(KindDetector.detect("meetings") == .meeting)
    #expect(KindDetector.detect("(Coffee), with Amina!") == .meal)
    #expect(KindDetector.detect("coffee\nwith Amina") == .meal)
}

@Test func knownWordsKeepTheirKindInOtherForms() {
    for word in ["calls", "calling", "phoning", "video call"] {
        #expect(KindDetector.detect("\(word) with Amina") == .call)
    }
    for word in ["emails", "emailing", "e-mailed", "e-mailing", "mailing"] {
        #expect(KindDetector.detect("\(word) to Amina") == .email)
    }
    for word in ["lunches", "dinners", "coffees", "beers", "drinks", "teas"] {
        #expect(KindDetector.detect("Had \(word) with Amina") == .meal)
    }
    for word in ["meetings", "visits", "visiting", "interviews"] {
        #expect(KindDetector.detect("\(word) with Amina") == .meeting)
    }
}

@Test func futureAndPersonalCallWordingStillSetsTheKind() {
    #expect(KindDetector.detect("Will call Amina next week") == .call)
    #expect(KindDetector.detect("Call her next week") == .call)
    #expect(KindDetector.detect("I will call her next week") == .call)
}

@Test func noCueTellsTheKindWhereverItStands() {
    #expect(KindDetector.detect("Follow up in 2 weeks. Will call back.") == .note)
    #expect(KindDetector.detect("Sent the draft. Call back in 2 weeks. She may call back sooner.") == .note)
    #expect(KindDetector.detect("He asked me to call back. Follow up in 2 weeks") == .note)
    #expect(KindDetector.detect("Coffee. Follow up in 2 weeks. Will call back.") == .meal)
    #expect(KindDetector.detect("Catch up over lunch on Monday. Follow up in 2 weeks") == .meal)
    #expect(KindDetector.detect("Follow up by email in 2 weeks. Great to see her again") == .note)
}
