// Model data sesuai kontrak REST /api/v1. null = tidak diketahui; 0 = diketahui nol.

int? _i(dynamic v) => v == null ? null : (v as num).toInt();
double? _d(dynamic v) => v == null ? null : (v as num).toDouble();
bool? _b(dynamic v) => v as bool?;
List<T> _list<T>(dynamic v, T Function(Map<String, dynamic>) f) =>
    (v as List? ?? const []).map((e) => f(e as Map<String, dynamic>)).toList();

class User {
  final String id, email, name;
  final bool hasPassword;
  final String? googleEmail;
  User.fromJson(Map<String, dynamic> j)
      : id = j['id'],
        email = j['email'],
        name = j['name'],
        hasPassword = j['has_password'] != false,
        googleEmail = j['google_email'];
}

class Store {
  final String id, name, timezone;
  final int bufferPercent;
  final bool onboardingDone;
  final bool showRevenue;
  final String? photoUrl;
  Store.fromJson(Map<String, dynamic> j)
      : id = j['id'],
        name = j['name'],
        timezone = j['timezone'],
        bufferPercent = _i(j['buffer_percent']) ?? 0,
        onboardingDone = j['onboarding_done'] == true,
        showRevenue = j['show_revenue'] == true,
        photoUrl = j['photo_url'];
  bool get isSimulation => name.toLowerCase().contains('simulasi');
}

class Alias {
  final String id, menuId, alias;
  Alias.fromJson(Map<String, dynamic> j)
      : id = j['id'],
        menuId = j['menu_id'],
        alias = j['alias'];
}

class MenuCategory {
  final String id, name;
  final int sortOrder, menuCount;
  MenuCategory.fromJson(Map<String, dynamic> j)
      : id = j['id'],
        name = j['name'],
        sortOrder = _i(j['sort_order']) ?? 0,
        menuCount = _i(j['menu_count']) ?? 0;
}

class Menu {
  final String id, name, unit;
  final String? categoryId, categoryName, photoUrl;
  final int? priceIdr, costIdr, capacity;
  final bool active;
  final int recordCount;
  final List<Alias> aliases;
  Menu.fromJson(Map<String, dynamic> j)
      : id = j['id'],
        name = j['name'],
        unit = j['unit'] ?? 'porsi',
        priceIdr = _i(j['price_idr']),
        costIdr = _i(j['cost_per_portion_idr']),
        capacity = _i(j['capacity']),
        active = j['active'] == true,
        recordCount = _i(j['record_count']) ?? 0,
        categoryId = j['category_id'],
        categoryName = j['category_name'],
        photoUrl = j['photo_url'],
        aliases = _list(j['aliases'], Alias.fromJson);
}

class DailyRecord {
  final String id, menuId, menuName, businessDate, source;
  final int? produced, sold, wasted, unsold, remaining;
  final bool? stockout;
  final bool isClosed;
  final String? note;
  DailyRecord.fromJson(Map<String, dynamic> j)
      : id = j['id'],
        menuId = j['menu_id'],
        menuName = j['menu_name'],
        businessDate = j['business_date'],
        source = j['source'],
        produced = _i(j['produced']),
        sold = _i(j['sold']),
        wasted = _i(j['wasted']),
        unsold = _i(j['unsold']),
        remaining = _i(j['remaining_non_wasted']),
        stockout = _b(j['stockout']),
        isClosed = j['is_closed'] == true,
        note = j['note'];
}

/// Isian rekap yang dapat diubah (form).
class RecordInput {
  String menuId, businessDate;
  int? produced, sold, wasted;
  bool? stockout;
  bool isClosed;
  String? note;
  RecordInput({required this.menuId, required this.businessDate, this.produced, this.sold, this.wasted, this.stockout, this.isClosed = false, this.note});
  factory RecordInput.from(DailyRecord r) => RecordInput(
      menuId: r.menuId, businessDate: r.businessDate, produced: r.produced, sold: r.sold, wasted: r.wasted, stockout: r.stockout, isClosed: r.isClosed, note: r.note);
  bool get isBlank => produced == null && sold == null && wasted == null && stockout == null && !isClosed && (note == null || note!.isEmpty);
  Map<String, dynamic> toJson() => {
        'menu_id': menuId,
        'business_date': businessDate,
        'produced': produced,
        'sold': sold,
        'wasted': wasted,
        'stockout': stockout,
        'is_closed': isClosed,
        'note': (note == null || note!.trim().isEmpty) ? null : note!.trim(),
      };
}

