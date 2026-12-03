import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

class PdfTransaction {
  const PdfTransaction({
    required this.type,
    required this.amount,
    required this.date,
    required this.id,
    required this.category,
    required this.paymentMode,
  });

  final String type;
  final double amount;
  final DateTime date;
  final String id;
  final String category;
  final String paymentMode;
}

class TransactionPdfExporter {
  static const _ink = PdfColor.fromInt(0xFF191451);
  static const _muted = PdfColor.fromInt(0xFF6B6B67);
  static const _accent = PdfColor.fromInt(0xFF8078F9);
  static const _cream = PdfColor.fromInt(0xFFFAFAF4);
  static const _income = PdfColor.fromInt(0xFF08752E);
  static const _expense = PdfColor.fromInt(0xFF8F171B);
  static const _incomeFill = PdfColor.fromInt(0xFFEEF8F0);
  static const _expenseFill = PdfColor.fromInt(0xFFFAEEEE);
  static const _incomeAmount = PdfColor.fromInt(0xFF13B64A);
  static const _expenseAmount = PdfColor.fromInt(0xFFE21C35);
  static const _rowLavender = PdfColor.fromInt(0xFFFAF9FF);
  static const _rowCream = PdfColor.fromInt(0xFFFBF9EE);
  static const _rowDivider = PdfColor.fromInt(0xFFF0E5B4);
  static const _countFill = PdfColor.fromInt(0xFFF0F0F0);

