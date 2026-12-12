import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../fleet/data/fleet_images.dart';
import '../../../fleet/data/initial_fleet.dart';
import '../../../fleet/presentation/widgets/car_photo.dart';
import 'admin_error_box.dart';

/// Admin "Parc automobile": photos, model details and vehicles in one place.
class FleetManagerSection extends StatefulWidget {
  const FleetManagerSection({super.key});

  @override
  State<FleetManagerSection> createState() => _FleetManagerSectionState();
}

class _FleetManagerSectionState extends State<FleetManagerSection> {
  static const _maxBytes = 12 * 1024 * 1024;

  final _functions = FirebaseFunctions.instanceFor(region: 'europe-west1');

  bool _loading = true;
  Object? _error;
  List<Map<String, dynamic>> _models = [];
  List<Map<String, dynamic>> _vehicles = [];
  List<Map<String, dynamic>> _bookings = [];
  List<Map<String, dynamic>> _availabilityBlocks = [];
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  List<Map<String, dynamic>> _list(dynamic raw) => [
        for (final item in (raw as List? ?? const []))
          Map<String, dynamic>.from(item as Map),
      ];

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() { _loading = true; _error = null; });
    try {
      final results = await Future.wait([
        _functions.httpsCallable('listAdminModels').call(),
        _functions.httpsCallable('listAdminVehicles').call(),
        _functions.httpsCallable('listAdminBookings').call({'limit': 150}),
        _functions.httpsCallable('listAdminAvailabilityBlocks').call(),
      ]);
      if (!mounted) return;
      setState(() {
        _models = _list((results[0].data as Map)['models']);
        _vehicles = _list((results[1].data as Map)['vehicles']);
        _bookings = _list((results[2].data as Map)['bookings']);
        _availabilityBlocks = _list((results[3].data as Map)['blocks']);
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _loading = false; _error = e; });
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _run(String key, Future<void> Function() action, {String? ok}) async {
    setState(() => _busy.add(key));
    try {
      await action();
      await _load(silent: true);
      if (ok != null) _toast(ok);
    } catch (e) {
      _toast(explainAdminError(e));
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  String _modelName(String id) {
    for (final m in _models) {
      if (m['id'] == id && (m['name'] ?? '').toString().isNotEmpty) return m['name'].toString();
    }
    for (final m in initialCarModels) {
      if (m.id == id) return m.name;
    }
    return id;
  }

  // ---------------------------------------------------------------- photos

  Future<void> _addPhoto(String modelId) async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null) return;
    await _run('photo-$modelId', () async {
      final bytes = await file.readAsBytes();
      if (bytes.length > _maxBytes) {
        throw 'Photo trop lourde (${(bytes.length / 1048576).toStringAsFixed(1)} Mo). Maximum : 12 Mo.';
      }
      final name = file.name.toLowerCase();
      final ext = name.endsWith('.png') ? 'png' : name.endsWith('.webp') ? 'webp' : (name.endsWith('.jpg') || name.endsWith('.jpeg')) ? 'jpg' : '';
      if (ext.isEmpty) throw 'Format non pris en charge. Utilisez JPG, PNG ou WebP.';
      final mime = ext == 'jpg' ? 'image/jpeg' : 'image/$ext';
      final ref = FirebaseStorage.instance.ref('site-media/cars/$modelId/${DateTime.now().millisecondsSinceEpoch}.$ext');
      await ref.putData(bytes, SettableMetadata(contentType: mime));
      final url = await ref.getDownloadURL();
      await FirebaseFirestore.instance.collection('carModels').doc(modelId).set({
        'imageUrls': FieldValue.arrayUnion([url]),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }, ok: 'Photo ajoutée. Elle est maintenant visible sur le site.');
  }

  Future<void> _removePhoto(String modelId, String url) async {
    final confirmed = await _confirm('Supprimer cette photo ?', 'Elle disparaîtra du site.');
    if (!confirmed) return;
    await _run('photo-$modelId', () async {
      await FirebaseFirestore.instance.collection('carModels').doc(modelId).set({
        'imageUrls': FieldValue.arrayRemove([url]),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      try {
        await FirebaseStorage.instance.refFromURL(url).delete();
      } catch (_) {/* the file may already be gone; the site no longer uses it */}
    }, ok: 'Photo supprimée.');
  }

  Future<void> _makeFirst(String modelId, List<String> urls, String url) async {
    final next = [url, ...urls.where((u) => u != url)];
    await _run('photo-$modelId', () async {
      await FirebaseFirestore.instance.collection('carModels').doc(modelId).set({
        'imageUrls': next,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }, ok: 'Photo principale mise à jour.');
  }

  Future<void> _restoreOriginals(String modelId) async {
    final confirmed = await _confirm('Revenir aux photos d’origine ?', 'Vos photos ajoutées ne seront plus affichées sur le site.');
    if (!confirmed) return;
    await _run('photo-$modelId', () async {
      await FirebaseFirestore.instance.collection('carModels').doc(modelId).set({
        'imageUrls': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }, ok: 'Photos d’origine rétablies.');
  }

  Future<bool> _confirm(String title, String body) async {
    final res = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirmer')),
        ],
      ),
    );
    return res ?? false;
  }

  // ---------------------------------------------------------------- model details

  Future<void> _editModel(Map<String, dynamic> model) async {
    final id = model['id'].toString();
    final rate = TextEditingController(text: '${model['dailyRateMad'] ?? 200}');
    final fuel = TextEditingController(text: '${model['fuel'] ?? ''}');
    final gearbox = TextEditingController(text: '${model['transmission'] ?? ''}');
    final seats = TextEditingController(text: '${model['seats'] ?? 5}');
    final description = TextEditingController(text: '${model['description'] ?? ''}');
    var visible = model['isPublished'] != false;
    final formKey = GlobalKey<FormState>();

    final save = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(_modelName(id)),
          content: SizedBox(
            width: 440,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextFormField(
                    controller: rate,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Prix par jour (MAD)'),
                    validator: (v) {
                      final n = int.tryParse((v ?? '').trim());
                      return (n == null || n < 200 || n > 20000) ? 'Entre 200 et 20000 MAD' : null;
                    },
                  ),
                  const SizedBox(height: 10),
                  TextFormField(controller: fuel, decoration: const InputDecoration(labelText: 'Carburant (ex. Diesel)')),
                  const SizedBox(height: 10),
                  TextFormField(controller: gearbox, decoration: const InputDecoration(labelText: 'Boîte (ex. Manuelle)')),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: seats,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Places'),
                    validator: (v) {
                      final n = int.tryParse((v ?? '').trim());
                      return (n == null || n < 1 || n > 9) ? 'Entre 1 et 9' : null;
                    },
                  ),
                  const SizedBox(height: 10),
                  TextFormField(controller: description, maxLines: 3, decoration: const InputDecoration(labelText: 'Description')),
                  const SizedBox(height: 6),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Visible sur le site'),
                    value: visible,
                    onChanged: (v) => setLocal(() => visible = v),
                  ),
                ]),
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            FilledButton(
              onPressed: () { if (formKey.currentState!.validate()) Navigator.pop(ctx, true); },
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );
    if (save != true) return;
    await _run('model-$id', () async {
      await _functions.httpsCallable('updateModelDetails').call({
        'modelId': id,
        'dailyRateMad': int.parse(rate.text.trim()),
        'isPublished': visible,
        'fuel': fuel.text.trim(),
        'transmission': gearbox.text.trim(),
        'seats': int.parse(seats.text.trim()),
        'description': description.text.trim(),
      });
    }, ok: 'Fiche mise à jour.');
  }

  // ---------------------------------------------------------------- vehicles

  String _todayState(Map<String, dynamic> vehicle) {
    final status = vehicle['status']?.toString() ?? 'available';
    if (status == 'maintenance') return 'Maintenance';
    if (status == 'unavailable') return 'Indisponible';
    final now = DateTime.now();
    final today = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    for (final block in _availabilityBlocks) {
      if (block['status'] == 'cancelled' || block['vehicleId']?.toString() != vehicle['id']?.toString()) continue;
      final start = block['startDate']?.toString() ?? '';
      final end = block['endDate']?.toString() ?? '';
      if (start.isNotEmpty && end.isNotEmpty && start.compareTo(today) <= 0 && end.compareTo(today) > 0) return 'Indisponible';
    }
    var reserved = false;
    for (final b in _bookings) {
      if (b['vehicleId']?.toString() != vehicle['id']?.toString()) continue;
      final s = b['status']?.toString();
      if (s != 'confirmed' && s != 'active') continue;
      final start = b['startDate']?.toString() ?? '';
      final end = b['endDate']?.toString() ?? '';
      if (start.isEmpty || end.isEmpty) continue;
      if (start.compareTo(today) <= 0 && end.compareTo(today) >= 0) return 'En location';
      if (start.compareTo(today) > 0) reserved = true;
    }
    return reserved ? 'Réservé' : 'Libre';
  }

  Color _stateColor(String s) {
    switch (s) {
      case 'Libre': return const Color(0xFF2E7D5B);
      case 'En location': return const Color(0xFF9A6A1E);
      case 'Réservé': return const Color(0xFF3B6EA8);
      default: return const Color(0xFF9F3028);
    }
  }

  Future<void> _editVehicle([Map<String, dynamic>? vehicle]) async {
    final editing = vehicle != null;
    final plate = TextEditingController(text: '${vehicle?['registrationNumber'] ?? ''}');
    final km = TextEditingController(text: '${vehicle?['currentMileage'] ?? ''}');
    final modelIds = <String>{
      for (final m in initialCarModels) m.id,
      for (final m in _models) m['id'].toString(),
    }.toList();
    var modelId = vehicle?['modelId']?.toString() ?? modelIds.first;
    var status = ['available', 'maintenance', 'unavailable'].contains(vehicle?['status']) ? vehicle!['status'].toString() : 'available';
    final formKey = GlobalKey<FormState>();

    final save = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(editing ? 'Modifier le véhicule' : 'Ajouter un véhicule'),
          content: SizedBox(
            width: 420,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextFormField(
                    controller: plate,
                    enabled: !editing,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(labelText: 'Immatriculation (ex. 12345-A-13)'),
                    validator: (v) => (v ?? '').trim().length < 4 ? 'Immatriculation requise' : null,
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: modelId,
                    decoration: const InputDecoration(labelText: 'Modèle'),
                    items: [for (final id in modelIds) DropdownMenuItem(value: id, child: Text(_modelName(id)))],
                    onChanged: (v) => setLocal(() => modelId = v ?? modelId),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(controller: km, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Kilométrage')),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: status,
                    decoration: const InputDecoration(labelText: 'État'),
                    items: const [
                      DropdownMenuItem(value: 'available', child: Text('Disponible')),
                      DropdownMenuItem(value: 'maintenance', child: Text('Maintenance')),
                      DropdownMenuItem(value: 'unavailable', child: Text('Indisponible')),
                    ],
                    onChanged: (v) => setLocal(() => status = v ?? status),
                  ),
                ]),
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            FilledButton(
              onPressed: () { if (formKey.currentState!.validate()) Navigator.pop(ctx, true); },
              child: Text(editing ? 'Enregistrer' : 'Ajouter'),
            ),
          ],
        ),
      ),
    );
    if (save != true) return;
    await _run('vehicle-${plate.text}', () async {
      await _functions.httpsCallable('upsertVehicle').call({
        'registrationNumber': plate.text.trim(),
        'modelId': modelId,
        'status': status,
        'currentMileage': int.tryParse(km.text.trim()),
      });
    }, ok: editing ? 'Véhicule mis à jour.' : 'Véhicule ajouté.');
  }

  Future<void> _quickStatus(Map<String, dynamic> vehicle, String status) async {
    await _run('vehicle-${vehicle['id']}', () async {
      await _functions.httpsCallable('upsertVehicle').call({
        'registrationNumber': vehicle['registrationNumber'],
        'modelId': vehicle['modelId'],
        'status': status,
        'currentMileage': vehicle['currentMileage'],
      });
    }, ok: 'État du véhicule mis à jour.');
  }

  Future<void> _blockAvailability({Map<String, dynamic>? vehicle}) async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 3),
      helpText: vehicle == null ? 'Bloquer le parc disponible' : 'Bloquer ${vehicle['registrationNumber']}',
      saveText: 'Continuer',
    );
    if (range == null || !mounted) return;
    final reason = TextEditingController(text: 'Indisponibilité définie par l’agence');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Motif de l’indisponibilité'),
        content: TextField(controller: reason, maxLength: 240, decoration: const InputDecoration(labelText: 'Motif', hintText: 'Ex. Véhicule réservé hors plateforme')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Bloquer la période')),
        ],
      ),
    );
    if (confirmed != true) { reason.dispose(); return; }
    String fmt(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    await _run('availability-${vehicle?['id'] ?? 'all'}', () async {
      await _functions.httpsCallable('createAvailabilityBlock').call({
        if (vehicle != null) 'vehicleId': vehicle['id'],
        if (vehicle == null) 'allVehicles': true,
        'startDate': fmt(range.start),
        'endDate': fmt(range.end),
        'reason': reason.text.trim(),
      });
    }, ok: vehicle == null ? 'Période appliquée aux véhicules libres sur ces dates. Les véhicules déjà réservés ont été conservés.' : 'Période bloquée pour ce véhicule.');
    reason.dispose();
  }

  Future<void> _cancelAvailabilityBlock(Map<String, dynamic> block) async {
    final ok = await _confirm('Rendre ce véhicule disponible ?', '${block['registrationNumber']} sera de nouveau réservable sur cette période, sauf réservation ou maintenance.');
    if (!ok) return;
    await _run('availability-${block['id']}', () async {
      await _functions.httpsCallable('cancelAvailabilityBlock').call({'blockId': block['id']});
    }, ok: 'Indisponibilité annulée.');
  }
  Future<void> _deleteVehicle(Map<String, dynamic> vehicle) async {
    final ok = await _confirm('Supprimer ce véhicule ?', '${vehicle['registrationNumber']} sera retiré du parc. Impossible s’il a une réservation en cours.');
    if (!ok) return;
    await _run('vehicle-${vehicle['id']}', () async {
      await _functions.httpsCallable('deleteVehicle').call({'vehicleId': vehicle['id']});
    }, ok: 'Véhicule supprimé.');
  }

  /// How many of the agency's 9 official plates are not in the database yet.
  int _missingOfficial() {
    String norm(Object? v) => v.toString().replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
    final have = {for (final v in _vehicles) norm(v['registrationNumber'])};
    return initialVehicles.where((v) => !have.contains(norm(v.registrationNumber))).length;
  }

  /// Plates in the database that are not in the agency's official list of 9.
  List<String> _extraVehicles() {
    String norm(Object? v) => v.toString().replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
    final official = {for (final v in initialVehicles) norm(v.registrationNumber)};
    return [
      for (final v in _vehicles)
        if (!official.contains(norm(v['registrationNumber']))) '${v['registrationNumber']}',
    ];
  }

  Future<void> _editPrice(String id, Object? current) async {
    final c = TextEditingController(text: '${current ?? 200}');
    final key = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Prix · ${_modelName(id)}'),
        content: Form(
          key: key,
          child: TextFormField(
            controller: c,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Prix par jour (MAD)', suffixText: 'MAD'),
            validator: (v) {
              final n = int.tryParse((v ?? '').trim());
              return (n == null || n < 200 || n > 20000) ? 'Entre 200 et 20000 MAD' : null;
            },
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () { if (key.currentState!.validate()) Navigator.pop(ctx, true); }, child: const Text('Enregistrer')),
        ],
      ),
    );
    if (ok != true) return;
    await _run('model-$id', () async {
      await _functions.httpsCallable('updateModelDetails').call({'modelId': id, 'dailyRateMad': int.parse(c.text.trim())});
    }, ok: 'Prix mis à jour. Il est visible tout de suite sur le site.');
  }

  Future<void> _syncFleet() async {
    final ok = await _confirm(
      'Garder uniquement les 9 véhicules ?',
      'Les véhicules qui ne sont pas dans votre liste seront supprimés (sauf s’ils ont une réservation confirmée ou en cours). Les 9 voitures de votre tableau seront ajoutées si elles manquent.',
    );
    if (!ok) return;
    setState(() => _busy.add('init'));
    try {
      final res = await _functions.httpsCallable('syncOfficialFleet').call();
      final data = Map<String, dynamic>.from(res.data as Map);
      final removed = (data['removed'] as List? ?? const []).length;
      final kept = (data['kept'] as List? ?? const []);
      await _load(silent: true);
      _toast('Parc mis à jour : 9 véhicules, $removed supprimé(s).${kept.isEmpty ? '' : ' Gardés car réservés : ${kept.join(', ')}.'}');
    } catch (e) {
      _toast(explainAdminError(e));
    } finally {
      if (mounted) setState(() => _busy.remove('init'));
    }
  }

  Future<void> _initialize() async {
    await _run('init', () async {
      await _functions.httpsCallable('initializeAgencyData').call();
    }, ok: 'Les modèles et véhicules de l’agence ont été initialisés.');
  }

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(padding: EdgeInsets.all(50), child: Center(child: CircularProgressIndicator()));
    }
    if (_error != null) {
      return AdminErrorBox(error: _error, onRetry: _load, title: 'Parc automobile indisponible');
    }

    final modelIds = <String>[
      for (final m in initialCarModels) m.id,
      for (final m in _models) if (!initialCarModels.any((i) => i.id == m['id'])) m['id'].toString(),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Voitures et tarifs', style: TextStyle(color: AppColors.ink, fontSize: 25, fontWeight: FontWeight.w900, letterSpacing: -.6)),
        const SizedBox(height: 7),
        const Text('Tout ce qui concerne la location : prix par jour, photos et fiches de chaque modèle, véhicules, blocages de dates. Tout ce que vous changez ici apparaît sur le site.',
            style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.6)),
        const SizedBox(height: 18),
        if (_missingOfficial() > 0 || _extraVehicles().isNotEmpty || _models.isEmpty)
          _card(
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                'Votre parc officiel compte 9 voitures. '
                '${_missingOfficial() > 0 ? 'Il en manque ${_missingOfficial()}. ' : ''}'
                '${_extraVehicles().isNotEmpty ? '${_extraVehicles().length} véhicule(s) ne sont pas dans votre liste (${_extraVehicles().join(', ')}). ' : ''}'
                'Un clic supprime les anciens et ajoute les 9 avec leurs immatriculations.',
                style: const TextStyle(color: AppColors.muted, fontSize: 12, height: 1.6),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _busy.contains('init') ? null : _syncFleet,
                icon: const Icon(Icons.sync_rounded),
                label: const Text('Garder uniquement mes 9 véhicules'),
              ),
            ]),
          ),
        for (final id in modelIds) ...[
          _modelCard(id),
          const SizedBox(height: 14),
        ],
        _card(_vehiclesPanel()),
      ],
    );
  }

  Widget _card(Widget child) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)),
        child: child,
      );

  Widget _modelCard(String id) {
    final record = _models.cast<Map<String, dynamic>?>().firstWhere((m) => m!['id'] == id, orElse: () => null);
    final urls = [
      for (final u in (record?['imageUrls'] as List? ?? const []))
        if (u.toString().isNotEmpty) u.toString(),
    ];
    final variants = FleetImages.variantsFor(id);
    final busy = _busy.contains('photo-$id') || _busy.contains('model-$id');
    final hidden = record?['isPublished'] == false;
    final rate = record?['dailyRateMad'] ?? 200;
    final count = _vehicles.where((v) => v['modelId'] == id).length;

    return _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_modelName(id), style: const TextStyle(color: AppColors.ink, fontSize: 16, fontWeight: FontWeight.w900)),
            const SizedBox(height: 3),
            Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              InkWell(
                onTap: busy ? null : () => _editPrice(id, rate),
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                  decoration: BoxDecoration(color: AppColors.paleGreen, borderRadius: BorderRadius.circular(20)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text('$rate MAD / jour', style: const TextStyle(color: AppColors.green, fontSize: 12, fontWeight: FontWeight.w900)),
                    const SizedBox(width: 6),
                    const Icon(Icons.edit_outlined, size: 13, color: AppColors.green),
                  ]),
                ),
              ),
              Text('$count véhicule${count > 1 ? 's' : ''}${hidden ? ' · MASQUÉ DU SITE' : ''}',
                  style: TextStyle(color: hidden ? const Color(0xFF9F3028) : AppColors.muted, fontSize: 11, fontWeight: FontWeight.w700)),
            ]),
          ]),
        ),
        OutlinedButton.icon(
          onPressed: busy ? null : () => _editModel(record ?? {'id': id, 'dailyRateMad': 200}),
          icon: const Icon(Icons.edit_outlined, size: 16),
          label: const Text('Modifier la fiche'),
        ),
      ]),
      const SizedBox(height: 14),
      SizedBox(
        height: 120,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            if (urls.isNotEmpty)
              for (var i = 0; i < urls.length; i++)
                _thumb(
                  child: CarPhoto(imageUrl: urls[i], padding: const EdgeInsets.all(6)),
                  badge: i == 0 ? 'PRINCIPALE' : null,
                  menu: PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert, size: 18),
                    onSelected: (v) => v == 'first' ? _makeFirst(id, urls, urls[i]) : _removePhoto(id, urls[i]),
                    itemBuilder: (_) => [
                      if (i != 0) const PopupMenuItem(value: 'first', child: Text('Mettre en premier')),
                      const PopupMenuItem(value: 'delete', child: Text('Supprimer')),
                    ],
                  ),
                )
            else
              for (final v in variants)
                _thumb(child: CarPhoto(assetPath: v.asset, padding: const EdgeInsets.all(6)), badge: 'D’ORIGINE'),
            _addTile(busy, () => _addPhoto(id)),
          ],
        ),
      ),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(
          child: Text(
            urls.isEmpty
                ? 'Photos d’origine affichées sur le site. Ajoutez la vôtre pour la remplacer.'
                : 'Vos photos sont affichées sur le site. La première est la principale.',
            style: const TextStyle(color: AppColors.muted, fontSize: 11),
          ),
        ),
        if (urls.isNotEmpty)
          TextButton(onPressed: busy ? null : () => _restoreOriginals(id), child: const Text('Photos d’origine')),
      ]),
    ]));
  }

  Widget _thumb({required Widget child, String? badge, Widget? menu}) => Container(
        width: 170,
        margin: const EdgeInsets.only(right: 10),
        decoration: BoxDecoration(color: AppColors.stone, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.border)),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Stack(children: [
            Positioned.fill(child: child),
            if (badge != null)
              Positioned(
                left: 6,
                top: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(color: AppColors.forest, borderRadius: BorderRadius.circular(6)),
                  child: Text(badge, style: const TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.w900, letterSpacing: .8)),
                ),
              ),
            if (menu != null) Positioned(right: 0, top: 0, child: menu),
          ]),
        ),
      );

  Widget _addTile(bool busy, VoidCallback onTap) => InkWell(
        onTap: busy ? null : onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 150,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.gold, width: 1.2)),
          child: Center(
            child: busy
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                : const Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.add_photo_alternate_outlined, color: AppColors.gold),
                    SizedBox(height: 6),
                    Text('Ajouter une photo', style: TextStyle(color: AppColors.gold, fontSize: 11, fontWeight: FontWeight.w800)),
                  ]),
          ),
        ),
      );

  Widget _vehiclesPanel() {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('VÉHICULES DE L’AGENCE · ${_vehicles.length}', style: const TextStyle(color: AppColors.gold, fontSize: 10, letterSpacing: 1.3, fontWeight: FontWeight.w900)),
        const SizedBox(height: 9),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(onPressed: () => _blockAvailability(), icon: const Icon(Icons.event_busy_outlined, size: 17), label: const Text('Bloquer une période')),
          FilledButton.icon(onPressed: () => _editVehicle(), icon: const Icon(Icons.add, size: 18), label: const Text('Ajouter un véhicule')),
        ]),
      ]),
      const SizedBox(height: 10),
      if (_vehicles.isEmpty)
        const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('Aucun véhicule pour le moment.', style: TextStyle(color: AppColors.muted, fontSize: 12))),
      for (final v in _vehicles) _vehicleRow(v),
      if (_availabilityBlocks.where((b) => b['status'] != 'cancelled').isNotEmpty) ...[
        const Divider(height: 24),
        const Text('INDISPONIBILITÉS PLANIFIÉES', style: TextStyle(color: AppColors.gold, fontSize: 10, letterSpacing: 1.1, fontWeight: FontWeight.w900)),
        const SizedBox(height: 6),
        for (final block in _availabilityBlocks.where((b) => b['status'] != 'cancelled'))
          ListTile(
            contentPadding: EdgeInsets.zero, dense: true,
            leading: const Icon(Icons.event_busy_outlined, color: Color(0xFF9F3028)),
            title: Text('${block['registrationNumber'] ?? _modelName(block['modelId']?.toString() ?? '')} · ${block['startDate']} → ${block['endDate']}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
            subtitle: Text(block['reason']?.toString() ?? 'Indisponible', style: const TextStyle(fontSize: 10, color: AppColors.muted)),
            trailing: IconButton(tooltip: 'Annuler le blocage', onPressed: () => _cancelAvailabilityBlock(block), icon: const Icon(Icons.lock_open_outlined, color: AppColors.green)),
          ),
      ],
    ]);
  }

  Widget _vehicleRow(Map<String, dynamic> v) {
    final state = _todayState(v);
    final status = ['available', 'maintenance', 'unavailable'].contains(v['status']) ? v['status'].toString() : 'available';
    final busy = _busy.contains('vehicle-${v['id']}');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(children: [
        Container(
          width: 56,
          height: 40,
          decoration: BoxDecoration(color: AppColors.stone, borderRadius: BorderRadius.circular(9)),
          child: CarPhoto(assetPath: FleetImages.forModel(v['modelId'].toString()), padding: const EdgeInsets.all(3), iconSize: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_modelName(v['modelId'].toString()), style: const TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w900)),
            Text('${v['registrationNumber']} · ${v['currentMileage'] ?? '—'} km', style: const TextStyle(color: AppColors.muted, fontSize: 10)),
          ]),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(color: _stateColor(state).withValues(alpha: .12), borderRadius: BorderRadius.circular(20)),
          child: Text(state, style: TextStyle(color: _stateColor(state), fontSize: 10, fontWeight: FontWeight.w900)),
        ),
        const SizedBox(width: 8),
        PopupMenuButton<String>(
          enabled: !busy,
          icon: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.more_vert),
          onSelected: (a) {
            if (a == 'edit') { _editVehicle(v); }
            else if (a == 'delete') { _deleteVehicle(v); }
            else if (a == 'block-period') { _blockAvailability(vehicle: v); }
            else { _quickStatus(v, a); }
          },
          itemBuilder: (_) => [
            if (status != 'available') const PopupMenuItem(value: 'available', child: Text('Marquer disponible')),
            if (status != 'maintenance') const PopupMenuItem(value: 'maintenance', child: Text('Mettre en maintenance')),
            if (status != 'unavailable') const PopupMenuItem(value: 'unavailable', child: Text('Marquer indisponible')),
            const PopupMenuItem(value: 'block-period', child: Text('Bloquer une période')),
            const PopupMenuItem(value: 'edit', child: Text('Modifier')),
            const PopupMenuItem(value: 'delete', child: Text('Supprimer')),
          ],
        ),
      ]),
    );
  }
}
