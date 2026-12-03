import CoreGraphics
import Foundation

public enum DominantColorExtractor {
    public static func extract(from image: CGImage, sampleSize: Int = 64, maximumColors: Int = 5) -> [ColorFact] {
        var pixels = [UInt8](repeating: 0, count: sampleSize * sampleSize * 4)
        pixels.withUnsafeMutableBytes { buffer in
            guard let baseAddress = buffer.baseAddress,
                  let context = CGContext(
                      data: baseAddress,
                      width: sampleSize,
                      height: sampleSize,
                      bitsPerComponent: 8,
                      bytesPerRow: sampleSize * 4,
                      space: CGColorSpaceCreateDeviceRGB(),
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                  ) else { return }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: sampleSize, height: sampleSize))
        }

        var counts: [UInt32: Int] = [:]
        var total = 0
        for index in stride(from: 0, to: pixels.count, by: 4) {
            let alpha = pixels[index + 3]
            guard alpha > 32 else { continue }
            let red = UInt32(pixels[index] >> 3)
            let green = UInt32(pixels[index + 1] >> 3)
            let blue = UInt32(pixels[index + 2] >> 3)
            let key = (red << 10) | (green << 5) | blue
            counts[key, default: 0] += 1
            total += 1
        }
        guard total > 0 else { return [] }
        return counts.sorted { $0.value > $1.value }.prefix(maximumColors).map { key, count in
            let red = Int((key >> 10) & 31) * 255 / 31
            let green = Int((key >> 5) & 31) * 255 / 31
            let blue = Int(key & 31) * 255 / 31
            let hex = String(format: "#%02X%02X%02X", red, green, blue)
            return ColorFact(
                hex: hex,
                proportion: Double(count) / Double(total),
                approximateName: approximateColorName(red: red, green: green, blue: blue)
            )
        }
    }

    private static func approximateColorName(red: Int, green: Int, blue: Int) -> String {
        let maximum = max(red, green, blue)
        let minimum = min(red, green, blue)
        if maximum - minimum < 24 {
            if maximum > 224 { return "white" }
            if maximum < 36 { return "black" }
            return "gray"
        }
        if red > green * 3 / 2 && red > blue * 3 / 2 { return red > 180 ? "red" : "dark red" }
        if green > red * 4 / 3 && green > blue * 4 / 3 { return green > 170 ? "green" : "dark green" }
        if blue > red * 4 / 3 && blue > green * 4 / 3 { return blue > 170 ? "blue" : "dark blue" }
        if red > 170 && green > 140 && blue < 120 { return "yellow" }
        if red > 150 && blue > 140 && green < 130 { return "purple" }
        if red > 170 && green > 90 && blue < 100 { return "orange" }
        if green > 130 && blue > 130 && red < 120 { return "cyan" }
        return "mixed"
    }
}
