import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

/// Company details printed on every contract.
const _companyName = 'AUTO LOCATION ANDALOUSS';
const _companyLine = 'LT PROJET ANDALOUSS GH3 IMM6 MAGASIN 2 - Mohammedia - GSM : 07 03 188 777 / 07 03 188 877';
const _companyIds = 'RC : 32761 - ICE : 003231574000069 - IF : 53619903';

const _forest = PdfColor.fromInt(0xFF1B4A3D);
const _brass = PdfColor.fromInt(0xFFB58A4A);

String _s(Object? v) => (v == null || v.toString().trim().isEmpty || v.toString() == 'null') ? '' : v.toString().trim();

/// "2026-12-12" -> "12/12/2026".
String _fr(Object? iso) {
  final t = _s(iso);
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(t);
  return m == null ? t : '${m.group(3)}/${m.group(2)}/${m.group(1)}';
}

/// Contract number from the booking tracking code (AND-XXXXXXXX), so it is
/// unique and can be found again from the booking.
String contractNumber(Map<String, dynamic> booking) {
  final code = _s(booking['trackingCode']).replaceAll('AND-', '');
  return code.isEmpty ? _s(booking['id']) : code;
}

/// The customer's on-screen signature, if the booking was signed. The admin
/// list does not carry the picture, so it is read from the booking itself.
Future<pw.MemoryImage?> _signatureImage(Map<String, dynamic> booking) async {
  try {
    var data = booking['signaturePng']?.toString() ?? '';
    if (data.isEmpty && booking['signed'] == true && booking['id'] != null) {
      final snap = await FirebaseFirestore.instance.collection('bookings').doc(booking['id'].toString()).get();
      data = snap.data()?['signaturePng']?.toString() ?? '';
    }
    if (data.isEmpty) return null;
    return pw.MemoryImage(base64Decode(data));
  } catch (_) {
    return null;
  }
}

