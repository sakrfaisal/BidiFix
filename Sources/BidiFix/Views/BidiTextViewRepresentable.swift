import AppKit
import SwiftUI
import BidiFixCore

/// SwiftUI wrapper around NSTextView with support for bidirectional writing direction, selectable text, and dynamic font sizes.
public struct BidiTextViewRepresentable: NSViewRepresentable {
    public let text: String
    public let baseDirection: BidiFormatter.Direction
    public let fontSize: CGFloat
    
    public init(text: String, baseDirection: BidiFormatter.Direction, fontSize: CGFloat) {
        self.text = text
        self.baseDirection = baseDirection
        self.fontSize = fontSize
    }
    
    public func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        
        let textView = NSTextView()
        textView.isEditable = false
        textView.isSelectable = true
        textView.drawsBackground = false
        textView.isRichText = false
        textView.importsGraphics = false
        textView.textContainerInset = NSSize(width: 8, height: 8)
        
        // Setup text container for automatic wrapping
        if let container = textView.textContainer {
            container.widthTracksTextView = true
            container.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        }
        
        textView.isHorizontallyResizable = false
        textView.isVerticallyResizable = true
        textView.autoresizingMask = [.width]
        
        scrollView.documentView = textView
        return scrollView
    }
    
    public func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else { return }
        
        let font = NSFont.systemFont(ofSize: fontSize, weight: .regular)
        let paragraphStyle = NSMutableParagraphStyle()
        
        if baseDirection == .rtl {
            paragraphStyle.baseWritingDirection = .rightToLeft
            paragraphStyle.alignment = .right
        } else {
            paragraphStyle.baseWritingDirection = .leftToRight
            paragraphStyle.alignment = .left
        }
        paragraphStyle.lineSpacing = 4.0
        
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .paragraphStyle: paragraphStyle,
            .foregroundColor: NSColor.labelColor
        ]
        
        let attrString = NSAttributedString(string: text, attributes: attributes)
        textView.textStorage?.setAttributedString(attrString)
        
        textView.baseWritingDirection = baseDirection == .rtl ? .rightToLeft : .leftToRight
        textView.alignment = baseDirection == .rtl ? .right : .left
    }
}
