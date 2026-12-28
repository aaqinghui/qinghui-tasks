// Decode logical records once, retaining physical source line numbers.
// We reject malformed quoting rather than guessing subsequent row boundaries.
// UTF-8 size and NUL checks apply even when a system picker supplies text.
import 'dart:convert';

typedef CsvRow = ({int line, List<String> cells});

/// Parses comma-separated rows including CRLF, escaped quotes and multiline text.
List<CsvRow> readCsv(String input) {
  if (utf8.encode(input).length > 25 * 1024 * 1024 || input.contains('\x00')) {
    throw const FormatException('CSV 过大或包含二进制内容');
  }
  final text = input.startsWith('\ufeff') ? input.substring(1) : input;
  final rows = <CsvRow>[];
  var row = <String>[], field = StringBuffer();
  var line = 1, begin = 1, offset = 0;
  var quoted = false, closed = false;
  void finish() {
    if (row.length >= 128) throw FormatException('第 $begin 行超过 128 列');
    row.add(field.toString());
    field = StringBuffer();
    closed = false;
  }

  for (var i = 0; i <= text.length; i++) {
    if (i - offset > 1024 * 1024) throw FormatException('第 $begin 行过长');
    final end = i == text.length;
    final c = end ? '\n' : text[i];
    if (quoted) {
      if (end) throw FormatException('第 $begin 行的引号未闭合');
      if (c == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          quoted = false;
          closed = true;
        }
      } else {
        if (c == '\n' || (c == '\r' && !text.startsWith('\n', i + 1))) line++;
        field.write(c);
      }
    } else if (c == '\r' || c == '\n') {
      if (utf8.encode(text.substring(offset, i)).length > 1024 * 1024) {
        throw FormatException('第 $begin 行过长');
      }
      finish();
      if (row.any((s) => s.trim().isNotEmpty)) {
        rows.add((line: begin, cells: row));
      }
      if (rows.length > 100020) throw const FormatException('CSV 记录超过十万条');
      if (c == '\r' && text.startsWith('\n', i + 1)) i++;
      row = [];
      begin = ++line;
      offset = i + 1;
    } else if (c == ',') {
      finish();
    } else if (closed) {
      throw FormatException('第 $begin 行引号后有多余内容');
    } else if (c == '"') {
      if (field.isNotEmpty) throw FormatException('第 $begin 行引号位置错误');
      quoted = true;
    } else {
      field.write(c);
    }
  }
  return rows;
}

/// Quote all cells. The caller also guards formula-like cell values.
String csvLine(Iterable<String> cells) =>
    cells.map((s) => '"${s.replaceAll('"', '""')}"').join(',');

/// Includes common full-width formula prefixes accepted by spreadsheet software.
bool needsGuard(String s) => RegExp(r'^[\t\r\n]|^\s*[=+@\-＝＋＠－]').hasMatch(s);
