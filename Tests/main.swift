// Offline exercise of the app's normal, unlimited recording path.
// Input is a 30 fps landscape clip with audio. No capture devices are opened.
import AVFoundation
import CoreMedia
import Foundation

guard CommandLine.arguments.count == 3 else { throw Issue("Supply source and destination paths.") }
let input = AVURLAsset(url: URL(fileURLWithPath: CommandLine.arguments[1]))
let output = URL(fileURLWithPath: CommandLine.arguments[2])
let reader = try AVAssetReader(asset: input)
let video = AVAssetReaderTrackOutput(
  track: input.tracks(withMediaType: .video)[0],
  outputSettings: [
    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
  ])
let audio = AVAssetReaderTrackOutput(
  track: input.tracks(withMediaType: .audio)[0],
  outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM])
reader.add(video)
reader.add(audio)
guard reader.startReading() else { throw Issue("Failed to open source.") }
let movie = try Movie(output)
func waitUntilReady(_ track: AVAssetWriterInput) throws {
  let deadline = Date().addingTimeInterval(5)
  while !track.isReadyForMoreMediaData {
    guard Date() < deadline else { throw Issue("Writer stalled.") }
    usleep(1000)
  }
}
var v = video.copyNextSampleBuffer()
var a = audio.copyNextSampleBuffer()
while v != nil || a != nil {
  try autoreleasepool {
    if let frame = v, a == nil || frame.presentationTimeStamp <= a!.presentationTimeStamp {
      try waitUntilReady(movie.video)
      _ = try movie.push(framed(frame.imageBuffer!), at: frame.presentationTimeStamp)
      v = video.copyNextSampleBuffer()
    } else if let sample = a {
      try waitUntilReady(movie.audio)
      try movie.sound(sample)
      a = audio.copyNextSampleBuffer()
    }
  }
}
guard reader.status == .completed else { throw Issue("Source decode failed.") }
movie.finish { _, error in
  if let error {
    print(error)
    exit(1)
  }
  print("Recorded \(movie.frames) video frames and \(movie.samples) audio buffers.")
  exit(0)
}
dispatchMain()
