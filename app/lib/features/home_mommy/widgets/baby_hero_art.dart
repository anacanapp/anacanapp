// Hero illustration of the mommy home (artboard `Main`) by age stage and gender. The artboard draws one toddler girl
// (stage 9–17 months); the other stages and the boy variants are drawn in the same style (palette, face, sparkles).

/// Age stage of the hero illustration: 0–3 months swaddled newborn, 4–8 sitting baby, 9–17 standing toddler
/// (the artboard's drawing), 18+ walking child.
enum BabyArtStage { newborn, sitting, standing, walking }

BabyArtStage babyArtStageFor(int months) {
  if (months < 4) return BabyArtStage.newborn;
  if (months < 9) return BabyArtStage.sitting;
  if (months < 18) return BabyArtStage.standing;
  return BabyArtStage.walking;
}

/// The hero illustration (150x160) for [months] (corrected age for a premature child), [boy] or girl.
String babyHeroSvg({bool boy = false, int months = 12}) {
  final p = _Palette(boy);
  final stage = babyArtStageFor(months);
  final body = switch (stage) {
    BabyArtStage.newborn => _newborn(p),
    BabyArtStage.sitting => _sitting(p),
    BabyArtStage.standing => _standing(p),
    BabyArtStage.walking => _walking(p),
  };
  // Toy block without a letter (also for the newborn, who lies asleep).
  final block = stage == BabyArtStage.newborn
      ? ''
      : '<g transform="rotate(-10 134 140)"><rect x="122" y="128" width="24" height="24" rx="6" fill="#FFC94D"/>'
          '<rect x="127" y="133" width="14" height="14" rx="3.5" fill="none" stroke="#FFFFFF" stroke-width="2" opacity="0.6"/></g>';
  return '''
<svg xmlns="http://www.w3.org/2000/svg" width="150" height="160" viewBox="0 0 160 170">
<defs>
<radialGradient id="kbg" cx="0.5" cy="0.5" r="0.5"><stop offset="0" stop-color="#FFFFFF" stop-opacity="0.9"/><stop offset="1" stop-color="#FFFFFF" stop-opacity="0"/></radialGradient>
<radialGradient id="kskin" cx="0.4" cy="0.35" r="0.7"><stop offset="0" stop-color="#FCDCC2"/><stop offset="1" stop-color="#F2BE9C"/></radialGradient>
<linearGradient id="kromp" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="${p.romp1}"/><stop offset="1" stop-color="${p.romp2}"/></linearGradient>
<radialGradient id="kblush" cx="0.5" cy="0.5" r="0.5"><stop offset="0" stop-color="#FF7F86" stop-opacity="0.55"/><stop offset="1" stop-color="#FF7F86" stop-opacity="0"/></radialGradient>
</defs>
<circle cx="82" cy="84" r="76" fill="url(#kbg)"/>
<path d="M22 34l2.4 5.6 5.6 2.4-5.6 2.4L22 50l-2.4-5.6L14 42l5.6-2.4z" fill="#FF8D89"/>
<path d="M142 22l1.8 4.2 4.2 1.8-4.2 1.8-1.8 4.2-1.8-4.2-4.2-1.8 4.2-1.8z" fill="#FFC94D"/>
<path d="M134 56c-1.6-2.8-5.6-2-5.6 1 0 2.4 3.2 4.4 5.6 6.4 2.4-2 5.6-4 5.6-6.4 0-3-4-3.8-5.6-1z" fill="#FFB4B1"/>
$body
$block
</svg>''';
}

class _Palette {
  _Palette(this.boy);
  final bool boy;
  String get romp1 => boy ? '#8EC5F0' : '#FF9C98';
  String get romp2 => boy ? '#4A8FD0' : '#E8606A';
  String get sleeve => boy ? '#6AAAE4' : '#F27E82';
  String get shade => boy ? '#3A78B8' : '#D9545E';
  String get shoe => boy ? '#2F6FB0' : '#D93A40';
  String get cap => boy ? '#A9D3F5' : '#FFB4B1';
  String get capBand => boy ? '#7DB8EA' : '#FF8D89';
}

