import CoreGraphics
import simd

/// A found run of text: a rectangle in image pixels that may be rotated.
struct TextBox {
    var center: SIMD2<Float>
    var width: Float
    var height: Float
    /// Radians, clockwise in image space. Zero for the overwhelmingly common upright case.
    var angle: Float
    var score: Float

    var right: SIMD2<Float> { [cos(angle), sin(angle)] }
    var down: SIMD2<Float> { [-sin(angle), cos(angle)] }

    var bounds: CGRect {
        let e = abs(right) * (width / 2) + abs(down) * (height / 2)
        return CGRect(x: CGFloat(center.x - e.x), y: CGFloat(center.y - e.y), width: CGFloat(e.x * 2), height: CGFloat(e.y * 2))
    }
}

/// Finds where the text is. The network returns a probability per pixel; everything after that is geometry.
final class Detector {
    private let session: Session
    private let threshold: Float = 0.2
    private let boxThreshold: Float = 0.45
    private let unclip: Float = 1.4

    init(path: String, threads: Int) throws { session = try Session(path: path, threads: threads) }

    func detect(_ image: PixelImage, scale: Float) throws -> [TextBox] {
        let w = max(32, Int((Float(image.width) * scale / 32).rounded()) * 32)
        let h = max(32, Int((Float(image.height) * scale / 32).rounded()) * 32)
        let resized = image.resampled((0, 0, image.width, image.height), to: (w, h))
        var input = [Float](repeating: 0, count: 3 * w * h)
        input.withUnsafeMutableBufferPointer {
            resized.writePlanar(into: $0.baseAddress!, planeWidth: w, planeHeight: h,
                                mean: (0.485, 0.456, 0.406), std: (0.229, 0.224, 0.225))
        }
        let boxes = try session.run(&input, shape: [1, 3, Int64(h), Int64(w)]) { map, dims in
            self.boxes(in: map, width: dims[dims.count - 1], height: dims[dims.count - 2])
        }
        let (sx, sy) = (Float(image.width) / Float(w), Float(image.height) / Float(h))
        return boxes.map { box in
            var b = box
            b.center *= SIMD2(sx, sy)
            // The two axis scales differ by at most a rounding step, so treat them as one for rotated boxes.
            b.width *= box.angle == 0 ? sx : (sx + sy) / 2
            b.height *= box.angle == 0 ? sy : (sx + sy) / 2
            return b
        }
    }

    // MARK: Probability map to boxes

    private struct Run { var y: Int32; var x0: Int32; var x1: Int32; var label: Int32 }

    private func boxes(in map: UnsafePointer<Float>, width: Int, height: Int) -> [TextBox] {
        // Connected components over horizontal runs: far fewer items than pixels.
        var runs: [Run] = []
        var parent: [Int32] = []
        func find(_ i: Int32) -> Int32 {
            var i = i
            while parent[Int(i)] != i { parent[Int(i)] = parent[Int(parent[Int(i)])]; i = parent[Int(i)] }
            return i
        }
        var previous = 0..<0
        for y in 0..<height {
            let row = map + y * width
            let start = runs.count
            var x = 0
            var p = previous.lowerBound
            while x < width {
                if row[x] <= threshold { x += 1; continue }
                let x0 = x
                while x < width, row[x] > threshold { x += 1 }
                var label: Int32 = -1
                while p < previous.upperBound, runs[p].x1 < x0 { p += 1 }
                var q = p
                while q < previous.upperBound, Int(runs[q].x0) <= x {
                    let other = find(runs[q].label)
                    if label < 0 { label = other } else if label != other { parent[Int(max(label, other))] = min(label, other); label = min(label, other) }
                    q += 1
                }
                if label < 0 { label = Int32(parent.count); parent.append(label) }
                runs.append(Run(y: Int32(y), x0: Int32(x0), x1: Int32(x), label: label))
            }
            previous = start..<runs.count
        }

        var groups: [Int32: [Run]] = [:]
        for run in runs { groups[find(run.label), default: []].append(run) }

        var result: [TextBox] = []
        for group in groups.values {
            var sum: Float = 0, count = 0
            var lo = SIMD2<Float>(.infinity, .infinity), hi = -lo
            for run in group {
                let row = map + Int(run.y) * width
                for x in Int(run.x0)..<Int(run.x1) { sum += row[x] }
                count += Int(run.x1 - run.x0)
                lo = simd_min(lo, [Float(run.x0), Float(run.y)])
                hi = simd_max(hi, [Float(run.x1), Float(run.y + 1)])
            }
            let size = hi - lo
            let score = sum / Float(count)
            guard score > boxThreshold, min(size.x, size.y) >= 2, count >= 6 else { continue }

            var box = TextBox(center: (lo + hi) / 2, width: size.x, height: size.y, angle: 0, score: score)
            // A tilted line fills little of its upright bounds. Only then is the rotated fit worth doing.
            if Float(count) < size.x * size.y * 0.72, max(size.x, size.y) > 24, let tilted = Self.minimumRectangle(of: group) {
                var angle = tilted.angle
                var (w, h) = (tilted.width, tilted.height)
                if angle > .pi / 4 { angle -= .pi / 2; swap(&w, &h) }
                if abs(angle) > 0.035, w * h < size.x * size.y * 0.85 {
                    box = TextBox(center: tilted.center, width: w, height: h, angle: angle, score: score)
                }
            }
            // The network is trained to predict shrunken boxes; this grows them back to the full glyph height.
            let grow = box.width * box.height * unclip / (2 * (box.width + box.height))
            box.width += 2 * grow
            box.height += 2 * grow
            result.append(box)
        }
        return result
    }

    private static func minimumRectangle(of runs: [Run]) -> TextBox? {
        var points: [SIMD2<Float>] = []
        points.reserveCapacity(runs.count * 4)
        for r in runs {
            for y in [Float(r.y), Float(r.y + 1)] { points.append([Float(r.x0), y]); points.append([Float(r.x1), y]) }
        }
        points.sort { $0.x != $1.x ? $0.x < $1.x : $0.y < $1.y }
        func half(_ sequence: some Sequence<SIMD2<Float>>) -> [SIMD2<Float>] {
            var hull: [SIMD2<Float>] = []
            for p in sequence {
                while hull.count >= 2 {
                    let a = hull[hull.count - 1] - hull[hull.count - 2], b = p - hull[hull.count - 1]
                    if a.x * b.y - a.y * b.x > 0 { break }
                    hull.removeLast()
                }
                hull.append(p)
            }
            hull.removeLast()
            return hull
        }
        let hull = half(points) + half(points.reversed())
        guard hull.count >= 3 else { return nil }

        var best: (area: Float, box: TextBox)?
        for i in hull.indices {
            let edge = hull[(i + 1) % hull.count] - hull[i]
            guard simd_length(edge) > 0 else { continue }
            var angle = atan2(edge.y, edge.x).truncatingRemainder(dividingBy: .pi / 2)
            if angle < 0 { angle += .pi / 2 }
            let r = SIMD2(cos(angle), sin(angle)), d = SIMD2(-sin(angle), cos(angle))
            var lo = SIMD2<Float>(.infinity, .infinity), hi = -lo
            for p in hull {
                let q = SIMD2(simd_dot(p, r), simd_dot(p, d))
                lo = simd_min(lo, q); hi = simd_max(hi, q)
            }
            let size = hi - lo, area = size.x * size.y
            if best == nil || area < best!.area {
                let c = (lo + hi) / 2
                best = (area, TextBox(center: r * c.x + d * c.y, width: size.x, height: size.y, angle: angle, score: 0))
            }
        }
        return best?.box
    }
}
