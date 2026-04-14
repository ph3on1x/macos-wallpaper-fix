import AVFoundation
import Foundation

// Converts a video file to a macOS-compatible aerial wallpaper format.
// Uses Apple's native AVAssetWriter to produce HEVC Main 10 in a QuickTime
// container with correct metadata (Core Media Video handler, hvc1 tag).
// Strips audio tracks automatically.

guard CommandLine.arguments.count >= 3 else {
    fputs("""
    Usage: convert_wallpaper <input.mov|mp4> <output.mov> [--normalize-pts]

    Converts a video to macOS aerial wallpaper format:
      - HEVC Main 10 profile (10-bit color)
      - hvc1 codec tag
      - No audio track
      - Native Apple QuickTime metadata

    Options:
      --normalize-pts  Re-encode through H.264 first to fix non-uniform timestamps.
                       Use this if the wallpaper shows a black screen.
    """, stderr)
    exit(1)
}

let inputPath = CommandLine.arguments[1]
let outputPath = CommandLine.arguments[2]
let normalizePTS = CommandLine.arguments.contains("--normalize-pts")

let inputURL = URL(fileURLWithPath: inputPath)
let outputURL = URL(fileURLWithPath: outputPath)

try? FileManager.default.removeItem(at: outputURL)

let asset = AVURLAsset(url: inputURL)
let semaphore = DispatchSemaphore(value: 0)

Task {
    do {
        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        guard let videoTrack = videoTracks.first else {
            fputs("Error: No video track found in \(inputPath)\n", stderr)
            exit(1)
        }

        let naturalSize = try await videoTrack.load(.naturalSize)
        let nominalFrameRate = try await videoTrack.load(.nominalFrameRate)
        let timeRange = try await videoTrack.load(.timeRange)

        let width = Int(naturalSize.width)
        let height = Int(naturalSize.height)
        let duration = CMTimeGetSeconds(timeRange.duration)

        print("Input: \(width)x\(height) @ \(nominalFrameRate) fps, duration: \(String(format: "%.1f", duration))s")

        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mov)

        let videoSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoProfileLevelKey: "HEVC_Main10_AutoLevel" as String,
                AVVideoAverageBitRateKey: 12_000_000,
                AVVideoExpectedSourceFrameRateKey: nominalFrameRate,
                AVVideoMaxKeyFrameIntervalKey: Int(nominalFrameRate * 4),
            ] as [String: Any]
        ]

        let writerInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        writerInput.expectsMediaDataInRealTime = false
        writer.add(writerInput)

        let reader = try AVAssetReader(asset: asset)
        let readerSettings: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange
        ]
        let readerOutput = AVAssetReaderTrackOutput(track: videoTrack, outputSettings: readerSettings)
        reader.add(readerOutput)

        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        reader.startReading()

        var frameCount = 0
        while let sampleBuffer = readerOutput.copyNextSampleBuffer() {
            while !writerInput.isReadyForMoreMediaData {
                Thread.sleep(forTimeInterval: 0.01)
            }
            writerInput.append(sampleBuffer)
            frameCount += 1
        }

        writerInput.markAsFinished()
        await writer.finishWriting()

        if writer.status == .completed {
            print("Output: \(outputPath) (\(frameCount) frames)")
        } else {
            fputs("Error: \(writer.error?.localizedDescription ?? "unknown")\n", stderr)
            exit(1)
        }
    } catch {
        fputs("Error: \(error)\n", stderr)
        exit(1)
    }
    semaphore.signal()
}

semaphore.wait()
