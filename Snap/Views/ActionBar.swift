//
//  ActionBar.swift
//  Snap
//
//  The one row of buttons the app has, with the roll attached under it.
//
//  Develop and the favourites used to sit in two places — centred under the
//  shutter on the camera screen, left-aligned in the panel's header once it
//  opened — which made the same two buttons look like two different pairs. They
//  are one bar now, in one arrangement, and it is the bar that moves rather
//  than the buttons: opening Develop lifts it and the roll it carries to just
//  under the frame, and the sliders fill in beneath.
//
//  What the bar gains in develop mode — the handle and Reset — fades in at the
//  right, around buttons that were already there and don't move.
//

import SwiftUI
import UIKit

struct ActionBar: View {

    /// For the heart, which lights only when there is something kept.
    @ObservedObject var store: ShotStore
    /// For the starburst, which lights only when the app has left something
    /// behind.
    @ObservedObject var snapshots: SnapshotStore
    /// Handed to Develop and Reset rather than watched here: the look changes
    /// on every frame of a slider drag, and only the two words that have
    /// anything to say about it redraw at that rate.
    let look: LookModel

    var isDeveloping: Bool
    /// False when the frame in the viewer has no negative to develop.
    var canDevelop: Bool
    var isStripVisible: Bool
    /// How far the panel has been pulled up over the preview, and how far it
    /// may go. The handle owns the first and the camera screen decides the
    /// second.
    @Binding var lift: CGFloat
    var liftLimit: CGFloat

    var onToggleDevelop: () -> Void
    var onFavorites: () -> Void
    var onSnapshots: () -> Void
    var onToggleStrip: () -> Void
    /// Holding the four squares rather than tapping them: the whole roll as a
    /// wall, in place of the line of it under the bar.
    var onBrowseRoll: () -> Void
    /// What Reset goes back to: the frame under the sliders as it was
    /// captured, or the built-in look over the live camera.
    var resetTarget: PositiveFilmProfile
    var onReset: () -> Void
    /// The red camera: the app's own look back on the camera.
    var onRevertToBase: () -> Void

    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                // What the app is: a develop screen and the frames you kept.
                develop
                // Only off the develop screen: there, the panel's own Reset
                // is the way back, and this would be a second one.
                if !isDeveloping {
                    RevertButton(look: look, action: onRevertToBase)
                }
                FavoritesButton(store: store, action: onFavorites)

                Spacer()

                // What is on screen: the roll under the bar, and the frames the
                // app left behind. Both are ways of showing something rather
                // than ways of changing something, so they keep to their own
                // end of the bar.
                stripToggle
                snapshotsButton