/// The artboard's head (centre 82,46, radius 29) moved to ([cx], [cy]) and scaled by [s].
String _head(_Palette p, {required double cx, required double cy, double s = 1, required String hair, bool sleeping = false, bool ears = true}) {
  final eyes = sleeping
      ? '<path d="M66.5 50q4.5 3.5 9 0M88.5 50q4.5 3.5 9 0" fill="none" stroke="#3A1E24" stroke-width="2.2" stroke-linecap="round"/>'
      : '<ellipse cx="71" cy="49" rx="3.4" ry="4" fill="#3A1E24"/>\n'
          '<ellipse cx="93" cy="49" rx="3.4" ry="4" fill="#3A1E24"/>\n'
          '<circle cx="72.2" cy="47.6" r="1.2" fill="#FFFFFF"/>\n'
          '<circle cx="94.2" cy="47.6" r="1.2" fill="#FFFFFF"/>\n'
          '<path d="M66 41.5q5-3 9 0M89 41.5q5-3 9 0" fill="none" stroke="#7A4B3A" stroke-width="1.6" stroke-linecap="round" opacity="0.6"/>';
  final mouth = sleeping
      ? '<path d="M78 60q4 3 8 0" fill="none" stroke="#C4262E" stroke-width="2" stroke-linecap="round"/>'
      : '<path d="M74.5 60c2 6 13 6 15 0z" fill="#C4262E"/>\n<path d="M78 63.5c2.2 1.4 5.8 1.4 8 0-1-1.8-7-1.8-8 0z" fill="#FF8D89"/>';
  return '''
<g transform="translate(${_n(cx - 82 * s)} ${_n(cy - 46 * s)}) scale($s)">
${ears ? '<circle cx="53.5" cy="50" r="6.5" fill="#F2BE9C"/>\n<circle cx="110.5" cy="50" r="6.5" fill="#F2BE9C"/>' : ''}
<circle cx="82" cy="46" r="29" fill="url(#kskin)"/>
$hair
$eyes
<circle cx="63" cy="59" r="7.5" fill="url(#kblush)"/>
<circle cx="101" cy="59" r="7.5" fill="url(#kblush)"/>
<path d="M80.5 54.5q1.5 1.2 3 0" fill="none" stroke="#D99A7E" stroke-width="1.6" stroke-linecap="round"/>
$mouth
</g>''';
}

String _n(double v) => v.toStringAsFixed(2);

const String _girlHair = '<path d="M55 40c2-15 14-23 28-23 13 0 24 7 27 20-5-5-11-7-17-6 2-3 2-6 0-8-3 5-9 8-17 8-8 0-14 3-21 9z" fill="#7A4B3A"/>\n'
    '<path d="M80 18c-3-6 2-11 8-9 3 1 4 4 2 6" fill="none" stroke="#7A4B3A" stroke-width="3.5" stroke-linecap="round"/>';
const String _boyHair = '<path d="M54 44c0-17 12-27 28-27 15 0 27 9 28 25-4-5-9-8-15-8 1-2 1-4 0-6-4 4-10 6-17 6-9 0-17 3-24 10z" fill="#7A4B3A"/>';

/// Heart patch and collar on the romper (the artboard's), shifted by [dy].
String _chest(double dy) => '''
<g transform="translate(0 $dy)">
<path d="M70 74c3 6 7 9 12 9s9-3 12-9" fill="none" stroke="#FFFFFF" stroke-width="5" stroke-linecap="round"/>
<rect x="72" y="96" width="20" height="16" rx="6" fill="#FFFFFF" opacity="0.9"/>
<path d="M82 101.5c-1.4-2.4-5-1.8-5 .8 0 2 2.6 3.8 5 5.6 2.4-1.8 5-3.6 5-5.6 0-2.6-3.6-3.2-5-.8z" fill="#FF5A5F"/>
<circle cx="74" cy="87" r="1.8" fill="#FFFFFF" opacity="0.8"/>
<circle cx="90" cy="87" r="1.8" fill="#FFFFFF" opacity="0.8"/>
</g>''';

