String normalizeForMatchSyllables(String s) {
  // 1차 비교용: 가능한 한 "완성형(가-힣)"으로 맞춰 비교한다.
  // - 공백/개행/제로폭 공백은 제거
  // - 영문은 소문자
  // - 자모(각 / ㄱㅏㄱ 등) 시퀀스는 완성형으로 조합 시도
  final lower = s.toLowerCase().replaceAll(RegExp(r'[\s\u200B\u200C\u200D\uFEFF]+'), '').trim();
  final runes = lower.runes.toList(growable: false);
  final buf = StringBuffer();

  var i = 0;
  while (i < runes.length) {
    final r = runes[i];

    // latin / digit
    if ((r >= 0x61 && r <= 0x7A) || (r >= 0x30 && r <= 0x39)) {
      buf.writeCharCode(r);
      i += 1;
      continue;
    }

    // already-composed Hangul syllable
    if (r >= 0xAC00 && r <= 0xD7A3) {
      buf.writeCharCode(r);
      i += 1;
      continue;
    }

    final lIndex = _lIndexFromJamo(r);
    final vIndex = (i + 1 < runes.length) ? _vIndexFromJamo(runes[i + 1]) : null;
    if (lIndex != null && vIndex != null) {
      var tIndex = 0;
      var consumed = 2; // L,V

      if (i + 2 < runes.length) {
        final c = runes[i + 2];
        final nextIsVowel = _vIndexFromJamo(c) != null;
        if (!nextIsVowel) {
          final tCand = _tIndexFromJamo(c);
          if (tCand != null && tCand != 0) {
            // LV + C 다음이 모음이면 C는 다음 음절 초성으로 보는 것이 자연스러워 종성으로 먹지 않는다.
            final afterIsVowel = (i + 3 < runes.length) ? _vIndexFromJamo(runes[i + 3]) != null : false;
            if (!afterIsVowel) {
              tIndex = tCand;
              consumed = 3; // L,V,T
            }
          }
        }
      }

      final composed = 0xAC00 + (lIndex * 588) + (vIndex * 28) + tIndex;
      buf.writeCharCode(composed);
      i += consumed;
      continue;
    }

    i += 1;
  }

  return buf.toString();
}

String normalizeForMatchJamo(String s) {
  // 2차 비교용: 완성형 비교 실패 시 "조합형/자모"까지 포함해 최대한 관대한 비교를 한다.
  // - 공백/개행/제로폭 공백은 제거
  // - 영문은 소문자
  // - 한글은 어떤 형태로 오든 "호환 자모(ㄱㅏㄱ...)"로 통일해 비교
  final lower = s.toLowerCase().replaceAll(RegExp(r'[\s\u200B\u200C\u200D\uFEFF]+'), '').trim();
  final buf = StringBuffer();
  for (final rune in lower.runes) {
    // latin / digit
    if ((rune >= 0x61 && rune <= 0x7A) || (rune >= 0x30 && rune <= 0x39)) {
      buf.writeCharCode(rune);
      continue;
    }
    // Hangul syllable -> decompose -> compat jamo
    if (rune >= 0xAC00 && rune <= 0xD7A3) {
      final sIndex = rune - 0xAC00;
      final lIndex = sIndex ~/ 588;
      final vIndex = (sIndex % 588) ~/ 28;
      final tIndex = (sIndex % 28);
      buf.writeCharCode(_compatLRunes[lIndex]);
      buf.writeCharCode(_compatVRunes[vIndex]);
      if (tIndex != 0) buf.writeCharCode(_compatTRunes[tIndex]);
      continue;
    }
    // Compatibility Jamo (ㄱ~ㅣ 등)
    if (rune >= 0x3130 && rune <= 0x318F) {
      // 비교는 "호환 자모"를 그대로 사용
      // (다만 모음/자음 외의 호환자모도 들어올 수 있어 허용 범위로 둔다)
      buf.writeCharCode(rune);
      continue;
    }
    // Modern Jamo (ᄀ, ᅡ, ᆨ ...) -> compat jamo
    final li = _lIndexFromJamo(rune);
    if (li != null) {
      buf.writeCharCode(_compatLRunes[li]);
      continue;
    }
    final vi = _vIndexFromJamo(rune);
    if (vi != null) {
      buf.writeCharCode(_compatVRunes[vi]);
      continue;
    }
    final ti = _tIndexFromJamo(rune);
    if (ti != null && ti != 0) {
      buf.writeCharCode(_compatTRunes[ti]);
      continue;
    }
    // 그 외 문자는 비교에서 제외
  }
  return buf.toString();
}

int? _lIndexFromJamo(int rune) {
  if (rune >= 0x1100 && rune <= 0x1112) return rune - 0x1100;
  return _indexOf(_compatLRunes, rune);
}

int? _vIndexFromJamo(int rune) {
  if (rune >= 0x1161 && rune <= 0x1175) return rune - 0x1161;
  return _indexOf(_compatVRunes, rune);
}

int? _tIndexFromJamo(int rune) {
  if (rune >= 0x11A8 && rune <= 0x11C2) return rune - 0x11A7; // 1..27
  return _indexOf(_compatTRunes, rune);
}

