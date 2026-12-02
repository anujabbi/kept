// Contact sheet from a clip: swift sheet.swift in.mp4 out.png [frames=8] [frameWidth=180]
import AVFoundation
import AppKit
let a = CommandLine.arguments
let asset = AVURLAsset(url: URL(fileURLWithPath: a[1]))
let n = a.count > 3 ? Int(a[3])! : 8
let w = CGFloat(a.count > 4 ? Int(a[4])! : 180)
let gen = AVAssetImageGenerator(asset: asset)
gen.requestedTimeToleranceBefore = .zero; gen.requestedTimeToleranceAfter = .zero
gen.appliesPreferredTrackTransform = true
let dur = CMTimeGetSeconds(asset.duration)
var imgs: [CGImage] = []
for i in 0..<n {
  let t = CMTime(seconds: dur * (Double(i) + 0.5) / Double(n), preferredTimescale: 600)
  if let im = try? gen.copyCGImage(at: t, actualTime: nil) { imgs.append(im) }
}
guard let f = imgs.first else { fatalError("no frames") }
let h = w * CGFloat(f.height) / CGFloat(f.width)
let ctx = CGContext(data: nil, width: Int(w) * imgs.count, height: Int(h), bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
for (i, im) in imgs.enumerated() { ctx.draw(im, in: CGRect(x: CGFloat(i) * w, y: 0, width: w, height: h)) }
let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[2]))
print(String(format: "%.1fs, %d frames", dur, imgs.count))