/// 0–3 months: asleep on a cloud pillow, swaddled with a hood around the face, little hands over the fold.
String _newborn(_Palette p) {
  final hair = '<path d="M70 21c4-4 9-5 13-4 5-3 11-2 14 2" fill="none" stroke="#7A4B3A" stroke-width="3" stroke-linecap="round"/>';
  final bow = p.boy
      ? ''
      : '<path d="M44 74l-8-6v12zM44 74l8-6v12z" fill="#FF8D89"/><circle cx="44" cy="74" r="2.8" fill="#FF5A5F"/>';
  return '''
<ellipse cx="84" cy="152" rx="62" ry="7" fill="#E9A2A8" opacity="0.4"/>
<path d="M20 142c0-10 9-16 20-15 4-8 14-12 23-8 7-7 20-7 27 0 9-4 20 0 23 8 11-1 21 5 21 15 0 5-4 8-9 8H29c-5 0-9-3-9-8z" fill="#FFFFFF"/>
<path d="M20 142c0 5 4 8 9 8h98c5 0 9-3 9-8" fill="none" stroke="#F6D3D6" stroke-width="2"/>
<path d="M44 128c-6-14 2-30 18-34l58-6c16 0 26 10 26 22s-10 22-26 22H58c-6 0-12-1-14-4z" fill="url(#kromp)"/>
<path d="M58 132h62c12 0 22-7 25-17" fill="none" stroke="${p.shade}" stroke-width="3" stroke-linecap="round" opacity="0.3"/>
<path d="M70 98c10 12 26 18 44 16 12-1 22-6 28-13" fill="none" stroke="#FFFFFF" stroke-width="5" stroke-linecap="round" opacity="0.55"/>
<circle cx="93" cy="103" r="6" fill="url(#kskin)"/>
<circle cx="104" cy="106" r="6" fill="url(#kskin)"/>
<rect x="108" y="112" width="18" height="14" rx="5" fill="#FFFFFF" opacity="0.9"/>
<path d="M117 116.6c-1.2-2.1-4.4-1.6-4.4.7 0 1.8 2.3 3.3 4.4 4.9 2.1-1.6 4.4-3.1 4.4-4.9 0-2.3-3.2-2.8-4.4-.7z" fill="#FF5A5F"/>
<circle cx="56" cy="98" r="31" fill="url(#kromp)"/>
<circle cx="56" cy="98" r="25" fill="${p.shade}" opacity="0.18"/>
${_head(p, cx: 56, cy: 99, s: 0.76, hair: hair, sleeping: true, ears: false)}
$bow
<text x="96" y="70" font-family="Plus Jakarta Sans UI" font-weight="700" font-size="13" fill="#AB84EE" opacity="0.85">z</text>
<text x="106" y="58" font-family="Plus Jakarta Sans UI" font-weight="700" font-size="10" fill="#AB84EE" opacity="0.7">z</text>''';
}

