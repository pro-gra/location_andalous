import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';

/// One gallery picture. Replace the entries below with the agency's own photos.
class GalleryItem {
  const GalleryItem({this.url, this.asset});
  final String? url;
  final String? asset;
}

/// Placeholder pictures for now (travel photos plus the agency's own cars).
const kGalleryItems = [
  GalleryItem(url: 'https://images.unsplash.com/photo-1500375592092-40eb2168fd21?auto=format&fit=crop&w=1000&q=85'),
  GalleryItem(asset: 'assets/images/cars/peugeot_208/peugeot-208-black.png'),
  GalleryItem(url: 'https://images.unsplash.com/photo-1518548419970-58e3b4079ab2?auto=format&fit=crop&w=1000&q=85'),
  GalleryItem(url: 'https://images.unsplash.com/photo-1464822759023-fed622ff2c3b?auto=format&fit=crop&w=1000&q=85'),
  GalleryItem(asset: 'assets/images/cars/dacia_sandero/sandero-stepway-black.png'),
  GalleryItem(url: 'https://images.unsplash.com/photo-1539020140153-e479b8c22e70?auto=format&fit=crop&w=1000&q=85'),
  GalleryItem(url: 'https://images.unsplash.com/photo-1500530855697-b586d89ba3ee?auto=format&fit=crop&w=1000&q=85'),
  GalleryItem(asset: 'assets/images/cars/renault_clio_5/clio5-black.png'),
];

/// Masonry gallery on laptops, swipeable strip on phones, tap to enlarge.
class GallerySection extends StatelessWidget {
  const GallerySection({super.key, required this.eyebrow, required this.title, required this.subtitle});

  final String eyebrow;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 760;
    return Container(
      color: AppColors.cream,
      padding: EdgeInsets.symmetric(vertical: compact ? 56 : 84, horizontal: compact ? 20 : 30),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1220),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(width: 28, height: 2, color: AppColors.brass),
              const SizedBox(width: 10),
              Text(eyebrow, style: const TextStyle(color: AppColors.brassDeep, fontSize: 11, letterSpacing: 2, fontWeight: FontWeight.w900)),
            ]),
            const SizedBox(height: 14),
            Text(title, style: TextStyle(color: AppColors.forestDeep, fontSize: compact ? 28 : 40, height: 1.1, fontWeight: FontWeight.w900, letterSpacing: -1.2)),
            const SizedBox(height: 12),
            Text(subtitle, style: const TextStyle(color: AppColors.muted, fontSize: 14, height: 1.6)),
            const SizedBox(height: 28),
            compact ? _strip(context) : _masonry(context),
          ]),
        ),
      ),
    );
  }

  Widget _strip(BuildContext context) => SizedBox(
        height: 320,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: kGalleryItems.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (_, i) => SizedBox(width: 250, child: _Tile(item: kGalleryItems[i])),
        ),
      );

  Widget _masonry(BuildContext context) {
    // Three columns with different tile heights for a lively rhythm.
    const heights = [
      [300.0, 220.0, 260.0],
      [220.0, 330.0, 230.0],
      [270.0, 250.0, 260.0],
    ];
    final cols = [
      for (var c = 0; c < 3; c++)
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(left: c == 0 ? 0 : 7, right: c == 2 ? 0 : 7),
            child: Column(children: [
              for (var r = 0; r < 3; r++)
                if (c + r * 3 < kGalleryItems.length)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: SizedBox(height: heights[c][r], child: _Tile(item: kGalleryItems[c + r * 3])),
                  ),
            ]),
          ),
        ),
    ];
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: cols);
  }
}

class _Tile extends StatefulWidget {
  const _Tile({required this.item});
  final GalleryItem item;

  @override
  State<_Tile> createState() => _TileState();
}

class _TileState extends State<_Tile> {
  bool _hover = false;

  Widget _image(BoxFit fit) {
    final placeholder = const DecoratedBox(
      decoration: BoxDecoration(gradient: LinearGradient(colors: [AppColors.stone, AppColors.stoneDeep])),
    );
    if (widget.item.asset != null) {
      return DecoratedBox(
        decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [AppColors.cream, AppColors.stoneDeep])),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Image.asset(widget.item.asset!, fit: BoxFit.contain, errorBuilder: (_, __, ___) => placeholder),
        ),
      );
    }
    return Image.network(
      widget.item.url!,
      fit: fit,
      webHtmlElementStrategy: WebHtmlElementStrategy.prefer,
      loadingBuilder: (c, child, p) => p == null ? child : placeholder,
      errorBuilder: (_, __, ___) => placeholder,
    );
  }

  void _zoom() {
    showDialog<void>(
      context: context,
      builder: (ctx) => GestureDetector(
        onTap: () => Navigator.pop(ctx),
        child: Container(
          color: Colors.black87,
          padding: const EdgeInsets.all(18),
          child: InteractiveViewer(child: Center(child: _image(BoxFit.contain))),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        cursor: SystemMouseCursors.zoomIn,
        child: GestureDetector(
          onTap: _zoom,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: AnimatedScale(
              scale: _hover ? 1.05 : 1,
              duration: const Duration(milliseconds: 380),
              curve: Curves.easeOutCubic,
              child: SizedBox.expand(child: _image(BoxFit.cover)),
            ),
          ),
        ),
      );
}
