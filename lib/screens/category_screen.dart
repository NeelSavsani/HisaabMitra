import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

import 'package:hisaabmitra/config/database_config.dart';
import 'package:hisaabmitra/services/category_service.dart';

class CategoryScreen extends StatefulWidget {
  const CategoryScreen({super.key});

  @override
  State<CategoryScreen> createState() => _CategoryScreenState();
}

class _CategoryScreenState extends State<CategoryScreen> {
  static const _expenseColor = Color(0xFFFFDD32);
  static const _incomeColor = Color(0xFF8078F9);

  final _searchController = TextEditingController();
  bool _isExpense = true;
  String _searchQuery = '';

  List<_CategoryItem> _expenseCategories = CategoryService.expenseDefaults
      .map(_CategoryItem.fromUserCategory)
      .toList();
  List<_CategoryItem> _incomeCategories = CategoryService.incomeDefaults
      .map(_CategoryItem.fromUserCategory)
      .toList();

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  Future<void> _loadCategories() async {
    try {
      final results = await Future.wait([
        CategoryService.load('expense'),
        CategoryService.load('income'),
      ]);
      if (!mounted) return;
      setState(() {
        _expenseCategories = results[0]
            .map(_CategoryItem.fromUserCategory)
            .toList();
        _incomeCategories = results[1]
            .map(_CategoryItem.fromUserCategory)
            .toList();
      });
    } catch (_) {
      if (mounted) {
        _showCategoryMessage('Could not load categories. Please try again.');
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _showAddCategory() async {
    final result = await _openCategoryOverlay(isExpense: _isExpense);
    if (!mounted || result == null) return;

    try {
      final saved = await CategoryService.save(
        name: result.category.name,
        type: result.isExpense ? 'expense' : 'income',
        icon: result.category.icon,
        isCustom: true,
      );
      if (!mounted) return;
      setState(() {
        (result.isExpense ? _expenseCategories : _incomeCategories)
            .add(_CategoryItem.fromUserCategory(saved));
        _searchController.clear();
        _searchQuery = '';
      });
    } catch (error) {
      if (mounted) await _showCategoryMessage('Could not save category: $error');
    }
  }

  Future<_CreatedCategory?> _openCategoryOverlay({
    required bool isExpense,
    _CategoryItem? category,
  }) => showModalBottomSheet<_CreatedCategory>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black54,
      builder: (_) => _AddCategorySheet(
        isExpense: isExpense,
        category: category,
      ),
    );

  Future<void> _editCategory(_CategoryItem category, bool isExpense) async {
    final result = await _openCategoryOverlay(
      isExpense: isExpense,
      category: category,
    );
    if (!mounted || result == null) return;

    try {
      final newType = result.isExpense ? 'expense' : 'income';
      final oldType = isExpense ? 'expense' : 'income';
      final saved = await CategoryService.save(
        name: result.category.name,
        type: newType,
        icon: result.category.icon,
        id: oldType == newType ? category.id : null,
        isCustom: category.isCustom,
      );
      if (oldType != newType) await CategoryService.delete(oldType, category.id);
      if (!mounted) return;
      setState(() {
        (isExpense ? _expenseCategories : _incomeCategories).remove(category);
        (result.isExpense ? _expenseCategories : _incomeCategories)
            .add(_CategoryItem.fromUserCategory(saved));
      });
    } catch (error) {
      if (mounted) await _showCategoryMessage('Could not update category: $error');
    }
  }

  Future<void> _deleteCategory(_CategoryItem category, bool isExpense) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      await _showCategoryMessage('Please sign in to manage categories.');
      return;
    }

    try {
      final database = FirebaseDatabase.instanceFor(
        app: Firebase.app(),
        databaseURL: realtimeDatabaseUrl,
      );
      final snapshot = await database
          .ref('users/${user.uid}/transactions')
          .get();
      final transactions = snapshot.value;
      final transactionType = isExpense ? 'expense' : 'income';
      var isInUse = false;
      if (transactions is Map) {
        for (final value in transactions.values) {
          if (value is Map &&
              value['type']?.toString().toLowerCase() == transactionType &&
              value['category']?.toString().trim().toLowerCase() ==
                  category.name.trim().toLowerCase()) {
            isInUse = true;
            break;
          }
        }
      }

      if (isInUse) {
        await _showCategoryMessage(
          'We cannot delete this category because it is already used in an '
          '${isExpense ? 'expense' : 'income'}.',
        );
        return;
      }

      final categoryList = isExpense ? _expenseCategories : _incomeCategories;
      if (categoryList.length <= 1) {
        await _showCategoryMessage(
          'At least one ${isExpense ? 'expense' : 'income'} category must remain.',
        );
        return;
      }

      await CategoryService.delete(transactionType, category.id);
      if (!mounted) return;
      setState(() {
        (isExpense ? _expenseCategories : _incomeCategories).remove(category);
      });
    } catch (_) {
      await _showCategoryMessage(
        'We could not check this category’s transactions. Please try again.',
      );
    }
  }

