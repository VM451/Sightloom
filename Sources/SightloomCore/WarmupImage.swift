import AppKit
import CoreGraphics
import Foundation

enum WarmupImage {
    static func make() -> CGImage? {
        let width = 896
        let height = 600
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        context.setFillColor(CGColor(red: 0.96, green: 0.96, blue: 0.97, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 180, y: 80, width: 650, height: 450))
        context.setStrokeColor(CGColor(red: 0.75, green: 0.75, blue: 0.78, alpha: 1))
        context.stroke(CGRect(x: 180, y: 80, width: 650, height: 450))
        context.setFillColor(CGColor(red: 0.1, green: 0.35, blue: 0.85, alpha: 1))
        context.fill(CGRect(x: 640, y: 110, width: 150, height: 38))

        let graphicsContext = NSGraphicsContext(cgContext: context, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphicsContext
        let titleAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.boldSystemFont(ofSize: 24),
            .foregroundColor: NSColor.black
        ]
        let bodyAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 15),
            .foregroundColor: NSColor.darkGray
        ]
        let buttonAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.boldSystemFont(ofSize: 14),
            .foregroundColor: NSColor.white
        ]
        NSString(string: "Settings").draw(at: NSPoint(x: 210, y: 470), withAttributes: titleAttributes)
        NSString(string: "Notifications").draw(at: NSPoint(x: 210, y: 420), withAttributes: bodyAttributes)
        NSString(string: "Allow Notifications").draw(at: NSPoint(x: 210, y: 380), withAttributes: bodyAttributes)
        NSString(string: "Show Previews").draw(at: NSPoint(x: 210, y: 340), withAttributes: bodyAttributes)
        NSString(string: "Save Changes").draw(at: NSPoint(x: 662, y: 122), withAttributes: buttonAttributes)
        NSGraphicsContext.restoreGraphicsState()
        return context.makeImage()
    }
}
