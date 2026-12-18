import AVFoundation
import CoreMedia
import CoreVideo
import Flutter

/// Anacan Recap MP4 export: H.264 video from RGBA frames rendered in Dart (recap_video.dart NativeRecapVideoEncoder)
/// plus the recap music as AAC, written with AVAssetWriter into an MP4 in the temporary folder.
///
/// Channel "anacan/recap_video":
///   begin {width, height, fps, audioPath?, fadeStart, duration} -> nil
///   frame {index, rgba} -> nil (replies once the frame is appended: Dart's back pressure)
///   finish -> String (the MP4 path; Dart reads and deletes it)
///   cancel -> nil
/// Errors: code "RECORDER" (or "EMPTY" when finish has no frames).
///
/// Every call runs on one serial background queue (the writer is only touched there); replies go to the main queue.
///
/// Audio: an AVAssetReaderAudioMixOutput reads the music as 16-bit LPCM with a volume ramp 1 -> 0 from fadeStart to
/// duration (reader time range cut at duration); its buffers go to an AAC writer input, interleaved with the video
/// (audio is appended up to each frame's time). If the audio cannot be set up the MP4 has no sound.
final class RecapVideoChannel {
  static let channelName = "anacan/recap_video"

  private let channel: FlutterMethodChannel
  private let queue = DispatchQueue(label: "az.anacan.recap_video")
  /// Only touched on [queue].
  private var session: RecapVideoSession?

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: RecapVideoChannel.channelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { result(FlutterError(code: "RECORDER", message: "unavailable", details: nil)); return }
      self.handle(call, result: result)
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "begin", "frame", "finish", "cancel":
      break
    default:
      result(FlutterMethodNotImplemented)
      return
    }
    let method = call.method
    let args = call.arguments as? [String: Any] ?? [:]
    queue.async { [weak self] in
      var reply: Any? = nil
      do {
        reply = try self?.run(method, args)
      } catch let error as RecapVideoError {
        reply = FlutterError(code: error.code, message: error.message, details: nil)
      } catch {
        reply = FlutterError(code: "RECORDER", message: error.localizedDescription, details: nil)
      }
      let response = reply
      DispatchQueue.main.async { result(response) }
    }
  }

  /// On [queue].
  private func run(_ method: String, _ args: [String: Any]) throws -> Any? {
    switch method {
    case "begin":
      session?.cancel()
      session = nil
      let duration = (args["duration"] as? NSNumber)?.doubleValue ?? 0
      session = try RecapVideoSession(
        width: (args["width"] as? NSNumber)?.intValue ?? 720,
        height: (args["height"] as? NSNumber)?.intValue ?? 1280,
        fps: (args["fps"] as? NSNumber)?.int32Value ?? 30,
        audioPath: args["audioPath"] as? String,
        fadeStart: (args["fadeStart"] as? NSNumber)?.doubleValue ?? duration,
        duration: duration)
      return nil
    case "frame":
      guard let current = session else { throw RecapVideoError("no recording") }
      guard let rgba = args["rgba"] as? FlutterStandardTypedData else { throw RecapVideoError("rgba") }
      do {
        try current.appendFrame(rgba.data)
      } catch {
        current.cancel()
        session = nil
        throw error
      }
      return nil
    case "finish":
      guard let current = session else { throw RecapVideoError("no recording") }
      session = nil
      do {
        return try current.finish()
      } catch {
        current.cancel()
        throw error
      }
    default:
      session?.cancel()
      session = nil
      return nil
    }
  }
}

private struct RecapVideoError: Error {
  let code: String
  let message: String
  init(_ message: String, code: String = "RECORDER") {
    self.code = code
    self.message = message
  }
}

private final class RecapVideoSession {
  private let width: Int
  private let height: Int
  private let fps: Int32
  private let url: URL
  private let writer: AVAssetWriter
  private let videoInput: AVAssetWriterInput
  private let adaptor: AVAssetWriterInputPixelBufferAdaptor
  private var audioInput: AVAssetWriterInput?
  private var audioReader: AVAssetReader?
  private var audioOutput: AVAssetReaderOutput?
  private var pendingAudio: CMSampleBuffer?
  private var audioDone = true
  private var frameCount: Int64 = 0
  private var closed = false

