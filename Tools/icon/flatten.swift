// Re-encodes a PNG without an alpha channel, which the App Store requires for icons.
import AppKit
let a = CommandLine.arguments
guard a.count == 4, let image = NSImage(contentsOfFile: a[1]),
      let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
      let size = Int(a[3]) else { fatalError("usage: flatten in.png out.png size") }
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
ctx.interpolationQuality = .high
ctx.draw(cg, in: CGRect(x: 0, y: 0, width: size, height: size))
let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[2]))
