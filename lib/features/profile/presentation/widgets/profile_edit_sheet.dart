import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/di/providers.dart';
import 'package:project_hp/core/presentation/widgets/glass.dart';
import 'package:project_hp/features/catalog/presentation/diseases_provider.dart';
import 'package:project_hp/features/profile/domain/entities/user_model.dart';
import 'package:project_hp/features/profile/presentation/user_provider.dart';

class ProfileEditSheet extends ConsumerStatefulWidget {
  final UserModel? current;

  const ProfileEditSheet({super.key, required this.current});

  @override
  ConsumerState<ProfileEditSheet> createState() => _ProfileEditSheetState();
}

class _ProfileEditSheetState extends ConsumerState<ProfileEditSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _ageController;
  late final TextEditingController _heightController;
  late final TextEditingController _weightController;
  late String _gender;

  @override
  void initState() {
    super.initState();
    final current = widget.current;
    _nameController = TextEditingController(text: current?.name ?? '');
    _ageController = TextEditingController(text: current?.age.toString() ?? '');
    _heightController = TextEditingController(
      text: current?.height.toStringAsFixed(0) ?? '',
    );
    _weightController = TextEditingController(
      text: current?.weight.toStringAsFixed(1) ?? '',
    );
    _gender = current?.gender ?? 'male';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _ageController.dispose();
    _heightController.dispose();
    _weightController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final age = int.tryParse(_ageController.text.trim());
    final height = double.tryParse(_heightController.text.trim());
    final weight = double.tryParse(_weightController.text.trim());
    if (age == null ||
        age < 1 ||
        age > 120 ||
        height == null ||
        height < 50 ||
        height > 300 ||
        weight == null ||
        weight < 10 ||
        weight > 500) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Проверь возраст, рост и вес')),
      );
      return;
    }
    final user = UserModel(
      name: _nameController.text.trim().isEmpty
          ? 'Друг'
          : _nameController.text.trim(),
      age: age,
      height: height,
      weight: weight,
      gender: _gender,
    );
    await ref.read(userNotifierProvider.notifier).saveUser(user);
    final previousGender = widget.current?.gender;
    if (previousGender != null && previousGender != user.gender) {
      final selectionRepo = ref.read(selectionRepositoryProvider);
      final catalogRepo = ref.read(catalogRepositoryProvider);
      final ids = await selectionRepo.getDiseases();
      if (ids.isNotEmpty) {
        final validDiseases = await catalogRepo.getDiseasesByIds(
          ids,
          gender: user.gender,
        );
        final validIds = validDiseases.map((d) => d.id).toSet();
        if (validIds.length != ids.length) {
          await selectionRepo.saveDiseases(
            ids.where(validIds.contains).toList(),
          );
          ref.invalidate(selectedDiseasesProvider);
        }
      }
    }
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
          'Профиль',
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _nameController,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Имя',
            prefixIcon: Icon(Icons.person_outline_rounded),
          ),
        ),
        const SizedBox(height: 10),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(
              value: 'male',
              label: Text('Мужской'),
              icon: Icon(Icons.male_rounded),
            ),
            ButtonSegment(
              value: 'female',
              label: Text('Женский'),
              icon: Icon(Icons.female_rounded),
            ),
          ],
          selected: {_gender},
          onSelectionChanged: (value) {
            setState(() => _gender = value.first);
          },
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _ageController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Возраст'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _heightController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Рост, см'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _weightController,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Вес, кг'),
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
