//
//  RollGridView.swift
//  Snap
//
//  The wall of squares itself, as a UIKit collection view.
//
//  It was a SwiftUI `LazyVGrid`, and it lagged: every square decoded its frame
//  from the full-resolution JPEG each time it came into view, ticking one
//  re-evaluated the whole wall, and the single tap waited on SwiftUI's double
//  tap to fail before it did anything. A collection view reuses its cells,
//  draws a tick by changing one cell, and answers a tap the moment the finger
//  lifts — and it is what the three gestures Photos has taught everybody are
//  built on:
//
//  - **Swipe to select.** In Select, a drag that starts sideways on a square
//    ticks every square between where it started and where the finger is, in
//    the order the wall reads — or unticks them, if the first square was
//    already ticked. Squares the finger passes back over go back to how they
//    were. Near the top or the bottom of the wall it scrolls, faster the
//    closer the finger is to the edge. A drag that starts up or down scrolls.
//  - **Hold to look.** Holding a square puts the frame up whole over the
//    wall; letting go puts the wall back. Nothing is opened and nothing moves.
//  - **Pinch to resize.** Spreading two fingers makes the squares larger and
//    fewer across, pinching makes them smaller and more; the wall follows the
//    fingers and settles on the nearest of one, two, three, five or seven
//    across when they lift. The square under the fingers stays under them.
//
//  The SwiftUI side keeps everything that is a decision — what is ticked, how
//  many across, what is being held up — and this keeps everything that is a
//  touch.
//

import SwiftUI
import UIKit

struct RollGridView: UIViewRepresentable {

    /// Asked for file locations only; the frames themselves come in `shots`.
    let store: ShotStore
    var shots: [Shot]
    var columns: Int
    /// Nil while looking, the ticked frames while picking.
    var selection: Set<UUID>?
    /// A frame to bring to the top of the wall, once.
    var scrollTarget: UUID?

    var onOpen: (Shot) -> Void
    var onToggleFavorite: (Shot) -> Void
    var onSelectionChange: (Set<UUID>) -> Void
    var onColumnsChange: (Int) -> Void
    /// The frame being held up, and nil when it is let go.
    var onPreview: (Shot?) -> Void
    var onScrollTargetReached: () -> Void

    /// How many across the wall can be. Photos' own steps, with one and two
    /// added at the large end: a frame across the whole width is the closest
    /// look the wall gives without leaving it, which is what deciding what to
    /// delete wants.
    static let columnLevels = [1, 2, 3, 5, 7]
    static let defaultColumns = 3

    /// Whatever was stored, as one of the steps the wall actually has.
    static func validColumns(_ columns: Int) -> Int {
        columnLevels.min { abs($0 - columns) < abs($1 - columns) } ?? defaultColumns
    }

    func makeCoordinator() -> RollGridController {
        RollGridController()
    }

    func makeUIView(context: Context) -> UIView {
        context.coordinator.parent = self
        return context.coordinator.makeView()
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.update()
    }

    static func dismantleUIView(_ uiView: UIView, coordinator: RollGridController) {
        coordinator.tearDown()
    }
}

// MARK: - Controller

