import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

import 'package:hisaabmitra/config/database_config.dart';

class UserCategory {
  const UserCategory({
    required this.id,
    required this.name,
    required this.type,
    required this.icon,
    required this.isCustom,
  });

  final String id;
  final String name;
  final String type;
  final IconData icon;
  final bool isCustom;

  Map<String, Object> toJson() => {
    'name': name,
    'type': type,
    'iconCodePoint': icon.codePoint,
    'isCustom': isCustom,
  };

  factory UserCategory.fromSnapshot(String id, String type, Map value) {
    final codePoint = int.tryParse(value['iconCodePoint']?.toString() ?? '');
    return UserCategory(
      id: id,
      name: value['name']?.toString() ?? '',
      type: type,
      icon: CategoryService.iconFor(codePoint),
      isCustom: value['isCustom'] == true,
    );
  }
}

class CategoryService {
  CategoryService._();

  static const _expense = 'expense';
  static const _income = 'income';

  static final Map<int, IconData> _knownIcons = {
    Icons.restaurant.codePoint: Icons.restaurant,
    Icons.shopping_cart_outlined.codePoint: Icons.shopping_cart_outlined,
    Icons.shopping_bag_outlined.codePoint: Icons.shopping_bag_outlined,
    Icons.directions_car_outlined.codePoint: Icons.directions_car_outlined,
    Icons.receipt_long_outlined.codePoint: Icons.receipt_long_outlined,
    Icons.medical_services_outlined.codePoint: Icons.medical_services_outlined,
    Icons.movie_outlined.codePoint: Icons.movie_outlined,
    Icons.more_horiz.codePoint: Icons.more_horiz,
    Icons.payments_outlined.codePoint: Icons.payments_outlined,
    Icons.laptop_chromebook_outlined.codePoint:
        Icons.laptop_chromebook_outlined,
    Icons.groups_2_outlined.codePoint: Icons.groups_2_outlined,
    Icons.trending_up.codePoint: Icons.trending_up,
    Icons.house_outlined.codePoint: Icons.house_outlined,
    Icons.storefront_outlined.codePoint: Icons.storefront_outlined,
    Icons.card_giftcard_outlined.codePoint: Icons.card_giftcard_outlined,
    Icons.volunteer_activism_outlined.codePoint:
        Icons.volunteer_activism_outlined,
    Icons.insert_chart_outlined.codePoint: Icons.insert_chart_outlined,
  };

  static IconData iconFor(int? codePoint) =>
      _knownIcons[codePoint] ?? Icons.category_outlined;

  static const expenseDefaults = <UserCategory>[
    UserCategory(
      id: 'food',
      name: 'Food',
      type: _expense,
      icon: Icons.restaurant,
      isCustom: false,
    ),
    UserCategory(
      id: 'groceries',
      name: 'Groceries',
      type: _expense,
      icon: Icons.shopping_cart_outlined,
      isCustom: false,
    ),
    UserCategory(
      id: 'shopping',
      name: 'Shopping',
      type: _expense,
      icon: Icons.shopping_bag_outlined,
      isCustom: false,
    ),
    UserCategory(
      id: 'travel',
      name: 'Travel',
      type: _expense,
      icon: Icons.directions_car_outlined,
      isCustom: false,
    ),
    UserCategory(
      id: 'bills',
      name: 'Bills',
      type: _expense,
      icon: Icons.receipt_long_outlined,
      isCustom: false,
    ),
    UserCategory(
      id: 'medical',
      name: 'Medical',
      type: _expense,
      icon: Icons.medical_services_outlined,
      isCustom: false,
    ),
    UserCategory(
      id: 'entertainment',
      name: 'Entertainment',
      type: _expense,
      icon: Icons.movie_outlined,
      isCustom: false,
    ),
    UserCategory(
      id: 'other',
      name: 'Other',
      type: _expense,
      icon: Icons.more_horiz,
      isCustom: false,
    ),
  ];

  static const incomeDefaults = <UserCategory>[
    UserCategory(
      id: 'salary',
      name: 'Salary',
      type: _income,
      icon: Icons.payments_outlined,
      isCustom: false,
    ),
    UserCategory(
      id: 'groceries',
      name: 'Groceries',
      type: _income,
      icon: Icons.laptop_chromebook_outlined,
      isCustom: false,
    ),
    UserCategory(
      id: 'pocket_money',
      name: 'Pocket Money',
      type: _income,
      icon: Icons.groups_2_outlined,
      isCustom: false,
    ),
    UserCategory(
      id: 'investment',
      name: 'Investment',
      type: _income,
      icon: Icons.trending_up,
      isCustom: false,
    ),
    UserCategory(
      id: 'rental',
      name: 'Rental',
      type: _income,
      icon: Icons.house_outlined,
      isCustom: false,
    ),
    UserCategory(
      id: 'business',
      name: 'Business',
      type: _income,
      icon: Icons.storefront_outlined,
      isCustom: false,
    ),
    UserCategory(
      id: 'gift',
      name: 'Gift',
      type: _income,
      icon: Icons.card_giftcard_outlined,
      isCustom: false,
    ),
    UserCategory(
      id: 'other',
      name: 'Other',
      type: _income,
      icon: Icons.more_horiz,
      isCustom: false,
    ),
  ];

  static FirebaseDatabase get _database => FirebaseDatabase.instanceFor(
    app: Firebase.app(),
    databaseURL: realtimeDatabaseUrl,
  );

  static DatabaseReference _categoriesReference(String uid, String type) =>
      _database.ref('users/$uid/categories/$type');

  static Future<List<UserCategory>> load(String type) async {
    final defaults = type == _expense ? expenseDefaults : incomeDefaults;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return defaults;

    final reference = _categoriesReference(user.uid, type);
    final snapshot = await reference.get();
    if (!snapshot.exists) {
      await reference.set({
        for (final category in defaults)
          category.id: category.toJson(),
      });
      return defaults;
    }

    final value = snapshot.value;
    if (value is! Map) return defaults;
    final categories = <UserCategory>[];
    for (final entry in value.entries) {
      final data = entry.value;
      if (data is Map) {
        final category = UserCategory.fromSnapshot(
          entry.key.toString(),
          type,
          data,
        );
        if (category.name.trim().isNotEmpty) categories.add(category);
      }
    }
    return categories;
  }

  static Future<UserCategory> save({
    required String name,
    required String type,
    required IconData icon,
    String? id,
    required bool isCustom,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw StateError('Please sign in to save categories.');

    final reference = _categoriesReference(user.uid, type);
    final categoryId = id ?? reference.push().key;
    if (categoryId == null) throw StateError('Could not create category ID.');
    final category = UserCategory(
      id: categoryId,
      name: name.trim(),
      type: type,
      icon: icon,
      isCustom: isCustom,
    );
    await reference.child(categoryId).set(category.toJson());
    return category;
  }

  static Future<void> delete(String type, String id) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw StateError('Please sign in to manage categories.');
    await _categoriesReference(user.uid, type).child(id).remove();
  }
}