  init(width: Int, height: Int, fps: Int32, audioPath: String?, fadeStart: Double, duration: Double) throws {
    guard width > 0, height > 0, fps > 0 else { throw RecapVideoError("size \(width)x\(height) fps \(fps)") }
    let outputURL = FileManager.default.temporaryDirectory.appendingPathComponent("anacan-recap-\(UUID().uuidString).mp4")
    try? FileManager.default.removeItem(at: outputURL)
    let assetWriter = try AVAssetWriter(outputURL: outputURL, fileType: .mp4)
    assetWriter.shouldOptimizeForNetworkUse = true

    let videoSettings: [String: Any] = [
      AVVideoCodecKey: AVVideoCodecType.h264,
      AVVideoWidthKey: width,
      AVVideoHeightKey: height,
      AVVideoCompressionPropertiesKey: [
        AVVideoAverageBitRateKey: 5_000_000,
        AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
        AVVideoMaxKeyFrameIntervalKey: Int(fps),
        AVVideoExpectedSourceFrameRateKey: Int(fps),
      ] as [String: Any],
      AVVideoColorPropertiesKey: [
        AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
        AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
        AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
      ] as [String: Any],
    ]
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
    input.expectsMediaDataInRealTime = false
    let pixelAdaptor = AVAssetWriterInputPixelBufferAdaptor(
      assetWriterInput: input,
      sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
        kCVPixelBufferWidthKey as String: width,
        kCVPixelBufferHeightKey as String: height,
      ])
    guard assetWriter.canAdd(input) else { throw RecapVideoError("cannot add the video input") }
    assetWriter.add(input)

    self.width = width
    self.height = height
    self.fps = fps
    url = outputURL
    writer = assetWriter
    videoInput = input
    adaptor = pixelAdaptor

    if let audioPath, duration > 0 {
      setUpAudio(path: audioPath, fadeStart: fadeStart, duration: duration)
    }

