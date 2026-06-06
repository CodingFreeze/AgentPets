#!/usr/bin/env swift
import AppKit
import Foundation

struct ClipJob {
    let sourceAnimal: String
    let sourceAction: String
    let outputAppearance: String
    let outputFile: String
    let frames: Int
}

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let sourceRoot = root.appendingPathComponent("Sources/AgentPets/Resources/Pets/downloads/CatnDog/png")
let outputRoot = root.appendingPathComponent("Sources/AgentPets/Resources/Pets")
let targetFrameSize = NSSize(width: 128, height: 128)

let jobs: [ClipJob] = [
    .init(sourceAnimal: "cat", sourceAction: "Idle", outputAppearance: "agent-cat", outputFile: "idle.png", frames: 10),
    .init(sourceAnimal: "cat", sourceAction: "Run", outputAppearance: "agent-cat", outputFile: "run.png", frames: 8),
    .init(sourceAnimal: "cat", sourceAction: "Walk", outputAppearance: "agent-cat", outputFile: "walk.png", frames: 10),
    .init(sourceAnimal: "cat", sourceAction: "Jump", outputAppearance: "agent-cat", outputFile: "jump.png", frames: 8),
    .init(sourceAnimal: "cat", sourceAction: "Slide", outputAppearance: "agent-cat", outputFile: "slide.png", frames: 10),
    .init(sourceAnimal: "cat", sourceAction: "Hurt", outputAppearance: "agent-cat", outputFile: "hurt.png", frames: 10),
    .init(sourceAnimal: "dog", sourceAction: "Idle", outputAppearance: "agent-dog", outputFile: "idle.png", frames: 10),
    .init(sourceAnimal: "dog", sourceAction: "Run", outputAppearance: "agent-dog", outputFile: "run.png", frames: 8),
    .init(sourceAnimal: "dog", sourceAction: "Walk", outputAppearance: "agent-dog", outputFile: "walk.png", frames: 10),
    .init(sourceAnimal: "dog", sourceAction: "Jump", outputAppearance: "agent-dog", outputFile: "jump.png", frames: 8),
    .init(sourceAnimal: "dog", sourceAction: "Slide", outputAppearance: "agent-dog", outputFile: "slide.png", frames: 10),
    .init(sourceAnimal: "dog", sourceAction: "Hurt", outputAppearance: "agent-dog", outputFile: "hurt.png", frames: 10)
]

func sourceURL(for job: ClipJob, index: Int) -> URL {
    sourceRoot
        .appendingPathComponent(job.sourceAnimal)
        .appendingPathComponent("\(job.sourceAction) (\(index)).png")
}

func draw(_ image: NSImage, in rect: NSRect) {
    let original = image.size
    let scale = min(rect.width / original.width, rect.height / original.height)
    let drawSize = NSSize(width: original.width * scale, height: original.height * scale)
    let drawRect = NSRect(
        x: rect.midX - drawSize.width / 2,
        y: rect.midY - drawSize.height / 2,
        width: drawSize.width,
        height: drawSize.height
    )
    image.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
}

func makeStrip(for job: ClipJob) throws {
    let outputDirectory = outputRoot.appendingPathComponent(job.outputAppearance)
    try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

    let pixelsWide = Int(targetFrameSize.width) * job.frames
    let pixelsHigh = Int(targetFrameSize.height)

    // Render into an explicit pixel-sized bitmap (1 point == 1 pixel) instead of
    // NSImage.lockFocus(), which inherits the current display's backing scale (2x on
    // Retina) and would make the output non-deterministic across machines.
    guard let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelsWide,
        pixelsHigh: pixelsHigh,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        throw NSError(domain: "BuildSpriteStrips", code: 2, userInfo: [
            NSLocalizedDescriptionKey: "Could not allocate bitmap for \(job.outputAppearance)/\(job.outputFile)"
        ])
    }
    bitmap.size = NSSize(width: pixelsWide, height: pixelsHigh)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSColor.clear.set()
    NSRect(x: 0, y: 0, width: pixelsWide, height: pixelsHigh).fill()

    for index in 1...job.frames {
        let url = sourceURL(for: job, index: index)
        guard let frame = NSImage(contentsOf: url) else {
            NSGraphicsContext.restoreGraphicsState()
            throw NSError(domain: "BuildSpriteStrips", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Missing source frame: \(url.path)"
            ])
        }
        let rect = NSRect(
            x: CGFloat(index - 1) * targetFrameSize.width,
            y: 0,
            width: targetFrameSize.width,
            height: targetFrameSize.height
        )
        draw(frame, in: rect)
    }

    NSGraphicsContext.restoreGraphicsState()

    guard let png = bitmap.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "BuildSpriteStrips", code: 3, userInfo: [
            NSLocalizedDescriptionKey: "Could not render strip for \(job.outputAppearance)/\(job.outputFile)"
        ])
    }

    try png.write(to: outputDirectory.appendingPathComponent(job.outputFile), options: .atomic)
    print("wrote \(job.outputAppearance)/\(job.outputFile) frames=\(job.frames)")
}

for job in jobs {
    try makeStrip(for: job)
}
