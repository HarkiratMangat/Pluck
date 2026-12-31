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
