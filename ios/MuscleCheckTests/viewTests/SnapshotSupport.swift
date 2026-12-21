//
//  SnapshotSupport.swift
//  MuscleCheckTests
//
//  Shared setup for the snapshot suites. References are recorded on the "iPhone 18 Pro"
//  simulator (iOS 27, English, Spanish region: decimals print with a comma). Rendering
//  differs across devices and OS versions, which is why CI skips these suites
//  (`.github/workflows/ios.yml`). Run them locally on that simulator before a UI change
//  ships. To re-record a suite, pass `record: .all` to its `withSnapshotTesting` trait,
//  run it once, and remove it again.
//
//  Liquid Glass is drawn by the system compositor, so a plain layer render leaves glass
//  controls out. The bottom bar draws the window hierarchy instead
//  (`drawHierarchyInKeyWindow`). Sheets that own a `NavigationStack` are recorded in light
//  mode only: in dark mode their glass toolbar buttons were sometimes missing from the
//  image, which would make them flaky.
//

import SnapshotTesting
import SwiftUI
import UIKit
@testable import MuscleCheck

enum Snap {
    /// Content width of a 393pt-wide iPhone screen.
    static let phoneWidth: CGFloat = 393

    /// A full screen, for sheets that own a `NavigationStack`.
    static let screen = SwiftUISnapshotLayout.fixed(width: 393, height: 852)

    /// Anti-aliasing differs by a few pixels between runs; a layout change moves far more.
    static let precision: Float = 0.99
    static let perceptualPrecision: Float = 0.98

    static func traits(_ style: UIUserInterfaceStyle) -> UITraitCollection {
        UITraitCollection(userInterfaceStyle: style)
    }

    /// Image strategy at the phone's width and the view's own height.
    static func fitting(_ style: UIUserInterfaceStyle = .light) -> Snapshotting<AnyView, UIImage> {
        Snapshotting<AnyView, UIImage>.image(
            precision: precision,
            perceptualPrecision: perceptualPrecision,
            layout: .sizeThatFits,
            traits: traits(style)
        )
    }

    /// Image strategy for a whole screen.
    static func fullScreen(_ style: UIUserInterfaceStyle = .light) -> Snapshotting<AnyView, UIImage> {
        Snapshotting<AnyView, UIImage>.image(
            precision: precision,
            perceptualPrecision: perceptualPrecision,
            layout: screen,
            traits: traits(style)
        )
    }
}

extension View {
    /// Pins the width the app gives the view and paints the screen background behind it,
    /// so dark-mode references aren't transparent.
    func phoneWidth(background: Color = Color(.systemGroupedBackground)) -> AnyView {
        AnyView(
            self
                .frame(width: Snap.phoneWidth)
                .fixedSize(horizontal: false, vertical: true)
                .background(background)
        )
    }
}

enum Fixture {
    /// Noon-anchored date in the app calendar (dodges midnight and DST edges).
    static func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        var c = DateComponents()
        c.year = year; c.month = month; c.day = day; c.hour = hour
        return Date.appCalendar.date(from: c)!
    }

    /// `days` before now, at the same time of day. Views that print "N days ago" or
    /// "this week" read the live clock, so their fixtures are relative to it.
    static func daysAgo(_ days: Int) -> Date {
        Date.appCalendar.date(byAdding: .day, value: -days, to: Date())!
    }
}
