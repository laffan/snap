//
//  CameraView.swift
//  Snap
//
//  Preview at the top. Below it either the shutter and the app's own roll, or
//  the develop editor that replaces them.
//

import Combine
import SwiftUI
import UIKit

struct CameraView: View {

    @StateObject private var camera = CameraModel()
    /// The kept frames' copy in whatever folder the user chose. Costs nothing
    /// until something asks it for a pass — see `FavoritesBackup`.
    @StateObject private var backup = FavoritesBackup()

    @State private var isDeveloping = false
    @State private var isLoadingLook = false
    @State private var isShowingFavorites = false
    @State private var isShowingSnapshots = false
    /// The whole roll as a wall of squares, opened by holding the four filled
    /// squares on the bar rather than tapping them.
    @State private var isShowingGrid = false
    /// Whether the roll is showing under the bar. The grid button on the bar
    /// owns this; it starts up, since the roll is most of what the bar is for.
    @State private var isShowingStrip = true
    @State private var share: ShareItem? = nil
    /// A saved frame being viewed in place of the live preview.
    @State private var viewing: Shot? = nil
    /// True while a caption is being typed, which is when the square gives up
    /// height to the keyboard.
    @State private var isCaptioning = false
    /// Which of the two exposure rows are open. They are opened by the buttons
    /// beside the frame that show what those settings currently are, rather
    /// than appearing with a mode — a pinned setting and a shown row are
    /// different questions.
    @State private var isShowingShutterRow = false
    @State private var isShowingISORow = false
    /// True while the viewer is being held down to show the negative — and,
    /// in the loupe, which of the two renderings is up.
    @State private var showsRAW = false
    /// The frame at 100%, under a finger. Reached by swiping down over a frame
    /// being reviewed, whether that is a saved one in the viewer or a negative
    /// under the sliders.
    @State private var isLoupe = false
    /// Where focus is pinned, in the preview's own coordinates.
    @State private var focusPoint: CGPoint? = nil
    @State private var pressLocation: CGPoint = .zero
    /// Set when a hold pinned focus, so the touch ending doesn't immediately
    /// read as the tap that releases it.
    @State private var didLockFocus = false
    /// How far the develop panel has been pulled up over the preview, in
    /// points. The square gives up exactly this much.
    @State private var panelLift: CGFloat = 0
    /// The Phone app's keypad over the whole screen, taking photographs from
    /// behind it — see `StreetPad`.
    @State private var isShowingStreetPad = false
    /// The run of frames StreetPad's call button starts. Held here rather than
    /// in the keypad so the app leaving can end it whether or not the keypad
    /// is up.
    @StateObject private var streetPad = StreetPadSession()

    private var store: ShotStore { camera.store }

    /// One cell of the lens column and of the exposure column beside it, so the
    /// two stay level whatever the font does. Not private: the exposure column
    /// is its own view now and builds its cells from the same number.
    static let controlCellHeight: CGFloat = 30

    /// The exposure column is the tallest thing in the control row: auto, the
    /// shutter, the ISO, manual.
    private static let controlColumnHeight = CameraView.controlCellHeight * 4

    /// What the same row needs while a saved frame is up, which is the X's
    /// touch target and nothing else.
    private static let closeRowHeight: CGFloat = 44

    // MARK: - The app's own comings and goings

