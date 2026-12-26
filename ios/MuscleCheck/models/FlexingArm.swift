//
//  FlexingArm.swift
//  MuscleCheck
//
//  The coach's arm: geometry and timing, no view code. Our own drawing, with the proportions
//  of the 💪 emoji: a long upright forearm, a fist with a wrist, a square elbow and a big
//  round biceps. The forearm turns around the elbow and the biceps swells as it closes.
//

import SwiftUI

/// Points are in a 0–100 space (the flexed arm's box). `flex` goes from 0 (relaxed) to 1 (flexed).
struct FlexingArm {
    /// The square to draw: the flexed arm centred, with room for the forearm to open.
    static let frame = CGRect(x: -17, y: -12, width: 124, height: 124)
    static let period: TimeInterval = 1.7

    private static let elbow = CGPoint(x: 14, y: 85)
    /// How far the forearm opens when relaxed, in degrees.
    private static let opening: CGFloat = 18

    /// Flex, hold, relax, rest. `elapsed` 0 is the start of the hold, so an arm that was
    /// still (flexed) starts moving without a jump.
    static func flex(elapsed: TimeInterval) -> CGFloat {
        let contract = 0.30, hold = 0.25, relax = 0.35
        let phase = (max(elapsed, 0) / period + contract).truncatingRemainder(dividingBy: 1)
        func eased(_ x: Double) -> CGFloat { CGFloat(x * x * (3 - 2 * x)) }
        if phase < contract { return eased(phase / contract) }
        if phase < contract + hold { return 1 }
        if phase < contract + hold + relax { return 1 - eased((phase - contract - hold) / relax) }
        return 0
    }

    /// Filled shapes, all in one colour.
    static func silhouette(flex: CGFloat) -> [Path] {
        [upperArm(flex: flex), forearm.applying(turn(flex: flex))]
    }

    /// The gaps between the fingers: cut out of the fist, 2.4 wide.
    static func fingerGaps(flex: CGFloat) -> Path {
        Path { p in
            for (x, top, bottom) in [(33, 8, 17), (39.5, 8.5, 17), (45.5, 10, 16)] as [(CGFloat, CGFloat, CGFloat)] {
                p.move(to: CGPoint(x: x, y: top))
                p.addLine(to: CGPoint(x: x, y: bottom))
            }
        }
        .applying(turn(flex: flex))
    }

    private static func turn(flex: CGFloat) -> CGAffineTransform {
        CGAffineTransform(translationX: elbow.x, y: elbow.y)
            .rotated(by: -opening * (1 - flex) * .pi / 180)
            .translatedBy(x: -elbow.x, y: -elbow.y)
    }

    private static func upperArm(flex: CGFloat) -> Path {
        let peak = 64 - 13 * flex
        return Path { p in
            p.move(to: CGPoint(x: 26, y: 79))
            p.addCurve(to: CGPoint(x: 58, y: peak),
                       control1: CGPoint(x: 33, y: peak + 11), control2: CGPoint(x: 44, y: peak))
            p.addCurve(to: CGPoint(x: 92, y: 77),
                       control1: CGPoint(x: 75, y: peak), control2: CGPoint(x: 92, y: 66))
            p.addCurve(to: CGPoint(x: 44, y: 99),
                       control1: CGPoint(x: 92, y: 90), control2: CGPoint(x: 66, y: 99))
            p.addCurve(to: CGPoint(x: 7, y: 98),
                       control1: CGPoint(x: 30, y: 99), control2: CGPoint(x: 24, y: 97))
            p.addCurve(to: CGPoint(x: 1, y: 91),
                       control1: CGPoint(x: 2, y: 98), control2: CGPoint(x: 0.5, y: 96))
            p.addLine(to: CGPoint(x: 2, y: 80))
            p.closeSubpath()
        }
    }

    /// Forearm, wrist and fist, upright as in the flexed pose.
    private static let forearm = Path { p in
        p.move(to: CGPoint(x: 1, y: 91))
        p.addCurve(to: CGPoint(x: 6, y: 53),
                   control1: CGPoint(x: 1.5, y: 74), control2: CGPoint(x: 2, y: 63))
        p.addCurve(to: CGPoint(x: 15, y: 17),
                   control1: CGPoint(x: 12, y: 40), control2: CGPoint(x: 14, y: 30))
        p.addCurve(to: CGPoint(x: 30, y: 0),
                   control1: CGPoint(x: 16, y: 9), control2: CGPoint(x: 21, y: 0))
        p.addLine(to: CGPoint(x: 41, y: 2))
        p.addCurve(to: CGPoint(x: 51, y: 13),
                   control1: CGPoint(x: 48, y: 3), control2: CGPoint(x: 51, y: 7))
        p.addCurve(to: CGPoint(x: 29, y: 34),
                   control1: CGPoint(x: 51, y: 25), control2: CGPoint(x: 43, y: 32))
        p.addCurve(to: CGPoint(x: 27, y: 82),
                   control1: CGPoint(x: 29, y: 50), control2: CGPoint(x: 28, y: 66))
        p.addCurve(to: CGPoint(x: 1, y: 91),
                   control1: CGPoint(x: 26, y: 97), control2: CGPoint(x: 5, y: 98))
        p.closeSubpath()
    }
}
