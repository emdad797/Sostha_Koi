/// ইউজার কী খুঁজছে — টেক্সট, লিংক বা ছবি থেকে তৈরি হয়।
class ProductQuery {
  /// 'text' | 'link' | 'photo'
  final String inputType;
  String rawText;
  String? sourceUrl;

  String? brand;
  String? model;
  String? variant;
  String? category;
  List<String> mustHave;
  List<String> exclude;
  List<String> searchQueries;

  double? referencePrice;
  String? referenceSite;
  String? referenceImage;

  bool newOnly;
  bool officialOnly;
  double? minBudget;
  double? maxBudget;

  bool aiUsed;
  bool prepared;

  ProductQuery({
    required this.inputType,
    this.rawText = '',
    this.sourceUrl,
    this.brand,
    this.model,
    this.variant,
    this.category,
    List<String>? mustHave,
    List<String>? exclude,
    List<String>? searchQueries,
    this.referencePrice,
    this.referenceSite,
    this.referenceImage,
    this.newOnly = true,
    this.officialOnly = false,
    this.minBudget,
    this.maxBudget,
    this.aiUsed = false,
    this.prepared = false,
  })  : mustHave = mustHave ?? [],
        exclude = exclude ?? [],
        searchQueries = searchQueries ?? [];

  /// যে লেখাটা দিয়ে আসলে সার্চ হবে।
  String get primaryQuery {
    if (searchQueries.isNotEmpty && searchQueries.first.trim().isNotEmpty) {
      return searchQueries.first.trim();
    }
    return rawText.trim();
  }

  /// দেখানোর জন্য নাম।
  String get displayName => rawText.trim().isNotEmpty ? rawText.trim() : (sourceUrl ?? '');

  String get cacheKey =>
      '${primaryQuery.toLowerCase()}|$newOnly|$officialOnly|$minBudget|$maxBudget';
}
