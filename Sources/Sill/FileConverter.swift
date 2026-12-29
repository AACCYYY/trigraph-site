import AppKit
import AVFoundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers

/// Converts files on the shelf, using only what's built into macOS:
/// ImageIO for images (the same engine Preview uses — handles HEIC, PNG,
/// JPEG, TIFF, GIF, WebP input), PDFKit for PDFs, and AVFoundation for audio
/// and video. Nothing leaves the Mac and no permission is needed.
///
/// The result is saved next to the original ("Photo.heic" → "Photo.jpg";
/// "Photo 2.jpg" if that name is taken). If that folder can't be written
/// to, it goes to Downloads instead.
enum FileConverter {
    enum Kind { case image, pdf, audio, video, other }

    enum Conversion: Hashable {
        case toJPEG, toPNG, toHEIC, toPDF, shrinkImage
        case pdfToPNG
        case toM4A, toMP4, shrinkVideo, extractAudio

        var title: String {
            switch self {
            case .toJPEG: return L("To JPEG")
            case .toPNG: return L("To PNG")
            case .toHEIC: return L("To HEIC (smaller)")
            case .toPDF: return L("To PDF")
            case .shrinkImage: return L("Shrink (max 1600 px)")
            case .pdfToPNG: return L("First Page to PNG")
            case .toM4A: return L("To M4A")
            case .toMP4: return L("To MP4")
            case .shrinkVideo: return L("Shrink to 720p MP4")
            case .extractAudio: return L("Extract Audio (M4A)")
            }
        }

        /// Video work can take a while; everything else is near-instant.
        var isSlow: Bool {
            switch self {
            case .toMP4, .shrinkVideo, .extractAudio, .toM4A: return true
            default: return false
            }
        }
    }

    enum ConversionError: LocalizedError {
        case unreadable, cannotWrite, exportFailed(String)
        var errorDescription: String? {
            switch self {
            case .unreadable: return L("Couldn't read the file.")
            case .cannotWrite: return L("Couldn't save the result.")
            case .exportFailed(let reason): return reason
            }
        }
    }

