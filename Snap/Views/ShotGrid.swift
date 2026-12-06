//
//  ShotGrid.swift
//  Snap
//
//  The whole roll as a wall of squares. Reached by holding the four filled
//  squares at the right of the action bar, which are already a picture of a
//  grid.
//
//  The strip along the bottom edge is the roll as a line you walk; this is the
//  roll as a page you scan. Same store, same frames, the same marks in the same
//  corners — what it adds is the one thing a line of thumbnails under a live
//  preview has no room for: several frames ticked at once, and shared or
//  deleted together.
//
//  Built the way the snapshots are, since it is the same shape of screen and
//  the two should not read as two ideas. What it doesn't borrow is Clear:
//  emptying a wall of accidents is housekeeping, and emptying a roll of
//  photographs is not something to put one tap away.
//
//  The wall itself is `RollGridView`, a collection view: this keeps the bar,
//  what is ticked, how many across, and the frame being held up.
//

import SwiftUI
import UIKit

struct ShotGrid: View {

    @ObservedObject var store: ShotStore

    /// Opens one frame in the viewer, which is what closes the grid.
    var onSelect: (Shot) -> Void
    var onToggleFavorite: (Shot) -> Void
    /// Several at once, so the camera roll is asked once rather than once a
    /// frame.
    var onDeleteAll: ([Shot]) -> Void
    var onClose: () -> Void

    /// The share sheet is put up from here rather than handed back to the
    /// camera screen: this grid is itself a sheet, and a screen that is covered
    /// cannot present anything over the thing covering it.
    @State private var share: ShareItem? = nil
    /// Picking a few out of the wall. Nil while simply looking.
    @State private var selection: Set<UUID>? = nil
    @State private var isConfirmingDelete = false
    /// The list of days, opened from the title while picking.
    @State private var isPickingDay = false
    /// The frame the wall should bring into view, once. Cleared as soon as it
    /// has, so picking the same day twice scrolls twice.
    @State private var scrollTarget: UUID? = nil
    /// The frame being held up over the wall, for as long as the finger stays.
    @State private var previewing: Shot? = nil
    /// How many across, as the last pinch left it. Three until somebody
    /// pinches, and kept from one visit to the next after that.
    @AppStorage("ShotGrid.columns") private var columns = RollGridView.defaultColumns

    // Explicit because the private state above would otherwise make the
    // memberwise initializer private, putting this out of reach of CameraView.
    init(store: ShotStore,
         onSelect: @escaping (Shot) -> Void,
         onToggleFavorite: @escaping (Shot) -> Void,
         onDeleteAll: @escaping ([Shot]) -> Void,
         onClose: @escaping () -> Void) {
        self.store = store
        self.onSelect = onSelect
        self.onToggleFavorite = onToggleFavorite
        self.onDeleteAll = onDeleteAll
        self.onClose = onClose
    }

    private var isSelecting: Bool { selection != nil }

    private var selected: [Shot] {
        guard let selection else { return [] }
        return store.shots.filter { selection.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                if store.shots.isEmpty {
                    ContentUnavailableView(
                        "No Frames",
                        systemImage: "square.grid.2x2",
                        description: Text("Every photograph Snap takes lands in the roll.")
                    )
                } else {
                    grid
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { leadingItem; titleMenu; trailingItem }
            .confirmationDialog(deletePrompt,
                                isPresented: $isConfirmingDelete,
                                titleVisibility: .visible) {
                Button("Delete", role: .destructive) { deleteSelected() }
            }
            .sheet(item: $share) { ShareSheet(urls: $0.urls) }
            .sheet(isPresented: $isPickingDay) {
                DayList(days: days) { day in
                    isPickingDay = false
                    select(day: day.date)
                }
            }
        }
        // Over the bar as well as the wall: while a frame is held up it is
        // the only thing on the screen. It takes no touches — the finger is
        // still on the wall, and lifting it there is what puts this away.
        .overlay {
            if let previewing {
                HeldFrame(store: store, shot: previewing)
                    .id(previewing.id)
                    .transition(.opacity.combined(with: .scale(scale: 0.94)))
            }
        }
        .preferredColorScheme(.dark)
    }

    private var title: String {
        guard let selection else { return "Roll" }
        return selection.isEmpty ? "Select" : "\(selection.count) Selected"
    }

    /// Says how many are about to go, since the wall is the one place in the
    /// app where a tap can take more than one photograph with it.
    private var deletePrompt: String {
        let count = selected.count
        return count == 1 ? "Delete this frame?" : "Delete these \(count) frames?"
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var leadingItem: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            if isSelecting {
                Button("Cancel") { selection = nil }
            } else if !store.shots.isEmpty {
                Button("Select") { selection = [] }
            }
        }
    }

