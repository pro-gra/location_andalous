import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import '../../../../app/theme/app_theme.dart';

class MyBookingsPage extends StatefulWidget {
  const MyBookingsPage({super.key});
  @override
  State<MyBookingsPage> createState() => _MyBookingsPageState();
}

class _MyBookingsPageState extends State<MyBookingsPage> {
  final _code = TextEditingController();
  final _phone = TextEditingController();
  bool _attempted = false;
  bool _loading = false;
  Map<String, dynamic>? _bookingResult;
  String? _lookupError;
  int _rating = 5;
  final _reviewComment = TextEditingController();
  bool _reviewSending = false;
  bool _signatureSending = false;
  bool _extensionSending = false;
  final GlobalKey<_SignaturePadState> _signaturePadKey = GlobalKey<_SignaturePadState>();

  @override
  void dispose() { _code.dispose(); _phone.dispose(); _reviewComment.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.canvas,
    appBar: AppBar(title: const Text('AUTO LOCATION ANDALOUSS', style: TextStyle(fontSize: 14, letterSpacing: 1, fontWeight: FontWeight.w900)), actions: [TextButton.icon(onPressed: () => Navigator.maybePop(context), icon: const Icon(Icons.home_outlined), label: const Text('Accueil')), const SizedBox(width: 14)]),
    body: SingleChildScrollView(padding: const EdgeInsets.all(22), child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 920), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 24),
      const Text('ESPACE CLIENT', style: TextStyle(color: AppColors.gold, fontSize: 10, letterSpacing: 1.7, fontWeight: FontWeight.w900)),
      const SizedBox(height: 12),
      const Text('Suivez votre réservation.', style: TextStyle(color: AppColors.ink, fontSize: 34, height: 1.1, fontWeight: FontWeight.w900, letterSpacing: -1)),
      const SizedBox(height: 12),
      const SizedBox(width: 620, child: Text('Retrouvez le statut de votre demande à tout moment avec votre code de suivi et le numéro de téléphone utilisé lors de la demande.', style: TextStyle(color: AppColors.muted, fontSize: 14, height: 1.7))),
      const SizedBox(height: 28),
      LayoutBuilder(builder: (context, c) {
        final narrow = c.maxWidth < 700;
        final form = _lookupForm();
        final aside = _helpCard();
        return Flex(direction: narrow ? Axis.vertical : Axis.horizontal, crossAxisAlignment: CrossAxisAlignment.start, children: [if (narrow) form else Expanded(flex: 3, child: form), SizedBox(width: narrow ? 0 : 18, height: narrow ? 16 : 0), if (narrow) aside else Expanded(flex: 2, child: aside)]);
      }),
      const SizedBox(height: 30),
      const Row(children: [Icon(Icons.lock_outline, color: AppColors.green, size: 17), SizedBox(width: 8), Expanded(child: Text('Vos informations sont utilisées uniquement pour retrouver votre dossier de location.', style: TextStyle(color: AppColors.muted, fontSize: 11)))]),
    ])))),
  );

  Widget _lookupForm() => Container(padding: const EdgeInsets.all(24), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: AppColors.border)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const Text('RECHERCHER UN DOSSIER', style: TextStyle(color: AppColors.gold, fontSize: 10, letterSpacing: 1.4, fontWeight: FontWeight.w900)),
    const SizedBox(height: 18),
    TextField(controller: _code, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: 'Code de suivi', hintText: 'Ex. AND-XXXXXXXX', prefixIcon: Icon(Icons.confirmation_number_outlined))),
    const SizedBox(height: 14),
    TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Téléphone utilisé lors de la demande', hintText: '+212 6XX XXX XXX', prefixIcon: Icon(Icons.phone_outlined))),
    const SizedBox(height: 18),
    SizedBox(width: double.infinity, child: FilledButton.icon(
      onPressed: _loading ? null : _lookupBooking,
      icon: _loading
          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
          : const Icon(Icons.search_rounded),
      label: Text(_loading ? 'Recherche…' : 'Retrouver ma réservation'),
    )),
    if (_lookupError != null) ...[
      const SizedBox(height: 14),
      Text(_lookupError!, style: const TextStyle(color: Color(0xFFB3261E), fontSize: 12)),
    ],
    if (_bookingResult != null) ...[
      const SizedBox(height: 18),
      _bookingStatusCard(_bookingResult!),
      if (_bookingResult!['canExtend'] == true) _extensionPanel(),
      if (['confirmed', 'active'].contains(_bookingResult!['status']) && _bookingResult!['customerSignatureAt'] != true) _signaturePanel(),
      if (_bookingResult!['customerSignatureAt'] == true) const Padding(padding: EdgeInsets.only(top: 10), child: Text('✓ Contrat signé numériquement.', style: TextStyle(color: Color(0xFF276749), fontWeight: FontWeight.w800))),
      if (_bookingResult!['status'] == 'completed') _reviewPanel(),
    ],
    if (_attempted && _bookingResult == null && _lookupError == null) ...[
      const SizedBox(height: 15),
      Container(padding: const EdgeInsets.all(13), decoration: BoxDecoration(color: const Color(0xFFFFF5E6), borderRadius: BorderRadius.circular(12)), child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(Icons.info_outline, color: Color(0xFF9A6B22), size: 18), SizedBox(width: 9), Expanded(child: Text('Les options de gestion apparaissent après confirmation de votre réservation par l’agence.', style: TextStyle(color: Color(0xFF795B2B), fontSize: 11, height: 1.5)))])),
    ],
  ]));

  Future<void> _lookupBooking() async {
    setState(() { _attempted = true; _lookupError = null; _bookingResult = null; });
    if (_code.text.trim().isEmpty || _phone.text.trim().isEmpty) {
      setState(() => _lookupError = 'Renseignez votre code de suivi et votre téléphone.');
      return;
    }
    if (Firebase.apps.isEmpty) {
      setState(() => _lookupError = 'Le suivi en ligne sera activé après la configuration Firebase de l’agence.');
      return;
    }
    setState(() => _loading = true);
    try {
      final result = await FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('lookupBooking')
          .call({
            'trackingCode': _code.text.trim(),
            'phone': _phone.text.trim(),
          });
      if (!mounted) return;
      setState(() => _bookingResult = Map<String, dynamic>.from(result.data as Map));
    } on FirebaseFunctionsException catch (e) {
      if (!mounted) return;
      setState(() => _lookupError = e.message ?? 'Aucune réservation trouvée.');
    } catch (_) {
      if (!mounted) return;
      setState(() => _lookupError = 'Impossible de retrouver le dossier. Vérifiez votre connexion.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _signaturePanel() => Container(
    margin: const EdgeInsets.only(top: 14),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('SIGNATURE NUMÉRIQUE DU CONTRAT', style: TextStyle(color: AppColors.gold, fontSize: 10, letterSpacing: 1.2, fontWeight: FontWeight.w900)),
      const SizedBox(height: 7),
      const Text('Après confirmation de votre réservation, signez dans la zone ci-dessous pour enregistrer votre accord.', style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.5)),
      const SizedBox(height: 12),
      _SignaturePad(key: _signaturePadKey),
      Align(alignment: Alignment.centerRight, child: Wrap(spacing: 8, children: [
        TextButton(onPressed: () => _signaturePadKey.currentState?.clear(), child: const Text('Effacer')),
        FilledButton.icon(
          onPressed: _signatureSending ? null : _saveSignature,
          icon: _signatureSending ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.draw_outlined),
          label: const Text('Signer le contrat'),
        ),
      ])),
      const Text('Votre signature est associée à votre code de réservation et à votre numéro de téléphone.', style: TextStyle(color: AppColors.muted, fontSize: 10)),
    ]),
  );

  Future<void> _saveSignature() async {
    final bytes = await _signaturePadKey.currentState?.exportPng();
    if (!mounted) return;
    if (bytes == null || bytes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Veuillez dessiner votre signature avant de continuer.')));
      return;
    }
    setState(() => _signatureSending = true);
    try {
      await FirebaseFunctions.instanceFor(region: 'europe-west1').httpsCallable('saveBookingSignature').call({
        'trackingCode': _code.text.trim(),
        'phone': _phone.text.trim(),
        'signatureBase64': 'data:image/png;base64,${base64Encode(bytes)}',
      });
      if (!mounted) return;
      setState(() => _bookingResult = {...?_bookingResult, 'customerSignatureAt': true});
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Votre signature a été enregistrée.')));
    } on FirebaseFunctionsException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? 'Signature impossible.')));
    } finally {
      if (mounted) setState(() => _signatureSending = false);
    }
  }

  Widget _reviewPanel() {
    final reviewStatus = _bookingResult?['reviewStatus'];
    if (reviewStatus != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Text(reviewStatus == 'published' ? 'Merci ! Votre avis est publié.' : reviewStatus == 'rejected' ? 'Votre avis n’a pas été retenu.' : 'Merci ! Votre avis est en attente de validation.',
          style: const TextStyle(color: AppColors.green, fontWeight: FontWeight.w800)),
      );
    }
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('NOTEZ VOTRE EXPÉRIENCE', style: TextStyle(color: AppColors.gold, fontSize: 10, letterSpacing: 1.2, fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        Row(children: [for (var i = 1; i <= 5; i++) IconButton(
          visualDensity: VisualDensity.compact,
          onPressed: () => setState(() => _rating = i),
          icon: Icon(i <= _rating ? Icons.star_rounded : Icons.star_outline_rounded, color: const Color(0xFFB58A4A), size: 30),
        )]),
        TextField(controller: _reviewComment, maxLines: 3, decoration: const InputDecoration(labelText: 'Votre commentaire (facultatif)')),
        const SizedBox(height: 10),
        Align(alignment: Alignment.centerRight, child: FilledButton(
          onPressed: _reviewSending ? null : _sendReview,
          child: Text(_reviewSending ? 'Envoi…' : 'Envoyer mon avis'),
        )),
        const Text('Seuls les clients ayant terminé une location peuvent publier un avis. Il sera visible après validation par l’agence.', style: TextStyle(color: AppColors.muted, fontSize: 10, height: 1.4)),
      ]),
    );
  }

  Future<void> _sendReview() async {
    setState(() => _reviewSending = true);
    try {
      await FirebaseFunctions.instanceFor(region: 'europe-west1').httpsCallable('submitCustomerReview').call({
        'trackingCode': _code.text.trim(),
        'phone': _phone.text.trim(),
        'rating': _rating,
        'comment': _reviewComment.text.trim(),
      });
      if (!mounted) return;
      setState(() => _bookingResult = {...?_bookingResult, 'reviewStatus': 'pending'});
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Merci ! Votre avis attend la validation de l’agence.')));
    } on FirebaseFunctionsException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? 'Envoi impossible.')));
    } finally {
      if (mounted) setState(() => _reviewSending = false);
    }
  }

  Widget _bookingStatusCard(Map<String, dynamic> booking) {
    final status = booking['status']?.toString() ?? 'pending_review';
    final statusLabel = switch (status) {
      'pending_review' => 'En attente de validation',
      'confirmed' => 'Confirmée',
      'active' => 'Location en cours',
      'completed' => 'Terminée',
      'rejected' => 'Refusée',
      'cancelled' => 'Annulée',
      _ => status,
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.paleGreen,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(booking['modelName']?.toString() ?? 'Réservation', style: const TextStyle(color: AppColors.forestDeep, fontSize: 16, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          Text(statusLabel, style: const TextStyle(color: AppColors.green, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text('Du ${booking['startDate']} au ${booking['endDate']}', style: const TextStyle(color: AppColors.ink, fontSize: 12)),
          const SizedBox(height: 4),
          Text('Lieu : ${booking['deliveryLocation']}', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
          const SizedBox(height: 4),
          Text('Estimation : ${booking['estimatedTotalMad']} MAD', style: const TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }

  Widget _extensionPanel() => Container(
    margin: const EdgeInsets.only(top: 14), padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('PROLONGER MA LOCATION', style: TextStyle(color: AppColors.gold, fontSize: 10, letterSpacing: 1.2, fontWeight: FontWeight.w900)),
      const SizedBox(height: 7),
      const Text('Choisissez une nouvelle date de retour. La prolongation est confirmée uniquement si le même véhicule est libre sur toute la période supplémentaire.', style: TextStyle(color: AppColors.muted, fontSize: 11, height: 1.5)),
      const SizedBox(height: 12),
      SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: _extensionSending ? null : _requestExtension, icon: _extensionSending ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.event_repeat_outlined), label: Text(_extensionSending ? 'Vérification…' : 'Demander une prolongation'))),
    ]),
  );

  Future<void> _requestExtension() async {
    final currentEnd = DateTime.tryParse(_bookingResult?['endDate']?.toString() ?? '');
    if (currentEnd == null) return;
    final firstAvailable = DateTime(currentEnd.year, currentEnd.month, currentEnd.day).add(const Duration(days: 1));
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final first = firstAvailable.isBefore(today) ? today : firstAvailable;
    final picked = await showDatePicker(context: context, initialDate: first, firstDate: first, lastDate: first.add(const Duration(days: 89)), helpText: 'Nouvelle date de retour');
    if (picked == null || !mounted) return;
    final date = '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
    setState(() => _extensionSending = true);
    try {
      final result = await FirebaseFunctions.instanceFor(region: 'europe-west1').httpsCallable('requestBookingExtension').call({
        'trackingCode': _code.text.trim(), 'phone': _phone.text.trim(), 'newEndDate': date,
      });
      final data = Map<String, dynamic>.from(result.data as Map);
      if (!mounted) return;
      setState(() => _bookingResult = {...?_bookingResult, 'endDate': data['endDate'], 'rentalDays': data['rentalDays'], 'estimatedTotalMad': data['estimatedTotalMad']});
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Votre location a été prolongée. Le même véhicule reste attribué.')));
    } on FirebaseFunctionsException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? 'Prolongation impossible.')));
    } finally { if (mounted) setState(() => _extensionSending = false); }
  }

  Widget _helpCard() => Container(padding: const EdgeInsets.all(22), decoration: BoxDecoration(color: AppColors.green, borderRadius: BorderRadius.circular(20)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: const [
    Icon(Icons.support_agent_outlined, color: Color(0xFFE0C58F), size: 28),
    SizedBox(height: 14),
    Text('Besoin d’aide ?', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
    SizedBox(height: 9),
    Text('Vous avez envoyé une demande mais vous n’avez pas reçu votre code de suivi ? Contactez directement l’agence.', style: TextStyle(color: Color(0xFFD7E1DC), fontSize: 12, height: 1.6)),
    SizedBox(height: 18),
    Divider(color: Color(0x44FFFFFF)),
    SizedBox(height: 8),
    Row(children: [Icon(Icons.assignment_turned_in_outlined, color: Color(0xFFE0C58F), size: 18), SizedBox(width: 9), Expanded(child: Text('Le contrat PDF sera disponible après validation.', style: TextStyle(color: Colors.white, fontSize: 11, height: 1.5)))]),
  ]));
}