  Future<void> _showCategoryMessage(String message) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('OK'),
        ),
      ],
    ),
  );

  Widget _categoryTile(_CategoryItem category, bool isExpense) =>
      _CategoryTile(
        category: category,
        onEdit: () => _editCategory(category, isExpense),
        onDelete: () => _deleteCategory(category, isExpense),
      );

  @override
  Widget build(BuildContext context) {
    final accent = _isExpense ? _expenseColor : _incomeColor;
    final categories = (_isExpense ? _expenseCategories : _incomeCategories)
        .where((item) => item.name.toLowerCase().contains(_searchQuery))
        .toList();

    return Scaffold(
      backgroundColor: const Color(0xFFFAFAF3),
      appBar: AppBar(
        backgroundColor: const Color(0xFFFAFAF3),
        foregroundColor: Colors.black,
        elevation: 0,
        centerTitle: true,
        title: const Text(
          'Payment Categories',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: Color(0xFFECE9DF)),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(21, 16, 21, 18),
                children: [
                  const Text(
                    'Customize categories used when logging\nexpenses or income.',
                    style: TextStyle(fontSize: 15, height: 1.3),
                  ),
                  const SizedBox(height: 15),
                  _typeSelector(),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _searchController,
                    onChanged: (value) => setState(
                      () => _searchQuery = value.trim().toLowerCase(),
                    ),
                    decoration: InputDecoration(
                      hintText: 'Search Categories...',
                      hintStyle: const TextStyle(
                        color: Color(0xFF77776F),
                        fontSize: 14,
                      ),
                      prefixIcon: const Icon(
                        Icons.search,
                        color: Color(0xFF77776F),
                      ),
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(11),
                        borderSide: const BorderSide(color: Color(0xFFE8E4F8)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(11),
                        borderSide: BorderSide(color: accent),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (categories.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: Center(child: Text('No categories found.')),
                    )
                  else
                    for (final category in categories) ...[
                      _categoryTile(category, _isExpense),
                      const SizedBox(height: 12),
                    ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(21, 8, 21, 18),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _showAddCategory,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: _isExpense ? Colors.black : Colors.white,
                    elevation: 0,
                    shape: const StadiumBorder(),
                  ),
                  child: const Text(
                    'Add New Category',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _typeSelector() {
    return Container(
      height: 40,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFE9E9E7),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          _TypeTab(
            label: 'Expense',
            selected: _isExpense,
            color: _expenseColor,
            onTap: () => setState(() => _isExpense = true),
          ),
          _TypeTab(
            label: 'Income',
            selected: !_isExpense,
            color: _incomeColor,
            onTap: () => setState(() => _isExpense = false),
          ),
        ],
      ),
    );
  }
}

class _TypeTab extends StatelessWidget {
  const _TypeTab({
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        height: double.infinity,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? color : Colors.transparent,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: selected && label == 'Income' ? Colors.white : Colors.black,
          ),
        ),
      ),
    ),
  );
}

class _AddCategorySheet extends StatefulWidget {
  const _AddCategorySheet({required this.isExpense, this.category});

  final bool isExpense;
  final _CategoryItem? category;

  @override
  State<_AddCategorySheet> createState() => _AddCategorySheetState();
}

class _AddCategorySheetState extends State<_AddCategorySheet> {
  static const _expenseColor = Color(0xFFFFDD32);
  static const _incomeColor = Color(0xFF8078F9);
  static const _icons = <IconData>[
    Icons.restaurant,
    Icons.volunteer_activism_outlined,
    Icons.insert_chart_outlined,
    Icons.shopping_cart_outlined,
    Icons.shopping_bag_outlined,
    Icons.directions_car_outlined,
  ];

  final _nameController = TextEditingController();
  late bool _isExpense = widget.isExpense;
  late IconData _selectedIcon = widget.category?.icon ?? Icons.restaurant;

  @override
  void initState() {
    super.initState();
    _nameController.text = widget.category?.name ?? '';
  }