final class RollGridController: NSObject,
                                UICollectionViewDelegate,
                                UICollectionViewDataSourcePrefetching,
                                UIGestureRecognizerDelegate {

    var parent: RollGridView!

    /// Clips the collection view while a pinch has it scaled, so the wall
    /// never spills over the bar above it.
    private let container = UIView()
    private let layout = SquareGridLayout()
    private var collectionView: UICollectionView!
    private var dataSource: UICollectionViewDiffableDataSource<Int, UUID>!

    /// The wall's order, and the frames it is made of.
    private var ids: [UUID] = []
    private var shotsByID: [UUID: Shot] = [:]
    private var appliedShots: [Shot]? = nil
    private var selection: Set<UUID>? = nil
    private var lastScrollTarget: UUID? = nil
    private var prefetches: [IndexPath: ThumbnailRequest] = [:]

    private var doubleTap: UITapGestureRecognizer!
    private var browseTap: UITapGestureRecognizer!
    private var selectTap: UITapGestureRecognizer!
    private var longPress: UILongPressGestureRecognizer!
    private var selectPan: UIPanGestureRecognizer!
    private var pinch: UIPinchGestureRecognizer!

    private var isPreviewing = false

    /// A swipe across the wall that is ticking or unticking as it goes.
    private struct Sweep {
        /// Where it started, by index in the wall.
        var anchor: Int
        /// Ticking, or unticking — decided by the first square, as in Photos.
        var selects: Bool
        /// What was ticked before it started, which is what the squares it
        /// leaves behind go back to.
        var original: Set<UUID>
        /// The last index it reached, so a finger resting on one square
        /// doesn't redo the same work every frame.
        var current: Int
        /// Where the finger is, in the container's coordinates — fixed to the
        /// screen rather than to the content, which is what lets the
        /// autoscroll keep extending the sweep under a finger that has stopped.
        var finger: CGPoint
    }
    private var sweep: Sweep? = nil
    private var displayLink: CADisplayLink? = nil
    private var lastTick: CFTimeInterval = 0

    /// A pinch in progress.
    private struct Pinch {
        /// How many across when it started.
        var startColumns: CGFloat
        /// The point the wall scales about, in the container's coordinates.
        var anchor: CGPoint
        /// How many across the squares currently look, which is fractional
        /// while the fingers are down.
        var visual: CGFloat
    }
    private var pinchState: Pinch? = nil
    /// True while a pinch that has lifted is animating to its step.
    private var isSettling = false

    // MARK: Building

    func makeView() -> UIView {
        container.clipsToBounds = true
        container.backgroundColor = .black

        layout.columns = RollGridView.validColumns(parent.columns)

        let collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.backgroundColor = .black
        collectionView.alwaysBounceVertical = true
        collectionView.showsVerticalScrollIndicator = false
        // Taps are this controller's own, so a single one can act at once in
        // Select and a double one can keep a frame while looking.
        collectionView.allowsSelection = false
        collectionView.delegate = self
        collectionView.prefetchDataSource = self
        collectionView.register(RollGridCell.self, forCellWithReuseIdentifier: RollGridCell.reuseIdentifier)
        // Pinned by constraints rather than by frame: a pinch scales it with a
        // transform, and a frame set under a transform means nothing.
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(collectionView)
        NSLayoutConstraint.activate([
            collectionView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            collectionView.topAnchor.constraint(equalTo: container.topAnchor),
            collectionView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
        self.collectionView = collectionView

        dataSource = UICollectionViewDiffableDataSource<Int, UUID>(collectionView: collectionView) {
            [weak self] collectionView, indexPath, id in
            let cell = collectionView.dequeueReusableCell(withReuseIdentifier: RollGridCell.reuseIdentifier,
                                                          for: indexPath) as! RollGridCell
            self?.configure(cell, id: id)
            return cell
        }

        installGestures()
        update()
        return container
    }

    func tearDown() {
        stopAutoscroll()
        for request in prefetches.values { request.cancel() }
        prefetches.removeAll()
    }

    private func installGestures() {
        doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2

        // Two single taps rather than one that changes its mind: while
        // looking, the tap waits to see whether a second is coming, since two
        // keep the frame; while picking there is no second meaning to wait
        // for, so the tick lands as the finger lifts.
        browseTap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        browseTap.require(toFail: doubleTap)
        selectTap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))

        longPress = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
        longPress.minimumPressDuration = 0.3

        for tap in [doubleTap!, browseTap!, selectTap!] {
            tap.require(toFail: longPress)
        }

        selectPan = UIPanGestureRecognizer(target: self, action: #selector(handleSelectPan(_:)))
        selectPan.maximumNumberOfTouches = 1

        pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))

        for recognizer in [doubleTap!, browseTap!, selectTap!, longPress!, selectPan!, pinch!] as [UIGestureRecognizer] {
            recognizer.delegate = self
            collectionView.addGestureRecognizer(recognizer)
        }

        // Scrolling waits for the sideways swipe to decide. That happens on the
        // same movement scrolling would start on, and the swipe declines at
        // once unless the wall is being picked from and the drag is sideways.
        collectionView.panGestureRecognizer.require(toFail: selectPan)
        // Two fingers pinch rather than scroll.
        collectionView.panGestureRecognizer.maximumNumberOfTouches = 1
    }

    // MARK: Updating from SwiftUI

    func update() {
        guard let parent, collectionView != nil else { return }

        applyShots(parent.shots)

        let columns = RollGridView.validColumns(parent.columns)
        if pinchState == nil, !isSettling, columns != layout.columns {
            relayout(to: columns,
                     around: CGPoint(x: container.bounds.midX, y: container.bounds.midY),
                     crossfade: false)
        }

        // A sweep is ahead of whatever SwiftUI last heard, so it wins until
        // it ends.
        if sweep == nil, parent.selection != selection {
            selection = parent.selection
            refreshSelection()
        }

        if let target = parent.scrollTarget {
            if target != lastScrollTarget {
                lastScrollTarget = target
                if let index = ids.firstIndex(of: target) {
                    collectionView.scrollToItem(at: IndexPath(item: index, section: 0),
                                                at: .top,
                                                animated: true)
                }
                // Not during the update that asked: SwiftUI's state can't be
                // written from inside its own pass.
                DispatchQueue.main.async { [weak self] in self?.parent.onScrollTargetReached() }
            }
        } else {
            lastScrollTarget = nil
        }
    }

    private func applyShots(_ shots: [Shot]) {
        // Arrays compare by storage first, so an unchanged roll costs nothing
        // here however often the screen above it redraws.
        guard shots != appliedShots else { return }
        let isFirst = appliedShots == nil
        let previous = shotsByID

        var order: [UUID] = []
        var byID: [UUID: Shot] = [:]
        order.reserveCapacity(shots.count)
        for shot in shots where byID[shot.id] == nil {
            order.append(shot.id)
            byID[shot.id] = shot
        }
        ids = order
        shotsByID = byID
        appliedShots = shots

        var snapshot = NSDiffableDataSourceSnapshot<Int, UUID>()
        snapshot.appendSections([0])
        snapshot.appendItems(order, toSection: 0)
        // A frame that is still here but has changed — kept, let go, given a
        // caption — keeps its cell and has its marks redrawn.
        let changed = order.filter { id in
            guard let before = previous[id], let after = byID[id] else { return false }
            return before != after
        }
        if !changed.isEmpty {
            snapshot.reconfigureItems(changed)
        }
        dataSource.apply(snapshot, animatingDifferences: !isFirst)
    }

    // MARK: Cells

    private var displayScale: CGFloat {
        let scale = collectionView.traitCollection.displayScale
        return scale > 0 ? scale : 3
    }

    private var pixelSize: CGFloat {
        layout.itemEdge * displayScale
    }

    private func configure(_ cell: RollGridCell, id: UUID) {
        guard let shot = shotsByID[id] else { return }
        cell.configure(shot: shot, url: parent.store.imageURL(for: shot), pixels: pixelSize)
        cell.setSelectionState(isSelecting: selection != nil,
                               isPicked: selection?.contains(id) == true)
    }

    private func refreshSelection() {
        for case let cell as RollGridCell in collectionView.visibleCells {
            guard let id = cell.shotID else { continue }
            cell.setSelectionState(isSelecting: selection != nil,
                                   isPicked: selection?.contains(id) == true)
        }
    }

    /// After the squares change size: anything now drawn larger than it was
    /// decoded for is fetched again, sharper.
    private func refreshVisibleImages() {
        let pixels = pixelSize
        for case let cell as RollGridCell in collectionView.visibleCells {
            guard let id = cell.shotID, let shot = shotsByID[id] else { continue }
            cell.loadImage(id: id, url: parent.store.imageURL(for: shot), pixels: pixels)
        }
    }

    private func shot(at index: Int?) -> Shot? {
        guard let index, ids.indices.contains(index) else { return nil }
        return shotsByID[ids[index]]
    }

    private func setSelection(_ new: Set<UUID>) {
        guard new != selection else { return }
        selection = new
        refreshSelection()
        parent.onSelectionChange(new)
    }

    // MARK: Prefetching

    func collectionView(_ collectionView: UICollectionView, prefetchItemsAt indexPaths: [IndexPath]) {
        let pixels = pixelSize
        for indexPath in indexPaths {
            guard let shot = shot(at: indexPath.item),
                  ThumbnailCache.shared.cachedImage(for: shot.id, pixels: pixels) == nil else { continue }
            prefetches[indexPath]?.cancel()
            prefetches[indexPath] = ThumbnailCache.shared.load(id: shot.id,
                                                              from: parent.store.imageURL(for: shot),
                                                              pixels: pixels) { [weak self] _ in
                self?.prefetches[indexPath] = nil
            }
        }
    }

    func collectionView(_ collectionView: UICollectionView, cancelPrefetchingForItemsAt indexPaths: [IndexPath]) {
        for indexPath in indexPaths {
            prefetches.removeValue(forKey: indexPath)?.cancel()
        }
    }

    // MARK: Gesture gating

    func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
        let isSelecting = selection != nil
        if recognizer === browseTap || recognizer === doubleTap {
            return !isSelecting && pinchState == nil
        }
        if recognizer === selectTap {
            return isSelecting && pinchState == nil
        }
        if recognizer === longPress {
            return pinchState == nil && !isSettling && sweep == nil
        }
        if recognizer === selectPan {
            guard isSelecting, !isPreviewing, pinchState == nil, !isSettling else { return false }
            let velocity = selectPan.velocity(in: collectionView)
            guard abs(velocity.x) > abs(velocity.y) else { return false }
            return layout.index(at: selectPan.location(in: collectionView)) != nil
        }
        if recognizer === pinch {
            return !isSettling && sweep == nil && !isPreviewing
        }
        return true
    }

    /// A touch that lands on a wall still coasting from a flick only stops
    /// it — it doesn't open, tick or hold up whatever square happened to be
    /// passing under the finger.
    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        if recognizer === browseTap || recognizer === doubleTap
            || recognizer === selectTap || recognizer === longPress {
            return !collectionView.isDecelerating
        }
        return true
    }

    // MARK: Taps

    @objc private func handleTap(_ recognizer: UITapGestureRecognizer) {
        guard let shot = shot(at: layout.index(at: recognizer.location(in: collectionView))) else { return }
        if var picked = selection {
            if picked.contains(shot.id) {
                picked.remove(shot.id)
            } else {
                picked.insert(shot.id)
            }
            setSelection(picked)
        } else {
            parent.onOpen(shot)
        }
    }

    @objc private func handleDoubleTap(_ recognizer: UITapGestureRecognizer) {
        guard selection == nil,
              let shot = shot(at: layout.index(at: recognizer.location(in: collectionView))) else { return }
        parent.onToggleFavorite(shot)
    }

    // MARK: Hold to look

    @objc private func handleLongPress(_ recognizer: UILongPressGestureRecognizer) {
        switch recognizer.state {
        case .began:
            guard let shot = shot(at: layout.index(at: recognizer.location(in: collectionView))) else {
                // Held on the gap below the last row: nothing to show.
                recognizer.isEnabled = false
                recognizer.isEnabled = true
                return
            }
            isPreviewing = true
            // The wall holds still under a frame being looked at.
            collectionView.isScrollEnabled = false
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            parent.onPreview(shot)
        case .ended, .cancelled, .failed:
            endPreview()
        default:
            break
        }
    }

    private func endPreview() {
        guard isPreviewing else { return }
        isPreviewing = false
        collectionView.isScrollEnabled = true
        parent.onPreview(nil)
    }

    // MARK: Swipe to select

    @objc private func handleSelectPan(_ recognizer: UIPanGestureRecognizer) {
        switch recognizer.state {
        case .began:
            guard let selection,
                  let anchor = layout.index(at: recognizer.location(in: collectionView)),
                  ids.indices.contains(anchor) else { return }
            sweep = Sweep(anchor: anchor,
                          selects: !selection.contains(ids[anchor]),
                          original: selection,
                          current: -1,
                          finger: recognizer.location(in: container))
            extendSweep(to: anchor)
            startAutoscroll()
        case .changed:
            sweep?.finger = recognizer.location(in: container)
            extendSweepToFinger()
        default:
            sweep = nil
            stopAutoscroll()
        }
    }

    private func extendSweepToFinger() {
        guard let sweep else { return }
        let point = container.convert(sweep.finger, to: collectionView)
        extendSweep(to: layout.nearestIndex(to: point))
    }

    /// Ticks (or unticks) everything from where the sweep started to `index`,
    /// in reading order, and puts everything outside that back how it was.
    private func extendSweep(to index: Int) {
        guard var sweep, index != sweep.current, !ids.isEmpty else { return }
        sweep.current = index
        self.sweep = sweep

        var next = sweep.original
        for i in min(sweep.anchor, index)...max(sweep.anchor, index) where ids.indices.contains(i) {
            if sweep.selects {
                next.insert(ids[i])
            } else {
                next.remove(ids[i])
            }
        }
        setSelection(next)
    }

    private func startAutoscroll() {
        stopAutoscroll()
        lastTick = 0
        let link = CADisplayLink(target: self, selector: #selector(autoscrollTick(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    private func stopAutoscroll() {
        displayLink?.invalidate()
        displayLink = nil
    }

    /// Scrolls while a sweeping finger is near the top or bottom of the wall,
    /// faster the nearer it is, and carries the sweep along with it.
    @objc private func autoscrollTick(_ link: CADisplayLink) {
        guard let sweep else {
            stopAutoscroll()
            return
        }
        let elapsed = lastTick == 0 ? 1.0 / 60 : min(link.timestamp - lastTick, 0.05)
        lastTick = link.timestamp

        let zone: CGFloat = 72
        let insets = collectionView.adjustedContentInset
        let top = insets.top
        let bottom = container.bounds.height - insets.bottom
        let y = sweep.finger.y

        var depth: CGFloat = 0
        if y < top + zone {
            depth = -min(1, (top + zone - y) / zone)
        } else if y > bottom - zone {
            depth = min(1, (y - (bottom - zone)) / zone)
        }
        guard depth != 0 else { return }

        // Slow at the edge of the zone, quick at the edge of the screen.
        let speed = 1400 * depth * abs(depth)
        let minY = -insets.top
        let maxY = max(minY, collectionView.contentSize.height + insets.bottom - collectionView.bounds.height)
        var offset = collectionView.contentOffset
        let newY = min(max(offset.y + speed * CGFloat(elapsed), minY), maxY)
        guard newY != offset.y else { return }
        offset.y = newY
        collectionView.contentOffset = offset
        extendSweepToFinger()
    }

    // MARK: Pinch

    @objc private func handlePinch(_ recognizer: UIPinchGestureRecognizer) {
        switch recognizer.state {
        case .began:
            // Stops a flick that was still coasting.
            collectionView.setContentOffset(collectionView.contentOffset, animated: false)
            let columns = CGFloat(layout.columns)
            pinchState = Pinch(startColumns: columns,
                               anchor: recognizer.location(in: container),
                               visual: columns)
            pinchChanged(recognizer.scale)
        case .changed:
            pinchChanged(recognizer.scale)
        case .ended, .cancelled, .failed:
            guard let state = pinchState else { return }
            pinchState = nil
            settle(from: state, velocity: recognizer.state == .ended ? recognizer.velocity : 0)
        default:
            break
        }
    }

    private func pinchChanged(_ scale: CGFloat) {
        guard var state = pinchState else { return }
        state.visual = rubberBanded(state.startColumns / max(scale, 0.01))
        pinchState = state
        show(visual: state.visual, anchor: state.anchor)
    }

    /// Past one across or seven, the wall still answers the fingers, but
    /// less and less: the end is felt rather than hit.
    private func rubberBanded(_ columns: CGFloat) -> CGFloat {
        let low = CGFloat(RollGridView.columnLevels.first!)
        let high = CGFloat(RollGridView.columnLevels.last!)
        if columns < low { return low * pow(columns / low, 0.35) }
        if columns > high { return high * pow(columns / high, 0.35) }
        return columns
    }

    /// Draws the wall at a fractional number across.
    ///
    /// The layout is always one of the real steps, scaled up to look like
    /// `visual`: the step at or just past it, so the scale is at or above one
    /// and the wall always covers the screen rather than shrinking away from
    /// its edges. Crossing a step lays the wall out again at the next one,
    /// with the squares the same size on screen as they were and the square
    /// under the fingers where it was; the rows reflow under a short
    /// crossfade. A little slack either side of a step keeps a hand resting
    /// on one from flickering between two layouts.
    private func show(visual: CGFloat, anchor: CGPoint) {
        let levels = RollGridView.columnLevels
        var rendered = layout.columns
        let below = levels.last { $0 < rendered }

        if visual > CGFloat(rendered) * 1.03,
           let up = levels.first(where: { CGFloat($0) >= visual }) {
            rendered = up
        } else if let below, visual < CGFloat(below) * 0.97 {
            rendered = levels.first { CGFloat($0) >= visual } ?? levels[0]
        }

        if rendered != layout.columns {
            relayout(to: rendered, around: anchor, crossfade: true)
        }
        applyScale(CGFloat(rendered) / visual, around: anchor)
    }

    /// The lifted pinch goes to the nearest step — or, after a quick spread
    /// or pinch, to the step it was heading for — and reports it.
    private func settle(from state: Pinch, velocity: CGFloat) {
        let levels = RollGridView.columnLevels
        let visual = min(max(state.visual, CGFloat(levels.first!)), CGFloat(levels.last!))
        let upper = levels.first { CGFloat($0) >= visual - 0.001 } ?? levels.last!
        let lower = levels.last { CGFloat($0) <= visual + 0.001 } ?? levels.first!

        let target: Int
        if upper == lower {
            target = upper
        } else if velocity > 0.5 {
            target = lower
        } else if velocity < -0.5 {
            target = upper
        } else {
            // Nearest by ratio rather than by count: two to three is as far
            // as three to five.
            target = log(visual / CGFloat(lower)) < log(CGFloat(upper) / visual) ? lower : upper
        }

        isSettling = true
        let rendered = CGFloat(layout.columns)
        let anchor = state.anchor

        UIView.animate(withDuration: 0.28,
                       delay: 0,
                       usingSpringWithDamping: 0.92,
                       initialSpringVelocity: 0,
                       options: [.allowUserInteraction, .beginFromCurrentState]) {
            self.applyScale(rendered / CGFloat(target), around: anchor)
        } completion: { _ in
            if target != self.layout.columns {
                self.relayout(to: target, around: anchor, crossfade: true)
            }
            self.applyScale(1, around: anchor)
            self.isSettling = false
            self.refreshVisibleImages()
            if self.parent.columns != target {
                self.parent.onColumnsChange(target)
            }
        }
    }

    /// Scales the wall about `anchor`, which stays where it is on screen.
    private func applyScale(_ scale: CGFloat, around anchor: CGPoint) {
        guard abs(scale - 1) > 0.0001 else {
            collectionView.transform = .identity
            return
        }
        let center = CGPoint(x: container.bounds.midX, y: container.bounds.midY)
        collectionView.transform = CGAffineTransform(translationX: (anchor.x - center.x) * (1 - scale),
                                                     y: (anchor.y - center.y) * (1 - scale))
            .scaledBy(x: scale, y: scale)
    }

    /// Lays the wall out at another number across, keeping the square that
    /// was under `anchor` under it — at the same point within the square, so
    /// the fingers stay on the same part of the same photograph.
    private func relayout(to columns: Int, around anchor: CGPoint, crossfade: Bool) {
        // The anchor is the fixed point of whatever scale is on the wall, so
        // what is under it on screen is what is under it in the layout.
        let content = CGPoint(x: collectionView.contentOffset.x + anchor.x,
                              y: collectionView.contentOffset.y + anchor.y)
        var anchorIndex: Int? = nil
        var within = CGPoint(x: 0.5, y: 0.5)
        if !ids.isEmpty {
            let index = layout.nearestIndex(to: content)
            let frame = layout.frame(at: index)
            anchorIndex = index
            within = CGPoint(x: min(max((content.x - frame.minX) / max(frame.width, 1), 0), 1),
                             y: min(max((content.y - frame.minY) / max(frame.height, 1), 0), 1))
        }

        if crossfade, let snapshot = container.snapshotView(afterScreenUpdates: false) {
            snapshot.frame = container.bounds
            snapshot.isUserInteractionEnabled = false
            container.addSubview(snapshot)
            UIView.animate(withDuration: 0.18, delay: 0, options: [.allowUserInteraction]) {
                snapshot.alpha = 0
            } completion: { _ in
                snapshot.removeFromSuperview()
            }
        }

        layout.columns = columns
        collectionView.layoutIfNeeded()

        if let anchorIndex {
            let frame = layout.frame(at: anchorIndex)
            let insets = collectionView.adjustedContentInset
            let minY = -insets.top
            let maxY = max(minY, collectionView.contentSize.height + insets.bottom - collectionView.bounds.height)
            let y = frame.minY + within.y * frame.height - anchor.y
            collectionView.contentOffset = CGPoint(x: -insets.left, y: min(max(y, minY), maxY))
            collectionView.layoutIfNeeded()
        }

        refreshVisibleImages()
    }
}

