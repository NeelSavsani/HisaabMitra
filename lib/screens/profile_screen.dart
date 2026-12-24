import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path_provider/path_provider.dart';

import 'package:hisaabmitra/config/database_config.dart';
import 'package:hisaabmitra/data/currency_options.dart';
import 'package:hisaabmitra/data/language_options.dart';
import 'package:hisaabmitra/screens/add_expense.dart';
import 'package:hisaabmitra/screens/bottom_menu_bar.dart';
import 'package:hisaabmitra/screens/edit_profile_screen.dart';
import 'package:hisaabmitra/screens/transaction_screen.dart';
import 'package:hisaabmitra/screens/reports_screen.dart';
import 'package:hisaabmitra/screens/welcome_screen.dart';
import 'package:hisaabmitra/services/auth_service.dart';
import 'package:hisaabmitra/services/biometric_lock_service.dart';
import 'package:hisaabmitra/widgets/app_toast.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const _background = Color(0xFFFAFAF3);
  static const _border = Color(0xFFE9E5D9);
  static const _muted = Color(0xFFA1A1A1);

  String _currencyCode = 'INR';
  String _budgetCycle = '1st of month';
  DateTime? _selectedBudgetCycleDate;
  String _languageCode = 'en';
  final bool _budgetAlert = false;
  bool _biometricLock = false;
  bool _isLoadingBiometricLock = true;
  bool _isUpdatingBiometricLock = false;
  String? _photoPath;

  @override
  void initState() {
    super.initState();
    _loadProfilePhoto();
    _loadBiometricLock();
  }

  Future<void> _loadBiometricLock() async {
    final user = FirebaseAuth.instance.currentUser;
    var enabled = false;
    if (user != null) {
      try {
        enabled = await BiometricLockService().isEnabled(user.uid);
      } catch (error, stackTrace) {
        debugPrint('Could not load the biometric app lock setting: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    }
    if (!mounted) return;
    setState(() {
      _biometricLock = enabled;
      _isLoadingBiometricLock = false;
    });
  }

  Future<void> _setBiometricLock(bool enabled) async {
    if (_isLoadingBiometricLock || _isUpdatingBiometricLock) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _showMessage('Please sign in again to update App Lock.');
      return;
    }

    setState(() => _isUpdatingBiometricLock = true);
    try {
      final service = BiometricLockService();
      if (enabled && !await service.hasEnrolledBiometrics()) {
        _showMessage('Set up fingerprint or face unlock in device settings.');
        return;
      }

      final authenticated = await service.authenticate(
        reason: enabled
            ? 'Verify your identity to enable App Lock.'
            : 'Verify your identity to disable App Lock.',
      );
      if (!authenticated) {
        _showMessage('Biometric verification was not successful.');
        return;
      }

      await service.setEnabled(user.uid, enabled);
      if (!mounted) return;
      setState(() => _biometricLock = enabled);
      _showMessage(
        enabled
            ? 'Biometric App Lock enabled.'
            : 'Biometric App Lock disabled.',
      );
    } catch (error, stackTrace) {
      debugPrint('Could not update the biometric app lock: $error');
      debugPrintStack(stackTrace: stackTrace);
      _showMessage('Could not update App Lock. Please try again.');
    } finally {
      if (mounted) setState(() => _isUpdatingBiometricLock = false);
    }
  }

  Future<void> _loadProfilePhoto() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    String? photoPath;
    try {
      final snapshot = await FirebaseDatabase.instanceFor(
        app: Firebase.app(),
        databaseURL: realtimeDatabaseUrl,
      ).ref('users/${user.uid}/photoPath').get();
      photoPath = snapshot.value?.toString();
    } catch (error, stackTrace) {
      debugPrint('Could not load the profile photo path: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
    if (photoPath == null || !File(photoPath).existsSync()) {
      try {
        final appDirectory = await getApplicationDocumentsDirectory();
        final photoDirectory = Directory(
          '${appDirectory.path}${Platform.pathSeparator}profile_photos',
        );
        if (await photoDirectory.exists()) {
          final photos = await photoDirectory
              .list()
              .where(
                (entity) =>
                    entity is File &&
                    entity.uri.pathSegments.last.startsWith(
                      '${user.uid}_profile.',
                    ),
              )
              .cast<File>()
              .toList();
          photos.sort(
            (first, second) =>
                second.lastModifiedSync().compareTo(first.lastModifiedSync()),
          );
          photoPath = photos.isEmpty ? null : photos.first.path;
        }
      } catch (error, stackTrace) {
        debugPrint('Could not find the locally saved profile photo: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    }
    if (!mounted) return;
    setState(() {
      _photoPath = photoPath != null && File(photoPath).existsSync()
          ? photoPath
          : null;
    });
  }

  Future<void> _chooseBudgetCycle() async {
    final now = DateTime.now();
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: _selectedBudgetCycleDate ?? now,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
    );
    if (pickedDate == null || !mounted) return;
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    setState(() {
      _selectedBudgetCycleDate = pickedDate;
      _budgetCycle =
          '${pickedDate.day} ${months[pickedDate.month - 1]} ${pickedDate.year}';
    });
  }

  void _showMessage(String message) {
    AppToast.show(context, message);
  }

  Future<void> _chooseCurrency() async {
    final currency = await showModalBottomSheet<CurrencyOption>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black26,
      builder: (_) => _CurrencyPickerSheet(selectedCode: _currencyCode),
    );
    if (currency != null && mounted) {
      setState(() => _currencyCode = currency.code);
    }
  }

  Future<void> _chooseLanguage() async {
    final language = await showModalBottomSheet<LanguageOption>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black26,
      builder: (_) => _LanguagePickerSheet(selectedCode: _languageCode),
    );
    if (language != null && mounted) {
      setState(() => _languageCode = language.shortName);
    }
  }

  Future<void> _logOut() async {
    await AuthService().signOut();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const WelcomeScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final name = user?.displayName?.trim().isNotEmpty == true
        ? user!.displayName!.trim()
        : (user?.email?.split('@').first ?? 'User');
    final email = user?.email ?? '';
    final selectedCurrency = currencyOptions.firstWhere(
      (item) => item.code == _currencyCode,
    );
    final selectedLanguage = languageOptions.firstWhere(
      (item) => item.shortName == _languageCode,
    );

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
          backgroundColor: const Color(0xFF8078F9),
          foregroundColor: Colors.white,
          elevation: 0,
          shape: const CircleBorder(),
          child: const Icon(Icons.add, size: 32),
        ),
      ),
      bottomNavigationBar: BottomMenuBar(
        selectedTab: BottomMenuTab.profile,
        onHomeTap: () =>
            Navigator.of(context).popUntil((route) => route.isFirst),
        onReportsTap: () => Navigator.of(context).push(
          PageRouteBuilder<void>(
            pageBuilder: (_, __, ___) => const ReportsScreen(),
            transitionDuration: Duration.zero,
            reverseTransitionDuration: Duration.zero,
            transitionsBuilder: (_, __, ___, child) => child,
          ),
        ),
        onTransactionsTap: () => Navigator.of(context).push(
          PageRouteBuilder<void>(
            pageBuilder: (_, __, ___) => const TransactionScreen(),
            transitionDuration: Duration.zero,
            reverseTransitionDuration: Duration.zero,
            transitionsBuilder: (_, __, ___, child) => child,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text(
                    'Profile',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
              const SizedBox(height: 19),
              _profileCard(user, name, email),
              const SizedBox(height: 23),
              const _SectionLabel('PREFERENCES'),
              const SizedBox(height: 8),
              _SettingsGroup(
                children: [
                  _SettingRow(
                    icon: Icons.currency_rupee_rounded,
                    title: 'Default Currency',
                    subtitle: 'Applied across hisaab entries & tabs',
                    value: selectedCurrency.symbol == selectedCurrency.code
                        ? selectedCurrency.code
                        : '${selectedCurrency.symbol} ${selectedCurrency.code}',
                    onTap: _chooseCurrency,
                  ),
                  _SettingRow(
                    icon: Icons.calendar_month_outlined,
                    title: 'Budget Cycle',
                    subtitle: 'Monthly reset & summary date',
                    value: _budgetCycle,
                    onTap: _chooseBudgetCycle,
                  ),
                  _SettingRow(
                    icon: Icons.language_rounded,
                    title: 'App Language',
                    value:
                        '${selectedLanguage.fullName} (${selectedLanguage.shortName.toUpperCase()})',
                    onTap: _chooseLanguage,
                  ),
                ],
              ),
              const SizedBox(height: 17),
              const _SectionLabel('NOTIFICATIONS & REMINDERS'),
              const SizedBox(height: 8),
              _SettingsGroup(
                children: [
                  _SettingRow(
                    icon: Icons.notifications_active_outlined,
                    title: '80% Budget Threshold Alert',
                    subtitle: 'Discreet warning before you overspend',
                    isLast: true,
                    trailing: _Toggle(
                      value: _budgetAlert,
                      onChanged: (_) => _showMessage('Coming soon.'),
                    ),
                    onTap: () => _showMessage('Coming soon.'),
                  ),
                ],
              ),
              const SizedBox(height: 17),
              const _SectionLabel('SECURITY'),
              const SizedBox(height: 8),
              _SettingsGroup(
                children: [
                  _SettingRow(
                    icon: Icons.fingerprint_rounded,
                    title: 'Biometric App Lock',
                    subtitle: 'Require Face ID / Touch ID on app open',
                    isLast: true,
                    trailing: _Toggle(
                      value: _biometricLock,
                      onChanged: _setBiometricLock,
                    ),
                    onTap: () => _setBiometricLock(!_biometricLock),
                  ),
                ],
              ),
              const SizedBox(height: 17),
              const _SectionLabel('SUPPORT & SHARE'),
              const SizedBox(height: 8),
              _SettingsGroup(
                children: [
                  _ActionRow(
                    icon: Icons.support_outlined,
                    label: 'Contact HisaabMitra Support',
                    onTap: () => _showMessage('Support options coming soon.'),
                  ),
                  _ActionRow(
                    icon: Icons.star_border_rounded,
                    label: 'Rate HisaabMitra',
                    onTap: () => _showMessage('Thank you for your support!'),
                  ),
                  _ActionRow(
                    icon: Icons.share_outlined,
                    label: 'Share HisaabMitra',
                    isLast: true,
                    onTap: () => _showMessage('Sharing options coming soon.'),
                  ),
                  _ActionRow(
                    label: 'Download SamVibhag',
                    isLast: true,
                    imageAssetPath: 'assets/images/SamVibhag.png',
                    onTap: () => _showMessage('Sharing options coming soon.'),
                  ),
                ],
              ),
              const SizedBox(height: 17),
              const _SectionLabel('PRIVACY & POLICY'),
              const SizedBox(height: 8),
              _SettingsGroup(
                children: [
                  _ActionRow(
                    icon: Icons.security_rounded,
                    label: 'Privacy and Policy',
                    isLast: true,
                    onTap: () => _showMessage('Privacy policy coming soon.'),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 56,
                child: OutlinedButton.icon(
                  onPressed: _logOut,
                  icon: const Icon(Icons.logout_rounded, size: 18, weight: 600),
                  label: const Text('Log Out', style: TextStyle(fontSize: 14)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFFF3150),
                    side: const BorderSide(color: _border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(17),
                    ),
                    backgroundColor: Colors.white,
                    textStyle: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _profileCard(User? user, String name, String email) {
    final localPhoto = _photoPath;
    final ImageProvider? photo =
        localPhoto != null && File(localPhoto).existsSync()
        ? FileImage(File(localPhoto))
        : user?.photoURL == null
        ? null
        : NetworkImage(user!.photoURL!);
    return Container(
      height: 140,
      padding: const EdgeInsets.symmetric(horizontal: 22),
      decoration: BoxDecoration(
        color: const Color(0xFF171614),
        borderRadius: BorderRadius.circular(17),
      ),
      child: Stack(
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(
                    color: Color(0xFFFDDC35),
                    shape: BoxShape.circle,
                  ),
                  child: CircleAvatar(
                    radius: 30,
                    backgroundColor: const Color(0xFFF1EFFF),
                    backgroundImage: photo,
                    child: photo == null
                        ? Text(
                            name.isEmpty ? 'U' : name[0].toUpperCase(),
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF8078F9),
                            ),
                          )
                        : null,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFD0CFCD),
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            top: 10,
            right: 0,
            child: OutlinedButton.icon(
              onPressed: () async {
                await Navigator.of(context).push<bool>(
                  MaterialPageRoute<bool>(
                    builder: (_) => const EditProfileScreen(),
                  ),
                );
                if (mounted) {
                  await _loadProfilePhoto();
                  setState(() {});
                }
              },
              icon: const Icon(Icons.edit_outlined, size: 12),
              label: const Text('Edit'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Color(0xFF454443)),
                backgroundColor: const Color(0xFF292826),
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 0,
                ),
                minimumSize: const Size(60, 27),
                textStyle: const TextStyle(fontSize: 11),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Text(
    label,
    style: const TextStyle(
      color: Color(0xFFA2A2A2),
      fontSize: 12,
      letterSpacing: 1,
      fontWeight: FontWeight.w700,
    ),
  );
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: const Color(0xFFE9E5D9)),
      borderRadius: BorderRadius.circular(17),
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(17),
      child: Column(children: children),
    ),
  );
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.icon,
    required this.title,
    this.subtitle,
    this.value,
    this.trailing,
    this.onTap,
    this.isLast = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool isLast;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : const Border(bottom: BorderSide(color: Color(0xFFECE8DF))),
      ),
      child: Row(
        children: [
          _IconBox(icon: icon),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!.trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _ProfileScreenState._muted,
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (value != null) ...[
            Text(
              value!,
              style: const TextStyle(fontSize: 11, color: Color(0xFF424242)),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: _ProfileScreenState._muted,
            ),
          ],
          if (trailing != null) trailing!,
        ],
      ),
    ),
  );
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    this.icon,
    required this.label,
    required this.onTap,
    this.imageAssetPath,
    this.isLast = false,
  }) : assert(icon != null || imageAssetPath != null);

  final IconData? icon;
  final String label;
  final VoidCallback onTap;
  final String? imageAssetPath;
  final bool isLast;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      height: 55,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : const Border(bottom: BorderSide(color: Color(0xFFECE8DF))),
      ),
      child: Row(
        children: [
          _IconBox(icon: icon, imageAssetPath: imageAssetPath),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            ),
          ),
          const Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: Color(0xFFA1A1A1),
          ),
        ],
      ),
    ),
  );
}

