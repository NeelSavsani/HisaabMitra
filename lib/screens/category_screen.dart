import 'package:flutter/material.dart';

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

  static const _expenseCategories = <_CategoryItem>[
    _CategoryItem('Food', Icons.restaurant, _expenseColor),
    _CategoryItem('Groceries', Icons.shopping_cart_outlined, _expenseColor),
    _CategoryItem('Shopping', Icons.shopping_bag_outlined, _expenseColor),
    _CategoryItem('Travel', Icons.directions_car_outlined, _expenseColor),
    _CategoryItem('Bills', Icons.receipt_long_outlined, _expenseColor),
    _CategoryItem('Medical', Icons.medical_services_outlined, _expenseColor),
    _CategoryItem('Entertainment', Icons.theater_comedy_outlined, _expenseColor),
    _CategoryItem('Other', Icons.more_horiz, _expenseColor),
  ];

  static const _incomeCategories = <_CategoryItem>[
    _CategoryItem('Salary', Icons.payments_outlined, _incomeColor),
    _CategoryItem(
      'Groceries',
      Icons.laptop_chromebook_outlined,
      _incomeColor,
    ),
    _CategoryItem('Pocket Money', Icons.groups_2_outlined, _incomeColor),
    _CategoryItem('Investment', Icons.trending_up, _incomeColor),
    _CategoryItem('Rental', Icons.house_outlined, _incomeColor),
    _CategoryItem('Business', Icons.storefront_outlined, _incomeColor),
    _CategoryItem('Gift', Icons.card_giftcard_outlined, _incomeColor),
    _CategoryItem('Other', Icons.more_horiz, _incomeColor),
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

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
                      _CategoryTile(category: category),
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
                  onPressed: () {},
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

class _CategoryItem {
  const _CategoryItem(this.name, this.icon, this.accent);

  final String name;
  final IconData icon;
  final Color accent;
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({required this.category});

  final _CategoryItem category;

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
              const Text('Default', style: TextStyle(fontSize: 13)),
            ],
          ),
        ),
        IconButton(
          onPressed: () {},
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.edit, size: 19, color: Color(0xFF686963)),
        ),
        IconButton(
          onPressed: () {},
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