// MARK: - Layout

/// Squares, a fixed number across, in reading order, with the same thin gap
/// between them in both directions and above the first row and below the last.
final class SquareGridLayout: UICollectionViewLayout {

    var columns = RollGridView.defaultColumns {
        didSet {
            if columns != oldValue { invalidateLayout() }
        }
    }

    /// The 3pt of black the snapshots' wall uses too.
    let spacing: CGFloat = 3

    private var count = 0
    private var width: CGFloat = 0
    private var scale: CGFloat = 3

    override func prepare() {
        super.prepare()
        guard let collectionView else { return }
        count = collectionView.numberOfSections > 0 ? collectionView.numberOfItems(inSection: 0) : 0
        width = collectionView.bounds.width
        let displayScale = collectionView.traitCollection.displayScale
        scale = displayScale > 0 ? displayScale : 3
    }

    var itemEdge: CGFloat {
        max(1, (width - spacing * CGFloat(columns - 1)) / CGFloat(columns))
    }

    private var pitch: CGFloat { itemEdge + spacing }

    private var rows: Int {
        count == 0 ? 0 : (count + columns - 1) / columns
    }

    /// Edges are put on whole pixels, so no square has a soft side.
    private func snap(_ value: CGFloat) -> CGFloat {
        (value * scale).rounded() / scale
    }

