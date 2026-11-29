// Ported from: (tooling, no React counterpart) — "Sakit · Anacan" design test (branch design/sakit-ana)
//
// Copies the 3D art used by the Sakit mommy home from the local, git-ignored design drop (`design/sakit/`) into
// `app/assets/design_sakit/`: icons / mascots trimmed to 256×256 transparent PNG, the "Anaya Mesaj" illustration
// to 900 px wide. Run from `app/`: `dart run tool/design/resize_sakit_assets.dart`.
import 'dart:io';

import 'package:image/image.dart' as img;

const _art = [
  'm_orange_baby',
  'i_moon',
  'i_bottle',
  'i_heart',
  'i_bowl',
  'i_tooth',
  'i_calendar',
  'i_cake',
  'i_drop',
  'i_stethoscope',
  'i_doc',
  'i_pill',
  'i_bp',
  'm_green_book',
  'm_red_heart',
];

void main() {
  final src = Directory('../design/sakit');
  final out = Directory('assets/design_sakit')..createSync(recursive: true);
  var total = 0;
  for (final name in _art) {
    final image = img.decodePng(File('${src.path}/art_cut/$name.png').readAsBytesSync())!;
    final small = img.copyResize(image, width: 256, height: 256, interpolation: img.Interpolation.average);
    final bytes = img.encodePng(small, level: 9);
    File('${out.path}/$name.png').writeAsBytesSync(bytes);
    total += bytes.length;
    stdout.writeln('$name.png ${bytes.length} B');
  }
  final ill = img.decodePng(File('${src.path}/illustrations/c_mommy.png').readAsBytesSync())!;
  final wide = img.copyResize(ill, width: 900, interpolation: img.Interpolation.average);
  final jpg = img.encodeJpg(wide, quality: 84);
  File('${out.path}/c_mommy.jpg').writeAsBytesSync(jpg);
  total += jpg.length;
  final top = wide.getPixel(wide.width ~/ 2, 2);
  stdout.writeln('c_mommy.jpg ${wide.width}x${wide.height} ${jpg.length} B, top pixel ${top.r},${top.g},${top.b}');
  stdout.writeln('total $total B');
}