  Future<Uint8List> export({
    required Uint8List logoBytes,
    required ByteData regularFontData,
    required ByteData boldFontData,
    required String username,
    required String email,
    required String reportPeriod,
    required List<PdfTransaction> transactions,
  }) async {
    final logo = pw.MemoryImage(logoBytes);
    final income = transactions
        .where((transaction) => transaction.type == 'income')
        .fold<double>(0, (total, transaction) => total + transaction.amount);
    final expense = transactions
        .where((transaction) => transaction.type == 'expense')
        .fold<double>(0, (total, transaction) => total + transaction.amount);
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(
        base: pw.Font.ttf(regularFontData),
        bold: pw.Font.ttf(boldFontData),
      ),
      title: 'HisaabMitra Transaction Statement',
      author: 'HisaabMitra',
      subject: reportPeriod,
    );

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(10, 10, 10, 42),
        maxPages: 100,
        header: (context) => context.pageNumber == 1
            ? pw.SizedBox()
            : pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 10),
                child: _sectionHeading('Transaction History'),
              ),
        footer: _footer,
        build: (context) => [
          _reportHeader(logo, reportPeriod),
          pw.SizedBox(height: 8),
          _accountRow(username, email),
          pw.SizedBox(height: 18),
          _sectionHeading('Financial overview'),
          pw.SizedBox(height: 9),
          pw.Row(
            children: [
              pw.Expanded(child: _totalCard('Total Income', income, true)),
              pw.SizedBox(width: 7),
              pw.Expanded(child: _totalCard('Total Expenses', expense, false)),
            ],
          ),
          pw.SizedBox(height: 18),
          pw.Row(
            children: [
              pw.Expanded(
                child: _countCard(transactions.length, 'Total transactions'),
              ),
              pw.SizedBox(width: 7),
              pw.Expanded(
                child: _countCard(
                  transactions.where((item) => item.type == 'income').length,
                  'Income transactions',
                ),
              ),
              pw.SizedBox(width: 7),
              pw.Expanded(
                child: _countCard(
                  transactions.where((item) => item.type == 'expense').length,
                  'Expense transactions',
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 17),
          _sectionHeading('Transaction History'),
          pw.SizedBox(height: 8),
          _transactionTable(transactions),
        ],
      ),
    );
    return Uint8List.fromList(await pdf.save());
  }

  pw.Widget _reportHeader(pw.MemoryImage logo, String period) => pw.Container(
    padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 16),
    color: _cream,
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.SizedBox(
          width: 118,
          height: 72,
          child: pw.Image(logo, fit: pw.BoxFit.contain),
        ),
        pw.SizedBox(width: 12),
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                'Generated on ${_dateLabel(DateTime.now())}',
                style: const pw.TextStyle(fontSize: 10, color: _muted),
              ),
              pw.SizedBox(height: 8),
              pw.Text(
                'Transaction record',
                textAlign: pw.TextAlign.right,
                style: pw.TextStyle(
                  fontSize: 20,
                  fontWeight: pw.FontWeight.bold,
                  color: _ink,
                ),
              ),
              pw.SizedBox(height: 5),
              pw.Text(
                'Report Period: $period',
                textAlign: pw.TextAlign.right,
                style: const pw.TextStyle(fontSize: 10, color: _muted),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  pw.Widget _accountRow(String username, String email) => pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Expanded(
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            _plainText('Username', size: 12, color: PdfColors.black),
            pw.SizedBox(height: 3),
            pw.Text(
              username.toUpperCase(),
              maxLines: 1,
              style: pw.TextStyle(
                fontSize: 14,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.black,
              ),
            ),
          ],
        ),
      ),
      pw.SizedBox(width: 10),
      pw.Expanded(
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            _plainText('Email ID', size: 12, color: PdfColors.black),
            pw.SizedBox(height: 3),
            pw.Text(
              email,
              textAlign: pw.TextAlign.right,
              maxLines: 1,
              style: pw.TextStyle(
                fontSize: 14,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.black,
              ),
            ),
          ],
        ),
      ),
    ],
  );

  pw.Widget _sectionHeading(String title) => pw.Text(
    title,
    style: pw.TextStyle(
      fontSize: 22,
      fontWeight: pw.FontWeight.bold,
      color: _ink,
    ),
  );

  pw.Widget _totalCard(String label, double amount, bool isIncome) {
    final color = isIncome ? _income : _expense;
    final fill = isIncome ? _incomeFill : _expenseFill;
    return pw.Container(
      height: 112,
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        color: fill,
        border: pw.Border.all(color: color, width: 1),
        borderRadius: pw.BorderRadius.circular(12),
      ),
      child: pw.Column(
        mainAxisAlignment: pw.MainAxisAlignment.center,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: 14,
              fontWeight: pw.FontWeight.bold,
              color: color,
            ),
          ),
          pw.SizedBox(height: 13),
          pw.Text(
            '₹${_money(amount)}',
            style: pw.TextStyle(
              fontSize: 26,
              fontWeight: pw.FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _countCard(int count, String label) => pw.Container(
    height: 70,
    padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 8),
    decoration: pw.BoxDecoration(
      color: _countFill,
      border: pw.Border.all(color: const PdfColor.fromInt(0xFFD9D9D9)),
      borderRadius: pw.BorderRadius.circular(11),
    ),
    child: pw.Column(
      mainAxisAlignment: pw.MainAxisAlignment.center,
      children: [
        pw.Text(
          '$count',
          style: const pw.TextStyle(fontSize: 20, color: PdfColors.grey900),
        ),
        pw.SizedBox(height: 2),
        pw.Text(
          label,
          maxLines: 1,
          style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey900),
        ),
      ],
    ),
  );

  pw.Widget _transactionTable(List<PdfTransaction> transactions) {
    final rows = transactions
        .map(
          (transaction) => <String>[
            '${_date(transaction.date)}\n${_time(transaction.date)}',
            transaction.id,
            transaction.category,
            transaction.paymentMode,
            '${transaction.type == 'income' ? '+' : '-'}${_money(transaction.amount)}',
          ],
        )
        .toList();
    return pw.TableHelper.fromTextArray(
      headers: const [
        'DATE & TIME',
        'TRANSACTION ID',
        'CATEGORY',
        'PAYMENT MODE',
        'AMOUNT',
      ],
      data: rows,
      border: pw.TableBorder(
        horizontalInside: pw.BorderSide(color: _rowDivider, width: 0.6),
      ),
      columnWidths: const {
        0: pw.FlexColumnWidth(1.32),
        1: pw.FlexColumnWidth(1.32),
        2: pw.FlexColumnWidth(1.05),
        3: pw.FlexColumnWidth(1.25),
        4: pw.FlexColumnWidth(0.92),
      },
      defaultColumnWidth: const pw.FlexColumnWidth(),
      tableWidth: pw.TableWidth.max,
      headerPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 12),
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 10),
      headerAlignment: pw.Alignment.center,
      headerStyle: pw.TextStyle(
        fontSize: 14,
        fontWeight: pw.FontWeight.bold,
        color: PdfColors.white,
      ),
      headerDecoration: pw.BoxDecoration(
        color: _accent,
        borderRadius: pw.BorderRadius.circular(3),
      ),
      headerCellDecoration: const pw.BoxDecoration(color: _accent),
      cellAlignments: const {
        0: pw.Alignment.centerLeft,
        1: pw.Alignment.center,
        2: pw.Alignment.center,
        3: pw.Alignment.center,
        4: pw.Alignment.centerRight,
      },
      cellDecoration: (column, cell, rowNumber) =>
          pw.BoxDecoration(color: rowNumber.isOdd ? _rowLavender : _rowCream),
      cellBuilder: (column, cell, rowNumber) {
        final transaction = transactions[rowNumber - 1];
        final amount = column == 4;
        return pw.Text(
          cell.toString(),
          maxLines: column == 1 ? 2 : 2,
          style: pw.TextStyle(
            fontSize: amount ? 12 : 11,
            fontWeight: amount || column == 1
                ? pw.FontWeight.bold
                : pw.FontWeight.normal,
            color: amount
                ? transaction.type == 'income'
                      ? _incomeAmount
                      : _expenseAmount
                : _muted,
          ),
        );
      },
    );
  }

  pw.Widget _footer(pw.Context context) => pw.Column(
    mainAxisSize: pw.MainAxisSize.min,
    children: [
      pw.Container(height: 0.5, color: const PdfColor.fromInt(0xFFE7E5DF)),
      pw.SizedBox(height: 6),
      pw.Row(
        children: [
          pw.Expanded(
            child: _plainText(
              '© ${DateTime.now().year} Hisaab Mitra. All rights reserved.',
              size: 6,
              color: _ink,
            ),
          ),
          _plainText(
            'Page ${context.pageNumber} of ${context.pagesCount}',
            size: 6,
            color: _ink,
          ),
        ],
      ),
      pw.SizedBox(height: 5),
      _plainText(
        'Electronically generated transaction record - No signature required.',
        size: 5.5,
        color: _muted,
      ),
    ],
  );

  pw.Widget _plainText(
    String value, {
    required double size,
    required PdfColor color,
  }) => pw.Text(
    value,
    style: pw.TextStyle(fontSize: size, color: color),
  );

  String _dateLabel(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')} ${_month(date.month)} ${date.year}';

  String _date(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')} ${_month(date.month).toUpperCase()} ${date.year}';

  String _month(int month) => const [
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

  String _time(DateTime date) {
    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    return '${hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')} ${date.hour >= 12 ? 'PM' : 'AM'}';
  }

  String _money(double amount) {
    final fixed = amount.abs().toStringAsFixed(2).split('.');
    final digits = fixed.first;
    if (digits.length <= 3) return '$digits.${fixed.last}';
    final groups = <String>[digits.substring(digits.length - 3)];
    var leading = digits.substring(0, digits.length - 3);
    while (leading.length > 2) {
      groups.insert(0, leading.substring(leading.length - 2));
      leading = leading.substring(0, leading.length - 2);
    }
    if (leading.isNotEmpty) groups.insert(0, leading);
    return '${groups.join(',')}.${fixed.last}';
  }
}
