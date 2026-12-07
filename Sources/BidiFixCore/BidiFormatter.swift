import Foundation

/// BidiFormatter formats mixed Arabic and English text for correct bidirectional display.
///
/// Rules:
/// 1. Detect base direction by the ratio of Arabic characters (RTL if > 30%, else LTR).
/// 2. Wrap embedded LTR runs (English words, paths, URLs, code in backticks, numbers) with LRI...PDI.
/// 3. Apply RLI...PDI to the whole paragraph/line when the base direction is RTL.
/// 4. Process line by line, preserving line breaks and Markdown bullets.
public struct BidiFormatter: Sendable {
    
    // MARK: - Unicode BiDi Isolate Controls
    
    /// Left-to-Right Isolate (U+2066)
    public static let LRI = "\u{2066}"
    
    /// Right-to-Left Isolate (U+2067)
    public static let RLI = "\u{2067}"
    
    /// First Strong Isolate (U+2068)
    public static let FSI = "\u{2068}"
    
    /// Pop Directional Isolate (U+2069)
    public static let PDI = "\u{2069}"
    
    // MARK: - Direction
    
    public enum Direction: String, Sendable {
        case ltr
        case rtl
    }
    
    // MARK: - Arabic Character Detection
    
    /// Determines whether a Unicode scalar belongs to the Arabic script.
    public static func isArabicScalar(_ scalar: UnicodeScalar) -> Bool {
        switch scalar.value {
        case 0x0600...0x06FF, // Arabic
             0x0750...0x077F, // Arabic Supplement
             0x08A0...0x08FF, // Arabic Extended-A
             0xFB50...0xFDFF, // Arabic Presentation Forms-A
             0xFE70...0xFEFF, // Arabic Presentation Forms-B
             0x10E60...0x10E7F, // Arabic Rumi Numeral Symbols
             0x10EC0...0x10EFF, // Arabic Extended-C
             0x10E80...0x10EBF: // Arabic Extended-B
            return true
        default:
            return false
        }
    }
    
    /// Determines whether a character contains Arabic Unicode scalars.
    public static func isArabicCharacter(_ char: Character) -> Bool {
        char.unicodeScalars.contains(where: isArabicScalar)
    }
    
    /// Calculates the ratio of Arabic characters to non-whitespace characters in text.
    public static func arabicRatio(_ text: String) -> Double {
        let nonWhitespace = text.filter { !$0.isWhitespace }
        guard !nonWhitespace.isEmpty else { return 0.0 }
        let arabicCount = nonWhitespace.filter(isArabicCharacter).count
        return Double(arabicCount) / Double(nonWhitespace.count)
    }
    
    /// Detects the base direction for a given text based on Arabic character ratio (> 30% -> RTL).
    public static func detectBaseDirection(_ text: String) -> Direction {
        return arabicRatio(text) > 0.30 ? .rtl : .ltr
    }
    
    // MARK: - Cleaning Existing BiDi Controls
    