class UsedValue {
  final String date;
  final int sold;
  final bool stockout;
  UsedValue.fromJson(Map<String, dynamic> j)
      : date = j['date'],
        sold = _i(j['sold'])!,
        stockout = j['stockout'] == true;
}

/// Hari kerja terbaru yang dibandingkan dengan pola normalnya (koreksi tren stat-v2).
class TrendDay {
  final String date;
  final int sold;
  final double expected, ratio;
  TrendDay.fromJson(Map<String, dynamic> j)
      : date = j['date'],
        sold = _i(j['sold'])!,
        expected = _d(j['expected']) ?? 0,
        ratio = _d(j['ratio']) ?? 0;
}

class Rationale {
  final String method, summary, windowFrom, windowTo, weekday, formula;
  final int validDays, neededDays, observationsUsed, bufferPercent, bufferPortions, stockoutDays, excludedStockoutDays, unknownStockoutDays, closedDays, noInputDays;
  final double? estimate, mean, baseEstimate, trendFactor;
  final int? trendPercent;
  final bool trendApplied;
  final List<TrendDay> trendDays;
  final int? min, max, capacity;
  final List<UsedValue> valuesUsed;
  final List<String> warnings;
  Rationale.fromJson(Map<String, dynamic> j)
      : method = j['method'] ?? '',
        summary = j['summary'] ?? '',
        windowFrom = j['window_from'] ?? '',
        windowTo = j['window_to'] ?? '',
        weekday = j['weekday'] ?? '',
        formula = j['formula'] ?? '',
        validDays = _i(j['valid_days']) ?? 0,
        neededDays = _i(j['needed_days']) ?? 0,
        observationsUsed = _i(j['observations_used']) ?? 0,
        bufferPercent = _i(j['buffer_percent']) ?? 0,
        bufferPortions = _i(j['buffer_portions']) ?? 0,
        stockoutDays = _i(j['stockout_days']) ?? 0,
        excludedStockoutDays = _i(j['excluded_stockout_days']) ?? 0,
        unknownStockoutDays = _i(j['unknown_stockout_days']) ?? 0,
        closedDays = _i(j['closed_days']) ?? 0,
        noInputDays = _i(j['no_input_days']) ?? 0,
        baseEstimate = _d(j['base_estimate']),
        trendFactor = _d(j['trend_factor']),
        trendPercent = _i(j['trend_percent']),
        trendApplied = j['trend_applied'] == true,
        trendDays = _list(j['trend_days'], TrendDay.fromJson),
        estimate = _d(j['estimate']),
        mean = _d(j['mean']),
        min = _i(j['min']),
        max = _i(j['max']),
        capacity = _i(j['capacity']),
        valuesUsed = _list(j['values_used'], UsedValue.fromJson),
        warnings = (j['warnings'] as List? ?? const []).cast<String>();
}

class Actual {
  final int? produced, sold, wasted;
  final bool? stockout;
  final bool isClosed;
  Actual.fromJson(Map<String, dynamic> j)
      : produced = _i(j['produced']),
        sold = _i(j['sold']),
        wasted = _i(j['wasted']),
        stockout = _b(j['stockout']),
        isClosed = j['is_closed'] == true;
}

class Recommendation {
  final String id, menuId, menuName, targetDate, method;
  final String? categoryId, categoryName;
  final int? recommended, finalQuantity;
  final bool overridden;
  final String? overrideReason;
  final Rationale rationale;
  final Actual? actual;
  Recommendation.fromJson(Map<String, dynamic> j)
      : id = j['id'],
        menuId = j['menu_id'],
        menuName = j['menu_name'],
        categoryId = j['category_id'],
        categoryName = j['category_name'],
        targetDate = j['target_date'],
        method = j['method'],
        recommended = _i(j['recommended']),
        finalQuantity = _i(j['final_quantity']),
        overridden = j['overridden'] == true,
        overrideReason = j['override_reason'],
        rationale = Rationale.fromJson(j['rationale'] as Map<String, dynamic>),
        actual = j['actual'] == null ? null : Actual.fromJson(j['actual']);
  bool get isCold => method == 'cold_start';
  bool get decided => finalQuantity != null;
}

