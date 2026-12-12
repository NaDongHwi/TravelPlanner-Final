// Layout port of NaDongHwi/TravelPlanner_Backend PdfExportService, commit 73ed603.
// Keeps Flutter's current formatted data, currencies and beneficial-pass filtering.
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

const _navy = PdfColor.fromInt(0xff1f3a5f),
    _soft = PdfColor.fromInt(0xffe8eef5),
    _teal = PdfColor.fromInt(0xff0f766e),
    _tealSoft = PdfColor.fromInt(0xffe6f4f2),
    _ink = PdfColor.fromInt(0xff22272e),
    _gray = PdfColor.fromInt(0xff6b7280),
    _line = PdfColor.fromInt(0xffdde2e8),
    _paper = PdfColor.fromInt(0xfff6f7f9);

String itineraryPdfDayHeading(int day, String date) =>
    '$day일차 일정${date.isNotEmpty && !RegExp(r'날짜 미정|날짜 미지정').hasMatch(date) ? ' · $date' : ''}';
List<String> _chunks(String text) {
  var remaining = text.trim();
  final parts = <String>[];
  while (remaining.runes.length > 320) {
    final prefix = String.fromCharCodes(remaining.runes.take(320));
    final sentence = prefix.lastIndexOf('. '), space = prefix.lastIndexOf(' ');
    final split = sentence > 120
        ? sentence + 1
        : (space > 120 ? space : prefix.length);
    parts.add(remaining.substring(0, split).trim());
    remaining = remaining.substring(split).trim();
  }
  if (remaining.isNotEmpty) parts.add(remaining);
  return parts;
}

pw.Text _text(
  String value, {
  double size = 9.5,
  PdfColor color = _ink,
  bool bold = false,
}) => pw.Text(
  value,
  style: pw.TextStyle(
    fontSize: size,
    color: color,
    fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    lineSpacing: 2,
  ),
);
/// 섹션 제목: 왼쪽 짧은 색 막대 + 제목 (전체 밑줄 대신 가볍게)
pw.Widget pdfSectionTitle(String text) => pw.Container(
  margin: const pw.EdgeInsets.only(top: 20, bottom: 8),
  child: pw.Row(
    children: [
      pw.Container(width: 3, height: 13, color: _teal),
      pw.SizedBox(width: 7),
      _text(text, size: 12, color: _navy, bold: true),
    ],
  ),
);

/// 둥근 테두리 상자
pw.BoxDecoration _box({PdfColor? color, PdfColor border = _line}) =>
    pw.BoxDecoration(
      color: color,
      borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
      border: pw.Border.all(color: border, width: .6),
    );

/// 장소 번호 동그라미
pw.Widget _badge(String label, {PdfColor color = _navy}) => pw.Container(
  width: 17,
  height: 17,
  alignment: pw.Alignment.center,
  decoration: pw.BoxDecoration(color: color, shape: pw.BoxShape.circle),
  child: _text(label, size: 7.5, bold: true, color: PdfColors.white),
);