    /// The three moments the app leaves and arrives, as UIKit posts them.
    ///
    /// Not SwiftUI's `scenePhase`, which this used to read. Locking the screen
    /// is the commonest way there is of putting a camera down, and it is the
    /// one departure scene phase does not describe the way it describes the
    /// others: the scene stays *inactive* behind the lock screen rather than
    /// going to the background. So the frame was rendered on the way out, held,
    /// and then thrown away by the cancel on the way back in — the write it was
    /// waiting for never came. Every other way of leaving reports itself
    /// properly, which is what made a bug that fired every single time look
    /// like flakiness.
    ///
    /// `willResignActive` and `didEnterBackground` are the two moments UIKit
    /// has always been explicit about, and it posts both for a lock exactly as
    /// it does for the home screen. They mean what the two phases meant, so
    /// nothing else about the arrangement changes.
    ///
    /// Held rather than built at each use: a publisher made inside `body` is a
    /// new one every time the screen redraws, and a subscription torn down and
    /// remade at that rate is work for nothing.
    private static let willResignActive =
        NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)
    private static let didEnterBackground =
        NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)
    private static let didBecomeActive =
        NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let liftLimit = CameraView.liftLimit(for: width)
            // Clamped on the way out as well as on the way in, so a width that
            // changed under a lift can't leave the square oversubscribed.
            let lift = isDeveloping ? min(panelLift, liftLimit) : 0
            let edge = CameraView.viewerEdge(width: width,
                                             height: geometry.size.height,
                                             lift: lift,
                                             isCaptioning: isCaptioning)

            VStack(spacing: 0) {
                // The frame. Drawn over everything below it, so the capture
                // controls slide up behind it rather than across it when the
                // panel opens. It stays upright whichever way the phone is
                // held: it is a viewfinder, and a viewfinder doesn't turn.
                viewer(edge: edge)
                    // Black across the full width, so nothing passing behind
                    // shows beside a square the panel has made smaller.
                    .frame(maxWidth: .infinity)
                    .background(Color.black)
                    .zIndex(1)

                // Everything under the frame, turned as one block to read the
                // right way up when the phone is on its side — see
                // `QuarterTurned`. Laid out exactly as it is upright.
                controlBlock(liftLimit: liftLimit)
                    .quarterTurned(camera.interfaceTurns)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Color.black.ignoresSafeArea())
        }
        // Over everything, sheets aside. The status bar and the home
        // indicator come back with it: the Phone app has both, and a keypad
        // without them would look like something pretending to be one.
        .overlay {
            if isShowingStreetPad {
                StreetPad(session: streetPad, camera: camera, onClose: closeStreetPad)
                    .transition(.opacity)
            }
        }
        .statusBarHidden(!isShowingStreetPad)
        .persistentSystemOverlays(isShowingStreetPad ? .automatic : .hidden)
        .preferredColorScheme(.dark)
        // Either volume button, on the same shutter the finger has. It lies
        // behind the whole screen and refuses every touch, so where it is put
        // decides nothing but that it is in a window.
        .background {
            HardwareShutter(isEnabled: isHardwareShutterArmed, action: hardwareShutter)
        }
        // The launch arrival. `didBecomeActive` below covers every other one,
        // and covers this one too on most launches — but which of the two lands
        // first isn't something to depend on for the camera coming up at all,
        // and both are safe to do twice.
        .onAppear {
            camera.start()
            // The backup reads the roll rather than being handed it. Set here
            // rather than at construction because the store is the camera's,
            // and this is the first moment the view is standing up.
            let store = camera.store
            backup.source = { BackupSource(favorites: store.favorites, directory: store.directory) }
            // Nothing happens for several seconds, and nothing at all if the
            // folder was looked at within the hour. Launch belongs to the
            // camera; this is what picks up a copy that a previous run was
            // killed in the middle of.
            backup.resumed()
        }
        // The lock screen's own way in, and the one arrival that doesn't
        // resume anything — see `openFresh`.
        .onOpenURL { url in
            guard LaunchRoute.isCapture(url) else { return }
            openFresh()
        }
        // The frame that is about to freeze on screen, rendered while rendering
        // is still allowed. A saved frame in the viewer is what freezes
        // instead, and that one is already in the roll.
        .onReceive(CameraView.willResignActive) { _ in
            if viewing == nil { camera.prepareBackgroundSnapshot() }
        }
        // Written here, where there is no GPU to reach for — and before the
        // session stops, which is what clears the renderer.
        .onReceive(CameraView.didEnterBackground) { _ in
            camera.commitBackgroundSnapshot()
            // A run can't go on without the camera this is about to stop. The
            // keypad stays up, so coming back is coming back to it, with the
            // number still on it.
            streetPad.stop()
            camera.stop()
        }
        .onReceive(CameraView.didBecomeActive) { _ in
            // Back without ever having gone: whatever was held on the way out
            // is not a frame the app left behind.
            camera.discardBackgroundSnapshot()
            camera.start()
            // Deferred by several seconds and thrown away if the folder was
            // looked at within the hour, so the camera has the launch to
            // itself.
            backup.resumed()
        }
        .sheet(item: $camera.pendingTitle) { shot in
            SaveShotSheet(store: store,
                          shot: shot,
                          onCancel: { camera.pendingTitle = nil },
                          onSave: { title, caption in
                              store.update(shot, title: title, caption: caption)
                              camera.pendingTitle = nil
                          })
        }
        .sheet(isPresented: $isLoadingLook) {
            LoadLookSheet(store: store,
                          onSelect: { shot in
                              useLook(shot)
                              isLoadingLook = false
                          },
                          onDelete: delete,
                          onCancel: { isLoadingLook = false })
        }
        .sheet(isPresented: $isShowingFavorites) {
            FavoritesList(store: store,
                          backup: backup,
                          onSelect: openFromFavorites,
                          onToggleFavorite: toggleFavorite,
                          onCommitCaption: { shot, caption in setCaption(caption, for: shot) },
                          onClose: { isShowingFavorites = false })
        }
        .sheet(isPresented: $isShowingSnapshots) {
            SnapshotGrid(store: camera.snapshots,
                         onClose: { isShowingSnapshots = false })
        }
        .sheet(isPresented: $isShowingGrid) {
            ShotGrid(store: store,
                     onSelect: openFromGrid,
                     onToggleFavorite: toggleFavorite,
                     onDeleteAll: deleteAll,
                     onClose: { isShowingGrid = false })
        }
        .sheet(item: $share) { ShareSheet(urls: $0.urls) }
        // The three lists that cover the screen leave the preview nothing to
        // be seen through, so it stops drawing while one is up.
        .onChange(of: isCoveredByList) { _, covered in
            camera.renderer.setSuspended(covered)
        }
        .alert("Something went wrong",
               isPresented: Binding(get: { camera.errorMessage != nil },
                                    set: { if !$0 { camera.errorMessage = nil } }),
               presenting: camera.errorMessage) { _ in
            Button("OK", role: .cancel) { camera.errorMessage = nil }
        } message: { reason in
            Text(reason)
        }
    }

    /// Whether one of the full-height lists — the wall, the favourites, the
    /// snapshots — is over the camera.
    private var isCoveredByList: Bool {
        isShowingGrid || isShowingFavorites || isShowingSnapshots
    }

    /// What sits under the frame: the rows that describe it, then either the
    /// capture controls or the sliders, with the bar and the roll between.
    private func controlBlock(liftLimit: CGFloat) -> some View {
        VStack(spacing: 0) {
            // The two rows that describe the frame. Drawn over what follows,
            // so the capture controls pass behind them on the way up.
            VStack(spacing: 0) {
                // Directly under the frame the blue border is around, so
                // the mode says what it is, which rendering is up and how
                // to leave, all in the one place the eye is already on.
                if isLoupe, let source = loupeSource {
                    LoupeBar(hasRAW: source.rawURL != nil,
                             showsRAW: $showsRAW,
                             onExit: exitLoupe)
                        .transition(.opacity)
                }

                sourceIndicator
                exposureRows
            }
            .background(Color.black)
            // Laid over the rows rather than into one of them, so it can
            // cover the corner under the frame without moving anything
            // that is drawn there.
            .overlay(alignment: .topTrailing) {
                streetPadTrigger
            }
            .zIndex(1)

            // Everything that belongs to taking a photograph rather than
            // developing one. It leaves upward, which is what makes room
            // for the sliders and what the bar below rides up into.
            if !isDeveloping {
                VStack(spacing: 0) {
                    caption
                    // The caption keeps its distance from what is under it
                    // however much room the screen has to spare.
                    Spacer(minLength: 15)
                    controlRow
                    Spacer(minLength: 0)
                }
                .transition(.move(edge: .top).combined(with: .opacity))
            }

            // The bar and the roll under it: the same two things in the
            // same order on every screen. Opening the panel doesn't move
            // them apart, it lifts the pair.
            actionBar(liftLimit: liftLimit)

            if isDeveloping {
                Divider().overlay(Color.white.opacity(0.12))
            }

            if isShowingStrip {
                roll
                    .padding(.top, 2)
                    .padding(.bottom, 10)
                    .transition(.opacity)

                if isDeveloping {
                    Divider().overlay(Color.white.opacity(0.12))
                }
            }

            if isDeveloping {
                DevelopPanel(look: camera.look,
                             renderer: camera.renderer,
                             resetTarget: camera.versionCapturedProfile ?? PositiveFilmProfile(),
                             isRAWAvailable: camera.isRAWAvailable,
                             negativeStatus: camera.negativeStatus,
                             isMonochromeLocked: camera.isMonochromeLocked,
                             isBusy: camera.isBusy || camera.hasBufferedFrames,
                             info: developInfo,
                             onDelete: deleteDeveloping,
                             onLoad: { isLoadingLook = true },
                             onSave: { primaryAction(titled: true) })
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    // MARK: - Viewer

    @ViewBuilder
    private func viewer(edge: CGFloat) -> some View {
        ZStack {
            if let viewing {
                // The frame and its two neighbours, carried by the finger
                // rather than swapped at the end of a swipe — see `ShotReel`.
                ShotReel(store: store,
                         shot: viewing,
                         edge: edge,
                         showsRAW: $showsRAW,
                         onStep: { step(by: $0) },
                         onLoupe: enterLoupe)
                    .onTapGesture(count: 2) { toggleFavorite(viewing) }
            } else if let source = camera.versionSource {
                livePreview
                    // Holding a negative that is under the sliders shows the
                    // development with no look on it, the same way the
                    // saved-frame viewer peeks.
                    .onLongPressGesture(minimumDuration: 0.25, pressing: { pressing in
                        if !pressing { camera.setPeekingSource(false) }
                    }, perform: {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        camera.setPeekingSource(true)
                    })
                    // A negative under the sliders is still a frame being
                    // looked at, so it moves and is kept the same way.
                    .gesture(swipe { stepVersion(by: $0) })
                    .onTapGesture(count: 2) { toggleFavorite(source) }
            } else {
                livePreview
                    .overlay { ThirdsGrid() }
                    .overlay { focusRing(edge: edge) }
                    // The two gestures are kept apart: a tap anywhere lets
                    // focus go, a second of holding pins it where the finger
                    // is. A long press carries no location of its own, so the
                    // drag alongside it is what supplies one.
                    .gesture(
                        DragGesture(minimumDistance: 0, coordinateSpace: .local)
                            .onChanged { pressLocation = $0.location }
                            .onEnded { _ in
                                // A touch that never became a hold is a tap,
                                // and a tap lets focus go.
                                if didLockFocus {
                                    didLockFocus = false
                                } else {
                                    camera.releaseFocus()
                                    withAnimation(.easeOut(duration: 0.15)) { focusPoint = nil }
                                }
                            }
                            .simultaneously(with: LongPressGesture(minimumDuration: 1)
                                .onEnded { _ in
                                    didLockFocus = true
                                    lockFocus(at: pressLocation, edge: edge)
                                })
                    )
            }

            // The loupe covers the frame rather than replacing it. It is
            // opaque and takes every touch, so nothing underneath it is
            // reachable — and leaving it puts back a view that was never taken
            // down, which for a negative under the sliders matters: the Metal
            // view it is drawn into is fed by frames, and a still has no next
            // frame to arrive and fill a fresh one.
            if isLoupe, let source = loupeSource {
                LoupeView(source: source, look: camera.look, edge: edge, showsRAW: $showsRAW)
                    .transition(.opacity)
            }

            // A short black blink, the way a mechanical shutter reads.
            Color.black
                .opacity(camera.isShutterFlashing ? 1 : 0)
                .allowsHitTesting(false)
        }
        .frame(width: edge, height: edge)
        .clipped()
    }

    /// Whether the frame in the viewer is kept, shown in the row below the
    /// frame rather than on top of it — a photograph is worth more undisturbed
    /// than a corner of it is worth as a label.
    @ViewBuilder
    private var viewerFavoriteMark: some View {
        if let id = viewing?.id ?? camera.versionSource?.id {
            FavoriteMark(store: store, id: id)
        }
    }

    /// The caption for the frame being reviewed, under what the frame says
    /// about itself and above the button that puts it down.
    ///
    /// Keyed to the frame, so swiping to the next one starts a new draft rather
    /// than carrying the last one along — and the view that goes away on the
    /// way saves what was in it.
    @ViewBuilder
    private var caption: some View {
        if let viewing {
            CaptionField(shot: viewing,
                         isEditing: $isCaptioning,
                         onCommit: { setCaption($0, for: viewing) })
                .id(viewing.id)
                .padding(.horizontal, 14)
                .padding(.top, 15)
        }
    }

    /// A drag on a negative under the sliders: sideways moves along the roll,
    /// down opens the loupe. A saved frame in the viewer is carried by
    /// `ShotReel` instead, which answers the same two directions the same way.
    ///
    /// The roll runs newest to oldest, left to right, so a swipe that carries
    /// the frame leftward moves the way the strip does: to the older one. The
    /// distance is long enough, and the direction has to be decided enough,
    /// that a hold that wandered still peeks rather than turning the page.
    ///
    /// This one swaps rather than slides. The negative is drawn into one Metal
    /// view fed by a development, and its neighbours are negatives nobody has
    /// developed yet, so there is nothing to lay beside it.
    ///
    /// Down is the direction the roll doesn't use, and the loupe is the thing
    /// that goes under a photograph, so down is what puts one there. Up is left
    /// alone: nothing above the frame is a place to be sent.
    private func swipe(_ step: @escaping (Int) -> Void) -> some Gesture {
        DragGesture(minimumDistance: 24, coordinateSpace: .local)
            .onEnded { value in
                let width = value.translation.width
                let height = value.translation.height

                guard abs(width) > abs(height) else {
                    guard height > 44 else { return }
                    enterLoupe()
                    return
                }
                guard abs(width) > 44 else { return }
                step(width < 0 ? 1 : -1)
            }
    }

    // MARK: - The loupe

    /// The frame the loupe would magnify: whichever one is being reviewed.
    ///
    /// A saved frame in the viewer, or a negative under the sliders — the two
    /// screens where there is a photograph on display rather than a viewfinder,
    /// which are exactly the two the loupe is for.
    private var loupeShot: Shot? { viewing ?? camera.versionSource }

    /// What the loupe has to load, built off whichever of the two frames is up.
    ///
    /// It carries the frame's own look, which is what develops its negative in
    /// the viewer. Under the sliders the loupe reads the live one instead — the
    /// JPEG on disk is the frame as it was taken, and what is on screen there
    /// is the frame as it is being developed — which is why it watches
    /// `LookModel` itself rather than being handed a copy from here.
    private var loupeSource: LoupeSource? {
        guard let shot = loupeShot else { return nil }
        return LoupeSource(id: shot.id,
                           jpegURL: store.imageURL(for: shot),
                           rawURL: store.rawURL(for: shot),
                           // The shot's own copy rather than the one in its
                           // EXIF: this is built on every redraw, and reading a
                           // file that often to learn something already in hand
                           // is not worth the trip. Under the sliders the loupe
                           // watches the live look instead, which this screen
                           // deliberately does not.
                           profile: shot.profile,
                           isDeveloping: viewing == nil && camera.versionSource != nil)
    }

    private func enterLoupe() {
        guard !isLoupe, loupeShot != nil else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        showsRAW = false
        // The peek and the loupe are two ways of asking the same question, and
        // a peek left switched on under a loupe would answer it twice.
        camera.setPeekingSource(false)
        withAnimation(.easeOut(duration: 0.18)) { isLoupe = true }
    }

    private func exitLoupe() {
        guard isLoupe else { return }
        showsRAW = false
        withAnimation(.easeOut(duration: 0.18)) { isLoupe = false }
    }

    @ViewBuilder
    private var livePreview: some View {
        switch camera.state {
        case .running:
            CameraPreview(renderer: camera.renderer)
        case .starting:
            Color.black
        case .denied:
            message("Snap needs access to your camera.", showsSettingsLink: true)
        case .failed(let reason):
            message(reason, showsSettingsLink: false)
        }
    }

    /// Names what the viewer is currently showing. Only ever a label: the
    /// corner under the frame says what this is, and nothing in it does
    /// anything. What the panel's capture does belongs to a button of its own,
    /// in the middle, where an action can be aimed at.
    ///
    /// One question in both places, so one pair of answers: which of the
    /// frame's two renderings is on screen. It used to read VERSION over a
    /// negative under the sliders, which named the screen rather than the
    /// frame — and the screen already says Develop at the other end of the
    /// bar. Holding swaps either one to RAW.
    private var indicatorLabel: String {
        // The loupe says it for itself, on its own row: JPG and RAW are two
        // buttons there, and the lit one is the answer. Saying it twice in two
        // words for the same thing would only invite the question of which of
        // them to press.
        if isLoupe, loupeShot != nil { return "" }
        if camera.versionSource != nil {
            return camera.isPeekingSource ? "RAW" : "JPEG"
        }
        guard viewing != nil else { return "" }
        return showsRAW ? "RAW" : "JPEG"
    }

    /// How far the chosen exposure sits from what the meter wants, in stops.
    ///
    /// Up whenever the camera is what is on screen, in auto as well as by hand.
    /// It used to appear only for the modes that drive the exposure themselves,
    /// on the grounds that auto holds it at zero and a permanent zero teaches
    /// nothing — but it doesn't sit at zero: it wanders as auto chases the
    /// scene, and watching it settle is how you know the meter has.
    ///
    /// Anything that isn't the camera puts it away, because the reading is the
    /// camera's and belongs to whatever is about to be taken: a saved frame in
    /// the viewer, and a negative under the sliders, are both photographs that
    /// already exist.
    ///
    /// This is the honest way to answer "am I about to underexpose this": the
    /// preview can't show noise the sensor hasn't produced yet, but the meter
    /// knows exactly how far off the settings are. Tapping it hands the reading
    /// back as an Exposure setting — see `ExposureMeterReadout`.
    @ViewBuilder
    private var exposureMeter: some View {
        if viewing == nil, camera.versionSource == nil {
            ExposureMeterReadout(meter: camera.meter, look: camera.look)
        }
    }

    /// The row under the frame: what is kept and how it is metered at the left,
    /// what the frame is at the right, and — while the panel is open — the one
    /// button that takes a photograph, in the middle where the shutter would be
    /// if you followed the frame's centre down.
    private var sourceIndicator: some View {
        ZStack {
            HStack(spacing: 6) {
                // Opposite the label that says what is being shown: one side of
                // the row says which frame this is, the other says which of its
                // two renderings.
                viewerFavoriteMark
                exposureMeter
                Spacer()
                indicatorText
            }

            if isDeveloping {
                captureButton
                    .transition(.opacity)
            }
        }
        // The inset is 8 here and 6 inside the readout, so both numbers still
        // sit 14 from the edge while the meter carries a target worth aiming at.
        .padding(.horizontal, 8)
        .padding(.top, 4)
        .frame(height: 22)
    }

    private var indicatorText: some View {
        Text(indicatorLabel)
            .font(.system(size: 10, weight: .medium))
            .tracking(1.1)
            .foregroundStyle(.white.opacity(showsRAW || camera.isPeekingSource ? 0.85 : 0.5))
            .animation(.easeOut(duration: 0.12), value: indicatorLabel)
            .padding(.trailing, 6)
    }

    /// The panel's capture, and the only thing in this row that does anything.
    ///
    /// It says what it will make rather than what it is: a version of the
    /// negative under the sliders, or an ordinary capture over the live camera.
    private var captureButton: some View {
        Button {
            primaryAction(titled: false)
        } label: {
            Text(camera.versionSource == nil ? "CAPTURE" : "CAPTURE VERSION")
                .font(.system(size: 10, weight: .semibold))
                .tracking(1.0)
                .foregroundStyle(.white.opacity(0.9))
                .padding(.horizontal, 10)
                .padding(.vertical, 3)
                .background(Color.white.opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // Waits for the buffer to empty as well as for the sensor: this one is
        // developed while you wait, and never alongside a frame the buffer is
        // still developing.
        .disabled(camera.isBusy || camera.hasBufferedFrames)
        .opacity(camera.isBusy || camera.hasBufferedFrames ? 0.4 : 1)
        .accessibilityHint("Takes a photograph with these settings")
    }

    /// The roll, laid once and carried by the bar above it wherever that bar
    /// goes. Which frame it outlines and what tapping one means are the only
    /// things that change with the screen: a negative to put under the sliders
    /// while the panel is open, a frame to look at otherwise.
    private var roll: some View {
        FilmStrip(store: store,
                  buffer: camera.buffer,
                  selection: isDeveloping ? camera.versionSource : viewing,
                  onSelect: isDeveloping ? selectForVersion : openFromRoll,
                  onToggleFavorite: toggleFavorite,
                  onUseLook: useLook,
                  onShare: { share = ShareItem($0) },
                  onDelete: delete,
                  requiresNegative: isDeveloping)
            // Rebuilt when the panel opens or closes, which is what makes it
            // scroll to the frame it opened with: the strip reveals its
            // selection as it appears.
            .id(isDeveloping)
    }

    /// How much room the value rows hold open.
    ///
    /// Both rows' worth on the camera screen, whichever mode is lit. The develop
    /// panel gets whatever the rows actually need instead: the mode buttons
    /// aren't reachable from there, so nothing can appear that would push
    /// anything, and the sliders would rather have the height.
    private var reservedRowHeight: CGFloat? {
        isDeveloping ? nil : ValueRowMetrics.height * 2
    }

    /// Shutter and ISO, shown only for the mode that is actually deciding
    /// them. S/I decides both, so it shows both.
    ///
    /// The block holds the height of both rows whether or not either is in it.
    /// Switching mode should reveal a row, not shove the shutter and the roll
    /// down the screen — the frame above is the thing being composed, and it
    /// shouldn't move because the exposure is being talked about.
    ///
    /// A saved frame borrows the space. The rows decide how the *next*
    /// photograph is exposed and say nothing about one already taken, while the
    /// readout that does — when and where it was taken, and on what — has
    /// exactly this room to say it in.
    private var exposureRows: some View {
        VStack(spacing: 0) {
            if let viewing {
                ShotInfoBar(source: infoSource(for: viewing))
                    .padding(.horizontal, 14)
                    .padding(.top, 2)
            } else {
                if isShowingShutterRow {
                    ValueRow(label: "S",
                             values: camera.shutterSpeeds,
                             title: { $0.label },
                             selection: $camera.shutterSpeed)
                        .transition(.opacity)
                }

                if isShowingISORow {
                    ValueRow(label: "ISO",
                             values: camera.isoOptions.map(ISOChoice.init),
                             title: { ISOSetting.label($0.value) },
                             selection: Binding(
                                get: { camera.iso.map(ISOChoice.init) },
                                set: { camera.iso = $0?.value }
                             ))
                        .transition(.opacity)
                }
            }
        }
        .frame(height: reservedRowHeight, alignment: .top)
        .padding(.top, 2)
    }

    // MARK: - Controls

    private var controlRow: some View {
        VStack(spacing: 4) {
            // Above the shutter, since they decide how the next photograph is
            // taken. Held in place but hidden while a saved frame is up, for
            // the same reason the lens dots are.
            modeRow
                .opacity(viewing == nil ? 1 : 0)
                .allowsHitTesting(viewing == nil)

            shutterRow

            // Held in place but hidden while a saved frame is up. The dots
            // mean nothing for a photograph already taken, and keeping their
            // space is what stops the X sliding down into it while the row
            // above them gives its height to the caption.
            lensPicker
                .opacity(viewing == nil ? 1 : 0)
                .allowsHitTesting(viewing == nil)
        }
    }

    private var shutterRow: some View {
        ZStack {
            if let viewing {
                CloseButton { self.viewing = nil }

                // The two things left to do with a photograph you have just
                // looked at and made your mind up about. Plain glyphs rather
                // than rings, so the X between them stays the one to aim at.
                viewerAction("square.and.arrow.up", label: "Share") {
                    share = ShareItem([store.imageURL(for: viewing)])
                }
                .offset(x: -56)

                viewerAction("trash", label: "Delete") {
                    delete(viewing)
                }
                .offset(x: 56)
            } else {
                // Busy only while a frame is coming off the sensor, or once ten
                // are waiting to be developed — see `CaptureBuffer`. Its ring
                // says where a long or double exposure has got to.
                ShutterControl(camera: camera)

                // A full-resolution JPEG from Apple's pipeline with the look
                // on it, and no negative — quicker back than the shutter's
                // RAW. Free again when the shutter is, since the two share the
                // sensor and the buffer.
                Button {
                    camera.captureJPEG()
                } label: {
                    Image(systemName: "photo")
                        .font(.system(size: 14, weight: .regular))
                        .foregroundStyle(.white.opacity(0.8))
                        .frame(width: 38, height: 38)
                        .overlay { Circle().strokeBorder(Color.white.opacity(0.5), lineWidth: 1) }
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(camera.isShutterBusy)
                // Just clear of the shutter's ring, and well clear of the
                // exposure wheel at the trailing edge.
                .offset(x: 68)
                .accessibilityLabel("Take a JPEG")

                // The same distance out on the other side, so the two round
                // buttons sit level and equally far from their own edge.
                MonochromeToggle(look: camera.look, isLocked: camera.isMonochromeLocked)
                    .offset(x: -68)

                // These sit in the live branch, like the two round buttons
                // beside the shutter, so a saved frame being looked at leaves
                // the X on its own: none of it applies to a photograph that
                // has already been taken.
                HStack(alignment: .center) {
                    exposureColumn

                    Spacer()
                }
                .padding(.horizontal, 14)

                // Against the screen's edge rather than inside the row's
                // margin: the wheel's centre is meant to be just past it, so
                // only the side of the rim is in view.
                ExposureControl(camera: camera)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        // The live row is held to the height of the exposure column, the
        // tallest thing in it, so nothing moves as the rows come and go. A saved frame
        // needs only the X, and the height it hands back goes to the caption.
        .frame(maxWidth: .infinity,
               minHeight: viewing == nil ? CameraView.controlColumnHeight : CameraView.closeRowHeight)
    }

    /// The exposure column: auto, the shutter, the ISO, manual.
    ///
    /// Stacked rather than laid across, which keeps it narrow enough to leave
    /// the row's outer thirds to the two round buttons.
    private var exposureColumn: some View {
        ExposureColumn(camera: camera,
                       meter: camera.meter,
                       onShutter: { toggleRow(shutter: true) },
                       onISO: { toggleRow(shutter: false) },
                       onAuto: {
                           camera.releaseExposure()
                           withAnimation(.easeOut(duration: 0.15)) {
                               isShowingShutterRow = false
                               isShowingISORow = false
                           }
                       },
                       onManual: {
                           camera.pinExposure()
                           withAnimation(.easeOut(duration: 0.15)) {
                               isShowingShutterRow = true
                               isShowingISORow = true
                           }
                       })
    }

    /// A value button opens the row that changes it, and closes it again. What
    /// the button shows is the setting; what the row does is choose it.
    private func toggleRow(shutter: Bool) {
        withAnimation(.easeOut(duration: 0.15)) {
            if shutter {
                isShowingShutterRow.toggle()
            } else {
                isShowingISORow.toggle()
            }
        }
    }

    private func viewerAction(_ symbol: String,
                              label: String,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .light))
                .foregroundStyle(.white.opacity(0.75))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private func focusRing(edge: CGFloat) -> some View {
        if let focusPoint, camera.isFocusLocked {
            Circle()
                .strokeBorder(Color.snapAccent, lineWidth: 1.5)
                .frame(width: 20, height: 20)
                .position(focusPoint)
                .allowsHitTesting(false)
                .transition(.opacity)
        }
    }

    private func lockFocus(at location: CGPoint, edge: CGFloat) {
        guard edge > 0 else { return }
        let normalized = CGPoint(x: min(max(location.x / edge, 0), 1),
                                 y: min(max(location.y / edge, 0), 1))
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        withAnimation(.easeOut(duration: 0.15)) { focusPoint = location }
        camera.lockFocus(at: normalized)
    }

    /// The one bar of buttons, in the one place it lives. What it can do grows
    /// while the panel is open; where it sits and what is already on it do not
    /// change.
    private func actionBar(liftLimit: CGFloat) -> some View {
        ActionBar(store: store,
                  snapshots: camera.snapshots,
                  look: camera.look,
                  isDeveloping: isDeveloping,
                  canDevelop: canDevelop,
                  isStripVisible: isShowingStrip,
                  lift: $panelLift,
                  liftLimit: liftLimit,
                  onToggleDevelop: { setEditing(!isDeveloping) },
                  onFavorites: { isShowingFavorites = true },
                  onSnapshots: { isShowingSnapshots = true },
                  onToggleStrip: toggleStrip,
                  onBrowseRoll: { isShowingGrid = true },
                  resetTarget: camera.versionCapturedProfile ?? PositiveFilmProfile(),
                  onReset: { camera.resetLook() },
                  onRevertToBase: revertToBase)
    }

    /// The red camera on the bar: the app's own look back on the camera,
    /// after the develop screen was left wearing something else.
    private func revertToBase() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(.easeOut(duration: 0.15)) { camera.look.revertToBase() }
    }

    private func toggleStrip() {
        withAnimation(.easeInOut(duration: 0.22)) { isShowingStrip.toggle() }
    }

    // MARK: - StreetPad

    /// The way into StreetPad: three taps on the empty corner just under the
    /// frame's lower right, where nothing is drawn while the camera is live.
    ///
    /// Only over the live camera. A saved frame puts JPEG in that corner, the
    /// develop panel puts it there for a negative, and neither is where a
    /// photograph is about to be taken from.
    ///
    /// It reaches down into the room the exposure rows hold open, while
    /// neither row is in it, so the target is a corner rather than a strip;
    /// with a row open it keeps to the line under the frame and leaves the
    /// row's stops alone.
    @ViewBuilder
    private var streetPadTrigger: some View {
        if !isDeveloping, viewing == nil {
            let rowsOpen = isShowingShutterRow || isShowingISORow
            Color.clear
                .frame(width: 120, height: rowsOpen ? 26 : 26 + ValueRowMetrics.height * 2)
                .contentShape(Rectangle())
                .onTapGesture(count: 3, perform: openStreetPad)
                .accessibilityHidden(true)
        }
    }

    private func openStreetPad() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(.easeOut(duration: 0.2)) { isShowingStreetPad = true }
    }

    /// Search, at the keypad's lower right. A run that is still going ends
    /// with it: the keypad is what it was running behind.
    private func closeStreetPad() {
        streetPad.stop()
        withAnimation(.easeOut(duration: 0.2)) { isShowingStreetPad = false }
    }

    /// What the develop panel says about the frame under the sliders. The live
    /// camera has nothing to say there — it isn't a photograph yet, and its
    /// exposure is on the rows above.
    private var developInfo: ShotInfoSource? {
        camera.versionSource.map(infoSource)
    }

    /// Throws the frame under the sliders away.
    ///
    /// The develop screen had no way to do it: the row that carries Share and
    /// Delete on the review screen is the shutter row, and the shutter row is
    /// one of the things that leaves upward when the panel opens. Nil over the
    /// live camera, which is not a photograph yet — and where the readout that
    /// carries this isn't drawn either.
    private var deleteDeveloping: (() -> Void)? {
        guard let shot = camera.versionSource else { return nil }
        return { delete(shot) }
    }

    /// The frame's own file is what the readout reads, in the viewer and under
    /// the sliders alike. The sub-profiles are the one thing it is handed
    /// rather than reads: they are in the file's EXIF too, inside the look, but
    /// the sidecar already has them in hand.
    private func infoSource(for shot: Shot) -> ShotInfoSource {
        ShotInfoSource(id: shot.id,
                       url: store.imageURL(for: shot),
                       date: shot.createdAt,
                       subProfiles: shot.profile.activeSubProfiles)
    }

    /// One dot per lens, widening left to right the way the lenses do, and
    /// the macro flower after them, centred under the shutter together. Hidden on a single-camera device, where there is
    /// nothing to choose.
    @ViewBuilder
    private var lensPicker: some View {
        if camera.lenses.count > 1 {
            // The dots and the flower are centred as one row, the flower
            // counted as a fourth stop along it.
            HStack(spacing: 0) {
                ForEach(Array(camera.lenses.enumerated()), id: \.element.id) { index, lens in
                    let diameter = 7 + CGFloat(index) * 3.5
                    let isCurrent = lens == camera.currentLens

                    Button {
                        camera.selectLens(lens)
                    } label: {
                        Circle()
                            .fill(isCurrent ? Color.white : Color.clear)
                            .overlay {
                                Circle().strokeBorder(Color.white.opacity(isCurrent ? 0 : 0.55),
                                                      lineWidth: 1)
                            }
                            .frame(width: diameter, height: diameter)
                            // The dot is far too small to aim at; the tap
                            // target isn't.
                            .frame(width: CameraView.lensCellWidth, height: CameraView.controlCellHeight)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(lens.name)
                }

                // A cell of its own after the last dot, spaced as a fourth
                // lens would be.
                if camera.isMacroAvailable {
                    macroToggle
                }
            }
        }
    }

    /// The width each lens dot is given to be tapped in, and the flower after
    /// them the same, so it sits in the row as one more stop along it.
    private static let lensCellWidth: CGFloat = 26

    /// How far from the middle of the row the outer edges of the two round
    /// buttons beside the shutter are: each is 38 across, centred 68 out.
    private static let sideButtonEdge: CGFloat = 68 + 19

    /// The space between any two glyphs in the row above the shutter, in
    /// either group. Each glyph's target reaches half of it to either side, so
    /// the targets meet without the glyphs being any further apart.
    static let modeGlyphGap: CGFloat = 14

    /// The row above the shutter: the photograph's modes at the left and the
    /// shutter's at the right.
    ///
    /// Each group is lined up with the round button below it — the house's
    /// left edge on the black-and-white disc's, the double-exposure squares'
    /// right edge on PS's — so the two rows read as one arrangement rather than
    /// as a row of switches floating over another of buttons. Laid out as one
    /// span between those two edges, centred under the shutter, with the groups
    /// at its two ends: each glyph's target reaches half a gap past it, so the
    /// span reaches that much further out and it is the glyphs' edges that land
    /// on the buttons'. The sub-profiles change what the photograph looks
    /// like; the shutter's modes change how it is taken. They used to be in the
    /// lens row, which is about glass.
    private var modeRow: some View {
        let reach = CameraView.sideButtonEdge + CameraView.modeGlyphGap / 2
        return HStack(spacing: 0) {
            SubProfileToggles(look: camera.look)
            Spacer(minLength: 0)
            if camera.isLongExposureAvailable {
                ShutterModeToggles(camera: camera)
            }
        }
        .frame(width: reach * 2, height: 26)
        .frame(maxWidth: .infinity)
    }

    /// The flower Apple's Camera uses for the same thing, lit in the accent
    /// while it is on — it is a setting that changes the photograph, which is
    /// what that colour is kept for.
    private var macroToggle: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            camera.toggleMacro()
        } label: {
            Image(systemName: "camera.macro")
                .font(.system(size: 11, weight: .regular))
                .foregroundStyle(camera.isMacroOn ? Color.snapAccent : .white.opacity(0.55))
                .frame(width: CameraView.lensCellWidth, height: CameraView.controlCellHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Macro")
        .accessibilityValue(camera.isMacroOn ? "On" : "Off")
    }

    @ViewBuilder
    private func message(_ text: String, showsSettingsLink: Bool) -> some View {
        VStack(spacing: 16) {
            Text(text)
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(.white.opacity(0.7))
                .multilineTextAlignment(.center)

            if showsSettingsLink, let url = URL(string: UIApplication.openSettingsURLString) {
                Link("Open Settings", destination: url)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.white)
            }
        }
        .padding(32)
    }

    // MARK: - Actions

    /// How far the panel may be pulled up. Past this the square stops being a
    /// viewfinder, so the drag stops here rather than letting it go.
    private static func liftLimit(for width: CGFloat) -> CGFloat {
        max(0, width * 0.45)
    }

    /// What sits between the bottom of the square and the bottom of the caption
    /// field: the row that names the rendering, the room the value rows hold
    /// open, the field itself, and a little air under it.
    private static let captionReserve: CGFloat = 160

    /// The edge of the square.
    ///
    /// Normally the width, less whatever the develop panel has been pulled over
    /// it. While a caption is being typed the keyboard takes the bottom of the
    /// screen with it, and the square gives up the difference the same way it
    /// gives up height to the panel — so the frame, what it says about itself
    /// and the words being written about it all stay above the keys. It never
    /// gives up more than half, since a caption is written about a photograph
    /// and the photograph has to still be there.
    private static func viewerEdge(width: CGFloat,
                                   height: CGFloat,
                                   lift: CGFloat,
                                   isCaptioning: Bool) -> CGFloat {
        let edge = width - lift
        guard isCaptioning else { return edge }
        return min(edge, max(width * 0.5, height - captionReserve))
    }

    /// Whether Develop can be pressed.
    ///
    /// A frame in the viewer comes into the panel as a negative under the
    /// sliders, so one that has no negative has nowhere to go: a preview frame
    /// is a finished JPEG and there is nothing left to re-grade. The button is
    /// out rather than misleading, and putting the frame down brings it back.
    private var canDevelop: Bool {
        guard let viewing else { return true }
        return store.rawURL(for: viewing) != nil
    }

    private func setEditing(_ editing: Bool) {
        // The loupe belongs to the frame it was opened over, and crossing
        // between the two screens is putting that frame down.
        exitLoupe()

        withAnimation(.easeInOut(duration: 0.22)) {
            isDeveloping = editing
            // The lift belongs to one visit to the panel: the square is whole
            // when it opens and whole again when it closes.
            panelLift = 0

            if editing {
                // The frame being looked at comes along, as the negative
                // behind it rather than as the finished JPEG — otherwise the
                // sliders would be moving under a photograph they cannot
                // touch. Same square, same subject, now live.
                if let viewing { camera.beginVersioning(from: viewing) }
                viewing = nil
            } else {
                camera.endVersioning()
            }
        }
    }

    /// Snap and Save both go through here: they take a live frame normally,
    /// and re-filter the loaded negative when there is one, so the panel's
    /// menu always acts on whatever the viewer is showing. Either way the
    /// frame is marked as having come out of the develop screen.
    private func primaryAction(titled: Bool) {
        if camera.versionSource == nil {
            camera.capture(titled: titled, origin: .develop)
        } else {
            camera.captureVersion(titled: titled)
        }
    }

    // MARK: - The volume buttons

    /// Whether either volume button is the shutter at this moment.
    ///
    /// Armed exactly when the shutter is on screen and means something. Not
    /// while a saved frame is being looked at, where the ring is replaced by an
    /// X; not while a caption is being typed; and not under any of the screens
    /// that come up over the camera. Disarmed, `AVCaptureEventInteraction`
    /// leaves the press alone and the volume does what volume does.
    ///
    /// There is no SwiftUI question for "is a sheet over me", so the second
    /// half is the sum of the flags that raise one — a list that has to grow
    /// when a screen does, which is the price of the buttons never being deaf
    /// and never being greedy.
    ///
    /// StreetPad is not on the list. It is a screen over the camera, but it is
    /// one to shoot from rather than one to read: the keypad is a disguise,
    /// and a press on the side of a phone somebody is apparently about to call
    /// from is the least conspicuous shutter there is.
    private var isHardwareShutterArmed: Bool {
        viewing == nil
            && !isLoupe
            && !isCaptioning
            && !isShowingFavorites
            && !isShowingSnapshots
            && !isShowingGrid
            && !isLoadingLook
            && share == nil
            && camera.pendingTitle == nil
            && camera.errorMessage == nil
    }

    /// What a volume button does, which is whatever the shutter under the frame
    /// would have done.
    ///
    /// The develop screen keeps them: the shutter there is **CAPTURE** at the
    /// foot of the sliders, and it is the same button by another name — a
    /// version of the negative under the sliders when there is one, an ordinary
    /// frame when there isn't. Running `camera.capture()` here instead would be
    /// a second, plainer shutter that ignored the screen it was on.
    ///
    /// The guard is the second of two: the interaction is disarmed by the state
    /// above, and this catches a press that crossed with the change.
    private func hardwareShutter() {
        guard isHardwareShutterArmed else { return }

        // Behind the keypad a press is a frame whenever it comes — before a
        // run, during its lead-in, between its frames — and is answered with
        // StreetPad's thud in the earpiece rather than with nothing.
        if isShowingStreetPad {
            streetPad.takeNow(camera: camera)
            return
        }

        if isDeveloping {
            primaryAction(titled: false)
        } else {
            camera.capture()
        }
    }

    /// Tapping a frame while the develop panel is open loads its negative under
    /// the sliders; tapping the same one again lets the camera back through.
    private func selectForVersion(_ shot: Shot) {
        exitLoupe()

        // The viewer shows one thing at a time: a negative under the sliders
        // takes it back from a saved frame that was carried in from the camera
        // screen.
        viewing = nil

        if camera.versionSource?.id == shot.id {
            camera.endVersioning()
        } else {
            camera.beginVersioning(from: shot)
        }
    }

    private func useLook(_ shot: Shot) {
        camera.look.apply(store.profile(for: shot))
    }

    private func openFromRoll(_ shot: Shot) {
        exitLoupe()
        viewing = shot
    }

    private func openFromFavorites(_ shot: Shot) {
        isShowingFavorites = false
        open(shot)
    }

    private func openFromGrid(_ shot: Shot) {
        isShowingGrid = false
        open(shot)
    }

    /// Opens a frame chosen from one of the two lists that cover the screen —
    /// the favourites, or the grid — which is the same errand from both.
    ///
    /// The panel's own strip loads a frame as the negative under the sliders,
    /// and a frame chosen from a list while the panel is open should mean the
    /// same thing. One with no negative can't be developed, so it goes to the
    /// viewer instead, which means putting the panel down.
    private func open(_ shot: Shot) {
        exitLoupe()

        if isDeveloping {
            if store.rawURL(for: shot) != nil {
                viewing = nil
                camera.beginVersioning(from: shot)
                return
            }
            setEditing(false)
        }

        viewing = shot
    }

    /// Moves the viewer along the roll.
    ///
    /// One sequence, however the frame was reached: the strip under the frame
    /// is the roll, it scrolls to whatever is up, and a swipe walks the frames
    /// it is showing. A frame opened out of the favourites used to walk only
    /// the ones you kept, which meant the same gesture meant two things and
    /// went nowhere at all from a short list.
    ///
    /// Stops at either end rather than wrapping: the roll has a beginning and
    /// an end, and a swipe that jumped silently from one to the other would
    /// lose your place in it.
    private func step(by offset: Int) {
        guard let viewing,
              let index = store.shots.firstIndex(where: { $0.id == viewing.id }),
              store.shots.indices.contains(index + offset) else { return }

        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        self.viewing = store.shots[index + offset]
    }

    /// The same swipe over a negative under the sliders, walking only the
    /// frames that have one — the rest have nothing to develop.
    private func stepVersion(by offset: Int) {
        guard let source = camera.versionSource else { return }
        let sequence = store.shots.filter { store.rawURL(for: $0) != nil }
        guard let index = sequence.firstIndex(where: { $0.id == source.id }),
              sequence.indices.contains(index + offset) else { return }

        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        camera.beginVersioning(from: sequence[index + offset])
    }

    /// Saves a caption, and takes the viewer's own copy of the frame with it so
    /// the field isn't left comparing what was typed against what used to be
    /// there.
    private func setCaption(_ caption: String, for shot: Shot) {
        store.setCaption(caption, for: shot)
        if viewing?.id == shot.id {
            viewing = store.shots.first { $0.id == shot.id }
        }
    }

    /// A double tap keeps a frame or lets it go, from the roll, the viewer or
    /// the grid. Keeping is the firmer of the two knocks, since it is the one
    /// that adds something.
    private func toggleFavorite(_ shot: Shot) {
        let kept = withAnimation(.easeOut(duration: 0.18)) {
            store.toggleFavorite(shot)
        }
        UIImpactFeedbackGenerator(style: kept ? .medium : .light).impactOccurred()
        // The one moment the backup is worth starting from the camera screen:
        // a frame just became one of the frames it is about. Copying happens
        // off this thread and never from the shutter — keeping a frame is a
        // decision made after the photograph, not during it.
        backup.rollChanged()
    }

    /// Deleting the frame being reviewed moves along the roll rather than
    /// leaving it.
    ///
    /// Clearing out is done one frame at a time — look, decide, delete, look at
    /// the next — and being dropped back at the live camera after every one of
    /// those meant tapping your way back into the roll to carry on. The viewer
    /// stays up and the next frame arrives in it, the way a swipe would have
    /// brought it.
    private func delete(_ shot: Shot) {
        // Whatever the loupe was on is going, and the frame that arrives in its
        // place is one to look at rather than one already under a lens.
        if loupeShot?.id == shot.id { exitLoupe() }
        if viewing?.id == shot.id { viewing = neighbour(of: shot) }
        if camera.versionSource?.id == shot.id { camera.endVersioning() }
        camera.delete(shot)
    }

    /// Several at once, from the grid. The frame being reviewed doesn't
    /// survive a bulk clear-out the way it survives a single delete: a handful
    /// of frames ticked off a wall is a different errand from walking the roll,
    /// and it ends back at the camera.
    private func deleteAll(_ shots: [Shot]) {
        if let shot = loupeShot, shots.contains(where: { $0.id == shot.id }) {
            exitLoupe()
        }
        if let viewing, shots.contains(where: { $0.id == viewing.id }) {
            self.viewing = nil
        }
        if let source = camera.versionSource, shots.contains(where: { $0.id == source.id }) {
            camera.endVersioning()
        }
        camera.delete(shots)
    }

    /// Where the viewer lands when the frame in it goes.
    ///
    /// The next one along the roll — the older one, the way a swipe reads —
    /// and the one before it when what went was the last. Nil only when the
    /// roll has nothing left, which is the one case where there is nothing to
    /// review and the camera comes back.
    private func neighbour(of shot: Shot) -> Shot? {
        let sequence = store.shots
        guard let index = sequence.firstIndex(where: { $0.id == shot.id }) else { return nil }
        if sequence.indices.contains(index + 1) { return sequence[index + 1] }
        if sequence.indices.contains(index - 1) { return sequence[index - 1] }
        return nil
    }

    /// Puts the app back where the lock screen expects to find it.
    ///
    /// The widget and the control both arrive here, and both mean the same
    /// thing: a photograph is about to be taken, now. Whatever the last visit
    /// was left in the middle of — a negative under the sliders, the
    /// favourites open, an exposure pinned five stops out, a look three
    /// sliders from the one the app ships with — none of it survives the trip.
    /// A camera reached in a hurry has to be the camera you learned rather
    /// than the one you left.
    ///
    /// An ordinary launch is untouched: coming back to the app is coming back
    /// to what you were doing.
    private func openFresh() {
        withAnimation(.easeInOut(duration: 0.22)) {
            isDeveloping = false
            panelLift = 0
            viewing = nil
            isLoupe = false
            isShowingShutterRow = false
            isShowingISORow = false
            isShowingStreetPad = false
        }
        streetPad.stop()

        isShowingFavorites = false
        isShowingSnapshots = false
        isShowingGrid = false
        isLoadingLook = false
        isCaptioning = false
        showsRAW = false
        focusPoint = nil
        share = nil
        camera.pendingTitle = nil

        camera.endVersioning()
        camera.releaseExposure()
        camera.exposureBias = 0
        camera.endLongExposure()
        camera.endDoubleExposure()
        camera.releaseFocus()
        camera.selectDefaultLens()
        // Black and white stays: it is a standing choice that survives a
        // relaunch, and the lock screen's way in is only a hurried one.
        camera.look.reset(keepingMonochrome: true)
    }
}

/// The heart under the viewer, at the leading end of the row the JPEG/RAW
/// label sits at the other end of.
///
/// Watches the roll rather than being handed a frame, because the frame the
/// viewer is holding is a copy taken before the double tap that changed it.
private struct FavoriteMark: View {

    @ObservedObject var store: ShotStore
    let id: UUID

    var body: some View {
        if store.shots.contains(where: { $0.id == id && $0.isFavorite }) {
            Image(systemName: "heart.fill")
                // The size and the weight of the label opposite it, so the two
                // ends of the row read as one line.
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.75))
                .padding(.leading, 6)
                .allowsHitTesting(false)
                .transition(.scale.combined(with: .opacity))
        }
    }
}

/// A rule-of-thirds guide, light enough to compose against without competing
/// with the frame.
private struct ThirdsGrid: View {

    var body: some View {
        GeometryReader { geometry in
            Path { path in
                for step in 1...2 {
                    let fraction = CGFloat(step) / 3
                    let x = geometry.size.width * fraction
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: geometry.size.height))

                    let y = geometry.size.height * fraction
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: geometry.size.width, y: y))
                }
            }
            .stroke(Color.white.opacity(0.15), lineWidth: 0.5)
        }
        .allowsHitTesting(false)
    }
}

