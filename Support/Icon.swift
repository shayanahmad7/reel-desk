import AppKit

let img = NSImage(size: .init(width: 1024, height: 1024))
img.lockFocus()
NSColor(calibratedRed: 0.12, green: 0.13, blue: 0.14, alpha: 1).setFill()
NSBezierPath(roundedRect: NSMakeRect(55, 55, 914, 914), xRadius: 203, yRadius: 203).fill()
NSColor(calibratedRed: 1, green: 0.95, blue: 0.86, alpha: 1).setStroke()
let f = NSBezierPath(roundedRect: NSMakeRect(318, 188, 388, 648), xRadius: 68, yRadius: 68)
f.lineWidth = 44
f.stroke()
NSColor(calibratedRed: 1, green: 0.42, blue: 0.31, alpha: 1).setFill()
NSBezierPath(ovalIn: NSMakeRect(407, 470, 210, 210)).fill()
NSColor(calibratedRed: 1, green: 0.95, blue: 0.86, alpha: 1).setFill()
NSBezierPath(roundedRect: NSMakeRect(391, 334, 242, 32), xRadius: 16, yRadius: 16).fill()
img.unlockFocus()
try NSBitmapImageRep(data: img.tiffRepresentation!)!.representation(using: .png, properties: [:])!
  .write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
