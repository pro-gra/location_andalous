import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import '../../../../app/theme/app_theme.dart';
import 'admin_error_box.dart';
import 'invoice_pdf.dart';

class _InvoiceLineDraft {
  _InvoiceLineDraft({String description = '', String quantity = '1', String price = '0'})
      : description = TextEditingController(text: description),
        quantity = TextEditingController(text: quantity),
        price = TextEditingController(text: price);

  final TextEditingController description;
  final TextEditingController quantity;
  final TextEditingController price;

  void dispose() {
    description.dispose();
    quantity.dispose();
    price.dispose();
  }
}

class InvoicesSection extends StatefulWidget {
  const InvoicesSection({super.key});
  @override
  State<InvoicesSection> createState() => _InvoicesSectionState();
}

class _InvoicesSectionState extends State<InvoicesSection> {
  final fn = FirebaseFunctions.instanceFor(region: 'europe-west1');
  final search = TextEditingController();
  bool loading = true;
  Object? error;
  List<Map<String, dynamic>> invoices = [];

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> list(dynamic raw) => [
        for (final e in (raw as List? ?? const []))
          Map<String, dynamic>.from(e as Map)
      ];

  Future<void> load() async {
    if (mounted) setState(() => loading = true);
    try {
      final r = await fn.httpsCallable('listAdminInvoices').call();
      if (!mounted) return;
      setState(() {
        invoices = list((r.data as Map)['invoices']);
        loading = false;
        error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = e;
        loading = false;
      });
    }
  }