                if isDeveloping {
                    ResetButton(look: look, target: resetTarget, action: onReset)
                        .padding(.leading, 8)
                        .transition(.opacity)
                }
            }

            // Above the row rather than in it, so it sits at the centre of the
            // bar and not at the centre of whatever is left over.
            if isDeveloping {
                PanelHandle(lift: $lift, limit: liftLimit)
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
    }

    /// The switch the whole panel hangs off. It opens the sliders and it closes
    /// them again — the same tap either way, which is what a word that stays in
    /// one place ought to mean. Lit while they are open, so the bar says which
    /// screen you are on without a second control to read.
    ///
    /// It is the only way out of the panel, too. There was a Done beside Reset
    /// that did exactly this, which made one switch look like two — and the one
    /// that stays in the same place whichever screen you are on is the one
    /// worth keeping. A chevron after the word says which way the panel goes
    /// when it is pressed: up while it is closed, down — with the word
    /// underlined — while it is open.
    private var develop: some View {
        Button(action: onToggleDevelop) {
            DevelopLabel(look: look, isDeveloping: isDeveloping)
                .padding(.vertical, 8)
                // Ten here and ten inside each of the two round targets beside
                // it puts an even gap between all three.
                .padding(.trailing, 10)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!canDevelop)
        .opacity(canDevelop ? 1 : 0.35)
        .accessibilityLabel("Develop")
        .accessibilityValue(isDeveloping ? "on" : "off")
        .accessibilityHint(isDeveloping ? "Closes the develop panel" : "Opens the develop panel")
    }

    /// The way into the frames the app left behind while it was away.
    ///
    /// A starburst, because that is what one of these is: not a photograph
    /// anybody took, but the flash of wherever the phone was pointing when it
    /// went into a pocket.
    private var snapshotsButton: some View {
        Button(action: onSnapshots) {
            Image(systemName: "sparkle")
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.75))
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(snapshots.snapshots.isEmpty)
        .opacity(snapshots.snapshots.isEmpty ? 0.35 : 1)
        .accessibilityLabel("Snapshots")
    }

    /// Shows and hides the roll under the bar, and holds to open the whole of
    /// it as a wall.
    ///
    /// Dimmed rather than accented while the roll is down: the one colour this
    /// interface has is spent on settings that change the photograph, and
    /// whether the roll is showing is not one of them.
    ///
    /// Four squares are already a picture of a grid, so the grid is what
    /// holding them gets you: the same frames the line under the bar is
    /// showing, laid out as a page rather than a line.
    ///
    /// The two gestures are an exclusive pair rather than a button with a hold
    /// hung off it. Said any other way the tap fires as the finger lifts, and
    /// the roll would drop out from under the wall that had just opened over
    /// it.
    private var stripToggle: some View {
        Image(systemName: "square.grid.2x2.fill")
            .font(.system(size: 12))
            .foregroundStyle(.white.opacity(isStripVisible ? 0.75 : 0.3))
            .frame(width: 32, height: 32)
            .contentShape(Rectangle())
            .gesture(
                LongPressGesture(minimumDuration: 0.45)
                    .onEnded { _ in
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        onBrowseRoll()
                    }
                    .exclusively(before: TapGesture().onEnded { onToggleStrip() })
            )
            // A gesture pair carries none of the meaning a button would, so
            // both halves are said here by hand.
            .accessibilityElement()
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("Show the roll")
            .accessibilityValue(isStripVisible ? "on" : "off")
            .accessibilityAction(named: "Browse the roll", onBrowseRoll)
    }
}

// MARK: - Develop

/// The word on the switch the panel hangs off.
///
/// Red, the colour Reset turns, whenever something has been changed in the
/// panel — on the camera screen as well, so a photograph isn't taken in a
/// developed look nobody remembered leaving on.
///
/// Narrower than Reset's test. Black and white and the house, the moon and
/// the leaf are left out: each has its own control on the camera screen that
/// already says whether it is on, and black and white is kept across launches
/// by somebody who shoots that way, which would leave this red for good. What
/// is compared is the rendering — the default look with the same switches
/// thrown, against this one — so a slider a sub-profile holds counts once it
/// has been moved by hand, and a sub-profile's own settings don't.
///
/// Watches the look itself, for the same reason Reset does.
private struct DevelopLabel: View {

    @ObservedObject var look: LookModel
    var isDeveloping: Bool

    private var isChanged: Bool { look.differsFromBase }

    var body: some View {
        HStack(spacing: 4) {
            Text("Develop")
                .font(.system(size: 13, weight: .semibold))
                .underline(isDeveloping)

            // After the word, in both states, so the bar is the same width
            // either way and the heart beside it never moves. One chevron
            // turned over rather than two swapped, so it turns with the panel
            // as it opens and closes.
            Image(systemName: "chevron.up")
                .font(.system(size: 9, weight: .bold))
                .rotationEffect(.degrees(isDeveloping ? 180 : 0))
        }
        .foregroundStyle(isChanged ? Color.snapReset : .white.opacity(isDeveloping ? 1 : 0.75))
        .animation(.easeOut(duration: 0.15), value: isChanged)
    }
}

// MARK: - Revert to the app's look

