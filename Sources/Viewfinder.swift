import AVKit
import AppKit
import SwiftUI

struct Live: View {
  @ObservedObject var display: Monitor
  let size: CGSize
  let zoom: Zoom
  let mirror: Bool
  var body: some View {
    let cropWidth = size.height * 9 / 16
    let ratio = display.ratio
    let wide = zoom == .wide
    let height = max(size.height, cropWidth / ratio)
    let margin = max(0, (size.width - cropWidth) * 0.5)
    ZStack {
      if let image = display.frame {
        Image(decorative: image, scale: 1).resizable().interpolation(.high)
          .frame(width: height * ratio, height: height)
          .scaleEffect(x: mirror ? -1 : 1, y: 1)
          .frame(width: wide ? size.width : cropWidth, height: size.height)
          .clipped().scaleEffect(zoom == .close ? 1.65 : 1, anchor: UnitPoint(x: 0.5, y: 0.42))
        if wide {
          HStack(spacing: 0) {
            Color.black.opacity(0.54).frame(width: margin)
            Rectangle().fill(.clear).overlay {
              Rectangle().strokeBorder(.white.opacity(0.75), lineWidth: 1)
            }.frame(width: cropWidth)
            Color.black.opacity(0.54).frame(width: margin)
          }.frame(width: size.width, height: size.height).allowsHitTesting(false)
        }
      } else {
        Color(white: 0.055)
      }
    }.frame(width: size.width, height: size.height).clipped()
  }
}
struct Player: NSViewRepresentable {
  let player: AVPlayer
  func makeNSView(context: Context) -> AVPlayerView {
    let v = AVPlayerView()
    v.controlsStyle = .floating
    v.player = player
    v.videoGravity = .resizeAspect
    return v
  }
  func updateNSView(_ v: AVPlayerView, context: Context) {
    if v.player !== player { v.player = player }
  }
}
struct Guides: View {
  var body: some View {
    GeometryReader { g in
      let w = g.size.width
      let h = g.size.height
      Path { p in
        for x in [1.0 / 3, 2.0 / 3] {
          p.move(to: CGPoint(x: w * x, y: 0))
          p.addLine(to: CGPoint(x: w * x, y: h))
          p.move(to: CGPoint(x: 0, y: h * x))
          p.addLine(to: CGPoint(x: w, y: h * x))
        }
      }.stroke(.white.opacity(0.48), lineWidth: 0.7)
      RoundedRectangle(cornerRadius: 4).stroke(
        .white.opacity(0.85), style: StrokeStyle(lineWidth: 1, dash: [4, 5])
      )
      .frame(width: w * 0.78, height: h * 0.108).position(x: w * 0.46, y: h * 0.69)
    }.allowsHitTesting(false)
  }
}
struct SettingsBox: View {
  @ObservedObject var m: Camera
  @Binding var show: Bool
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text("Camera settings").font(.headline)
      Picker("Camera", selection: $m.cameraID) {
        ForEach(m.cameras, id: \.uniqueID) { d in Text(d.localizedName).tag(d.uniqueID) }
      }.onChange(of: m.cameraID) { _, _ in m.selectInput() }
      Picker("Audio", selection: $m.micID) {
        ForEach(m.microphones, id: \.uniqueID) { d in Text(d.localizedName).tag(d.uniqueID) }
      }.onChange(of: m.micID) { _, _ in m.selectInput() }
      Picker("Countdown", selection: $m.seconds) {
        Text("Off").tag(0)
        Text("3 sec").tag(3)
        Text("5 sec").tag(5)
      }.pickerStyle(.segmented)
      Toggle("Mirror preview only", isOn: $m.mirror)
      Toggle("Grid and caption area", isOn: $m.guides)
      Divider()
      Text("Saved video   1080 × 1920   ·   9:16").font(.callout)
      if !m.source.isEmpty {
        Text("Camera feed   " + m.source).foregroundStyle(.secondary)
        Text("Preview   " + String(m.framesShown) + " frames").font(.caption).foregroundStyle(
          .secondary)
      }
      Button("Test camera and mic for 3 seconds") {
        show = false
        m.record(test: true)
      }
      .disabled(m.phase != .ready || !m.heard)
      Text("Checks the saved picture and audio, then deletes the test clip.").font(.caption)
        .foregroundStyle(.secondary)
    }.padding(20).frame(width: 340)
  }
}
struct Desk: View {
  @ObservedObject var m: Camera
  @State var settings = false
  @State var note = false
  @State var showCue = false
  @State var full = false
  var active: Bool { m.phase != .off && m.phase != .review }
  var label: String {
    switch m.phase {
    case .off: return m.cameraDenied ? "Camera access" : "Start camera"
    case .starting: return "Cancel"
    case .ready: return m.heard ? "Record" : (m.micDenied ? "Allow mic" : "Retry mic")
    case .review: return "Camera"
    case .counting: return "Cancel"
    case .filming: return "Stop"
    case .finishing: return "Saving"
    }
  }
  func click() {
    if m.phase == .off && m.cameraDenied { m.privacy("Camera") } else { m.action() }
  }
  func tool(_ symbol: String, _ name: String, _ on: Bool = false, action: @escaping () -> Void)
    -> some View
  {
    Button(action: action) {
      Image(systemName: symbol).font(.system(size: 18, weight: .medium)).frame(
        width: 42, height: 42
      )
      .background(on ? Color.white : Color(white: 0.14).opacity(0.94), in: Circle())
      .foregroundStyle(on ? .black : .white).contentShape(Circle())
    }.buttonStyle(.plain).accessibilityLabel(name).help(name)
  }
  @ViewBuilder var record: some View {
    let stop = m.phase == .filming || m.phase == .counting
    VStack(spacing: 9) {
      Button(action: click) {
        ZStack {
          Circle().fill(.black.opacity(0.42))
          Circle().strokeBorder(.white, lineWidth: 3)
          if m.phase == .finishing || m.editing {
            ProgressView().controlSize(.small)
          } else if stop {
            RoundedRectangle(cornerRadius: 6).fill(accent).frame(width: 29, height: 29)
          } else if m.phase == .ready && m.heard {
            Circle().fill(accent).padding(6)
          } else {
            Image(
              systemName: m.phase == .starting
                ? "xmark" : m.phase == .ready ? "mic.slash" : "video.fill"
            ).font(.system(size: 23)).foregroundStyle(.white)
          }
        }.frame(width: 70, height: 70).contentShape(Circle())
      }.disabled(m.editing || m.testing || m.phase == .finishing).buttonStyle(.plain)
        .accessibilityLabel(label).help(label + " (Space)")
      Text(m.editing ? "Captioning" : label).font(.system(size: 13, weight: .medium)).shadow(
        radius: 3)
    }
  }
  @ViewBuilder var meter: some View {
    HStack(spacing: 7) {
      Image(systemName: m.heard ? "mic.fill" : "mic.slash").font(.system(size: 12))
      HStack(spacing: 2) {
        ForEach(0..<13, id: \.self) { i in
          let color: Color = i < 10 ? .green : i < 12 ? .yellow : .red
          Capsule().fill(m.meter * 13.0 > Double(i) ? color : Color.white.opacity(0.27)).frame(
            width: 3, height: 12)
        }
      }
    }.padding(9).background(.black.opacity(0.62), in: Capsule()).help(
      m.mic.isEmpty ? "Microphone unavailable" : m.mic)
  }
  @ViewBuilder func field(_ size: CGSize) -> some View {
    let h = min(size.height, size.width * 16 / 9)
    let w = h * 9 / 16

    ZStack {
      if let p = m.player {
        Player(player: p).frame(width: w, height: h)
      } else if active {
        Live(display: m.monitor, size: size, zoom: m.zoom, mirror: m.mirror)
        if m.guides && m.zoom != .close { Guides().frame(width: w, height: h) }
        if m.phase == .starting { ProgressView().controlSize(.large) }
      } else {
        Rectangle().fill(Color(white: 0.065)).frame(width: w, height: h)
        VStack(spacing: 18) {
          if m.editing {
            ProgressView()
            #if CONNECTED
              if let stop = m.cancelConnection {
                Button("Cancel") {
                  m.connectionCancelled = true
                  stop()
                }
              }
            #endif
          } else {
            Image(systemName: "video").font(.system(size: 38, weight: .light)).foregroundStyle(
              .secondary)
            Button(m.cameraDenied ? "Allow camera access" : "Start camera", action: click)
              .controlSize(.large).buttonStyle(.borderedProminent)
            #if CONNECTED
              Button("Set up ChatGPT captions…") { m.setupAccount() }.buttonStyle(.link)
            #endif
          }
          if m.status.isEmpty && m.issue.isEmpty {
            Text("9:16   ·   1080 × 1920").font(.callout).foregroundStyle(.secondary)
          }
          if !m.status.isEmpty {
            Text(m.status).multilineTextAlignment(.center).font(.callout).textSelection(.enabled)
              .frame(maxWidth: w - 40)
          }
        }
      }
      if m.countdown > 0 {
        Text("\(m.countdown)").font(.system(size: 110, weight: .semibold)).shadow(radius: 12)
      }
    }.frame(width: size.width, height: size.height).clipped().contentShape(Rectangle())
      .onTapGesture(count: 2) { if active { m.zoom = m.zoom == .close ? .fit : .close } }
  }
  var body: some View {
    GeometryReader { g in
      let size = g.size
      let offset = max(55, min(98, (size.width - size.height * 9 / 16) / 2 - 58))
      ZStack {
        Color(white: 0.029)
        field(size)
        if active && showCue && !m.cue.isEmpty {
          Text(m.cue).font(.system(size: 20, weight: .medium)).multilineTextAlignment(.center)
            .padding(12).frame(maxWidth: min(size.width - 245, 490)).background(
              .black.opacity(0.7), in: RoundedRectangle(cornerRadius: 10)
            )
            .position(x: size.width / 2, y: 70)
        }
        VStack(spacing: 14) {
          tool("slider.horizontal.3", "Camera settings", settings) { settings.toggle() }
            .disabled(m.busy).popover(isPresented: $settings, arrowEdge: .trailing) {
              SettingsBox(m: m, show: $settings)
            }
          tool("grid", "Framing guides", m.guides) {
            m.zoom = .fit
            m.guides.toggle()
          }.disabled(!active)
          tool(
            "arrow.left.and.right.righttriangle.left.righttriangle.right", "Mirror preview",
            m.mirror && active
          ) { m.mirror.toggle() }.disabled(!active)
          tool("text.alignleft", "Opening line", showCue) { note.toggle() }.popover(
            isPresented: $note, arrowEdge: .trailing
          ) {
            VStack(alignment: .leading, spacing: 12) {
              Text("Opening line").font(.headline)
              TextField("Enter a cue", text: $m.cue, axis: .vertical).lineLimit(3...6)
                .textFieldStyle(.roundedBorder)
              Toggle("Show in preview", isOn: $showCue)
              Text("The cue stays out of your recording.").foregroundStyle(.secondary).font(
                .caption)
            }.padding(18).frame(width: 300)
          }
          Spacer()
          if active { meter }
          tool("folder", "Takes folder") { NSWorkspace.shared.open(takes) }
          tool("square.and.arrow.down", "Open a video") { m.choose() }.disabled(m.busy)
        }.padding(.vertical, 25).frame(width: 105, height: size.height).position(
          x: offset, y: size.height / 2)
        VStack(spacing: 12) {
          tool(
            full ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
            full ? "Exit full screen" : "Enter full screen"
          ) { m.fullScreen() }
          if active {
            tool("video.slash", "Turn off camera") { m.off() }.disabled(m.busy)
            VStack(spacing: 3) {
              ForEach(Zoom.allCases, id: \.rawValue) { v in
                Button(v.rawValue) { m.zoom = v }.buttonStyle(.plain)
                  .font(.system(size: 13, weight: .medium)).frame(width: 66, height: 29)
                  .accessibilityValue(m.zoom == v ? "Selected" : "").foregroundStyle(
                    m.zoom == v ? .black : .white
                  )
                  .background(m.zoom == v ? Color.white : Color.clear, in: Capsule())
              }
            }.padding(3).background(
              Color(white: 0.135).opacity(0.92), in: RoundedRectangle(cornerRadius: 18))
          }
          Spacer()
          if let last = m.last {
            if m.phase != .review {
              tool("play.fill", "Review last take") { m.review(last) }.disabled(m.busy)
            }
            Button(action: { m.caption() }) {
              VStack(spacing: 5) {
                Image(systemName: "captions.bubble").font(.title2)
                Text("Caption").font(.caption)
              }
              .padding(8).background(.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
            }.buttonStyle(.plain).disabled(m.busy || m.phase == .starting)
          }
        }.padding(.vertical, 25).frame(width: 115, height: size.height).position(
          x: size.width - offset, y: size.height / 2)
        VStack(spacing: 16) {
          Text(m.timerText).font(.system(size: 20, weight: .medium)).monospacedDigit()
            .padding(.horizontal, 8).padding(.vertical, 4).background(
              m.phase == .filming ? accent : Color.black.opacity(0.38),
              in: RoundedRectangle(cornerRadius: 6))
          record
        }.position(x: size.width - offset, y: size.height * 0.565)
        if active && m.zoom == .close {
          Text("Preview zoom only  ·  Saves 9:16").font(.callout).padding(9).background(
            .black.opacity(0.68), in: Capsule()
          ).position(x: size.width / 2, y: size.height - 30)
        }
        if m.phase == .ready && m.zoom == .wide && m.status.isEmpty && m.issue.isEmpty && m.heard
          && !showCue
        {
          Text("9:16").font(.system(size: 12, weight: .semibold)).padding(.horizontal, 9).padding(
            .vertical, 4
          )
          .background(.black.opacity(0.58), in: Capsule()).position(
            x: size.width / 2 - size.height * 9 / 32 + 31, y: 25
          ).allowsHitTesting(false)
        }
        if !m.issue.isEmpty || (active && !m.status.isEmpty) || (m.phase == .ready && !m.heard) {
          Text(
            !m.issue.isEmpty
              ? m.issue
              : (!m.status.isEmpty ? m.status : "Waiting for microphone · Check Camera settings")
          )
          .font(.callout).multilineTextAlignment(.center).padding(10).background(
            .black.opacity(0.8), in: RoundedRectangle(cornerRadius: 10)
          )
          .frame(width: size.width - 255).position(x: size.width / 2, y: size.height - 77)
        }
      }.frame(width: size.width, height: size.height).clipped()
    }.ignoresSafeArea().preferredColorScheme(.dark)
      .onReceive(NotificationCenter.default.publisher(for: NSWindow.didEnterFullScreenNotification))
    { _ in full = true }
      .onReceive(NotificationCenter.default.publisher(for: NSWindow.didExitFullScreenNotification))
    { _ in full = false }
  }
}
