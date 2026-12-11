import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';

/// True when [url] points to a PNG, which is usually a transparent cut-out of
/// the car. Cut-outs are shown whole; ordinary photos fill the frame.
bool isCutoutUrl(String url) {
  final path = (Uri.tryParse(url)?.path ?? url).toLowerCase();
  return path.endsWith('.png');
}

/// One car picture, wherever it comes from.
///
/// Shows the admin-uploaded [imageUrl] when there is one, and the bundled
/// [assetPath] otherwise (also when the uploaded picture fails to load). The
/// network image uses the browser's own image element on the web, which is not
/// blocked by Firebase Storage CORS settings.
///
/// Needs bounded width and height from its parent (Expanded, SizedBox, ...).
class CarPhoto extends StatelessWidget {
  const CarPhoto({
    super.key,
    this.imageUrl,
    this.assetPath,
    this.padding = EdgeInsets.zero,
    this.iconSize = 90,
  });

  final String? imageUrl;
  final String? assetPath;

  /// Breathing room around cut-outs and bundled photos (never around photos).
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
  Widget build(BuildContext context) {
    final url = imageUrl?.trim() ?? '';
    if (url.isEmpty) return _bundled();
    final cutout = isCutoutUrl(url);
    return Padding(
      padding: cutout ? padding : EdgeInsets.zero,
      child: SizedBox.expand(
        child: Image.network(
          url,
          fit: cutout ? BoxFit.contain : BoxFit.cover,
          filterQuality: FilterQuality.high,
          webHtmlElementStrategy: WebHtmlElementStrategy.prefer,
          loadingBuilder: (context, child, progress) => progress == null
              ? child
              : const Center(child: SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.4))),
          errorBuilder: (_, __, ___) => _bundled(),
        ),
      ),
    );
  }
}
