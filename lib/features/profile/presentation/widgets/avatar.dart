import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:project_hp/core/theme/app_theme.dart';

class UserAvatar extends StatelessWidget {
  final String? base64Image;
  final String name;
  final double size;
  final VoidCallback? onTap;

  const UserAvatar({
    super.key,
    this.base64Image,
    required this.name,
    this.size = 72,
    this.onTap,
  });

  Uint8List? get _bytes {
    if (base64Image == null || base64Image!.isEmpty) return null;
    try {
      return base64Decode(base64Image!);
    } catch (_) {
      return null;
    }
  }

  String get _initials {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'Я';
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return '${parts.first.substring(0, 1)}${parts.last.substring(0, 1)}'
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    final image = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppPalette.primary, AppPalette.pink],
        ),
        image: bytes == null
            ? null
            : DecorationImage(
                image: MemoryImage(bytes),
                fit: BoxFit.cover,
              ),
      ),
      child: bytes == null
          ? Center(
              child: Text(
                _initials,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: size * 0.3,
                  fontWeight: FontWeight.w800,
                ),
              ),
            )
          : null,
    );

    final ring = Container(
      width: size + 8,
      height: size + 8,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.9),
            Colors.white.withValues(alpha: 0.2),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipOval(child: image),
    );

    if (onTap == null) return ring;
    return GestureDetector(onTap: onTap, child: ring);
  }
}
