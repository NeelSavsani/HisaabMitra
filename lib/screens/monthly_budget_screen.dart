import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

import 'package:hisaabmitra/config/database_config.dart';
import 'package:hisaabmitra/services/category_service.dart';
import 'package:hisaabmitra/widgets/app_toast.dart';

enum _BudgetMode { perCategory, masterOnly }

class MonthlyBudgetScreen extends StatefulWidget {
  const MonthlyBudgetScreen({super.key});

  @override
  State<MonthlyBudgetScreen> createState() => _MonthlyBudgetScreenState();
}

class _MonthlyBudgetScreenState extends State<MonthlyBudgetScreen> {
  static const _cream = Color(0xFFFAFAF3);
  static const _purple = Color(0xFF8078F9);
  static const _yellow = Color(0xFFFFDD32);
  static const _presets = [15000.0, 20000.0, 25000.0, 35000.0];

  final _customController = TextEditingController();
  final _month = DateTime.now();
  _BudgetMode _mode = _BudgetMode.perCategory;
  double _masterBudget = 20000;
  final Map<String, double> _categoryBudgets = {};
  List<UserCategory> _categories = const [];
  bool _isLoading = true;
  bool _isSaving = false;

  DatabaseReference? get _profileReference {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;
    return FirebaseDatabase.instanceFor(
      app: Firebase.app(),
      databaseURL: realtimeDatabaseUrl,
    ).ref('users/${user.uid}');
  }

  String get _monthKey =>
      '${_month.year}-${_month.month.toString().padLeft(2, '0')}';

  @override
  void initState() {
    super.initState();
    _loadBudget();
  }

  @override
  void dispose() {
    _customController.dispose();
    super.dispose();
  }

