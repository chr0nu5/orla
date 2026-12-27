import AppKit
import SwiftUI

@main
struct Icon {
    @MainActor
    static func main() throws {
        let destination = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let image = Horizon(icon: true)
            .frame(width: 824, height: 824)
            .clipShape(RoundedRectangle(cornerRadius: 184, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 184, style: .continuous)
                .strokeBorder(.white.opacity(0.2), lineWidth: 6))
            .shadow(color: .black.opacity(0.26), radius: 14, y: 10)
            .frame(width: 1024, height: 1024)
        let renderer = ImageRenderer(content: image)
        for size in [16, 32, 128, 256, 512] {
            for multiplier in 1...2 {
                renderer.scale = CGFloat(size * multiplier) / 1024
                let bitmap = NSBitmapImageRep(cgImage: renderer.cgImage!)
                let suffix = multiplier == 1 ? "" : "@2x"
                let file = destination.appending(path: "icon_\(size)x\(size)\(suffix).png")
                try bitmap.representation(using: .png, properties: [:])!.write(to: file)
            }
        }
    }
}