    func frame(at index: Int) -> CGRect {
        let row = index / columns
        let column = index % columns
        let x = CGFloat(column) * pitch
        let y = spacing + CGFloat(row) * pitch
        return CGRect(x: snap(x),
                      y: snap(y),
                      width: snap(x + itemEdge) - snap(x),
                      height: snap(y + itemEdge) - snap(y))
    }

    override var collectionViewContentSize: CGSize {
        guard rows > 0 else { return CGSize(width: width, height: 0) }
        return CGSize(width: width,
                      height: spacing * 2 + CGFloat(rows) * itemEdge + CGFloat(rows - 1) * spacing)
    }

    override func layoutAttributesForElements(in rect: CGRect) -> [UICollectionViewLayoutAttributes]? {
        guard rows > 0 else { return [] }
        let first = max(0, Int(floor((rect.minY - spacing) / pitch)))
        let last = min(rows - 1, Int(floor((rect.maxY - spacing) / pitch)))
        guard first <= last else { return [] }

        var result: [UICollectionViewLayoutAttributes] = []
        result.reserveCapacity((last - first + 1) * columns)
        for row in first...last {
            for column in 0..<columns {
                let index = row * columns + column
                guard index < count else { break }
                result.append(attributes(at: index))
            }
        }
        return result
    }

