import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';

/// Gets the text out of a Word file (.docx) on the phone: one line per paragraph or table row,
/// table cells separated by spaces so "Item | Price" stays on one row.
class DocxText {
  DocxText._();

  static Future<String> read(String path) async {
    final bytes = await File(path).readAsBytes();
    return fromBytes(bytes);
  }

  static String fromBytes(List<int> bytes) {
    final zip = ZipDecoder().decodeBytes(bytes);
    final doc = zip.findFile('word/document.xml');
    if (doc == null) return '';
    return fromXml(utf8.decode(doc.content, allowMalformed: true));
  }

  /// The document body XML (word/document.xml) to plain lines.
  static String fromXml(String xml) {
    var s = xml;
    s = s.replaceAll(RegExp(r'<w:tab\s*/>'), '   ');
    s = s.replaceAll(RegExp(r'<w:br\s*/>'), '\n');
    s = s.replaceAll(RegExp(r'</w:tc>'), '   '); // end of a table cell
    s = s.replaceAll(RegExp(r'</w:p>'), '\n'); // end of a paragraph
    s = s.replaceAllMapped(RegExp(r'<w:tr([ >])'), (m) => '\n<w:tr ${m.group(1) == '>' ? '>' : ''}'); // a table row starts a new line
    s = s.replaceAll('</w:tr>', '</w:tr>\n');
    // Inside table rows, paragraphs end lines too; join the cells of one row back together.
    s = s.replaceAllMapped(RegExp(r'<w:tr [\s\S]*?</w:tr>'), (m) => m.group(0)!.replaceAll('\n', ' '));
    s = s.replaceAll(RegExp(r'<[^>]+>'), '');
    s = s.replaceAll('&amp;', '&').replaceAll('&lt;', '<').replaceAll('&gt;', '>').replaceAll('&quot;', '"').replaceAll('&apos;', "'");
    return s.split('\n').map((l) => l.replaceAll(RegExp(r'[ \t]+$'), '').replaceAll(RegExp(r'^[ \t]+'), '')).where((l) => l.isNotEmpty).join('\n');
  }
}