    guard writer.startWriting() else {
      audioReader?.cancelReading()
      throw RecapVideoError(writer.error?.localizedDescription ?? "startWriting failed")
    }
    writer.startSession(atSourceTime: .zero)
    if let reader = audioReader {
      if reader.startReading() {
        audioDone = false
      } else {
        audioInput?.markAsFinished()
      }
    }
  }

  /// Music reader + AAC input; on any failure the video is written without sound.
  private func setUpAudio(path: String, fadeStart: Double, duration: Double) {
    let asset = AVURLAsset(url: URL(fileURLWithPath: path))
    guard let track = asset.tracks(withMediaType: .audio).first else { return }
    guard let reader = try? AVAssetReader(asset: asset) else { return }
    let end = CMTime(seconds: duration, preferredTimescale: 44_100)
    reader.timeRange = CMTimeRange(start: .zero, duration: end)
    let pcmSettings: [String: Any] = [
      AVFormatIDKey: kAudioFormatLinearPCM,
      AVSampleRateKey: 44_100,
      AVNumberOfChannelsKey: 2,
      AVLinearPCMBitDepthKey: 16,
      AVLinearPCMIsFloatKey: false,
      AVLinearPCMIsBigEndianKey: false,
      AVLinearPCMIsNonInterleaved: false,
    ]
    let output = AVAssetReaderAudioMixOutput(audioTracks: [track], audioSettings: pcmSettings)
    let parameters = AVMutableAudioMixInputParameters(track: track)
    let fadeFrom = CMTime(seconds: max(0, min(fadeStart, duration)), preferredTimescale: 44_100)
    parameters.setVolume(1, at: .zero)
    if CMTimeCompare(fadeFrom, end) < 0 {
      parameters.setVolumeRamp(fromStartVolume: 1, toEndVolume: 0, timeRange: CMTimeRange(start: fadeFrom, end: end))
    }
    let mix = AVMutableAudioMix()
    mix.inputParameters = [parameters]
    output.audioMix = mix
    output.alwaysCopiesSampleData = false
    guard reader.canAdd(output) else { return }
    reader.add(output)

    let aacSettings: [String: Any] = [
      AVFormatIDKey: kAudioFormatMPEG4AAC,
      AVSampleRateKey: 44_100,
      AVNumberOfChannelsKey: 2,
      AVEncoderBitRateKey: 128_000,
    ]
    let input = AVAssetWriterInput(mediaType: .audio, outputSettings: aacSettings)
    input.expectsMediaDataInRealTime = false
    guard writer.canAdd(input) else { return }
    writer.add(input)
    audioInput = input
    audioReader = reader
    audioOutput = output
  }

  func appendFrame(_ data: Data) throws {
    guard !closed else { throw RecapVideoError("closed") }
    guard data.count >= width * height * 4 else { throw RecapVideoError("frame is \(data.count) bytes") }
    let time = CMTime(value: CMTimeValue(frameCount), timescale: fps)
    pumpAudio(until: CMTimeAdd(time, CMTime(value: 1, timescale: 2)))
    var waits = 0
    while !videoInput.isReadyForMoreMediaData {
      if writer.status == .failed || writer.status == .cancelled {
        throw RecapVideoError(writer.error?.localizedDescription ?? "writer failed")
      }
      // The writer may be waiting for audio to catch up (interleaving).
      pumpAudio(until: nil)
      usleep(2_000)
      waits += 1
      if waits > 5_000 { throw RecapVideoError("video input timeout") } // about 10 s
    }
    guard let pool = adaptor.pixelBufferPool else {
      throw RecapVideoError(writer.error?.localizedDescription ?? "no pixel buffer pool")
    }
    var buffer: CVPixelBuffer?
    let status = CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &buffer)
    guard status == kCVReturnSuccess, let pixelBuffer = buffer else { throw RecapVideoError("pixel buffer \(status)") }
    CVPixelBufferLockBaseAddress(pixelBuffer, [])
    if let base = CVPixelBufferGetBaseAddress(pixelBuffer) {
      let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
      let dst = base.assumingMemoryBound(to: UInt8.self)
      let width = self.width
      let height = self.height
      data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
        guard let src = raw.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return }
        // RGBA -> BGRA.
        for y in 0..<height {
          let s = src + y * width * 4
          let d = dst + y * bytesPerRow
          var x = 0
          while x < width * 4 {
            d[x] = s[x + 2]
            d[x + 1] = s[x + 1]
            d[x + 2] = s[x]
            d[x + 3] = s[x + 3]
            x += 4
          }
        }
      }
    }
    CVPixelBufferUnlockBaseAddress(pixelBuffer, [])
    guard adaptor.append(pixelBuffer, withPresentationTime: time) else {
      throw RecapVideoError(writer.error?.localizedDescription ?? "append failed")
    }
    frameCount += 1
  }

  /// Returns the MP4 path.
  func finish() throws -> String {
    guard !closed else { throw RecapVideoError("closed") }
    guard frameCount > 0 else { throw RecapVideoError("no frames", code: "EMPTY") }
    videoInput.markAsFinished()
    var waits = 0
    while !audioDone {
      pumpAudio(until: nil)
      if audioDone { break }
      if writer.status == .failed { break }
      usleep(2_000)
      waits += 1
      if waits > 5_000 { finishAudio() } // about 10 s: drop the rest of the music
    }
    let end = CMTime(value: CMTimeValue(frameCount), timescale: fps)
    writer.endSession(atSourceTime: end)
    let done = DispatchSemaphore(value: 0)
    writer.finishWriting { done.signal() }
    if done.wait(timeout: .now() + 60) == .timedOut {
      throw RecapVideoError("finishWriting timeout")
    }
    closed = true
    guard writer.status == .completed else {
      throw RecapVideoError(writer.error?.localizedDescription ?? "writer status \(writer.status.rawValue)")
    }
    return url.path
  }

  func cancel() {
    if !closed {
      closed = true
      audioReader?.cancelReading()
      if writer.status == .writing {
        writer.cancelWriting()
      }
    }
    try? FileManager.default.removeItem(at: url)
  }

  /// Appends music buffers up to [limit] (all that the input takes when nil).
  private func pumpAudio(until limit: CMTime?) {
    guard !audioDone, let input = audioInput, let output = audioOutput else { return }
    while true {
      if pendingAudio == nil {
        guard let next = output.copyNextSampleBuffer() else {
          finishAudio()
          return
        }
        pendingAudio = next
      }
      guard let sample = pendingAudio else { return }
      if let limit, CMTimeCompare(CMSampleBufferGetPresentationTimeStamp(sample), limit) > 0 { return }
      guard input.isReadyForMoreMediaData else { return }
      if !input.append(sample) {
        finishAudio()
        return
      }
      pendingAudio = nil
    }
  }

  private func finishAudio() {
    guard !audioDone else { return }
    audioDone = true
    pendingAudio = nil
    if audioReader?.status == .reading {
      audioReader?.cancelReading()
    }
    if writer.status == .writing {
      audioInput?.markAsFinished()
    }
  }
}
