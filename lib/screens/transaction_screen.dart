import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:file_saver/file_saver.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hisaabmitra/config/database_config.dart';
import 'package:hisaabmitra/screens/add_expense.dart';
import 'package:hisaabmitra/screens/bottom_menu_bar.dart';
import 'package:hisaabmitra/screens/transaction_detail_screen.dart';
import 'package:hisaabmitra/screens/transaction_tile.dart';
import 'package:hisaabmitra/screens/profile_screen.dart';
import 'package:hisaabmitra/screens/reports_screen.dart';
import 'package:hisaabmitra/services/transaction_pdf_exporter.dart';
import 'package:hisaabmitra/widgets/app_toast.dart';

class TransactionScreen extends StatefulWidget {
  const TransactionScreen({super.key});

  @override
  State<TransactionScreen> createState() => _TransactionScreenState();
}

class _TransactionScreenState extends State<TransactionScreen> {
  final Map<_ExpenseFilterType, int> _selectedFilters = {};
  final List<_ExpenseFilterType> _filterOrder = [];
  String _searchQuery = '';

  static const List<_ExpenseFilterType> _defaultFilterOrder = [
    _ExpenseFilterType.date,
    _ExpenseFilterType.status,
    _ExpenseFilterType.amount,
    _ExpenseFilterType.paymentMode,
  ];

  String _filterLabel(_ExpenseFilterType type) {
    final selectedIndex = _selectedFilters[type];
    if (selectedIndex == null) {
      return switch (type) {
        _ExpenseFilterType.date => 'Date',
        _ExpenseFilterType.status => 'Status',
        _ExpenseFilterType.amount => 'Amount',
        _ExpenseFilterType.paymentMode => 'Payment Mode',
      };
    }

    final labels = switch (type) {
      _ExpenseFilterType.date => const [
        'This Month',
        'Last 30 days',
        'Last 90 days',
      ],
      _ExpenseFilterType.status => const ['Expense', 'Income'],
      _ExpenseFilterType.amount => const [
        'Up to ₹200',
        '₹200 - ₹500',
        '₹500 - ₹2,000',
        'Above ₹2,000',
      ],
      _ExpenseFilterType.paymentMode => const [
        'UPI',
        'Cash',
        'Card',
        'Net Banking',
        'Other',
      ],
    };
    return labels[selectedIndex];
  }

  List<_ExpenseFilterType> get _orderedFilters => [
    ..._filterOrder,
    ..._defaultFilterOrder.where((type) => !_filterOrder.contains(type)),
  ];