Future<Uint8List> buildContractPdf(Map<String, dynamic> booking) async {
  final signature = await _signatureImage(booking);
  final doc = pw.Document(title: 'Contrat de location ${contractNumber(booking)}', author: _companyName);
  final bold = pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9);
  const small = pw.TextStyle(fontSize: 8);

  pw.Widget label(String text) => pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: const pw.BoxDecoration(color: _forest, borderRadius: pw.BorderRadius.all(pw.Radius.circular(4))),
        child: pw.Text(text, style: pw.TextStyle(color: PdfColors.white, fontSize: 9, fontWeight: pw.FontWeight.bold)),
      );

  // A "Label : value ........" line, filled when we know the value.
  pw.Widget line(String name, [String value = '']) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 4),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          pw.Text('$name : ', style: small),
          pw.Expanded(
            child: pw.Container(
              decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(width: .5, color: PdfColors.grey600, style: pw.BorderStyle.dotted))),
              child: pw.Text(value, style: bold),
            ),
          ),
        ]),
      );

  pw.Widget box(pw.Widget child, {double? height}) => pw.Container(
        height: height,
        padding: const pw.EdgeInsets.all(8),
        decoration: pw.BoxDecoration(border: pw.Border.all(width: .8, color: PdfColors.grey800), borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6))),
        child: child,
      );

  pw.Widget field(String name, String value) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 5),
        child: pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: pw.BoxDecoration(border: pw.Border.all(width: .8, color: PdfColors.grey800), borderRadius: const pw.BorderRadius.all(pw.Radius.circular(5))),
          child: pw.Row(children: [
            pw.SizedBox(width: 92, child: pw.Text(name, style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey700))),
            pw.Expanded(child: pw.Text(value, style: bold)),
          ]),
        ),
      );

  final rate = _s(booking['dailyRateMad']);
  final days = _s(booking['rentalDays']);
  final total = _s(booking['estimatedTotalMad']);
  final discount = booking['discountPercent'];
  final subtotal = _s(booking['subtotalMad']);
  final discountLine = (discount is num && discount > 0 && subtotal.isNotEmpty)
      ? ' = $subtotal Dhs, remise ${discount % 1 == 0 ? discount.toInt() : discount} % '
      : ' ';

  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.fromLTRB(30, 26, 30, 24),
    build: (ctx) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(_companyName, style: pw.TextStyle(fontSize: 17, fontWeight: pw.FontWeight.bold, color: _forest)),
            pw.Text('AGENCE LOCATION DE VOITURES', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: _brass, letterSpacing: 1)),
          ]),
        ),
        pw.Text('LOCATION DE VOITURES', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
      ]),
      pw.SizedBox(height: 10),
      pw.Row(mainAxisAlignment: pw.MainAxisAlignment.center, children: [
        pw.Text('Contrat de location N° ', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
        pw.Text(contractNumber(booking), style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: PdfColors.red800)),
        pw.Text('     Le : ${_fr(DateTime.now().toIso8601String())}', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
      ]),
      pw.SizedBox(height: 10),
      pw.Row(children: [
        label('Papiers de voiture'),
        pw.SizedBox(width: 10),
        pw.Expanded(
          child: pw.Wrap(spacing: 9, children: [
            for (final p in ['Carte Grise', 'Assurance', 'Vignette', 'Visite Technique', 'Autorisation', 'Contrat', 'Pneu de Secours'])
              pw.Row(mainAxisSize: pw.MainAxisSize.min, children: [
                pw.Container(width: 8, height: 8, decoration: pw.BoxDecoration(border: pw.Border.all(width: .8))),
                pw.SizedBox(width: 3),
                pw.Text(p, style: const pw.TextStyle(fontSize: 7.5)),
              ]),
          ]),
        ),
      ]),
      pw.SizedBox(height: 10),
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(
          flex: 11,
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            label('Locataire :'),
            pw.SizedBox(height: 4),
            box(pw.Column(children: [
              line('Nom et prénom', _s(booking['customerName'])),
              line('Date de naissance', _s(booking['birthDate'])),
              line('CIN N°', _s(booking['cin'])),
              line('Adresse au Maroc', _s(booking['address'])),
              line('Lieu de livraison', _s(booking['deliveryLocation'])),
              line('Passeport', _s(booking['passport'])),
              line('Permis de conduite N°', _s(booking['licenseNumber'])),
              line('Délivré le', [
                _s(booking['licenseIssuedOn']),
                if (_s(booking['licenseIssuedAt']).isNotEmpty) 'à ${_s(booking['licenseIssuedAt'])}',
              ].where((e) => e.isNotEmpty).join('  ')),
              line('GSM', _s(booking['phone'])),
            ])),
            pw.SizedBox(height: 8),
            label('Autre Conducteur'),
            pw.SizedBox(height: 4),
            box(pw.Column(children: [
              line('Nom et Prénom'),
              line('CIN N°'),
              line('Permis de conduite N°'),
              line('Délivré le'),
            ])),
          ]),
        ),
        pw.SizedBox(width: 12),
        pw.Expanded(
          flex: 10,
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            field('Immatriculation', _s(booking['vehicleRegistration'])),
            field('Marque de véhicule', _s(booking['modelName'])),
            field('Date de départ', _fr(booking['startDate'])),
            field('Heure de départ', _s(booking['startTime'])),
            field('Date de Retour', _fr(booking['endDate'])),
            field('Heure de Retour', _s(booking['endTime'])),
            field('Prolongation', ''),
            field('Facturation', days.isEmpty ? '' : '$days Jrs X ${rate.isEmpty ? '' : '$rate'} Dhs${discountLine}= $total Dhs'),
            pw.SizedBox(height: 4),
            pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Expanded(child: pw.Text('ACCESSOIRES :', style: bold)),
              pw.Expanded(child: pw.Text('CARBURANT :', style: bold)),
              pw.Expanded(child: pw.Text('LAVAGE :', style: bold)),
            ]),
            pw.SizedBox(height: 4),
            pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Expanded(child: pw.Container(height: 46, decoration: pw.BoxDecoration(border: pw.Border.all(width: .6, color: PdfColors.grey700)))),
              pw.SizedBox(width: 6),
              pw.Expanded(child: pw.Container(height: 46, decoration: pw.BoxDecoration(border: pw.Border.all(width: .6, color: PdfColors.grey700)))),
              pw.SizedBox(width: 6),
              pw.Expanded(
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.Text('[  ] OUI', style: small),
                  pw.SizedBox(height: 4),
                  pw.Text('[  ] NON', style: small),
                ]),
              ),
            ]),
          ]),
        ),
      ]),
      pw.SizedBox(height: 10),
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(
          child: box(
            pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text('Observations :', style: bold),
              pw.SizedBox(height: 4),
              pw.Text('Le conducteur est responsable du véhicule en cas d\'accident.', style: small),
              if (_s(booking['notes']).isNotEmpty) ...[
                pw.SizedBox(height: 4),
                pw.Text('Note client : ${_s(booking['notes'])}', style: small),
              ],
            ]),
            height: 92,
          ),
        ),
        pw.SizedBox(width: 12),
        pw.Expanded(
          child: box(
            pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text('Signature du Client', style: bold),
              if (signature != null) pw.Expanded(child: pw.Center(child: pw.Image(signature, fit: pw.BoxFit.contain))),
              if (signature != null) pw.Text('Signé électroniquement${_s(booking['signedAtLabel']).isEmpty ? '' : ' le ${_s(booking['signedAtLabel'])}'}', style: const pw.TextStyle(fontSize: 6.5)),
            ]),
            height: 92,
          ),
        ),
      ]),
      pw.SizedBox(height: 8),
      pw.Container(
        width: double.infinity,
        padding: const pw.EdgeInsets.symmetric(vertical: 5, horizontal: 8),
        decoration: pw.BoxDecoration(border: pw.Border.all(width: .8)),
        child: pw.Text(
          'En cas de retard de restitution du véhicule après 19h00, une pénalité de 200 Dhs sera appliquée.',
          style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
          textAlign: pw.TextAlign.center,
        ),
      ),
      pw.SizedBox(height: 8),
      pw.Container(
        width: double.infinity,
        padding: const pw.EdgeInsets.all(8),
        color: PdfColors.grey900,
        child: pw.Text(
          'J\'ai lu et j\'accepte les formes mentionnées au recto et au verso du présent contrat et du carnet de bord. '
          'La Sté $_companyName se réserve le plein droit de récupérer la voiture à tout moment sans justif ni indemnité.',
          style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.white),
          textAlign: pw.TextAlign.center,
        ),
      ),
      pw.Spacer(),
      pw.Divider(thickness: .5),
      pw.Center(child: pw.Text(_companyLine, style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold))),
      pw.Center(child: pw.Text(_companyIds, style: const pw.TextStyle(fontSize: 8))),
    ]),
  ));
  return doc.save();
}

/// Opens the browser's print / save-as-PDF dialog with the finished contract.
Future<void> printRentalContract(Map<String, dynamic> booking) async {
  await Printing.layoutPdf(
    name: 'Contrat-${contractNumber(booking)}.pdf',
    onLayout: (_) => buildContractPdf(booking),
  );
}
