import AVFoundation
import AppKit
import CoreImage
import CoreMedia
import SwiftUI

let root = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask)[0]
  .appendingPathComponent("Reel Desk", isDirectory: true)
let takes = root.appendingPathComponent("Takes", isDirectory: true)
let target = CGRect(x: 0, y: 0, width: 1080, height: 1920)
let context = CIContext(options: [.cacheIntermediates: false])
struct Issue: LocalizedError {
  let info: String
  var errorDescription: String? { info }
  init(_ message: String) { info = message }
}
func portrait(_ device: AVCaptureDevice) -> AVCaptureDevice.Format? {
  device.formats.first { f in
    let d = f.formatDescription.dimensions
    return d.width == 1080 && d.height == 1920
      && f.videoSupportedFrameRateRanges.contains { $0.minFrameRate <= 30 && $0.maxFrameRate >= 30 }
  }
}
func framed(_ buffer: CVPixelBuffer) -> CIImage {
  let raw = CIImage(cvPixelBuffer: buffer)
  let factor = max(target.width / raw.extent.width, target.height / raw.extent.height)
  let scaled = raw.transformed(by: CGAffineTransform(scaleX: factor, y: factor))
  return scaled.transformed(
    by: CGAffineTransform(
      translationX: target.midX - scaled.extent.midX, y: target.midY - scaled.extent.midY)
  ).cropped(to: target)
}
// The same portrait image feeds the monitor and the writer. Mirroring and zoom
// are applied in the view only. One serial queue owns every writer mutation.
final class Movie {
  let writer: AVAssetWriter
  let video: AVAssetWriterInput
  let audio: AVAssetWriterInput
  let pixels: AVAssetWriterInputPixelBufferAdaptor
  var origin: CMTime?
  var frames = 0, samples = 0
  var last = CMTime.zero
  var limit: Double?
  init(_ url: URL, limit: Double? = nil) throws {
    self.limit = limit
    writer = try AVAssetWriter(outputURL: url, fileType: .mov)
    let props: [String: Any] = [
      AVVideoAverageBitRateKey: 12_000_000, AVVideoExpectedSourceFrameRateKey: 30,
      AVVideoMaxKeyFrameIntervalKey: 60,
    ]
    video = AVAssetWriterInput(
      mediaType: .video,
      outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 1080, AVVideoHeightKey: 1920,
        AVVideoCompressionPropertiesKey: props,
      ])
    audio = AVAssetWriterInput(
      mediaType: .audio,
      outputSettings: [
        AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48000, AVNumberOfChannelsKey: 1,
        AVEncoderBitRateKey: 128000,
      ])
    pixels = AVAssetWriterInputPixelBufferAdaptor(
      assetWriterInput: video,
      sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: 1080, kCVPixelBufferHeightKey as String: 1920,
        kCVPixelBufferIOSurfacePropertiesKey as String: [:] as [String: Any],
      ])
    video.expectsMediaDataInRealTime = true
    audio.expectsMediaDataInRealTime = true
    guard writer.canAdd(video), writer.canAdd(audio) else {
      throw Issue("Couldn’t configure H.264 and AAC.")
    }
    writer.add(video)
    writer.add(audio)
    writer.movieTimeScale = 600
    writer.movieFragmentInterval = CMTime(seconds: 5, preferredTimescale: 600)
    guard writer.startWriting() else { throw writer.error ?? Issue("Couldn’t open the take.") }
  }
  func push(_ image: CIImage, at pts: CMTime) throws -> Bool {
    if writer.status == .failed { throw writer.error ?? Issue("Video write failed.") }
    guard video.isReadyForMoreMediaData, let pool = pixels.pixelBufferPool else { return false }
    if origin == nil {
      origin = pts
      writer.startSession(atSourceTime: pts)
    }
    let elapsed = CMTimeSubtract(pts, origin!)
    if let limit, elapsed.seconds >= limit - 0.001 { return true }
    if elapsed.seconds < 0 || (frames > 0 && elapsed <= last) { return false }
    var buf: CVPixelBuffer?
    guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buf) == kCVReturnSuccess, let buf else {
      throw Issue("No video buffer available.")
    }
    context.render(image, to: buf, bounds: target, colorSpace: CGColorSpaceCreateDeviceRGB())
    guard pixels.append(buf, withPresentationTime: pts) else {
      throw writer.error ?? Issue("Couldn’t save a video frame.")
    }
    frames += 1
    last = elapsed
    return false
  }
  func sound(_ sample: CMSampleBuffer) throws {
    guard let origin, sample.presentationTimeStamp >= origin, audio.isReadyForMoreMediaData else {
      return
    }
    if let limit, (sample.presentationTimeStamp - origin).seconds >= limit { return }
    guard audio.append(sample) else {
      throw writer.error ?? Issue("Couldn’t write microphone audio.")
    }
    samples += 1
  }
  func finish(_ done: @escaping (URL, Error?) -> Void) {
    guard frames > 0, let origin, writer.status == .writing else {
      if writer.status == .writing { writer.cancelWriting() }
      done(
        writer.outputURL,
        writer.error ?? Issue("No video frames arrived. Try reopening the camera."))
      return
    }
    let end = CMTime(
      seconds: min(limit ?? .infinity, last.seconds + 1 / 30.0), preferredTimescale: 600)
    writer.endSession(atSourceTime: origin + end)
    video.markAsFinished()
    audio.markAsFinished()
    writer.finishWriting { [self] in
      done(
        writer.outputURL,
        writer.error ?? (samples == 0 ? Issue("No microphone audio. The video was saved.") : nil))
    }
  }
}
func verifyMovie(_ url: URL) async throws -> String {
  let asset = AVURLAsset(url: url)
  guard let video = try await asset.loadTracks(withMediaType: .video).first,
    let audio = try await asset.loadTracks(withMediaType: .audio).first
  else { throw Issue("Missing video or audio track.") }
  let s = try await video.load(.naturalSize)
  let rate = try await video.load(.nominalFrameRate)
  let a = try await audio.load(.timeRange)
  let v = try await video.load(.timeRange)
  let decoder = try AVAssetReader(asset: asset)
  let frames = AVAssetReaderTrackOutput(
    track: video,
    outputSettings: [
      kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
    ])
  let pcm = AVAssetReaderTrackOutput(
    track: audio, outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM])
  decoder.add(frames)
  decoder.add(pcm)
  guard decoder.startReading() else { throw Issue("Decoder failed") }
  var n = 0
  var samples = 0
  while let sample = frames.copyNextSampleBuffer() { if sample.imageBuffer != nil { n += 1 } }
  while let sample = pcm.copyNextSampleBuffer() { samples += sample.numSamples }
  let info = String(
    format: "%.0f × %.0f  •  %.2f fps  •  %d frames  •  %.3fs video  •  %.3fs audio  •  %d samples",
    s.width, s.height, rate, n, v.duration.seconds, a.duration.seconds, samples)
  guard
    s.width == 1080 && s.height == 1920 && n >= 70 && samples > 0 && decoder.status == .completed
      && abs(v.duration.seconds - a.duration.seconds) < 0.18 && abs(v.duration.seconds - 3) < 0.15
  else { throw Issue("Check recording. " + info) }
  return info
}

