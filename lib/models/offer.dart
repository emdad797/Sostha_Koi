/// একটি দোকানের একটি অফার (একটি পণ্যের দাম ও লিংক)।
enum MatchGroup { exact, similar, irrelevant }

class Offer {
  final String siteId;
  final String siteName;
  final String title;
  final String url;
  final double? price;
  final double? oldPrice;
  final bool inStock;
  final bool isRange;
  final String? imageUrl;

  /// 'registry' | 'web' | 'shopping' | 'ai_deep' | 'reference'
  final String source;

  double matchScore;
  MatchGroup group;
  bool aiVerified;
  String? aiReason;
  bool suspicious;

  Offer({
    required this.siteId,
    required this.siteName,
    required this.title,
    required this.url,
    this.price,
    this.oldPrice,
    this.inStock = true,
    this.isRange = false,
    this.imageUrl,
    this.source = 'registry',
    this.matchScore = 0,
    this.group = MatchGroup.irrelevant,
    this.aiVerified = false,
    this.aiReason,
    this.suspicious = false,
  });

  int? get discountPercent {
    final p = price, o = oldPrice;
    if (p == null || o == null || o <= p || o <= 0) return null;
    return (((o - p) / o) * 100).round();
  }

  bool get hasPrice => price != null && price! > 0;

  Map<String, dynamic> toJson() => {
        'siteId': siteId,
        'siteName': siteName,
        'title': title,
        'url': url,
        'price': price,
        'oldPrice': oldPrice,
        'inStock': inStock,
        'isRange': isRange,
        'imageUrl': imageUrl,
        'source': source,
        'matchScore': matchScore,
        'group': group.name,
        'aiVerified': aiVerified,
        'aiReason': aiReason,
        'suspicious': suspicious,
      };

  factory Offer.fromJson(Map<String, dynamic> j) => Offer(
        siteId: (j['siteId'] ?? '').toString(),
        siteName: (j['siteName'] ?? '').toString(),
        title: (j['title'] ?? '').toString(),
        url: (j['url'] ?? '').toString(),
        price: (j['price'] as num?)?.toDouble(),
        oldPrice: (j['oldPrice'] as num?)?.toDouble(),
        inStock: j['inStock'] != false,
        isRange: j['isRange'] == true,
        imageUrl: j['imageUrl'] as String?,
        source: (j['source'] ?? 'registry').toString(),
        matchScore: (j['matchScore'] as num?)?.toDouble() ?? 0,
        group: MatchGroup.values.firstWhere(
          (g) => g.name == j['group'],
          orElse: () => MatchGroup.irrelevant,
        ),
        aiVerified: j['aiVerified'] == true,
        aiReason: j['aiReason'] as String?,
        suspicious: j['suspicious'] == true,
      );
}
