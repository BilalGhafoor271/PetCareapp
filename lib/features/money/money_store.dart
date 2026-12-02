import '../../data/app_services.dart';
import '../../data/repo.dart';

/// Expense categories (content.json EXP_CATS keys): vet (shown as "Health care"), meds, food, insurance, grooming, other.
class Expense {
  Expense({
    required this.id,
    required this.petId,
    required this.label,
    required this.amount,
    required this.category,
    required this.date,
    this.note = '',
    this.receiptPath,
  });

  final String id;
  String petId;
  String label;
  double amount;
  String category;
  DateTime date;
  String note;
  String? receiptPath; // local photo path (image_picker)

  Map<String, dynamic> toJson() => {
        'id': id,
        'petId': petId,
        'label': label,
        'amount': amount,
        'category': category,
        'date': isoDate(date),
        'note': note,
        'receiptPath': receiptPath,
      };

  factory Expense.fromJson(Map<String, dynamic> j) => Expense(
        id: j['id'],
        petId: j['petId'] ?? '',
        label: j['label'] ?? '',
        amount: (j['amount'] as num?)?.toDouble() ?? 0,
        category: j['category'] ?? 'other',
        date: parseIso(j['date'] ?? ''),
        note: j['note'] ?? '',
        receiptPath: j['receiptPath'],
      );
}

/// One emergency fund movement (amount > 0 deposit, < 0 withdrawal).
class FundTx {
  FundTx({required this.id, required this.amount, required this.date, this.note = ''});
  final String id;
  final double amount;
  final DateTime date;
  final String note;

  bool get isDeposit => amount >= 0;

  Map<String, dynamic> toJson() => {'id': id, 'amount': amount, 'date': date.toIso8601String(), 'note': note};
  factory FundTx.fromJson(Map<String, dynamic> j) =>
      FundTx(id: j['id'], amount: (j['amount'] as num?)?.toDouble() ?? 0, date: parseIso(j['date'] ?? ''), note: j['note'] ?? '');
}

/// Spending, budgets and the emergency fund.
class MoneyStore extends Repo {
  @override
  String get storeKey => 'money';

  final List<Expense> expenses = [];
  final List<FundTx> fundHistory = [];

  /// Total monthly budget (null = not set).
  double? monthlyBudget;

  /// Optional per-category monthly budgets (EXP_CATS key -> amount).
  final Map<String, double> categoryBudgets = {};

  double? fundGoal;

  /// Optional weekly auto-save amount (demo: shown as a plan, added by the user).
  double? fundWeekly;

  // ------------------------------------------------------------------ expenses

  /// Newest first, optionally for one pet.
  List<Expense> expensesFor({String? petId}) {
    final l = expenses.where((e) => petId == null || e.petId == petId).toList()..sort((a, b) => b.date.compareTo(a.date));
    return l;
  }

  Expense? expense(String? id) => id == null ? null : expenses.where((e) => e.id == id).firstOrNull;

  /// Add a new expense or save changes to an existing one.
  void saveExpense(Expense e) {
    if (!expenses.any((x) => x.id == e.id)) expenses.add(e);
    save();
  }

  void deleteExpense(String id) {
    expenses.removeWhere((e) => e.id == id);
    save();
  }

  double spentInMonth(int year, int month, {String? petId}) => expenses
      .where((e) => e.date.year == year && e.date.month == month && (petId == null || e.petId == petId))
      .fold(0.0, (a, b) => a + b.amount);

  double spentThisMonth({String? petId}) {
    final n = DateTime.now();
    return spentInMonth(n.year, n.month, petId: petId);
  }

  /// Totals for the last [n] months, oldest first (the last entry is this month).
  List<(DateTime, double)> lastMonths(int n, {String? petId}) {
    final now = DateTime.now();
    return [
      for (var i = n - 1; i >= 0; i--)
        () {
          final m = DateTime(now.year, now.month - i, 1);
          return (m, spentInMonth(m.year, m.month, petId: petId));
        }(),
    ];
  }