class Totals {
  final int records, produced, producedKnown, sold, soldKnown, wasted, wastedKnown, unsold, unsoldKnown, stockoutDays, stockoutKnown, closedDays;
  final double? wasteRate, sellThrough;
  final int? wasteCostIdr, revenueIdr;
  Totals.fromJson(Map<String, dynamic> j)
      : records = _i(j['records']) ?? 0,
        produced = _i(j['produced']) ?? 0,
        producedKnown = _i(j['produced_known']) ?? 0,
        sold = _i(j['sold']) ?? 0,
        soldKnown = _i(j['sold_known']) ?? 0,
        wasted = _i(j['wasted']) ?? 0,
        wastedKnown = _i(j['wasted_known']) ?? 0,
        unsold = _i(j['unsold']) ?? 0,
        unsoldKnown = _i(j['unsold_known']) ?? 0,
        stockoutDays = _i(j['stockout_days']) ?? 0,
        stockoutKnown = _i(j['stockout_known']) ?? 0,
        closedDays = _i(j['closed_days']) ?? 0,
        wasteRate = _d(j['waste_rate']),
        sellThrough = _d(j['sell_through']),
        wasteCostIdr = _i(j['waste_cost_idr']),
        revenueIdr = _i(j['revenue_idr']);
}

class DayPoint {
  final String date;
  final int? produced, sold, wasted, unsold;
  final int stockoutMenus;
  DayPoint.fromJson(Map<String, dynamic> j)
      : date = j['date'],
        produced = _i(j['produced']),
        sold = _i(j['sold']),
        wasted = _i(j['wasted']),
        unsold = _i(j['unsold']),
        stockoutMenus = _i(j['stockout_menus']) ?? 0;
  DayPoint.empty(this.date)
      : produced = null,
        sold = null,
        wasted = null,
        unsold = null,
        stockoutMenus = 0;

  /// Sisa tidak terjual yang masih layak (tidak terjual − terbuang), bila keduanya tercatat.
  int? get remaining => unsold != null && wasted != null ? (unsold! - wasted!).clamp(0, 1 << 30) : null;
}

class MenuTotals {
  final String menuId, menuName;
  final Totals t;
  MenuTotals.fromJson(Map<String, dynamic> j)
      : menuId = j['menu_id'],
        menuName = j['menu_name'],
        t = Totals.fromJson(j);
}

class Summary {
  final Totals totals;
  final List<DayPoint> series;
  final List<MenuTotals> perMenu;
  final int recordsEver, daysWithData, planCompared, planOverridden;
  final double? planMae;
  Summary.fromJson(Map<String, dynamic> j)
      : totals = Totals.fromJson(j['totals']),
        series = _list(j['series'], DayPoint.fromJson),
        perMenu = _list(j['per_menu'], MenuTotals.fromJson),
        recordsEver = _i(j['records_ever']) ?? 0,
        daysWithData = _i(j['days_with_data']) ?? 0,
        planCompared = _i(j['plan']['compared']) ?? 0,
        planOverridden = _i(j['plan']['overridden']) ?? 0,
        planMae = _d(j['plan']['mae_plan_vs_sold']);
}

class ExistingSnapshot {
  final int? produced, sold, wasted;
  final bool? stockout;
  final bool isClosed;
  const ExistingSnapshot({this.produced, this.sold, this.wasted, this.stockout, this.isClosed = false});
  ExistingSnapshot.fromJson(Map<String, dynamic> j)
      : produced = _i(j['produced']),
        sold = _i(j['sold']),
        wasted = _i(j['wasted']),
        stockout = _b(j['stockout']),
        isClosed = j['is_closed'] == true;
}

class DraftRow {
  final int index;
  final String rawText;
  final String? menuText;
  final List<String> issues;
  final bool needsReview, duplicate, duplicateChanged;
  final String? origMenuId, origDate;
  final ExistingSnapshot? existingRecord;
  /// Halaman/foto asal baris (mulai 1).
  final int page;
  // dapat diedit penjual
  String? businessDate, menuId;
  int? sold, produced, wasted;
  bool? stockout;
  bool include;
  /// Saran menu baru dari AI (menu belum terdaftar) + apakah penjual memilih membuatnya.
  final NewMenuSuggestion? newMenu;
  bool createNew;
  DraftRow.fromJson(Map<String, dynamic> j)
      : index = _i(j['index'])!,
        rawText = j['raw_text'] ?? '',
        menuText = j['menu_text'],
        issues = (j['issues'] as List? ?? const []).cast<String>(),
        needsReview = j['needs_review'] == true,
        duplicate = j['duplicate'] == true,
        duplicateChanged = j['duplicate_changed'] == true,
        origMenuId = j['menu_id'],
        origDate = j['business_date'],
        existingRecord = j['existing_record'] == null ? null : ExistingSnapshot.fromJson(j['existing_record']),
        page = _i(j['page']) ?? 1,
        businessDate = j['business_date'],
        menuId = j['menu_id'],
        sold = _i(j['sold']),
        produced = _i(j['produced']),
        wasted = _i(j['wasted']),
        stockout = _b(j['stockout']),
        include = !(j['duplicate'] == true && j['existing_record'] != null && j['duplicate_changed'] != true),
        newMenu = j['new_menu'] == null ? null : NewMenuSuggestion.fromJson(j['new_menu']),
        createNew = j['new_menu'] != null && j['menu_id'] == null;

