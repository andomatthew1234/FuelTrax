import Foundation

/// Extract labelled quantities only. The owner checks and can edit every candidate before saving.
public struct ReceiptReading: Sendable {
    public var litres: Double?
    public var centsPerLitre: Double?
    public var total: Double?

    public init(lines: [String]) {
        let amount = #"([0-9]+(?:[.,][0-9]+)?)"#
        func match(_ pattern: String, in line: String) -> Double? {
            guard let expression = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
                  let result = expression.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
                  let range = Range(result.range(at: 1), in: line) else { return nil }
            return Double(line[range].replacingOccurrences(of: ",", with: "."))
        }
        // Vision can return an amount in a separate column or on the line below its label.
        var labelledLines: [String] = []
        for (index, raw) in lines.enumerated() {
            labelledLines.append(raw)
            if index + 1 < lines.count {
                let next = lines[index + 1].trimmingCharacters(in: .whitespaces)
                if next.range(of: #"^(?:AUD\s*)?\$?\s*[0-9]+(?:[.,][0-9]+)?(?:\s*(?:L|c/L|¢/L|/L))?$"#,
                              options: [.regularExpression, .caseInsensitive]) != nil {
                    labelledLines.append(raw + " " + next)
                }
            }
        }
        for line in labelledLines {
            if litres == nil {
                litres = match(amount + #"\s*(?:litres?\b|liters?\b|l\b)(?!\s*/)"#, in: line)
                    ?? match(#"\b(?:litres?|liters?|volume)\s*[:=]?\s*"# + amount, in: line)
            }
            if centsPerLitre == nil {
                let centsUnit = #"(?:¢|c(?:ents)?)\s*/\s*(?:l\b|litre\b)|cpl\b"#
                centsPerLitre = match(amount + #"\s*(?:"# + centsUnit + ")", in: line)
                    ?? match("(?:" + centsUnit + #")\s*[:=]?\s*"# + amount, in: line)
                if centsPerLitre == nil {
                    let dollars = match(#"\$\s*"# + amount + #"\s*/\s*(?:l\b|litre\b)"#, in: line)
                        ?? match(amount + #"\s*dollars?\s*/\s*(?:l\b|litre\b)"#, in: line)
                        ?? match(#"\$\s*/\s*(?:l\b|litre\b)\s*[:=]?\s*"# + amount, in: line)
                    let labelledDollars = match(#"\b(?:unit\s+price|price\s*/\s*l|price\s+per\s+litre)\s*[:=]?\s*\$\s*"# + amount, in: line)
                    centsPerLitre = (dollars ?? labelledDollars).map { $0 * 100 }
                }
            }
            if let candidate = match(#"^\s*(?:grand\s+total|total(?:\s+(?:aud|sale|amount))?|amount\s+(?:paid|due))\s*[:=]?\s*(?:a?\$|aud)?\s*"# + amount, in: line) {
                total = candidate
            }
        }
    }
}
