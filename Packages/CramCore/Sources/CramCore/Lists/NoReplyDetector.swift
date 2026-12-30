import Foundation

public enum NoReplyDetector {
    private static let direct = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\p{N}])(?:no\s+(?:reply|response|answer)|unanswered)(?![\p{L}\p{N}])"#,
        options: [.caseInsensitive])
    private static let never = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\p{N}])never\s+(?:replied|responded|answered|got\s+back|wrote\s+back|heard\s+back)(?![\p{L}\p{N}])"#,
        options: [.caseInsensitive])
    private static let negated = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\p{N}])(?:not|didn['’]t|did\s+not|hasn['’]t|has\s+not|haven['’]t)\s+(?:(?:yet|still|even|really|actually|ever)\s+)*(?:reply|replied|respond|responded|answer|answered|(?:get|got|hear|heard)\s+back)(?![\p{L}\p{N}])"#,
        options: [.caseInsensitive])
    private static let firstPersonBefore = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\p{N}])(?:I|we)\s+(?:(?:have|had|has|did|do|just|still|yet|even|really|actually|so|but|and)\s+){0,6}$"#,
        options: [.caseInsensitive])
    private static let unnecessary = try! NSRegularExpression(
        pattern: #"^\s*(?:needed|necessary|required|expected|to\s+that)(?![\p{L}\p{N}])"#,
        options: [.caseInsensitive])

    public static func detect(_ text: String) -> Bool {
        let range = NSRange(text.startIndex..., in: text)
        for match in direct.matches(in: text, range: range) {
            guard let swiftRange = Range(match.range, in: text) else { continue }
            let suffix = String(text[swiftRange.upperBound...])
            if unnecessary.firstMatch(in: suffix, range: NSRange(suffix.startIndex..., in: suffix)) == nil {
                return true
            }
        }
        for regex in [never, negated] {
            for match in regex.matches(in: text, range: range) {
                guard let swiftRange = Range(match.range, in: text) else { continue }
                let words = String(text[swiftRange]).lowercased()
                if words.contains("hear back") || words.contains("heard back") { return true }
                let prefix = String(text[..<swiftRange.lowerBound])
                if firstPersonBefore.firstMatch(in: prefix, range: NSRange(prefix.startIndex..., in: prefix)) == nil {
                    return true
                }
            }
        }
        return false
    }
}
