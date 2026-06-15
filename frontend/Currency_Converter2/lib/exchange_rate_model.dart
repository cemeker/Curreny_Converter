final DateTime kLocalRatesUpdatedAt = DateTime.utc(2026, 6, 15);

class ExchangeRatesData {
  final String base;
  final Map<String, double> rates;
  final DateTime updatedAt;
  final String source;
  final bool isFallback;
  final bool hasLocalFallbackValues;

  const ExchangeRatesData({
    required this.base,
    required this.rates,
    required this.updatedAt,
    required this.source,
    required this.isFallback,
    required this.hasLocalFallbackValues,
  });

  factory ExchangeRatesData.local(Map<String, double> fallbackRates) {
    return ExchangeRatesData(
      base: 'EUR',
      rates: Map.unmodifiable(fallbackRates),
      updatedAt: kLocalRatesUpdatedAt,
      source: 'Lokale Kurse',
      isFallback: true,
      hasLocalFallbackValues: true,
    );
  }

  double rate(String currency) {
    return rates[currency.toUpperCase()] ?? 0;
  }

  double pairRate(String from, String to) {
    final fromRate = rate(from);
    final toRate = rate(to);

    if (fromRate == 0 || toRate == 0) {
      return 0;
    }

    return toRate / fromRate;
  }

  double convert(double amount, String from, String to) {
    return amount * pairRate(from, to);
  }
}
