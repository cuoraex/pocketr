import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart' as archive;
import 'package:flutter_test/flutter_test.dart';
import 'package:pocketr/tiktok_excel.dart';

void main() {
  test('parses TikTok report dates in year-first and day-first formats', () {
    expect(parseTiktokReportDate('2026/11/27'), '2026-11-27');
    expect(parseTiktokReportDate('2026-11-05 14:30:00'), '2026-11-05');
    expect(parseTiktokReportDate('27/11/2026'), '2026-11-27');
    expect(parseTiktokReportDate('31/02/2026'), isNull);
    expect(parseTiktokReportDate('invalid'), isNull);
  });

  test('recognizes completed TikTok order statuses', () {
    expect(isTiktokOrderCompleted('selesai'), isTrue);
    expect(isTiktokOrderCompleted('completed'), isTrue);
    expect(isTiktokOrderCompleted('dibatalkan'), isFalse);
  });

  test('decodes TikTok-style xlsx with sharedStrings and inlineStr', () async {
    final zip = archive.Archive();
    void addXml(String name, String xml) {
      final data = utf8.encode(xml);
      zip.addFile(archive.ArchiveFile(name, data.length, data));
    }

    addXml(
      'xl/workbook.xml',
      '<?xml version="1.0" encoding="UTF-8"?>'
          '<workbook><sheets>'
          '<sheet name="OrderSKUList" r:id="rId1"/>'
          '</sheets></workbook>',
    );
    addXml(
      'xl/_rels/workbook.xml.rels',
      '<?xml version="1.0" encoding="UTF-8"?>'
          '<Relationships>'
          '<Relationship Id="rId1" Target="worksheets/sheet1.xml"/>'
          '</Relationships>',
    );
    addXml(
      'xl/sharedStrings.xml',
      '<?xml version="1.0" encoding="UTF-8"?>'
          '<sst><si><t>Order ID</t></si><si><t>Selesai</t></si></sst>',
    );
    addXml(
      'xl/worksheets/sheet1.xml',
      '<?xml version="1.0" encoding="UTF-8"?>'
          '<worksheet><sheetData>'
          '<row r="1">'
          '<c r="A1" t="s"><v>0</v></c>'
          '<c r="B1" t="inlineStr"><is><t>Order Status</t></is></c>'
          '<c r="C1" t="str"/>'
          '</row>'
          '<row r="2">'
          '<c r="A2" t="inlineStr"><is><t>TT-1001</t></is></c>'
          '<c r="B2" t="s"><v>1</v></c>'
          '<c r="C2"><v>2</v></c>'
          '</row>'
          '</sheetData></worksheet>',
    );

    final bytes = Uint8List.fromList(archive.ZipEncoder().encode(zip)!);
    final sheets = await decodeTiktokWorkbookRows(bytes);

    expect(sheets, hasLength(1));
    expect(sheets.single, [
      ['Order ID', 'Order Status', ''],
      ['TT-1001', 'Selesai', '2'],
    ]);
  });
}
