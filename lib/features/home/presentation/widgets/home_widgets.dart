import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../fleet/presentation/widgets/car_photo.dart';

/// A full-width coloured band with a centred, max-width content column and
/// padding that adapts to phone / laptop.
class SectionShell extends StatelessWidget {
  const SectionShell({super.key, required this.color, required this.child, this.maxWidth = 1220, this.gradient});
  final Color color;
  final Widget child;
  final double maxWidth;
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final compact = w < 700;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(color: color, gradient: gradient),
      padding: EdgeInsets.symmetric(horizontal: compact ? 20 : 32, vertical: compact ? 48 : 80),
      child: Center(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth), child: child)),
    );
  }
}

/// Eyebrow + title + optional subtitle block used at the top of every section.
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.eyebrow, required this.title, this.subtitle, this.light = false, this.center = false});
  final String eyebrow;
  final String title;
  final String? subtitle;
  final bool light;
  final bool center;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 700;
    final align = center ? CrossAxisAlignment.center : CrossAxisAlignment.start;
    final textAlign = center ? TextAlign.center : TextAlign.start;
    return Column(crossAxisAlignment: align, children: [
      Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 26, height: 2, color: AppColors.brass),
        const SizedBox(width: 10),
        Flexible(child: Text(eyebrow, style: TextStyle(color: light ? AppColors.goldLight : AppColors.brassDeep, fontSize: 11, letterSpacing: tracking(context, 2), fontWeight: FontWeight.w900))),
      ]),
      const SizedBox(height: 12),
      Text(title, textAlign: textAlign, style: TextStyle(color: light ? Colors.white : AppColors.forestDeep, fontSize: compact ? 27 : 38, height: 1.12, fontWeight: FontWeight.w900, letterSpacing: tracking(context, -1))),
      if (subtitle != null) ...[
        const SizedBox(height: 12),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Text(subtitle!, textAlign: textAlign, style: TextStyle(color: light ? const Color(0xFFD1D5DB) : AppColors.muted, fontSize: compact ? 14 : 15, height: 1.7)),
        ),
      ],
      SizedBox(height: compact ? 26 : 38),
    ]);
  }
}

/// Photo card (services / inspiration): image on top at a fixed ratio, text
/// below with natural height, so nothing can overflow.
class ImageCard extends StatelessWidget {
  const ImageCard({super.key, required this.imageUrl, required this.title, required this.body, this.tag, this.icon, this.accent = false});
  final String imageUrl;
  final String title;
  final String body;
  final String? tag;
  final IconData? icon;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE7E3DA)),
        boxShadow: const [BoxShadow(color: Color(0x0D0F2B24), blurRadius: 20, offset: Offset(0, 8))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        AspectRatio(
          aspectRatio: 16 / 10,
          child: Stack(fit: StackFit.expand, children: [
            Image.network(
              imageUrl,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const DecoratedBox(
                decoration: BoxDecoration(gradient: LinearGradient(colors: [AppColors.forest, AppColors.forestDeep])),
                child: Center(child: Icon(Icons.landscape_outlined, color: AppColors.goldLight, size: 42)),
              ),
            ),
            if (icon != null)
              PositionedDirectional(
                start: 14,
                top: 14,
                child: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(color: accent ? const Color(0xFFF3EBDD) : const Color(0xFFEAF1EC), borderRadius: BorderRadius.circular(13)),
                  child: Icon(icon, color: accent ? AppColors.brass : AppColors.green, size: 22),
                ),
              ),
            if (tag != null)
              PositionedDirectional(
                end: 14,
                top: 14,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: .94), borderRadius: BorderRadius.circular(30)),
                  child: Text(tag!, style: TextStyle(color: accent ? AppColors.brassDeep : AppColors.muted, fontSize: 9.5, fontWeight: FontWeight.w900, letterSpacing: tracking(context, .7))),
                ),
              ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(color: AppColors.forestDeep, fontSize: 17, fontWeight: FontWeight.w900)),
            const SizedBox(height: 7),
            Text(body, style: const TextStyle(color: AppColors.muted, fontSize: 13.5, height: 1.6)),
          ]),
        ),
      ]),
    );
  }
}

/// Icon + title + text card (steps, reassurance).
class InfoCard extends StatelessWidget {
  const InfoCard({super.key, required this.icon, required this.title, required this.body, this.number});
  final IconData icon;
  final String title;
  final String body;
  final String? number;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFEAE6DF))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(width: 48, height: 48, decoration: BoxDecoration(color: const Color(0xFFF3EBDD), borderRadius: BorderRadius.circular(14)), child: Icon(icon, color: AppColors.brass, size: 24)),
            const Spacer(),
            if (number != null) Text(number!, style: const TextStyle(color: Color(0xFFD5CEC1), fontSize: 26, fontWeight: FontWeight.w900)),
          ]),
          const SizedBox(height: 16),
          Text(title, style: const TextStyle(color: AppColors.forestDeep, fontSize: 17, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          Text(body, style: const TextStyle(color: AppColors.muted, fontSize: 13.5, height: 1.6)),
        ]),
      );
}

/// Car card used by the fleet preview and the search results. Height follows
/// its content, so it fits any column width.
class CarCard extends StatelessWidget {
  const CarCard({
    super.key,
    required this.name,
    required this.imagePath,
    required this.fuel,
    required this.transmission,
    required this.price,
    required this.perDay,
    required this.fromLabel,
    required this.reserveLabel,
    required this.onTap,
    this.luggage,
    this.seats,
    this.imageUrl,
    this.soldOut = false,
    this.leftCount,
    this.soldOutLabel = 'Indisponible',
    this.badgeLabel = 'SÉLECTION ANDALOUSS',
    this.lastLabel = 'DERNIÈRE VOITURE',
    this.availableLabel = 'DISPONIBLES',
  });

