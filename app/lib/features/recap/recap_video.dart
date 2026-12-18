// Ported from: src/lib/recap/export.ts (recordRecapVideo), as a native encoder instead of MediaRecorder.
//
// [NativeRecapVideoEncoder]: renders every frame with renderRecapFrame (the player's function) at 30 fps on a
// PictureRecorder, reads it back as RGBA and hands it to the platform H.264 encoder over the
// "anacan/recap_video" channel. The native side muxes the recap music (linear fade from `fadeStart` to
// `duration`, cut at `duration`) as AAC into an MP4 file.
//
// Channel protocol (Android: RecapVideoPlugin.kt, iOS: RecapVideoChannel.swift; every call runs on a background
// queue natively and replies when the work is done, so awaiting each call is the back pressure):
//   begin  {width, height, fps, audioPath?, fadeStart, duration} -> null
//   frame  {index, rgba (Uint8List, width * height * 4, straight RGBA)} -> null (encoded when it replies)
//   finish -> String (path of the MP4 in the app's cache / temp folder; Dart reads and deletes it)
//   cancel -> null (drops the session and its file; safe without one)
// Native errors arrive as PlatformException (code RECORDER or EMPTY) and become [RecapExportError].
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:path_provider/path_provider.dart';

import 'recap_canvas.dart';
import 'recap_export.dart';
import 'recap_render.dart';

/// One frame at time [t] (seconds) as straight RGBA, [width] × [height].
typedef RecapFrameRenderer = Future<Uint8List> Function(Map<String, Object?> model, RecapAssets assets, double t, int width, int height);

/// renderRecapFrame scaled from 1080×1920 to [width] × [height], read back as RGBA.
Future<Uint8List> renderRecapFrameRgba(Map<String, Object?> model, RecapAssets assets, double t, int width, int height) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder, ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()));
  canvas.scale(width / recapW, height / recapH);
  renderRecapFrame(UiRecapCtx(canvas), t, model, assets);
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  picture.dispose();
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    if (data == null) throw const RecapExportError('RECORDER');
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  } finally {
    image.dispose();
  }
}

class NativeRecapVideoEncoder implements RecapVideoEncoder {
  NativeRecapVideoEncoder({
    MethodChannel? channel,
    bool? supported,
    RecapFrameRenderer? renderFrame,
    Future<Directory> Function()? tempDir,
    Future<ByteData> Function(String asset)? loadAsset,
    this.width = 720,
    this.height = 1280,
    this.fps = 30,
  })  : _channel = channel ?? const MethodChannel(channelName),
        _supportedOverride = supported,
        _renderFrame = renderFrame ?? renderRecapFrameRgba,
        _tempDir = tempDir ?? getTemporaryDirectory,
        _loadAsset = loadAsset ?? rootBundle.load;

  static const String channelName = 'anacan/recap_video';

  /// Output size: 720×1280 (the 1080×1920 design scaled down; about half the pixels to render and encode).
  final int width;
  final int height;
  final int fps;

  final MethodChannel _channel;
  final bool? _supportedOverride;
  final RecapFrameRenderer _renderFrame;
  final Future<Directory> Function() _tempDir;
  final Future<ByteData> Function(String asset) _loadAsset;

  @override
  bool get supported => _supportedOverride ?? (!kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS));

  @override
  Future<RecapVideo> record(Map<String, Object?> model, RecapAssets assets,
      {required String musicAsset, required RecapAbort signal, required void Function(double progress) onProgress}) async {
    final duration = (model['duration'] as num? ?? 0).toDouble();
    final fadeStart = (model['fadeStart'] as num? ?? duration).toDouble();
    final frames = (duration * fps).round();
    if (frames <= 0) throw const RecapExportError('EMPTY');
    if (signal.aborted) throw const RecapExportError('ABORTED');

    // Backgrounding stops the GPU readback on iOS and the encoder may lose its session: report INTERRUPTED.
    var interrupted = false;
    AppLifecycleListener? lifecycle;
    try {
      lifecycle = AppLifecycleListener(onHide: () => interrupted = true);
    } catch (_) {/* no binding */}

    void checkStop() {
      if (signal.aborted) throw const RecapExportError('ABORTED');
      if (interrupted) throw const RecapExportError('INTERRUPTED');
    }

    File? music;
    String? output;
    var open = false;
    try {
      music = await _writeMusic(musicAsset);
      checkStop();
      await _channel.invokeMethod<void>('begin', {
        'width': width,
        'height': height,
        'fps': fps,
        'audioPath': music?.path,
        'fadeStart': fadeStart,
        'duration': duration,
      });
      open = true;
      onProgress(0);
      // One frame in flight: the next frame renders while the native side encodes the previous one.
      Future<Object?>? pending;
      for (var i = 0; i < frames; i++) {
        checkStop();
        final rgba = await _renderFrame(model, assets, i / fps, width, height);
        if (pending != null) {
          final error = await pending;
          if (error != null) throw error;
          onProgress(0.97 * i / frames);
        }
        checkStop();
        pending = _channel.invokeMethod<void>('frame', {'index': i, 'rgba': rgba}).then<Object?>((_) => null, onError: (Object e) => e);
      }
      if (pending != null) {
        final error = await pending;
        if (error != null) throw error;
      }
      checkStop();
      onProgress(0.97);
      output = await _channel.invokeMethod<String>('finish');
      open = false;
      if (output == null || output.isEmpty) throw const RecapExportError('EMPTY');
      final bytes = await File(output).readAsBytes();
      if (bytes.isEmpty) throw const RecapExportError('EMPTY');
      onProgress(1);
      return RecapVideo(bytes, 'video/mp4');
    } on RecapExportError {
      rethrow;
    } on PlatformException catch (e) {
      throw RecapExportError(interrupted ? 'INTERRUPTED' : (e.code == 'EMPTY' ? 'EMPTY' : 'RECORDER'), e);
    } catch (e) {
      throw RecapExportError(interrupted ? 'INTERRUPTED' : 'RECORDER', e);
    } finally {
      lifecycle?.dispose();
      if (open) {
        try {
          await _channel.invokeMethod<void>('cancel');
        } catch (_) {/* nothing left to drop */}
      }
      await _delete(music?.path);
      await _delete(output);
    }
  }

  /// The bundled music as a file the native decoder can open; null (video without sound) when that fails.
  Future<File?> _writeMusic(String asset) async {
    try {
      final data = await _loadAsset(asset);
      final dir = await _tempDir();
      final file = File('${dir.path}/anacan-recap-music.mp3');
      await file.writeAsBytes(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), flush: true);
      return file;
    } catch (_) {
      return null;
    }
  }

  static Future<void> _delete(String? path) async {
    if (path == null || path.isEmpty) return;
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }
}
