import 'offer.dart';

/// চলমান সার্চের অবস্থা — রেজাল্ট স্ক্রিনে লাইভ দেখানো হয়।
class SearchProgress {
  int total = 0;
  int done = 0;

  /// এখন কোন ধাপে আছে (অনুবাদ-কী, যেমন 'stage_sites')।
  String stage = 'stage_prepare';
  final List<Offer> offers = [];
  final List<Offer> aiDeepOffers = [];
  final Map<String, String> errors = {};
  Offer? cheapest;
  Offer? secondCheapest;
  double? median;
  String? verdict;
  bool aiUsed = false;
  bool finished = false;
  String? fatalError;
  DateTime startedAt = DateTime.now();

  double get fraction => total == 0 ? 0 : (done / total).clamp(0, 1).toDouble();
}