    /// Removes existing Unicode bidirectional isolate and mark controls to ensure idempotency.
    public static func cleanBiDiControls(_ text: String) -> String {
        var result = ""
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x2066, 0x2067, 0x2068, 0x2069, 0x200E, 0x200F:
                continue
            default:
                result.unicodeScalars.append(scalar)
            }
        }
        return result
    }
    
    // MARK: - Embedded LTR Runs

    /// Cached patterns. Compiling these once avoids rebuilding the regex for
    /// every line of every clipboard capture.
    private static let embeddedLTRRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}|`[^`\n]+`|[A-Za-z_][A-Za-z0-9_.]*\([A-Za-z0-9_.,:\s"'\-]*\)|(?:https?://|ftp://|www\.)[^\s\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF،؛؟]+|(?:~|\.|\.\.)?/[A-Za-z0-9_\-\./~]+|[A-Za-z0-9_\-\.\+~#\$%\^&*=]+(?:\s+[A-Za-z0-9_\-\.\+~#\$%\^&*=]+)*"#
    )

    private static let bulletRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"^(\s*(?:[-*+]\s+(?:\[[ xX]\]\s+)?|\d+[\.\)]\s+|#{1,6}\s+|>\s*))"#
    )

    /// Wraps embedded LTR runs (English words, paths, URLs, emails, function
    /// calls, code in backticks, numbers) with LRI...PDI.
    public static func wrapEmbeddedLTRRuns(_ text: String) -> String {
        guard let regex = embeddedLTRRegex else { return text }
        let nsText = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))
        
        var ltrRanges: [NSRange] = []
        for match in matches {
            let sub = nsText.substring(with: match.range)
            var r = match.range
            var subTrimmed = sub
            
            // Trim trailing punctuation like colons, commas, or semicolons that serve as clause separators
            while subTrimmed.hasSuffix(":") || subTrimmed.hasSuffix(",") || subTrimmed.hasSuffix(";") {
                subTrimmed.removeLast()
                r.length -= 1
            }
            
            // Must contain at least one Latin letter, digit, backtick, or path slash
            let hasLTRChar = subTrimmed.contains { c in
                (c >= "a" && c <= "z") || (c >= "A" && c <= "Z") || (c >= "0" && c <= "9") || c == "`" || c == "/"
            }
            
            if hasLTRChar && !subTrimmed.isEmpty {
                ltrRanges.append(r)
            }
        }
        
        var result = text
        // Replace from end to start to keep character indices valid
        for r in ltrRanges.reversed() {
            guard let range = Range(r, in: result) else { continue }
            let sub = String(result[range])
            result.replaceSubrange(range, with: "\(LRI)\(sub)\(PDI)")
        }
        return result
    }
    
    // MARK: - Line Processing
    
    /// Parses a line into an optional Markdown bullet prefix and the rest of the content.
    public static func parseLinePrefix(_ line: String) -> (prefix: String, content: String) {
        guard let regex = bulletRegex,
              let match = regex.firstMatch(in: line, range: NSRange(location: 0, length: (line as NSString).length)),
              let range = Range(match.range, in: line) else {
            return ("", line)
        }
        let prefix = String(line[range])
        let content = String(line[range.upperBound...])
        return (prefix, content)
    }
    
    /// Formats a single line of text with optional forced direction.
    public static func formatLine(_ line: String, forcedDirection: Direction? = nil) -> String {
        let cleaned = cleanBiDiControls(line)
        if cleaned.trimmingCharacters(in: .whitespaces).isEmpty {
            return cleaned
        }
        
        let (prefix, content) = parseLinePrefix(cleaned)
        let direction = forcedDirection ?? detectBaseDirection(content)
        
        if direction == .rtl {
            let wrappedContent = wrapEmbeddedLTRRuns(content)
            return "\(prefix)\(RLI)\(wrappedContent)\(PDI)"
        } else {
            // In LTR mode, if forced, leave content in LTR flow
            return cleaned
        }
    }
    
    // MARK: - Multi-line Formatting
    
    /// Formats multi-line text, preserving exact line breaks and Markdown bullets.
    /// - Parameters:
    ///   - text: The input text to format.
    ///   - forcedDirection: Optional override direction (.rtl or .ltr). If nil, auto-detected per line.
    /// - Returns: Formatted text with correct bidirectional isolate marks.
    public static func format(_ text: String, forcedDirection: Direction? = nil) -> String {
        guard !text.isEmpty else { return "" }
        let lines = text.components(separatedBy: "\n")
        var result: [String] = []
        result.reserveCapacity(lines.count)
        var fenceMarker: String?

        for line in lines {
            // Keep a CRLF terminator outside the RLI...PDI wrapper, otherwise the
            // carriage return ends up inside the isolate and breaks CRLF output.
            let body: String
            let terminator: String
            if line.hasSuffix("\r") {
                body = String(line.dropLast())
                terminator = "\r"
            } else {
                body = line
                terminator = ""
            }

            let trimmed = body.trimmingCharacters(in: .whitespaces)

            if let marker = fenceMarker {
                // Inside a fenced code block: leave the line exactly as-is.
                result.append(body + terminator)
                if trimmed.hasPrefix(marker) {
                    fenceMarker = nil
                }
                continue
            }

            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                fenceMarker = trimmed.hasPrefix("```") ? "```" : "~~~"
                result.append(body + terminator)
                continue
            }

            result.append(formatLine(body, forcedDirection: forcedDirection) + terminator)
        }

        return result.joined(separator: "\n")
    }
}
