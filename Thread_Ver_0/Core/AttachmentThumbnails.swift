//
//  AttachmentThumbnails.swift
//  Thread_Ver_0
//
//  说明：
//  - 统一“附件图片缩略图”的策略（方案C/方案A）与文件路径约定
//  - 方案C：按需从原图 downsample（不落盘 thumb）
//  - 方案A：预生成并落盘 thumb（img/thumb/<id>.jpg），UI 优先读取 thumb
//

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

#if os(iOS)
import UIKit
typealias PlatformImage = UIImage
#elseif os(macOS)
import AppKit
typealias PlatformImage = NSImage
#endif

// MARK: - Policy Mode (runtime flag)

enum ThumbnailPolicyMode: String, CaseIterable {
    /// 方案C：按需 downsample 原图（不落盘）
    case onDemandC
    /// 方案A：预生成并落盘 thumb
    case precomputedA

    static let userDefaultsKey = "thumbnail_policy_mode"

    static func currentFromUserDefaults() -> ThumbnailPolicyMode {
        if let raw = UserDefaults.standard.string(forKey: userDefaultsKey),
           let m = ThumbnailPolicyMode(rawValue: raw) {
            return m
        }
        return .onDemandC
    }
}

// MARK: - Notifications

extension Notification.Name {
    /// userInfo:
    /// - "imageId": String
    static let imageThumbnailDidUpdate = Notification.Name("Thread_Ver_0.imageThumbnailDidUpdate")
}

// MARK: - Store (paths + security scope)

enum ThumbnailStore {
    static let originalDir = "img"
    static let thumbDir = "img/thumb"
    static let originalExt = "png"
    static let thumbExt = "jpg"

    static func originalURL(folderURL: URL, imageId: String) -> URL {
        folderURL.appendingPathComponent("\(originalDir)/\(imageId).\(originalExt)")
    }

    static func thumbURL(folderURL: URL, imageId: String) -> URL {
        folderURL.appendingPathComponent("\(thumbDir)/\(imageId).\(thumbExt)")
    }

    static func withAccessibleFolderURL<T>(_ body: (URL) throws -> T) -> Result<T, Error> {
        guard let folderURL = Config.shared.getAccessibleFolderURL() else {
            return .failure(NSError(domain: "ThumbnailStore", code: -1, userInfo: [NSLocalizedDescriptionKey: "无法获取文件夹URL"]))
        }
        let didStartAccessing = folderURL.startAccessingSecurityScopedResource()
        defer {
            if didStartAccessing { folderURL.stopAccessingSecurityScopedResource() }
        }
        do {
            return .success(try body(folderURL))
        } catch {
            return .failure(error)
        }
    }
}

// MARK: - ImageIO helpers (downsample + write thumb)

enum ImageThumbnailer {
    static func downsampleCGImage(at url: URL, maxPixel: Int) -> CGImage? {
        let maxPixel = max(1, maxPixel)
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceShouldCache: false,
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel
        ]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, options as CFDictionary)
    }

    static func writeJPEG(cgImage: CGImage, to url: URL, quality: CGFloat) -> Bool {
        let q = max(0.0, min(1.0, quality))
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else {
            return false
        }
        let props: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: q
        ]
        CGImageDestinationAddImage(dest, cgImage, props as CFDictionary)
        return CGImageDestinationFinalize(dest)
    }

    static func ensureDirectoryExists(_ dirURL: URL) throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: dirURL.path) { return }
        try fm.createDirectory(at: dirURL, withIntermediateDirectories: true)
    }
}

// MARK: - Thumbnail Service (load + optional generate)

final class ImageThumbnailService {
    static let shared = ImageThumbnailService()
    private init() {}

    private let memoryCache = NSCache<NSString, PlatformImage>()

    func loadThumbnail(
        imageId: String,
        maxPixel: Int,
        mode: ThumbnailPolicyMode
    ) -> PlatformImage? {
        let key = "\(mode.rawValue)|\(imageId)|\(maxPixel)" as NSString
        if let cached = memoryCache.object(forKey: key) {
            return cached
        }

        let result = ThumbnailStore.withAccessibleFolderURL { folderURL -> PlatformImage? in
            let originalURL = ThumbnailStore.originalURL(folderURL: folderURL, imageId: imageId)
            let thumbURL = ThumbnailStore.thumbURL(folderURL: folderURL, imageId: imageId)

            switch mode {
            case .onDemandC:
                guard let cg = ImageThumbnailer.downsampleCGImage(at: originalURL, maxPixel: maxPixel) else { return nil }
                return Self.platformImage(from: cg)

            case .precomputedA:
                // 优先 thumb；不存在则尝试生成一次再读取
                let fm = FileManager.default
                if !fm.fileExists(atPath: thumbURL.path) {
                    _ = self.generateThumbIfNeeded(folderURL: folderURL, imageId: imageId, maxPixel: maxPixel)
                }
                let readURL = fm.fileExists(atPath: thumbURL.path) ? thumbURL : originalURL
                guard let cg = ImageThumbnailer.downsampleCGImage(at: readURL, maxPixel: maxPixel) else { return nil }
                return Self.platformImage(from: cg)
            }
        }

        switch result {
        case .success(let img):
            if let img {
                memoryCache.setObject(img, forKey: key)
            }
            return img
        case .failure:
            return nil
        }
    }

