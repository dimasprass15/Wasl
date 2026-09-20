import 'dart:convert';
import 'package:flutter/services.dart';

class QuranSurahHeader {
  final int number;
  final String nama;
  final int jumlahAyat;

  const QuranSurahHeader({
    required this.number,
    required this.nama,
    required this.jumlahAyat,
  });
}

class QuranAyatItem {
  final int ayat;
  final String teksArab;
  final String? terjemahan;

  const QuranAyatItem({
    required this.ayat,
    required this.teksArab,
    this.terjemahan,
  });

  factory QuranAyatItem.fromJson(Map<String, dynamic> json) {
    return QuranAyatItem(
      ayat: json['ayat'] is int ? json['ayat'] : int.tryParse(json['ayat'].toString()) ?? 1,
      teksArab: json['teks_arab'] ?? '',
      terjemahan: json['terjemahan'],
    );
  }
}

class QuranDataService {
  static Map<String, dynamic>? _cachedRawData;
  static List<QuranSurahHeader>? _cachedSurahList;

  /// Load and parse surah metadata from assets/data/verse.json
  static Future<List<QuranSurahHeader>> getSurahList() async {
    if (_cachedSurahList != null) return _cachedSurahList!;

    await _ensureLoaded();

    final List<QuranSurahHeader> list = [];
    if (_cachedRawData != null) {
      for (int i = 1; i <= 114; i++) {
        final key = i.toString();
        if (_cachedRawData!.containsKey(key)) {
          final s = _cachedRawData![key];
          list.add(QuranSurahHeader(
            number: i,
            nama: s['nama'] ?? 'Surah $i',
            jumlahAyat: s['jumlah_ayat'] is int ? s['jumlah_ayat'] : (s['ayat'] as List?)?.length ?? 0,
          ));
        }
      }
    }

    _cachedSurahList = list;
    return list;
  }

  /// Get list of verses for a specific surah number (1 - 114)
  static Future<List<QuranAyatItem>> getSurahVerses(int surahNumber) async {
    await _ensureLoaded();

    if (_cachedRawData != null) {
      final key = surahNumber.toString();
      if (_cachedRawData!.containsKey(key)) {
        final s = _cachedRawData![key];
        final List ayatList = s['ayat'] ?? [];
        return ayatList.map((item) => QuranAyatItem.fromJson(Map<String, dynamic>.from(item))).toList();
      }
    }

    return [];
  }

  /// Ensure JSON is loaded in memory
  static Future<void> _ensureLoaded() async {
    if (_cachedRawData != null) return;
    try {
      final jsonString = await rootBundle.loadString('assets/data/verse.json');
      _cachedRawData = jsonDecode(jsonString);
    } catch (e) {
      _cachedRawData = {};
    }
  }
}
