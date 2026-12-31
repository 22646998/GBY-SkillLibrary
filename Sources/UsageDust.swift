import CoreGraphics
import Foundation

/// Sample only the pressed card, once. Coordinates are in points, with the origin at its top left.
struct UsageDust {
    static let restoreAfter = 1.46
    static let margin: CGFloat = 96
    private static let sweep = 0.60

    private let snapshot: CGImage
    let size: CGSize
    private let cell: CGSize
    private let delays: [Double]
    private let grains: [Grain]
    private let rows: Int
    private let colors: CGColorSpace

    private struct Grain {
        let red, green, blue, alpha: CGFloat
        let lifetime, lift, drift, curl: Double
    }

    init?(snapshot: CGImage, size: CGSize) {
        guard size.width > 0, size.height > 0, size.width.isFinite, size.height.isFinite,
              let rgb = CGColorSpace(name:CGColorSpace.sRGB) else {return nil}
        // Keep long, multi-line examples within a fixed drawing budget.
        let step = max(1.8, sqrt(size.width * size.height / 12_000))
        let columns = max(1, Int(size.width / step))
        let rows = max(1, Int(size.height / step))
        guard let buffer = CGContext(data:nil,width:columns,height:rows,bitsPerComponent:8,
                                     bytesPerRow:columns * 4,space:rgb,
                                     bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue |
                                                CGBitmapInfo.byteOrder32Big.rawValue),
              let bytes = buffer.data?.assumingMemoryBound(to:UInt8.self) else {return nil}
        buffer.interpolationQuality = .high
        buffer.draw(snapshot,in:CGRect(x:0,y:0,width:columns,height:rows))
        defer {withExtendedLifetime(buffer) {}}
        var particles = [Grain]()
        particles.reserveCapacity(columns * rows)
        var starts = [Double]()
        let phase = Double.random(in:0...6.28)
        for x in 0..<columns {
            let u = Double(x) * step
            starts.append(0.08 + 0.04 * sin(u / 37 + phase) + 0.018 * cos(u / 13) + .random(in:-0.02...0.02))
            for y in 0..<rows {
                let i = (y * columns + x) * 4
                let a = CGFloat(bytes[i+3])
                let scale = 1 / max(1,a)
                particles.append(Grain(red:CGFloat(bytes[i]) * scale, green:CGFloat(bytes[i+1]) * scale,
                                       blue:CGFloat(bytes[i+2]) * scale, alpha:a / 255,
                                       lifetime:.random(in:0.44...0.88), lift:.random(in:32...91),
                                       drift:sin(u / 68 + phase) * 14 + .random(in:-22...22),
                                       curl:.random(in:-12...12)))
            }
        }
        self.snapshot = snapshot
        self.size = size
        self.cell = CGSize(width:size.width / CGFloat(columns),height:size.height / CGFloat(rows))
        self.delays = starts
        self.grains = particles
        self.rows = rows
        self.colors = rgb
    }

    /// The moving edge clips the original at full resolution. Each newly uncovered
    /// cell starts at the same coordinate in the particle layer, including the text.
    func draw(in cg:CGContext, elapsed:TimeInterval) {
        let tick = Self.sweep / Double(rows)
        cg.saveGState()
        if elapsed < Self.sweep + 0.16 {
            cg.beginPath()
            cg.move(to:CGPoint(x:0,y:size.height))
            for (x,delay) in delays.enumerated() {
                let edge = min(Double(rows),max(0,ceil((elapsed - delay) / tick))) * cell.height
                cg.addLine(to:CGPoint(x:Double(x) * cell.width,y:edge))
                cg.addLine(to:CGPoint(x:Double(x + 1) * cell.width,y:edge))
            }
            cg.addLine(to:CGPoint(x:size.width,y:size.height))
            cg.closePath()
            cg.clip()
            cg.translateBy(x:0,y:size.height)
            cg.scaleBy(x:1,y:-1)
            cg.draw(snapshot,in:CGRect(origin:.zero,size:size))
        }
        cg.restoreGState()

        cg.saveGState()
        cg.setFillColorSpace(colors)
        for (x,delay) in delays.enumerated() where elapsed > delay {
            let end = min(rows,Int(ceil((elapsed - delay) / tick)))
            for y in 0..<end {
                let g = grains[x * rows + y]
                let t = (elapsed - delay - Double(y) * tick) / g.lifetime
                guard t < 1, g.alpha > 0 else {continue}
                let dx = g.drift * t + g.curl * sin(t * 5) * t
                let dy = -g.lift * t * (1.35 - 0.35 * t)
                let cx = (Double(x) + 0.5) * cell.width + dx
                let cy = (Double(y) + 0.5) * cell.height + dy
                let shrink = 1 - t * t
                let w = cell.width * shrink
                let h = cell.height * shrink
                cg.setFillColor(red:g.red,green:g.green,blue:g.blue,alpha:g.alpha * (1 - t * t * t))
                cg.fill(CGRect(x:cx - w / 2,y:cy - h / 2,width:w,height:h))
            }
        }
        cg.restoreGState()
    }
}