/// Black-and-white mode, sitting to the left of the shutter as PS sits to its
/// right.
///
/// A circle cut rim to rim by one diagonal, the same size as PS. Switching it
/// on inverts the whole thing — white disc, black cut — so the state reads from
/// across the room rather than from three letters.
private struct MonochromeToggle: View {

    @ObservedObject var look: LookModel
    var isLocked: Bool

    private var isOn: Bool { look.profile.blackAndWhite }

    var body: some View {
        Button {
            look.profile.blackAndWhite.toggle()
        } label: {
            ZStack {
                Circle()
                    .fill(isOn ? Color.white : Color.clear)
                    .overlay {
                        Circle().strokeBorder(Color.white.opacity(isOn ? 0 : 0.5), lineWidth: 1)
                    }

                Diagonal()
                    .stroke(isOn ? Color.black : Color.white.opacity(0.8),
                            // The same hairline as the ring around it, and as
                            // PS's ring across the shutter.
                            style: StrokeStyle(lineWidth: 1, lineCap: .round))
                    // Just enough inset that the round caps stop at the rim
                    // rather than poking through it.
                    .padding(1)
            }
            .frame(width: 38, height: 38)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(isLocked)
        .opacity(isLocked ? 0.45 : 1)
        .animation(.easeOut(duration: 0.12), value: isOn)
        .accessibilityLabel("Black and white")
        .accessibilityValue(isOn ? "on" : "off")
    }
}

/// One line across the circle that shares its bounds, bottom-left to top-right,
/// landing on the rim at both ends rather than on the corners of the square.
private struct Diagonal: Shape {

