import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../data/gallery_items.dart';

/// Responsive photo gallery driven entirely by [galleryItems].
///
/// Adding pictures never requires touching this widget or the homepage: add a
/// [GalleryItem] to `gallery_items.dart` and the grid grows by itself.
class PhotoGallery extends StatelessWidget {
  const PhotoGallery({super.key, required this.items, required this.language});

  final List<GalleryItem> items;

  /// 'FR', 'EN' or 'AR'.
  final String language;

  String _title(GalleryItem i) => switch (language) {
    'EN' => i.titleEn,
    'AR' => i.titleAr,
    _ => i.titleFr,
  };

  String _category(GalleryItem i) => switch (language) {
    'EN' => i.categoryEn,
    'AR' => i.categoryAr,
    _ => i.categoryFr,
  };

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = width >= 1000 ? 4 : width >= 700 ? 3 : width >= 440 ? 2 : 1;
        const gap = 16.0;
        final tileWidth = (width - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (var i = 0; i < items.length; i++)
              SizedBox(
                width: tileWidth,
                height: tileWidth * 0.78,
                child: _GalleryTile(
                  item: items[i],
                  title: _title(items[i]),
                  category: _category(items[i]),
                  onTap: () => _openLightbox(context, i),
                ),
              ),
          ],
        );
      },
    );
  }

  void _openLightbox(BuildContext context, int initial) {
    showDialog<void>(
      context: context,
      barrierColor: const Color(0xE60F2B24),
      builder: (_) => _Lightbox(
        items: items,
        initialIndex: initial,
        titleOf: _title,
        categoryOf: _category,
      ),
    );
  }
}

class _GalleryTile extends StatefulWidget {
  const _GalleryTile({required this.item, required this.title, required this.category, required this.onTap});
  final GalleryItem item;
  final String title;
  final String category;
  final VoidCallback onTap;

  @override
  State<_GalleryTile> createState() => _GalleryTileState();
}

class _GalleryTileState extends State<_GalleryTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          transform: Matrix4.translationValues(0, _hover ? -4 : 0, 0),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppColors.hairline),
            boxShadow: [
              BoxShadow(
                color: Color(_hover ? 0x2A0F2B24 : 0x120F2B24),
                blurRadius: _hover ? 30 : 16,
                offset: Offset(0, _hover ? 16 : 8),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (item.isCutout)
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [AppColors.cream, AppColors.stoneDeep],
                    ),
                  ),
                ),
              AnimatedScale(
                scale: _hover ? 1.05 : 1,
                duration: const Duration(milliseconds: 380),
                curve: Curves.easeOut,
                child: Image.asset(
                  item.asset,
                  fit: BoxFit.cover,
                  // Studio cut-outs keep the car in the lower half of a square
                  // canvas, so bias the crop downwards.
                  alignment: item.isCutout ? const Alignment(0, 0.62) : Alignment.center,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (_, __, ___) => const ColoredBox(
                    color: AppColors.stone,
                    child: Center(child: Icon(Icons.image_not_supported_outlined, color: AppColors.muted)),
                  ),
                ),
              ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.center,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        AppColors.forestDeep.withValues(alpha: item.isCutout ? 0.0 : 0.72),
                      ],
                    ),
                  ),
                ),
              ),
              PositionedDirectional(
                start: 18,
                end: 18,
                bottom: 16,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.category.toUpperCase(),
                      style: TextStyle(
                        color: item.isCutout ? AppColors.brassDeep : AppColors.goldLight,
                        fontSize: 9.5,
                        letterSpacing: tracking(context, 1.6),
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: item.isCutout ? AppColors.ink : Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              PositionedDirectional(
                top: 14,
                end: 14,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 200),
                  opacity: _hover ? 1 : 0,
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                    child: const Icon(Icons.zoom_out_map_rounded, size: 17, color: AppColors.forest),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Lightbox extends StatefulWidget {
  const _Lightbox({
    required this.items,
    required this.initialIndex,
    required this.titleOf,
    required this.categoryOf,
  });
  final List<GalleryItem> items;
  final int initialIndex;
  final String Function(GalleryItem) titleOf;
  final String Function(GalleryItem) categoryOf;

  @override
  State<_Lightbox> createState() => _LightboxState();
}

class _LightboxState extends State<_Lightbox> {
  late final PageController _controller = PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _go(int delta) {
    final next = (_index + delta).clamp(0, widget.items.length - 1);
    _controller.animateToPage(next, duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.items[_index];
    return Dialog.fullscreen(
      backgroundColor: Colors.transparent,
      child: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => Navigator.pop(context)),
            ),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1100, maxHeight: 760),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(64, 64, 64, 28),
                  child: Column(
                    children: [
                      Expanded(
                        child: PageView.builder(
                          controller: _controller,
                          itemCount: widget.items.length,
                          onPageChanged: (i) => setState(() => _index = i),
                          itemBuilder: (context, i) {
                            final it = widget.items[i];
                            return ClipRRect(
                              borderRadius: BorderRadius.circular(22),
                              child: ColoredBox(
                                color: it.isCutout ? AppColors.cream : Colors.black,
                                child: Image.asset(
                                  it.asset,
                                  fit: it.isCutout ? BoxFit.contain : BoxFit.cover,
                                  alignment: it.isCutout ? const Alignment(0, 0.55) : Alignment.center,
                                  errorBuilder: (_, __, ___) => const Center(
                                    child: Icon(Icons.image_not_supported_outlined, color: AppColors.muted, size: 48),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        widget.titleOf(item),
                        style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${widget.categoryOf(item)}  ·  ${_index + 1} / ${widget.items.length}',
                        style: const TextStyle(color: AppColors.goldLight, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              top: 14,
              right: 14,
              child: IconButton.filled(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
                style: IconButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.forest),
              ),
            ),
            if (_index > 0)
              Positioned(
                left: 12,
                top: 0,
                bottom: 0,
                child: Center(
                  child: IconButton.filled(
                    onPressed: () => _go(-1),
                    icon: const Icon(Icons.chevron_left_rounded),
                    style: IconButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.forest),
                  ),
                ),
              ),
            if (_index < widget.items.length - 1)
              Positioned(
                right: 12,
                top: 0,
                bottom: 0,
                child: Center(
                  child: IconButton.filled(
                    onPressed: () => _go(1),
                    icon: const Icon(Icons.chevron_right_rounded),
                    style: IconButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.forest),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
