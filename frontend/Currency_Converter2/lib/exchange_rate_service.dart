import 'dart:convert';

import 'package:http/http.dart' as http;

import 'exchange_rate_model.dart';

class ExchangeRateService {
  static const String _baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:3000',
  );

  final http.Client _client;

  ExchangeRateService({http.Client? client})
    : _client = client ?? http.Client();

  Future<ExchangeRatesData> fetchRates(
    Map<String, double> fallbackRates,
  ) async {
    try {
      final uri = Uri.parse('$_baseUrl/rates');
      final response = await _client
          .get(uri)
          .timeout(const Duration(seconds: 5));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return ExchangeRatesData.local(fallbackRates);
      }

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final remoteRates = _readRates(json['rates']);
      final mergedRates = <String, double>{};
      var usedLocalFallback = false;

      for (final entry in fallbackRates.entries) {
        final remoteRate = remoteRates[entry.key.toUpperCase()];
        if (remoteRate == null || remoteRate <= 0) {
          mergedRates[entry.key] = entry.value;
          usedLocalFallback = true;
        } else {
          mergedRates[entry.key] = remoteRate;
        }
      }

      return ExchangeRatesData(
        base: (json['base'] as String? ?? 'EUR').toUpperCase(),
        rates: Map.unmodifiable(mergedRates),
        updatedAt:
            DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
            DateTime.now().toUtc(),
        source: json['source'] as String? ?? 'Backend',
        isFallback: false,
        hasLocalFallbackValues: usedLocalFallback,
      );
    } catch (_) {
      return ExchangeRatesData.local(fallbackRates);
    }
  }

  Map<String, double> _readRates(Object? rawRates) {
    if (rawRates is! Map<String, dynamic>) {
      return const {};
    }

    final rates = <String, double>{};
    for (final entry in rawRates.entries) {
      final value = entry.value;
      if (value is num) {
        rates[entry.key.toUpperCase()] = value.toDouble();
      }
    }

    return rates;
  }
}
