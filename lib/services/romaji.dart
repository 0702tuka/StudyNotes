/// Romaji <-> hiragana conversion (Hepburn / Kunrei-shiki). Pure Dart.
///
/// Handles yoon (きゃ), sokuon (がっこう), long vowels (とうきょう /
/// tōkyō), ん (including n' and Hepburn m before b/p/m), small kana
/// combos (ふぁ, てぃ, ヴぁ) and katakana input on the kana side.
/// Particles は/へ/を are converted by their kana reading (ha/he/wo),
/// not their particle pronunciation.
enum RomajiSystem { hepburn, kunrei }

class Romaji {
  Romaji._();

  /// Romaji syllable -> hiragana. Both systems accepted on input.
  static const _toKana = <String, String>{
    'a': 'あ',
    'i': 'い',
    'u': 'う',
    'e': 'え',
    'o': 'お',
    'ka': 'か',
    'ki': 'き',
    'ku': 'く',
    'ke': 'け',
    'ko': 'こ',
    'kya': 'きゃ',
    'kyu': 'きゅ',
    'kyo': 'きょ',
    'sa': 'さ',
    'shi': 'し',
    'si': 'し',
    'su': 'す',
    'se': 'せ',
    'so': 'そ',
    'sha': 'しゃ',
    'shu': 'しゅ',
    'sho': 'しょ',
    'sya': 'しゃ',
    'syu': 'しゅ',
    'syo': 'しょ',
    'she': 'しぇ',
    'ta': 'た',
    'chi': 'ち',
    'ti': 'ち',
    'tsu': 'つ',
    'tu': 'つ',
    'te': 'て',
    'to': 'と',
    'cha': 'ちゃ',
    'chu': 'ちゅ',
    'cho': 'ちょ',
    'che': 'ちぇ',
    'tya': 'ちゃ',
    'tyu': 'ちゅ',
    'tyo': 'ちょ',
    'cya': 'ちゃ',
    'cyu': 'ちゅ',
    'cyo': 'ちょ',
    'tsa': 'つぁ',
    'tsi': 'つぃ',
    'tse': 'つぇ',
    'tso': 'つぉ',
    'na': 'な',
    'ni': 'に',
    'nu': 'ぬ',
    'ne': 'ね',
    'no': 'の',
    'nya': 'にゃ',
    'nyu': 'にゅ',
    'nyo': 'にょ',
    'ha': 'は',
    'hi': 'ひ',
    'fu': 'ふ',
    'hu': 'ふ',
    'he': 'へ',
    'ho': 'ほ',
    'hya': 'ひゃ',
    'hyu': 'ひゅ',
    'hyo': 'ひょ',
    'fa': 'ふぁ',
    'fi': 'ふぃ',
    'fe': 'ふぇ',
    'fo': 'ふぉ',
    'fyu': 'ふゅ',
    'ma': 'ま',
    'mi': 'み',
    'mu': 'む',
    'me': 'め',
    'mo': 'も',
    'mya': 'みゃ',
    'myu': 'みゅ',
    'myo': 'みょ',
    'ya': 'や',
    'yu': 'ゆ',
    'yo': 'よ',
    'ra': 'ら',
    'ri': 'り',
    'ru': 'る',
    're': 'れ',
    'ro': 'ろ',
    'rya': 'りゃ',
    'ryu': 'りゅ',
    'ryo': 'りょ',
    'wa': 'わ',
    'wi': 'うぃ',
    'we': 'うぇ',
    'wo': 'を',
    'wu': 'う',
    'ga': 'が',
    'gi': 'ぎ',
    'gu': 'ぐ',
    'ge': 'げ',
    'go': 'ご',
    'gya': 'ぎゃ',
    'gyu': 'ぎゅ',
    'gyo': 'ぎょ',
    'za': 'ざ',
    'ji': 'じ',
    'zi': 'じ',
    'zu': 'ず',
    'ze': 'ぜ',
    'zo': 'ぞ',
    'ja': 'じゃ',
    'ju': 'じゅ',
    'jo': 'じょ',
    'je': 'じぇ',
    'jya': 'じゃ',
    'jyu': 'じゅ',
    'jyo': 'じょ',
    'zya': 'じゃ',
    'zyu': 'じゅ',
    'zyo': 'じょ',
    'da': 'だ',
    'di': 'ぢ',
    'du': 'づ',
    'de': 'で',
    'do': 'ど',
    'dya': 'ぢゃ',
    'dyu': 'ぢゅ',
    'dyo': 'ぢょ',
    'ba': 'ば',
    'bi': 'び',
    'bu': 'ぶ',
    'be': 'べ',
    'bo': 'ぼ',
    'bya': 'びゃ',
    'byu': 'びゅ',
    'byo': 'びょ',
    'pa': 'ぱ',
    'pi': 'ぴ',
    'pu': 'ぷ',
    'pe': 'ぺ',
    'po': 'ぽ',
    'pya': 'ぴゃ',
    'pyu': 'ぴゅ',
    'pyo': 'ぴょ',
    'va': 'ゔぁ',
    'vi': 'ゔぃ',
    'vu': 'ゔ',
    've': 'ゔぇ',
    'vo': 'ゔぉ',
    'xa': 'ぁ',
    'xi': 'ぃ',
    'xu': 'ぅ',
    'xe': 'ぇ',
    'xo': 'ぉ',
    'xya': 'ゃ',
    'xyu': 'ゅ',
    'xyo': 'ょ',
    'xtsu': 'っ',
    'xtu': 'っ',
    'xwa': 'ゎ',
    'la': 'ぁ',
    'li': 'ぃ',
    'lu': 'ぅ',
    'le': 'ぇ',
    'lo': 'ぉ',
    'lya': 'ゃ',
    'lyu': 'ゅ',
    'lyo': 'ょ',
    'ltsu': 'っ',
    'ltu': 'っ',
    'thi': 'てぃ',
    'dhi': 'でぃ',
    'thu': 'てゅ',
    'dhu': 'でゅ',
    'who': 'うぉ',
    'kwa': 'くぁ',
    'gwa': 'ぐぁ',
  };

