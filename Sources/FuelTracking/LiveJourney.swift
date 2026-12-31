import Foundation

/// Foreground map geometry for one open recording. This type is intentionally
/// outside the journal's Codable representation, including when the app backgrounds.
public struct LiveJourney {
    public struct Line: Identifiable {
        public let id: Int
        public fileprivate(set) var points: [TrackPoint]
    }

    public private(set) var lines: [Line] = []
    public private(set) var firstFix: TrackPoint?
    public private(set) var latestFix: TrackPoint?
    private var needsNewLine = true

    mutating func breakLine() { needsNewLine = true }

    mutating func observe(_ fix: TrackPoint, extendsPath: Bool) {
        latestFix = fix
        if firstFix == nil { firstFix = fix }
        if fix.beginsSegment == true { needsNewLine = true }
        guard extendsPath || needsNewLine else { return }

        if needsNewLine {
            lines.append(Line(id: lines.count, points: [fix]))
            needsNewLine = false
        } else if let last = lines.last, last.points.count >= 128, let junction = last.points.last {
            // A long drive can reuse its finished map overlays as new fixes arrive.
            lines.append(Line(id: lines.count, points: [junction, fix]))
        } else {
            lines[lines.count - 1].points.append(fix)
        }
    }
}
