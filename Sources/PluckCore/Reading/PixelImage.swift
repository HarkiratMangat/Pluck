import Accelerate
import CoreGraphics
import simd

/// Tightly packed BGRA pixels, the only image form the models see.
public struct PixelImage {
    public let width: Int
    public let height: Int
    var pixels: [UInt8]
    var rowBytes: Int { width * 4 }

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
        pixels = [UInt8](repeating: 0, count: width * height * 4)
    }

    /// Turned by half a circle.
    var turnedRound: PixelImage {
        var result = PixelImage(width: width, height: height)
        pixels.withUnsafeBytes { from in
            result.pixels.withUnsafeMutableBytes { to in
                let (a, b) = (from.bindMemory(to: UInt32.self), to.bindMemory(to: UInt32.self)), last = width * height - 1
                for i in 0...last { b[last - i] = a[i] }
            }
        }
        return result
    }

    public init?(_ image: CGImage) {
        guard image.width > 0, image.height > 0 else { return nil }
        self.init(width: image.width, height: image.height)
        if take(from: image) { return }
        let (w, h, stride) = (width, height, rowBytes)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: stride,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
            else { return false }
            let bounds = CGRect(x: 0, y: 0, width: w, height: h)
            // Transparent images are read as they would look on a white page.
            context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            context.fill(bounds)
            context.draw(image, in: bounds)
            return true
        }
        guard drawn else { return nil }
    }

    /// A page that Pluck drew itself lies in memory as it is needed here. macOS would keep a second copy of it to draw it once more, for as
    /// long as it pleases: 22 MB for every page of a document.
    private mutating func take(from image: CGImage) -> Bool {
        let layout = CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard image.bitsPerComponent == 8, image.bitsPerPixel == 32, image.bitmapInfo.rawValue == layout, image.decode == nil, image.colorSpace?.name == CGColorSpace.sRGB else { return false }
        let (h, stride, from) = (height, rowBytes, image.bytesPerRow)
        return autoreleasepool {
            guard let data = image.dataProvider?.data, CFDataGetLength(data) >= from * (h - 1) + stride, let source = CFDataGetBytePtr(data) else { return false }
            pixels.withUnsafeMutableBytes { to in
                for y in 0..<h { memcpy(to.baseAddress! + y * stride, source + y * from, stride) }
                // What is skipped there says here that nothing shows through.
                let words = to.bindMemory(to: UInt32.self)
                for i in words.indices { words[i] |= 0xFF00_0000 }
            }
            return true
        }
    }

    /// The same image on a larger sheet, coloured like its most common edge pixel.
    func padded(by margin: Int) -> PixelImage {
        var counts: [UInt32: Int] = [:]
        return pixels.withUnsafeBytes { src -> PixelImage in
            func pixel(_ x: Int, _ y: Int) -> UInt32 { src.loadUnaligned(fromByteOffset: y * rowBytes + x * 4, as: UInt32.self) }
            for x in 0..<width { counts[pixel(x, 0), default: 0] += 1; counts[pixel(x, height - 1), default: 0] += 1 }
            for y in 0..<height { counts[pixel(0, y), default: 0] += 1; counts[pixel(width - 1, y), default: 0] += 1 }
            var paper = counts.max { ($0.value, $0.key) < ($1.value, $1.key) }!.key
            var out = PixelImage(width: width + margin * 2, height: height + margin * 2)
            let stride = out.rowBytes
            out.pixels.withUnsafeMutableBytes { dst in
                memset_pattern4(dst.baseAddress!, &paper, dst.count)
                for y in 0..<height { memcpy(dst.baseAddress! + (y + margin) * stride + margin * 4, src.baseAddress! + y * rowBytes, rowBytes) }
            }
            return out
        }
    }

    /// A region that may reach beyond the image, whose edge then goes on.
    func cut(_ x: Int, _ y: Int, _ w: Int, _ h: Int) -> PixelImage {
        var out = PixelImage(width: w, height: h)
        pixels.withUnsafeBytes { from in
            out.pixels.withUnsafeMutableBytes { to in
                let (a, b) = (from.bindMemory(to: UInt32.self), to.bindMemory(to: UInt32.self))
                for j in 0..<h {
                    let row = min(max(y + j, 0), height - 1) * width
                    for i in 0..<w { b[j * w + i] = a[row + min(max(x + i, 0), width - 1)] }
                }
            }
        }
        return out
    }

    /// Crops an axis-aligned region and resamples it in one pass.
    func resampled(_ rect: (x: Int, y: Int, w: Int, h: Int), to size: (w: Int, h: Int)) -> PixelImage {
        var out = PixelImage(width: size.w, height: size.h)
        let outStride = out.rowBytes
        let inStride = rowBytes
        pixels.withUnsafeBytes { src in
            out.pixels.withUnsafeMutableBytes { dst in
                let base = src.baseAddress! + rect.y * inStride + rect.x * 4
                if rect.w == size.w, rect.h == size.h {
                    for row in 0..<size.h {
                        memcpy(dst.baseAddress! + row * outStride, base + row * inStride, outStride)
                    }
                    return
                }
                var from = vImage_Buffer(data: UnsafeMutableRawPointer(mutating: base), height: vImagePixelCount(rect.h),
                                         width: vImagePixelCount(rect.w), rowBytes: inStride)
                var to = vImage_Buffer(data: dst.baseAddress!, height: vImagePixelCount(size.h),
                                       width: vImagePixelCount(size.w), rowBytes: outStride)
                vImageScale_ARGB8888(&from, &to, nil, vImage_Flags(kvImageEdgeExtend))
            }
        }
        return out
    }

    /// Samples a rotated rectangle into an upright one. `right` and `down` are unit vectors in image space.
    func sampled(origin: SIMD2<Float>, right: SIMD2<Float>, down: SIMD2<Float>, size: (w: Float, h: Float),
                 to target: (w: Int, h: Int)) -> PixelImage {
        var out = PixelImage(width: target.w, height: target.h)
        let (sx, sy) = (size.w / Float(target.w), size.h / Float(target.h))
        let stride = rowBytes
        let limit = SIMD2<Float>(Float(width - 1), Float(height - 1))
        pixels.withUnsafeBufferPointer { src in
            out.pixels.withUnsafeMutableBufferPointer { dst in
                var o = 0
                for y in 0..<target.h {
                    for x in 0..<target.w {
                        var p = origin + right * ((Float(x) + 0.5) * sx) + down * ((Float(y) + 0.5) * sy) - 0.5
                        p = simd_clamp(p, .zero, limit)
                        let (x0, y0) = (Int(p.x), Int(p.y))
                        let (x1, y1) = (min(x0 + 1, width - 1), min(y0 + 1, height - 1))
                        let (fx, fy) = (p.x - Float(x0), p.y - Float(y0))
                        for c in 0..<4 {
                            let a = Float(src[y0 * stride + x0 * 4 + c]), b = Float(src[y0 * stride + x1 * 4 + c])
                            let d = Float(src[y1 * stride + x0 * 4 + c]), e = Float(src[y1 * stride + x1 * 4 + c])
                            dst[o + c] = UInt8((a + (b - a) * fx) * (1 - fy) + (d + (e - d) * fx) * fy + 0.5)
                        }
                        o += 4
                    }
                }
            }
        }
        return out
    }

    /// Writes normalised planar BGR floats into `out`, which may be wider than the image (the rest stays zero).
    func writePlanar(into out: UnsafeMutablePointer<Float>, planeWidth: Int, planeHeight: Int,
                     mean: (Float, Float, Float), std: (Float, Float, Float)) {
        let plane = planeWidth * planeHeight
        let tables = [(mean.0, std.0), (mean.1, std.1), (mean.2, std.2)].map { m, s in
            (0..<256).map { (Float($0) / 255 - m) / s }
        }
        pixels.withUnsafeBufferPointer { src in
            for c in 0..<3 {
                tables[c].withUnsafeBufferPointer { table in
                    for y in 0..<height {
                        var p = src.baseAddress! + y * rowBytes + c
                        let row = out + c * plane + y * planeWidth
                        for x in 0..<width {
                            row[x] = table[Int(p.pointee)]
                            p += 4
                        }
                    }
                }
            }
        }
    }

    /// Writes how much ink each pixel has, from 0 for the paper to 1, whichever of the two is darker.
    func writeInk(into out: UnsafeMutablePointer<Float>, planeWidth: Int) {
        var grey = [UInt8](repeating: 0, count: width * height), counts = [Int](repeating: 0, count: 256)
        pixels.withUnsafeBufferPointer { src in
            for i in grey.indices {
                let p = src.baseAddress! + i * 4
                grey[i] = UInt8((Int(p[0]) * 29 + Int(p[1]) * 150 + Int(p[2]) * 77) >> 8)
                counts[Int(grey[i])] += 1
            }
        }
        func level(_ share: Double) -> Int {
            var seen = 0
            return counts.indices.first { seen += counts[$0]; return Double(seen) > share * Double(grey.count) } ?? 255
        }
        let isDark = level(0.5) < 100
        let paper = Float(isDark ? level(0.10) : level(0.90)), ink = Float(isDark ? level(0.97) : level(0.03))
        // What little there is on a faint line counts in full, but the grain of an empty one doesn't.
        let range = isDark ? max(ink - paper, 40) : min(ink - paper, -40)
        let table = (0..<256).map { max(0, min(1, (Float($0) - paper) / range)) }
        for y in 0..<height { for x in 0..<width { out[y * planeWidth + x] = table[Int(grey[y * width + x])] } }
    }

    /// Which pixel columns hold nothing but background.
    func blankColumns() -> [Bool] {
        var lo = [UInt8](repeating: 255, count: width), hi = [UInt8](repeating: 0, count: width)
        pixels.withUnsafeBufferPointer { src in
            // The outer rows can catch a neighbouring line or an underline, so they do not count.
            for y in (height / 8)..<(height - height / 8) {
                var p = src.baseAddress! + y * rowBytes + 1
                for x in 0..<width { lo[x] = min(lo[x], p.pointee); hi[x] = max(hi[x], p.pointee); p += 4 }
            }
        }
        let contrast = Int(hi.max() ?? 0) - Int(lo.min() ?? 0)
        return (0..<width).map { (Int(hi[$0]) - Int(lo[$0])) * 5 < contrast }
    }
}
