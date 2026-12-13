import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';

class _StrokesPainter extends CustomPainter {
  _StrokesPainter(this.strokes);
  final List<List<Offset>> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = const Color(0xFF111827)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final dot = Paint()..color = const Color(0xFF111827);
    for (final stroke in strokes) {
      if (stroke.length == 1) {
        canvas.drawCircle(stroke.first, 1.6, dot);
      } else if (stroke.length > 1) {
        final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
        for (var i = 1; i < stroke.length; i++) {
          path.lineTo(stroke[i].dx, stroke[i].dy);
        }
        canvas.drawPath(path, line);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _StrokesPainter oldDelegate) => true;
}

/// Lets the customer sign the contract with a finger or the mouse. Returns the
/// signature as a transparent PNG (or null when cancelled).
class SignaturePadDialog extends StatefulWidget {
  const SignaturePadDialog({super.key, required this.customerName});
  final String customerName;

  @override
  State<SignaturePadDialog> createState() => _SignaturePadDialogState();
}

class _SignaturePadDialogState extends State<SignaturePadDialog> {
  final _strokes = <List<Offset>>[];
  Size _box = const Size(400, 160);

  Future<Uint8List?> _export() async {
    const outWidth = 900.0;
    final scale = outWidth / _box.width;
    final outHeight = _box.height * scale;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.scale(scale);
    _StrokesPainter(_strokes).paint(canvas, _box);
    final image = await recorder.endRecording().toImage(outWidth.round(), outHeight.round());
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.white,
      title: const Text('Signature du client'),
      content: SizedBox(
        width: 520,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${widget.customerName} signe ci-dessous avec le doigt ou la souris. En signant, le client accepte les conditions de location.', style: const TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.5)),
          const SizedBox(height: 14),
          LayoutBuilder(builder: (context, constraints) {
            final width = constraints.maxWidth;
            _box = Size(width, width * .4);
            return Container(
              width: width,
              height: _box.height,
              decoration: BoxDecoration(color: const Color(0xFFFAF9F7), borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border, width: 1.5)),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(13),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanStart: (d) => setState(() => _strokes.add([d.localPosition])),
                  onPanUpdate: (d) => setState(() => _strokes.last.add(d.localPosition)),
                  onTapDown: (d) => setState(() => _strokes.add([d.localPosition])),
                  child: CustomPaint(painter: _StrokesPainter(_strokes), size: Size.infinite),
                ),
              ),
            );
          }),
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: _strokes.isEmpty ? null : () => setState(_strokes.clear), icon: const Icon(Icons.refresh_rounded, size: 17), label: const Text('Effacer'))),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
        FilledButton(
          onPressed: _strokes.isEmpty
              ? null
              : () async {
                  final bytes = await _export();
                  if (context.mounted) Navigator.pop(context, bytes);
                },
          style: FilledButton.styleFrom(backgroundColor: AppColors.forest),
          child: const Text('Valider la signature'),
        ),
      ],
    );
  }
}
