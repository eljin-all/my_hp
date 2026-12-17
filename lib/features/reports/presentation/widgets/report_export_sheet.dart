import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/di/providers.dart';
import 'package:project_hp/core/presentation/widgets/glass.dart';
import 'package:project_hp/core/theme/app_theme.dart';
import 'package:project_hp/features/reports/presentation/reports_provider.dart';

class ReportExportSheet extends ConsumerStatefulWidget {
  const ReportExportSheet({super.key});

  @override
  ConsumerState<ReportExportSheet> createState() => _ReportExportSheetState();
}

class _ReportExportSheetState extends ConsumerState<ReportExportSheet> {
  int _periodIndex = 1;
  bool _working = false;

  int get _days => switch (_periodIndex) {
        0 => 7,
        1 => 30,
        _ => 90,
      };

  Future<void> _export({required bool pdf}) async {
    if (_working) return;
    final now = DateTime.now();
    final to = DateTime(now.year, now.month, now.day);
    final from = to.subtract(Duration(days: _days - 1));
    setState(() => _working = true);
    try {
      final service = ref.read(reportServiceProvider);
      final sharer = ref.read(fileSharerProvider);
      final Uint8List bytes;
      final String mime;
      final String fileName;
      final stamp = '${_two(from.year)}-${_two(from.month)}-${_two(from.day)}'
          '_${_two(to.year)}-${_two(to.month)}-${_two(to.day)}';
      if (pdf) {
        bytes = await service.buildPdf(from: from, to: to);
        mime = 'application/pdf';
        fileName = 'my_hp_report_$stamp.pdf';
      } else {
        final csv = await service.buildCsv(from: from, to: to);
        bytes = Uint8List.fromList(utf8.encode(csv));
        mime = 'text/csv';
        fileName = 'my_hp_report_$stamp.csv';
      }
      await sharer.shareBytes(
        bytes,
        fileName: fileName,
        mimeType: mime,
        subject: 'My HP — отчёт для врача',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              pdf ? 'PDF-отчёт сформирован' : 'CSV-отчёт сформирован',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось сформировать отчёт: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  static String _two(int value) => value.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const GlassHandle(),
        Row(
          children: [
            Expanded(
              child: Text(
                'Отчёт для врача',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            GlassIconButton(
              icon: Icons.close_rounded,
              onTap: () => Navigator.pop(context),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Отчёт формируется только на устройстве и содержит профиль, '
          'выбранные записи, дневник, историю HP, тренды и наблюдения. '
          'Файл не защищён паролем — передавайте его только врачу.',
          style: theme.textTheme.bodySmall?.copyWith(
            height: 1.45,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < 3; i++)
              GlassChip(
                label: switch (i) { 0 => '7 дней', 1 => '30 дней', _ => '90 дней' },
                selected: _periodIndex == i,
                onTap: _working ? null : () => setState(() => _periodIndex = i),
              ),
          ],
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: GlassButton(
                label: 'PDF',
                icon: Icons.picture_as_pdf_rounded,
                color: AppPalette.danger,
                loading: _working,
                onTap: _working ? null : () => _export(pdf: true),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: GlassButton(
                label: 'CSV',
                icon: Icons.table_chart_rounded,
                color: AppPalette.mint,
                loading: _working,
                onTap: _working ? null : () => _export(pdf: false),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}
