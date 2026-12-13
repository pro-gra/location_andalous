import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../pricing/discounts.dart';
import 'admin_error_box.dart';

/// "Réglages": long-rental discounts (public, shown on the site and applied by
/// the server to every new request) and WhatsApp alerts for the owner.
class SettingsSection extends StatefulWidget {
  const SettingsSection({super.key});

  @override
  State<SettingsSection> createState() => _SettingsSectionState();
}

class _TierRow {
  _TierRow({String days = '', String percent = ''})
      : days = TextEditingController(text: days),
        percent = TextEditingController(text: percent);
  final TextEditingController days;
  final TextEditingController percent;
  void dispose() {
    days.dispose();
    percent.dispose();
  }
}

class _SettingsSectionState extends State<SettingsSection> {
  final _tiers = <_TierRow>[];
  final _phone = TextEditingController();
  final _apiKey = TextEditingController();
  bool _alertsOn = false;
  bool _loading = true;
  bool _savingTiers = false;
  bool _savingAlerts = false;
  bool _testing = false;
  Object? _loadError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final t in _tiers) {
      t.dispose();
    }
    _phone.dispose();
    _apiKey.dispose();
    super.dispose();
  }

  void _toast(String text, [bool error = false]) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text), backgroundColor: error ? const Color(0xFF9F3028) : AppColors.forestDeep));
  }

  Future<void> _load() async {
    setState(() { _loading = true; _loadError = null; });
    try {
      final db = FirebaseFirestore.instance;
      final site = (await db.collection('siteContent').doc('home').get()).data() ?? {};
      final notif = (await db.collection('settings').doc('notifications').get()).data() ?? {};
      for (final t in _tiers) {
        t.dispose();
      }
      _tiers
        ..clear()
        ..addAll([for (final d in parseDiscounts(site['discounts'])) _TierRow(days: '${d.minDays}', percent: formatPercent(d.percent))]);
      _alertsOn = notif['enabled'] == true;
      _phone.text = (notif['whatsappPhone'] ?? '').toString();
      _apiKey.text = (notif['callmebotApiKey'] ?? '').toString();
      if (mounted) setState(() => _loading = false);
    } catch (e) {
      if (mounted) setState(() { _loading = false; _loadError = e; });
    }
  }

  /// Parses the rows; returns null (and shows why) when something is invalid.
  List<Discount>? _validTiers() {
    final result = <Discount>[];
    for (final row in _tiers) {
      final days = int.tryParse(row.days.text.trim());
      final percent = double.tryParse(row.percent.text.trim().replaceAll(',', '.'));
      if (days == null || days < 2) {
        _toast('Chaque palier doit commencer à 2 jours minimum.', true);
        return null;
      }
      if (percent == null || percent <= 0 || percent > 90) {
        _toast('Le pourcentage doit être compris entre 1 et 90.', true);
        return null;
      }
      result.add(Discount(minDays: days, percent: percent));
    }
    final seen = <int>{};
    for (final d in result) {
      if (!seen.add(d.minDays)) {
        _toast('Deux paliers ont le même nombre de jours (${d.minDays}).', true);
        return null;
      }
    }
    result.sort((a, b) => a.minDays.compareTo(b.minDays));
    return result;
  }

  Future<void> _saveTiers() async {
    final tiers = _validTiers();
    if (tiers == null) return;
    setState(() => _savingTiers = true);
    try {
      await FirebaseFirestore.instance.collection('siteContent').doc('home').set({
        'discounts': [for (final d in tiers) d.toMap()],
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      _toast(tiers.isEmpty ? 'Remises supprimées : le tarif normal s’applique.' : 'Remises enregistrées. Elles s’appliquent aux nouvelles demandes.');
    } catch (e) {
      _toast(explainAdminError(e), true);
    }
    if (mounted) setState(() => _savingTiers = false);
  }

  Future<void> _saveAlerts() async {
    final phone = _phone.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (_alertsOn && (phone.length < 8 || _apiKey.text.trim().isEmpty)) {
      _toast('Pour activer les alertes, renseignez le numéro WhatsApp et la clé.', true);
      return;
    }
    setState(() => _savingAlerts = true);
    try {
      await FirebaseFirestore.instance.collection('settings').doc('notifications').set({
        'enabled': _alertsOn,
        'whatsappPhone': phone,
        'callmebotApiKey': _apiKey.text.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      _toast('Alertes enregistrées.');
    } catch (e) {
      _toast(explainAdminError(e), true);
    }
    if (mounted) setState(() => _savingAlerts = false);
  }

  Future<void> _sendTest() async {
    await _saveAlerts();
    setState(() => _testing = true);
    try {
      await FirebaseFunctions.instanceFor(region: 'europe-west1').httpsCallable('sendTestNotification').call();
      _toast('Message de test envoyé sur WhatsApp.');
    } catch (e) {
      _toast(explainAdminError(e), true);
    }
    if (mounted) setState(() => _testing = false);
  }

  Widget _card(String title, String subtitle, List<Widget> children) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(color: AppColors.ink, fontSize: 17, fontWeight: FontWeight.w900)),
          const SizedBox(height: 6),
          Text(subtitle, style: const TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.6)),
          const SizedBox(height: 18),
          ...children,
        ]),
      );

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()));
    if (_loadError != null) return AdminErrorBox(error: _loadError, onRetry: _load);

    final sample = _validTiersSilently();
    final exampleDays = sample.isEmpty ? 0 : sample.last.minDays;
    final example = exampleDays == 0 ? null : priceFor(200, exampleDays, sample);

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Réglages', style: TextStyle(color: AppColors.ink, fontSize: 25, fontWeight: FontWeight.w900, letterSpacing: -.6)),
      const SizedBox(height: 7),
      const Text('Remises longue durée et alertes WhatsApp.', style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.6)),
      const SizedBox(height: 20),
      _card(
        'Remises pour les longues locations',
        'Vous choisissez à partir de combien de jours et quel pourcentage. Le client voit la remise sur le site et dans le simulateur ; le serveur l’applique à chaque nouvelle demande. Sans palier, aucun rabais n’est appliqué.',
        [
          if (_tiers.isEmpty)
            Container(
              padding: const EdgeInsets.all(14),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(color: AppColors.canvas, borderRadius: BorderRadius.circular(12)),
              child: const Text('Aucune remise pour le moment. Ajoutez un palier ci-dessous.', style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
            ),
          for (var i = 0; i < _tiers.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(children: [
                Expanded(child: TextField(controller: _tiers[i].days, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'À partir de (jours)', isDense: true, border: OutlineInputBorder()))),
                const SizedBox(width: 10),
                Expanded(child: TextField(controller: _tiers[i].percent, keyboardType: const TextInputType.numberWithOptions(decimal: true), onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'Remise (%)', isDense: true, border: OutlineInputBorder(), suffixText: '%'))),
                IconButton(
                  tooltip: 'Supprimer ce palier',
                  onPressed: () => setState(() { _tiers.removeAt(i).dispose(); }),
                  icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFF9F3028)),
                ),
              ]),
            ),
          Wrap(spacing: 10, runSpacing: 10, children: [
            OutlinedButton.icon(onPressed: () => setState(() => _tiers.add(_TierRow())), icon: const Icon(Icons.add_rounded, size: 18), label: const Text('Ajouter un palier')),
            if (_tiers.isEmpty)
              TextButton(
                onPressed: () => setState(() {
                  _tiers.addAll([_TierRow(days: '7', percent: '5'), _TierRow(days: '14', percent: '10'), _TierRow(days: '30', percent: '15')]);
                }),
                child: const Text('Proposer 7 j → 5 %, 14 j → 10 %, 30 j → 15 %'),
              ),
          ]),
          if (example != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xFFEAF5ED), borderRadius: BorderRadius.circular(12)),
              child: Text('Exemple : $exampleDays jours à 200 MAD/jour = ${example.subtotal.round()} MAD, remise ${formatPercent(example.percent)} % → ${example.total.round()} MAD.', style: const TextStyle(color: Color(0xFF376B4E), fontSize: 12.5, fontWeight: FontWeight.w700)),
            ),
          ],
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: _savingTiers ? null : _saveTiers,
            icon: _savingTiers ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.check_rounded, size: 18),
            label: const Text('Enregistrer les remises'),
            style: FilledButton.styleFrom(backgroundColor: AppColors.forest, padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16)),
          ),
        ],
      ),
      const SizedBox(height: 18),
      _card(
        'Alertes WhatsApp',
        'À chaque nouvelle demande de réservation, nouveau message du chat ou nouvel avis, un message WhatsApp est envoyé au numéro ci-dessous. Le service gratuit CallMeBot doit être activé une fois : sur callmebot.com, suivez les instructions « WhatsApp » pour obtenir votre clé personnelle, puis collez-la ici. Si l’envoi échoue, les demandes arrivent quand même dans le tableau de bord.',
        [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _alertsOn,
            activeColor: AppColors.forest,
            onChanged: (v) => setState(() => _alertsOn = v),
            title: const Text('Activer les alertes WhatsApp', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 8),
          TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Numéro WhatsApp du propriétaire (format international, ex. 2126XXXXXXXX)', isDense: true, border: OutlineInputBorder())),
          const SizedBox(height: 12),
          TextField(controller: _apiKey, decoration: const InputDecoration(labelText: 'Clé CallMeBot', isDense: true, border: OutlineInputBorder())),
          const SizedBox(height: 18),
          Wrap(spacing: 10, runSpacing: 10, children: [
            FilledButton(
              onPressed: _savingAlerts ? null : _saveAlerts,
              style: FilledButton.styleFrom(backgroundColor: AppColors.forest, padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16)),
              child: _savingAlerts ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Text('Enregistrer'),
            ),
            OutlinedButton.icon(
              onPressed: _testing ? null : _sendTest,
              icon: const Icon(Icons.send_rounded, size: 17),
              label: Text(_testing ? 'Envoi…' : 'Envoyer un message de test'),
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16)),
            ),
          ]),
        ],
      ),
    ]);
  }

  List<Discount> _validTiersSilently() {
    final out = <Discount>[];
    for (final row in _tiers) {
      final d = int.tryParse(row.days.text.trim());
      final p = double.tryParse(row.percent.text.trim().replaceAll(',', '.'));
      if (d != null && d >= 2 && p != null && p > 0 && p <= 90) out.add(Discount(minDays: d, percent: p));
    }
    out.sort((a, b) => a.minDays.compareTo(b.minDays));
    return out;
  }
}
