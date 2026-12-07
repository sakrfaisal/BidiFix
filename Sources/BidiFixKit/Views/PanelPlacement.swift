import AppKit

/// Shared placement logic for the floating panels: near the cursor, fully
/// inside the visible frame of the screen under the mouse.
@MainActor
public enum PanelPlacement {
    public static func nearCursor(_ panel: NSPanel) {
        let mouse = NSEvent.mouseLocation
        let panelSize = panel.frame.size

        let targetScreen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first

        guard let screen = targetScreen else {
            panel.center()
            return
        }

        let visibleFrame = screen.visibleFrame

        var originX = mouse.x + 12
        var originY = mouse.y - panelSize.height - 12

        if originX + panelSize.width > visibleFrame.maxX {
            originX = mouse.x - panelSize.width - 12
        }
        if originX < visibleFrame.minX {
            originX = visibleFrame.minX + 10
        }
        if originY < visibleFrame.minY {
            originY = mouse.y + 12
        }
        if originY + panelSize.height > visibleFrame.maxY {
            originY = visibleFrame.maxY - panelSize.height - 10
        }

        panel.setFrameOrigin(NSPoint(x: originX, y: originY))
    }
}