  final String name, imagePath, fuel, transmission, price, perDay, fromLabel, reserveLabel;
  final String? luggage, seats, imageUrl;
  final VoidCallback onTap;
  final bool soldOut;
  final int? leftCount;
  final String soldOutLabel, badgeLabel, lastLabel, availableLabel;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 700;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: soldOut ? null : onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: const Color(0xFFE8E0D3)),
            boxShadow: const [BoxShadow(color: Color(0x120F2B24), blurRadius: 25, offset: Offset(0, 10))],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            AspectRatio(
              aspectRatio: compact ? 16 / 10 : 16 / 11,
              child: Stack(fit: StackFit.expand, children: [
                const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFF8F7F3), Color(0xFFECE8DF)]))),
                Positioned.fill(child: Opacity(opacity: soldOut ? .45 : 1, child: CarPhoto(imageUrl: imageUrl, assetPath: imagePath, padding: const EdgeInsets.fromLTRB(14, 34, 14, 8)))),
                PositionedDirectional(
                  top: 12,
                  start: 12,
                  child: _badge(soldOut ? soldOutLabel.toUpperCase() : badgeLabel, soldOut ? const Color(0xFF9F3028) : AppColors.forestDeep, Colors.white.withValues(alpha: .92)),
                ),
                if (leftCount != null && leftCount! > 0)
                  PositionedDirectional(
                    bottom: 10,
                    end: 12,
                    child: _badge(leftCount == 1 ? lastLabel : '$leftCount $availableLabel', leftCount == 1 ? const Color(0xFF9A6A1E) : AppColors.green, leftCount == 1 ? const Color(0xFFFFF1DC) : const Color(0xFFE6F2EC)),
                  ),
              ]),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(compact ? 16 : 20, 14, compact ? 16 : 20, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: AppColors.forestDeep, fontSize: compact ? 20 : 22, fontWeight: FontWeight.w900, letterSpacing: tracking(context, -.5))),
                const SizedBox(height: 11),
                Wrap(spacing: 7, runSpacing: 7, children: [
                  _FeatureChip(icon: Icons.local_gas_station_outlined, label: fuel),
                  _FeatureChip(icon: Icons.settings_input_component_outlined, label: transmission),
                  if (seats != null) _FeatureChip(icon: Icons.airline_seat_recline_normal, label: seats!),
                  if (luggage != null) _FeatureChip(icon: Icons.luggage_outlined, label: luggage!),
                ]),
                const SizedBox(height: 16),
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(fromLabel, style: TextStyle(color: AppColors.muted, fontSize: 9, letterSpacing: tracking(context, 1), fontWeight: FontWeight.w900)),
                      const SizedBox(height: 3),
                      Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                        Flexible(child: Text(price, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: AppColors.forestDeep, fontSize: compact ? 21 : 24, fontWeight: FontWeight.w900))),
                        const SizedBox(width: 4),
                        Text(perDay, style: const TextStyle(color: AppColors.muted, fontSize: 11)),
                      ]),
                    ]),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: soldOut ? null : onTap,
                    style: FilledButton.styleFrom(
                      disabledBackgroundColor: const Color(0xFFD9D4C8),
                      backgroundColor: AppColors.forestDeep,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: EdgeInsets.symmetric(horizontal: compact ? 14 : 18, vertical: 15),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                      textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(soldOut ? soldOutLabel : reserveLabel),
                      if (!soldOut) ...[const SizedBox(width: 6), const Icon(Icons.arrow_forward_rounded, size: 15)],
                    ]),
                  ),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _badge(String text, Color fg, Color bg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(30)),
        child: Text(text, style: TextStyle(color: fg, fontSize: 9, letterSpacing: .7, fontWeight: FontWeight.w900)),
      );
}

class _FeatureChip extends StatelessWidget {
  const _FeatureChip({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(color: const Color(0xFFF7F5F0), borderRadius: BorderRadius.circular(9)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 14, color: AppColors.brassDeep),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(color: AppColors.forestDeep, fontSize: 11.5, fontWeight: FontWeight.w700)),
        ]),
      );
}

/// A tappable field of the search panel (date, place).
class BookingField extends StatelessWidget {
  const BookingField({super.key, required this.icon, required this.label, required this.value, required this.onTap, this.showArrow = true, this.placeholder = false});
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;
  final bool showArrow;
  final bool placeholder;

  @override
  Widget build(BuildContext context) => Material(
        color: const Color(0xFFF6F4EF),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
            child: Row(children: [
              Icon(icon, color: AppColors.green, size: 19),
              const SizedBox(width: 9),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: AppColors.muted, fontSize: 9, letterSpacing: tracking(context, 1.1), fontWeight: FontWeight.w900)),
                  const SizedBox(height: 5),
                  Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: placeholder ? AppColors.muted : AppColors.ink, fontSize: 12.5, fontWeight: FontWeight.w800)),
                ]),
              ),
              if (showArrow) const Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.muted, size: 17),
            ]),
          ),
        ),
      );
}

class FooterLine extends StatelessWidget {
  const FooterLine({super.key, required this.icon, required this.text, this.onTap});
  final IconData icon;
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.only(top: 1), child: Icon(icon, color: AppColors.gold, size: 17)),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.5))),
          ]),
        ),
      );
}

/// Sticky header support for the navigation bar.
class StickyHeaderDelegate extends SliverPersistentHeaderDelegate {
  StickyHeaderDelegate({required this.height, required this.child});
  final double height;
  final Widget child;

  @override
  double get minExtent => height;
  @override
  double get maxExtent => height;
  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => SizedBox.expand(child: child);
  @override
  bool shouldRebuild(covariant StickyHeaderDelegate oldDelegate) => true;
}
