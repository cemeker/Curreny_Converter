import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'exchange_rate_model.dart';

class ExchangeRateService {
  // Öffentliche API – kein Backend nötig, täglich aktualisiert
  static const String _apiBase =
      'https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@latest/v1/currencies/eur.json';

  // Cache-Schlüssel
  static const String _cacheKey = 'exchange_rates_cache';
  static const String _cacheTimestampKey = 'exchange_rates_timestamp';

  final http.Client _client;

  ExchangeRateService({http.Client? client})
      : _client = client ?? http.Client();

  /// Gibt true zurück wenn die gecachten Kurse noch keine 24h alt sind
  static Future<bool> isCacheValid() async {
    final prefs = await SharedPreferences.getInstance();
    final timestamp = prefs.getInt(_cacheTimestampKey);
    if (timestamp == null) return false;
    final cacheTime = DateTime.fromMillisecondsSinceEpoch(timestamp);
    return DateTime.now().difference(cacheTime).inHours < 24;
  }

  /// Wann wurden die Kurse zuletzt von der API geladen?
  static Future<DateTime?> lastUpdated() async {
    final prefs = await SharedPreferences.getInstance();
    final timestamp = prefs.getInt(_cacheTimestampKey);
    if (timestamp == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(timestamp);
  }

  Future<ExchangeRatesData> fetchRates(
    Map<String, double> fallbackRates, {
    bool offlineMode = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();

    // 1. Offline-Modus oder Cache noch gültig → Cache nehmen
    if (offlineMode || await isCacheValid()) {
      final cached = await _loadFromCache(prefs, fallbackRates);
      if (cached != null) return cached;
      // Offline aber kein Cache → Fallback
      if (offlineMode) return ExchangeRatesData.local(fallbackRates);
    }

    // 2. API aufrufen
    try {
      final uri = Uri.parse(_apiBase);
      final response = await _client
          .get(uri)
          .timeout(const Duration(seconds: 8));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        // Server-Fehler → Cache oder Fallback
        final cached = await _loadFromCache(prefs, fallbackRates);
        return cached ?? ExchangeRatesData.local(fallbackRates);
      }

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      // API gibt {"eur": {"usd": 1.085, "gbp": 0.856, ...}} zurück
      final rawRates = json['eur'] as Map<String, dynamic>? ?? {};

      // Kurse in EUR-Basis umrechnen (API liefert bereits EUR als Basis)
      final mergedRates = <String, double>{};
      var usedLocalFallback = false;

      for (final entry in fallbackRates.entries) {
        final key = entry.key.toLowerCase();
        final apiRate = rawRates[key];
        if (apiRate == null || (apiRate as num).toDouble() <= 0) {
          mergedRates[entry.key] = entry.value;
          usedLocalFallback = true;
        } else {
          mergedRates[entry.key] = (apiRate as num).toDouble();
        }
      }
      // EUR selbst immer 1.0
      mergedRates['EUR'] = 1.0;

      final now = DateTime.now().toUtc();

      // Im Cache speichern
      await prefs.setString(_cacheKey, jsonEncode(mergedRates));
      await prefs.setInt(_cacheTimestampKey, now.millisecondsSinceEpoch);

      return ExchangeRatesData(
        base: 'EUR',
        rates: Map.unmodifiable(mergedRates),
        updatedAt: now,
        source: 'Live API',
        isFallback: false,
        hasLocalFallbackValues: usedLocalFallback,
      );
    } catch (_) {
      // Netzwerkfehler → Cache oder Fallback
      final cached = await _loadFromCache(prefs, fallbackRates);
      return cached ?? ExchangeRatesData.local(fallbackRates);
    }
  }

  /// Liest gecachte Kurse aus SharedPreferences
  Future<ExchangeRatesData?> _loadFromCache(
    SharedPreferences prefs,
    Map<String, double> fallbackRates,
  ) async {
    final raw = prefs.getString(_cacheKey);
    final timestamp = prefs.getInt(_cacheTimestampKey);
    if (raw == null || timestamp == null) return null;

    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final rates = decoded.map((k, v) => MapEntry(k, (v as num).toDouble()));

      // Fehlende Währungen aus Fallback ergänzen
      for (final entry in fallbackRates.entries) {
        rates.putIfAbsent(entry.key, () => entry.value);
      }

      return ExchangeRatesData(
        base: 'EUR',
        rates: Map.unmodifiable(rates),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(timestamp),
        source: tr('Deutsch', 'Gecachte Kurse', 'Cached rates'),
        isFallback: false,
        hasLocalFallbackValues: false,
      );
    } catch (_) {
      return null;
    }
  }
}

// Hilfsfunktion (kopiert aus main.dart damit keine zirkuläre Abhängigkeit)
String tr(String language, String de, String en) =>
    language == 'Deutsch' ? de : en;

