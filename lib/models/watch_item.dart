class PricePoint {
  final DateTime at;
  final double price;
  final String site;
  final String url;

  PricePoint({required this.at, required this.price, required this.site, required this.url});

  Map<String, dynamic> toJson() =>
      {'at': at.toIso8601String(), 'price': price, 'site': site, 'url': url};

  factory PricePoint.fromJson(Map<String, dynamic> j) => PricePoint(
        at: DateTime.tryParse((j['at'] ?? '').toString()) ?? DateTime.now(),
        price: (j['price'] as num?)?.toDouble() ?? 0,
        site: (j['site'] ?? '').toString(),
        url: (j['url'] ?? '').toString(),
      );
}

/// ওয়াচলিস্টে রাখা পণ্য।
class WatchItem {
  final String id;
  String query;
  String title;
  double? targetPrice;
  List<PricePoint> history;

  WatchItem({
    required this.id,
    required this.query,
    required this.title,
    this.targetPrice,
    List<PricePoint>? history,
  }) : history = history ?? [];

  PricePoint? get latest => history.isEmpty ? null : history.last;

  double? get lowestEver {
    if (history.isEmpty) return null;
    return history.map((p) => p.price).reduce((a, b) => a < b ? a : b);
  }

  bool get targetReached {
    final t = targetPrice, l = latest;
    return t != null && l != null && l.price <= t;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'query': query,
        'title': title,
        'targetPrice': targetPrice,
        'history': history.map((h) => h.toJson()).toList(),
      };

  factory WatchItem.fromJson(Map<String, dynamic> j) => WatchItem(
        id: (j['id'] ?? '').toString(),
        query: (j['query'] ?? '').toString(),
        title: (j['title'] ?? '').toString(),
        targetPrice: (j['targetPrice'] as num?)?.toDouble(),
        history: (j['history'] is List)
            ? (j['history'] as List)
                .whereType<Map>()
                .map((e) => PricePoint.fromJson(Map<String, dynamic>.from(e)))
                .toList()
            : [],
      );
}

/// সার্চ হিস্ট্রির একটি এন্ট্রি।
class HistoryEntry {
  final String query;
  final String inputType;
  final DateTime at;
  final double? cheapestPrice;
  final String? cheapestSite;
  final String? cheapestUrl;

  HistoryEntry({
    required this.query,
    required this.inputType,
    required this.at,
    this.cheapestPrice,
    this.cheapestSite,
    this.cheapestUrl,
  });

  Map<String, dynamic> toJson() => {
        'q': query,
        't': inputType,
        'at': at.toIso8601String(),
        'p': cheapestPrice,
        's': cheapestSite,
        'u': cheapestUrl,
      };

  factory HistoryEntry.fromJson(Map<String, dynamic> j) => HistoryEntry(
        query: (j['q'] ?? '').toString(),
        inputType: (j['t'] ?? 'text').toString(),
        at: DateTime.tryParse((j['at'] ?? '').toString()) ?? DateTime.now(),
        cheapestPrice: (j['p'] as num?)?.toDouble(),
        cheapestSite: j['s'] as String?,
        cheapestUrl: j['u'] as String?,
      );
}
