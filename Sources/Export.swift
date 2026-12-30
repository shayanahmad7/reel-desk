import AVFoundation
import AppKit
import CoreImage

func registerFont() {
  if let url = Bundle.main.url(forResource: "Atkinson-Medium", withExtension: "ttf") {
    CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
  }
}
private func captionImage(_ words: String) throws -> CIImage {
  let style = NSMutableParagraphStyle()
  style.alignment = .center
  style.lineBreakMode = .byWordWrapping
  let shadow = NSShadow()
  shadow.shadowColor = NSColor.black
  shadow.shadowBlurRadius = 5
  shadow.shadowOffset = NSSize(width: 0, height: -3)
  let size = NSSize(width: 884, height: 216)
  for points in stride(from: 68, through: 42, by: -2) {
    let font =
      NSFont(name: "AtkinsonHyperlegibleNext-Medium", size: CGFloat(points))
      ?? NSFont.systemFont(ofSize: CGFloat(points), weight: .medium)
    let text = NSAttributedString(
      string: words,
      attributes: [
        .font: font, .paragraphStyle: style, .foregroundColor: NSColor.white, .shadow: shadow,
        .strokeColor: NSColor.black.withAlphaComponent(0.7), .strokeWidth: -2,
      ])
    let options: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
    let measured = text.boundingRect(with: NSSize(width: 840, height: 4096), options: options)
    guard measured.height <= min(194, ceil(font.ascender - font.descender + font.leading + 3) * 2)
    else { continue }
    guard
      let canvas = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: 884, pixelsHigh: 216, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0), let graphics = NSGraphicsContext(bitmapImageRep: canvas)
    else { throw Issue("Couldn’t draw subtitles.") }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = graphics
    text.draw(
      with: CGRect(
        x: 22, y: (size.height - ceil(measured.height)) / 2, width: 840,
        height: ceil(measured.height)), options: options)
    NSGraphicsContext.restoreGraphicsState()
    guard let cg = canvas.cgImage else { throw Issue("Couldn’t draw subtitles.") }
    return CIImage(cgImage: cg).transformed(by: CGAffineTransform(translationX: 68, y: 476))
  }
  throw Issue("Shorten this subtitle to fit two lines: " + String(words.prefix(45)))
}

// Lazy drawing keeps memory proportional to the current cue, even for long clips.
private final class Overlay: @unchecked Sendable {
  let cues: [Cue]
  let lock = NSLock()
  var last: Int?
  var image: CIImage?
  init(_ cues: [Cue]) { self.cues = cues }
  func frame(_ request: AVAsynchronousCIImageFilteringRequest) {
    let time = request.compositionTime.seconds
    let raw = request.sourceImage
    guard let i = cues.firstIndex(where: { $0.start <= time && time < $0.end }) else {
      request.finish(with: raw, context: nil)
      return
    }
    do {
      let foreground = try lock.withLock { () throws -> CIImage in
        if i == last, let image { return image }
        let next = try captionImage(cues[i].text)
        last = i
        image = next
        return next
      }
      request.finish(with: foreground.composited(over: raw).cropped(to: raw.extent), context: nil)
    } catch { request.finish(with: error) }
  }
}
func checkCaptionFit(_ cues: [Cue]) throws {
  for cue in cues {
    _ = try autoreleasepool { try captionImage(cue.text) }
  }
}
func checkVideoSize(_ source: URL) async throws {
  let asset = AVURLAsset(url: source)
  guard let track = try await asset.loadTracks(withMediaType: .video).first else {
    throw Issue("No video track found.")
  }
  let size = try await track.load(.naturalSize)
  let orientation = try await track.load(.preferredTransform)
  let bounds = CGRect(origin: .zero, size: size).applying(orientation)
  guard bounds.width == 1080, bounds.height == 1920 else {
    throw Issue("Choose a 1080 × 1920 Reel Desk take for caption export.")
  }
}
func exportTake(_ source: URL, cues: [Cue], duration: Double, folder: URL? = nil) async throws
  -> URL
{
  try await checkVideoSize(source)
  let asset = AVURLAsset(url: source)
  if folder == nil { try prepareFolders() }
  let parent = folder ?? edits
  guard
    (try parent.resourceValues(forKeys: [.volumeAvailableCapacityKey]).volumeAvailableCapacity ?? 0)
      > Int(duration * 3_000_000) + 400_000_000
  else { throw Issue("Free more space before exporting.") }
  let dir = parent.appendingPathComponent("Edit " + UUID().uuidString.prefix(10), isDirectory: true)
  try FileManager.default.createDirectory(
    at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
  let output = dir.appendingPathComponent("Review.mp4")
  let subtitles = dir.appendingPathComponent("Captions.srt")
  try srt(cues).write(to: subtitles, atomically: true, encoding: .utf8)
  let overlay = Overlay(cues)
  let composition = AVMutableVideoComposition(
    asset: asset, applyingCIFiltersWithHandler: { request in overlay.frame(request) })
  composition.frameDuration = CMTime(value: 1, timescale: 30)
  guard let render = AVAssetExportSession(asset: asset, presetName: AVAssetExportPreset1920x1080)
  else { throw Issue("Couldn’t start export.") }
  render.videoComposition = composition
  render.outputURL = output
  render.outputFileType = .mp4
  render.shouldOptimizeForNetworkUse = true
  await render.export()
  guard render.status == .completed else {
    throw render.error ?? Issue("Export failed. The subtitles are in Edits.")
  }
  return output
}
