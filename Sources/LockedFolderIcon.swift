import AppKit
import UniformTypeIdentifiers

enum LockedFolderIcon {
    // Keep the real file type so Finder still hands the image to DiskImageMounter.
    static func apply(to url: URL) throws {
        let workspace = NSWorkspace.shared
        let folder = workspace.icon(for: .folder)
        let icon = NSImage(size: NSSize(width: 512, height: 512), flipped: false) { bounds in
            folder.draw(in: bounds)
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            let ink = NSColor(srgbRed: 0.09, green: 0.16, blue: 0.27, alpha: 1)
            let shackle = NSBezierPath(roundedRect: NSRect(x: 316, y: 86, width: 122, height: 167),
                                       xRadius: 61, yRadius: 61)
            NSColor.white.setStroke()
            shackle.lineWidth = 52
            shackle.stroke()
            ink.setStroke()
            shackle.lineWidth = 32
            shackle.stroke()

            let body = NSBezierPath(roundedRect: NSRect(x: 269, y: 20, width: 216, height: 167),
                                    xRadius: 32, yRadius: 32)
            body.lineWidth = 16
            body.stroke()
            let gold = NSColor(srgbRed: 1, green: 0.62, blue: 0.03, alpha: 1)
            let highlight = NSColor(srgbRed: 1, green: 0.91, blue: 0.37, alpha: 1)
            NSGradient(starting: gold, ending: highlight)?.draw(in: body, angle: 90)
            ink.setFill()
            NSBezierPath(ovalIn: NSRect(x: 349, y: 92, width: 56, height: 56)).fill()
            NSBezierPath(roundedRect: NSRect(x: 362, y: 56, width: 30, height: 60),
                         xRadius: 15, yRadius: 15).fill()
            return true
        }
        guard workspace.setIcon(icon, forFile: url.path, options: []) else {
            throw LockError("Finder couldn’t save a custom icon here. Try a local Mac folder.")
        }
        try FileManager.default.setAttributes([.extensionHidden: true], ofItemAtPath: url.path)
    }
}