    override func layoutAttributesForItem(at indexPath: IndexPath) -> UICollectionViewLayoutAttributes? {
        guard indexPath.item < count else { return nil }
        return attributes(at: indexPath.item)
    }

    private func attributes(at index: Int) -> UICollectionViewLayoutAttributes {
        let attributes = UICollectionViewLayoutAttributes(forCellWith: IndexPath(item: index, section: 0))
        attributes.frame = frame(at: index)
        return attributes
    }

    override func shouldInvalidateLayout(forBoundsChange newBounds: CGRect) -> Bool {
        newBounds.width != width
    }

    /// The square at a point in the content, counting the gap after each
    /// square as part of it. Nil past the last square or above the first row.
    func index(at point: CGPoint) -> Int? {
        guard count > 0, point.x >= 0, point.x < width else { return nil }
        let row = Int(floor((point.y - spacing) / pitch))
        guard row >= 0, row < rows else { return nil }
        let column = min(columns - 1, Int(floor(point.x / pitch)))
        let index = row * columns + column
        return index < count ? index : nil
    }

    /// The square nearest a point anywhere, clamped to the wall: a sweep that
    /// runs off the bottom reaches the last frame rather than nothing.
    func nearestIndex(to point: CGPoint) -> Int {
        guard count > 0 else { return 0 }
        let row = min(max(Int(floor((point.y - spacing) / pitch)), 0), rows - 1)
        let column = min(max(Int(floor(point.x / pitch)), 0), columns - 1)
        return min(row * columns + column, count - 1)
    }
}

