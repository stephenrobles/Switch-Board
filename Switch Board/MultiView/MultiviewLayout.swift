import CoreGraphics

/// Where each MultiView window sits, as fractions of the picture. The screen is four quadrants,
/// each either one big window or four small ones; the Mini range has big ones on top.
nonisolated struct MultiviewLayout {
    struct Tile: Identifiable, Equatable {
        let id: Int
        let frame: CGRect
        let isLarge: Bool
    }

    let tiles: [Tile]

    /// - Parameter smallQuadrants: one bit per split quadrant: 1 top left, 2 top right, 4 bottom left, 8 bottom right.
    init(smallQuadrants: Int, isSwapped: Bool) {
        var large: [CGRect] = []
        var small: [CGRect] = []
        for quadrant in 0..<4 {
            let origin = CGPoint(x: Double(quadrant % 2) / 2, y: Double(quadrant / 2) / 2)
            if smallQuadrants & (1 << quadrant) == 0 {
                large.append(CGRect(origin: origin, size: CGSize(width: 0.5, height: 0.5)))
            } else {
                for part in 0..<4 {
                    small.append(CGRect(x: origin.x + Double(part % 2) / 4, y: origin.y + Double(part / 2) / 4, width: 0.25, height: 0.25))
                }
            }
        }
        // Windows are numbered big ones first, then small ones along each row.
        if isSwapped, large.count == 2 { large.swapAt(0, 1) }
        small.sort { ($0.minY, $0.minX) < ($1.minY, $1.minX) }
        tiles = (large.map { ($0, true) } + small.map { ($0, false) }).enumerated().map { index, tile in
            Tile(id: index, frame: tile.0, isLarge: tile.1)
        }
    }

    /// The largest 16:9 (or other) picture that fits, centred: where the video itself is drawn.
    static func fittedRect(aspectRatio: CGFloat, in size: CGSize) -> CGRect {
        guard size.width > 0, size.height > 0, aspectRatio > 0 else { return .zero }
        let width = min(size.width, size.height * aspectRatio)
        let height = width / aspectRatio
        return CGRect(x: (size.width - width) / 2, y: (size.height - height) / 2, width: width, height: height)
    }
}
