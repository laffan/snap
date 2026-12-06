//
//  ThumbnailCache.swift
//  Snap
//
//  Every square the app draws a frame into, decoded once and kept.
//
//  A thumbnail used to be made from the full-resolution JPEG every time a
//  square came on screen, and thrown away when it left. One square at a time
//  that is a few milliseconds; a wall of them being scrolled is a few hundred
//  full-size decodes queued against the camera, which is what made the grid
//  lag. So there are two layers here:
//
//  - **On disk**, one small JPEG per frame in `Caches/Thumbnails`, made the
//    first time it is asked for. Decoding that is a fraction of the cost of
//    decoding the frame. It is a cache in the system's sense too: iOS may
//    empty the folder, and the next request simply makes it again.
//  - **In memory**, the decoded bitmaps, at a handful of sizes rather than at
//    whatever size was asked for, so a square drawn at 62 points in the strip
//    and at 56 in a seven-across grid is one image rather than two.
//
//  Sizes past the disk copy's — the grid at one or two across, the long-press
//  preview — are decoded from the frame itself and only kept in memory.
//

import Foundation
import ImageIO
import UIKit
import UniformTypeIdentifiers

/// One request for a thumbnail. Cancelling it means the completion never
/// runs, which is what a reused cell wants for the frame it used to show.
final class ThumbnailRequest {

    private let lock = NSLock()
    private var cancelled = false

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }
}

final class ThumbnailCache {

    static let shared = ThumbnailCache()

    /// The pixel sizes images are decoded at. A request is served by the
    /// smallest one that covers it.
    static let tiers: [CGFloat] = [192, 384, 640, 1536]

    /// The size kept on disk: enough for three across at 3x and two across
    /// at 2x, and small enough that a roll's worth is a few megabytes a
    /// hundred frames.
    private static let diskTier: CGFloat = 640

    private let memory = NSCache<NSString, UIImage>()
    private let queue: OperationQueue
    private let directory: URL
    private let fileManager = FileManager.default

    private init() {
        // Decoded bitmaps, counted in bytes. A screenful at any of the grid's
        // sizes is a small part of this.
        memory.totalCostLimit = 120 * 1024 * 1024

        queue = OperationQueue()
        queue.name = "Snap.Thumbnails"
        // A few at once rather than one per square: the decodes are short,
        // and a wall that asks for forty at a time shouldn't take every core
        // the camera is also using.
        queue.maxConcurrentOperationCount = 3
        queue.qualityOfService = .userInitiated

        let caches = fileManager.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        directory = caches.appendingPathComponent("Thumbnails", isDirectory: true)
        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    static func tier(for pixels: CGFloat) -> CGFloat {
        tiers.first { $0 >= pixels } ?? tiers[tiers.count - 1]
    }

    // MARK: - Reading

    /// An image already in memory that is at least as large as asked for.
    /// Never touches the disk, so it is safe to ask while laying out.
    func cachedImage(for id: UUID, pixels: CGFloat) -> UIImage? {
        let wanted = ThumbnailCache.tier(for: pixels)
        for tier in ThumbnailCache.tiers where tier >= wanted {
            if let image = memory.object(forKey: key(id, tier)) { return image }
        }
        return nil
    }

    /// The largest image in memory that is *smaller* than asked for — soft,
    /// but the right photograph, to stand in while the sharp one loads.
    func placeholder(for id: UUID, pixels: CGFloat) -> UIImage? {
        let wanted = ThumbnailCache.tier(for: pixels)
        for tier in ThumbnailCache.tiers.reversed() where tier < wanted {
            if let image = memory.object(forKey: key(id, tier)) { return image }
        }
        return nil
    }

    /// Loads a thumbnail off the main thread and hands it back on it.
    ///
    /// Answers at once, still on the caller's thread, when the image is
    /// already in memory. Otherwise the completion runs on the main thread
    /// unless the request was cancelled first.
    @discardableResult
    func load(id: UUID,
              from url: URL,
              pixels: CGFloat,
              completion: @escaping (UIImage?) -> Void) -> ThumbnailRequest {
        let request = ThumbnailRequest()
        if let image = cachedImage(for: id, pixels: pixels) {
            completion(image)
            return request
        }

        let tier = ThumbnailCache.tier(for: pixels)
        queue.addOperation { [weak self] in
            guard let self, !request.isCancelled else { return }
            let image = self.cachedImage(for: id, pixels: pixels)
                ?? self.decode(id: id, from: url, tier: tier)
            DispatchQueue.main.async {
                guard !request.isCancelled else { return }
                completion(image)
            }
        }
        return request
    }

    /// The same, for SwiftUI's `task`.
    func image(for id: UUID, from url: URL, pixels: CGFloat) async -> UIImage? {
        await withCheckedContinuation { continuation in
            load(id: id, from: url, pixels: pixels) { continuation.resume(returning: $0) }
        }
    }

    // MARK: - Forgetting

    /// Everything kept for a frame that has been deleted.
    func remove(id: UUID) {
        for tier in ThumbnailCache.tiers {
            memory.removeObject(forKey: key(id, tier))
        }
        try? fileManager.removeItem(at: diskURL(for: id))
    }

    // MARK: - Decoding

    private func key(_ id: UUID, _ tier: CGFloat) -> NSString {
        "\(id.uuidString)-\(Int(tier))" as NSString
    }

    private func diskURL(for id: UUID) -> URL {
        directory.appendingPathComponent("\(id.uuidString).jpg")
    }

    private func decode(id: UUID, from url: URL, tier: CGFloat) -> UIImage? {
        var image: UIImage?
        if tier <= ThumbnailCache.diskTier {
            let small = diskURL(for: id)
            if !fileManager.fileExists(atPath: small.path) {
                writeDiskThumbnail(to: small, from: url)
            }
            image = ShotStore.image(at: small, maxPixelSize: tier)
        }
        // Past the disk copy's size, or when there is no disk copy to be
        // had, the frame itself.
        if image == nil {
            image = ShotStore.image(at: url, maxPixelSize: tier)
        }
        guard let image else { return nil }

        // Decoded here rather than on the main thread the first time it is
        // drawn, which is where a lazily decoded image would otherwise pay.
        let prepared = image.preparingForDisplay() ?? image
        memory.setObject(prepared, forKey: key(id, tier), cost: ThumbnailCache.cost(of: prepared))
        return prepared
    }

    private func writeDiskThumbnail(to destinationURL: URL, from url: URL) {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: ThumbnailCache.diskTier,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return
        }

        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data as CFMutableData,
                                                                 UTType.jpeg.identifier as CFString,
                                                                 1,
                                                                 nil) else { return }
        CGImageDestinationAddImage(destination,
                                   image,
                                   [kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return }
        try? (data as Data).write(to: destinationURL, options: .atomic)
    }

    private static func cost(of image: UIImage) -> Int {
        guard let cgImage = image.cgImage else { return 1 }
        return cgImage.bytesPerRow * cgImage.height
    }
}
