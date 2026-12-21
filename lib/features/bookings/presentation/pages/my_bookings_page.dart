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

  @override
  void dispose() { _code.dispose(); _phone.dispose(); super.dispose(); }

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
    TextField(controller: _code, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: 'Code de suivi', hintText: 'Ex. AND-32-CARACTÈRES-HEX', prefixIcon: Icon(Icons.confirmation_number_outlined))),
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
    ],
    if (_attempted) ...[
      const SizedBox(height: 15),
      Container(padding: const EdgeInsets.all(13), decoration: BoxDecoration(color: const Color(0xFFFFF5E6), borderRadius: BorderRadius.circular(12)), child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(Icons.info_outline, color: Color(0xFF9A6B22), size: 18), SizedBox(width: 9), Expanded(child: Text('La recherche en direct et le téléchargement du contrat seront activés dès que les dossiers de réservation seront connectés à Firebase.', style: TextStyle(color: Color(0xFF795B2B), fontSize: 11, height: 1.5)))])),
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
