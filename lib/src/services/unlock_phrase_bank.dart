import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart' show rootBundle;

class UnlockWord {
  const UnlockWord({
    required this.id,
    required this.word,
  });

  final String id;
  final String word;

  factory UnlockWord.fromJson(Map<String, dynamic> j) {
    return UnlockWord(
      id: (j['id'] ?? '').toString(),
      word: (j['word'] ?? '').toString(),
    );
  }
}

class UnlockPhraseBank {
  UnlockPhraseBank._();
  static final UnlockPhraseBank instance = UnlockPhraseBank._();

  static const String assetPath = 'assets/unlock_words.json';

  final Random _rng = Random();
  List<UnlockWord>? _words;
  Map<String, UnlockWord>? _byWord;

  String _sanitizeWord(String s) => s.replaceAll(RegExp(r'\s+'), '').trim();

  Future<void> ensureLoaded() async {
    if (_words != null) return;
    final raw = await rootBundle.loadString(assetPath);
    final map = jsonDecode(raw) as Map<String, dynamic>;
    final list = (map['words'] as List).cast<dynamic>();
    final parsed = <UnlockWord>[];
    for (final it in list) {
      if (it is Map<String, dynamic>) {
        final w = UnlockWord.fromJson(it);
        final word = _sanitizeWord(w.word);
        if (word.isEmpty) continue;
        parsed.add(UnlockWord(id: w.id, word: word));
      } else if (it is Map) {
        final w = UnlockWord.fromJson(it.cast<String, dynamic>());
        final word = _sanitizeWord(w.word);
        if (word.isEmpty) continue;
        parsed.add(UnlockWord(id: w.id, word: word));
      }
    }
    _words = List.unmodifiable(parsed);
    _byWord = {for (final w in parsed) _sanitizeWord(w.word): w};
  }

  UnlockWord pickRandom() {
    final words = _words;
    if (words == null || words.isEmpty) {
      throw StateError('UnlockPhraseBank not loaded or empty.');
    }
    return words[_rng.nextInt(words.length)];
  }

  UnlockWord? findByWord(String word) {
    return _byWord?[_sanitizeWord(word)];
  }
}

