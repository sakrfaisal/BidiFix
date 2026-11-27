// Renders a reproducible comparison using the actual BidiFormatter implementation.
import AppKit

@main
struct RenderDemo {
    static func main() throws {
        guard CommandLine.arguments.count == 2 else {
            fatalError("Usage: render-demo <output.png>")
        }
        let sample = """
        SwiftUI: هذا التطبيق يعالج اتجاه النص العربي والإنجليزي.
        افتح الملف /usr/local/bin ثم انسخ الرقم 123.
        Docs: يمكنك زيارة https://example.com للمزيد من المعلومات.
        """
        let formatted = BidiFormatter.format(sample)
        precondition(BidiFormatter.cleanBiDiControls(formatted) == sample)
        precondition(BidiFormatter.detectBaseDirection(sample) == .rtl)

        let size = NSSize(width: 1200, height: 750)
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil,
                                     pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
                                     bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        let ink = NSColor(srgbRed: 0.09, green: 0.15, blue: 0.23, alpha: 1)
        let secondary = NSColor(srgbRed: 0.31, green: 0.37, blue: 0.46, alpha: 1)
        let accent = NSColor(srgbRed: 0.05, green: 0.43, blue: 0.40, alpha: 1)
        let border = NSColor(srgbRed: 0.84, green: 0.88, blue: 0.91, alpha: 1)
        NSColor(srgbRed: 0.95, green: 0.97, blue: 0.98, alpha: 1).setFill()
        NSBezierPath(rect: NSRect(origin: .zero, size: size)).fill()

        func draw(_ text: String, _ rect: NSRect, font: NSFont, color: NSColor,
                  rtl: Bool = false, spacing: CGFloat = 0) {
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = rtl ? .right : .left
            paragraph.baseWritingDirection = rtl ? .rightToLeft : .leftToRight
            paragraph.lineSpacing = spacing
            NSAttributedString(string: text, attributes: [
                .font: font, .foregroundColor: color, .paragraphStyle: paragraph
            ]).draw(with: rect, options: [.usesLineFragmentOrigin, .usesFontLeading])
        }
        draw("BidiFix", NSRect(x: 56, y: 654, width: 1088, height: 60),
             font: .systemFont(ofSize: 48, weight: .bold), color: ink)
        draw("Mixed Arabic + English, in the intended reading order.", NSRect(x: 58, y: 616, width: 1080, height: 32),
             font: .systemFont(ofSize: 23), color: secondary)

        func card(y: CGFloat, title: String, note: String, content: String, rtl: Bool) {
            let rect = NSRect(x: 56, y: y, width: 1088, height: 237)
            let path = NSBezierPath(roundedRect: rect, xRadius: 20, yRadius: 20)
            NSColor.white.setFill()
            path.fill()
            border.setStroke()
            path.lineWidth = 1.5
            path.stroke()
            draw(title, NSRect(x: 82, y: y + 187, width: 1030, height: 34),
                 font: .systemFont(ofSize: 25, weight: .semibold), color: rtl ? accent : ink)
            draw(note, NSRect(x: 82, y: y + 152, width: 1030, height: 28),
                 font: .systemFont(ofSize: 18), color: secondary)
            draw(content, NSRect(x: 82, y: y + 21, width: 1030, height: 121),
                 font: .systemFont(ofSize: 28), color: ink, rtl: rtl, spacing: 8)
        }
        card(y: 347, title: "BEFORE  /  Unformatted text", note: "Displayed in a left-to-right text area.",
             content: sample, rtl: false)
        card(y: 90, title: "AFTER  /  BidiFix", note: "Actual formatter output • right-to-left preview",
             content: formatted, rtl: true)
        draw("Real Unicode formatting • Original visible characters retained • Offline rendering",
             NSRect(x: 58, y: 34, width: 1080, height: 32),
             font: .systemFont(ofSize: 19, weight: .medium), color: secondary)
        NSGraphicsContext.restoreGraphicsState()
        guard let png = bitmap.representation(using: .png, properties: [:]) else {
            fatalError("Could not encode image")
        }
        try png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
    }
}