    func path(in rect: CGRect) -> Path {
        // A 45° line meets a circle of radius r at r/√2 in each direction.
        let reach = min(rect.width, rect.height) / 2 / CGFloat(2).squareRoot()
        var path = Path()
        path.move(to: CGPoint(x: rect.midX - reach, y: rect.midY + reach))
        path.addLine(to: CGPoint(x: rect.midX + reach, y: rect.midY - reach))
        return path
    }
}

/// The meter reading, and the correction one tap of it makes.
///
/// The sign flips on the way through: a frame the meter says is 1.5 stops under
/// is a frame that wants +1.5 of Exposure. It replaces rather than accumulates,
/// because the reading is about what the camera is doing and doesn't move when
/// the develop exposure does — adding would double a correction already made,
/// and tapping twice should mean the same thing as tapping once.
private struct ExposureMeterReadout: View {

    @ObservedObject var meter: ExposureMeter
    /// Written, not watched. The readout has no reason to redraw because a
    /// slider somewhere else moved.
    let look: LookModel

    var body: some View {
        let offset = meter.offset
        let magnitude = abs(offset)

        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            // By hand, like the slider: a correction the
            // photographer asked for is not one Night gets to put back.
            look.setByHand(.exposure, to: min(max(-offset, -5), 5))
        } label: {
            Text(magnitude < 0.05 ? "0.0 EV" : String(format: "%+.1f EV", offset))
                .font(.system(size: 10, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(magnitude >= 1.5 ? Color.snapAccent
                                 : .white.opacity(magnitude >= 0.5 ? 0.8 : 0.45))
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.15), value: magnitude >= 1.5)
        .accessibilityLabel("Exposure meter")
        .accessibilityHint("Applies the reading to the exposure setting")
    }
}

/// Auto, the shutter, the ISO, manual — the four cells beside the frame.
///
/// The two in the middle are the settings themselves rather than letters
/// standing for them: they read what the camera is actually running at, and
/// they say which of the two the photographer is holding by their colour —
/// yellow for pinned, grey for the camera's. Tapping one opens the row that
/// changes it.
///
/// Auto lets both go; manual takes both, wherever the camera had them. Neither
/// is ever yellow: yellow means a setting is being held, and those two are
/// about what is holding it.
///
/// Watches the meter itself, so a camera that moves its ISO four times a second
/// redraws four small cells rather than the whole screen.
private struct ExposureColumn: View {