class _SignaturePad extends StatefulWidget {
  const _SignaturePad({super.key});
  @override
  State<_SignaturePad> createState() => _SignaturePadState();
}

class _SignaturePadState extends State<_SignaturePad> {
  final GlobalKey _boundaryKey = GlobalKey();
  final List<Offset?> _points = [];

  void clear() => setState(_points.clear);

  Future<Uint8List?> exportPng() async {
    if (_points.whereType<Offset>().length < 2) return null;
    final object = _boundaryKey.currentContext?.findRenderObject();
    if (object is! RenderRepaintBoundary) return null;
    final image = await object.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data?.buffer.asUint8List();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    key: _boundaryKey,
    child: Container(
      height: 150,
      width: double.infinity,
      decoration: BoxDecoration(color: const Color(0xFFFCFCFA), border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(10)),
      child: GestureDetector(
        onPanStart: (d) => setState(() => _points.add(d.localPosition)),
        onPanUpdate: (d) => setState(() => _points.add(d.localPosition)),
        onPanEnd: (_) => setState(() => _points.add(null)),
        child: CustomPaint(painter: _SignaturePainter(_points), child: const SizedBox.expand()),
      ),
    ),
  );
}

class _SignaturePainter extends CustomPainter {
  const _SignaturePainter(this.points);
  final List<Offset?> points;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xFF173C35)..strokeWidth = 2.4..strokeCap = StrokeCap.round..style = PaintingStyle.stroke;
    final path = Path();
    var drawing = false;
    for (final point in points) {
      if (point == null) { drawing = false; continue; }
      if (!drawing) { path.moveTo(point.dx, point.dy); drawing = true; } else { path.lineTo(point.dx, point.dy); }
    }
    canvas.drawPath(path, paint);
    if (points.isEmpty) {
      const style = TextStyle(color: Color(0xFFB0B8B2), fontSize: 12);
      final painter = TextPainter(text: const TextSpan(text: 'Signez ici avec votre doigt ou votre souris', style: style), textDirection: TextDirection.ltr)..layout(maxWidth: size.width - 20);
      painter.paint(canvas, Offset(10, size.height / 2 - painter.height / 2));
    }
  }
  @override
  bool shouldRepaint(covariant _SignaturePainter oldDelegate) => true;
}
