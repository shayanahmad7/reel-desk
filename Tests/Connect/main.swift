import AVFoundation

func require(_ condition: Bool, _ reason: String) throws {
  if !condition { throw Issue(reason) }
}

func checkPolicy() throws {
  let mock: Object = [
    "isolatedDynamicTools": true, "modelProvider": "openai", "model": "sample",
    "approvalPolicy": "never",
    "sandbox": ["type": "readOnly", "networkAccess": false], "instructionSources": [],
    "thread": ["id": "expected", "ephemeral": true],
  ]
  let value = try CodexSession.isolated(mock, model: "sample")
  try require(value == "expected", "Rejected isolated thread")
  for field in mock.keys {
    var modified = mock
    modified.removeValue(forKey: field)
    try require(
      (try? CodexSession.isolated(modified, model: "sample")) == nil,
      "Missing isolation field accepted")
  }
  for bad in [
    "file:///foo", "https://auth.openai.com.example", "http://auth.openai.com",
    "https://auth.openai.com@example.org", "https://auth.openai.com:4000",
  ] {
    try require(CodexSession.loginURL(bad) == nil, "Accepted an unsafe URL")
  }
  try require(
    CodexSession.loginURL("https://auth.openai.com/authorize") != nil, "Sign-in host rejected")
  let valid = #"{"startMs":0,"endMs":500,"text":"Hello"}"#
  for row in [
    valid + "," + valid, #"{"startMs":-50,"endMs":10,"text":"Hi"}"#,
    #"{"startMs":0,"endMs":999999,"text":"Hi"}"#,
    #"{"startMs":0,"endMs":100,"text":"Hi\nthere"}"#,
    #"{"startMs":100,"endMs":50,"text":"Hi"}"#, "false",
  ] {
    try require(
      (try? decodeCaptions("{\"captions\":[\(row)]}", seconds: 2)) == nil, "Invalid cue accepted")
  }
  let captions = try decodeCaptions("{\"captions\":[\(valid)]}", seconds: 2)
  let parsed = try parseSRT(srt(captions), duration: 2)
  try require(parsed.count == 1 && parsed[0].text == "Hello", "SRT mismatch")
  print("Isolation, login URL, transcript and subtitle checks passed.")
}

func run() async throws {
  try checkPolicy()
  let movie = URL(fileURLWithPath: CommandLine.arguments[1])
  let folder = try privateFolder()
  defer { try? FileManager.default.removeItem(at: folder) }
  let audio = folder.appendingPathComponent("Speech.m4a")
  let duration = try await movieLength(movie)
  try await extractSpeech(movie, to: audio, start: 0, seconds: duration)
  let export = AVURLAsset(url: audio)
  let tracks = try await export.load(.tracks)
  let metadata = try await export.load(.metadata)
  try require(tracks.count == 1 && tracks.first?.mediaType == .audio, "Unexpected tracks")
  try require(
    !metadata.contains(where: { $0.stringValue == "PRIVATE-TEST-FIELD" }), "Leaked source metadata")
  let slice = folder.appendingPathComponent("Slice.m4a")
  try await extractSpeech(movie, to: slice, start: 1, seconds: 2)
  let partLength = try await movieLength(slice)
  try require(abs(partLength - 2) < 0.1, "Slice mismatch")
  print("Audio-only extraction, metadata and timing checks passed.")
  guard CommandLine.arguments.last == "--live" else { return }
  let session = CodexSession()
  defer { session.close() }
  try session.start()
  guard let account = try session.account() else {
    throw Issue("Sign in to ChatGPT in Codex first.")
  }
  let cues = try session.captions(audio, seconds: duration, approved: account)
  try require(
    cues.contains(where: { $0.text.lowercased().contains("learning") }), "Speech mismatch")
  let roundtrip = try parseSRT(srt(cues), duration: duration)
  try checkCaptionFit(roundtrip)
  let output = try await exportTake(movie, cues: roundtrip, duration: duration, folder: folder)
  print("ChatGPT audio transcription and render passed.", try await verifyMovie(output))
}

Task.detached {
  do { try await run() } catch {
    print(error)
    exit(1)
  }
  exit(0)
}
dispatchMain()