    @ObservedObject var camera: CameraModel
    @ObservedObject var meter: ExposureMeter

    var onShutter: () -> Void
    var onISO: () -> Void
    var onAuto: () -> Void
    var onManual: () -> Void

    /// Wide enough for "1/8000" and for "ISO 6400", and no wider — the middle
    /// of the row belongs to the shutter and the two discs beside it.
    private static let width: CGFloat = 58

    private var shutterLabel: String {
        camera.shutterSpeed?.label ?? ShutterSpeed.label(forSeconds: meter.duration)
    }

    private var isoLabel: String {
        "ISO " + ISOSetting.label(camera.iso ?? meter.iso)
    }

    var body: some View {
        VStack(spacing: 0) {
            mode("A", isOn: camera.exposureMode == .auto, action: onAuto)
            value(shutterLabel, isPinned: camera.shutterSpeed != nil, action: onShutter)
            value(isoLabel, isPinned: camera.iso != nil, action: onISO)
            mode("M", isOn: camera.exposureMode == .manual, action: onManual)
        }
        .animation(.easeOut(duration: 0.12), value: camera.exposureMode)
    }

    private func mode(_ title: String,
                      isOn: Bool,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(isOn ? 0.9 : 0.35))
                // A fixed cell, so the column's height is a number CameraView
                // knows rather than whatever the font decides.
                .frame(width: ExposureColumn.width, height: CameraView.controlCellHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(isOn ? "on" : "off")
    }