  DatabaseReference? _transactionsReference() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;
    return FirebaseDatabase.instanceFor(
      app: Firebase.app(),
      databaseURL: realtimeDatabaseUrl,
    ).ref('users/${user.uid}/transactions');
  }

  List<_ExpenseTransaction> _filterTransactions(
    List<_ExpenseTransaction> transactions,
  ) {
    final now = DateTime.now();
    return transactions.where((transaction) {
      final date = transaction.date;
      final dateFilter = _selectedFilters[_ExpenseFilterType.date];
      if (dateFilter == 0 &&
          (date.year != now.year || date.month != now.month)) {
        return false;
      }
      if (dateFilter == 1 &&
          (date.isAfter(now) || now.difference(date).inDays > 30)) {
        return false;
      }
      if (dateFilter == 2 &&
          (date.isAfter(now) || now.difference(date).inDays > 90)) {
        return false;
      }

      final statusFilter = _selectedFilters[_ExpenseFilterType.status];
      if (statusFilter != null &&
          transaction.type != (statusFilter == 0 ? 'expense' : 'income')) {
        return false;
      }

      final amountFilter = _selectedFilters[_ExpenseFilterType.amount];
      if (amountFilter == 0 && transaction.amount > 200) return false;
      if (amountFilter == 1 &&
          (transaction.amount <= 200 || transaction.amount > 500)) {
        return false;
      }
      if (amountFilter == 2 &&
          (transaction.amount <= 500 || transaction.amount > 2000)) {
        return false;
      }
      if (amountFilter == 3 && transaction.amount <= 2000) return false;

      final paymentFilter = _selectedFilters[_ExpenseFilterType.paymentMode];
      if (paymentFilter != null &&
          transaction.paymentMode.toLowerCase() !=
              const [
                'upi',
                'cash',
                'card',
                'net banking',
                'other',
              ][paymentFilter]) {
        return false;
      }

      if (_searchQuery.isNotEmpty &&
          !transaction.title.toLowerCase().contains(_searchQuery) &&
          !transaction.category.toLowerCase().contains(_searchQuery) &&
          !transaction.paymentMode.toLowerCase().contains(_searchQuery)) {
        return false;
      }
      return true;
    }).toList()..sort((a, b) => b.date.compareTo(a.date));
  }

  Widget _buildTransactionList() {
    return StreamBuilder<DatabaseEvent>(
      stream: _transactionsReference()?.onValue,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: Text('Could not load transactions.')),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: CircularProgressIndicator()),
          );
        }

        final transactions = _filterTransactions(
          _readExpenseTransactions(snapshot.data?.snapshot.value),
        );
        if (transactions.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: Text('No transactions found')),
          );
        }

        final groups = <DateTime, List<_ExpenseTransaction>>{};
        for (final transaction in transactions) {
          final date = transaction.date;
          final day = DateTime(date.year, date.month, date.day);
          groups.putIfAbsent(day, () => []).add(transaction);
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final entry in groups.entries) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  _expenseGroupLabel(entry.key),
                  style: GoogleFonts.chewy(fontSize: 16),
                ),
              ),
              for (final transaction in entry.value)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: TransactionTile(
                    type: transaction.type,
                    amount: transaction.amount,
                    date: transaction.date,
                    title: transaction.title,
                    paymentMode: transaction.paymentMode,
                    colorIndex: transaction.colorIndex,
                    onTap: () {
                      final userId = FirebaseAuth.instance.currentUser?.uid;
                      if (userId == null) return;
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => TransactionDetailScreen(
                            userId: userId,
                            transactionId: transaction.id,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              const SizedBox(height: 4),
            ],
          ],
        );
      },
    );
  }

  Future<void> _openFilter(_ExpenseFilterType type) async {
    final selectedIndex = await _showExpenseFilterDialog(
      context,
      type,
      _selectedFilters[type],
      onClear: () {
        if (!mounted) return;
        setState(() {
          _selectedFilters.remove(type);
          _filterOrder.remove(type);
        });
      },
    );
    if (!mounted || selectedIndex == null) return;
    setState(() {
      _selectedFilters[type] = selectedIndex;
      _filterOrder.remove(type);
      _filterOrder.insert(0, type);
    });
  }

  void _openAddExpense(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const AddExpenseScreen()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFAFAF3),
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
          onPressed: () => _openAddExpense(context),
          tooltip: 'Add Expense',
          backgroundColor: const Color(0xFF8078F9),
          foregroundColor: Colors.white,
          elevation: 0,
          shape: const CircleBorder(),
          child: const Icon(Icons.add, size: 32),
        ),
      ),
      bottomNavigationBar: BottomMenuBar(
        selectedTab: BottomMenuTab.transactions,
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
        onProfileTap: () => Navigator.of(context).push(
          PageRouteBuilder<void>(
            pageBuilder: (_, __, ___) => const ProfileScreen(),
            transitionDuration: Duration.zero,
            reverseTransitionDuration: Duration.zero,
            transitionsBuilder: (_, __, ___, child) => child,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Transactions',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => _showDownloadDialog(context),
                      tooltip: 'Download transactions',
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xFF8078F9),
                        foregroundColor: Colors.white,
                        fixedSize: const Size(30, 30),
                      ),
                      icon: const Icon(Icons.file_download_outlined),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  height: 46,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE9E9E6),
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: TextField(
                    textInputAction: TextInputAction.search,
                    onChanged: (value) => setState(
                      () => _searchQuery = value.trim().toLowerCase(),
                    ),
                    decoration: InputDecoration(
                      hintText: 'Search Transactions',
                      prefixIcon: Icon(Icons.search, color: Colors.black),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final type in _orderedFilters)
                        _ExpenseFilterChip(
                          label: _filterLabel(type),
                          selected: _selectedFilters.containsKey(type),
                          onTap: () => _openFilter(type),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                _buildTransactionList(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

List<_ExpenseTransaction> _readExpenseTransactions(Object? value) {
  if (value is! Map) return [];

  final transactions = <_ExpenseTransaction>[];
  for (final entry in value.entries) {
    final raw = entry.value;
    if (raw is! Map) continue;
    final data = Map<String, dynamic>.from(raw);
    final amount = double.tryParse(data['amount']?.toString() ?? '');
    final timestamp = int.tryParse(data['createdAt']?.toString() ?? '');
    final type = data['type']?.toString().toLowerCase();
    if (amount == null ||
        timestamp == null ||
        (type != 'expense' && type != 'income')) {
      continue;
    }
    transactions.add(
      _ExpenseTransaction(
        type: type!,
        amount: amount,
        date: DateTime.fromMillisecondsSinceEpoch(timestamp),
        title: data['title']?.toString().trim().isNotEmpty == true
            ? data['title'].toString().trim()
            : 'Transaction',
        category: data['category']?.toString() ?? '',
        paymentMode: data['paymentMode']?.toString() ?? '',
        id: entry.key.toString(),
        colorIndex: 0,
      ),
    );
  }
  transactions.sort((a, b) => a.id.compareTo(b.id));
  if (transactions.isNotEmpty) {
    final randomStart = transactions.first.id.hashCode % 3;
    for (var index = 0; index < transactions.length; index++) {
      transactions[index] = transactions[index].withColorIndex(
        (randomStart + index) % 3,
      );
    }
  }
  transactions.sort((a, b) => b.date.compareTo(a.date));
  return transactions;
}

String _expenseGroupLabel(DateTime date) {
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
  const weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(date.year, date.month, date.day);
  final dateLabel = '${date.day} ${months[date.month - 1]}';
  if (day == today) return 'Today, $dateLabel';
  if (day == today.subtract(const Duration(days: 1))) {
    return 'Yesterday, $dateLabel';
  }
  return '${weekdays[date.weekday - 1]}, $dateLabel';
}

class _ExpenseTransaction {
  const _ExpenseTransaction({
    required this.type,
    required this.amount,
    required this.date,
    required this.title,
    required this.category,
    required this.paymentMode,
    required this.id,
    required this.colorIndex,
  });

  final String type;
  final double amount;
  final DateTime date;
  final String title;
  final String category;
  final String paymentMode;
  final String id;
  final int colorIndex;

  _ExpenseTransaction withColorIndex(int index) => _ExpenseTransaction(
    type: type,
    amount: amount,
    date: date,
    title: title,
    category: category,
    paymentMode: paymentMode,
    id: id,
    colorIndex: index,
  );
}

class _ExpenseFilterChip extends StatelessWidget {
  const _ExpenseFilterChip({
    required this.label,
    required this.onTap,
    this.selected = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: selected ? const Color(0xFF8078F9) : const Color(0xFFE9E9E6),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    color: selected ? Colors.white : Colors.black,
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: selected ? Colors.white : Colors.black,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum _ExpenseFilterType { date, status, amount, paymentMode }

class _ExpenseFilterOption {
  const _ExpenseFilterOption({
    required this.label,
    this.icon,
    this.iconColor,
    this.iconBackgroundColor,
    this.bold = false,
  });

  final String label;
  final IconData? icon;
  final Color? iconColor;
  final Color? iconBackgroundColor;
  final bool bold;
}

Future<void> _showDownloadDialog(BuildContext context) {
  final user = FirebaseAuth.instance.currentUser;
  final username = user?.displayName?.trim().isNotEmpty == true
      ? user!.displayName!.trim()
      : (user?.email?.split('@').first ?? 'User');
  final email = user?.email ?? '';
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close download options',
    barrierColor: Colors.black.withValues(alpha: 0.38),
    transitionDuration: const Duration(milliseconds: 300),
    pageBuilder: (context, animation, secondaryAnimation) => _DownloadDialog(
      userId: user?.uid ?? '',
      username: username,
      email: email,
    ),
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final slide = Tween<Offset>(
        begin: const Offset(0, 1),
        end: Offset.zero,
      ).animate(CurvedAnimation(parent: animation, curve: Curves.linear));
      return SlideTransition(position: slide, child: child);
    },
  );
}

class _DownloadDialog extends StatefulWidget {
  const _DownloadDialog({
    required this.userId,
    required this.username,
    required this.email,
  });

  final String userId;
  final String username;
  final String email;

  @override
  State<_DownloadDialog> createState() => _DownloadDialogState();
}

class _DownloadDialogState extends State<_DownloadDialog> {
  static const Color _primaryColor = Color(0xFF8078F9);
  static const MethodChannel _downloadChannel = MethodChannel(
    'hisaabmitra/download',
  );
  String _selectedDateRange = 'All Time';
  String _selectedFormat = 'PDF';
  DateTime? _customStartDate;
  DateTime? _customEndDate;
  bool _isDownloading = false;
  String? _downloadError;

  Future<String?> _download({
    String? formatOverride,
    DateTime? startDateOverride,
    DateTime? endDateOverride,
    bool useCustomDateRange = false,
  }) async {
    final format = formatOverride ?? _selectedFormat;
    final dateRange = useCustomDateRange ? 'Custom' : _selectedDateRange;
    final startDate = useCustomDateRange ? startDateOverride : _customStartDate;
    final endDate = useCustomDateRange ? endDateOverride : _customEndDate;

    if (format != 'PDF') {
      return 'Choose PDF format to download the statement.';
    }
    if (widget.userId.isEmpty) {
      return 'Please sign in to download your transactions.';
    }
    if (dateRange == 'Custom' && (startDate == null || endDate == null)) {
      return 'Choose both a start date and an end date.';
    }

    setState(() => _isDownloading = true);
    try {
      final database = FirebaseDatabase.instanceFor(
        app: Firebase.app(),
        databaseURL: realtimeDatabaseUrl,
      );
      final snapshots = await Future.wait<DataSnapshot>([
        database.ref('users/${widget.userId}').get(),
        database.ref('users/${widget.userId}/transactions').get(),
      ]);
      final profileValue = snapshots[0].value;
      final profile = profileValue is Map
          ? Map<String, dynamic>.from(profileValue)
          : <String, dynamic>{};
      final username = profile['name']?.toString().trim().isNotEmpty == true
          ? profile['name'].toString().trim()
          : widget.username;
      final email = profile['email']?.toString().trim().isNotEmpty == true
          ? profile['email'].toString().trim()
          : widget.email;
      final allTransactions = _readExpenseTransactions(snapshots[1].value);
      final range = _downloadRange(
        DateTime.now(),
        dateRange,
        startDate,
        endDate,
      );
      final transactions = allTransactions.where((transaction) {
        if (range.start != null && transaction.date.isBefore(range.start!)) {
          return false;
        }
        if (range.end != null && !transaction.date.isBefore(range.end!)) {
          return false;
        }
        return true;
      }).toList()..sort((a, b) => a.date.compareTo(b.date));
      final period = _reportPeriod(transactions, dateRange, range);
      final logoData = await rootBundle.load('assets/images/common_logo.png');
      final bytes = await TransactionPdfExporter().export(
        logoBytes: logoData.buffer.asUint8List(),
        regularFontData: await rootBundle.load(
          'assets/fonts/roboto-regular.ttf',
        ),
        boldFontData: await rootBundle.load('assets/fonts/roboto-bold.ttf'),
        username: username.isEmpty ? 'User' : username,
        email: email,
        reportPeriod: period,
        transactions: transactions
            .map(
              (transaction) => PdfTransaction(
                type: transaction.type,
                amount: transaction.amount,
                date: transaction.date,
                id: transaction.id,
                title: transaction.title,
                paymentMode: transaction.paymentMode,
              ),
            )
            .toList(),
      );
      final fileName =
          'HisaabMitra_Transaction_Statement_${DateTime.now().millisecondsSinceEpoch}';
      const mimeType = 'application/pdf';
      if (defaultTargetPlatform == TargetPlatform.android) {
        await _downloadChannel.invokeMethod<String>('saveTransactionFile', {
          'bytes': bytes,
          'fileName': '$fileName.pdf',
          'mimeType': mimeType,
        });
      } else {
        await FileSaver.instance.saveToDownloads(
          name: fileName,
          bytes: bytes,
          fileExtension: 'pdf',
          mimeType: MimeType.pdf,
        );
      }
      if (!mounted) return 'The download was interrupted.';
      AppToast.show(context, 'PDF statement saved to Downloads.');
      return null;
    } catch (error) {
      debugPrint('Could not export transaction statement: $error');
      return 'Could not save the PDF file. Please try again.';
    } finally {
      if (mounted) setState(() => _isDownloading = false);
    }
  }

  ({DateTime? start, DateTime? end}) _downloadRange(
    DateTime now,
    String dateRange,
    DateTime? customStartDate,
    DateTime? customEndDate,
  ) {
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));
    switch (dateRange) {
      case 'This Month':
        return (start: DateTime(now.year, now.month), end: tomorrow);
      case 'Last Month':
        return (
          start: DateTime(now.year, now.month - 1),
          end: DateTime(now.year, now.month),
        );
      case 'Last 3 Months':
        return (start: DateTime(now.year, now.month - 2), end: tomorrow);
      case 'This Year':
        return (start: DateTime(now.year), end: tomorrow);
      case 'Custom':
        return (
          start: customStartDate,
          end: customEndDate?.add(const Duration(days: 1)),
        );
      default:
        return (start: null, end: null);
    }
  }

  String _reportPeriod(
    List<_ExpenseTransaction> transactions,
    String dateRange,
    ({DateTime? start, DateTime? end}) range,
  ) {
    if (dateRange == 'All Time') {
      if (transactions.isEmpty) return 'All Time';
      final dates = transactions.map((item) => item.date).toList()..sort();
      return _statementPeriod(dates.first, dates.last);
    }
    if (range.start == null || range.end == null) return dateRange;
    return _statementPeriod(
      range.start!,
      range.end!.subtract(const Duration(days: 1)),
    );
  }

  String _statementPeriod(DateTime start, DateTime end) {
    final startLabel =
        '${start.day.toString().padLeft(2, '0')} ${_monthLabel(start.month)}';
    final endLabel =
        '${end.day.toString().padLeft(2, '0')} ${_monthLabel(end.month)}';
    if (start.year == end.year) return '$startLabel - $endLabel ${end.year}';
    return '$startLabel ${start.year} - $endLabel ${end.year}';
  }

  String _monthLabel(int month) => const [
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
  ][month - 1];

  Future<void> _openCustomDateRange() async {
    final downloaded = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close custom date range',
      barrierColor: Colors.black.withValues(alpha: 0.22),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (context, animation, secondaryAnimation) =>
          _CustomDateRangeDialog(
            initialFormat: _selectedFormat,
            initialStartDate: _customStartDate,
            initialEndDate: _customEndDate,
            onDownload: (format, startDate, endDate) => _download(
              formatOverride: format,
              startDateOverride: startDate,
              endDateOverride: endDate,
              useCustomDateRange: true,
            ),
          ),
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        final slide = Tween<Offset>(
          begin: const Offset(0, 1),
          end: Offset.zero,
        ).animate(CurvedAnimation(parent: animation, curve: Curves.linear));
        return SlideTransition(position: slide, child: child);
      },
    );
    if (downloaded == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomCenter,
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: double.infinity,
          height: 420,
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 22),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 40,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Text(
                      'Download Your Hisaab',
                      style: GoogleFonts.chewy(
                        fontSize: 22,
                        color: _primaryColor,
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        constraints: const BoxConstraints.tightFor(
                          width: 40,
                          height: 40,
                        ),
                        style: IconButton.styleFrom(
                          backgroundColor: _primaryColor,
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.close, size: 22),
                      ),
                    ),
                  ],
                ),
              ),
              const Text(
                'Get a copy of all your transactions for your records.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 20),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Select Date Range',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: 12),
              _buildDateRangeRow(const [
                'All Time',
                'This Month',
                'Last Month',
              ]),
              const SizedBox(height: 10),
              _buildDateRangeRow(const [
                'Last 3 Months',
                'This Year',
                'Custom',
              ]),
              const SizedBox(height: 16),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Choose File Format',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _buildFormatCard(
                      label: 'PDF',
                      subtitle: 'Easy to read & share',
                      icon: Icons.picture_as_pdf_rounded,
                      color: const Color(0xFFE53935),
                    ),
                  ),
                ],
              ),
              if (_downloadError != null) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _downloadError!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.red, fontSize: 11),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 40,
                child: ElevatedButton(
                  onPressed: _isDownloading
                      ? null
                      : () async {
                          final error = await _download();
                          if (error == null && context.mounted) {
                            Navigator.of(context).pop();
                          } else if (mounted) {
                            setState(() => _downloadError = error);
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primaryColor,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: const StadiumBorder(),
                  ),
                  child: _isDownloading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Download Transaction',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDateRangeRow(List<String> labels) {
    return Row(
      children: [
        for (var index = 0; index < labels.length; index++) ...[
          if (index > 0) const SizedBox(width: 12),
          Expanded(
            child: _DownloadChoice(
              label: labels[index],
              selected: _selectedDateRange == labels[index],
              onTap: labels[index] == 'Custom'
                  ? _openCustomDateRange
                  : () => setState(() {
                      _selectedDateRange = labels[index];
                      _downloadError = null;
                    }),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildFormatCard({
    required String label,
    required String subtitle,
    required IconData icon,
    required Color color,
  }) {
    final selected = _selectedFormat == 'PDF';
    return GestureDetector(
      onTap: () => setState(() {
        _selectedFormat = 'PDF';
        _downloadError = null;
      }),
      child: Container(
        height: 60,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFD8D3EE) : Colors.white,
          border: Border.all(
            color: selected ? _primaryColor : Colors.black,
            width: selected ? 1.5 : 1,
          ),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 27),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 9),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CustomDateRangeDialog extends StatefulWidget {
  const _CustomDateRangeDialog({
    required this.initialFormat,
    required this.onDownload,
    this.initialStartDate,
    this.initialEndDate,
  });

  final String initialFormat;
  final DateTime? initialStartDate;
  final DateTime? initialEndDate;
  final Future<String?> Function(
    String format,
    DateTime? startDate,
    DateTime? endDate,
  )
  onDownload;

  @override
  State<_CustomDateRangeDialog> createState() => _CustomDateRangeDialogState();
}

class _CustomDateRangeDialogState extends State<_CustomDateRangeDialog> {
  static const Color _primaryColor = Color(0xFF8078F9);
  late DateTime? _startDate = widget.initialStartDate;
  late DateTime? _endDate = widget.initialEndDate;
  late String _selectedFormat = widget.initialFormat;
  bool _isDownloading = false;
  String? _downloadError;

  DateTime get _today {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  Future<void> _pickDate({required bool isStartDate}) async {
    final today = _today;
    final selected = isStartDate ? _startDate : _endDate;
    final firstDate = isStartDate
        ? DateTime(1900)
        : (_startDate ?? DateTime(1900));
    final initialDate =
        selected ?? (isStartDate ? today : (_startDate ?? today));
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: today,
    );
    if (pickedDate == null || !mounted) return;
    setState(() {
      _downloadError = null;
      if (isStartDate) {
        _startDate = pickedDate;
        if (_endDate != null && _endDate!.isBefore(pickedDate)) {
          _endDate = null;
        }
      } else {
        _endDate = pickedDate;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomCenter,
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: double.infinity,
          height: 330,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 22),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              SizedBox(
                height: 40,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Text(
                      'Custom Date range',
                      style: GoogleFonts.chewy(
                        fontSize: 22,
                        color: _primaryColor,
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        constraints: const BoxConstraints.tightFor(
                          width: 40,
                          height: 40,
                        ),
                        style: IconButton.styleFrom(
                          backgroundColor: _primaryColor,
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.close, size: 22),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: _dateField(
                      label: 'Start Date',
                      date: _startDate,
                      onTap: () => _pickDate(isStartDate: true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _dateField(
                      label: 'End Date',
                      date: _endDate,
                      onTap: () => _pickDate(isStartDate: false),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 26),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Choose File Format',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _formatCard(
                      label: 'PDF',
                      subtitle: 'Easy to read & share',
                      icon: Icons.picture_as_pdf_rounded,
                      color: const Color(0xFFE53935),
                    ),
                  ),
                ],
              ),
              if (_downloadError != null) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _downloadError!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.red, fontSize: 11),
                  ),
                ),
              ],
              const Spacer(),
              SizedBox(
                width: double.infinity,
                height: 40,
                child: ElevatedButton(
                  onPressed: _isDownloading
                      ? null
                      : () async {
                          setState(() => _isDownloading = true);
                          try {
                            final error = await widget.onDownload(
                              _selectedFormat,
                              _startDate,
                              _endDate,
                            );
                            if (error == null && context.mounted) {
                              Navigator.of(context).pop(true);
                            } else if (mounted) {
                              setState(() => _downloadError = error);
                            }
                          } finally {
                            if (mounted) {
                              setState(() => _isDownloading = false);
                            }
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primaryColor,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: const StadiumBorder(),
                  ),
                  child: _isDownloading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Download Transaction',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dateField({
    required String label,
    required DateTime? date,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(11),
      child: Container(
        height: 50,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: Colors.black),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                date == null
                    ? label
                    : MaterialLocalizations.of(context).formatMediumDate(date),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: date == null ? const Color(0xFF888888) : Colors.black,
                ),
              ),
            ),
            const SizedBox(width: 6),
            const Icon(Icons.calendar_month_outlined, size: 22),
          ],
        ),
      ),
    );
  }

  Widget _formatCard({
    required String label,
    required String subtitle,
    required IconData icon,
    required Color color,
  }) {
    final selected = _selectedFormat == 'PDF';
    return GestureDetector(
      onTap: () => setState(() {
        _selectedFormat = 'PDF';
        _downloadError = null;
      }),
      child: Container(
        height: 60,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFD8D3EE) : Colors.white,
          border: Border.all(
            color: selected ? _primaryColor : Colors.black,
            width: selected ? 1.5 : 1,
          ),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 27),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 9),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DownloadChoice extends StatelessWidget {
  const _DownloadChoice({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFD8D3EE) : Colors.white,
          border: Border.all(
            color: selected ? const Color(0xFF8078F9) : Colors.black,
            width: selected ? 1.5 : 1,
          ),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Text(label, style: const TextStyle(fontSize: 13)),
      ),
    );
  }
}

Future<int?> _showExpenseFilterDialog(
  BuildContext context,
  _ExpenseFilterType type,
  int? selectedIndex, {
  required VoidCallback onClear,
}) {
  final title = switch (type) {
    _ExpenseFilterType.date => 'Date',
    _ExpenseFilterType.status => 'Status',
    _ExpenseFilterType.amount => 'Amount',
    _ExpenseFilterType.paymentMode => 'Payment Mode',
  };

  return showGeneralDialog<int?>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close $title filter',
    barrierColor: Colors.black.withValues(alpha: 0.28),
    transitionDuration: const Duration(milliseconds: 300),
    pageBuilder: (context, animation, secondaryAnimation) =>
        _ExpenseFilterDialog(
          type: type,
          selectedIndex: selectedIndex,
          onClear: onClear,
        ),
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final slide = Tween<Offset>(
        begin: const Offset(0, 1),
        end: Offset.zero,
      ).animate(CurvedAnimation(parent: animation, curve: Curves.linear));
      return SlideTransition(position: slide, child: child);
    },
  );
}