    /// 仅在 A 模式下需要：确保 thumb 文件存在。
    /// - Returns: 是否成功生成（或本来就存在）
    @discardableResult
    func generateThumbIfNeeded(
        imageId: String,
        maxPixel: Int,
        quality: CGFloat = 0.82
    ) -> Bool {
        let result = ThumbnailStore.withAccessibleFolderURL { folderURL -> Bool in
            self.generateThumbIfNeeded(folderURL: folderURL, imageId: imageId, maxPixel: maxPixel, quality: quality)
        }
        switch result {
        case .success(let ok): return ok
        case .failure: return false
        }
    }

    private func generateThumbIfNeeded(
        folderURL: URL,
        imageId: String,
        maxPixel: Int,
        quality: CGFloat = 0.82
    ) -> Bool {
        let fm = FileManager.default
        let originalURL = ThumbnailStore.originalURL(folderURL: folderURL, imageId: imageId)
        let thumbURL = ThumbnailStore.thumbURL(folderURL: folderURL, imageId: imageId)

        if fm.fileExists(atPath: thumbURL.path) {
            return true
        }

        do {
            try ImageThumbnailer.ensureDirectoryExists(folderURL.appendingPathComponent(ThumbnailStore.thumbDir))
        } catch {
            Debugger.error("🖼️ 缩略图目录创建失败: \(error.localizedDescription)")
            return false
        }

        guard let cg = ImageThumbnailer.downsampleCGImage(at: originalURL, maxPixel: maxPixel) else {
            Debugger.error("🖼️ 缩略图生成失败：无法 downsample 原图 imageId=\(imageId)")
            return false
        }

        let ok = ImageThumbnailer.writeJPEG(cgImage: cg, to: thumbURL, quality: quality)
        if ok {
            NotificationCenter.default.post(name: .imageThumbnailDidUpdate, object: nil, userInfo: ["imageId": imageId])
        } else {
            Debugger.error("🖼️ 缩略图落盘失败 imageId=\(imageId)")
        }
        return ok
    }

    private static func platformImage(from cg: CGImage) -> PlatformImage? {
        #if os(iOS)
        return UIImage(cgImage: cg, scale: UIScreen.main.scale, orientation: .up)
        #else
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        #endif
    }
}

// MARK: - Attachment Service (paste/delete hooks)

final class ImageAttachmentService {
    static let shared = ImageAttachmentService()
    private init() {}

    /// 保存原图（沿用现有 `RecordFileWriter.saveImage` 的落盘逻辑），并在 A 模式下后台生成 thumb。
    func savePastedImage(imageData: Data, timestamp: String, mode: ThumbnailPolicyMode) -> Result<String, RecordFileWriter.RecordError> {
        let saveResult = RecordFileWriter.saveImage(imageData, timestamp: timestamp)
        switch saveResult {
        case .success(let imageId):
            if mode == .precomputedA {
                // 后台预生成：避免阻塞主线程
                DispatchQueue.global(qos: .utility).async {
                    _ = ImageThumbnailService.shared.generateThumbIfNeeded(imageId: imageId, maxPixel: 512)
                }
            }
            return .success(imageId)
        case .failure(let e):
            return .failure(e)
        }
    }

    /// 删除原图 +（若存在）thumb。
    func deleteImage(imageId: String) -> Result<Void, Error> {
        ThumbnailStore.withAccessibleFolderURL { folderURL in
            let fm = FileManager.default
            let originalURL = ThumbnailStore.originalURL(folderURL: folderURL, imageId: imageId)
            let thumbURL = ThumbnailStore.thumbURL(folderURL: folderURL, imageId: imageId)

            if fm.fileExists(atPath: originalURL.path) {
                try fm.removeItem(at: originalURL)
            }
            if fm.fileExists(atPath: thumbURL.path) {
                try fm.removeItem(at: thumbURL)
            }

            NotificationCenter.default.post(name: .imageThumbnailDidUpdate, object: nil, userInfo: ["imageId": imageId])
            return ()
        }.map { _ in () }
    }
}

