import AVFoundation

func privateFolder() throws -> URL {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
    UUID().uuidString, isDirectory: true)
  try FileManager.default.createDirectory(
    at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
  return folder
}

// Build a fresh audio-only composition. Never attach the source file or copy its metadata.
func extractSpeech(_ movie: URL, to output: URL, start: Double, seconds: Double) async throws {
  let source = AVURLAsset(url: movie)
  let composition = AVMutableComposition()
  let error = Issue("Couldn’t prepare the audio. Check that the take contains sound.")
  guard let track = try await source.loadTracks(withMediaType: .audio).first,
    let audio = composition.addMutableTrack(
      withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
  else { throw error }
  let range = CMTimeRange(
    start: CMTime(seconds: start, preferredTimescale: 48000),
    duration: CMTime(seconds: seconds, preferredTimescale: 48000))
  let overlap = CMTimeRangeGetIntersection(range, otherRange: try await track.load(.timeRange))
  guard !overlap.isEmpty else { throw error }
  try audio.insertTimeRange(overlap, of: track, at: overlap.start - range.start)
  guard let job = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetAppleM4A)
  else { throw error }
  job.outputURL = output
  job.outputFileType = .m4a
  job.metadata = []
  await job.export()
  guard job.status == .completed else { throw error }
  let tracks = try await AVURLAsset(url: output).load(.tracks)
  guard tracks.count == 1, tracks.first?.mediaType == .audio else { throw error }
}
