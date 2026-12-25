import XCTest
import AppKit
@testable import MBARCore

final class NativeIconQualityTests: XCTestCase {
    func image(_ color: NSColor, rect: NSRect = NSRect(x: 8, y: 10, width: 20, height: 18)) -> CGImage {
        let image = NSImage(size: NSSize(width: 44, height: 40), flipped: false) { _ in
            color.setFill(); rect.fill(); return true
        }
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil)!
    }
    func testWhiteTransparentNativeGlyphIsVisibleAndBecomesTemplate() throws {
        let prepared = try XCTUnwrap(NativeIconQuality.prepare(image(.white)))
        XCTAssertEqual(prepared.mode, .template)
        XCTAssertLessThan(prepared.image.width, 44)
        XCTAssertLessThan(prepared.image.height, 40)
    }
    func testColorNativeGlyphPreservesItsColor() throws {
        XCTAssertEqual(try XCTUnwrap(NativeIconQuality.prepare(image(.systemYellow))).mode, .original)
    }
    func testLiveBitmapMatchesSnapshotDimensionsAndDetectsFinePixelAndScaleChanges() throws {
        let size = CGSize(width: 22, height: 20)
        func marked(_ shade: CGFloat) -> CGImage {
            let context = CGContext(data: nil, width: 44, height: 40, bitsPerComponent: 8, bytesPerRow: 176,
                                    space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
            context.fill(CGRect(x: 8, y: 3, width: 20, height: 18))
            context.setFillColor(red: 1, green: shade, blue: 0, alpha: 1)
            context.fill(CGRect(x: 12, y: 5, width: 1, height: 1))
            return context.makeImage()!
        }
        let first = try XCTUnwrap(NativeIconQuality.bitmap(marked(0), sourcePointSize: size))
        let saved = try XCTUnwrap(first.snapshot())
        XCTAssertEqual(first.mode, .original)
        XCTAssertEqual(saved.mode, first.mode)
        XCTAssertEqual(saved.image.width, first.image.width)
        XCTAssertEqual(saved.image.height, first.image.height)
        XCTAssertEqual(first.pointSize, CGSize(width: 11, height: 10))
        XCTAssertEqual(saved.pointSize, first.pointSize)
        XCTAssertEqual(first, NativeIconQuality.bitmap(marked(0), sourcePointSize: size))
        XCTAssertNotEqual(first, NativeIconQuality.bitmap(marked(0.5), sourcePointSize: size))
        XCTAssertNotEqual(first, NativeIconQuality.bitmap(marked(0), sourcePointSize: CGSize(width: 44, height: 40)))
    }
    func testBlankClippedOpaqueAndFadedFramesAreRejected() {
        XCTAssertNil(NativeIconQuality.prepare(image(.clear)))
        XCTAssertNil(NativeIconQuality.prepare(image(.white, rect: NSRect(x: 0, y: 0, width: 44, height: 40))))
        XCTAssertNil(NativeIconQuality.prepare(image(.white, rect: NSRect(x: 0, y: 10, width: 20, height: 18))))
        XCTAssertNil(NativeIconQuality.prepare(image(NSColor.white.withAlphaComponent(0.2))))
    }
}
