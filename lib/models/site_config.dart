/// একটি ই-কমার্স সাইটের কনফিগারেশন (sites.json থেকে আসে)।
class SiteConfig {
  final String id;
  final String name;
  final String baseUrl;

  /// woocommerce | shopify | opencart | html_selectors | daraz | json_api | auto | generic
  final String adapter;
  final String? searchUrl;
  final Map<String, String> selectors;
  final Map<String, String> jsonMap;
  final List<String> categories;
  final bool enabled;
  final int priority;
  final String notes;
  final bool userAdded;

  const SiteConfig({
    required this.id,
    required this.name,
    required this.baseUrl,
    this.adapter = 'auto',
    this.searchUrl,
    this.selectors = const {},
    this.jsonMap = const {},
    this.categories = const ['general'],
    this.enabled = true,
    this.priority = 50,
    this.notes = '',
    this.userAdded = false,
  });

  String get host {
    try {
      return Uri.parse(baseUrl).host.replaceFirst('www.', '');
    } catch (_) {
      return baseUrl;
    }
  }

  bool fitsCategory(String? category) {
    if (category == null || category.isEmpty || category == 'general') return true;
    return categories.contains('general') || categories.contains(category);
  }

  SiteConfig copyWith({
    String? name,
    String? adapter,
    String? searchUrl,
    Map<String, String>? selectors,
    List<String>? categories,
    bool? enabled,
    int? priority,
    String? notes,
    bool? userAdded,
  }) =>
      SiteConfig(
        id: id,
        name: name ?? this.name,
        baseUrl: baseUrl,
        adapter: adapter ?? this.adapter,
        searchUrl: searchUrl ?? this.searchUrl,
        selectors: selectors ?? this.selectors,
        jsonMap: jsonMap,
        categories: categories ?? this.categories,
        enabled: enabled ?? this.enabled,
        priority: priority ?? this.priority,
        notes: notes ?? this.notes,
        userAdded: userAdded ?? this.userAdded,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'baseUrl': baseUrl,
        'adapter': adapter,
        if (searchUrl != null) 'searchUrl': searchUrl,
        if (selectors.isNotEmpty) 'selectors': selectors,
        if (jsonMap.isNotEmpty) 'jsonMap': jsonMap,
        'categories': categories,
        'enabled': enabled,
        'priority': priority,
        'notes': notes,
        if (userAdded) 'userAdded': true,
      };

  static Map<String, String> _strMap(dynamic v) {
    if (v is Map) {
      return v.map((k, val) => MapEntry(k.toString(), val.toString()));
    }
    return {};
  }

  factory SiteConfig.fromJson(Map<String, dynamic> j) {
    final base = (j['baseUrl'] ?? '').toString().replaceAll(RegExp(r'/+$'), '');
    return SiteConfig(
      id: (j['id'] ?? base).toString(),
      name: (j['name'] ?? base).toString(),
      baseUrl: base,
      adapter: (j['adapter'] ?? 'auto').toString(),
      searchUrl: j['searchUrl']?.toString(),
      selectors: _strMap(j['selectors']),
      jsonMap: _strMap(j['jsonMap']),
      categories: (j['categories'] is List)
          ? (j['categories'] as List).map((e) => e.toString()).toList()
          : const ['general'],
      enabled: j['enabled'] != false,
      priority: (j['priority'] as num?)?.toInt() ?? 50,
      notes: (j['notes'] ?? '').toString(),
      userAdded: j['userAdded'] == true,
    );
  }
}

/// সাইট কতটা ঠিকঠাক কাজ করছে তার হিসাব।
class SiteHealth {
  int successes;
  int failures;
  int consecutiveFailures;
  String? lastError;
  DateTime? lastOk;
  double avgMs;

  SiteHealth({
    this.successes = 0,
    this.failures = 0,
    this.consecutiveFailures = 0,
    this.lastError,
    this.lastOk,
    this.avgMs = 0,
  });

  bool get unhealthy => consecutiveFailures >= 3;
  bool get untested => successes == 0 && failures == 0;

  Map<String, dynamic> toJson() => {
        's': successes,
        'f': failures,
        'cf': consecutiveFailures,
        'e': lastError,
        'ok': lastOk?.toIso8601String(),
        'ms': avgMs,
      };

  factory SiteHealth.fromJson(Map<String, dynamic> j) => SiteHealth(
        successes: (j['s'] as num?)?.toInt() ?? 0,
        failures: (j['f'] as num?)?.toInt() ?? 0,
        consecutiveFailures: (j['cf'] as num?)?.toInt() ?? 0,
        lastError: j['e'] as String?,
        lastOk: j['ok'] != null ? DateTime.tryParse(j['ok'].toString()) : null,
        avgMs: (j['ms'] as num?)?.toDouble() ?? 0,
      );
}
