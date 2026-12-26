@preconcurrency import AVFoundation
import AVKit
import AppKit
import SwiftUI
import UniformTypeIdentifiers

enum Phase { case off, starting, ready, counting, filming, finishing, review }
enum Zoom: String, CaseIterable {
  case wide = "Wide"
  case fit = "Frame"
  case close = "Closer"
}
let accent = Color(red: 1, green: 0.24, blue: 0.21)
let fileManager = FileManager.default

// UI state is confined to the main queue. Engine callbacks hop there before publishing.
final class Camera: ObservableObject, @unchecked Sendable {
  weak var window: NSWindow?
  func fullScreen() {
    guard let window else { return }
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
    DispatchQueue.main.async { window.toggleFullScreen(nil) }
  }

  let engine = Engine(), monitor = Monitor()
  @Published var phase: Phase = .off
  @Published var mic = ""
  @Published var source = ""
  @Published var framesShown = 0
  @Published var status = ""
  @Published var issue = ""
  @Published var timerText = "00:00"
  @Published var meter = 0.0
  @Published var last: URL?
  @Published var player: AVPlayer?
  @Published var editing = false
  @Published var testing = false
  @Published var heard = false
  @Published var cameraID = ""
  @Published var micID = ""
  @Published var countdown = 0
  @Published var zoom: Zoom = .wide
  @Published var mirror = true
  @Published var guides = false
  @Published var seconds = 3
  @Published var cue = ""
  var cameras: [AVCaptureDevice] {
    AVCaptureDevice.DiscoverySession(
      deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera], mediaType: .video,
      position: .unspecified
    ).devices
  }
  var microphones: [AVCaptureDevice] {
    AVCaptureDevice.DiscoverySession(
      deviceTypes: [.microphone, .external], mediaType: .audio, position: .unspecified
    ).devices
  }
  var busy: Bool { editing || testing || [.counting, .filming, .finishing].contains(phase) }
  var cameraDenied: Bool {
    [.denied, .restricted].contains(AVCaptureDevice.authorizationStatus(for: .video))
  }
  var micDenied: Bool {
    [.denied, .restricted].contains(AVCaptureDevice.authorizationStatus(for: .audio))
  }
  private var tick: Timer?, watch: Timer?
  private var generation = 0, frameCount = 0
  private var lastFrame = 0.0, startTime = 0.0, lastMic = 0.0
  private var retry = false
  init() {
    engine.sendFrame = { [weak self] image, w, h in
      DispatchQueue.main.async {
        guard let self, self.phase != .off, self.phase != .review else { return }
        self.lastFrame = ProcessInfo.processInfo.systemUptime
        self.frameCount += 1
        if self.frameCount == 1 || self.frameCount % 15 == 0 { self.framesShown = self.frameCount }
        self.monitor.frame = image
        let source = "\(w) × \(h)"
        if self.source != source { self.source = source }
        if self.phase == .starting {
          self.phase = .ready
          self.issue = ""
          self.status = ""
        }
      }
    }
    engine.sendLevel = { [weak self] level in
      DispatchQueue.main.async {
        guard let self, self.phase != .off, self.phase != .review else { return }
        self.meter = level
        self.lastMic = ProcessInfo.processInfo.systemUptime
        if !self.heard { self.heard = true }
      }
    }
    engine.fail = { [weak self] message in DispatchQueue.main.async { self?.failed(message) } }
    engine.finished = { [weak self] url, error, test in
      if test {
        Task { [weak self] in
          var result: String
          do {
            if let error { throw error }
            result = "Passed  •  " + (try await verifyMovie(url))
          } catch { result = "Failed  •  " + error.localizedDescription }
          if fileManager.fileExists(atPath: url.path) {
            do { try fileManager.removeItem(at: url) } catch {
              result += "\nRemove temporary file at " + url.path
            }
          }
          let gone = !fileManager.fileExists(atPath: url.path)
          let row = result + "\nTemporary clip removed: \(gone)\n"

          guard let self else { return }
          await MainActor.run {
            self.testing = false
            self.phase = .ready
            self.off()
            self.status = row
          }
        }
      } else {
        DispatchQueue.main.async {
          guard let self else { return }
          self.phase = .ready
          if error == nil && fileManager.fileExists(atPath: url.path) { self.last = url }
          if let error {
            self.issue = error.localizedDescription
            self.status = ""
          } else {
            self.status = "Saved  ·  " + url.lastPathComponent
          }
        }
      }
    }
  }
  func setUp() {
    do { try prepareFolders() } catch { issue = error.localizedDescription }
    cameraID =
      (AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .unspecified)
      ?? AVCaptureDevice.default(for: .video))?.uniqueID ?? ""
    micID = AVCaptureDevice.default(for: .audio)?.uniqueID ?? ""
    if cameraDenied { issue = "Allow Reel Desk in Privacy & Security → Camera." }
  }
  func selectInput() { if phase == .ready || phase == .starting { start() } }
  func start(fallback: Bool = false) {
    guard !busy else { return }
    closePlayer()
    generation += 1
    let key = generation
    watch?.invalidate()
    phase = .starting
    heard = false
    meter = 0
    mic = ""
    source = ""
    issue = ""
    timerText = "00:00"
    monitor.frame = nil
    frameCount = 0
    lastFrame = 0
    lastMic = 0
    retry = fallback
    status = fallback ? "Retrying with the default format…" : "Starting camera…"
    let chosen = cameraID
    let sound = micID
    Task { @MainActor in
      let video = await AVCaptureDevice.requestAccess(for: .video)
      guard key == generation else { return }
      guard video else {
        failed("Allow Reel Desk in Privacy & Security → Camera.")
        return
      }
      let cam = AVCaptureDevice(uniqueID: chosen) ?? AVCaptureDevice.default(for: .video)
      guard let cam else {
        failed("No camera connected. Choose a camera and retry.")
        return
      }
      let access = AVCaptureDevice.authorizationStatus(for: .audio)
      let audio =
        access == .authorized
        ? (AVCaptureDevice(uniqueID: sound) ?? AVCaptureDevice.default(for: .audio)) : nil
      engine.queue.async { [weak self] in
        guard let self else { return }
        do {
          let name = try self.engine.start(camera: cam, mic: audio, fallback: fallback)
          DispatchQueue.main.async {
            guard self.generation == key else { return }
            self.mic = name ?? ""
            self.lastFrame = ProcessInfo.processInfo.systemUptime
            self.watch = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) {
              [weak self] _ in self?.check()
            }
            if access == .notDetermined { self.enableMic() }
          }
        } catch {
          DispatchQueue.main.async {
            guard self.generation == key else { return }
            if !fallback {
              self.start(fallback: true)
            } else {
              self.failed(error.localizedDescription)
            }
          }
        }
      }
    }
  }
  func enableMic() {
    if micDenied {
      privacy("Microphone")
      return
    }
    let key = generation
    AVCaptureDevice.requestAccess(for: .audio) { granted in
      DispatchQueue.main.async {
        if granted && self.generation == key { self.start() }
      }
    }
  }
  func privacy(_ type: String) {
    if let url = URL(
      string: "x-apple.systempreferences:com.apple.preference.security?Privacy_" + type)
    {
      NSWorkspace.shared.open(url)
    }
  }
  func check() {
    let now = ProcessInfo.processInfo.systemUptime
    if phase == .filming {
      let s = Int(now - startTime)
      timerText = String(format: "%02d:%02d", s / 60, s % 60)
      if (testing && s >= 5) || now - lastFrame > 2.5 || now - lastMic > 2.5
        || freeSpace() < 400_000_000
      {
        stop()
      }
    } else if [.ready, .starting, .counting].contains(phase), lastFrame > 0, now - lastFrame > 4 {
      if phase == .counting { cancel() }
      if retry {
        failed("No frames received. Choose another camera or retry.")
      } else {
        start(fallback: true)
      }
    }
    if heard && now - lastMic > 2 {
      heard = false
      meter = 0
    }
  }
  func freeSpace() -> Int {
    (try? takes.resourceValues(forKeys: [.volumeAvailableCapacityKey]).volumeAvailableCapacity) ?? 0
  }
  func failed(_ message: String) {
    if phase == .filming {
      stop()
    } else {
      off()
      issue = message
    }
  }
  func closePlayer() {
    player?.pause()
    player = nil
  }
  func off() {
    if busy { return }
    generation += 1
    watch?.invalidate()
    closePlayer()
    monitor.frame = nil
    mic = ""
    phase = .off
    status = ""
    issue = ""
    meter = 0
    heard = false
    source = ""
    timerText = "00:00"
    engine.queue.async { self.engine.shutdown() }
  }
  func action() {
    guard !editing && !testing else { return }
    switch phase {
    case .off, .review: start()
    case .starting: off()
    case .counting: cancel()
    case .filming: stop()
    case .ready:
      guard heard else {
        if micDenied { privacy("Microphone") } else { start() }
        return
      }
      guard freeSpace() > 850_000_000 else {
        issue = "Free at least 850 MB before recording."
        return
      }
      issue = ""
      status = ""
      countdown = seconds
      timerText = "00:00"
      if countdown == 0 {
        record()
        return
      }
      phase = .counting
      tick = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] t in
        guard let self else {
          t.invalidate()
          return
        }
        self.countdown -= 1
        if self.countdown == 0 {
          t.invalidate()
          self.record()
        }
      }
    case .finishing: break
    }
  }
  func cancel() {
    tick?.invalidate()
    countdown = 0
    phase = .ready
  }
  func record(test: Bool = false) {
    guard heard, phase == .ready || phase == .counting else {
      if phase == .counting { cancel() }
      return
    }
    do { try prepareFolders() } catch {
      cancel()
      issue = error.localizedDescription
      return
    }
    let fmt = DateFormatter()
    fmt.dateFormat = "yyyy-MM-dd HH.mm.ss"
    let url =
      test
      ? fileManager.temporaryDirectory.appendingPathComponent(
        "ReelDesk-check-" + UUID().uuidString + ".mov")
      : takes.appendingPathComponent(
        "Take " + fmt.string(from: Date()) + " " + UUID().uuidString.prefix(4) + ".mov")
    phase = .filming
    testing = test
    issue = ""
    status = test ? "3-second test · auto-delete" : ""
    startTime = ProcessInfo.processInfo.systemUptime
    engine.queue.async { self.engine.begin(url: url, test: test) }
  }
  func stop() {
    guard phase == .filming else { return }
    phase = .finishing
    engine.queue.async { self.engine.finish() }
  }
  func review(_ url: URL) {
    guard !busy else { return }
    off()
    last = url
    let p = AVPlayer(url: url)
    p.isMuted = false
    player = p
    phase = .review
    status = url.lastPathComponent
  }
  func choose() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.movie, .mpeg4Movie, .quickTimeMovie]
    panel.directoryURL = takes
    panel.prompt = "Open"
    if panel.runModal() == .OK, let url = panel.url { review(url) }
  }
  func caption() {
    guard let url = last, !busy else { return }
    let menu = NSAlert()
    menu.messageText = "Caption a take"
    menu.informativeText =
      "Use on-device US English speech recognition or choose a UTF-8 subtitle file. Each export creates a new MP4 and SRT in Movies/Reel Desk/Edits."
    menu.addButton(withTitle: "Auto captions")
    menu.addButton(withTitle: "Choose SRT…")
    menu.addButton(withTitle: "Cancel")
    var manual: URL?
    switch menu.runModal() {
    case .alertFirstButtonReturn: break
    case .alertSecondButtonReturn:
      let panel = NSOpenPanel()
      panel.allowedContentTypes = [UTType(filenameExtension: "srt") ?? .plainText]
      guard panel.runModal() == .OK, let file = panel.url else { return }
      manual = file
    default: return
    }
    off()
    editing = true
    status = "Making captions on this Mac…"
    Task { @MainActor in
      defer { editing = false }
      do {
        let length = try await movieLength(url)
        let cues: [Cue]
        if let manual {
          cues = try readSRT(manual, duration: length)
        } else {
          cues = try await transcribe(url, duration: length)
        }
        status = "Rendering the captioned video…"
        let output = try await exportTake(url, cues: cues, duration: length)
        status = "Draft saved. Review the words and timing before sharing."
        NSWorkspace.shared.activateFileViewerSelecting([output])
      } catch { status = error.localizedDescription }
    }
  }
}