  Color get _accent => _isExpense ? _expenseColor : _incomeColor;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _createCategory() {
    final name = _nameController.text.trim();
    if (name.isNotEmpty) {
      Navigator.of(context).pop(
        _CreatedCategory(
          _CategoryItem(
            id: widget.category?.id ?? '',
            name: name,
            icon: _selectedIcon,
            accent: _accent,
            isCustom: widget.category?.isCustom ?? true,
          ),
          _isExpense,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        decoration: const BoxDecoration(
          color: Color(0xFFFAFAF3),
          borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(21, 12, 21, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.category == null
                            ? 'Add New Category'
                            : 'Edit Category',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close, size: 24),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                const Text(
                  'Category Name',
                  style: TextStyle(
                    color: Color(0xFF66665F),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 7),
                TextField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    hintText: 'e.g. Chai & Snacks',
                    hintStyle: const TextStyle(color: Color(0xFFC8C6C0)),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 16,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFFE8E4F8)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: _accent),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Transaction Type',
                  style: TextStyle(
                    color: Color(0xFF66665F),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _sheetTypeButton('Expense', true),
                    const SizedBox(width: 9),
                    _sheetTypeButton('Income', false),
                  ],
                ),
                const SizedBox(height: 19),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Choose Icon',
                        style: TextStyle(
                          color: Color(0xFF66665F),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _chooseIcon,
                      child: const Text(
                        'Search New Icon',
                        style: TextStyle(color: _incomeColor),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    for (final icon in _icons)
                      GestureDetector(
                        onTap: () => setState(() => _selectedIcon = icon),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: icon == _selectedIcon
                                ? _accent
                                : const Color(0xFFE9E9E7),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(
                            icon,
                            color: icon == _selectedIcon && !_isExpense
                                ? Colors.white
                                : Colors.black,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 30),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: _createCategory,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _accent,
                      foregroundColor: _isExpense ? Colors.black : Colors.white,
                      elevation: 0,
                      shape: const StadiumBorder(),
                    ),
                    child: Text(
                      widget.category == null
                          ? 'Create Category'
                          : 'Update Category',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sheetTypeButton(String label, bool expense) => Expanded(
    child: GestureDetector(
      onTap: () => setState(() => _isExpense = expense),
      child: Container(
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _isExpense == expense ? _accent : const Color(0xFFE9E9E7),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: _isExpense == expense && !expense
                ? Colors.white
                : Colors.black,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    ),
  );

  Future<void> _chooseIcon() async {
    final icon = await showDialog<IconData>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Choose Icon'),
        content: Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final icon in _icons)
              IconButton(
                onPressed: () => Navigator.of(context).pop(icon),
                icon: Icon(icon),
              ),
          ],
        ),
      ),
    );
    if (icon != null && mounted) setState(() => _selectedIcon = icon);
  }
}

class _CategoryItem {
  const _CategoryItem({
    required this.id,
    required this.name,
    required this.icon,
    required this.accent,
    this.isCustom = false,
  });

  factory _CategoryItem.fromUserCategory(UserCategory category) =>
      _CategoryItem(
        id: category.id,
        name: category.name,
        icon: category.icon,
        accent: category.type == 'expense'
            ? const Color(0xFFFFDD32)
            : const Color(0xFF8078F9),
        isCustom: category.isCustom,
      );

  final String id;
  final String name;
  final IconData icon;
  final Color accent;
  final bool isCustom;
}

class _CreatedCategory {
  const _CreatedCategory(this.category, this.isExpense);

  final _CategoryItem category;
  final bool isExpense;
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.category,
    required this.onEdit,
    required this.onDelete,
  });

  final _CategoryItem category;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => Container(
    height: 77,
    padding: const EdgeInsets.symmetric(horizontal: 19),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(13),
    ),
    child: Row(
      children: [
        Container(
          width: 39,
          height: 39,
          decoration: BoxDecoration(
            color: category.accent,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(
            category.icon,
            color: category.accent == const Color(0xFF8078F9)
                ? Colors.white
                : Colors.black,
            size: 22,
          ),
        ),
        const SizedBox(width: 15),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                category.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                category.isCustom ? 'Custom' : 'Default',
                style: const TextStyle(fontSize: 13),
              ),
            ],
          ),
        ),
        IconButton(
          onPressed: onEdit,
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.edit, size: 19, color: Color(0xFF686963)),
        ),
        IconButton(
          onPressed: onDelete,
          visualDensity: VisualDensity.compact,
          icon: const Icon(
            Icons.delete_outline,
            size: 21,
            color: Color(0xFF45556C),
          ),
        ),
      ],
    ),
  );
}
