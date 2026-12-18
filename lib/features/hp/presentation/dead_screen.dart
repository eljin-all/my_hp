import 'package:flutter/material.dart';

import 'package:project_hp/features/emergency/data/emergency_service.dart';
import 'package:project_hp/core/theme/app_theme.dart';
import 'package:project_hp/core/presentation/widgets/glass.dart';

class DeadScreen extends StatefulWidget {
  final bool canCall;
  final String phone;

  const DeadScreen({super.key, this.canCall = false, this.phone = ''});

  @override
  State<DeadScreen> createState() => _DeadScreenState();
}

class _DeadScreenState extends State<DeadScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<double> _scale;
  bool _closing = false;

  void _close([bool? revived]) {
    if (_closing) return;
    _closing = true;
    Navigator.pop(context, revived);
  }

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    _fade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0, 0.7, curve: Curves.easeOut),
    );
    _scale = Tween<double>(begin: 0.9, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0, 0.7, curve: Curves.easeOutBack),
      ),
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppPalette.darkBackground[0],
      body: Stack(
        fit: StackFit.expand,
        children: [
          SafeArea(
            child: Center(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, child) {
                  return Opacity(
                    opacity: _fade.value,
                    child: Transform.scale(
                      scale: _scale.value,
                      child: child,
                    ),
                  );
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: GlassContainer(
                    strong: true,
                    tint: AppPalette.primary,
                    padding: const EdgeInsets.fromLTRB(24, 30, 24, 24),
                    borderRadius: BorderRadius.circular(34),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 84,
                          height: 84,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(0xFFD98A8A),
                          ),
                          child: const Icon(
                            Icons.favorite_border_rounded,
                            color: Color(0xFF231515),
                            size: 38,
                          ),
                        ),
                        const SizedBox(height: 24),
                        const Text(
                          'ТЫ НА НУЛЕ',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Color(0xFFE3A3A3),
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'HP упал до минимума. Это не приговор — '
                          'можно восстановиться и продолжить вести дневник.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.62),
                            fontSize: 14,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 26),
                        SizedBox(
                          width: double.infinity,
                          child: GlassButton(
                            label: 'Восстановиться',
                            icon: Icons.bolt_rounded,
                            color: const Color(0xFFE09393),
                            onTap: () => _close(true),
                          ),
                        ),
                        if (widget.canCall) ...[
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: GlassButton(
                              label: 'Позвонить в больницу',
                              icon: Icons.phone_rounded,
                              secondary: true,
                              onTap: () async {
                                await EmergencyService.makeEmergencyCall(
                                  widget.phone,
                                );
                              },
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        TextButton(
                          onPressed: () => _close(),
                          child: Text(
                            'Вернуться без восстановления',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.45),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