    private func value(_ title: String,
                       isPinned: Bool,
                       action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(isPinned ? Color.snapAccent : .white.opacity(0.5))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: ExposureColumn.width, height: CameraView.controlCellHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(isPinned ? "set by hand" : "set by the camera")
    }
}

/// Indoor, Night and Infrared, above the shutter.
///
/// A house, a moon and a leaf, lit in the one colour this interface has for
/// something switched on. They lay a few settings over the base look rather than editing
/// it — see `SubProfile` — so the panel's sliders go on showing the base while
/// one of these is on, and switching it off puts the frame back exactly.
///
/// Watches the look itself, so a toggle redraws three glyphs rather than the
/// whole camera screen.
private struct SubProfileToggles: View {

    @ObservedObject var look: LookModel

    var body: some View {
        HStack(spacing: 0) {
            ForEach(SubProfile.allCases) { subProfile in
                let isOn = look.profile.subProfiles.contains(subProfile)

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    look.profile.toggle(subProfile)
                } label: {
                    Image(systemName: subProfile.symbol)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(isOn ? Color.snapAccent : .white.opacity(0.5))
                        // Small glyphs, targets that meet half a gap past them.
                        .padding(.horizontal, CameraView.modeGlyphGap / 2)
                        .frame(height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(subProfile.label)
                .accessibilityValue(isOn ? "on" : "off")
            }
        }
        .animation(.easeOut(duration: 0.12), value: look.profile.subProfiles)
    }
}

/// Long exposure and double exposure, at the right of the row above the
/// shutter: an hourglass, and two squares one over the other. Each is lit in
/// the accent while it is on, and the two are one or the other. The squares
/// fill in while a first exposure waits, and tapping them then ends the double
/// exposure with the first kept on its own. Neither can be changed while a
/// frame is on the sensor.
///
/// The same glyph size, gap and targets as the sub-profiles beside them,
/// since they share the row.
private struct ShutterModeToggles: View {

