//
//  QuarterTurned.swift
//  Snap
//
//  A block of the screen whose contents turn with the phone while the block
//  itself stays put.
//
//  The interface is portrait-only, so nothing on screen moves when the phone
//  is turned. This is the exception, and it is deliberately the simple kind:
//  the region keeps its place and its size on the screen, and what is inside
//  it is laid out as if the region were that size turned a quarter — width
//  and height swapped — and then rotated into it. Nothing in the block is
//  rearranged for landscape; it is the same layout, read the right way up.
//

import SwiftUI

extension View {

    /// Lays this out in the space it is given turned `turns` quarter turns
    /// clockwise, and rotates it into that space.
    func quarterTurned(_ turns: Int) -> some View {
        modifier(QuarterTurned(turns: turns))
    }
}

private struct QuarterTurned: ViewModifier {

    let turns: Int

    func body(content: Content) -> some View {
        GeometryReader { geometry in
            let size = geometry.size
            let isSideways = turns % 2 != 0

            content
                // Top-aligned: when the block wants more room than it has, the
                // excess goes off its foot, as it always did, rather than half
                // of it going up under the frame — which is what centring did,
                // and what cut the top off the exposure readout.
                .frame(width: isSideways ? size.height : size.width,
                       height: isSideways ? size.width : size.height,
                       alignment: .top)
                // Turned about its own centre, which the frame below puts on
                // the region's centre, so the turned block lands exactly on it.
                .rotationEffect(.degrees(Double(turns) * 90))
                .frame(width: size.width, height: size.height)
                .environment(\.quarterTurns, turns)
        }
        .animation(.easeInOut(duration: 0.3), value: turns)
    }
}

private struct QuarterTurnsKey: EnvironmentKey {
    static let defaultValue = 0
}

extension EnvironmentValues {

    /// How many quarter turns clockwise the view is drawn at on the screen.
    ///
    /// Local gestures don't need it: SwiftUI hands them points in the view's
    /// own, turned, coordinates. A gesture measured in the screen's
    /// coordinates does, to know which way on the screen is its own "up".
    var quarterTurns: Int {
        get { self[QuarterTurnsKey.self] }
        set { self[QuarterTurnsKey.self] = newValue }
    }
}

extension CGSize {

    /// A translation measured on the screen, expressed in the coordinates of
    /// a view turned `turns` quarter turns clockwise.
    func unturned(by turns: Int) -> CGSize {
        switch ((turns % 4) + 4) % 4 {
        case 1: return CGSize(width: height, height: -width)
        case 2: return CGSize(width: -width, height: -height)
        case 3: return CGSize(width: -height, height: width)
        default: return self
        }
    }
}