class _IconBox extends StatelessWidget {
  const _IconBox({this.icon, this.imageAssetPath});

  final IconData? icon;
  final String? imageAssetPath;

  @override
  Widget build(BuildContext context) => Container(
    width: 32,
    height: 32,
    decoration: BoxDecoration(
      color: const Color(0xFFFAF9F5),
      border: Border.all(color: const Color(0xFFE9E5D9)),
      borderRadius: BorderRadius.circular(8),
    ),
    child: imageAssetPath == null
        ? Icon(icon!, size: 17, color: const Color(0xFF484848))
        : Padding(
            padding: const EdgeInsets.all(2),
            child: Image.asset(imageAssetPath!, fit: BoxFit.contain),
          ),
  );
}

class _Toggle extends StatelessWidget {
  const _Toggle({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Switch(
    value: value,
    onChanged: onChanged,
    activeTrackColor: const Color(0xFF171614),
    activeThumbColor: Colors.white,
    inactiveTrackColor: const Color(0xFFD8D8D8),
    inactiveThumbColor: Colors.white,
    trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );
}

class _CurrencyPickerSheet extends StatefulWidget {
  const _CurrencyPickerSheet({required this.selectedCode});

  final String selectedCode;

  @override
  State<_CurrencyPickerSheet> createState() => _CurrencyPickerSheetState();
}

class _CurrencyPickerSheetState extends State<_CurrencyPickerSheet> {
  static const _featuredCodes = [
    'INR',
    'USD',
    'EUR',
    'GBP',
    'JPY',
    'CNY',
    'CHF',
    'KRW',
    'RUB',
    'SAR',
    'ZAR',
  ];

  final _searchController = TextEditingController();
  String _query = '';

  List<CurrencyOption> get _currencies {
    final query = _query.trim().toLowerCase();
    final terms = query.isEmpty
        ? const <String>[]
        : query.split(RegExp(r'\s+'));
    final results = currencyOptions.where((currency) {
      final searchable = currency.searchableText;
      return terms.every(searchable.contains);
    }).toList();

    results.sort((a, b) {
      if (a.code == widget.selectedCode) return -1;
      if (b.code == widget.selectedCode) return 1;
      final rankA = _featuredCodes.indexOf(a.code);
      final rankB = _featuredCodes.indexOf(b.code);
      final normalizedA = rankA < 0 ? _featuredCodes.length : rankA;
      final normalizedB = rankB < 0 ? _featuredCodes.length : rankB;
      final priority = normalizedA.compareTo(normalizedB);
      return priority != 0 ? priority : a.name.compareTo(b.name);
    });
    return results;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final currencies = _currencies;
    final availableHeight =
        (MediaQuery.sizeOf(context).height -
                MediaQuery.viewInsetsOf(context).bottom)
            .clamp(0.0, double.infinity)
            .toDouble();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: availableHeight * .9,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                const SizedBox(height: 20),
                Container(
                  width: 36,
                  height: 5,
                  decoration: BoxDecoration(
                    color: const Color(0xFFC9C8D2),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 9, 20, 12),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Choose Currency',
                      style: GoogleFonts.chewy(
                        fontSize: 15,
                        color: const Color(0xFF151515),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: SizedBox(
                    height: 46,
                    child: TextField(
                      controller: _searchController,
                      onChanged: (value) => setState(() => _query = value),
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: 'Search currency or country code',
                        hintStyle: const TextStyle(
                          color: Color(0xFF343434),
                          fontSize: 12,
                        ),
                        prefixIcon: const Icon(
                          Icons.search_rounded,
                          color: Color(0xFF454545),
                          size: 21,
                        ),
                        suffixIcon: _query.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear search',
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _query = '');
                                },
                                icon: const Icon(Icons.close_rounded, size: 18),
                              ),
                        filled: true,
                        fillColor: const Color(0xFFFAF9F5),
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 12,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(13),
                          borderSide: const BorderSide(
                            color: Color(0xFFE9E5D9),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(13),
                          borderSide: const BorderSide(
                            color: Color(0xFF8078F9),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: currencies.isEmpty
                      ? const Center(
                          child: Text(
                            'No currencies found',
                            style: TextStyle(color: Color(0xFF777777)),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          itemCount: currencies.length,
                          separatorBuilder: (_, __) => const Divider(
                            height: 1,
                            color: Color(0xFFE9E5D9),
                          ),
                          itemBuilder: (context, index) {
                            final currency = currencies[index];
                            final isSelected =
                                currency.code == widget.selectedCode;
                            return InkWell(
                              onTap: () => Navigator.of(context).pop(currency),
                              child: SizedBox(
                                height: 54,
                                child: Row(
                                  children: [
                                    Container(
                                      width: 34,
                                      height: 34,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFAF9F5),
                                        border: Border.all(
                                          color: const Color(0xFFE9E5D9),
                                        ),
                                        shape: BoxShape.circle,
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.all(4),
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            currency.symbol,
                                            maxLines: 1,
                                            softWrap: false,
                                            style: const TextStyle(
                                              fontSize: 16,
                                              color: Color(0xFF414141),
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            currency.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 14,
                                              color: Color(0xFF151515),
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            currency.code,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: Color(0xFF343434),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (isSelected)
                                      const Icon(
                                        Icons.check_circle_rounded,
                                        size: 18,
                                        color: Color(0xFF454545),
                                      ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LanguagePickerSheet extends StatefulWidget {
  const _LanguagePickerSheet({required this.selectedCode});

  final String selectedCode;

  @override
  State<_LanguagePickerSheet> createState() => _LanguagePickerSheetState();
}

class _LanguagePickerSheetState extends State<_LanguagePickerSheet> {
  final _searchController = TextEditingController();
  String _query = '';

  List<LanguageOption> get _languages {
    final query = _query.trim().toLowerCase();
    final terms = query.isEmpty
        ? const <String>[]
        : query.split(RegExp(r'\s+'));
    return languageOptions
        .where((language) => terms.every(language.searchableText.contains))
        .toList();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final languages = _languages;
    final availableHeight =
        (MediaQuery.sizeOf(context).height -
                MediaQuery.viewInsetsOf(context).bottom)
            .clamp(0.0, double.infinity)
            .toDouble();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: availableHeight * .9,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                const SizedBox(height: 20),
                Container(
                  width: 36,
                  height: 5,
                  decoration: BoxDecoration(
                    color: const Color(0xFFC9C8D2),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 9, 20, 12),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Choose Language',
                      style: GoogleFonts.chewy(
                        fontSize: 15,
                        color: const Color(0xFF151515),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: SizedBox(
                    height: 46,
                    child: TextField(
                      controller: _searchController,
                      onChanged: (value) => setState(() => _query = value),
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: 'Search language or short name',
                        hintStyle: const TextStyle(
                          color: Color(0xFF343434),
                          fontSize: 12,
                        ),
                        prefixIcon: const Icon(
                          Icons.search_rounded,
                          color: Color(0xFF454545),
                          size: 21,
                        ),
                        suffixIcon: _query.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear search',
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _query = '');
                                },
                                icon: const Icon(Icons.close_rounded, size: 18),
                              ),
                        filled: true,
                        fillColor: const Color(0xFFFAF9F5),
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 12,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(13),
                          borderSide: const BorderSide(
                            color: Color(0xFFE9E5D9),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(13),
                          borderSide: const BorderSide(
                            color: Color(0xFF8078F9),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: languages.isEmpty
                      ? const Center(
                          child: Text(
                            'No languages found',
                            style: TextStyle(color: Color(0xFF777777)),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          itemCount: languages.length,
                          separatorBuilder: (_, __) => const Divider(
                            height: 1,
                            color: Color(0xFFE9E5D9),
                          ),
                          itemBuilder: (context, index) {
                            final language = languages[index];
                            final isSelected =
                                language.shortName == widget.selectedCode;
                            return InkWell(
                              onTap: () => Navigator.of(context).pop(language),
                              child: SizedBox(
                                height: 54,
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            language.fullName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 14,
                                              color: Color(0xFF151515),
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            language.shortName.toUpperCase(),
                                            style: const TextStyle(
                                              fontSize: 13,
                                              color: Color(0xFF343434),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (isSelected)
                                      const Icon(
                                        Icons.check_circle_rounded,
                                        size: 18,
                                        color: Color(0xFF454545),
                                      ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
