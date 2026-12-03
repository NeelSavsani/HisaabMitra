import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';

class ExcelTransaction {
  const ExcelTransaction({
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

class TransactionExcelExporter {
  static const _templatePath = 'assets/templates/Expenses.xlsx';
  static const _worksheetPath = 'xl/worksheets/sheet1.xml';
  static const _workbookPath = 'xl/workbook.xml';

  Future<Uint8List> export({
    required String username,
    required String userId,
    required String reportPeriod,
    required List<ExcelTransaction> transactions,
  }) async {
    final template = await rootBundle.load(_templatePath);
    final archive = ZipDecoder().decodeBytes(template.buffer.asUint8List());
    final worksheetIndex = archive.files.indexWhere(
      (file) => file.name == _worksheetPath,
    );
    final workbookIndex = archive.files.indexWhere(
      (file) => file.name == _workbookPath,
    );
    if (worksheetIndex < 0 || workbookIndex < 0) {
      throw StateError('The Excel template is missing a required worksheet.');
    }

    var worksheet = utf8.decode(
      archive.files[worksheetIndex].content as List<int>,
    );
    var workbook = utf8.decode(
      archive.files[workbookIndex].content as List<int>,
    );
    final now = DateTime.now();

    worksheet = _setCellString(
      worksheet,
      'I1',
      'Generated on ${_dateLabel(now)}',
    );
    worksheet = _setCellString(worksheet, 'H3', 'Report Period: $reportPeriod');
    worksheet = _setCellString(worksheet, 'A6', username.toUpperCase());
    worksheet = _setCellString(worksheet, 'J5', 'User ID');
    worksheet = _setCellString(worksheet, 'I6', userId);
    worksheet = _setCellString(
      worksheet,
      'A10',
      '+₹${_formatAmount(transactions.where((t) => t.type == 'income').fold<double>(0, (sum, t) => sum + t.amount))}',
    );
    worksheet = _setCellString(
      worksheet,
      'G10',
      '-₹${_formatAmount(transactions.where((t) => t.type == 'expense').fold<double>(0, (sum, t) => sum + t.amount))}',
    );

    const baseRows = 24;
    final extraMergeCells = <String>[];
    final addedRows = <String>[];
    for (var index = 0; index < baseRows; index++) {
      final rowNumber = index + 21;
      var rowXml = _findRow(worksheet, rowNumber);
      if (rowXml == null || rowXml.isEmpty) continue;

      if (index < transactions.length) {
        rowXml = _setTransactionRow(
          rowXml,
          rowNumber,
          index + 1,
          transactions[index],
        );
      } else {
        rowXml = _clearTransactionRow(rowXml, rowNumber);
      }
      worksheet = _replaceRow(worksheet, rowNumber, rowXml);
    }

    for (var index = baseRows; index < transactions.length; index++) {
      final rowNumber = index + 21;
      final donorNumber = rowNumber.isEven ? 22 : 21;
      final donor = _findRow(worksheet, donorNumber);
      if (donor == null || donor.isEmpty) {
        throw StateError('The Excel template row is missing.');
      }
      final rowXml = _setTransactionRow(
        _cloneRow(donor, donorNumber, rowNumber),
        rowNumber,
        index + 1,
        transactions[index],
      );
      extraMergeCells.addAll(_rowMergeCells(rowNumber));
      if (rowNumber <= 48 &&
          (_findRow(worksheet, rowNumber) ?? '').isNotEmpty) {
        worksheet = _replaceRow(worksheet, rowNumber, rowXml);
      } else {
        addedRows.add(rowXml);
      }
    }

    if (addedRows.isNotEmpty) {
      worksheet = worksheet.replaceFirst(
        '</sheetData>',
        '${addedRows.join()}</sheetData>',
      );
    }
    if (extraMergeCells.isNotEmpty) {
      worksheet = _appendMergeCells(worksheet, extraMergeCells);
      final lastRow = 20 + transactions.length;
      worksheet = worksheet.replaceFirstMapped(
        RegExp(r'<dimension ref="[^"]+"/>'),
        (_) => '<dimension ref="A1:N${lastRow < 48 ? 48 : lastRow}"/>',
      );
      if (lastRow > 66) {
        workbook = workbook.replaceAll(r'$A$1:$L$66', '\$A\$1:\$L\$$lastRow');
      }
    }

    archive.modifyAtIndex(
      worksheetIndex,
      ArchiveFile.string(_worksheetPath, worksheet),
    );
    archive.modifyAtIndex(
      workbookIndex,
      ArchiveFile.string(_workbookPath, workbook),
    );
    final output = ZipEncoder().encodeBytes(archive);
    return Uint8List.fromList(output);
  }

  String _setTransactionRow(
    String row,
    int rowNumber,
    int serial,
    ExcelTransaction transaction,
  ) {
    final amountStyle = transaction.type == 'income'
        ? '49'
        : (rowNumber.isOdd ? '47' : '48');
    row = _setCellNumber(row, 'A$rowNumber', serial.toString());
    row = _setCellNumber(
      row,
      'B$rowNumber',
      _excelDate(transaction.date).toString(),
    );
    row = _setCellNumber(
      row,
      'D$rowNumber',
      _excelTime(transaction.date).toString(),
    );
    row = _setCellString(row, 'E$rowNumber', transaction.id);
    row = _setCellString(row, 'G$rowNumber', transaction.category);
    row = _setCellString(row, 'I$rowNumber', transaction.paymentMode);
    row = _setCellString(
      row,
      'K$rowNumber',
      '${transaction.type == 'income' ? '+' : '-'}₹${_formatAmount(transaction.amount)}',
      styleOverride: amountStyle,
    );
    return row;
  }

  String _clearTransactionRow(String row, int rowNumber) {
    for (final column in const ['A', 'B', 'D', 'E', 'G', 'I', 'K']) {
      row = _setCellBlank(row, '$column$rowNumber');
    }
    return row;
  }

  String? _findRow(String sheet, int rowNumber) {
    final match = RegExp(
      '<row\\b(?=[^>]*\\br="$rowNumber")[^>]*>[\\s\\S]*?</row>',
    ).firstMatch(sheet);
    return match?.group(0);
  }

  String _replaceRow(String sheet, int rowNumber, String row) {
    final pattern = RegExp(
      '<row\\b(?=[^>]*\\br="$rowNumber")[^>]*>[\\s\\S]*?</row>',
    );
    return sheet.replaceFirst(pattern, row);
  }

  String _cloneRow(String row, int donorNumber, int rowNumber) {
    row = row.replaceFirst('r="$donorNumber"', 'r="$rowNumber"');
    return row.replaceAllMapped(
      RegExp(r'r="([A-Z]+)\d+"'),
      (match) => 'r="${match.group(1)}$rowNumber"',
    );
  }

  String _setCellString(
    String xml,
    String reference,
    String value, {
    String? styleOverride,
  }) => _replaceCell(xml, reference, (style) {
    final finalStyle = styleOverride ?? style;
    final styleAttribute = finalStyle == null ? '' : ' s="$finalStyle"';
    return '<c r="$reference"$styleAttribute t="inlineStr"><is><t xml:space="preserve">${_escape(value)}</t></is></c>';
  });

  String _setCellNumber(String xml, String reference, String value) =>
      _replaceCell(xml, reference, (style) {
        final styleAttribute = style == null ? '' : ' s="$style"';
        return '<c r="$reference"$styleAttribute><v>$value</v></c>';
      });

  String _setCellBlank(String xml, String reference) =>
      _replaceCell(xml, reference, (style) {
        final styleAttribute = style == null ? '' : ' s="$style"';
        return '<c r="$reference"$styleAttribute/>';
      });

  String _replaceCell(
    String xml,
    String reference,
    String Function(String? style) replacement,
  ) {
    final pattern = RegExp(
      '<c\\b(?=[^>]*\\br="$reference")[^>]*(?:/>|>[\\s\\S]*?</c>)',
    );
    return xml.replaceFirstMapped(pattern, (match) {
      final style = RegExp(r'\bs="([^"]+)"')
          .firstMatch(match.group(0)!)
          ?.group(1);
      return replacement(style);
    });
  }

  List<String> _rowMergeCells(int row) => [
    'B:C',
    'E:F',
    'G:H',
    'I:J',
    'K:L',
  ].map((columns) => '<mergeCell ref="$columns$row"/>').toList();

  String _appendMergeCells(String worksheet, List<String> cells) {
    if (cells.isEmpty) return worksheet;
    final match = RegExp(r'<mergeCells count="(\d+)">').firstMatch(worksheet);
    if (match == null) return worksheet;
    final oldCount = int.parse(match.group(1)!);
    worksheet = worksheet.replaceFirst(
      '<mergeCells count="$oldCount">',
      '<mergeCells count="${oldCount + cells.length}">',
    );
    return worksheet.replaceFirst(
      '</mergeCells>',
      '${cells.join()}</mergeCells>',
    );
  }

  int _excelDate(DateTime date) => DateTime(
    date.year,
    date.month,
    date.day,
  ).difference(DateTime(1899, 12, 30)).inDays;

  double _excelTime(DateTime date) =>
      (date.hour * 3600 + date.minute * 60 + date.second) / 86400;

  String _formatAmount(double amount) {
    final fixed = amount.abs().toStringAsFixed(2).split('.');
    final digits = fixed.first;
    if (digits.length <= 3) return '$digits.${fixed[1]}';
    final lastThree = digits.substring(digits.length - 3);
    var leading = digits.substring(0, digits.length - 3);
    final groups = <String>[];
    while (leading.length > 2) {
      groups.insert(0, leading.substring(leading.length - 2));
      leading = leading.substring(0, leading.length - 2);
    }
    if (leading.isNotEmpty) groups.insert(0, leading);
    return '${groups.join(',')},$lastThree.${fixed[1]}';
  }

  String _dateLabel(DateTime date) =>
      '${date.day} ${_monthName(date.month)} ${date.year}';

  String _monthName(int month) => const [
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

  String _escape(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');
}