  static const _vowels = 'aiueo';
  static const _macrons = {
    'ā': 'aa',
    'ī': 'ii',
    'ū': 'uu',
    'ē': 'ee',
    'ō': 'ou',
  };

  /// Convert romaji to hiragana. Unrecognised characters pass through.
  static String toHiragana(String input) {
    var s = input.toLowerCase();
    _macrons.forEach((k, v) => s = s.replaceAll(k, v));
    s = s
        .replaceAll('â', 'aa')
        .replaceAll('î', 'ii')
        .replaceAll('û', 'uu')
        .replaceAll('ê', 'ee')
        .replaceAll('ô', 'ou');
    final out = StringBuffer();
    var i = 0;
    while (i < s.length) {
      final c = s[i];
      if (!_isLetter(c)) {
        out.write(c);
        i++;
        continue;
      }
      // ん: n' / nn / n before consonant or end / m before b,p,m.
      if (c == 'n') {
        final next = i + 1 < s.length ? s[i + 1] : '';
        if (next == "'") {
          out.write('ん');
          i += 2;
          continue;
        }
        if (next == 'n') {
          // nn + vowel/y = ん + n-row; nn alone = ん.
          final after = i + 2 < s.length ? s[i + 2] : '';
          out.write('ん');
          i += (after.isNotEmpty && (_vowels.contains(after) || after == 'y'))
              ? 1
              : 2;
          continue;
        }
        if (next.isEmpty || (!_vowels.contains(next) && next != 'y')) {
          out.write('ん');
          i++;
          continue;
        }
      }
      if (c == 'm' && i + 1 < s.length && 'bpm'.contains(s[i + 1])) {
        out.write('ん');
        i++;
        continue;
      }
      // Sokuon: doubled consonant (kk, ss, tt...) and Hepburn "tch".
      if (i + 2 < s.length && s.substring(i, i + 3) == 'tch') {
        out.write('っ');
        i++;
        continue;
      }
      if (!_vowels.contains(c) &&
          c != 'n' &&
          i + 1 < s.length &&
          s[i + 1] == c) {
        out.write('っ');
        i++;
        continue;
      }
      // Longest syllable match (4 -> 1 letters).
      var matched = false;
      for (var len = 4; len >= 1; len--) {
        if (i + len > s.length) continue;
        final kana = _toKana[s.substring(i, i + len)];
        if (kana != null) {
          out.write(kana);
          i += len;
          matched = true;
          break;
        }
      }
      if (!matched) {
        out.write(c);
        i++;
      }
    }
    return out.toString();
  }

  static bool _isLetter(String c) {
    final u = c.codeUnitAt(0);
    return (u >= 0x61 && u <= 0x7a) || c == "'";
  }

