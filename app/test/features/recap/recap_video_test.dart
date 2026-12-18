// Ported from: (no React counterpart: the native MP4 encoder replaces MediaRecorder)
//
// NativeRecapVideoEncoder against a mocked "anacan/recap_video" channel: call order, frame count and size, the music
// file handed to `begin`, abort / interruption, and how native errors map to RecapExportError.
import 'dart:io';

import 'package:anacan/features/recap/recap_export.dart';
import 'package:anacan/features/recap/recap_render.dart' show RecapAssets;
import 'package:anacan/features/recap/recap_video.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/recap_fixtures.dart';

const channel = MethodChannel(NativeRecapVideoEncoder.channelName);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late Directory temp;
  late List<MethodCall> calls;
  late List<double> progress;
  late List<double> rendered;
  String? musicSeen;
  bool musicExisted = false;

  /// A one-second recap: 4 fps keeps the frame count small.
  const model = <String, Object?>{'duration': 1.0, 'fadeStart': 0.5};

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('recap_video_test');
    calls = [];
    progress = [];
    rendered = [];
    musicSeen = null;
    musicExisted = false;
  });

  tearDown(() async {
    messenger.setMockMethodCallHandler(channel, null);
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  NativeRecapVideoEncoder encoder({bool musicFails = false, RecapAbort? abortAfterFrame, int abortAt = -1}) => NativeRecapVideoEncoder(
        supported: true,
        fps: 4,
        width: 8,
        height: 16,
        tempDir: () async => temp,
        loadAsset: (asset) async {
          if (musicFails) throw StateError('missing $asset');
          return ByteData.sublistView(Uint8List.fromList([1, 2, 3, 4]));
        },
        renderFrame: (model, assets, t, w, h) async {
          rendered.add(t);
          if (rendered.length - 1 == abortAt) abortAfterFrame?.abort();
          return Uint8List(w * h * 4);
        },
      );

  /// Native stub: records the calls, writes an MP4 stand-in on finish.
  void mockNative({Object? Function(MethodCall call)? override}) {
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      final custom = override?.call(call);
      if (custom != null) {
        if (custom is Exception) throw custom;
        return custom;
      }
      switch (call.method) {
        case 'begin':
          musicSeen = (call.arguments as Map)['audioPath'] as String?;
          musicExisted = musicSeen != null && File(musicSeen!).existsSync();
          return null;
        case 'finish':
          final file = File('${temp.path}/out.mp4')..writeAsBytesSync([0, 0, 0, 24, 102, 116, 121, 112]);
          return file.path;
        default:
          return null;
      }
    });
  }

  Future<RecapVideo> record(NativeRecapVideoEncoder e, [RecapAbort? signal]) =>
      e.record(model, const RecapAssets(), musicAsset: recapMusicAsset, signal: signal ?? RecapAbort(), onProgress: progress.add);

  test('begin, one frame call per 1/fps over the duration, finish; returns the MP4 and cleans up', () async {
    mockNative();
    final video = await record(encoder());
    expect(video.mimeType, 'video/mp4');
    expect(video.bytes, [0, 0, 0, 24, 102, 116, 121, 112]);

    expect(calls.map((c) => c.method), ['begin', 'frame', 'frame', 'frame', 'frame', 'finish']);
    final begin = calls.first.arguments as Map;
    expect(begin['width'], 8);
    expect(begin['height'], 16);
    expect(begin['fps'], 4);
    expect(begin['fadeStart'], 0.5);
    expect(begin['duration'], 1.0);
    expect(musicSeen, endsWith('anacan-recap-music.mp3'));
    expect(musicExisted, isTrue);

    final frames = calls.where((c) => c.method == 'frame').map((c) => c.arguments as Map).toList();
    expect(frames.map((f) => f['index']), [0, 1, 2, 3]);
    expect(frames.every((f) => (f['rgba'] as Uint8List).length == 8 * 16 * 4), isTrue);
    expect(rendered, [0, 0.25, 0.5, 0.75]);

    expect(progress.first, 0);
    expect(progress.last, 1);
    for (var i = 1; i < progress.length; i++) {
      expect(progress[i], greaterThanOrEqualTo(progress[i - 1]));
    }
    // The music copy and the native output are deleted.
    expect(File(musicSeen!).existsSync(), isFalse);
    expect(File('${temp.path}/out.mp4').existsSync(), isFalse);
  });

  test('without the music asset the video is still recorded (no audioPath)', () async {
    mockNative();
    await record(encoder(musicFails: true));
    expect(calls.first.method, 'begin');
    expect((calls.first.arguments as Map)['audioPath'], isNull);
    expect(calls.last.method, 'finish');
  });

  test('abort mid-way: cancel is sent and ABORTED is thrown, no finish', () async {
    mockNative();
    final signal = RecapAbort();
    await expectLater(record(encoder(abortAfterFrame: signal, abortAt: 1), signal), throwsA(isA<RecapExportError>().having((e) => e.code, 'code', 'ABORTED')));
    final methods = calls.map((c) => c.method).toList();
    expect(methods.first, 'begin');
    expect(methods.last, 'cancel');
    expect(methods, isNot(contains('finish')));
    expect(methods.where((m) => m == 'frame').length, lessThan(4));
  });

  test('aborted before start: nothing reaches the native side', () async {
    mockNative();
    final signal = RecapAbort()..abort();
    await expectLater(record(encoder(), signal), throwsA(isA<RecapExportError>().having((e) => e.code, 'code', 'ABORTED')));
    expect(calls, isEmpty);
  });

  test('a native frame error becomes RECORDER (with the cause) and the session is cancelled', () async {
    mockNative(override: (call) => call.method == 'frame' && (call.arguments as Map)['index'] == 2 ? PlatformException(code: 'RECORDER', message: 'codec died') : null);
    await expectLater(
        record(encoder()),
        throwsA(isA<RecapExportError>()
            .having((e) => e.code, 'code', 'RECORDER')
            .having((e) => e.cause, 'cause', isA<PlatformException>())));
    final methods = calls.map((c) => c.method).toList();
    expect(methods.last, 'cancel');
    expect(methods, isNot(contains('finish')));
  });

  test('begin failing maps to RECORDER without a cancel; native EMPTY on finish maps to EMPTY', () async {
    mockNative(override: (call) => call.method == 'begin' ? PlatformException(code: 'RECORDER', message: 'no encoder') : null);
    await expectLater(record(encoder()), throwsA(isA<RecapExportError>().having((e) => e.code, 'code', 'RECORDER')));
    expect(calls.map((c) => c.method), ['begin']);

    calls.clear();
    mockNative(override: (call) => call.method == 'finish' ? PlatformException(code: 'EMPTY') : null);
    await expectLater(record(encoder()), throwsA(isA<RecapExportError>().having((e) => e.code, 'code', 'EMPTY')));
  });

  test('a missing plugin (old native build) maps to RECORDER', () async {
    messenger.setMockMethodCallHandler(channel, null);
    await expectLater(record(encoder()), throwsA(isA<RecapExportError>().having((e) => e.code, 'code', 'RECORDER')));
  });

  test('an empty model is EMPTY; the provider-side support check follows the platform', () async {
    mockNative();
    await expectLater(
        encoder().record(const {'duration': 0}, const RecapAssets(), musicAsset: recapMusicAsset, signal: RecapAbort(), onProgress: (_) {}),
        throwsA(isA<RecapExportError>().having((e) => e.code, 'code', 'EMPTY')));
    expect(calls, isEmpty);
    expect(NativeRecapVideoEncoder(supported: false).supported, isFalse);
    // flutter_test runs as Android.
    expect(NativeRecapVideoEncoder().supported, isTrue);
  });

  testWidgets('renderRecapFrameRgba: the real renderer, scaled, read back as width * height * 4 opaque RGBA', (tester) async {
    final model = recapFixtureModel('mommy', 'az');
    final rgba = (await tester.runAsync(() => renderRecapFrameRgba(model, const RecapAssets(), 3, 36, 64)))!;
    expect(rgba.length, 36 * 64 * 4);
    // The background gradient covers the frame: every pixel is opaque.
    for (var i = 3; i < rgba.length; i += 4) {
      expect(rgba[i], 255);
    }
  });
}
