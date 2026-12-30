import AVFoundation
import AppKit
import CoreImage
import Speech

struct Cue {
  let start: Double
  let end: Double
  let text: String
}

let edits = root.appendingPathComponent("Edits", isDirectory: true)
func prepareFolders() throws {
  for folder in [root, takes, edits] {
    try FileManager.default.createDirectory(
      at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let info = try folder.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey])
    guard info.isDirectory == true, info.isSymbolicLink != true else {
      throw Issue("Choose a regular Reel Desk folder in Movies.")
    }
  }
}

func movieLength(_ url: URL) async throws -> Double {
  guard url.isFileURL else { throw Issue("Select a local file.") }
  let asset = AVURLAsset(url: url)
  let length = try await asset.load(.duration).seconds
  guard length.isFinite, length > 0, length <= 600 else {
    throw Issue("Choose a video up to ten minutes long.")
  }
  return length
}

private func stamp(_ seconds: Double) -> String {
  let n = Int((seconds * 1000).rounded())
  return String(
    format: "%02d:%02d:%02d,%03d", n / 3_600_000, n / 60000 % 60, n / 1000 % 60, n % 1000)
}
func srt(_ cues: [Cue]) -> String {
  cues.enumerated().map { i, c in
    "\(i+1)\n\(stamp(c.start)) --> \(stamp(c.end))\n\(c.text)\n"
  }.joined(separator: "\n")
}
func readSRT(_ file: URL, duration: Double) throws -> [Cue] {
  let invalid = Issue("Use a UTF-8 SRT with short, non-overlapping cues inside this video.")
  guard file.isFileURL, try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true
  else { throw invalid }
  let handle = try FileHandle(forReadingFrom: file)
  defer { try? handle.close() }
  guard let data = try handle.read(upToCount: 262145), data.count <= 262144,
    let text = String(data: data, encoding: .utf8)
  else { throw invalid }
  return try parseSRT(text, duration: duration)
}
func parseSRT(_ text: String, duration: Double) throws -> [Cue] {
  let invalid = Issue("Use a UTF-8 SRT with short, non-overlapping cues inside this video.")
  guard text.utf8.count <= 262144 else { throw invalid }
  func time(_ raw: String) throws -> Double {
    let parts = raw.trimmingCharacters(in: .whitespaces).components(
      separatedBy: CharacterSet(charactersIn: ":,"))
    guard parts.map({ $0.count }) == [2, 2, 2, 3],
      parts.allSatisfy({ $0.utf8.allSatisfy { (48...57).contains($0) } })
    else { throw invalid }
    let n = parts.compactMap(Int.init)
    guard n.count == 4, n[1] < 60, n[2] < 60 else { throw invalid }
    return Double(n[0] * 3600 + n[1] * 60 + n[2]) + Double(n[3]) / 1000
  }
  var result = [Cue]()
  for part in text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n\n") {
    let lines = part.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\n")
    if lines == [""] { continue }
    guard lines.count >= 3, result.count < 2000 else { throw invalid }
    let times = lines[1].components(separatedBy: "-->")
    guard times.count == 2 else { throw invalid }
    let a = try time(times[0])
    let b = try time(times[1])
    let words = lines.dropFirst(2).joined(separator: " ").trimmingCharacters(in: .whitespaces)
    guard a >= (result.last?.end ?? 0), b > a, b <= duration + 0.05, !words.isEmpty,
      words.utf8.count <= 500
    else { throw invalid }
    result.append(Cue(start: a, end: b, text: words))
  }
  guard !result.isEmpty else { throw invalid }
  return result
}

private let unavailable = Issue(
  "On-device US English recognition is unavailable. Check Speech Recognition in Privacy & Security, or select Choose SRT."
)
// Keep each recognition request short and never fall back to network recognition.
@MainActor private final class Recognition {
  var task: SFSpeechRecognitionTask?
  var callback: CheckedContinuation<[SFTranscriptionSegment], Error>?
  func finish(_ result: Result<[SFTranscriptionSegment], Error>) {
    guard let callback else { return }
    self.callback = nil
    task?.cancel()
    task = nil
    callback.resume(with: result)
  }
  func run(_ url: URL, using recognizer: SFSpeechRecognizer) async throws
    -> [SFTranscriptionSegment]
  {
    let request = SFSpeechURLRecognitionRequest(url: url)
    request.requiresOnDeviceRecognition = true
    request.shouldReportPartialResults = false
    request.addsPunctuation = true
    return try await withCheckedThrowingContinuation { continuation in
      callback = continuation
      task = recognizer.recognitionTask(with: request) { result, error in
        Task { @MainActor in
          if let result, result.isFinal {
            self.finish(.success(result.bestTranscription.segments))
          } else if error != nil {
            self.finish(.failure(unavailable))
          }
        }
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + 90) { [weak self] in
        self?.finish(.failure(unavailable))
      }
    }
  }
}
@MainActor func transcribe(_ url: URL, duration: Double) async throws -> [Cue] {
  let allowed = await withCheckedContinuation { reply in
    SFSpeechRecognizer.requestAuthorization { reply.resume(returning: $0 == .authorized) }
  }
  guard allowed, let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US")),
    recognizer.supportsOnDeviceRecognition, recognizer.isAvailable
  else { throw unavailable }
  let asset = AVURLAsset(url: url)
  var cues = [Cue]()
  for base in stride(from: 0.0, to: duration, by: 45) {
    let length = min(45, duration - base)
    if length < 0.1 { break }
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(
      UUID().uuidString + ".m4a")
    defer { try? FileManager.default.removeItem(at: tmp) }
    guard let cut = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A)
    else { throw unavailable }
    cut.outputURL = tmp
    cut.outputFileType = .m4a
    cut.timeRange = CMTimeRange(
      start: CMTime(seconds: base, preferredTimescale: 600),
      duration: CMTime(seconds: length, preferredTimescale: 600))
    await cut.export()
    guard cut.status == .completed else { throw Issue("Couldn’t read the audio. Try an SRT file.") }
    let parts = try await Recognition().run(tmp, using: recognizer)
    var line = ""
    var start = base
    var end = base
    func flush(_ until: Double) {
      let stop = min(base + length, until, max(start + 0.45, end + 0.12))
      if !line.isEmpty, stop > start { cues.append(Cue(start: start, end: stop, text: line)) }
      line = ""
    }
    for p in parts {
      let t = base + p.timestamp
      if line.count + p.substring.count > 38 || t - start > 2.8 || t - end > 0.55 { flush(t) }
      if line.isEmpty { start = t } else { line += " " }
      line += p.substring
      end = t + p.duration
    }
    flush(base + length)
  }
  guard !cues.isEmpty else { throw Issue("No speech detected. Try an SRT file.") }
  return cues
}
