import 'dart:math' as math;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hisaabmitra/config/database_config.dart';
import 'package:hisaabmitra/screens/add_expense.dart';
import 'package:hisaabmitra/screens/bottom_menu_bar.dart';
import 'package:hisaabmitra/screens/profile_screen.dart';
import 'package:hisaabmitra/screens/transaction_screen.dart';
import 'package:hisaabmitra/widgets/app_toast.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

enum _ReportPeriod { thisWeek, thisMonth, lastMonth, custom }

class _ReportsScreenState extends State<ReportsScreen> {
  static const _primary = Color(0xFF8078F9);
  static const _yellow = Color(0xFFFFDD32);
  static const _background = Color(0xFFFAFAF3);

  _ReportPeriod _period = _ReportPeriod.thisMonth;
  DateTimeRange? _customRange;

  DatabaseReference? get _profileReference {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;
    return FirebaseDatabase.instanceFor(
      app: Firebase.app(),
      databaseURL: realtimeDatabaseUrl,
    ).ref('users/${user.uid}');
  }

  Future<void> _chooseCustomRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year, now.month, now.day),
      initialDateRange: _customRange,
      helpText: 'Select report period',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _period = _ReportPeriod.custom;
      _customRange = picked;
    });
  }

  void _openScreen(Widget screen) {
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        pageBuilder: (_, __, ___) => screen,
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        transitionsBuilder: (_, __, ___, child) => child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profileReference;
    return Scaffold(
      backgroundColor: _background,
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: Container(
        width: 72,
        height: 72,
        padding: const EdgeInsets.all(5),
        decoration: const BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
        ),
        child: FloatingActionButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const AddExpenseScreen()),
          ),
          tooltip: 'Add Expense',
          backgroundColor: _primary,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: const CircleBorder(),
          child: const Icon(Icons.add, size: 32),
        ),
      ),
      bottomNavigationBar: BottomMenuBar(
        selectedTab: BottomMenuTab.reports,
        onHomeTap: () =>
            Navigator.of(context).popUntil((route) => route.isFirst),
        onTransactionsTap: () => _openScreen(const TransactionScreen()),
        onReportsTap: () {},
        onProfileTap: () => _openScreen(const ProfileScreen()),
      ),
      body: SafeArea(
        child: StreamBuilder<DatabaseEvent>(
          stream: profile?.child('transactions').onValue,
          builder: (context, transactionSnapshot) {
            final allTransactions = _readReportTransactions(
              transactionSnapshot.data?.snapshot.value,
            );
            final range = _selectedRange(DateTime.now());
            final transactions = allTransactions
                .where(
                  (transaction) =>
                      !transaction.date.isBefore(range.start) &&
                      transaction.date.isBefore(range.endExclusive),
                )
                .toList();
            final previousTransactions = allTransactions
                .where(
                  (transaction) =>
                      !transaction.date.isBefore(range.previousStart) &&
                      transaction.date.isBefore(range.previousEnd),
                )
                .toList();

            return StreamBuilder<DatabaseEvent>(
              stream: profile?.child('monthlyBudget').onValue,
              builder: (context, budgetSnapshot) {
                final budgetValue = budgetSnapshot.data?.snapshot.value;
                final budgetRaw = budgetValue is Map
                    ? budgetValue['amount']
                    : budgetValue;
                final budget =
                    double.tryParse(budgetRaw?.toString() ?? '') ?? 0;
                final periodIncome = _sum(transactions, 'income');
                final periodExpenses = _sum(transactions, 'expense');
                final savings = periodIncome - periodExpenses;
                final savedPercent = periodIncome > 0
                    ? (savings / periodIncome * 100).clamp(0.0, 100.0)
                    : 0.0;
                final categories = _categoryTotals(transactions);
                final monthTransactions = allTransactions.where((item) {
                  final now = DateTime.now();
                  return item.type == 'expense' &&
                      item.date.year == now.year &&
                      item.date.month == now.month;
                }).toList();
                final monthSpent = _sum(monthTransactions, 'expense');
                final budgetPercent = budget > 0 ? monthSpent / budget : 0.0;
                final budgetRemaining = (budget - monthSpent).clamp(
                  0.0,
                  double.infinity,
                );

                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 110),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _header(),
                      const SizedBox(height: 12),
                      _periodSelector(),
                      const SizedBox(height: 22),
                      _healthCard(
                        income: periodIncome,
                        expenses: periodExpenses,
                        savings: savings,
                        savedPercent: savedPercent,
                      ),
                      const SizedBox(height: 22),
                      _categoryCard(categories, periodExpenses),
                      const SizedBox(height: 22),
                      _observations(
                        categories: categories,
                        previous: _categoryTotals(previousTransactions),
                        budget: budget,
                        spent: monthSpent,
                        remaining: budgetRemaining,
                        budgetPercent: budgetPercent,
                      ),
                      if (transactionSnapshot.hasError)
                        const Padding(
                          padding: EdgeInsets.only(top: 14),
                          child: Text(
                            'Some report data could not be loaded.',
                            style: TextStyle(
                              color: Colors.redAccent,
                              fontSize: 12,
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _header() => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Image.asset(
        'assets/images/common_logo.png',
        width: 120,
        height: 46,
        fit: BoxFit.contain,
        alignment: Alignment.centerLeft,
      ),
      IconButton(
        onPressed: () => AppToast.show(context, 'Notifications coming soon.'),
        tooltip: 'Notifications',
        icon: const Icon(Icons.notifications_none, size: 28),
      ),
    ],
  );

  Widget _periodSelector() {
    final labels = <(_ReportPeriod, String)>[
      (_ReportPeriod.thisWeek, 'This Week'),
      (_ReportPeriod.thisMonth, 'This Month'),
      (_ReportPeriod.lastMonth, 'Last Month'),
      (_ReportPeriod.custom, 'Custom'),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final item in labels) ...[
            _PeriodChip(
              label: item.$1 == _ReportPeriod.custom && _customRange != null
                  ? '${_shortDate(_customRange!.start)} – ${_shortDate(_customRange!.end)}'
                  : item.$2,
              selected: _period == item.$1,
              onTap: item.$1 == _ReportPeriod.custom
                  ? _chooseCustomRange
                  : () => setState(() => _period = item.$1),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }

  Widget _healthCard({
    required double income,
    required double expenses,
    required double savings,
    required double savedPercent,
  }) {
    final positiveSavings = savings >= 0;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _yellow,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFFFDD32).withValues(alpha: 0.24),
            blurRadius: 18,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.insights_rounded, size: 19),
              const SizedBox(width: 6),
              Expanded(
                child: Text(switch (_period) {
                  _ReportPeriod.thisWeek => 'Weekly Health Score',
                  _ReportPeriod.lastMonth => 'Last Month Health Score',
                  _ReportPeriod.custom => 'Period Health Score',
                  _ => 'Monthly Health Score',
                }, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF3B1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.trending_up,
                      size: 13,
                      color: positiveSavings
                          ? Colors.green.shade700
                          : Colors.red,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${savedPercent.toStringAsFixed(1)}% Saved',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const Text(
            'NET SAVINGS',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _rupees(savings),
                    style: const TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      height: 1,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 7),
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  savings >= 0 ? 'surplus accumulated' : 'over this period',
                  style: const TextStyle(fontSize: 11),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _MiniTotal(
                  label: 'Total Income',
                  amount: income,
                  icon: Icons.south_rounded,
                  iconColor: const Color(0xFF399854),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MiniTotal(
                  label: 'Personal Spent',
                  amount: expenses,
                  icon: Icons.north_rounded,
                  iconColor: const Color(0xFFE44C42),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _categoryCard(List<_CategoryTotal> categories, double spent) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0B000000),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Category Spending',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          Text(
            'Breakdown of ${_rupees(spent)} personal outflow',
            style: const TextStyle(fontSize: 12, color: Color(0xFF625E4A)),
          ),
          const SizedBox(height: 16),
          Center(
            child: SizedBox(
              width: 184,
              height: 184,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CustomPaint(
                    size: const Size.square(184),
                    painter: _DonutPainter(
                      categories: categories,
                      total: spent,
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'TOTAL SPENT',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF625E4A),
                        ),
                      ),
                      Text(
                        _rupees(spent),
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                          height: 1.2,
                        ),
                      ),
                      Text(
                        '${categories.length} ${categories.length == 1 ? 'Category' : 'Categories'}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF625E4A),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (categories.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: Text(
                  'No expense categories for this period.',
                  style: TextStyle(color: Colors.black54, fontSize: 12),
                ),
              ),
            )
          else
            for (final category in categories)
              _CategoryRow(category: category, total: spent),
        ],
      ),
    );
  }

  Widget _observations({
    required List<_CategoryTotal> categories,
    required List<_CategoryTotal> previous,
    required double budget,
    required double spent,
    required double remaining,
    required double budgetPercent,
  }) {
    final reportExpenses = categories.fold<double>(
      0,
      (total, category) => total + category.amount,
    );
    final suggestion = _makeSuggestion(categories, previous, reportExpenses);
    final progress = budget > 0
        ? budgetPercent.clamp(0.0, 1.0).toDouble()
        : 0.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.auto_awesome, size: 18, color: Color(0xFF786E2C)),
            const SizedBox(width: 7),
            Text(
              'Mitra’s Observations',
              style: GoogleFonts.poppins(
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _ObservationCard(
          icon: Icons.lightbulb_outline_rounded,
          iconBackground: const Color(0xFFFFF2BF),
          title: suggestion.title,
          child: Text(
            suggestion.message,
            style: const TextStyle(
              fontSize: 13,
              height: 1.45,
              color: Color(0xFF625E4A),
            ),
          ),
        ),
        const SizedBox(height: 10),
        _ObservationCard(
          icon: Icons.track_changes_rounded,
          iconBackground: const Color(0xFFE8E4FF),
          title: 'Monthly Budget Status',
          trailing: Text(
            budget > 0 ? '${(budgetPercent * 100).round()}% used' : 'Not set',
            style: const TextStyle(
              fontSize: 10,
              color: _primary,
              fontWeight: FontWeight.w600,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 7,
                  backgroundColor: const Color(0xFFE6E4DF),
                  valueColor: const AlwaysStoppedAnimation<Color>(_primary),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                budget > 0
                    ? 'You have ${_rupees(remaining)} remaining this month. ${remaining > 0 ? 'You’re on track to hit your savings goal!' : 'Consider slowing down spending for the rest of the month.'}'
                    : 'Set a monthly budget to track your spending progress here.',
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: Color(0xFF625E4A),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  _ReportRange _selectedRange(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    switch (_period) {
      case _ReportPeriod.thisWeek:
        final start = today.subtract(Duration(days: today.weekday - 1));
        return _ReportRange(
          start,
          today.add(const Duration(days: 1)),
          start.subtract(const Duration(days: 7)),
        );
      case _ReportPeriod.thisMonth:
        final start = DateTime(now.year, now.month);
        final previousStart = DateTime(now.year, now.month - 1);
        final elapsedDays = today.difference(start).inDays + 1;
        final previousEnd = previousStart.add(Duration(days: elapsedDays));
        return _ReportRange(
          start,
          today.add(const Duration(days: 1)),
          previousStart,
          previousEnd: previousEnd,
        );
      case _ReportPeriod.lastMonth:
        final start = DateTime(now.year, now.month - 1);
        final end = DateTime(now.year, now.month);
        return _ReportRange(start, end, DateTime(now.year, now.month - 2));
      case _ReportPeriod.custom:
        final selected = _customRange;
        if (selected == null) {
          final start = DateTime(now.year, now.month);
          return _ReportRange(
            start,
            today.add(const Duration(days: 1)),
            DateTime(now.year, now.month - 1),
          );
        }
        final start = DateTime(
          selected.start.year,
          selected.start.month,
          selected.start.day,
        );
        final end = DateTime(
          selected.end.year,
          selected.end.month,
          selected.end.day,
        ).add(const Duration(days: 1));
        final duration = end.difference(start);
        return _ReportRange(start, end, start.subtract(duration));
    }
  }

  _Suggestion _makeSuggestion(
    List<_CategoryTotal> current,
    List<_CategoryTotal> previous,
    double total,
  ) {
    if (current.isEmpty || total <= 0) {
      return const _Suggestion(
        'Spending insight',
        'Add a few expenses in this period and Mitra will suggest ways to save.',
      );
    }
    final oldValues = {for (final item in previous) item.name: item.amount};
    final increases =
        current
            .where(
              (item) =>
                  (oldValues[item.name] ?? 0) > 0 &&
                  item.amount > (oldValues[item.name] ?? 0),
            )
            .toList()
          ..sort(
            (a, b) => ((b.amount / oldValues[b.name]!) - 1).compareTo(
              (a.amount / oldValues[a.name]!) - 1,
            ),
          );
    if (increases.isNotEmpty) {
      final top = increases.first;
      final increase = ((top.amount / oldValues[top.name]! - 1) * 100).round();
      return _Suggestion(
        '${top.name} Pace Alert',
        'You spent $increase% more on ${top.name} than in the previous period. Consider setting a limit for the rest of this period.',
      );
    }
    final top = current.first;
    final share = (top.amount / total * 100).round();
    return _Suggestion(
      'Your biggest category',
      '${top.name} is your largest expense at ${_rupees(top.amount)} ($share% of spending). Review this category to find an easy place to save.',
    );
  }
}

class _ReportRange {
  const _ReportRange(
    this.start,
    this.endExclusive,
    this.previousStart, {
    DateTime? previousEnd,
  }) : previousEnd = previousEnd ?? start;

  final DateTime start;
  final DateTime endExclusive;
  final DateTime previousStart;
  final DateTime previousEnd;
}

class _ReportTransaction {
  const _ReportTransaction({
    required this.type,
    required this.amount,
    required this.date,
    required this.category,
    required this.title,
  });

  final String type;
  final double amount;
  final DateTime date;
  final String category;
  final String title;
}

class _CategoryTotal {
  const _CategoryTotal({
    required this.name,
    required this.amount,
    required this.titles,
  });

  final String name;
  final double amount;
  final List<String> titles;

  Color get color => switch (name) {
    'Food & Dining' => const Color(0xFFFFDD32),
    'Travel & Transit' => const Color(0xFF8078F9),
    'Housing & Utilities' => const Color(0xFFD8C987),
    'Shopping' => const Color(0xFFDEDEDD),
    _ => const Color(0xFFC8C4B5),
  };

  IconData get icon => switch (name) {
    'Food & Dining' => Icons.restaurant,
    'Travel & Transit' => Icons.directions_car_filled_outlined,
    'Housing & Utilities' => Icons.bolt_rounded,
    'Shopping' => Icons.shopping_bag_outlined,
    _ => Icons.more_horiz,
  };
}

List<_ReportTransaction> _readReportTransactions(Object? value) {
  if (value is! Map) return [];
  final result = <_ReportTransaction>[];
  for (final item in value.values) {
    if (item is! Map) continue;
    final amount = double.tryParse(item['amount']?.toString() ?? '');
    final timestamp = int.tryParse(item['createdAt']?.toString() ?? '');
    final type = item['type']?.toString().toLowerCase();
    if (amount == null ||
        timestamp == null ||
        (type != 'income' && type != 'expense')) {
      continue;
    }
    result.add(
      _ReportTransaction(
        type: type!,
        amount: amount,
        date: DateTime.fromMillisecondsSinceEpoch(timestamp),
        category: item['category']?.toString().trim().isNotEmpty == true
            ? item['category'].toString().trim()
            : 'Other',
        title: item['title']?.toString().trim().isNotEmpty == true
            ? item['title'].toString().trim()
            : 'Transaction',
      ),
    );
  }
  return result;
}

double _sum(List<_ReportTransaction> items, String type) => items
    .where((item) => item.type == type)
    .fold(0.0, (sum, item) => sum + item.amount);

List<_CategoryTotal> _categoryTotals(List<_ReportTransaction> transactions) {
  final grouped = <String, List<_ReportTransaction>>{};
  for (final item in transactions.where((item) => item.type == 'expense')) {
    final category = _displayCategory(item.category);
    grouped.putIfAbsent(category, () => []).add(item);
  }
  final results = grouped.entries.map((entry) {
    final titles = <String>[];
    for (final transaction in entry.value) {
      if (!titles.contains(transaction.title)) titles.add(transaction.title);
      if (titles.length == 3) break;
    }
    return _CategoryTotal(
      name: entry.key,
      amount: entry.value.fold(0.0, (sum, item) => sum + item.amount),
      titles: titles,
    );
  }).toList()..sort((a, b) => b.amount.compareTo(a.amount));
  return results;
}

String _displayCategory(String value) => switch (value.toLowerCase()) {
  'food' || 'groceries' || 'dining' => 'Food & Dining',
  'travel' || 'transport' => 'Travel & Transit',
  'bills' || 'utilities' || 'rent' => 'Housing & Utilities',
  'shopping' => 'Shopping',
  _ => 'Other',
};

String _rupees(double value) {
  final amount = value.abs();
  final decimals = amount == amount.truncateToDouble() ? 0 : 2;
  final pieces = amount.toStringAsFixed(decimals).split('.');
  var grouped = pieces.first;
  if (grouped.length > 3) {
    final last = grouped.substring(grouped.length - 3);
    var leading = grouped.substring(0, grouped.length - 3);
    leading = leading.replaceAllMapped(
      RegExp(r'\B(?=(\d{2})+(?!\d))'),
      (_) => ',',
    );
    grouped = '$leading,$last';
  }
  return '${value < 0 ? '−' : ''}₹$grouped${pieces.length > 1 ? '.${pieces[1]}' : ''}';
}

String _shortDate(DateTime date) =>
    '${date.day} ${const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][date.month - 1]}';

class _Suggestion {
  const _Suggestion(this.title, this.message);
  final String title;
  final String message;
}

class _PeriodChip extends StatelessWidget {
  const _PeriodChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(20),
    onTap: onTap,
    child: Container(
      constraints: const BoxConstraints(minHeight: 31),
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 7),
      decoration: BoxDecoration(
        color: selected ? const Color(0xFFFFDD32) : const Color(0xFFF1F0E8),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (selected) ...[
            const Icon(Icons.circle, size: 7, color: Colors.black),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ],
      ),
    ),
  );
}

class _MiniTotal extends StatelessWidget {
  const _MiniTotal({
    required this.label,
    required this.amount,
    required this.icon,
    required this.iconColor,
  });

  final String label;
  final double amount;
  final IconData icon;
  final Color iconColor;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(
      color: const Color(0xFFFFF1A1),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 13, color: iconColor),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10),
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            _rupees(amount),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}

class _DonutPainter extends CustomPainter {
  const _DonutPainter({required this.categories, required this.total});

  final List<_CategoryTotal> categories;
  final double total;

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 16.0;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.shortestSide - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    if (total <= 0 || categories.isEmpty) {
      final paint = Paint()
        ..color = const Color(0xFFEAE8E0)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth;
      canvas.drawCircle(center, radius, paint);
      return;
    }
    var start = -math.pi / 2;
    for (final category in categories) {
      final sweep = category.amount / total * math.pi * 2;
      final gap = categories.length > 1 ? math.min(0.055, sweep * 0.12) : 0.0;
      final paint = Paint()
        ..color = category.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        rect,
        start + gap / 2,
        math.max(0, sweep - gap),
        false,
        paint,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) =>
      oldDelegate.total != total || oldDelegate.categories != categories;
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({required this.category, required this.total});

  final _CategoryTotal category;
  final double total;

  @override
  Widget build(BuildContext context) {
    final share = total > 0 ? (category.amount / total * 100).round() : 0;
    return Padding(
      padding: const EdgeInsets.only(top: 13),
      child: Row(
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: category.color.withValues(alpha: 0.25),
            child: Icon(
              category.icon,
              size: 15,
              color: const Color(0xFF554F38),
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  category.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  category.titles.isEmpty
                      ? 'Recorded expenses'
                      : category.titles.join(', '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    color: Color(0xFF6A6657),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                _rupees(category.amount),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                '$share%',
                style: const TextStyle(fontSize: 10, color: Color(0xFF625E4A)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ObservationCard extends StatelessWidget {
  const _ObservationCard({
    required this.icon,
    required this.iconBackground,
    required this.title,
    required this.child,
    this.trailing,
  });

  final IconData icon;
  final Color iconBackground;
  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(15),
      boxShadow: const [
        BoxShadow(
          color: Color(0x0B000000),
          blurRadius: 12,
          offset: Offset(0, 3),
        ),
      ],
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 19,
          backgroundColor: iconBackground,
          child: Icon(icon, size: 17, color: const Color(0xFF6E663C)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  ?trailing,
                ],
              ),
              const SizedBox(height: 5),
              child,
            ],
          ),
        ),
      ],
    ),
  );
}