/// 4–8 months: sitting, a rattle in one hand.
String _sitting(_Palette p) {
  final hair = p.boy
      ? '<path d="M64 27c5-7 12-10 19-10 8 0 15 3 20 9-6-3-12-4-18-3 1-2 1-3 0-5-5 4-13 6-21 9z" fill="#7A4B3A"/>'
      : '<path d="M64 27c5-7 12-10 19-10 8 0 15 3 20 9-6-3-12-4-18-3 1-2 1-3 0-5-5 4-13 6-21 9z" fill="#7A4B3A"/>\n'
          '<path d="M80 18c-3-6 2-11 8-9 3 1 4 4 2 6" fill="none" stroke="#7A4B3A" stroke-width="3.5" stroke-linecap="round"/>\n'
          '<path d="M60 26l-7-5v10zM60 26l7-5v10z" fill="#FF8D89"/><circle cx="60" cy="26" r="2.6" fill="#FF5A5F"/>';
  return '''
<ellipse cx="82" cy="152" rx="54" ry="6" fill="#E9A2A8" opacity="0.45"/>
<path d="M64 104c-8 7-12 16-12 25" fill="none" stroke="${p.sleeve}" stroke-width="11" stroke-linecap="round"/>
<path d="M60 96c2-6 8-9 14-9h16c6 0 12 3 14 9l5 30c1 9-6 15-15 15H70c-9 0-16-6-15-15z" fill="url(#kromp)"/>
<path d="M70 141c-9 0-16-6-15-15l1-6c6 8 18 11 30 11 9 0 15-2 20-5l0 0c1 9-6 15-15 15z" fill="${p.shade}" opacity="0.35"/>
${_chest(14)}
<path d="M76 134L52 146" fill="none" stroke="${p.sleeve}" stroke-width="15" stroke-linecap="round"/>
<path d="M90 134L114 146" fill="none" stroke="${p.sleeve}" stroke-width="15" stroke-linecap="round"/>
<ellipse cx="46" cy="148" rx="9.5" ry="7.5" fill="${p.shoe}"/>
<ellipse cx="120" cy="148" rx="9.5" ry="7.5" fill="${p.shoe}"/>
<circle cx="52" cy="131" r="6.5" fill="url(#kskin)"/>
<path d="M100 104c8-5 13-13 15-23" fill="none" stroke="${p.sleeve}" stroke-width="11" stroke-linecap="round"/>
<path d="M118 76l7-15" stroke="#AB84EE" stroke-width="4" stroke-linecap="round"/>
<circle cx="128" cy="54" r="9" fill="#FFC94D"/>
<path d="M120 54h16M128 46v16" stroke="#FFFFFF" stroke-width="2" opacity="0.7"/>
<circle cx="116" cy="78" r="6.5" fill="url(#kskin)"/>
${_head(p, cx: 82, cy: 58, hair: hair)}''';
}

/// 9–17 months: the artboard's standing toddler, arms up.
String _standing(_Palette p) => '''
<ellipse cx="82" cy="160" rx="46" ry="5.5" fill="#E9A2A8" opacity="0.45"/>
<rect x="64" y="118" width="14" height="32" rx="7" fill="url(#kskin)" transform="rotate(7 71 118)"/>
<rect x="87" y="118" width="14" height="32" rx="7" fill="url(#kskin)" transform="rotate(-9 94 118)"/>
<rect x="61.5" y="141" width="14" height="7" rx="3" fill="#FFFFFF" transform="rotate(7 68 141)"/>
<rect x="90" y="140" width="14" height="7" rx="3" fill="#FFFFFF" transform="rotate(-9 97 140)"/>
<path d="M54 154c0-5 5-8 11-8s10 3 10 7c0 3-2 5-5 5H58c-2.4 0-4-1.6-4-4z" fill="${p.shoe}"/>
<path d="M92 152c0-5 5-8 10-8 6 0 11 3 11 8 0 2.4-1.6 4-4 4H96c-2.4 0-4-1.6-4-4z" fill="${p.shoe}"/>
<path d="M56 155h18M94 153h18" fill="none" stroke="#FFFFFF" stroke-width="1.6" stroke-linecap="round" opacity="0.7"/>
<path d="M62 84c-9-2-17-8-22-17" fill="none" stroke="${p.sleeve}" stroke-width="12" stroke-linecap="round"/>
<path d="M101 84c9-1 17-7 22-16" fill="none" stroke="${p.sleeve}" stroke-width="12" stroke-linecap="round"/>
<circle cx="38" cy="63" r="7" fill="url(#kskin)"/>
<circle cx="125" cy="64" r="7" fill="url(#kskin)"/>
<path d="M60 80c2-6 8-9 14-9h15c6 0 12 3 14 9l5 36c1 9-6 15-15 15H70c-9 0-16-6-15-15z" fill="url(#kromp)"/>
<path d="M70 131c-9 0-16-6-15-15l1-7c6 8 18 12 32 12 9 0 15-2 20-5l1 0c1 9-6 15-15 15z" fill="${p.shade}" opacity="0.35"/>
${_chest(0)}
${_head(p, cx: 82, cy: 46, hair: p.boy ? _boyHair : _girlHair)}
<circle cx="30" cy="148" r="11" fill="#AB84EE"/>
<path d="M19.5 145c6 3 15 3 21 0M22 154c5-2 11-2 16 0" fill="none" stroke="#FFFFFF" stroke-width="2" opacity="0.8"/>''';

