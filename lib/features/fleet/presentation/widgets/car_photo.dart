import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';

/// A locally bundled vehicle photograph. The asset is intentionally the
/// only supported source so customer-facing fleet imagery stays consistent.
class CarPhoto extends StatelessWidget {
  const CarPhoto({
    super.key,
    this.assetPath,
    this.padding = EdgeInsets.zero,
    this.iconSize = 90,
  });

  final String? assetPath;
  final EdgeInsets padding;
  final double iconSize;

  Widget _icon() => Center(child: Icon(Icons.directions_car_rounded, size: iconSize, color: AppColors.muted));

  Widget _bundled() {
    final path = assetPath;
    if (path == null || path.isEmpty) return _icon();
    return Padding(
      padding: padding,
      child: Image.asset(
        path,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        errorBuilder: (_, __, ___) => _icon(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => _bundled();
}