    static func kind(of url: URL) -> Kind {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return .other }
        if type.conforms(to: .pdf) { return .pdf }
        if type.conforms(to: .image) { return .image }
        if type.conforms(to: .movie) || type.conforms(to: .video) { return .video }
        if type.conforms(to: .audio) { return .audio }
        return .other
    }

    /// What's offered in the right-click menu for this file — minus the
    /// conversion to its own current format.
    static func conversions(for url: URL) -> [Conversion] {
        let ext = url.pathExtension.lowercased()
        switch kind(of: url) {
        case .image:
            var options: [Conversion] = []
            if !["jpg", "jpeg"].contains(ext) { options.append(.toJPEG) }
            if ext != "png" { options.append(.toPNG) }
            if !["heic", "heif"].contains(ext) { options.append(.toHEIC) }
            options += [.toPDF, .shrinkImage]
            return options
        case .pdf:
            return [.pdfToPNG]
        case .audio:
            return ext == "m4a" ? [] : [.toM4A]
        case .video:
            var options: [Conversion] = []
            if ext != "mp4" { options.append(.toMP4) }
            options += [.shrinkVideo, .extractAudio]
            return options
        case .other:
            return []
        }
    }

    /// Runs off the main thread; `completion` is called on the main thread.
    static func convert(_ url: URL, _ conversion: Conversion,
                        completion: @escaping (Result<URL, Error>) -> Void) {
        let finish: (Result<URL, Error>) -> Void = { result in
            DispatchQueue.main.async { completion(result) }
        }
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                switch conversion {
                case .toJPEG:
                    finish(.success(try convertImage(url, to: .jpeg, ext: "jpg")))
                case .toPNG:
                    finish(.success(try convertImage(url, to: .png, ext: "png")))
                case .toHEIC:
                    finish(.success(try convertImage(url, to: .heic, ext: "heic")))
                case .shrinkImage:
                    // Keep JPEG/PNG/HEIC as they are; anything else becomes JPEG.
                    let ext = url.pathExtension.lowercased()
                    let (type, outExt): (UTType, String) =
                        ext == "png" ? (.png, "png") :
                        ["heic", "heif"].contains(ext) ? (.heic, "heic") : (.jpeg, "jpg")
                    finish(.success(try convertImage(url, to: type, ext: outExt,
                                                     maxPixel: 1600, suffix: L(" (small)"))))
                case .toPDF:
                    finish(.success(try imagesToPDF([url], name: url.deletingPathExtension().lastPathComponent,
                                                    folder: url.deletingLastPathComponent())))
                case .pdfToPNG:
                    finish(.success(try pdfFirstPageToPNG(url)))
                case .toM4A, .extractAudio:
                    export(url, preset: AVAssetExportPresetAppleM4A, type: .m4a, ext: "m4a",
                           suffix: conversion == .extractAudio ? L(" (audio)") : "", completion: finish)
                case .toMP4:
                    export(url, preset: AVAssetExportPresetHighestQuality, type: .mp4, ext: "mp4",
                           suffix: "", completion: finish)
                case .shrinkVideo:
                    export(url, preset: AVAssetExportPreset1280x720, type: .mp4, ext: "mp4",
                           suffix: L(" (720p)"), completion: finish)
                }
            } catch {
                finish(.failure(error))
            }
        }
    }

    /// Several images → one multi-page PDF (one image per page, in order).
    static func combineImagesToPDF(_ urls: [URL], completion: @escaping (Result<URL, Error>) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result {
                try imagesToPDF(urls, name: L("Combined"), folder: urls[0].deletingLastPathComponent())
            }
            DispatchQueue.main.async { completion(result) }
        }
    }

    // MARK: - Images

    private static func convertImage(_ url: URL, to type: UTType, ext: String,
                                     maxPixel: CGFloat? = nil, suffix: String = "") throws -> URL {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { throw ConversionError.unreadable }

        let image: CGImage?
        var properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        if let maxPixel {
            // Thumbnail API: scales down and applies the photo's rotation.
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixel,
                kCGImageSourceCreateThumbnailWithTransform: true,
            ]
            image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
            // Rotation is now baked in — don't apply it a second time.
            properties[kCGImagePropertyOrientation] = 1
        } else {
            image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        }
        guard let image else { throw ConversionError.unreadable }

        let output = try outputURL(for: url, ext: ext, suffix: suffix)
        guard let destination = CGImageDestinationCreateWithURL(output as CFURL, type.identifier as CFString, 1, nil)
        else { throw ConversionError.cannotWrite }
        properties[kCGImageDestinationLossyCompressionQuality] = 0.85
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw ConversionError.cannotWrite }
        return output
    }

    private static func imagesToPDF(_ urls: [URL], name: String, folder: URL) throws -> URL {
        let document = PDFDocument()
        for url in urls {
            guard let image = NSImage(contentsOf: url), let page = PDFPage(image: image) else { continue }
            document.insert(page, at: document.pageCount)
        }
        guard document.pageCount > 0 else { throw ConversionError.unreadable }
        let output = try outputURL(in: folder, base: name, ext: "pdf")
        guard document.write(to: output) else { throw ConversionError.cannotWrite }
        return output
    }

    /// Renders page 1 at 2× (144 dpi) — sharp enough for a preview or slide.
    private static func pdfFirstPageToPNG(_ url: URL) throws -> URL {
        guard let page = PDFDocument(url: url)?.page(at: 0) else { throw ConversionError.unreadable }
        let bounds = page.bounds(for: .mediaBox)
        let scale: CGFloat = 2
        let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
        guard let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                                      bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw ConversionError.cannotWrite }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(origin: .zero, size: size))
        context.scaleBy(x: scale, y: scale)
        page.draw(with: .mediaBox, to: context)
        guard let image = context.makeImage() else { throw ConversionError.cannotWrite }

        let output = try outputURL(for: url, ext: "png", suffix: L(" (page 1)"))
        guard let destination = CGImageDestinationCreateWithURL(output as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { throw ConversionError.cannotWrite }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw ConversionError.cannotWrite }
        return output
    }

    // MARK: - Audio & video

    private static func export(_ url: URL, preset: String, type: AVFileType, ext: String, suffix: String,
                               completion: @escaping (Result<URL, Error>) -> Void) {
        let asset = AVURLAsset(url: url)
        guard let session = AVAssetExportSession(asset: asset, presetName: preset) else {
            completion(.failure(ConversionError.exportFailed(L("This file can't be converted that way."))))
            return
        }
        let output: URL
        do {
            output = try outputURL(for: url, ext: ext, suffix: suffix)
        } catch {
            completion(.failure(error))
            return
        }
        session.outputURL = output
        session.outputFileType = type
        session.shouldOptimizeForNetworkUse = true
        session.exportAsynchronously {
            switch session.status {
            case .completed:
                completion(.success(output))
            default:
                try? FileManager.default.removeItem(at: output)
                completion(.failure(ConversionError.exportFailed(
                    session.error?.localizedDescription ?? L("The conversion didn't finish."))))
            }
        }
    }

    // MARK: - Where results go

    private static func outputURL(for source: URL, ext: String, suffix: String) throws -> URL {
        try outputURL(in: source.deletingLastPathComponent(),
                      base: source.deletingPathExtension().lastPathComponent + suffix, ext: ext)
    }

    /// "<base>.<ext>", or "<base> 2.<ext>", "<base> 3.<ext>"… if taken. Falls
    /// back to Downloads when the folder isn't writable.
    private static func outputURL(in folder: URL, base: String, ext: String) throws -> URL {
        let fm = FileManager.default
        var directory = folder
        if !fm.isWritableFile(atPath: folder.path) {
            guard let downloads = fm.urls(for: .downloadsDirectory, in: .userDomainMask).first else {
                throw ConversionError.cannotWrite
            }
            directory = downloads
        }
        var candidate = directory.appendingPathComponent(base).appendingPathExtension(ext)
        var counter = 2
        while fm.fileExists(atPath: candidate.path) {
            candidate = directory.appendingPathComponent("\(base) \(counter)").appendingPathExtension(ext)
            counter += 1
        }
        return candidate
    }
}