  void message(String value) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(value)));
    }
  }

  String dateText(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  Future<void> create() => edit();

  Future<void> edit([Map<String, dynamic>? invoice]) async {
    final isEditing = invoice != null;
    final client = TextEditingController(text: (invoice?['clientName'] ?? '').toString());
    final ice = TextEditingController(text: (invoice?['clientIce'] ?? '').toString());
    final vat = TextEditingController(text: (invoice?['vatRate'] ?? 20).toString());
    final notes = TextEditingController(text: (invoice?['notes'] ?? '').toString());
    var invoiceDate = DateTime.tryParse((invoice?['invoiceDate'] ?? '').toString()) ?? DateTime.now();
    var method = (invoice?['paymentMethod'] ?? 'VIREMENT').toString();
    final formKey = GlobalKey<FormState>();
    final rawItems = (invoice?['items'] as List? ?? const []);
    final lines = <_InvoiceLineDraft>[
      for (final raw in rawItems)
        _InvoiceLineDraft(
          description: (raw['description'] ?? '').toString(),
          quantity: (raw['quantity'] ?? 1).toString(),
          price: (raw['unitPriceMad'] ?? 0).toString(),
        ),
    ];
    if (lines.isEmpty) {
      lines.add(_InvoiceLineDraft(description: 'Location de voiture', quantity: '1', price: '200'));
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: Text(isEditing ? 'Modifier la facture ${invoice['invoiceNumber']}' : 'Nouvelle facture'),
          content: SizedBox(
            width: 560,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: client,
                      decoration: const InputDecoration(labelText: 'Client / Société *'),
                      validator: (v) => (v ?? '').trim().isEmpty ? 'Nom requis' : null,
                    ),
                    TextFormField(controller: ice, decoration: const InputDecoration(labelText: 'ICE client')),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: invoiceDate,
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2100),
                          );
                          if (picked != null) refresh(() => invoiceDate = picked);
                        },
                        icon: const Icon(Icons.calendar_today_outlined),
                        label: Text('Date : ${dateText(invoiceDate)}'),
                      ),
                    ),
                    DropdownButtonFormField<String>(
                      value: method,
                      decoration: const InputDecoration(labelText: 'Règlement'),
                      items: const [
                        DropdownMenuItem(value: 'VIREMENT', child: Text('Virement')),
                        DropdownMenuItem(value: 'ESPÈCES', child: Text('Espèces')),
                        DropdownMenuItem(value: 'CARTE', child: Text('Carte')),
                        DropdownMenuItem(value: 'CHÈQUE', child: Text('Chèque')),
                        DropdownMenuItem(value: 'AUTRE', child: Text('Autre')),
                      ],
                      onChanged: (v) { if (v != null) refresh(() => method = v); },
                    ),
                    const SizedBox(height: 12),
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text('LIGNES DE FACTURATION', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
                    ),
                    for (var index = 0; index < lines.length; index++)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller: lines[index].description,
                                    decoration: InputDecoration(labelText: 'Désignation ${index + 1} *'),
                                    validator: (v) => (v ?? '').trim().isEmpty ? 'Désignation requise' : null,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Supprimer cette ligne',
                                  onPressed: lines.length <= 1 ? null : () {
                                    refresh(() {
                                      final removed = lines.removeAt(index);
                                      removed.dispose();
                                    });
                                  },
                                  icon: const Icon(Icons.remove_circle_outline),
                                ),
                              ],
                            ),
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller: lines[index].quantity,
                                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                    decoration: const InputDecoration(labelText: 'Quantité / jours'),
                                    validator: (v) {
                                      final n = double.tryParse(v ?? '');
                                      return n == null || n <= 0 ? 'Quantité invalide' : null;
                                    },
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextFormField(
                                    controller: lines[index].price,
                                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                    decoration: const InputDecoration(labelText: 'Prix unitaire MAD'),
                                    validator: (v) {
                                      final n = double.tryParse(v ?? '');
                                      return n == null || n < 0 ? 'Prix invalide' : null;
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => refresh(() => lines.add(_InvoiceLineDraft())),
                        icon: const Icon(Icons.add),
                        label: const Text('Ajouter une ligne'),
                      ),
                    ),
                    TextFormField(
                      controller: vat,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'TVA (%)'),
                      validator: (v) {
                        final n = double.tryParse(v ?? '');
                        return n == null || n < 0 || n > 100 ? 'TVA invalide' : null;
                      },
                    ),
                    TextFormField(
                      controller: notes,
                      maxLines: 2,
                      decoration: const InputDecoration(labelText: 'Notes / détails supplémentaires'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            FilledButton(
              onPressed: () {
                if (formKey.currentState!.validate()) Navigator.pop(ctx, true);
              },
              child: Text(isEditing ? 'Enregistrer les modifications' : 'Créer et générer PDF'),
            ),
          ],
        ),
      ),
    );

    if (ok == true) {
      try {
        final payload = <String, dynamic>{
          'clientName': client.text.trim(),
          'clientIce': ice.text.trim(),
          'invoiceDate': dateText(invoiceDate),
          'paymentMethod': method,
          'vatRate': double.parse(vat.text),
          'items': [
            for (final line in lines)
              {
                'description': line.description.text.trim(),
                'quantity': double.parse(line.quantity.text),
                'unitPriceMad': double.parse(line.price.text),
              }
          ],
          'notes': notes.text.trim(),
        };
        final response = isEditing
            ? await fn.httpsCallable('updateAdminInvoice').call({
                ...payload,
                'invoiceId': invoice['id'],
              })
            : await fn.httpsCallable('createAdminInvoice').call(payload);
        final saved = Map<String, dynamic>.from(response.data as Map);
        if (saved['id'] == null || saved['totalMad'] == null) {
          throw StateError('Le serveur n’a pas confirmé l’enregistrement de la facture.');
        }
        await load();
        await printInvoicePdf(saved);
        message(isEditing ? 'Facture mise à jour.' : 'Facture créée : ${saved['invoiceNumber']}');
      } catch (e) {
        message('Impossible d’enregistrer la facture : $e');
      }
    }

    client.dispose();
    ice.dispose();
    vat.dispose();
    notes.dispose();
    for (final line in lines) {
      line.dispose();
    }
  }

  Future<void> delete(Map<String, dynamic> invoice) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer la facture ?'),
        content: Text('La facture ${invoice['invoiceNumber']} sera supprimée définitivement de l’archive. Cette action est irréversible.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await fn.httpsCallable('deleteAdminInvoice').call({'invoiceId': invoice['id']});
      await load();
      message('Facture supprimée.');
    } catch (e) {
      message('Impossible de supprimer la facture : $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = search.text.trim().toLowerCase();
    final rows = invoices.where((i) => [
      i['invoiceNumber'], i['clientName'], i['clientIce']
    ].any((v) => (v ?? '').toString().toLowerCase().contains(q))).toList();
    final sum = invoices.fold<double>(
      0, (s, i) => s + ((i['totalMad'] as num?)?.toDouble() ?? 0),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Factures', style: TextStyle(color: AppColors.ink, fontSize: 25, fontWeight: FontWeight.w900)),
        const SizedBox(height: 6),
        const Text(
          'Archive complète des factures : recherchez, modifiez, supprimez, réimprimez ou créez une facture personnalisée.',
          style: TextStyle(color: AppColors.muted, fontSize: 12),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 10,
          children: [
            FilledButton.icon(onPressed: create, icon: const Icon(Icons.add), label: const Text('Nouvelle facture')),
            OutlinedButton.icon(onPressed: load, icon: const Icon(Icons.refresh), label: const Text('Actualiser')),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: search,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Rechercher numéro, client ou ICE'),
        ),
        const SizedBox(height: 12),
        if (!loading && error == null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: AppColors.border),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Wrap(
              spacing: 30,
              children: [
                _stat('FACTURES', invoices.length.toString()),
                _stat('TOTAL TTC', sum.toStringAsFixed(2) + ' MAD'),
              ],
            ),
          ),
        if (loading) const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator())),
        if (error != null) AdminErrorBox(error: error, onRetry: load, title: 'Factures indisponibles'),
        if (!loading && error == null && rows.isEmpty)
          const Padding(
            padding: EdgeInsets.all(22),
            child: Text('Aucune facture enregistrée pour le moment.', style: TextStyle(color: AppColors.muted)),
          ),
        for (final invoice in rows)
          Card(
            color: Colors.white,
            elevation: 0,
            margin: const EdgeInsets.only(bottom: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: AppColors.border),
            ),
            child: ListTile(
              leading: const CircleAvatar(
                backgroundColor: AppColors.paleGreen,
                child: Icon(Icons.receipt_long_outlined, color: AppColors.green),
              ),
              title: Text(
                (invoice['invoiceNumber'] ?? 'Facture').toString(),
                style: const TextStyle(fontWeight: FontWeight.w900, color: AppColors.ink),
              ),
              subtitle: Text(
                (invoice['clientName'] ?? 'Client').toString() +
                    ' · ' + (invoice['invoiceDate'] ?? '').toString() +
                    ' · ' + (invoice['paymentMethod'] ?? '').toString(),
                style: const TextStyle(fontSize: 11, color: AppColors.muted),
              ),
              trailing: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 0,
                children: [
                  Text(
                    ((invoice['totalMad'] as num?) ?? 0).toStringAsFixed(2) + ' MAD',
                    style: const TextStyle(fontWeight: FontWeight.w900, color: AppColors.green),
                  ),
                  IconButton(
                    tooltip: 'Modifier la facture',
                    onPressed: () => edit(invoice),
                    icon: const Icon(Icons.edit_outlined),
                  ),
                  IconButton(
                    tooltip: 'Imprimer / PDF',
                    onPressed: () => printInvoicePdf(invoice),
                    icon: const Icon(Icons.picture_as_pdf_outlined),
                  ),
                  IconButton(
                    tooltip: 'Supprimer la facture',
                    onPressed: () => delete(invoice),
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _stat(String title, String value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 9, color: AppColors.muted, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(fontSize: 18, color: AppColors.ink, fontWeight: FontWeight.w900)),
        ],
      );
  }
}
