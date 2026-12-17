import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/features/profile/domain/entities/user_model.dart';
import 'package:project_hp/features/profile/presentation/user_provider.dart';
import 'package:project_hp/core/theme/app_theme.dart';
import 'package:project_hp/core/presentation/widgets/glass.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _nameController = TextEditingController();
  final _ageController = TextEditingController();
  final _heightController = TextEditingController();
  final _weightController = TextEditingController();
  String _gender = 'male';
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _nameController.dispose();
    _ageController.dispose();
    _heightController.dispose();
    _weightController.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final age = int.tryParse(_ageController.text.trim());
    final height = double.tryParse(_heightController.text.trim());
    final weight = double.tryParse(_weightController.text.trim());

    if (age == null || age < 1 || age > 120) {
      setState(() => _error = 'Возраст должен быть от 1 до 120 лет');
      return;
    }
    if (height == null || height < 50 || height > 300) {
      setState(() => _error = 'Рост должен быть от 50 до 300 см');
      return;
    }
    if (weight == null || weight < 10 || weight > 500) {
      setState(() => _error = 'Вес должен быть от 10 до 500 кг');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    final name = _nameController.text.trim();
    final user = UserModel(
      name: name.isEmpty ? 'Друг' : name,
      age: age,
      height: height,
      weight: weight,
      gender: _gender,
    );
    await ref.read(userNotifierProvider.notifier).saveUser(user);
    if (!mounted) return;
    setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassScaffold(
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(19),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [AppPalette.primary, AppPalette.pink],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppPalette.primary.withValues(alpha: 0.3),
                        blurRadius: 24,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.favorite_rounded,
                    color: Colors.white,
                    size: 30,
                  ),
                ),
                const SizedBox(width: 14),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'My HP',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.8,
                      ),
                    ),
                    Text(
                      'твой дневник здоровья',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface
                            .withValues(alpha: 0.5),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 34),
            Text(
              'Начнём\nс тебя',
              style: theme.textTheme.displayMedium?.copyWith(
                fontSize: 48,
                height: 0.95,
                fontWeight: FontWeight.w900,
                letterSpacing: -2.4,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Немного данных, чтобы считать HP и показывать динамику. '
              'Всё хранится только на этом устройстве.',
              style: theme.textTheme.bodyMedium?.copyWith(
                height: 1.5,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.58),
              ),
            ),
            const SizedBox(height: 26),
            GlassContainer(
              padding: const EdgeInsets.all(18),
              borderRadius: BorderRadius.circular(30),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _nameController,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Как тебя зовут?',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Пол',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurface
                          .withValues(alpha: 0.6),
                    ),
                  ),
                  const SizedBox(height: 8),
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
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _ageController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Возраст',
                            suffixText: 'лет',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _heightController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Рост',
                            suffixText: 'см',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _weightController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Вес',
                      suffixText: 'кг',
                      prefixIcon: Icon(Icons.monitor_weight_outlined),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: GlassButton(
                      label: 'Начать вести дневник',
                      icon: Icons.arrow_forward_rounded,
                      loading: _saving,
                      onTap: _start,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: const [
                GlassPill(
                  label: '3D-системы',
                  icon: Icons.view_in_ar_rounded,
                ),
                GlassPill(
                  label: 'AI-ассистент',
                  icon: Icons.auto_awesome_rounded,
                ),
                GlassPill(
                  label: 'История HP',
                  icon: Icons.show_chart_rounded,
                ),
                GlassPill(
                  label: 'Без облака',
                  icon: Icons.lock_outline_rounded,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
