#if canImport(XCTest)
import XCTest
@testable import BidiFixCore

final class BidiFormatterTests: XCTestCase {
    
    // Sample specified in prompt
    let sample = "Claude Code: كامل في Claude Code ويدعم تبويب، ~/.gemini/config/hooks.json يقرآن نفس الملف"
    
    func testSampleTextDirectionDetection() {
        let ratio = BidiFormatter.arabicRatio(sample)
        // Verify Arabic ratio > 30%
        XCTAssertGreaterThan(ratio, 0.30, "Arabic ratio should be greater than 30%")
        
        let direction = BidiFormatter.detectBaseDirection(sample)
        XCTAssertEqual(direction, .rtl, "Base direction for sample should be detected as RTL")
    }
    
    func testSampleTextFormatting() {
        let formatted = BidiFormatter.format(sample)
        
        // Should start with RLI and end with PDI
        XCTAssertTrue(formatted.hasPrefix(BidiFormatter.RLI), "RTL text should begin with RLI")
        XCTAssertTrue(formatted.hasSuffix(BidiFormatter.PDI), "RTL text should end with PDI")
        
        // Should contain isolated LTR runs
        let isolatedClaude = "\(BidiFormatter.LRI)Claude Code\(BidiFormatter.PDI)"
        let isolatedPath = "\(BidiFormatter.LRI)~/.gemini/config/hooks.json\(BidiFormatter.PDI)"
        
        XCTAssertTrue(formatted.contains(isolatedClaude), "Should wrap Claude Code with LRI...PDI")
        XCTAssertTrue(formatted.contains(isolatedPath), "Should wrap path ~/.gemini/config/hooks.json with LRI...PDI")
        
        // Exact expected structure:
        let expected = "\(BidiFormatter.RLI)\(isolatedClaude): كامل في \(isolatedClaude) ويدعم تبويب، \(isolatedPath) يقرآن نفس الملف\(BidiFormatter.PDI)"
        XCTAssertEqual(formatted, expected)
    }
    
    func testSampleIdempotence() {
        let firstPass = BidiFormatter.format(sample)
        let secondPass = BidiFormatter.format(firstPass)
        XCTAssertEqual(firstPass, secondPass, "Formatting already formatted text should be idempotent")
    }
    
    func testMarkdownBulletsPreservation() {
        let bulletLine = "- \(sample)"
        let formatted = BidiFormatter.format(bulletLine)
        
        // Bullet '- ' should be at the very front, outside RLI...PDI
        XCTAssertTrue(formatted.hasPrefix("- "), "Bullet '- ' must be preserved at line start")
        XCTAssertTrue(formatted.contains(BidiFormatter.RLI))
        XCTAssertTrue(formatted.hasSuffix(BidiFormatter.PDI))
        
        let expected = "- \(BidiFormatter.format(sample))"
        XCTAssertEqual(formatted, expected, "Bullet prefix should be preserved ahead of isolated RTL content")
    }
    
    func testNumberedListBulletPreservation() {
        let numberedLine = "1. \(sample)"
        let formatted = BidiFormatter.format(numberedLine)
        XCTAssertTrue(formatted.hasPrefix("1. "), "Numbered bullet '1. ' must be preserved at line start")
    }
    
    func testCodeInBackticks() {
        let text = "استخدم ملف `config.json` لتحديد الخيارات"
        let formatted = BidiFormatter.format(text)
        let isolatedCode = "\(BidiFormatter.LRI)`config.json`\(BidiFormatter.PDI)"
        XCTAssertTrue(formatted.contains(isolatedCode), "Code in backticks should be wrapped with LRI...PDI")
    }
    
    func testURLWrapping() {
        let text = "يمكنك فتح الرابط https://github.com/project للمزيد"
        let formatted = BidiFormatter.format(text)
        let isolatedURL = "\(BidiFormatter.LRI)https://github.com/project\(BidiFormatter.PDI)"
        XCTAssertTrue(formatted.contains(isolatedURL), "URL should be wrapped with LRI...PDI")
    }
    
    func testNumbersWrapping() {
        let text = "تم العثور على 42 نتيجة في النظام"
        let formatted = BidiFormatter.format(text)
        let isolatedNumber = "\(BidiFormatter.LRI)42\(BidiFormatter.PDI)"
        XCTAssertTrue(formatted.contains(isolatedNumber), "Numbers should be wrapped with LRI...PDI")
    }
    
