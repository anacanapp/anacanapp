// Ported from: (design test, Sakit) tooling for the age-based baby illustrations of the mommy hero card
//
// Copies the approved baby illustrations (transparent 1024 px PNGs from the local concepts drop
// `anacan_medpoint_concepts/babies/cut/`, outside the repo) into `app/assets/design_sakit/`: transparent margins
// trimmed, longest side 512 px, PNG level 9. Run from `app/`:
// `dart run tool/design/resize_sakit_babies.dart [<source dir>]`.
import 'dart:io';

import 'package:image/image.dart' as img;

const _babies = [
  'baby_D_00_03',
  'baby_D_03_06',
  'baby_D_06_09',
  'baby_D_09_12',
  'baby_D_12_18',
  'baby_D_18_24',
  'baby_D_24_36',
];

const _maxSide = 512;

void main(List<String> args) {
  final src = Directory(args.isNotEmpty ? args.first : '../../anacan_medpoint_concepts/babies/cut');
  final out = Directory('assets/design_sakit')..createSync(recursive: true);
  var total = 0;
  for (final name in _babies) {
    final image = img.decodePng(File('${src.path}/$name.png').readAsBytesSync())!;
    final trimmed = img.trim(image, mode: img.TrimMode.transparent);
    final scale = _maxSide / (trimmed.width > trimmed.height ? trimmed.width : trimmed.height);
    final small = scale >= 1
        ? trimmed
        : img.copyResize(trimmed,
            width: (trimmed.width * scale).round(), height: (trimmed.height * scale).round(), interpolation: img.Interpolation.average);
    _clean(small);
    final bytes = img.encodePng(small, level: 9, filter: img.PngFilter.paeth);
    File('${out.path}/$name.png').writeAsBytesSync(bytes);
    total += bytes.length;
    stdout.writeln('$name.png ${small.width}x${small.height} ${bytes.length} B');
  }
  stdout.writeln('total $total B');
}

/// Zeroes the colour of fully transparent pixels and drops the lowest [_dropBits] bits of each channel so the PNG
/// deflates well (invisible on these soft 3D renders).
void _clean(img.Image image) {
  const mask = 0xFF & ~((1 << _dropBits) - 1);
  for (final px in image) {
    if (px.a == 0) {
      px.setRgba(0, 0, 0, 0);
    } else {
      px.setRgba(px.r.toInt() & mask, px.g.toInt() & mask, px.b.toInt() & mask, px.a);
    }
  }
}

const _dropBits = 2;
