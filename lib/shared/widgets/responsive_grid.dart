import 'package:flutter/material.dart';

/// Lays [children] out in as many columns as fit (each at least
/// [minTileWidth] wide, at most [maxColumns]). Unlike a GridView the tiles are
/// never forced into a fixed height, so text can never overflow, whatever the
/// screen width or language.
///
/// With [equalHeight] every tile in a row is stretched to the tallest one
/// (do not use it with tiles that contain a LayoutBuilder).
class ResponsiveGrid extends StatelessWidget {
  const ResponsiveGrid({
    super.key,
    required this.children,
    this.minTileWidth = 300,
    this.maxColumns = 3,
    this.spacing = 16,
    this.equalHeight = false,
  });

  final List<Widget> children;
  final double minTileWidth;
  final int maxColumns;
  final double spacing;
  final bool equalHeight;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final available = constraints.maxWidth.isFinite ? constraints.maxWidth : minTileWidth;
      var columns = ((available + spacing) / (minTileWidth + spacing)).floor();
      if (columns < 1) columns = 1;
      if (columns > maxColumns) columns = maxColumns;
      if (columns > children.length && children.isNotEmpty) columns = children.length;
      final tileWidth = (available - spacing * (columns - 1)) / columns;

      if (!equalHeight) {
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [for (final child in children) SizedBox(width: tileWidth, child: child)],
        );
      }

      final rows = <Widget>[];
      for (var i = 0; i < children.length; i += columns) {
        final slice = children.skip(i).take(columns).toList();
        rows.add(IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var c = 0; c < columns; c++) ...[
              if (c > 0) SizedBox(width: spacing),
              Expanded(child: c < slice.length ? slice[c] : const SizedBox.shrink()),
            ],
          ]),
        ));
        if (i + columns < children.length) rows.add(SizedBox(height: spacing));
      }
      return Column(children: rows);
    });
  }
}