final class Monitor: ObservableObject {
  @Published var frame: CGImage?
  var ratio: CGFloat {
    guard let frame else { return 16.0 / 9 }
    return CGFloat(frame.width) / CGFloat(frame.height)
  }
}
final class Engine: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate,
  AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable
{
  let queue = DispatchQueue(label: "ReelDesk.capture", qos: .userInitiated)
  private var session: AVCaptureSession?
  private var picture: AVCaptureVideoDataOutput?
  private var sound: AVCaptureAudioDataOutput?
  private var movie: Movie?
  private var lastDraw = 0.0, lastAudio = 0.0
  private var active = false
  var sendFrame: ((CGImage, Int, Int) -> Void)?
  var sendLevel: ((Double) -> Void)?
  var fail: ((String) -> Void)?
  var finished: ((URL, Error?, Bool) -> Void)?

  func shutdown() {
    active = false
    if movie != nil { finish() }
    session?.stopRunning()
    picture?.setSampleBufferDelegate(nil, queue: nil)
    sound?.setSampleBufferDelegate(nil, queue: nil)
    session = nil
    picture = nil
    sound = nil
  }
  func start(camera: AVCaptureDevice, mic: AVCaptureDevice?, fallback: Bool = false) throws
    -> String?
  {
    shutdown()
    let session = AVCaptureSession()
    let cam = try AVCaptureDeviceInput(device: camera)
    let vo = AVCaptureVideoDataOutput()
    vo.alwaysDiscardsLateVideoFrames = true
    session.beginConfiguration()
    if session.canSetSessionPreset(.high) { session.sessionPreset = .high }
    guard session.canAddInput(cam) else {
      session.commitConfiguration()
      throw Issue("Camera unavailable. Try a different camera.")
    }
    session.addInput(cam)
    guard session.canAddOutput(vo) else {
      session.commitConfiguration()
      throw Issue("Camera preview unavailable.")
    }
    session.addOutput(vo)
    if let c = vo.connection(with: .video), c.isVideoMirroringSupported {
      c.automaticallyAdjustsVideoMirroring = false
      c.isVideoMirrored = false
    }
    vo.setSampleBufferDelegate(self, queue: queue)
    var microphone: String?
    if let mic, let ai = try? AVCaptureDeviceInput(device: mic), session.canAddInput(ai) {
      session.addInput(ai)
      let ao = AVCaptureAudioDataOutput()
      if session.canAddOutput(ao) {
        session.addOutput(ao)
        ao.setSampleBufferDelegate(self, queue: queue)
        sound = ao
        microphone = mic.localizedName
      } else {
        session.removeInput(ai)
      }
    }
    session.commitConfiguration()
    self.session = session
    picture = vo
    // macOS may renegotiate activeFormat at startup. Request portrait after
    // the graph is live, and always accept the delivered dimensions.
    session.startRunning()
    guard session.isRunning else {
      shutdown()
      throw Issue("Camera didn’t start. Close other camera apps or choose another source.")
    }
    if !fallback {
      do {
        try camera.lockForConfiguration()
        defer { camera.unlockForConfiguration() }
        if let f = portrait(camera) { camera.activeFormat = f }
        if camera.activeFormat.videoSupportedFrameRateRanges.contains(where: {
          $0.maxFrameRate >= 30 && $0.minFrameRate <= 30
        }) {
          camera.activeVideoMinFrameDuration = CMTime(value: 1, timescale: 30)
          camera.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: 30)
        }
      } catch { /* keep the working device default */  }
    }
    active = true
    return microphone
  }
  func begin(url: URL, test: Bool) {
    guard active, movie == nil else {
      fail?("Start the camera first.")
      return
    }
    do { movie = try Movie(url, limit: test ? 3 : nil) } catch { finished?(url, error, test) }
  }
  func finish(_ fault: Error? = nil) {
    guard let m = movie else { return }
    movie = nil
    let task = finished
    m.finish { url, error in task?(url, fault ?? error, m.limit != nil) }
  }
  func captureOutput(
    _ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
    from connection: AVCaptureConnection
  ) {
    guard active else { return }
    do {
      if output === picture, let buffer = sampleBuffer.imageBuffer {
        let image = framed(buffer)
        if let movie, try movie.push(image, at: sampleBuffer.presentationTimeStamp) { finish() }
        let now = ProcessInfo.processInfo.systemUptime
        let raw = CIImage(cvPixelBuffer: buffer)
        if now - lastDraw >= 0.029, let cg = context.createCGImage(raw, from: raw.extent) {
          lastDraw = now
          sendFrame?(cg, CVPixelBufferGetWidth(buffer), CVPixelBufferGetHeight(buffer))
        }
      } else if output === sound {
        try movie?.sound(sampleBuffer)
        let now = ProcessInfo.processInfo.systemUptime
        if now - lastAudio > 0.055 {
          lastAudio = now
          let db = connection.audioChannels.map { $0.averagePowerLevel }.max() ?? -90
          sendLevel?(min(1, max(0, (Double(db) + 55) / 55)))
        }
      }
    } catch { finish(error) }
  }
}