int? _indexOf(List<int> list, int rune) {
  for (var i = 0; i < list.length; i++) {
    if (list[i] == rune) return i;
  }
  return null;
}

// 호환 자모 codepoint 리스트(초/중/종성)
const List<int> _compatLRunes = <int>[
  0x3131, // ㄱ
  0x3132, // ㄲ
  0x3134, // ㄴ
  0x3137, // ㄷ
  0x3138, // ㄸ
  0x3139, // ㄹ
  0x3141, // ㅁ
  0x3142, // ㅂ
  0x3143, // ㅃ
  0x3145, // ㅅ
  0x3146, // ㅆ
  0x3147, // ㅇ
  0x3148, // ㅈ
  0x3149, // ㅉ
  0x314A, // ㅊ
  0x314B, // ㅋ
  0x314C, // ㅌ
  0x314D, // ㅍ
  0x314E, // ㅎ
];

const List<int> _compatVRunes = <int>[
  0x314F, // ㅏ
  0x3150, // ㅐ
  0x3151, // ㅑ
  0x3152, // ㅒ
  0x3153, // ㅓ
  0x3154, // ㅔ
  0x3155, // ㅕ
  0x3156, // ㅖ
  0x3157, // ㅗ
  0x3158, // ㅘ
  0x3159, // ㅙ
  0x315A, // ㅚ
  0x315B, // ㅛ
  0x315C, // ㅜ
  0x315D, // ㅝ
  0x315E, // ㅞ
  0x315F, // ㅟ
  0x3160, // ㅠ
  0x3161, // ㅡ
  0x3162, // ㅢ
  0x3163, // ㅣ
];

// index 0은 없음(종성 없음). TIndex는 0..27
const List<int> _compatTRunes = <int>[
  0x0000,
  0x3131, // ㄱ
  0x3132, // ㄲ
  0x3133, // ㄳ
  0x3134, // ㄴ
  0x3135, // ㄵ
  0x3136, // ㄶ
  0x3137, // ㄷ
  0x3139, // ㄹ
  0x313A, // ㄺ
  0x313B, // ㄻ
  0x313C, // ㄼ
  0x313D, // ㄽ
  0x313E, // ㄾ
  0x313F, // ㄿ
  0x3140, // ㅀ
  0x3141, // ㅁ
  0x3142, // ㅂ
  0x3144, // ㅄ
  0x3145, // ㅅ
  0x3146, // ㅆ
  0x3147, // ㅇ
  0x3148, // ㅈ
  0x314A, // ㅊ
  0x314B, // ㅋ
  0x314C, // ㅌ
  0x314D, // ㅍ
  0x314E, // ㅎ
];

int levenshtein(String a, String b) {
  if (a == b) return 0;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;

  final v0 = List<int>.generate(b.length + 1, (i) => i, growable: false);
  final v1 = List<int>.filled(b.length + 1, 0, growable: false);

  for (var i = 0; i < a.length; i++) {
    v1[0] = i + 1;
    final ai = a.codeUnitAt(i);
    for (var j = 0; j < b.length; j++) {
      final cost = ai == b.codeUnitAt(j) ? 0 : 1;
      v1[j + 1] = [
        v1[j] + 1,
        v0[j + 1] + 1,
        v0[j] + cost,
      ].reduce((x, y) => x < y ? x : y);
    }
    for (var j = 0; j < v0.length; j++) {
      v0[j] = v1[j];
    }
  }
  return v1[b.length];
}

double similarityScore(String expected, String actual) {
  // 1차: 완성형 정규화
  // 2차: 조합형(자모) 정규화
  final e1 = normalizeForMatchSyllables(expected);
  final a1 = normalizeForMatchSyllables(actual);
  final s1 = _similarityNormalized(e1, a1);

  final e2 = normalizeForMatchJamo(expected);
  final a2 = normalizeForMatchJamo(actual);
  final s2 = _similarityNormalized(e2, a2);

  return s1 > s2 ? s1 : s2;
}

bool isExactMatch(String expected, String actual) {
  final e1 = normalizeForMatchSyllables(expected);
  final a1 = normalizeForMatchSyllables(actual);
  if (e1.isNotEmpty && e1 == a1) return true;
  final e2 = normalizeForMatchJamo(expected);
  final a2 = normalizeForMatchJamo(actual);
  if (e2.isEmpty) return false;
  return e2 == a2;
}

bool isContainsMatch(String expected, String actual) {
  final e1 = normalizeForMatchSyllables(expected);
  final a1 = normalizeForMatchSyllables(actual);
  if (e1.isNotEmpty && a1.contains(e1)) return true;
  final e2 = normalizeForMatchJamo(expected);
  final a2 = normalizeForMatchJamo(actual);
  if (e2.isEmpty) return false;
  return a2.contains(e2);
}

double _similarityNormalized(String expected, String actual) {
  if (expected.isEmpty) return 0.0;
  if (actual.isEmpty) return 0.0;
  if (actual.contains(expected)) return 1.0;
  final dist = levenshtein(expected, actual);
  final maxLen = expected.length > actual.length ? expected.length : actual.length;
  if (maxLen == 0) return 0.0;
  return 1.0 - (dist / maxLen);
}