class _ExpenseFilterDialog extends StatefulWidget {
  const _ExpenseFilterDialog({
    required this.type,
    required this.onClear,
    this.selectedIndex,
  });

  final _ExpenseFilterType type;
  final int? selectedIndex;
  final VoidCallback onClear;

  @override
  State<_ExpenseFilterDialog> createState() => _ExpenseFilterDialogState();
}

class _ExpenseFilterDialogState extends State<_ExpenseFilterDialog> {
  static const Color _primaryColor = Color(0xFF8078F9);
  late final List<_ExpenseFilterOption> _options;
  int? _selectedIndex;

  String get _title => switch (widget.type) {
    _ExpenseFilterType.date => 'Date',
    _ExpenseFilterType.status => 'Status',
    _ExpenseFilterType.amount => 'Amount',
    _ExpenseFilterType.paymentMode => 'Payment Mode',
  };

  double get _panelHeight => switch (widget.type) {
    _ExpenseFilterType.date => 340,
    _ExpenseFilterType.status => 308,
    _ExpenseFilterType.amount => 378,
    _ExpenseFilterType.paymentMode => 418,
  };

  @override
  void initState() {
    super.initState();
    _options = switch (widget.type) {
      _ExpenseFilterType.date => const [
        _ExpenseFilterOption(label: 'This Month'),
        _ExpenseFilterOption(label: 'Last 30 days'),
        _ExpenseFilterOption(label: 'Last 90 days'),
      ],
      _ExpenseFilterType.status => const [
        _ExpenseFilterOption(
          label: 'Expense',
          icon: Icons.arrow_upward_rounded,
          iconColor: Color(0xFFFF6666),
          iconBackgroundColor: Color(0xFFFFE8E8),
        ),
        _ExpenseFilterOption(
          label: 'Income',
          icon: Icons.arrow_downward_rounded,
          iconColor: Color(0xFF39B65D),
          iconBackgroundColor: Color(0xFFE5F5E9),
        ),
      ],
      _ExpenseFilterType.amount => const [
        _ExpenseFilterOption(label: 'Up to ₹200', bold: true),
        _ExpenseFilterOption(label: '₹200 - ₹500', bold: true),
        _ExpenseFilterOption(label: '₹500 - ₹2,000', bold: true),
        _ExpenseFilterOption(label: 'Above ₹2,000', bold: true),
      ],
      _ExpenseFilterType.paymentMode => const [
        _ExpenseFilterOption(label: 'UPI', icon: Icons.qr_code_2),
        _ExpenseFilterOption(label: 'Cash', icon: Icons.payments_outlined),
        _ExpenseFilterOption(label: 'Card', icon: Icons.credit_card_outlined),
        _ExpenseFilterOption(
          label: 'Net Banking',
          icon: Icons.account_balance_outlined,
        ),
        _ExpenseFilterOption(label: 'Other', icon: Icons.more_horiz),
      ],
    };
    _selectedIndex = widget.selectedIndex;
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomCenter,
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: double.infinity,
          height: _panelHeight,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 22),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              SizedBox(
                height: 42,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Text(
                      _title,
                      style: GoogleFonts.chewy(
                        fontSize: 22,
                        color: _primaryColor,
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        constraints: const BoxConstraints.tightFor(
                          width: 40,
                          height: 40,
                        ),
                        style: IconButton.styleFrom(
                          backgroundColor: _primaryColor,
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.close, size: 22),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: Column(
                  children: [
                    for (var index = 0; index < _options.length; index++)
                      _buildOptionRow(index),
                  ],
                ),
              ),
              SizedBox(
                width: double.infinity,
                height: 40,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(_selectedIndex),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primaryColor,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: const StadiumBorder(),
                  ),
                  child: const Text(
                    'Apply Filter',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                height: 40,
                child: OutlinedButton(
                  onPressed: () {
                    setState(() => _selectedIndex = null);
                    widget.onClear();
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _primaryColor,
                    side: const BorderSide(color: _primaryColor),
                    shape: const StadiumBorder(),
                  ),
                  child: const Text(
                    'Clear All',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOptionRow(int index) {
    final option = _options[index];
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _selectedIndex = index),
      child: SizedBox(
        height: 40,
        child: Row(
          children: [
            if (option.icon != null) ...[
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: option.iconBackgroundColor ?? _primaryColor,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  option.icon,
                  size: 14,
                  color: option.iconColor ?? Colors.white,
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Text(
                option.label,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: option.bold ? FontWeight.w700 : FontWeight.normal,
                ),
              ),
            ),
            Checkbox(
              value: _selectedIndex == index,
              onChanged: (value) {
                if (value == true) setState(() => _selectedIndex = index);
              },
              fillColor: WidgetStateProperty.resolveWith((states) {
                return states.contains(WidgetState.selected)
                    ? _primaryColor
                    : const Color(0xFFD9D9D9);
              }),
              checkColor: Colors.white,
              side: BorderSide.none,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
