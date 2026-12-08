//
//  ProfilePhotos.swift
//  Kelmteen
//

import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// A picked photo's image data. Asking for an image (rather than any `Data`) makes Live
/// Photos give their still photo instead of their video.
struct PickedImageData: Transferable {
    let data: Data

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(importedContentType: .image) { PickedImageData(data: $0) }
    }
}

enum ProfilePhotoProcessing {
    /// Loads a picked photo, shrunk so the crop screen stays smooth (full-size photos can be
    /// 48 megapixels). The result is always upright.
    static func pickedImage(from data: Data, maxSide: CGFloat = 2048) async -> UIImage? {
        guard let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else { return nil }
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let size = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
        return await image.byPreparingThumbnail(ofSize: size) ?? image
    }

    /// A square JPEG of `rect` (in the image's points), small enough for avatars (roughly 20–40 KB).
    static func avatarJPEG(from image: UIImage, cropping rect: CGRect, side: CGFloat = 256) -> Data? {
        guard rect.width > 0, rect.height > 0 else { return nil }
        let scale = side / rect.width

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)
        let square = renderer.image { _ in
            image.draw(in: CGRect(
                x: -rect.minX * scale,
                y: -rect.minY * scale,
                width: image.size.width * scale,
                height: image.size.height * scale
            ))
        }
        return square.jpegData(compressionQuality: 0.8)
    }
}

/// Keeps downloaded profile photos in memory. Every upload gets a new file name, so a cached
/// photo never goes stale.
final class PhotoCache {
    static let shared = PhotoCache()

    private let cache = NSCache<NSURL, UIImage>()

    func cachedImage(for url: URL) -> UIImage? {
        cache.object(forKey: url as NSURL)
    }

    func image(for url: URL) async -> UIImage? {
        if let cached = cachedImage(for: url) { return cached }
        guard let (data, _) = try? await URLSession.shared.data(from: url),
              let image = UIImage(data: data) else { return nil }
        cache.setObject(image, forKey: url as NSURL)
        return image
    }
}

/// A person's profile photo: the one picked on this device, or their uploaded one. Draws
/// nothing until it has loaded, and nothing at all for people without a photo.
struct PersonPhoto: View {
    let person: Person

    @State private var downloaded: UIImage?

    var body: some View {
        Group {
            if let data = person.photoData, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else if let downloaded {
                Image(uiImage: downloaded)
                    .resizable()
                    .scaledToFill()
            } else {
                Color.clear
            }
        }
        .task(id: person.photoURL) {
            guard person.photoData == nil, let url = person.photoURL else {
                downloaded = nil
                return
            }
            downloaded = await PhotoCache.shared.image(for: url)
        }
        .accessibilityHidden(true)
    }
}