/// A small red camera between Develop and the heart, while the camera is
/// wearing something other than the app's own look.
///
/// Leaving the develop screen leaves its settings on the camera, on purpose —
/// and a frame that arrived under the sliders may have been captured in
/// settings nobody would want to shoot the next one in. So once the panel is
/// closed, this is the one tap back to the look the app ships with. Black and
/// white and the sub-profiles stay as they are: each has its own switch beside
/// the shutter that already says so.
///
/// Watches the look itself, for the same reason Reset does.
private struct RevertButton: View {

    @ObservedObject var look: LookModel
    var action: () -> Void

    var body: some View {
        if look.differsFromBase {
            Button(action: action) {
                Image(systemName: "camera.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.snapReset)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .transition(.opacity)
            .accessibilityLabel("Use the app's look")
            .accessibilityHint("Puts the camera back on the built-in settings")
        }
    }
}

// MARK: - Reset

/// The way back to how the frame under the sliders was captured, or, over the
/// live camera, to the look the app ships with.
///
/// Grey while that is what is on the sliders and there is nothing to undo, red
/// and ringed in red the moment anything has moved — which is also the shortest
/// way to answer *am I looking at what this frame was taken in or at something
/// I made* without opening the panel and reading forty rows. The ring is what
/// makes it read as a button worth being careful with rather than as a word
/// that has gone a different colour.
///
/// Watches the look itself, so a slider drag redraws one small button rather
/// than the bar, the roll and the panel above it.
private struct ResetButton: View {

    @ObservedObject var look: LookModel
    /// What Reset goes back to.
    var target: PositiveFilmProfile
    var action: () -> Void

    /// Everything counts: a slider, a sub-profile, black and white, a setting
    /// taken back off the house or the moon by hand. Reset puts all of it back,
    /// so all of it is what lights the button.
    private var isChanged: Bool { look.profile != target }

    var body: some View {
        Button(action: action) {
            Text("Reset")
                .font(.system(size: 13))
                .foregroundStyle(isChanged ? Color.snapReset : .white.opacity(0.55))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .overlay {
                    RoundedRectangle(cornerRadius: 5)
                        .strokeBorder(isChanged ? Color.snapReset : .clear, lineWidth: 1)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.15), value: isChanged)
        .accessibilityLabel("Reset")
        .accessibilityValue(isChanged ? "the look has been changed" : "nothing to reset")
    }
}

// MARK: - Handle

/// The grab handle at the centre of the bar, while the panel is open.
///
/// Dragging it up pulls the panel over the preview square, which gives the
/// sliders room without ever hiding what the camera is looking at. The camera
/// screen puts it back when the panel closes.
struct PanelHandle: View {

    @Binding var lift: CGFloat
    let limit: CGFloat

    /// Where the lift stood when this drag started. A drag reports its
    /// translation from where the finger went down, so without this every
    /// change would be measured from zero again.
    @State private var start: CGFloat? = nil
    /// How far the controls are turned with the phone. The drag is measured
    /// on the screen, and "up" for the panel is wherever the bar's own top
    /// has been turned to.
    @Environment(\.quarterTurns) private var quarterTurns

    // Explicit because the private state above would otherwise make the
    // memberwise initializer private, putting this out of reach of the bar.
    init(lift: Binding<CGFloat>, limit: CGFloat) {
        _lift = lift
        self.limit = limit
    }

    var body: some View {
        VStack(spacing: 3) {
            ForEach(0..<3, id: \.self) { _ in
                Capsule()
                    .fill(Color.white.opacity(0.35))
                    .frame(width: 22, height: 1.5)
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 20)
        .contentShape(Rectangle())
        // Measured globally: the handle is being carried by the panel it is
        // resizing, so a local translation would feed back into itself.
        .gesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { value in
                    let base = start ?? lift
                    if start == nil { start = base }
                    let rise = value.translation.unturned(by: quarterTurns).height
                    lift = min(max(base - rise, 0), limit)
                }
                .onEnded { _ in start = nil }
        )
        .accessibilityLabel("Resize the develop panel")
    }
}