/// Compact time column and place column follow Donghwi's daily timetable.
/// Independent rows can flow across pages even when a description is unusually long.
List<pw.Widget> itineraryPdfCard({
  required String title,
  required String time,
  required String category,
  required String information,
  required String movement,
  required String explanation,
  int? number,
  Uri? directionsUrl,
  Uri? airportAccessUrl,
  String? detailKey,
  bool expanded = false,
}) {
  final info = <String, String>{};
  String? key;
  for (final line in information.split('\n')) {
    final match = RegExp(
      r'^(체류시간|주소|전화번호|영업시간|영업일|휴무일|평균 숙박요금|1박 최저가|숙박비|식사 장소 유형|공항 내 이동):\s*(.*)$',
    ).firstMatch(line);
    if (match != null) {
      key = match[1]!;
      info[key] = match[2]!;
    } else if (key != null && line.trim().isNotEmpty) {
      info[key] = '${info[key]}\n$line';
    }
  }
  if (info['식사 장소 유형'] == '식당') info.remove('식사 장소 유형');
  final access = info.remove('공항 내 이동');
  final stay = info.remove('체류시간');
  // 왼쪽: 시간, 오른쪽: 세로선(타임라인) 옆에 내용. 줄마다 나눠 두어 긴 설명도 페이지를 넘어 이어진다
  pw.Widget row(
    String stamp,
    pw.Widget content, {
    bool first = false,
    PdfColor rail = _line,
    double top = 2,
  }) => pw.Table(
    columnWidths: {
      0: const pw.FlexColumnWidth(15),
      1: const pw.FlexColumnWidth(85),
    },
    children: [
      pw.TableRow(
        children: [
          pw.Container(
            padding: pw.EdgeInsets.only(top: first ? 2 : 0, right: 8),
            child: _text(stamp, size: 9.5, color: _navy, bold: true),
          ),
          pw.Container(
            padding: pw.EdgeInsets.fromLTRB(12, top, 4, 2),
            decoration: pw.BoxDecoration(
              border: pw.Border(left: pw.BorderSide(color: rail, width: 1.4)),
            ),
            child: content,
          ),
        ],
      ),
    ],
  );
  final visibleInfo = info.entries
      .where(
        (entry) =>
            expanded ||
            [
              '영업시간',
              '영업일',
              '휴무일',
              '평균 숙박요금',
              '1박 최저가',
              '숙박비',
            ].contains(entry.key),
      )
      .toList();
  final visibleMovement = expanded
      ? movement
      : movement
            .split('\n')
            .where((line) => line.startsWith('이동:') || line.startsWith('교통비:'))
            .join('\n');
  final desc = explanation.replaceFirst(RegExp(r'^설명:\s*'), '').trim();
  final heading = pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      if (number != null) ...[_badge('$number'), pw.SizedBox(width: 6)],
      pw.Expanded(
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            _text(title, size: 11, bold: true),
            pw.SizedBox(height: 1),
            _text(
              '$category${stay != null ? ' · 체류 $stay' : ''}',
              size: 8,
              color: _teal,
            ),
          ],
        ),
      ),
    ],
  );
  final hasMove =
      visibleMovement.trim().isNotEmpty ||
      access != null ||
      directionsUrl != null;
  return [
    row(
      time,
      detailKey != null
          ? pw.Anchor(
              name: '${expanded ? 'details' : 'stop'}-$detailKey',
              child: heading,
            )
          : heading,
      first: true,
      rail: _navy,
      top: 0,
    ),
    for (final chunk in _chunks(desc))
      row('', _text(chunk, size: 9, color: _ink), top: 4),
    for (final entry in visibleInfo)
      for (final chunk in _chunks(entry.value))
        row(
          '',
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.SizedBox(
                width: 58,
                child: _text(entry.key, size: 8, color: _gray),
              ),
              pw.Expanded(child: _text(chunk, size: 8.5, color: _gray)),
            ],
          ),
        ),
    if (hasMove) ...[
      row(
        '',
        _text(
          visibleMovement.trim().isEmpty && access != null
              ? '공항에서 대중교통으로 이동'
              : '오는 방법',
          size: 8,
          bold: true,
          color: _teal,
        ),
        rail: _teal,
        top: 5,
      ),
      if (access != null)
        for (final chunk in _chunks(access))
          row('', _text(chunk, size: 8.5, color: _teal), rail: _teal),
      if (airportAccessUrl != null)
        row(
          '',
          pw.UrlLink(
            destination: airportAccessUrl.toString(),
            child: _text('공항 → 승차 지점 경로 보기 ›', size: 8.5, color: _teal),
          ),
          rail: _teal,
        ),
      for (final chunk in _chunks(visibleMovement))
        row('', _text(chunk, size: 8.5, color: _teal), rail: _teal),
      if (directionsUrl != null)
        row(
          '',
          pw.UrlLink(
            destination: directionsUrl.toString(),
            child: _text('구글 지도로 경로 보기 ›', size: 8.5, color: _teal),
          ),
          rail: _teal,
        ),
    ],
    if (detailKey != null)
      row(
        '',
        pw.Link(
          destination: '${expanded ? 'stop' : 'details'}-$detailKey',
          child: _text(
            expanded ? '‹ 일정으로 돌아가기' : '방문·이동 상세 보기 ›',
            size: 8.5,
            color: _gray,
          ),
        ),
        top: 4,
      ),
    pw.SizedBox(height: 12),
  ];
}