  // ---- kana -> romaji ----

  static const _baseHepburn = <String, String>{
    'あ': 'a',
    'い': 'i',
    'う': 'u',
    'え': 'e',
    'お': 'o',
    'か': 'ka',
    'き': 'ki',
    'く': 'ku',
    'け': 'ke',
    'こ': 'ko',
    'さ': 'sa',
    'し': 'shi',
    'す': 'su',
    'せ': 'se',
    'そ': 'so',
    'た': 'ta',
    'ち': 'chi',
    'つ': 'tsu',
    'て': 'te',
    'と': 'to',
    'な': 'na',
    'に': 'ni',
    'ぬ': 'nu',
    'ね': 'ne',
    'の': 'no',
    'は': 'ha',
    'ひ': 'hi',
    'ふ': 'fu',
    'へ': 'he',
    'ほ': 'ho',
    'ま': 'ma',
    'み': 'mi',
    'む': 'mu',
    'め': 'me',
    'も': 'mo',
    'や': 'ya',
    'ゆ': 'yu',
    'よ': 'yo',
    'ら': 'ra',
    'り': 'ri',
    'る': 'ru',
    'れ': 're',
    'ろ': 'ro',
    'わ': 'wa',
    'を': 'wo',
    'ゐ': 'wi',
    'ゑ': 'we',
    'が': 'ga',
    'ぎ': 'gi',
    'ぐ': 'gu',
    'げ': 'ge',
    'ご': 'go',
    'ざ': 'za',
    'じ': 'ji',
    'ず': 'zu',
    'ぜ': 'ze',
    'ぞ': 'zo',
    'だ': 'da',
    'ぢ': 'ji',
    'づ': 'zu',
    'で': 'de',
    'ど': 'do',
    'ば': 'ba',
    'び': 'bi',
    'ぶ': 'bu',
    'べ': 'be',
    'ぼ': 'bo',
    'ぱ': 'pa',
    'ぴ': 'pi',
    'ぷ': 'pu',
    'ぺ': 'pe',
    'ぽ': 'po',
    'ぁ': 'a',
    'ぃ': 'i',
    'ぅ': 'u',
    'ぇ': 'e',
    'ぉ': 'o',
    'ゃ': 'ya',
    'ゅ': 'yu',
    'ょ': 'yo',
    'ゎ': 'wa',
    'ゔ': 'vu',
  };

  static const _kunreiOverrides = <String, String>{
    'し': 'si',
    'ち': 'ti',
    'つ': 'tu',
    'ふ': 'hu',
    'じ': 'zi',
    'ぢ': 'di',
    'づ': 'du',
  };

  static const _yoonHepburn = <String, String>{
    'きゃ': 'kya',
    'きゅ': 'kyu',
    'きょ': 'kyo',
    'しゃ': 'sha',
    'しゅ': 'shu',
    'しょ': 'sho',
    'しぇ': 'she',
    'ちゃ': 'cha',
    'ちゅ': 'chu',
    'ちょ': 'cho',
    'ちぇ': 'che',
    'にゃ': 'nya',
    'にゅ': 'nyu',
    'にょ': 'nyo',
    'ひゃ': 'hya',
    'ひゅ': 'hyu',
    'ひょ': 'hyo',
    'みゃ': 'mya',
    'みゅ': 'myu',
    'みょ': 'myo',
    'りゃ': 'rya',
    'りゅ': 'ryu',
    'りょ': 'ryo',
    'ぎゃ': 'gya',
    'ぎゅ': 'gyu',
    'ぎょ': 'gyo',
    'じゃ': 'ja',
    'じゅ': 'ju',
    'じょ': 'jo',
    'じぇ': 'je',
    'ぢゃ': 'ja',
    'ぢゅ': 'ju',
    'ぢょ': 'jo',
    'びゃ': 'bya',
    'びゅ': 'byu',
    'びょ': 'byo',
    'ぴゃ': 'pya',
    'ぴゅ': 'pyu',
    'ぴょ': 'pyo',
    'ふぁ': 'fa',
    'ふぃ': 'fi',
    'ふぇ': 'fe',
    'ふぉ': 'fo',
    'ふゅ': 'fyu',
    'うぃ': 'wi',
    'うぇ': 'we',
    'うぉ': 'wo',
    'ゔぁ': 'va',
    'ゔぃ': 'vi',
    'ゔぇ': 've',
    'ゔぉ': 'vo',
    'てぃ': 'thi',
    'でぃ': 'dhi',
    'てゅ': 'thu',
    'でゅ': 'dhu',
    'つぁ': 'tsa',
    'つぃ': 'tsi',
    'つぇ': 'tse',
    'つぉ': 'tso',
    'くぁ': 'kwa',
    'ぐぁ': 'gwa',
  };

