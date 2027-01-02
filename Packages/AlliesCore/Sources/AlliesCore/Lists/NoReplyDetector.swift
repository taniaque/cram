import Foundation

/// Reads from a note that somebody did not answer: "Emailed again, no reply", "Never got back to me".
public enum NoReplyDetector {
    private static let not = #"(?<!\p{L})(?:never|not|(?:did|has|have|had)n['’]t)(?: (?:yet|still|even|really|ever))* "#
    /// No answer reached the owner, whoever the sentence is about. "No answer to that" and "to that
    /// question" can be about a conversation, so they say nothing of a message.
    private static let nothingCame = pattern(
        #"(?<!\p{L})no (?:reply|response|answer)(?!\p{L})(?! (?:to that (?:\p{L}+ ){0,2})?(?:is |was )?(?:needed|necessary|required|expected)| to that(?: question(?!\p{L})|(?! [\p{L}\p{N}])))|(?<!\p{L})unanswered(?!\p{L})|"#
            + not + #"(?:hear|heard) back(?!\p{L})|"#
            + not + #"(?:get|got|had|received?) (?:an?|any) (?:reply|response|answer)(?!\p{L})"#
    )
    /// Somebody did not answer, and it was not the owner: "I didn't reply yet" says something else.
    private static let didNotAnswer = pattern(
        #"(?<!\p{L})(?<owner>(?:I|we) (?:(?:have|had|did|just|still|also|really) )*)?"# + not
            + #"(?:repl(?:y|ied)|respond(?:ed)?|answer(?:ed)?(?! (?:\p{L}+ ){0,3}questions?)|(?:get|got|write|wrote|written) back)(?!\p{L})"#
    )

    public static func detect(_ text: String) -> Bool {
        let line = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let whole = NSRange(line.startIndex..., in: line)
        return nothingCame.firstMatch(in: line, range: whole) != nil
            || didNotAnswer.matches(in: line, range: whole).contains { $0.range(withName: "owner").location == NSNotFound }
    }

    private static func pattern(_ pattern: String) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: .caseInsensitive)
    }
}