  /// Average monthly spend over the last [months] months (months with no data still count).
  double averageMonthly({String? petId, int months = 6}) {
    final l = lastMonths(months, petId: petId);
    return l.fold(0.0, (a, b) => a + b.$2) / months;
  }

  /// This month's spend per EXP_CATS key.
  Map<String, double> byCategoryThisMonth({String? petId}) {
    final n = DateTime.now();
    final out = <String, double>{};
    for (final e in expenses) {
      if (e.date.year == n.year && e.date.month == n.month && (petId == null || e.petId == petId)) {
        out[e.category] = (out[e.category] ?? 0) + e.amount;
      }
    }
    return out;
  }

  // ------------------------------------------------------------------ budgets

  void setBudget(double? total, Map<String, double> perCategory) {
    monthlyBudget = (total == null || total <= 0) ? null : total;
    categoryBudgets
      ..clear()
      ..addEntries(perCategory.entries.where((e) => e.value > 0));
    save();
  }

  // ------------------------------------------------------------------ emergency fund

  double get fundBalance => fundHistory.fold(0.0, (a, b) => a + b.amount);

  /// 0..1 progress towards the goal (0 when no goal).
  double get fundProgress => (fundGoal == null || fundGoal! <= 0) ? 0 : (fundBalance / fundGoal!).clamp(0, 1).toDouble();

  void fundDeposit(double amount, {String note = 'Added'}) {
    if (amount <= 0) return;
    fundHistory.add(FundTx(id: newId('f'), amount: amount, date: DateTime.now(), note: note));
    save();
  }

  /// Takes money out (never below zero). Returns the amount actually taken.
  double fundWithdraw(double amount, {String note = 'Used'}) {
    final take = amount.clamp(0, fundBalance).toDouble();
    if (take <= 0) return 0;
    fundHistory.add(FundTx(id: newId('f'), amount: -take, date: DateTime.now(), note: note));
    save();
    return take;
  }

  void setFundGoal(double? goal) {
    fundGoal = (goal == null || goal <= 0) ? null : goal;
    save();
  }

  void setFundWeekly(double? amount) {
    fundWeekly = (amount == null || amount <= 0) ? null : amount;
    save();
  }

  /// Newest first.
  List<FundTx> get fundTimeline => [...fundHistory]..sort((a, b) => b.date.compareTo(a.date));

  // ------------------------------------------------------------------ Repo

  @override
  void clear() {
    expenses.clear();
    fundHistory.clear();
    categoryBudgets.clear();
    monthlyBudget = null;
    fundGoal = null;
    fundWeekly = null;
  }

  @override
  Map<String, dynamic> toJson() => {
        'expenses': expenses.map((e) => e.toJson()).toList(),
        'fund': fundHistory.map((e) => e.toJson()).toList(),
        'monthlyBudget': monthlyBudget,
        'categoryBudgets': categoryBudgets,
        'fundGoal': fundGoal,
        'fundWeekly': fundWeekly,
      };

  @override
  void fromJson(Map<String, dynamic> j) {
    Map<String, dynamic> m(Object? e) => (e as Map).cast<String, dynamic>();
    expenses.addAll(((j['expenses'] as List?) ?? []).map((e) => Expense.fromJson(m(e))));
    fundHistory.addAll(((j['fund'] as List?) ?? []).map((e) => FundTx.fromJson(m(e))));
    monthlyBudget = (j['monthlyBudget'] as num?)?.toDouble();
    ((j['categoryBudgets'] as Map?) ?? {}).forEach((k, v) => categoryBudgets['$k'] = (v as num).toDouble());
    fundGoal = (j['fundGoal'] as num?)?.toDouble();
    fundWeekly = (j['fundWeekly'] as num?)?.toDouble();
  }