    /// While picking, the title is also how to pick in bulk: tap it for the
    /// whole wall, today's frames, or none. It sits where the count it
    /// changes is already written, and a dropdown keeps the bar to the two
    /// things that act on what is ticked.
    @ToolbarContentBuilder
    private var titleMenu: some ToolbarContent {
        if isSelecting {
            ToolbarItem(placement: .principal) {
                Menu {
                    Button {
                        selection = Set(store.shots.map(\.id))
                    } label: {
                        Label("Select All", systemImage: "checkmark.circle")
                    }

                    Button {
                        select(day: .now)
                    } label: {
                        Label("Select Today's", systemImage: "sun.max")
                    }

                    Button {
                        isPickingDay = true
                    } label: {
                        Label("Select Date…", systemImage: "calendar")
                    }

                    Button {
                        selection = []
                    } label: {
                        Label("Deselect All", systemImage: "circle")
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(title)
                            .font(.headline)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                }
                .accessibilityLabel(title)
                .accessibilityHint("Select all, today's, a date, or none")
            }
        }
    }

    @ToolbarContentBuilder
    private var trailingItem: some ToolbarContent {
        ToolbarItem(placement: .confirmationAction) {
            if isSelecting {
                HStack(spacing: 18) {
                    // The menu the long press used to open, for what is
                    // ticked: holding a square now shows it instead.
                    Menu {
                        Button {
                            share = ShareItem(selected.map { store.imageURL(for: $0) })
                        } label: {
                            Label("Share JPEG", systemImage: "square.and.arrow.up")
                        }

                        // Offered when any of them was RAW. Which negatives
                        // are still on disk is asked only on the way out, not
                        // on every redraw of the bar.
                        if selected.contains(where: { $0.rawFileName != nil }) {
                            Button {
                                share = ShareItem(selected.flatMap { store.negativeURLs(for: $0) })
                            } label: {
                                Label("Share RAW", systemImage: "square.and.arrow.up.on.square")
                            }
                        }
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .disabled(selected.isEmpty)

                    Button(role: .destructive) {
                        isConfirmingDelete = true
                    } label: {
                        Image(systemName: "trash")
                    }
                    .disabled(selected.isEmpty)
                }
            } else {
                Button("Done", action: onClose)
            }
        }
    }

    // MARK: - Days

    /// One calendar day of the roll: when, and how many frames it holds.
    struct Day: Identifiable {
        var date: Date
        var count: Int
        var id: Date { date }
    }

    /// Every day with something on it, newest first — the order the wall
    /// runs in, so the list reads the same way down as the frames do.
    private var days: [Day] {
        let calendar = Calendar.current
        var result: [Day] = []
        for shot in store.shots {
            let day = calendar.startOfDay(for: shot.createdAt)
            if let last = result.last, last.date == day {
                result[result.count - 1].count += 1
            } else if let index = result.firstIndex(where: { $0.date == day }) {
                // The roll is newest first, so this only happens for a frame
                // whose clock disagreed with its neighbours'.
                result[index].count += 1
            } else {
                result.append(Day(date: day, count: 1))
            }
        }
        return result
    }

    /// Ticks exactly the frames taken on the day `date` falls in, in place of
    /// whatever was ticked, and brings the first of them into view: a day
    /// picked out of a list is a day you want to look at, and it may be a
    /// long way down the wall.
    private func select(day date: Date) {
        let calendar = Calendar.current
        let picked = store.shots.filter { calendar.isDate($0.createdAt, inSameDayAs: date) }
        selection = Set(picked.map(\.id))
        scrollTarget = picked.first?.id
    }

    private func deleteSelected() {
        let doomed = selected
        guard !doomed.isEmpty else { return }
        onDeleteAll(doomed)
        // Stays in select mode with nothing ticked: clearing out is usually
        // more than one pass, and being dropped back to plain looking after
        // each one would mean starting again. The store has already reloaded
        // by here — the delete and its publish both happen on this thread.
        selection = store.shots.isEmpty ? nil : []
    }

    // MARK: - The wall

    private var grid: some View {
        RollGridView(store: store,
                     shots: store.shots,
                     columns: columns,
                     selection: selection,
                     scrollTarget: scrollTarget,
                     onOpen: onSelect,
                     onToggleFavorite: onToggleFavorite,
                     onSelectionChange: { picked in
                         if selection != nil { selection = picked }
                     },
                     onColumnsChange: { columns = $0 },
                     onPreview: { shot in
                         withAnimation(.easeOut(duration: 0.15)) { previewing = shot }
                     },
                     onScrollTargetReached: { scrollTarget = nil })
            // Under the home indicator, with the last row scrolled clear of
            // it, rather than stopping short above it.
            .ignoresSafeArea(edges: .bottom)
    }
}

/// A frame held up whole over the wall, for as long as the finger stays down.
///
/// Up at once in whatever size the wall already had decoded, and sharpened a
/// moment later — the hold is a glance, and a glance shouldn't wait.
private struct HeldFrame: View {

    let store: ShotStore
    let shot: Shot

    @State private var image: UIImage?

    /// The screen's width at 3x, which is what fits it.
    private static let pixels: CGFloat = 1536

    init(store: ShotStore, shot: Shot) {
        self.store = store
        self.shot = shot
        let cache = ThumbnailCache.shared
        _image = State(initialValue: cache.cachedImage(for: shot.id, pixels: HeldFrame.pixels)
                       ?? cache.placeholder(for: shot.id, pixels: HeldFrame.pixels))
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.88)
                .ignoresSafeArea()

            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .padding(8)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: shot.id) {
            if let sharp = await ThumbnailCache.shared.image(for: shot.id,
                                                             from: store.imageURL(for: shot),
                                                             pixels: HeldFrame.pixels) {
                image = sharp
            }
        }
    }
}

/// The roll as a list of days, for ticking one of them on the wall.
///
/// A count beside each, since the question is usually *which afternoon was
/// that* and the size of a day is half of how you remember it.
private struct DayList: View {

    var days: [ShotGrid.Day]
    var onPick: (ShotGrid.Day) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(days) { day in
                Button {
                    onPick(day)
                } label: {
                    HStack {
                        Text(day.date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day().year()))
                            .foregroundStyle(.white)
                        Spacer()
                        Text("\(day.count)")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityLabel(day.date.formatted(date: .complete, time: .omitted))
                .accessibilityValue(day.count == 1 ? "1 frame" : "\(day.count) frames")
            }
            .navigationTitle("Select Date")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .preferredColorScheme(.dark)
    }
}
