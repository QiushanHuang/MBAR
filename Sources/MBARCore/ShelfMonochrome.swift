import CoreGraphics

/// Convert original-color art only when the user explicitly chooses a single
/// palette. Alpha-only templates use their original mask without this pass.
public enum ShelfMonochrome {
    public static func mask(for image: CGImage) -> CGImage? {
        let width = image.width, height = image.height
        guard width > 0, height > 0, width <= 2048, height <= 2048, width * height <= 512 * 1024,
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue),
              let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let end = width * height * 4
        var transparent = 0, coverage = 0, sum = 0
        var minLight = 255, maxLight = 0
        func light(_ i: Int) -> Int {
            let y = Int(pixels[i]) * 54 + Int(pixels[i + 1]) * 183 + Int(pixels[i + 2]) * 19
            return min(255, y / max(1, Int(pixels[i + 3])))
        }
        for i in stride(from: 0, to: end, by: 4) {
            let alpha = Int(pixels[i + 3])
            if alpha < 16 { transparent += 1 }
            guard alpha >= 48 else { continue }
            let value = light(i)
            minLight = min(minLight, value)
            maxLight = max(maxLight, value)
            coverage += alpha
            sum += value * alpha
        }
        guard coverage > 0 else { return nil }
        let span = maxLight - minLight
        let opaqueCanvas = transparent * 100 < width * height
        // On JPEG-like canvases remove the dominant background. For icons with
        // transparent margins keep the primary ink solid and secondary details
        // faint but visible. A one-ink image retains its exact original alpha.
        let majorityDark = sum * 2 < (minLight + maxLight) * coverage
        let invert = opaqueCanvas ? !majorityDark : majorityDark
        if span > 24 {
            for i in stride(from: 0, to: end, by: 4) {
                let value = min(maxLight, max(minLight, light(i)))
                let strength = invert ? maxLight - value : value - minLight
                let floor = opaqueCanvas ? 0 : 56
                let factor = floor + (255 - floor) * strength / span
                pixels[i + 3] = UInt8((Int(pixels[i + 3]) * factor + 127) / 255)
                pixels[i] = 0
                pixels[i + 1] = 0
                pixels[i + 2] = 0
            }
        }
        return context.makeImage()
    }
}