// MARK: - Cell

/// One frame on the wall, wearing the same marks `ShotThumbnail` does: a dot
/// or a square at the top right for where it came from, a heart at the bottom
/// left when it is kept, and while picking, a circle at the bottom right.
final class RollGridCell: UICollectionViewCell {

    static let reuseIdentifier = "RollGridCell"

    private static let inset: CGFloat = 5
    private static let accent = UIColor(Color.snapAccent)

    private static let pickedImage = UIImage(
        systemName: "checkmark.circle.fill",
        withConfiguration: UIImage.SymbolConfiguration(pointSize: 15)
            .applying(UIImage.SymbolConfiguration(paletteColors: [.white, RollGridCell.accent]))
    )?.withRenderingMode(.alwaysOriginal)

    private static let unpickedImage = UIImage(
        systemName: "circle",
        withConfiguration: UIImage.SymbolConfiguration(pointSize: 15)
            .applying(UIImage.SymbolConfiguration(paletteColors: [UIColor(white: 1, alpha: 0.75)]))
    )?.withRenderingMode(.alwaysOriginal)

    private let imageView = UIImageView()
    private let originMark = UIView()
    private let heart = UIImageView()
    /// A faint dark disc behind the empty circle, so it reads over a white sky.
    private let checkBacking = UIView()
    private let check = UIImageView()