    @ObservedObject var camera: CameraModel

    var body: some View {
        HStack(spacing: 0) {
            toggle(symbols: ["hourglass"],
                   showing: 0,
                   label: "Long exposure",
                   value: camera.isLongExposureOn ? "On" : "Off",
                   isOn: camera.isLongExposureOn) {
                camera.toggleLongExposure()
            }

            toggle(symbols: ["square.on.square", "square.filled.on.square"],
                   showing: camera.isHoldingExposure ? 1 : 0,
                   label: "Double exposure",
                   value: camera.isHoldingExposure ? "First exposure taken"
                       : camera.isDoubleExposureOn ? "On" : "Off",
                   isOn: camera.isDoubleExposureOn) {
                camera.toggleDoubleExposure()
            }
        }
        .disabled(camera.isExposing)
        .animation(.easeOut(duration: 0.12), value: camera.isLongExposureOn)
        .animation(.easeOut(duration: 0.12), value: camera.isDoubleExposureOn)
    }

    /// One switch. Every glyph it can show is laid in at once and all but one
    /// hidden, so the switch is as wide as the widest of them whichever is up:
    /// the squares filling in mustn't nudge the hourglass beside them.
    private func toggle(symbols: [String],
                        showing: Int,
                        label: String,
                        value: String,
                        isOn: Bool,
                        action: @escaping () -> Void) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            ZStack(alignment: .trailing) {
                ForEach(Array(symbols.enumerated()), id: \.offset) { index, symbol in
                    Image(systemName: symbol)
                        .opacity(index == showing ? 1 : 0)
                }
            }
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(isOn ? Color.snapAccent : .white.opacity(0.5))
            .padding(.horizontal, CameraView.modeGlyphGap / 2)
            .frame(height: 26)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(value)
    }
}

/// The shutter, wearing whatever ring the shutter's mode gives it.
///
/// A plain ring ordinarily; for a long exposure, a ring that fills as the time
/// passes, around a grey disc counting the seconds down; for a double
/// exposure, two halves lit as the two are taken. Each is its own view so that
/// only the shutter watches what it shows — a long exposure's ring is redrawn
/// every frame, and nothing else on the screen needs to be.
private struct ShutterControl: View {

    @ObservedObject var camera: CameraModel

    var body: some View {
        if camera.isLongExposureOn {
            LongExposureShutter(camera: camera, clock: camera.longExposureClock)
        } else if camera.isDoubleExposureOn {
            ShutterButton(isBusy: camera.isShutterBusy,
                          ring: .halves(first: camera.doubleExposuresTaken >= 1,
                                        second: camera.doubleExposuresTaken >= 2)) {
                camera.capture()
            }
        } else {
            ShutterButton(isBusy: camera.isShutterBusy) { camera.capture() }
        }
    }
}

/// The long exposure's shutter: a segment of ring for each second on the dial.
/// The ring is drawn from when the exposure opened and how long it lasts, on a
/// timeline that only runs while it is open, so each second's segment fills
/// smoothly across its second rather than all at once at the end of it; the
/// count in the disc is the clock's.
private struct LongExposureShutter: View {

    @ObservedObject var camera: CameraModel
    @ObservedObject var clock: LongExposureClock

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: clock.window == nil)) { context in
            ShutterButton(isBusy: camera.isShutterBusy,
                          ring: .progress(clock.progress(at: context.date),
                                          seconds: camera.longExposureSeconds),
                          count: clock.remaining.map { String($0) }) {
                camera.capture()
            }
        }
    }
}

/// The wheel at the right of the shutter row, on the camera's own exposure
/// compensation.
///
/// It used to move the develop Exposure, the same value as the panel's
/// slider. That darkens a picture that has already been taken, and a
/// highlight that came off the sensor as white stays white however dark the
/// rest goes — so a patch of sunlit flowers never came back. Moving the
/// meter's target instead takes in less light, which is the only way they
/// do. The panel's slider is still the develop Exposure, for re-developing.
///
/// Thirds of a stop across ±3, the step and the reach of a camera's dial: a
/// whole stop is too coarse to set a highlight by.
///
/// With long exposure on, the same wheel is its timer instead: two seconds to
/// thirty, in whole seconds. Compensation has no place there — the frames are
/// exposed where the meter puts them — and the dial is the one control on the
/// screen already shaped like something that is turned to a length of time.
private struct ExposureControl: View {

    @ObservedObject var camera: CameraModel

    var body: some View {
        if camera.isLongExposureOn {
            LongExposureDial(camera: camera, clock: camera.longExposureClock)
        } else {
            ExposureWheel(value: $camera.exposureBias, scale: .compensation)
        }
    }
}

/// The wheel in seconds. While an exposure is open its readout counts down,
/// and the rim is held where it was set: the time being taken is the time on
/// the dial.
private struct LongExposureDial: View {

    @ObservedObject var camera: CameraModel
    @ObservedObject var clock: LongExposureClock

    var body: some View {
        ExposureWheel(value: Binding(get: { Float(camera.longExposureSeconds) },
                                     set: { camera.longExposureSeconds = Int($0.rounded()) }),
                      scale: .seconds,
                      countdown: clock.remaining)
            .allowsHitTesting(!camera.isExposing)
    }
}

