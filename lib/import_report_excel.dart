import 'package:excel/excel.dart' as xlsx;

List<int> createImportReportBytes({
  required String title,
  required String description,
  required List<String> headers,
  required List<List<Object?>> rows,
}) {
  final workbook = xlsx.Excel.createExcel();
  const sheetName = 'Daftar';
  workbook.rename(workbook.tables.keys.first, sheetName);
  final sheet = workbook[sheetName];
  final lastColumn = headers.length - 1;
  const widths = <double>[22, 48, 36, 18, 8, 16, 22, 22];
  for (var c = 0; c < widths.length && c <= lastColumn; c++) {
    sheet.setColumnWidth(c, widths[c]);
  }

  void mergedRow(int row, String text, xlsx.CellStyle style, double height) {
    sheet.merge(
      xlsx.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row),
      xlsx.CellIndex.indexByColumnRow(columnIndex: lastColumn, rowIndex: row),
      customValue: xlsx.TextCellValue(text),
    );
    for (var c = 0; c <= lastColumn; c++) {
      sheet
              .cell(xlsx.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: row))
              .cellStyle =
          style;
    }
    sheet.setRowHeight(row, height);
  }

  final now = DateTime.now();
  final stamp =
      '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

  mergedRow(
    0,
    title.toUpperCase(),
    xlsx.CellStyle(
      backgroundColorHex: xlsx.ExcelColor.fromHexString('FF17364F'),
      fontColorHex: xlsx.ExcelColor.white,
      fontSize: 16,
      bold: true,
      verticalAlign: xlsx.VerticalAlign.Center,
    ),
    36,
  );
  mergedRow(
    1,
    '$description  ·  ${rows.length} baris  ·  Diunduh $stamp',
    xlsx.CellStyle(
      backgroundColorHex: xlsx.ExcelColor.fromHexString('FFEAF4FA'),
      fontColorHex: xlsx.ExcelColor.fromHexString('FF52697B'),
      fontSize: 10,
      verticalAlign: xlsx.VerticalAlign.Center,
      textWrapping: xlsx.TextWrapping.WrapText,
    ),
    28,
  );

  final headerStyle = xlsx.CellStyle(
    backgroundColorHex: xlsx.ExcelColor.fromHexString('FF174A70'),
    fontColorHex: xlsx.ExcelColor.white,
    fontSize: 10,
    bold: true,
    horizontalAlign: xlsx.HorizontalAlign.Center,
    verticalAlign: xlsx.VerticalAlign.Center,
    textWrapping: xlsx.TextWrapping.WrapText,
  );
  for (var c = 0; c < headers.length; c++) {
    sheet.updateCell(
      xlsx.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 3),
      xlsx.TextCellValue(headers[c]),
      cellStyle: headerStyle,
    );
  }
  sheet.setRowHeight(3, 34);

  xlsx.CellValue toValue(Object? item) => switch (item) {
    null => xlsx.TextCellValue(''),
    int number => xlsx.IntCellValue(number),
    num number => xlsx.DoubleCellValue(number.toDouble()),
    _ => xlsx.TextCellValue(item.toString()),
  };

  for (var r = 0; r < rows.length; r++) {
    final line = rows[r];
    for (var c = 0; c < line.length; c++) {
      final isNumber = line[c] is num;
      sheet.updateCell(
        xlsx.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 4 + r),
        toValue(line[c]),
        cellStyle: xlsx.CellStyle(
          backgroundColorHex: xlsx.ExcelColor.fromHexString(
            r.isEven ? 'FFF7FAFD' : 'FFFFFFFF',
          ),
          fontColorHex: xlsx.ExcelColor.fromHexString('FF263B4A'),
          horizontalAlign: isNumber
              ? xlsx.HorizontalAlign.Right
              : xlsx.HorizontalAlign.Left,
          verticalAlign: xlsx.VerticalAlign.Center,
          textWrapping: xlsx.TextWrapping.WrapText,
          numberFormat: isNumber
              ? xlsx.NumFormat.custom(formatCode: '#,##0.##')
              : xlsx.NumFormat.standard_0,
        ),
      );
    }
    sheet.setRowHeight(4 + r, 30);
  }

  final bytes = workbook.encode();
  if (bytes == null) {
    throw const FormatException('Berkas Excel gagal dibuat.');
  }
  return bytes;
}