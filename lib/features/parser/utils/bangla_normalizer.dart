import '../../../core/constants/banglish_lexicon.dart';

/// Pure-Dart normalization utilities for Bangla Unicode and Romanized Banglish.
abstract final class BanglaNormalizer {
  static final RegExp _multiSpace = RegExp(r'\s+');
  static final RegExp _zeroWidth = RegExp(r'[\u200B-\u200D\uFEFF]');

  static final RegExp _fillerPhrases = RegExp(
    r'(?<![a-zA-Z0-9_\u0980-\u09FF])(?:'
    r'remind\s+me\s+to|remind\s+me|set\s+(?:a\s+)?reminder\s+(?:to|for)?|'
    r'set\s+(?:an\s+)?alarm\s+(?:to|for)?|'
    r'amake\s+mone\s+koriye\s+di[ob]e?|mone\s+koriye\s+di[ob]e?|'
    r'mone\s+korai\s+di[ob]e?|reminder\s+set\s+koro|reminder\s+dao|'
    r'alarm\s+set\s+koro|alarm\s+dao|'
    r'আমাকে\s+মনে\s+করিয়ে\s+দি[ওবে]*|মনে\s+করিয়ে\s+দি[ওবে]*|'
    r'মনে\s+করিয়ে\s+দেবে|মনে\s+করাই\s+দিও|'
    r'রিমাইন্ডার\s+সেট\s+করো|রিমাইন্ডার\s+দাও|রিমাইন্ডার\s+লাগাও|'
    r'অ্যালার্ম\s+সেট\s+করো|অ্যালার্ম\s+দাও|ডেকে\s+দিও|জানিয়ে\s+দিও|আমাকে'
    r')(?![a-zA-Z0-9_\u0980-\u09FF])',
    caseSensitive: false,
  );

  /// Converts Bangla digits (`০–৯`) to ASCII (`0–9`).
  static String normalizeDigits(String input) {
    final buffer = StringBuffer();
    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      buffer.write(BanglishLexicon.banglaDigits[ch] ?? ch);
    }
    return buffer.toString();
  }

  /// Canonicalizes decomposed Bangla nukta sequences (`ড়` -> `ড়`, `ঢ়` -> `ঢ়`,
  /// `য়` -> `য়`) so regex and lexicon lookups match consistently across
  /// keyboards and STT engines.
  static String normalizeBanglaNuktas(String input) {
    return input
        .replaceAll('\u09A1\u09BC', '\u09DC') // ড + ় -> ড়
        .replaceAll('\u09A2\u09BC', '\u09DD') // ঢ + ় -> ঢ়
        .replaceAll('\u09AF\u09BC', '\u09DF'); // য + ় -> য়
  }

  /// Normalizes Bangla/English meridiem notations (`এএম`, `পিএম`, `a.m.`, `p.m.`)
  /// into canonical `am` / `pm` tokens for clock parsing.
  static String normalizeMeridiem(String input) {
    return input
        .replaceAll(RegExp(r'\ba\.m\.?', caseSensitive: false), 'am')
        .replaceAll(RegExp(r'\bp\.m\.?', caseSensitive: false), 'pm')
        .replaceAll(RegExp(r'এ\s*এম'), 'am')
        .replaceAll(RegExp(r'পি\s*এম'), 'pm');
  }

  /// Full normalization pipeline for parser matching:
  /// strips zero-width chars, normalizes Bangla nuktas, digits & AM/PM, and
  /// collapses whitespace.
  static String normalize(String input) {
    var result = input.replaceAll(_zeroWidth, '');
    result = normalizeBanglaNuktas(result);
    result = normalizeDigits(result);
    result = normalizeMeridiem(result);
    result = result.replaceAll(_multiSpace, ' ').trim();
    return result;
  }

  /// Parses an integer from either ASCII digits or a known Bangla/Banglish
  /// number word (e.g. `"5"`, `"pach"`, `"পাঁচ"`).
  static int? parseNumberToken(String token) {
    final cleaned = normalize(token).toLowerCase();
    final numeric = int.tryParse(cleaned);
    if (numeric != null) return numeric;
    return BanglishLexicon.numberWords[cleaned];
  }

  /// Cleans up a task title after temporal spans have been stripped.
  static String cleanTitle(String text) {
    var result = text
        .replaceAll(_fillerPhrases, ' ')
        .replaceAll(RegExp(r'[,;:|।\-–—]+'), ' ')
        .replaceAll(_multiSpace, ' ')
        .trim();

    if (result.isEmpty) return '';

    final tokens = result.split(' ');
    var start = 0;
    var end = tokens.length;

    while (start < end &&
        BanglishLexicon.edgeStopWords.contains(tokens[start].toLowerCase())) {
      start++;
    }
    while (end > start &&
        BanglishLexicon.edgeStopWords.contains(tokens[end - 1].toLowerCase())) {
      end--;
    }

    if (start >= end) return '';
    return tokens.sublist(start, end).join(' ').trim();
  }
}
