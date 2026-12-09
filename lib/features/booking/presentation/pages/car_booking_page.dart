import 'package:flutter/material.dart';
import 'package:table_calendar/table_calendar.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../fleet/data/initial_fleet.dart';

class CarBookingPage extends StatefulWidget {
  const CarBookingPage({super.key, required this.modelId});
  final String modelId;
  @override
  State<CarBookingPage> createState() => _CarBookingPageState();
}

class _CarBookingPageState extends State<CarBookingPage> {
  DateTime _focused = DateTime.now();
  DateTime? _start, _end;
  final _name = TextEditingController(), _phone = TextEditingController(), _notes = TextEditingController();
  String _delivery = 'Mohammedia';
  String get _image => switch (widget.modelId) {
    'dacia-logan' => 'https://gjekcnwkyczhneilxnid.supabase.co/storage/v1/object/public/car-images/562a4b53-8643-48cc-a4e2-f60900ba3902/1758907680579-80w6d32y9l.png',
    'dacia-sandero' => 'https://bibacars.com/storage/vehicles/PPgwueU0LXA8l0YRhebkZx7SuDrjzipbVteBPwuV.jpg',
    'peugeot-208' => 'https://cdn.cars2buy.co.uk/assets/images/vehicles/Pix/Peugeot/208/2/5Hatchback%20Allure_25/peugeot_25208allurehb2fbfr_lowaggressive.png?width=1200',
    'renault-clio-5' => 'https://www.bagajhacmi.com/images/auto/6_6_31e94_0.JPG',
    'mg-zs' => 'https://www.headlightmag.com/hlmwp/wp-content/uploads/2022/10/MG-ZS-MY2022-Silver.jpg',
    _ => '',
  };
  String _date(DateTime? d) => d == null ? 'À sélectionner' : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  @override
  void dispose() { _name.dispose(); _phone.dispose(); _notes.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final matches = initialCarModels.where((m) => m.id == widget.modelId);
    final model = matches.isEmpty ? null : matches.first;
    if (model == null) return Scaffold(appBar: AppBar(title: const Text('AUTO LOCATION ANDALOUSS')), body: const Center(child: Text('Modèle introuvable.')));
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(title: const Text('AUTO LOCATION ANDALOUSS', style: TextStyle(fontSize: 14, letterSpacing: 1, fontWeight: FontWeight.w800)), actions: [TextButton.icon(onPressed: () => Navigator.maybePop(context), icon: const Icon(Icons.arrow_back), label: const Text('Retour')), const SizedBox(width: 12)]),
      body: SingleChildScrollView(padding: const EdgeInsets.all(22), child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1160), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 12),
        Text('NOTRE FLOTTE  /  ${model.name.toUpperCase()}', style: const TextStyle(color: AppColors.muted, fontSize: 11, letterSpacing: 1.5, fontWeight: FontWeight.w800)),
        const SizedBox(height: 18),
        LayoutBuilder(builder: (context, c) {
          final narrow = c.maxWidth < 820;
          final photo = _photo(model.name);
          final summary = _summary(model.name);
          return Flex(direction: narrow ? Axis.vertical : Axis.horizontal, crossAxisAlignment: CrossAxisAlignment.start, children: [if (narrow) photo else Expanded(child: photo), SizedBox(width: narrow ? 0 : 34, height: narrow ? 22 : 0), if (narrow) summary else Expanded(child: summary)]);
        }),
        const SizedBox(height: 28),
        LayoutBuilder(builder: (context, c) {
          final narrow = c.maxWidth < 820;
          final specs = _specs();
          final form = _request(model.name);
          return Flex(direction: narrow ? Axis.vertical : Axis.horizontal, crossAxisAlignment: CrossAxisAlignment.start, children: [if (narrow) specs else Expanded(child: specs), SizedBox(width: narrow ? 0 : 22, height: narrow ? 20 : 0), if (narrow) form else Expanded(child: form)]);
        }),
        const SizedBox(height: 20), _notice(),
      ])))),
    );
  }

  Widget _photo(String name) => Container(height: 390, width: double.infinity, clipBehavior: Clip.antiAlias, decoration: BoxDecoration(color: const Color(0xFFECEFEA), borderRadius: BorderRadius.circular(24)), child: Stack(fit: StackFit.expand, children: [
    Padding(padding: const EdgeInsets.all(25), child: Image.network(_image, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Icon(Icons.directions_car, size: 120, color: AppColors.green))),
    Positioned(left: 18, top: 18, child: _tag('AUTO LOCATION ANDALOUSS')),
    Positioned(right: 18, bottom: 16, child: Text(name, style: const TextStyle(color: AppColors.ink, fontWeight: FontWeight.w800))),
  ]));
  Widget _summary(String name) => Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const Text('VOTRE PROCHAINE ROUTE COMMENCE ICI', style: TextStyle(color: AppColors.gold, fontSize: 10, letterSpacing: 1.5, fontWeight: FontWeight.w900)),
    const SizedBox(height: 14), Text(name, style: const TextStyle(color: AppColors.ink, fontSize: 38, height: 1.08, fontWeight: FontWeight.w900, letterSpacing: -1)),
    const SizedBox(height: 15), const Text('Consultez les informations du modèle et envoyez une demande de location. Notre équipe confirme la disponibilité, le tarif final et les modalités avant toute réservation.', style: TextStyle(color: AppColors.muted, fontSize: 15, height: 1.75)),
    const SizedBox(height: 24), const Wrap(spacing: 8, runSpacing: 8, children: [_Pill(Icons.event_available_outlined, 'Dates flexibles'), _Pill(Icons.support_agent_outlined, 'Assistance agence'), _Pill(Icons.location_on_outlined, 'Livraison locale')]),
  ]));
  Widget _specs() => _panel('INFORMATIONS DU MODÈLE', [
    const Text('Les caractéristiques exactes et les équipements du véhicule attribué sont confirmés par notre équipe avant validation.', style: TextStyle(color: AppColors.muted, fontSize: 13, height: 1.6)),
    const Divider(height: 28),
    _spec(Icons.payments_outlined, 'Tarif', 'Sur confirmation'),
    _spec(Icons.settings_outlined, 'Transmission', 'À confirmer selon véhicule'),
    _spec(Icons.local_gas_station_outlined, 'Carburant', 'À confirmer selon véhicule'),
    _spec(Icons.event_seat_outlined, 'Places / bagages', 'Détails communiqués par l’agence'),
    _spec(Icons.shield_outlined, 'Conditions', 'Communiquées avant confirmation'),
  ]);
  Widget _spec(IconData icon, String title, String value) => Padding(padding: const EdgeInsets.symmetric(vertical: 11), child: Row(children: [Icon(icon, color: AppColors.green, size: 18), const SizedBox(width: 10), Expanded(child: Text(title, style: const TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w700))), Flexible(child: Text(value, textAlign: TextAlign.end, style: const TextStyle(color: AppColors.muted, fontSize: 11)))]));
  Widget _request(String model) => _panel('DEMANDE DE LOCATION', [
    const Text('Choisissez vos dates', style: TextStyle(color: AppColors.ink, fontSize: 22, fontWeight: FontWeight.w900)),
    const SizedBox(height: 14),
    Row(children: [Expanded(child: _dateBox('DÉPART', _date(_start))), const SizedBox(width: 10), Expanded(child: _dateBox('RETOUR', _date(_end)))]),
    const SizedBox(height: 8),
    TableCalendar(firstDay: DateTime.now(), lastDay: DateTime.now().add(const Duration(days: 730)), focusedDay: _focused, rangeSelectionMode: RangeSelectionMode.toggledOn, rangeStartDay: _start, rangeEndDay: _end, startingDayOfWeek: StartingDayOfWeek.monday, availableCalendarFormats: const {CalendarFormat.month: 'Mois'}, headerStyle: const HeaderStyle(titleCentered: true, formatButtonVisible: false, titleTextStyle: TextStyle(color: AppColors.ink, fontWeight: FontWeight.w800, fontSize: 13)), calendarStyle: const CalendarStyle(todayDecoration: BoxDecoration(color: AppColors.paleGreen, shape: BoxShape.circle), selectedDecoration: BoxDecoration(color: AppColors.green, shape: BoxShape.circle), rangeStartDecoration: BoxDecoration(color: AppColors.green, shape: BoxShape.circle), rangeEndDecoration: BoxDecoration(color: AppColors.green, shape: BoxShape.circle), withinRangeDecoration: BoxDecoration(color: AppColors.paleGreen, shape: BoxShape.circle)), onRangeSelected: (a, b, f) => setState(() { _start = a; _end = b; _focused = f; }), onPageChanged: (d) => _focused = d),
    const SizedBox(height: 12), const Text('LIEU DE LIVRAISON', style: TextStyle(color: AppColors.muted, fontSize: 10, letterSpacing: 1, fontWeight: FontWeight.w800)),
    const SizedBox(height: 7), DropdownButtonFormField<String>(value: _delivery, items: const [DropdownMenuItem(value: 'Mohammedia', child: Text('Mohammedia')), DropdownMenuItem(value: 'Aïn Harrouda', child: Text('Aïn Harrouda')), DropdownMenuItem(value: 'Zenata', child: Text('Zenata')), DropdownMenuItem(value: 'Mansouria', child: Text('Mansouria')), DropdownMenuItem(value: 'Aéroport Mohammed V', child: Text('Aéroport Mohammed V — payant')), DropdownMenuItem(value: 'Autre', child: Text('Autre lieu — sur demande'))], onChanged: (v) => setState(() => _delivery = v ?? _delivery)),
    const SizedBox(height: 14), TextField(controller: _name, decoration: const InputDecoration(labelText: 'Nom complet', prefixIcon: Icon(Icons.person_outline))),
    const SizedBox(height: 10), TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Téléphone / WhatsApp', prefixIcon: Icon(Icons.phone_outlined))),
    const SizedBox(height: 10), TextField(controller: _notes, maxLines: 2, decoration: const InputDecoration(labelText: 'Message (facultatif)', prefixIcon: Icon(Icons.notes))),
    const SizedBox(height: 16), SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: () {
      if (_start == null || _end == null || !_end!.isAfter(_start!)) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Choisissez des dates de location valides.'))); return; }
      if (_name.text.trim().isEmpty || _phone.text.trim().isEmpty) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Renseignez votre nom et votre téléphone.'))); return; }
      showDialog<void>(context: context, builder: (ctx) => AlertDialog(title: const Text('Demande renseignée'), content: Text('Votre demande pour ' + model + ' du ' + _date(_start) + ' au ' + _date(_end) + ' est prête. Elle ne sera transmise qu’après activation du service de réservation.'), actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fermer'))]));
    }, icon: const Icon(Icons.send_rounded), label: const Text('Préparer ma demande'))),
    const SizedBox(height: 8), const Text('Aucun compte client n’est nécessaire. La demande reste en attente jusqu’à validation par l’agence.', style: TextStyle(color: AppColors.muted, fontSize: 11, height: 1.5)),
  ]);
  Widget _panel(String title, List<Widget> children) => Container(width: double.infinity, padding: const EdgeInsets.all(22), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: AppColors.border)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(color: AppColors.gold, fontSize: 10, letterSpacing: 1.3, fontWeight: FontWeight.w900)), const SizedBox(height: 14), ...children]));
  Widget _dateBox(String label, String value) => Container(padding: const EdgeInsets.all(11), decoration: BoxDecoration(color: AppColors.canvas, borderRadius: BorderRadius.circular(11), border: Border.all(color: AppColors.border)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 9, fontWeight: FontWeight.w900)), const SizedBox(height: 5), Text(value, style: const TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w800))]));
  Widget _notice() => Container(width: double.infinity, padding: const EdgeInsets.all(18), decoration: BoxDecoration(color: AppColors.paleGreen, borderRadius: BorderRadius.circular(16)), child: const Row(children: [Icon(Icons.info_outline, color: AppColors.green), SizedBox(width: 12), Expanded(child: Text('La disponibilité, le tarif et le véhicule exact sont confirmés par l’agence avant toute réservation ferme.', style: TextStyle(color: AppColors.ink, fontSize: 12, height: 1.6)))]));
  Widget _tag(String value) => Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(30)), child: Text(value, style: const TextStyle(color: AppColors.green, fontSize: 9, letterSpacing: 1, fontWeight: FontWeight.w900)));
}

class _Pill extends StatelessWidget {
  const _Pill(this.icon, this.label);
  final IconData icon; final String label;
  @override
  Widget build(BuildContext context) => Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9), decoration: BoxDecoration(color: AppColors.paleGreen, borderRadius: BorderRadius.circular(30)), child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(icon, color: AppColors.green, size: 15), const SizedBox(width: 7), Text(label, style: const TextStyle(color: AppColors.green, fontSize: 11, fontWeight: FontWeight.w700))]));
}