  bool get isSameMenuAndDate => duplicate && !createNew && origMenuId != null && menuId == origMenuId && businessDate == origDate;
  bool get isSameAsExisting {
    final e = existingRecord;
    if (!isSameMenuAndDate || e == null) return false;
    return produced == e.produced && sold == e.sold && wasted == e.wasted && stockout == e.stockout && !e.isClosed;
  }

  bool get isChangedDuplicate => isSameMenuAndDate && !isSameAsExisting;
}

class LedgerScan {
  final String id, status, provider;
  final String? errorMessage;
  final List<DraftRow> rows;
  final int? durationMs;
  final bool hasImage;
  final String createdAt;
  /// Scan multi-halaman: jumlah foto, yang sudah dibaca AI, dan halaman yang gagal.
  final int pageCount, pagesDone;
  final List<String> pageErrors;
  LedgerScan.fromJson(Map<String, dynamic> j)
      : id = j['id'],
        status = j['status'],
        provider = j['provider'] ?? '',
        errorMessage = j['error_message'],
        rows = _list(j['rows'], DraftRow.fromJson),
        durationMs = _i(j['duration_ms']),
        hasImage = j['has_image'] == true,
        createdAt = j['created_at'],
        pageCount = _i(j['page_count']) ?? 1,
        pagesDone = _i(j['pages_done']) ?? 0,
        pageErrors = (j['page_errors'] as List? ?? const []).cast<String>();
}

/// Menu belum terdaftar yang akan dibuat otomatis, dengan kategori saran AI (boleh diubah).
class NewMenuSuggestion {
  final String name;
  String category;
  final bool categoryExists;
  NewMenuSuggestion.fromJson(Map<String, dynamic> j)
      : name = j['name'] ?? '',
        category = j['category'] ?? '',
        categoryExists = j['category_exists'] == true;
  Map<String, dynamic> toJson() => {'name': name, 'category': category};
}

class PreviewRow {
  final int rowNumber;
  final String menuName;
  final bool newMenu;
  final Map<String, dynamic>? parsed;
  final List<String> errors;
  final bool duplicate, duplicateChanged;
  final ExistingSnapshot? existingRecord;
  final Map<String, dynamic> raw;
  PreviewRow.fromJson(Map<String, dynamic> j)
      : rowNumber = _i(j['row_number'])!,
        menuName = j['menu_name'] ?? '',
        newMenu = j['new_menu'] == true,
        parsed = j['parsed'],
        raw = (j['raw'] as Map?)?.cast<String, dynamic>() ?? {},
        errors = (j['errors'] as List? ?? const []).map((e) => '${e['message']}').toList(),
        duplicate = j['duplicate'] == true,
        duplicateChanged = j['duplicate_changed'] == true,
        existingRecord = j['existing_record'] == null ? null : ExistingSnapshot.fromJson(j['existing_record']);
}

class Preview {
  final String importId, filename;
  final List<String> unknownMenus, missingFields, autoMapped;
  final List<NewMenuSuggestion> newMenus;
  final Map<String, String> mapping;
  final String aiSource;
  final List<PreviewRow> rows;
  final int total, valid, invalid, duplicates, duplicatesChanged, duplicatesSame;
  Preview.fromJson(Map<String, dynamic> j)
      : importId = j['import_id'],
        filename = j['filename'] ?? '',
        unknownMenus = (j['unknown_menus'] as List? ?? const []).cast<String>(),
        missingFields = (j['missing_fields'] as List? ?? const []).cast<String>(),
        autoMapped = (j['auto_mapped'] as List? ?? const []).cast<String>(),
        newMenus = _list(j['new_menus'], NewMenuSuggestion.fromJson),
        mapping = ((j['mapping'] as Map?) ?? const {}).map((k, v) => MapEntry('$k', '$v')),
        aiSource = j['ai_source'] ?? '',
        rows = _list(j['rows'], PreviewRow.fromJson),
        total = _i(j['summary']['total']) ?? 0,
        valid = _i(j['summary']['valid']) ?? 0,
        invalid = _i(j['summary']['invalid']) ?? 0,
        duplicates = _i(j['summary']['duplicates']) ?? 0,
        duplicatesChanged = _i(j['summary']['duplicates_changed']) ?? 0,
        duplicatesSame = _i(j['summary']['duplicates_same']) ?? 0;
}