/// 18+ months: walking, one hand waving, a ball under the other arm; girl in a dress with pigtails, boy in a
/// t-shirt and shorts with fuller hair.
String _walking(_Palette p) {
  final hair = p.boy
      ? '$_boyHair\n<path d="M60 30c6-9 16-13 27-12" fill="none" stroke="#7A4B3A" stroke-width="5" stroke-linecap="round"/>'
      : '<circle cx="52" cy="32" r="9" fill="#7A4B3A"/><circle cx="112" cy="32" r="9" fill="#7A4B3A"/>\n'
          '<circle cx="58" cy="35" r="3.2" fill="#FF5A5F"/><circle cx="106" cy="35" r="3.2" fill="#FF5A5F"/>\n'
          '<path d="M55 40c2-15 14-23 28-23 13 0 24 7 27 20-5-5-11-7-17-6 2-3 2-6 0-8-3 5-9 8-17 8-8 0-14 3-21 9z" fill="#7A4B3A"/>';
  final outfit = p.boy
      ? '<path d="M60 76c2-6 8-9 14-9h15c6 0 12 3 14 9l4 30H56z" fill="url(#kromp)"/>\n'
          '<path d="M56 104h51l2 14c1 5-3 9-8 9H62c-5 0-9-4-8-9z" fill="#3D5A80"/>\n'
          '<path d="M82 108v18" stroke="#2C4466" stroke-width="2"/>'
      : '<path d="M60 76c2-6 8-9 14-9h15c6 0 12 3 14 9l10 42c1 6-4 10-10 10H60c-6 0-11-4-10-10z" fill="url(#kromp)"/>\n'
          '<path d="M51 116c10 6 22 8 32 8s21-2 30-8l1 3c1 6-4 9-10 9H60c-6 0-11-3-10-9z" fill="${p.shade}" opacity="0.35"/>';
  return '''
<ellipse cx="84" cy="160" rx="48" ry="5.5" fill="#E9A2A8" opacity="0.45"/>
<g transform="rotate(16 72 116)">
<rect x="65" y="116" width="14" height="32" rx="7" fill="url(#kskin)"/>
<rect x="65" y="139" width="14" height="7" rx="3" fill="#FFFFFF"/>
<path d="M60 152c0-5 5-8 11-8s10 3 10 7c0 3-2 5-5 5H64c-2.4 0-4-1.6-4-4z" fill="${p.shoe}"/>
</g>
<g transform="rotate(-14 94 116)">
<rect x="87" y="116" width="14" height="32" rx="7" fill="url(#kskin)"/>
<rect x="87" y="139" width="14" height="7" rx="3" fill="#FFFFFF"/>
<path d="M86 152c0-5 5-8 10-8 6 0 11 3 11 8 0 2.4-1.6 4-4 4H90c-2.4 0-4-1.6-4-4z" fill="${p.shoe}"/>
</g>
<path d="M101 80c9-1 17-7 22-16" fill="none" stroke="${p.sleeve}" stroke-width="12" stroke-linecap="round"/>
<circle cx="125" cy="60" r="7" fill="url(#kskin)"/>
$outfit
${_chest(-4)}
<path d="M62 82c-7 8-10 18-10 28" fill="none" stroke="${p.sleeve}" stroke-width="12" stroke-linecap="round"/>
<circle cx="40" cy="116" r="13" fill="#AB84EE"/>
<path d="M28 113c7 3 17 3 24 0M30.5 123c6-2 13-2 19 0" fill="none" stroke="#FFFFFF" stroke-width="2" opacity="0.8"/>
<circle cx="52" cy="112" r="6.5" fill="url(#kskin)"/>
${_head(p, cx: 82, cy: 40, s: 0.94, hair: hair)}''';
}