  static const _yoonKunrei = <String, String>{
    'しゃ': 'sya',
    'しゅ': 'syu',
    'しょ': 'syo',
    'ちゃ': 'tya',
    'ちゅ': 'tyu',
    'ちょ': 'tyo',
    'じゃ': 'zya',
    'じゅ': 'zyu',
    'じょ': 'zyo',
    'ぢゃ': 'dya',
    'ぢゅ': 'dyu',
    'ぢょ': 'dyo',
  };

  /// Katakana -> hiragana (ー kept as-is).
  static String katakanaToHiragana(String s) => String.fromCharCodes(
    s.runes.map((r) => (r >= 0x30a1 && r <= 0x30f6) ? r - 0x60 : r),
  );

  /// Convert hiragana/katakana to romaji. Non-kana passes through.
  /// Long vowels are spelled out (とう -> tou, せんせい -> sensei);
  /// pass [macron] for Hepburn macrons (tō, sensē is not standard so
  /// えい stays ei even then; only おう/おお/うう etc. merge).
  static String toRomaji(
    String input, {
    RomajiSystem system = RomajiSystem.hepburn,
    bool macron = false,
  }) {
    final s = katakanaToHiragana(input);
    final syllables = <String>[]; // romaji per kana unit, for post-rules
    var i = 0;
    String? baseOf(String kana) => system == RomajiSystem.kunrei
        ? (_kunreiOverrides[kana] ?? _baseHepburn[kana])
        : _baseHepburn[kana];

    while (i < s.length) {
      final c = s[i];
      if (c == 'っ') {
        // Double the next syllable's first consonant (tch in Hepburn).
        final next = _peekSyllable(s, i + 1, system, baseOf);
        if (next == null) {
          syllables.add("'");
          i++;
        } else if (system == RomajiSystem.hepburn && next.startsWith('ch')) {
          syllables.add('t');
          i++;
        } else {
          syllables.add(next[0]);
          i++;
        }
        continue;
      }
      if (c == 'ん') {
        final next = _peekSyllable(s, i + 1, system, baseOf);
        if (next != null &&
            system == RomajiSystem.hepburn &&
            'bpm'.contains(next[0])) {
          syllables.add('m');
        } else if (next != null && _vowels.contains(next[0]) ||
            (next != null && next.startsWith('y'))) {
          syllables.add("n'");
        } else {
          syllables.add('n');
        }
        i++;
        continue;
      }
      if (c == 'ー') {
        // Repeat previous vowel.
        if (syllables.isNotEmpty) {
          final prev = syllables.last;
          final v = prev[prev.length - 1];
          if (_vowels.contains(v)) syllables.add(v);
        }
        i++;
        continue;
      }
      if (i + 1 < s.length) {
        final pair = s.substring(i, i + 2);
        final yoon = system == RomajiSystem.kunrei
            ? (_yoonKunrei[pair] ?? _yoonHepburn[pair])
            : _yoonHepburn[pair];
        if (yoon != null) {
          syllables.add(yoon);
          i += 2;
          continue;
        }
      }
      final base = baseOf(c);
      syllables.add(base ?? c);
      i++;
    }
    var result = syllables.join();
    if (macron) {
      result = result
          .replaceAll('ou', 'ō')
          .replaceAll('oo', 'ō')
          .replaceAll('uu', 'ū')
          .replaceAll('aa', 'ā')
          .replaceAll('ii', 'ī')
          .replaceAll('ee', 'ē');
    }
    return result;
  }

  static String? _peekSyllable(
    String s,
    int i,
    RomajiSystem system,
    String? Function(String) baseOf,
  ) {
    if (i >= s.length) return null;
    if (i + 1 < s.length) {
      final pair = s.substring(i, i + 2);
      final yoon = system == RomajiSystem.kunrei
          ? (_yoonKunrei[pair] ?? _yoonHepburn[pair])
          : _yoonHepburn[pair];
      if (yoon != null) return yoon;
    }
    return baseOf(s[i]);
  }
}