  Future<void> _loadBudget() async {
    try {
      final categories = await CategoryService.load('expense');
      final reference = _profileReference;
      final saved = reference == null
          ? null
          : (await reference.child('budgets/$_monthKey').get()).value;
      final legacy = reference == null
          ? null
          : (await reference.child('monthlyBudget').get()).value;

      if (!mounted) return;
      setState(() {
        _categories = categories;
        final data = saved is Map
            ? saved
            : legacy is Map &&
                  legacy['year'] == _month.year &&
                  legacy['month'] == _month.month
            ? legacy
            : null;
        if (data != null) {
          _masterBudget =
              double.tryParse(data['masterBudget']?.toString() ?? '') ??
              double.tryParse(data['amount']?.toString() ?? '') ??
              _masterBudget;
          _mode = data['budgetMode'] == 'masterOnly'
              ? _BudgetMode.masterOnly
              : _BudgetMode.perCategory;
          final rawCategoryBudgets = data['categoryBudgets'];
          if (rawCategoryBudgets is Map) {
            _categoryBudgets
              ..clear()
              ..addAll({
                for (final entry in rawCategoryBudgets.entries)
                  if (double.tryParse(entry.value.toString()) != null)
                    entry.key.toString(): double.parse(entry.value.toString()),
              });
          }
        }
        _customController.text = _presets.contains(_masterBudget)
            ? ''
            : _masterBudget.toStringAsFixed(0);
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppToast.show(context, 'Could not load the budget: $error');
    }
  }

  Future<void> _saveBudget() async {
    final user = FirebaseAuth.instance.currentUser;
    final reference = _profileReference;
    if (user == null || reference == null) {
      AppToast.show(context, 'Sign in to save your budget.');
      return;
    }
    if (!_masterBudget.isFinite || _masterBudget <= 0) {
      AppToast.show(context, 'Enter a valid monthly budget amount.');
      return;
    }
    if (_customController.text.trim().isNotEmpty) {
      final customAmount = double.tryParse(_customController.text.trim());
      if (customAmount == null || !customAmount.isFinite || customAmount <= 0) {
        AppToast.show(context, 'Enter a valid monthly budget amount.');
        return;
      }
    }

    setState(() => _isSaving = true);
    final now = DateTime.now().millisecondsSinceEpoch;
    final budgetData = <String, Object>{
      'budgetId': _monthKey,
      'month': _month.month,
      'year': _month.year,
      'budgetMode': _mode == _BudgetMode.perCategory
          ? 'perCategory'
          : 'masterOnly',
      'masterBudget': _masterBudget,
      'amount': _masterBudget,
      'categoryBudgets': Map<String, double>.from(_categoryBudgets),
      'updatedAt': now,
    };
    try {
      final currentSnapshot = await reference.child('budgets/$_monthKey').get();
      final previous = currentSnapshot.value;
      if (previous is Map && previous['createdAt'] != null) {
        budgetData['createdAt'] = previous['createdAt'] as Object;
      } else {
        budgetData['createdAt'] = now;
      }
      await reference.child('budgets/$_monthKey').set(budgetData);
      if (_month.year == DateTime.now().year &&
          _month.month == DateTime.now().month) {
        await reference.child('monthlyBudget').set(budgetData);
      }
      if (!mounted) return;
      AppToast.show(context, 'Monthly budget saved.');
      Navigator.of(context).pop();
    } catch (error) {
      if (mounted) AppToast.show(context, 'Could not save the budget: $error');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _editCategoryCap(UserCategory category) async {
    final result = await showModalBottomSheet<_CapEditResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _CategoryCapSheet(
        category: category,
        currentCap: _categoryBudgets[category.name],
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      if (result.removeCap) {
        _categoryBudgets.remove(category.name);
      } else if (result.amount != null) {
        _categoryBudgets[category.name] = result.amount!;
      }
    });
  }

  Future<void> _matchSum(double allocated) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Match master budget?'),
        content: Text(
          'This will set the master budget to ${_formatMoney(allocated)}. '
          'Category allocations will stay the same.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Match Sum'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted && allocated > 0) {
      setState(() {
        _masterBudget = allocated;
        _customController.text = _presets.contains(allocated)
            ? ''
            : allocated.toStringAsFixed(0);
      });
    }
  }

  void _selectMaster(double value) {
    setState(() {
      _masterBudget = value;
      _customController.clear();
    });
  }

  double _amount(Object? value) =>
      double.tryParse(value?.toString() ?? '') ?? 0;

  Map<String, double> _categorySpending(Object? value) {
    final totals = <String, double>{};
    if (value is! Map) return totals;
    for (final raw in value.values) {
      if (raw is! Map || raw['type']?.toString().toLowerCase() != 'expense') {
        continue;
      }
      final timestamp = int.tryParse(raw['createdAt']?.toString() ?? '');
      if (timestamp == null) continue;
      final date = DateTime.fromMillisecondsSinceEpoch(timestamp);
      if (date.year != _month.year || date.month != _month.month) continue;
      final name = raw['category']?.toString().trim();
      if (name == null || name.isEmpty) continue;
      totals[name] = (totals[name] ?? 0) + _amount(raw['amount']);
    }
    return totals;
  }

  double _totalSpent(Map<String, double> spent) =>
      spent.values.fold(0, (sum, amount) => sum + amount);

  double get _allocated =>
      _categoryBudgets.values.fold(0, (sum, amount) => sum + amount);

  String get _monthLabel => '${_monthName(_month.month)} ${_month.year}';

  @override
  Widget build(BuildContext context) {
    final reference = _profileReference;
    return Scaffold(
      backgroundColor: _cream,
      appBar: AppBar(
        backgroundColor: _cream,
        foregroundColor: const Color(0xFF191451),
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
        ),
        title: const Text(
          'Monthly Budget',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
        ),
        centerTitle: true,
        actions: [
          TextButton(
            onPressed: _isSaving ? null : _saveBudget,
            child: const Text(
              'Save',
              style: TextStyle(color: _purple, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _purple))
          : StreamBuilder<DatabaseEvent>(
              stream: reference?.child('transactions').onValue,
              builder: (context, snapshot) {
                final categorySpending = _categorySpending(
                  snapshot.data?.snapshot.value,
                );
                final totalSpent = _totalSpent(categorySpending);
                return Column(
                  children: [
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
                        children: [
                          _modeSelector(),
                          const SizedBox(height: 16),
                          _masterBudgetCard(totalSpent),
                          if (_mode == _BudgetMode.perCategory) ...[
                            const SizedBox(height: 16),
                            _allocationCard(),
                            const SizedBox(height: 20),
                            _sectionHeading('Category Budgets', 'Tap to edit'),
                            const SizedBox(height: 10),
                            for (final category in _categories) ...[
                              _categoryBudgetCard(
                                category,
                                categorySpending[category.name] ?? 0,
                              ),
                              const SizedBox(height: 10),
                            ],
                          ] else ...[
                            const SizedBox(height: 20),
                            _sectionHeading(
                              'Spending Breakdown',
                              'Shared master cap',
                            ),
                            const SizedBox(height: 10),
                            for (final category in _categories) ...[
                              _spendingBreakdownCard(
                                category,
                                categorySpending[category.name] ?? 0,
                              ),
                              const SizedBox(height: 10),
                            ],
                          ],
                        ],
                      ),
                    ),
                    _bottomSaveAction(),
                  ],
                );
              },
            ),
    );
  }

  Widget _modeSelector() => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: const Color(0xFFEAE9E6),
      borderRadius: BorderRadius.circular(24),
    ),
    child: Row(
      children: [
        _modeButton('Per Category', _BudgetMode.perCategory),
        _modeButton('Master Only', _BudgetMode.masterOnly),
      ],
    ),
  );