  /// Demo: six months of spending for Milo and Miso (matches the design's chart:
  /// ~180, 120, 240, 160, 210 and 142.40 this month), a $200 budget and a $640 fund towards $1,500.
  @override
  void seedDemo(Object services) {
    final s = services as AppServices;
    final pets = s.pets.pets;
    final milo = pets.where((p) => p.species == 'dog').firstOrNull?.id ?? (pets.isNotEmpty ? pets.first.id : 'p_milo');
    final miso = pets.where((p) => p.species == 'cat').firstOrNull?.id ?? (pets.length > 1 ? pets[1].id : milo);
    final f = s.region.factor, step = s.region.step;
    double k(double usd) => f == 1 ? usd : (usd * f / step).round() * step;

    final now = DateTime.now();
    DateTime day(int monthsBack, int d) {
      final first = DateTime(now.year, now.month - monthsBack, 1);
      final last = DateTime(first.year, first.month + 1, 0).day;
      var dd = d.clamp(1, last);
      if (monthsBack == 0) dd = dd.clamp(1, now.day);
      return DateTime(first.year, first.month, dd);
    }

    var n = 0;
    void add(String pet, int back, int d, String label, double usd, String cat, {String note = ''}) =>
        expenses.add(Expense(id: 'e_demo${n++}', petId: pet, label: label, amount: k(usd), category: cat, date: day(back, d), note: note));

    // 5 months ago: 180
    add(milo, 5, 3, 'Salmon kibble 12 kg', 58, 'food');
    add(milo, 5, 5, 'Pet insurance', 39, 'insurance');
    add(miso, 5, 8, 'Wet food, 24 pouches', 34, 'food');
    add(miso, 5, 14, 'Cat litter', 22, 'other');
    add(milo, 5, 21, 'Bath and brush', 27, 'grooming');
    // 4 months ago: 120
    add(milo, 4, 3, 'Salmon kibble 12 kg', 58, 'food');
    add(miso, 4, 9, 'Wet food, 24 pouches', 34, 'food');
    add(miso, 4, 18, 'Scratching post', 28, 'other');
    // 3 months ago: 240
    add(milo, 3, 14, 'Allergy care: shampoo, chews and wipes', 227, 'vet', note: 'Itchy paws');
    add(miso, 3, 20, 'Cat treats', 13, 'food');
    // 2 months ago: 160
    add(milo, 2, 3, 'Salmon kibble 12 kg', 58, 'food');
    add(miso, 2, 10, 'Wet food, 24 pouches', 34, 'food');
    add(miso, 2, 16, 'Vitamins and dental chews', 68, 'vet');
    // last month: 210
    add(milo, 1, 3, 'Salmon kibble 12 kg', 58, 'food');
    add(milo, 1, 5, 'Pet insurance', 39, 'insurance');
    add(miso, 1, 9, 'Wet food, 24 pouches', 34, 'food');
    add(milo, 1, 24, 'Rope tug toy', 14.6, 'other');
    add(milo, 1, 27, 'Bath and nail trim', 26, 'grooming');
    add(milo, 1, 29, 'Apoquel refill', 38.4, 'meds');
    // this month: 142.40
    add(milo, 0, 1, 'Salmon kibble 12 kg', 58, 'food');
    add(milo, 0, 2, 'Apoquel refill', 38.4, 'meds');
    add(milo, 0, 3, 'Bath and nail trim', 26, 'grooming');
    add(milo, 0, 4, 'Chew toys', 20, 'other');

    monthlyBudget = k(200);
    categoryBudgets.addAll({'food': k(100), 'meds': k(45), 'grooming': k(30), 'other': k(25)});

    // Fund: started with 400, $25 every Friday, one small withdrawal -> 640.
    fundGoal = k(1500);
    fundWeekly = k(25);
    final start = now.subtract(const Duration(days: 7 * 12 + 3));
    fundHistory.add(FundTx(id: 'f_demo0', amount: k(400), date: start, note: 'First deposit'));
    for (var i = 1; i <= 12; i++) {
      fundHistory.add(FundTx(id: 'f_demo$i', amount: k(25), date: start.add(Duration(days: 7 * i)), note: 'Weekly save'));
    }
    fundHistory.add(FundTx(id: 'f_demo13', amount: -k(60), date: day(3, 15), note: 'Allergy care'));

    save();
  }
}