    func testPureEnglishRemainsLTR() {
        let english = "This is a purely English sentence with no Arabic."
        let ratio = BidiFormatter.arabicRatio(english)
        XCTAssertEqual(ratio, 0.0)
        let direction = BidiFormatter.detectBaseDirection(english)
        XCTAssertEqual(direction, .ltr)
        
        let formatted = BidiFormatter.format(english)
        XCTAssertEqual(formatted, english, "Pure English should not be modified or wrapped in RLI")
    }
    
    func testPureArabicIsWrappedInRLI() {
        let arabic = "هذا نص عربي خالص لا يحتوي على كلمات إنجليزية"
        let ratio = BidiFormatter.arabicRatio(arabic)
        XCTAssertGreaterThan(ratio, 0.9)
        let direction = BidiFormatter.detectBaseDirection(arabic)
        XCTAssertEqual(direction, .rtl)
        
        let formatted = BidiFormatter.format(arabic)
        XCTAssertEqual(formatted, "\(BidiFormatter.RLI)\(arabic)\(BidiFormatter.PDI)")
    }
    
    func testEmptyAndWhitespaceInput() {
        XCTAssertEqual(BidiFormatter.format(""), "")
        XCTAssertEqual(BidiFormatter.format("   \n\n  "), "   \n\n  ")
    }
    
    func testManualDirectionOverride() {
        let text = "Mixed text كلمة عربية"
        let forcedLTR = BidiFormatter.format(text, forcedDirection: .ltr)
        XCTAssertFalse(forcedLTR.contains(BidiFormatter.RLI))
        
        let forcedRTL = BidiFormatter.format(text, forcedDirection: .rtl)
        XCTAssertTrue(forcedRTL.contains(BidiFormatter.RLI))
    }
    
    func testEmailStaysSingleIsolatedRun() {
        let text = "راسل user@example.com الآن"
        let formatted = BidiFormatter.format(text)
        let expected = "\(BidiFormatter.LRI)user@example.com\(BidiFormatter.PDI)"
        XCTAssertTrue(formatted.contains(expected), "Email should be one LRI...PDI run")
        XCTAssertFalse(formatted.contains("\(BidiFormatter.LRI)user\(BidiFormatter.PDI)@"),
                       "Email must not be split around @")
    }
    
    func testCRLFDoesNotEnterIsolate() {
        let text = "سطر عربي\r\nسطر ثانٍ"
        let formatted = BidiFormatter.format(text)
        XCTAssertTrue(formatted.contains("\(BidiFormatter.PDI)\r\n"), "CRLF must follow the closing PDI")
        XCTAssertFalse(formatted.contains("\r\(BidiFormatter.PDI)"), "Carriage return must not sit inside an isolate")
        XCTAssertEqual(BidiFormatter.format(formatted), formatted, "CRLF formatting should be idempotent")
    }
    
    func testFunctionCallStaysSingleIsolatedRun() {
        let text = "استدعِ foo(bar) الآن"
        let formatted = BidiFormatter.format(text)
        XCTAssertTrue(formatted.contains("\(BidiFormatter.LRI)foo(bar)\(BidiFormatter.PDI)"),
                      "Function call should be one LRI...PDI run")
    }
    
    func testNewEdgeCasesAreIdempotent() {
        let cases = [
            "راسل user@example.com الآن",
            "استدعِ foo(bar) الآن",
            "سطر عربي\r\nسطر ثانٍ"
        ]
        for text in cases {
            let once = BidiFormatter.format(text)
            XCTAssertEqual(BidiFormatter.format(once), once, "Idempotence failed for: \(text)")
        }
    }
    
    func testCodeFenceBlockIsUnchanged() {
        let text = "```\nlet x = \"نص عربي\"\n```"
        XCTAssertEqual(BidiFormatter.format(text), text, "Fenced code must not be formatted")
    }
    
    func testCodeFenceWithSurroundingArabic() {
        let text = "مقدمة\n```swift\nlet x = 1\n```\nنهاية"
        let formatted = BidiFormatter.format(text)
        XCTAssertTrue(formatted.contains("```swift\nlet x = 1\n```"), "Fence content stays intact")
        XCTAssertTrue(formatted.hasPrefix(BidiFormatter.RLI), "Surrounding Arabic is still RTL")
        XCTAssertEqual(BidiFormatter.format(formatted), formatted, "Fence formatting is idempotent")
    }
    
    func testStripBiDiControls() {
        let formatted = BidiFormatter.format("نص عربي مع English")
        let stripped = BidiFormatter.cleanBiDiControls(formatted)
        XCTAssertFalse(stripped.contains(BidiFormatter.RLI))
        XCTAssertFalse(stripped.contains(BidiFormatter.LRI))
        XCTAssertFalse(stripped.contains(BidiFormatter.PDI))
        XCTAssertTrue(stripped.contains("English"))
    }
}
#endif