    private(set) var shotID: UUID? = nil
    private var origin: Shot.Origin = .camera
    private var request: ThumbnailRequest? = nil
    /// The size the image on show was decoded for, and the size a load still
    /// on its way is for.
    private var loadedTier: CGFloat = 0
    private var pendingTier: CGFloat = 0

    override init(frame: CGRect) {
        super.init(frame: frame)

        contentView.backgroundColor = UIColor(white: 1, alpha: 0.07)
        contentView.layer.cornerRadius = 3
        contentView.layer.cornerCurve = .continuous
        contentView.clipsToBounds = true

        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        contentView.addSubview(imageView)

        originMark.backgroundColor = .white
        addShadow(to: originMark.layer)
        contentView.addSubview(originMark)

        heart.image = UIImage(systemName: "heart.fill",
                              withConfiguration: UIImage.SymbolConfiguration(pointSize: 8))
        heart.tintColor = .white
        addShadow(to: heart.layer)
        // A symbol has no shadow path to give, so the shadow is drawn once and
        // kept rather than worked out again on every frame of a scroll.
        heart.layer.shouldRasterize = true
        contentView.addSubview(heart)

        checkBacking.backgroundColor = UIColor(white: 0, alpha: 0.2)
        contentView.addSubview(checkBacking)
        contentView.addSubview(check)

        setSelectionState(isSelecting: false, isPicked: false)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    private func addShadow(to layer: CALayer) {
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.5
        layer.shadowRadius = 1
        layer.shadowOffset = .zero
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        request?.cancel()
        request = nil
        imageView.image = nil
        shotID = nil
        loadedTier = 0
        pendingTier = 0
    }

    func configure(shot: Shot, url: URL, pixels: CGFloat) {
        if shot.id != shotID {
            request?.cancel()
            request = nil
            shotID = shot.id
            loadedTier = 0
            pendingTier = 0
            // Something soft but right while the sharp one comes.
            imageView.image = ThumbnailCache.shared.placeholder(for: shot.id, pixels: pixels)
        }
        origin = shot.origin
        originMark.isHidden = shot.origin == .camera
        heart.isHidden = !shot.isFavorite
        heart.layer.rasterizationScale = traitCollection.displayScale > 0 ? traitCollection.displayScale : 3
        setNeedsLayout()
        loadImage(id: shot.id, url: url, pixels: pixels)
    }

    /// Asks for the frame at `pixels`, unless what is showing or already on
    /// its way is at least that sharp.
    func loadImage(id: UUID, url: URL, pixels: CGFloat) {
        let tier = ThumbnailCache.tier(for: pixels)
        guard loadedTier < tier, pendingTier < tier || request == nil else { return }

        request?.cancel()
        pendingTier = tier
        request = ThumbnailCache.shared.load(id: id, from: url, pixels: pixels) { [weak self] image in
            guard let self, self.shotID == id else { return }
            self.request = nil
            self.pendingTier = 0
            guard let image else { return }
            self.imageView.image = image
            self.loadedTier = tier
        }
    }

    func setSelectionState(isSelecting: Bool, isPicked: Bool) {
        check.isHidden = !isSelecting
        checkBacking.isHidden = !isSelecting || isPicked
        check.image = isPicked ? RollGridCell.pickedImage : RollGridCell.unpickedImage

        // Unticked frames step back while picking, so what is ticked is what
        // stands out.
        let alpha: CGFloat = isSelecting && !isPicked ? 0.45 : 1
        imageView.alpha = alpha
        originMark.alpha = alpha
        heart.alpha = alpha
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let bounds = contentView.bounds
        let inset = RollGridCell.inset
        imageView.frame = bounds

        originMark.frame = CGRect(x: bounds.maxX - inset - 5, y: inset, width: 5, height: 5)
        originMark.layer.cornerRadius = origin == .preview ? 2.5 : 0
        originMark.layer.shadowPath = UIBezierPath(roundedRect: originMark.bounds,
                                                   cornerRadius: originMark.layer.cornerRadius).cgPath

        heart.sizeToFit()
        heart.frame.origin = CGPoint(x: inset, y: bounds.maxY - inset - heart.bounds.height)

        check.sizeToFit()
        check.frame.origin = CGPoint(x: bounds.maxX - inset - check.bounds.width,
                                     y: bounds.maxY - inset - check.bounds.height)
        checkBacking.frame = check.frame.insetBy(dx: 1.5, dy: 1.5)
        checkBacking.layer.cornerRadius = checkBacking.bounds.width / 2
    }
}