/// The saved frame in the viewer, with the frames either side of it laid out
/// beside it the way they sit along a strip of film.
///
/// A swipe used to be a cut: the finger moved, nothing on screen did, and on
/// lifting the next photograph simply replaced the last. Now the frame is
/// *held*. It follows the finger one point for one point, the neighbour it is
/// being pulled towards slides in after it across a thin black gap, and
/// letting go carries the pair on to the next stop — or back to this one, if
/// the pull was short and slow. Far enough is a third of the frame; a flick
/// that is going to carry that far counts as well, so a quick swipe turns the
/// page without having to be a long one.
///
/// At either end of the roll there is nothing to pull in, and the frame gives
/// a little and comes back rather than sliding off into black — the same stop
/// the swipe always had, now felt rather than only obeyed.
///
/// The neighbours are real frames, loaded as soon as they are laid out, so the
/// one that arrives is already the photograph rather than a square waiting to
/// become one. Only the frame in the middle develops its negative for the
/// peek: that is the expensive half, and a neighbour never needs it until it
/// is the one in the middle.
private struct ShotReel: View {

    @ObservedObject var store: ShotStore
    let shot: Shot
    let edge: CGFloat
    @Binding var showsRAW: Bool
    /// Called once the frame has come to rest at its new stop, with the same
    /// step a swipe has always made: +1 for the older frame, −1 the newer.
    var onStep: (Int) -> Void
    var onLoupe: () -> Void

    /// How far the reel has been pulled off its stop.
    @State private var offset: CGFloat = 0
    /// Which way this drag decided to go on its first move. Decided once, so a
    /// drag that starts sideways never becomes a loupe on the way, and one
    /// that starts down never drags the frame along.
    @State private var axis: Axis? = nil
    /// Where the drag was when it was decided. Taken off what follows, so the
    /// frame starts from where it is rather than jumping the recogniser's
    /// minimum distance in one go.
    @State private var grabbedAt: CGFloat = 0
    /// True while the reel is carrying a frame on to its next stop, during
    /// which a new drag has nothing to take hold of.
    @State private var isTurning = false
    @GestureState private var isDragging = false

    /// The black between two frames, which is what makes them read as two
    /// frames on one strip rather than one wide picture.
    private static let gap: CGFloat = 10

    /// From one stop to the next.
    private var pitch: CGFloat { edge + ShotReel.gap }

    private struct Frame: Identifiable {
        let shot: Shot
        /// −1 the newer frame at the left, 0 this one, +1 the older at the
        /// right — the way the strip under it runs.
        let position: Int
        var id: UUID { shot.id }
    }

    /// This frame and whichever neighbours it has. The one in the middle is
    /// the viewer's own copy rather than the roll's, as it always was.
    private var frames: [Frame] {
        let shots = store.shots
        guard let index = shots.firstIndex(where: { $0.id == shot.id }) else {
            return [Frame(shot: shot, position: 0)]
        }
        return (-1...1).compactMap { position -> Frame? in
            if position == 0 { return Frame(shot: shot, position: 0) }
            guard shots.indices.contains(index + position) else { return nil }
            return Frame(shot: shots[index + position], position: position)
        }
    }

    var body: some View {
        ZStack {
            // Keyed by the frame rather than by the slot, so the neighbour
            // that arrives is the same view that was sliding in — already
            // loaded — rather than a fresh one starting from black.
            ForEach(frames) { frame in
                let isCurrent = frame.position == 0

                ShotView(store: store,
                         shot: frame.shot,
                         edge: edge,
                         showsRAW: isCurrent ? $showsRAW : .constant(false),
                         isCurrent: isCurrent)
                    .frame(width: edge, height: edge)
                    .clipped()
                    .offset(x: CGFloat(frame.position) * pitch + offset)
                    // Only the frame in the middle can be held to peek.
                    .allowsHitTesting(isCurrent)
            }
        }
        .frame(width: edge, height: edge)
        .contentShape(Rectangle())
        .gesture(drag)
        // A drag the system took back never reaches `onEnded`. Whatever it
        // left the reel holding is put down here instead.
        .onChange(of: isDragging) { _, dragging in
            guard !dragging else { return }
            axis = nil
            if !isTurning, offset != 0 { settle(velocity: 0) }
        }
    }

    /// Sideways carries the reel, down opens the loupe — the same two
    /// directions, and the same distances, the swipe always had.
    private var drag: some Gesture {
        DragGesture(minimumDistance: 24, coordinateSpace: .local)
            .updating($isDragging) { _, dragging, _ in dragging = true }
            .onChanged { value in
                guard !isTurning else { return }
                let translation = value.translation
                if axis == nil {
                    axis = abs(translation.width) > abs(translation.height) ? .horizontal : .vertical
                    grabbedAt = translation.width
                }
                guard axis == .horizontal else { return }
                offset = resisted(translation.width - grabbedAt)
            }
            .onEnded { value in
                let decided = axis
                axis = nil
                guard !isTurning else { return }

                guard decided == .horizontal else {
                    if value.translation.height > 44 { onLoupe() }
                    return
                }

                let travel = value.translation.width - grabbedAt
                let flung = value.predictedEndTranslation.width - grabbedAt
                // Leftward carries the frame towards the older one, as the
                // strip runs.
                let direction = travel < 0 ? 1 : -1
                let isFarEnough = abs(travel) > edge / 3
                let isFlung = abs(flung) > edge * 0.6
                    && (flung < 0) == (travel < 0)
                    && abs(travel) > 24

                if (isFarEnough || isFlung), hasNeighbour(direction) {
                    turn(direction, velocity: value.velocity.width)
                } else {
                    settle(velocity: value.velocity.width)
                }
            }
    }

    private func hasNeighbour(_ direction: Int) -> Bool {
        frames.contains { $0.position == direction }
    }

    /// One for one towards a frame that is there; a quarter as far towards
    /// the end of the roll, so the stop is felt rather than hit.
    private func resisted(_ travel: CGFloat) -> CGFloat {
        hasNeighbour(travel < 0 ? 1 : -1) ? travel : travel * 0.25
    }

    /// Carries the reel on to the next stop at the speed the finger let go of
    /// it, and only then tells the viewer which frame is up. The swap happens
    /// with nothing moving, so it can't be seen: the neighbour is already
    /// exactly where the frame in the middle is drawn.
    private func turn(_ direction: Int, velocity: CGFloat) {
        let target = -CGFloat(direction) * pitch
        isTurning = true
        withAnimation(carry(from: offset, to: target, velocity: velocity)) {
            offset = target
        } completion: {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                onStep(direction)
                offset = 0
            }
            isTurning = false
        }
    }

    private func settle(velocity: CGFloat) {
        withAnimation(carry(from: offset, to: 0, velocity: velocity)) {
            offset = 0
        }
    }

    /// A spring that starts at the speed the finger was moving, so a flick
    /// carries on as a flick and a slow pull arrives slowly. SwiftUI takes the
    /// velocity as a fraction of the distance left to travel.
    private func carry(from start: CGFloat, to end: CGFloat, velocity: CGFloat) -> Animation {
        let distance = end - start
        let relative = abs(distance) > 1 ? velocity / distance : 0
        return .interpolatingSpring(duration: 0.34,
                                    bounce: 0,
                                    initialVelocity: Double(min(max(relative, 0), 12)))
    }
}

/// A saved frame shown in the viewer area.
///
/// Holding on it swaps to the negative — same square, no look — so the two can
/// be compared without leaving the screen.
private struct ShotView: View {

    @ObservedObject var store: ShotStore
    let shot: Shot
    let edge: CGFloat
    @Binding var showsRAW: Bool
    /// False for a neighbour lying beside the frame in the reel, which shows
    /// its JPEG and leaves its negative alone until it is the one in the
    /// middle.
    var isCurrent = true

    @State private var jpeg: UIImage? = nil
    @State private var raw: UIImage? = nil
    /// Which frame `raw` was developed for. The view can be handed another
    /// frame, and a negative from the last one is not a peek at this one.
    @State private var rawID: UUID? = nil

    private var hasRAW: Bool { store.rawURL(for: shot) != nil }
    private var isRAWReady: Bool { rawID == shot.id && raw != nil }

    var body: some View {
        ZStack {
            Color.black

            if let image = (showsRAW && isRAWReady ? raw : jpeg) ?? jpeg {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            }
        }
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: 0.25, pressing: { pressing in
            if !pressing { showsRAW = false }
        }, perform: {
            guard hasRAW, isRAWReady else { return }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            showsRAW = true
        })
        .task(id: shot.id) {
            if isCurrent { showsRAW = false }
            let pixels = edge * 3

            let jpegURL = store.imageURL(for: shot)
            jpeg = await Task.detached(priority: .userInitiated) {
                ShotStore.image(at: jpegURL, maxPixelSize: pixels)
            }.value
        }
        // Developed up front, not on the gesture — demosaicing takes long
        // enough that peeking would otherwise stutter. Keyed to whether this
        // is the frame in the middle, so a neighbour that slides in starts
        // developing the moment it arrives, and only then.
        .task(id: isCurrent ? shot.id : nil) {
            guard isCurrent, rawID != shot.id,
                  let rawURL = store.rawURL(for: shot) else { return }
            let pixels = edge * 3
            let profile = shot.profile
            let id = shot.id
            let developed = await Task.detached(priority: .utility) {
                RAWDeveloper.previewImage(at: rawURL,
                                          profile: profile,
                                          maxPixelSize: pixels,
                                          context: CIContext(options: [.cacheIntermediates: false]))
            }.value
            raw = developed
            rawID = id
        }
    }
}
