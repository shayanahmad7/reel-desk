import AVFoundation
import AppKit

let base = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let movie = base.appendingPathComponent("take.mov")
let srtFile = base.appendingPathComponent("sample.srt")
let font = URL(fileURLWithPath: "docs/fonts/Atkinson-Medium.ttf")
CTFontManagerRegisterFontsForURL(font as CFURL, .process, nil)
guard NSFont(name: "AtkinsonHyperlegibleNext-Medium", size: 54) != nil else {
  throw Issue("Missing typeface")
}
Task {
  do {
    let length = try await movieLength(movie)
    let timed = [
      Cue(start: 0.5, end: 1.5, text: "Keep the camera at eye level."),
      Cue(start: 2, end: 2.9, text: "A second caption."),
    ]
    try srt(timed).write(to: srtFile, atomically: true, encoding: .utf8)
    let cues = try readSRT(srtFile, duration: length)
    guard srt(cues) == srt(timed) else { throw Issue("Subtitle round trip failed.") }
    for bad in [
      "", String(repeating: "z", count: 265000), srt(timed + timed),
      "1\n00:00:00,000 --> 00:10:00,000\nOut of range",
    ] {
      try bad.write(to: srtFile, atomically: true, encoding: .utf8)
      guard (try? readSRT(srtFile, duration: length)) == nil else {
        throw Issue("Invalid subtitle accepted.")
      }
    }
    let url = try await exportTake(movie, cues: cues, duration: length, folder: base)
    print(try await verifyMovie(url))
    print(url.path)
    exit(0)
  } catch {
    print(error)
    exit(1)
  }
}
dispatchMain()
