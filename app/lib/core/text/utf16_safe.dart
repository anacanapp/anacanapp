// Cutting a String by UTF-16 code units can split an emoji (a surrogate pair) in half. Flutter then refuses to lay
// out the text ("string is not well-formed UTF-16" while building a TextSpan), and in release the widget turns
// into a grey box. Every cut of text that can be shown goes through these helpers.

bool _isHigh(int u) => u >= 0xD800 && u <= 0xDBFF;
bool _isLow(int u) => u >= 0xDC00 && u <= 0xDFFF;

/// The first whole character (code point) of [value], or '' (an avatar initial).
String firstChar(String? value) {
  if (value == null || value.isEmpty) return '';
  return String.fromCharCode(value.runes.first);
}

/// `value.substring(start, end)` on UTF-16 indices that never splits a surrogate pair: a cut inside a pair moves
/// the end back before it and the start forward after it.
String safeSlice(String value, int start, [int? end]) {
  var s = start < 0 ? 0 : start;
  var e = end == null || end > value.length ? value.length : end;
  if (s > 0 && s < value.length && _isLow(value.codeUnitAt(s)) && _isHigh(value.codeUnitAt(s - 1))) s++;
  if (e > 0 && e < value.length && _isHigh(value.codeUnitAt(e - 1)) && _isLow(value.codeUnitAt(e))) e--;
  if (s >= e) return '';
  return value.substring(s, e);
}

/// Replaces any lone surrogate with U+FFFD, so a malformed string from storage or the network can still be shown.
String wellFormed(String value) {
  var bad = false;
  for (var i = 0; i < value.length; i++) {
    final u = value.codeUnitAt(i);
    if (_isHigh(u)) {
      if (i + 1 < value.length && _isLow(value.codeUnitAt(i + 1))) {
        i++;
        continue;
      }
      bad = true;
      break;
    }
    if (_isLow(u)) {
      bad = true;
      break;
    }
  }
  if (!bad) return value;
  final out = StringBuffer();
  for (final r in value.runes) {
    out.writeCharCode(r >= 0xD800 && r <= 0xDFFF ? 0xFFFD : r);
  }
  return out.toString();
}
