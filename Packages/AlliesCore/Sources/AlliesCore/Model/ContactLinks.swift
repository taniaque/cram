import Foundation

/// The addresses Allies is allowed to hand to another app.
public enum ContactLinks {
    public static func email(_ text: String) -> URL? {
        let address = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty, !address.contains(where: \.isWhitespace),
              let at = address.firstIndex(of: "@"), at != address.startIndex,
              at != address.index(before: address.endIndex),
              address[address.index(after: at)...].contains("@") == false,
              address.allSatisfy({ $0.unicodeScalars.allSatisfy { scalar in
                  scalar.properties.generalCategory != .control && scalar.value != 0x22
                      && scalar.value != 0x3C && scalar.value != 0x3E
              } })
        else { return nil }
        let escaped = address.addingPercentEncoding(withAllowedCharacters:
            CharacterSet.urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&=+#?%"))
        )
        guard let escaped, let url = URL(string: "mailto:\(escaped)") else { return nil }
        return url
    }

    public static func phone(_ text: String) -> URL? {
        let number = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !number.isEmpty else { return nil }
        let digitsPart = number.hasPrefix("+") ? number.dropFirst() : number[...]
        guard digitsPart.allSatisfy({ ($0.isASCII && $0.isNumber) || " ()-.".contains($0) }) else { return nil }
        let digits = digitsPart.filter(\.isNumber)
        guard !digits.isEmpty, digits.count <= 15 else { return nil }
        return URL(string: "tel:\(number.hasPrefix("+") ? "+" : "")\(digits)")
    }

    public static func linkedIn(_ text: String) -> URL? {
        let stored = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !stored.isEmpty else { return nil }
        let withScheme = stored.contains("://") ? stored
            : stored.lowercased().hasPrefix("in/") ? "https://linkedin.com/\(stored)" : "https://\(stored)"
        guard let parts = URLComponents(string: withScheme),
              let scheme = parts.scheme, ["http", "https"].contains(scheme.lowercased()),
              parts.user == nil, parts.password == nil, parts.port == nil,
              let host = parts.host?.lowercased(),
              host == "linkedin.com" || host.hasSuffix(".linkedin.com")
        else { return nil }
        let path = parts.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let pieces = path.split(separator: "/", omittingEmptySubsequences: false)
        guard pieces.count == 2, pieces[0] == "in", !pieces[1].isEmpty,
              pieces[1] != ".", pieces[1] != "..",
              pieces[1].allSatisfy({ $0.isLetter || $0.isNumber || "-_%".contains($0) })
        else { return nil }
        var result = URLComponents()
        result.scheme = "https"
        result.host = "linkedin.com"
        result.path = "/in/\(pieces[1])"
        return result.url
    }
}