  Widget _modeButton(String label, _BudgetMode mode) => Expanded(
    child: GestureDetector(
      onTap: () => setState(() => _mode = mode),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          color: _mode == mode ? _purple : Colors.transparent,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _mode == mode ? Colors.white : const Color(0xFF4A4A47),
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
        ),
      ),
    ),
  );

  Widget _masterBudgetCard(double spent) {
    final progress = _masterBudget > 0 ? spent / _masterBudget : 0.0;
    final remaining = (_masterBudget - spent)
        .clamp(0, double.infinity)
        .toDouble();
    final overspent = (spent - _masterBudget)
        .clamp(0, double.infinity)
        .toDouble();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _yellow,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.account_balance_wallet_outlined, size: 19),
              const SizedBox(width: 7),
              const Expanded(
                child: Text(
                  'MASTER MONTHLY BUDGET',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ),
              Text(_monthLabel, style: const TextStyle(fontSize: 12)),
            ],
          ),
          const SizedBox(height: 13),
          Text(
            _formatMoney(_masterBudget),
            style: const TextStyle(
              color: Color(0xFF191451),
              fontSize: 30,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: LinearProgressIndicator(
              value: progress.clamp(0, 1).toDouble(),
              minHeight: 9,
              backgroundColor: Colors.white.withValues(alpha: 0.65),
              valueColor: AlwaysStoppedAnimation<Color>(
                progress > 1
                    ? const Color(0xFFE21C35)
                    : const Color(0xFF191451),
              ),
            ),
          ),
          const SizedBox(height: 7),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Spent ${_formatMoney(spent)}'),
              Text('Remaining ${_formatMoney(remaining)}'),
            ],
          ),
          if (overspent > 0) ...[
            const SizedBox(height: 5),
            Text(
              'Over budget by ${_formatMoney(overspent)}',
              style: const TextStyle(
                color: Color(0xFF9A1725),
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              for (final preset in _presets)
                ChoiceChip(
                  label: Text(_formatMoney(preset)),
                  selected: _masterBudget == preset,
                  onSelected: (_) => _selectMaster(preset),
                  selectedColor: const Color(0xFF191451),
                  backgroundColor: Colors.white.withValues(alpha: 0.82),
                  labelStyle: TextStyle(
                    color: _masterBudget == preset
                        ? Colors.white
                        : const Color(0xFF191451),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  side: BorderSide.none,
                ),
            ],
          ),
          const SizedBox(height: 7),
          TextField(
            controller: _customController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (value) {
              final amount = double.tryParse(value.trim());
              if (amount != null && amount > 0) {
                setState(() => _masterBudget = amount);
              }
            },
            decoration: InputDecoration(
              hintText: 'Enter custom budget amount',
              prefixText: '₹ ',
              filled: true,
              fillColor: Colors.white.withValues(alpha: 0.82),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(11),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _allocationCard() {
    final buffer = _masterBudget - _allocated;
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${_formatMoney(_allocated)} allocated across '
            '${_categoryBudgets.length} ${_categoryBudgets.length == 1 ? 'category' : 'categories'}',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
          ),
          const SizedBox(height: 5),
          Text(
            buffer >= 0
                ? '${_formatMoney(buffer)} unallocated buffer in master limit.'
                : '${_formatMoney(-buffer)} allocated over the master limit.',
            style: TextStyle(
              color: buffer >= 0
                  ? const Color(0xFF66665F)
                  : Colors.red.shade700,
              fontSize: 13,
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _allocated > 0 ? () => _matchSum(_allocated) : null,
              icon: const Icon(Icons.sync_alt_rounded, size: 17),
              label: const Text('Match Sum'),
              style: TextButton.styleFrom(foregroundColor: _purple),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionHeading(String title, String subtitle) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Expanded(
        child: Text(
          title,
          style: const TextStyle(
            color: Color(0xFF191451),
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      Text(subtitle, style: const TextStyle(color: Color(0xFF77776F))),
    ],
  );

  Widget _categoryBudgetCard(UserCategory category, double spent) {
    final cap = _categoryBudgets[category.name];
    final remaining = cap == null
        ? 0.0
        : (cap - spent).clamp(0, double.infinity).toDouble();
    final progress = cap == null || cap <= 0 ? 0.0 : spent / cap;
    final isExpense = category.type == 'expense';
    final color = isExpense ? _yellow : _purple;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: () => _editCategoryCap(category),
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Column(
            children: [
              Row(
                children: [
                  _categoryIcon(category, color),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          category.name,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          cap == null
                              ? 'Spent ${_formatMoney(spent)}'
                              : 'Spent ${_formatMoney(spent)} · ${_formatMoney(remaining)} left',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF6D6C66),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        cap == null ? 'No cap' : _formatMoney(cap),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 3),
                      Icon(
                        cap == null
                            ? Icons.add_circle_outline
                            : Icons.edit_outlined,
                        size: 16,
                        color: _purple,
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (cap == null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Set Cap',
                    style: TextStyle(
                      color: _purple,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              else
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: progress.clamp(0, 1).toDouble(),
                    minHeight: 6,
                    backgroundColor: const Color(0xFFEAE9E5),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      progress > 1 ? const Color(0xFFE21C35) : _purple,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _spendingBreakdownCard(UserCategory category, double spent) {
    final percent = _masterBudget > 0 ? spent / _masterBudget * 100 : 0.0;
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: _cardDecoration(),
      child: Row(
        children: [
          _categoryIcon(
            category,
            category.type == 'expense' ? _yellow : _purple,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  category.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 3),
                Text(
                  '${percent.round()}% of master budget',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF73736E),
                  ),
                ),
              ],
            ),
          ),
          Text(
            _formatMoney(spent),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  Widget _categoryIcon(UserCategory category, Color color) => Container(
    width: 40,
    height: 40,
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.28),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Icon(category.icon, color: const Color(0xFF191451), size: 21),
  );

  Widget _bottomSaveAction() => Container(
    padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
    decoration: BoxDecoration(
      color: _cream,
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.06),
          blurRadius: 12,
          offset: const Offset(0, -3),
        ),
      ],
    ),
    child: SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton(
        onPressed: _isSaving ? null : _saveBudget,
        style: ElevatedButton.styleFrom(
          backgroundColor: _yellow,
          foregroundColor: const Color(0xFF191451),
          elevation: 0,
          shape: const StadiumBorder(),
        ),
        child: Text(
          _isSaving
              ? 'Saving Budget…'
              : 'Save ${_formatMoney(_masterBudget)} Budget',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
    ),
  );

  BoxDecoration _cardDecoration() => BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(15),
    boxShadow: [
      BoxShadow(
        color: Colors.black.withValues(alpha: 0.035),
        blurRadius: 9,
        offset: const Offset(0, 2),
      ),
    ],
  );

  String _monthName(int month) => const [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ][month - 1];

  String _formatMoney(double value) {
    final rounded = value.round().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < rounded.length; i++) {
      if (i > 0 && (rounded.length - i) % 3 == 0) buffer.write(',');
      buffer.write(rounded[i]);
    }
    return '₹$buffer';
  }
}

class _CapEditResult {
  const _CapEditResult({this.amount, this.removeCap = false});

  final double? amount;
  final bool removeCap;
}

class _CategoryCapSheet extends StatefulWidget {
  const _CategoryCapSheet({required this.category, required this.currentCap});

  final UserCategory category;
  final double? currentCap;

  @override
  State<_CategoryCapSheet> createState() => _CategoryCapSheetState();
}

class _CategoryCapSheetState extends State<_CategoryCapSheet> {
  late final _controller = TextEditingController(
    text: widget.currentCap?.toStringAsFixed(0) ?? '',
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.category.type == 'expense'
        ? const Color(0xFFFFDD32)
        : const Color(0xFF8078F9);
    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        17,
        20,
        22 + MediaQuery.of(context).viewInsets.bottom,
      ),
      decoration: const BoxDecoration(
        color: Color(0xFFFAFAF3),
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.currentCap == null
                  ? 'Set Category Cap'
                  : 'Edit Category Cap',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 5),
            Text(widget.category.name),
            const SizedBox(height: 14),
            TextField(
              controller: _controller,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Monthly spending limit',
                prefixText: '₹ ',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: accent),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                if (widget.currentCap != null)
                  TextButton(
                    onPressed: () => Navigator.pop(
                      context,
                      const _CapEditResult(removeCap: true),
                    ),
                    child: const Text('Remove Cap'),
                  ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 7),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: widget.category.type == 'expense'
                        ? Colors.black
                        : Colors.white,
                  ),
                  onPressed: () {
                    final amount = double.tryParse(_controller.text.trim());
                    if (amount == null || !amount.isFinite || amount <= 0) {
                      AppToast.show(
                        context,
                        'Enter a valid category budget amount.',
                      );
                      return;
                    }
                    Navigator.pop(context, _CapEditResult(amount: amount));
                  },
                  child: const Text('Save Cap'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
