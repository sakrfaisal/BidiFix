import AppKit

extension NSImage {
    /// Vector template image for the macOS menu bar matching the BidiFix application icon (ض⇄A).
    public static var menuBarIcon: NSImage {
        let width: CGFloat = 24
        let height: CGFloat = 18
        
        let img = NSImage(size: NSSize(width: width, height: height), flipped: false) { rect in
            // Outer squircle matching the app icon
            let strokeRect = NSRect(x: 0.8, y: 0.8, width: width - 1.6, height: height - 1.6)
            let path = NSBezierPath(roundedRect: strokeRect, xRadius: 4.0, yRadius: 4.0)
            path.lineWidth = 1.3
            NSColor.black.setStroke()
            path.stroke()
            
            // Centered "ض⇄A" text
            let pStyle = NSMutableParagraphStyle()
            pStyle.alignment = .center
            
            let font = NSFont.systemFont(ofSize: 8.5, weight: .bold)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: NSColor.black,
                .paragraphStyle: pStyle
            ]
            
            let attrStr = NSAttributedString(string: "ض⇄A", attributes: attrs)
            let strSize = attrStr.size()
            let textRect = NSRect(
                x: 0,
                y: (height - strSize.height) / 2 - 0.5,
                width: width,
                height: strSize.height
            )
            attrStr.draw(in: textRect)
            return true
        }
        
        img.isTemplate = true
        return img
    }
}