class ItineraryPdfDay {
  ItineraryPdfDay({
    required this.number,
    required this.date,
    required this.guidance,
    required this.items,
    this.details = const [],
  });
  final int number;
  final String date;
  final Map<String, String> guidance;
  final List<pw.Widget> items;
  final List<pw.Widget> details;
}

Future<Uint8List> buildDonghwiSchedulePdf({
  required pw.Font regular,
  required pw.Font bold,
  required pw.Font japanese,
  required String title,
  required String period,
  required Map<String, String> information,
  required Map<String, String> costs,
  required List<Map<String, String>> lodgings,
  required List<String> passes,
  required List<String> notes,
  required List<ItineraryPdfDay> days,
  String comment = '',
}) async {
  final doc = pw.Document(title: '$title 일정표', creator: 'Travel Planner');
  final theme = pw.ThemeData.withFont(
    base: regular,
    bold: bold,
    fontFallback: [japanese],
  );
  final today = DateTime.now().toUtc().add(const Duration(hours: 9));
  pw.Widget footer(pw.Context c) => pw.Container(
    padding: const pw.EdgeInsets.only(top: 6),
    decoration: const pw.BoxDecoration(
      border: pw.Border(top: pw.BorderSide(color: _line, width: .6)),
    ),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        _text(
          '$title · ${today.year}.${today.month.toString().padLeft(2, '0')}.${today.day.toString().padLeft(2, '0')} 만듦',
          size: 7.5,
          color: _gray,
        ),
        _text('${c.pageNumber} / ${c.pagesCount}', size: 7.5, color: _gray),
      ],
    ),
  );
  pw.MultiPage page(List<pw.Widget> content) => pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    maxPages: 200,
    margin: const pw.EdgeInsets.fromLTRB(40, 40, 40, 44),
    theme: theme,
    footer: footer,
    build: (_) => content,
  );
  final entries = information.entries
      .where((e) => e.value.trim().isNotEmpty)
      .toList();
  // 같은 안내가 여러 번 들어오면 한 번만 (환율 안내는 앱 화면에만)
  final shownNotes = <String>[
    for (final line in notes)
      if (line.trim().isNotEmpty && !RegExp(r'원화|100원|환율').hasMatch(line))
        line.trim(),
  ].toSet().toList();
  String glance(ItineraryPdfDay day) {
    final stops = (day.guidance['관광지'] ?? '')
        .split(' · ')
        .where((s) => s.trim().isNotEmpty)
        .toList();
    if (stops.isEmpty) return '자유 일정';
    return stops.length <= 3
        ? stops.join(' · ')
        : '${stops.take(3).join(' · ')} 외 ${stops.length - 3}곳';
  }

  String shortDate(String date) =>
      RegExp(r'날짜 미정|날짜 미지정').hasMatch(date) ? '' : date;

  doc.addPage(
    page([
      // 표지 머리
      pw.Container(
        width: double.infinity,
        padding: const pw.EdgeInsets.fromLTRB(24, 22, 24, 22),
        decoration: const pw.BoxDecoration(
          color: _navy,
          borderRadius: pw.BorderRadius.all(pw.Radius.circular(10)),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            _text(
              'TRAVEL PLAN · ${days.length}일',
              size: 8.5,
              color: const PdfColor.fromInt(0xffa9c1dd),
            ),
            pw.SizedBox(height: 8),
            _text(title, size: 22, bold: true, color: PdfColors.white),
            pw.SizedBox(height: 6),
            _text(period, size: 11, color: const PdfColor.fromInt(0xffdce6f1)),
          ],
        ),
      ),
      pw.SizedBox(height: 12),
      // 여행 정보: 2칸씩 둥근 칸
      for (var i = 0; i < entries.length; i += 2)
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 6),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              for (var j = i; j < i + 2; j++) ...[
                if (j > i) pw.SizedBox(width: 6),
                pw.Expanded(
                  child: j < entries.length
                      ? pw.Container(
                          padding: const pw.EdgeInsets.fromLTRB(10, 7, 10, 7),
                          decoration: _box(color: _paper, border: _paper),
                          child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              _text(entries[j].key, size: 7.5, color: _gray),
                              pw.SizedBox(height: 2),
                              _text(entries[j].value, size: 9.5),
                            ],
                          ),
                        )
                      : pw.SizedBox(),
                ),
              ],
            ],
          ),
        ),
      if (costs.isNotEmpty) ...[
        pdfSectionTitle('예상 경비'),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            for (final entry in costs.entries) ...[
              if (entry.key != costs.keys.first) pw.SizedBox(width: 6),
              pw.Expanded(
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(10),
                  decoration: _box(),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      _text(entry.key, size: 8, color: _gray),
                      pw.SizedBox(height: 5),
                      _text(entry.value, size: 14, bold: true, color: _navy),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
        pw.SizedBox(height: 5),
        _text('식비·입장료는 포함되지 않습니다.', size: 7.5, color: _gray),
      ],
      if (days.isNotEmpty) ...[
        pdfSectionTitle('일정 한눈에 보기'),
        pw.TableHelper.fromTextArray(
          headers: ['일차', '날짜', '주요 방문지'],
          data: [
            for (final day in days)
              ['${day.number}일차', shortDate(day.date), glance(day)],
          ],
          columnWidths: {
            0: const pw.FixedColumnWidth(48),
            1: const pw.FixedColumnWidth(92),
            2: const pw.FlexColumnWidth(),
          },
          headerStyle: pw.TextStyle(
            fontSize: 8,
            color: _navy,
            fontWeight: pw.FontWeight.bold,
          ),
          headerDecoration: const pw.BoxDecoration(color: _soft),
          cellStyle: const pw.TextStyle(fontSize: 8.5, color: _ink),
          oddRowDecoration: const pw.BoxDecoration(color: _paper),
          border: null,
          cellPadding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 5),
          cellAlignment: pw.Alignment.centerLeft,
          headerAlignment: pw.Alignment.centerLeft,
        ),
      ],
      if (lodgings.isNotEmpty) ...[
        pdfSectionTitle('숙소'),
        pw.TableHelper.fromTextArray(
          headers: ['숙소', '기간', '1박 최저가'],
          data: [
            for (final lodging in lodgings)
              [
                lodging['name'] ?? '',
                lodging['period'] ?? '',
                lodging['price'] ?? '',
              ],
          ],
          columnWidths: {
            0: const pw.FlexColumnWidth(5),
            1: const pw.FlexColumnWidth(3),
            2: const pw.FlexColumnWidth(2),
          },
          headerStyle: pw.TextStyle(
            fontSize: 8,
            color: _navy,
            fontWeight: pw.FontWeight.bold,
          ),
          headerDecoration: const pw.BoxDecoration(color: _soft),
          cellStyle: const pw.TextStyle(fontSize: 8.5, color: _ink),
          oddRowDecoration: const pw.BoxDecoration(color: _paper),
          border: null,
          cellPadding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 5),
          cellAlignment: pw.Alignment.centerLeft,
          headerAlignment: pw.Alignment.centerLeft,
        ),
      ],
      if (passes.isNotEmpty) ...[
        pdfSectionTitle('추천 교통패스'),
        for (final line in passes)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 4),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                _text('•  ', size: 9, color: _teal, bold: true),
                pw.Expanded(child: _text(line, size: 9)),
              ],
            ),
          ),
      ],
      if (comment.trim().isNotEmpty) ...[
        pdfSectionTitle('플래너 코멘트'),
        for (final chunk in _chunks(comment))
          pw.Container(
            width: double.infinity,
            margin: const pw.EdgeInsets.only(bottom: 4),
            padding: const pw.EdgeInsets.fromLTRB(12, 9, 12, 9),
            decoration: const pw.BoxDecoration(
              color: _tealSoft,
              border: pw.Border(left: pw.BorderSide(color: _teal, width: 2)),
            ),
            child: _text(chunk, size: 9),
          ),
      ],
      if (shownNotes.isNotEmpty) ...[
        pdfSectionTitle('알아 둘 점'),
        for (final line in shownNotes)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 4),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                _text('•  ', size: 8.5, color: _gray),
                pw.Expanded(child: _text(line, size: 8.5, color: _gray)),
              ],
            ),
          ),
      ],
    ]),
  );
  for (final day in days) {
    final summaryLine = [day.guidance['관광 시간'], day.guidance['교통비']]
        .whereType<String>()
        .where((s) => s.isNotEmpty)
        .join(' · ');
    final extra = day.guidance.entries
        .where(
          (e) =>
              !['관광 시간', '교통비', '관광지', '식사 장소'].contains(e.key) &&
              e.value.trim().isNotEmpty,
        )
        .toList();
    doc.addPage(
      page([
        // 하루 머리: 둥근 띠 하나에 DAY 번호 + 날짜 + 요약
        pw.Container(
          padding: const pw.EdgeInsets.fromLTRB(12, 10, 14, 10),
          decoration: const pw.BoxDecoration(
            color: _soft,
            borderRadius: pw.BorderRadius.all(pw.Radius.circular(8)),
          ),
          child: pw.Row(
            children: [
              pw.Container(
                width: 46,
                height: 46,
                alignment: pw.Alignment.center,
                decoration: const pw.BoxDecoration(
                  color: _navy,
                  borderRadius: pw.BorderRadius.all(pw.Radius.circular(8)),
                ),
                child: pw.Column(
                  mainAxisAlignment: pw.MainAxisAlignment.center,
                  children: [
                    _text(
                      'DAY',
                      size: 6.5,
                      color: const PdfColor.fromInt(0xffa9c1dd),
                    ),
                    _text(
                      '${day.number}',
                      size: 16,
                      bold: true,
                      color: PdfColors.white,
                    ),
                  ],
                ),
              ),
              pw.SizedBox(width: 12),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    _text(
                      itineraryPdfDayHeading(day.number, day.date),
                      size: 13,
                      bold: true,
                      color: _navy,
                    ),
                    if (summaryLine.isNotEmpty) ...[
                      pw.SizedBox(height: 3),
                      _text(summaryLine, size: 8.5, color: _gray),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        if (extra.isNotEmpty) ...[
          pw.SizedBox(height: 8),
          for (final entry in extra)
            pw.Padding(
              padding: const pw.EdgeInsets.fromLTRB(4, 0, 4, 4),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.SizedBox(
                    width: 52,
                    child: _text(entry.key, size: 8, color: _gray),
                  ),
                  pw.Expanded(child: _text(entry.value, size: 8.5)),
                ],
              ),
            ),
        ],
        pw.SizedBox(height: 14),
        ...day.items,
      ]),
    );
  }
  for (final day in days.where((day) => day.details.isNotEmpty)) {
    doc.addPage(
      page([
        pdfSectionTitle('${day.number}일차 · 방문·이동 상세 정보'),
        _text(
          '일정의 "방문·이동 상세 보기"를 누르면 이 페이지로 옵니다.',
          size: 8,
          color: _gray,
        ),
        pw.SizedBox(height: 12),
        ...day.details,
      ]),
    );
  }
  return doc.save();
}
