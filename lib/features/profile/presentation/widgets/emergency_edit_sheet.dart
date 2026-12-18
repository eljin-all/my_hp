import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/di/providers.dart';
import 'package:project_hp/core/presentation/widgets/glass.dart';
import 'package:project_hp/features/emergency/presentation/emergency_provider.dart';

class EmergencyEditSheet extends ConsumerStatefulWidget {
  final EmergencySettings? current;

  const EmergencyEditSheet({super.key, required this.current});

  @override
  ConsumerState<EmergencyEditSheet> createState() => _EmergencyEditSheetState();
}

class _EmergencyEditSheetState extends ConsumerState<EmergencyEditSheet> {
  late final TextEditingController _phoneController;
  late final TextEditingController _thresholdController;
  late bool _enabled;

  @override
  void initState() {
    super.initState();
    final current = widget.current;
    _phoneController = TextEditingController(text: current?.phone ?? '');
    _thresholdController = TextEditingController(
      text: (current?.threshold ?? 30).toString(),
    );
    _enabled = current?.enabled ?? false;
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _thresholdController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final threshold = int.tryParse(_thresholdController.text.trim());
    final phone = _phoneController.text.trim();
    if (threshold == null || threshold < 0 || threshold > 50) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Порог должен быть от 0 до 50')),
      );
      return;
    }
    if (_enabled && phone.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Введи номер больницы')));
      return;
    }
    if (phone.isNotEmpty && !RegExp(r'^\d+$').hasMatch(phone)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Номер может содержать только цифры')),
      );
      return;
    }
    await ref
        .read(emergencyRepositoryProvider)
        .saveSettings(enabled: _enabled, phone: phone, threshold: threshold);
    ref.invalidate(emergencySettingsProvider);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const GlassHandle(),
        Text(
          'Экстренная помощь',
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Text(
          'Если HP опустится ниже порога, приложение предложит позвонить.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(
              context,
            ).colorScheme.onSurface.withValues(alpha: 0.55),
          ),
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Предлагать звонок'),
          value: _enabled,
          onChanged: (value) => setState(() => _enabled = value),
        ),
        const SizedBox(height: 4),
        TextField(
          controller: _phoneController,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
            labelText: 'Номер больницы',
            prefixIcon: Icon(Icons.phone_rounded),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _thresholdController,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Порог HP (0–50)',
            prefixIcon: Icon(Icons.speed_rounded),
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: GlassButton(
                label: 'Отмена',
                secondary: true,
                onTap: () => Navigator.pop(context, false),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: GlassButton(
                label: 'Сохранить',
                icon: Icons.check_rounded,
                onTap: _save,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
