//
//  HomeActionBar.swift
//  MuscleCheck
//
//  The home's bottom actions on one row: "Scan routine" (secondary, when this device can
//  run it) on the left and "Add" (primary) on the right, under the thumb. The suggested
//  day lives above the list as a banner, not here.
//
//  iOS 26+: Liquid Glass. No background band — the list scrolls under the bar (with the
//  system's scroll edge effect) and the glass keeps the labels readable over the rows.
//  iOS 18–25: bordered buttons on an opaque inset, because their translucent fills showed
//  the rows straight through.
//

import SwiftUI

struct HomeActionBar: View {
    /// False where the routine scan can't run: "Add" then takes the full width.
    let showsScan: Bool
    let onScan: () -> Void
    let onAdd: () -> Void

    var body: some View {
        // Side by side while both labels fit; stacked full width when they don't (longer
        // languages, Dynamic Type XXL). Never truncated.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                if showsScan { scanButton(fillsWidth: false) }
                addButton
            }
            VStack(spacing: 8) {
                if showsScan { scanButton(fillsWidth: true) }
                addButton
            }
        }
        .tint(Color.brand)
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .background {
            // Only without glass: an opaque band the same colour as the screen, so the rows
            // don't show through the bordered fills. With glass the bar stays transparent.
            if !Self.usesGlass {
                Color.surface.ignoresSafeArea(edges: .bottom)
            }
        }
    }

    private static var usesGlass: Bool {
        if #available(iOS 26, *) { return true }
        return false
    }

    private var addButton: some View {
        Button(action: onAdd) {
            Label("home_add", systemImage: "plus")
                .fontWeight(.semibold)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
        }
        .primaryActionStyle()
        .accessibilityIdentifier("home.addFAB")
        .accessibilityLabel(Text("add_sheet_title"))
    }

    private func scanButton(fillsWidth: Bool) -> some View {
        Button(action: onScan) {
            Label("scan_title", systemImage: "doc.viewfinder")
                .font(.appSubheadline.weight(.semibold))
                .lineLimit(1)
                .fixedSize(horizontal: !fillsWidth, vertical: false)
                .frame(maxWidth: fillsWidth ? .infinity : nil)
        }
        .secondaryActionStyle()
        .accessibilityIdentifier("home.scanRoutine")
    }
}

extension View {
    /// Attaches the home's bottom actions: a transparent `safeAreaBar` with Liquid Glass
    /// buttons on iOS 26+ (the list scrolls under it), a plain safe-area inset before.
    func homeActionBar(
        showsScan: Bool,
        onScan: @escaping () -> Void,
        onAdd: @escaping () -> Void
    ) -> some View {
        modifier(HomeActionBarPlacement(bar: HomeActionBar(showsScan: showsScan, onScan: onScan, onAdd: onAdd)))
    }
}

private struct HomeActionBarPlacement: ViewModifier {
    let bar: HomeActionBar

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.safeAreaBar(edge: .bottom) { bar }
        } else {
            content.safeAreaInset(edge: .bottom) { bar }
        }
    }
}

private extension View {
    @ViewBuilder
    func primaryActionStyle() -> some View {
        if #available(iOS 26, *) {
            buttonStyle(.glassProminent).controlSize(.large)
        } else {
            buttonStyle(.borderedProminent).controlSize(.large)
        }
    }

    @ViewBuilder
    func secondaryActionStyle() -> some View {
        if #available(iOS 26, *) {
            buttonStyle(.glass).controlSize(.large)
        } else {
            buttonStyle(.bordered).controlSize(.large)
        }
    }
}
