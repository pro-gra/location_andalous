import 'dart:typed_data';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

const _company = 'AUTO LOCATION ANDALOUSS';
const _companyAddress = 'Adresse : LT Projet Andalous GH3 Imm 6 M2 - Mohammedia';
const _companyIds = 'ICE : 003231574000069   RC : 32761   IF : 53619903   Patente : 39901784   CNSS : 4786069';
const _companyPhones = 'Fixe : 08 08 68 55 30   ·   Tél : 07 03 188 777 / 07 03 188 877';
String _text(Object? value, [String fallback = '—']) {
  final s = value?.toString().trim() ?? '';
  return s.isEmpty || s == 'null' ? fallback : s;
}
String _date(Object? value) {
  final raw = _text(value, '');
  final parsed = DateTime.tryParse(raw);
  return parsed == null ? raw : DateFormat('dd/MM/yyyy').format(parsed);
}
String _money(Object? value) => (value is num ? value : num.tryParse(value?.toString() ?? '') ?? 0).toStringAsFixed(2);
String _numberWords(int n) {
  const units = ['ZERO','UN','DEUX','TROIS','QUATRE','CINQ','SIX','SEPT','HUIT','NEUF','DIX','ONZE','DOUZE','TREIZE','QUATORZE','QUINZE','SEIZE'];
  const tens = ['', '', 'VINGT', 'TRENTE', 'QUARANTE', 'CINQUANTE', 'SOIXANTE'];
  if (n < 0) return 'MOINS ' + _numberWords(-n);
  if (n < 17) return units[n];
  if (n < 20) return 'DIX-' + units[n - 10];
  if (n < 70) {
    final t = n ~/ 10, u = n % 10;
    return tens[t] + (u == 0 ? '' : u == 1 ? ' ET UN' : '-' + _numberWords(u));
  }
  if (n < 80) return 'SOIXANTE-' + _numberWords(n - 60);
  if (n < 100) return 'QUATRE-VINGT' + (n == 80 ? 'S' : '-' + _numberWords(n - 80));
  if (n < 1000) {
    final h = n ~/ 100, r = n % 100;
    return (h == 1 ? 'CENT' : _numberWords(h) + ' CENT' + (r == 0 ? 'S' : '')) + (r == 0 ? '' : ' ' + _numberWords(r));
  }
  if (n < 1000000) {
    final k = n ~/ 1000, r = n % 1000;
    return (k == 1 ? 'MILLE' : _numberWords(k) + ' MILLE') + (r == 0 ? '' : ' ' + _numberWords(r));
  }
  return n.toString();
}
String _amountInWords(double amount) {
  final whole = amount.floor();
  final cents = ((amount - whole) * 100).round();
  return _numberWords(whole) + ' DIRHAM' + (whole > 1 ? 'S' : '') +
      (cents == 0 ? '' : ' ET ' + _numberWords(cents) + ' CENTIME' + (cents > 1 ? 'S' : '')) + ' TTC';
}

Future<Uint8List> buildInvoicePdf(Map<String, dynamic> invoice) async {
  final doc = pw.Document(title: 'Facture ' + _text(invoice['invoiceNumber']), author: _company);
  pw.MemoryImage? logo;
  try {
    final data = await rootBundle.load('assets/images/logo/logo.png');
    logo = pw.MemoryImage(data.buffer.asUint8List());
  } catch (_) {}
  final lines = (invoice['items'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  final subtotal = (invoice['subtotalMad'] as num?)?.toDouble() ?? 0;
  final vatRate = (invoice['vatRate'] as num?)?.toDouble() ?? 20;
  final vat = (invoice['vatMad'] as num?)?.toDouble() ?? subtotal * vatRate / 100;
  final total = (invoice['totalMad'] as num?)?.toDouble() ?? subtotal + vat;
  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.fromLTRB(38, 28, 38, 28),
    build: (context) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Container(width: double.infinity, height: 76, padding: const pw.EdgeInsets.all(9), color: PdfColors.black,
        child: pw.Row(children: [
          if (logo != null) pw.Container(width: 74, height: 58, child: pw.Image(logo, fit: pw.BoxFit.contain)),
          pw.SizedBox(width: 12),
          pw.Expanded(child: pw.Column(mainAxisAlignment: pw.MainAxisAlignment.center, crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(_company, style: pw.TextStyle(color: PdfColors.white, fontSize: 20, fontWeight: pw.FontWeight.bold)),
            pw.Text('AGENCE LOCATION DE VOITURES', style: pw.TextStyle(color: PdfColor.fromInt(0xFFD4A84F), fontSize: 9, fontWeight: pw.FontWeight.bold, letterSpacing: 1.4)),
          ])),
        ]),
      ),
      pw.SizedBox(height: 25),
      pw.Center(child: pw.Text('FACTURE', style: pw.TextStyle(fontSize: 21, fontWeight: pw.FontWeight.bold))),
      pw.SizedBox(height: 5),
      pw.Center(child: pw.Text('N° : ' + _text(invoice['invoiceNumber']), style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold))),
      pw.SizedBox(height: 10),
      pw.Align(alignment: pw.Alignment.centerRight, child: pw.Text('DATE : ' + _date(invoice['invoiceDate']), style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold))),
      pw.SizedBox(height: 28),
      pw.Row(children: [
        pw.Text('CLIENT : ', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
        pw.Expanded(child: pw.Text(_text(invoice['clientName']), style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold))),
      ]),
      pw.SizedBox(height: 10),
      pw.Row(children: [
        pw.Text('ICE : ', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
        pw.Expanded(child: pw.Text(_text(invoice['clientIce'], ''), style: const pw.TextStyle(fontSize: 10))),
      ]),
      pw.SizedBox(height: 22),
      pw.Table(border: pw.TableBorder.all(color: PdfColors.grey700, width: .7),
        columnWidths: {0: const pw.FlexColumnWidth(3.1), 1: const pw.FlexColumnWidth(1.1), 2: const pw.FlexColumnWidth(1.5), 3: const pw.FlexColumnWidth(1.8)},
        children: [
          pw.TableRow(decoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF0F0F0)), children: [
            for (final label in ['Voiture / Désignation', 'Nbr Jour', 'Prix Jour', 'Prix TOTAL'])
              pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text(label, textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold))),
          ]),
          for (final item in lines) pw.TableRow(children: [
            pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text(_text(item['description']), style: const pw.TextStyle(fontSize: 9))),
            pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text(_text(item['quantity'], '1'), textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 9))),
            pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text(_money(item['unitPriceMad']) + ' DHS', textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 9))),
            pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text(_money(item['totalMad']) + ' DHS', textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold))),
          ]),
        ],
      ),
      pw.SizedBox(height: 28),
      pw.Align(alignment: pw.Alignment.centerRight, child: pw.SizedBox(width: 245, child: pw.Table(
        border: pw.TableBorder.all(color: PdfColors.grey700, width: .7),
        children: [
          _totalRow('Prix H.T', _money(subtotal) + ' DHS'),
          _totalRow('Prix T.V.A (' + _money(vatRate) + ' %)', _money(vat) + ' DHS'),
          pw.TableRow(decoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF0F0F0)), children: [
            pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text('Prix T.T.C', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold))),
            pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text(_money(total) + ' DHS', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold))),
          ]),
        ],
      ))),
      pw.SizedBox(height: 25),
      pw.Text('- Arrêté la présente facture à la somme de : ' + _amountInWords(total) + '.', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 14),
      pw.Text('MODE DE RÈGLEMENT : ' + _text(invoice['paymentMethod'], 'VIREMENT').toUpperCase(), style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
      if (_text(invoice['notes'], '').isNotEmpty) ...[
        pw.SizedBox(height: 12), pw.Text('Note : ' + _text(invoice['notes'], ''), style: const pw.TextStyle(fontSize: 8)),
      ],
      pw.Spacer(),
      pw.Align(alignment: pw.Alignment.centerRight, child: pw.Container(width: 180, height: 95,
        decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.black, width: 1.4)), padding: const pw.EdgeInsets.all(8),
        child: pw.Column(children: [
          pw.Text('Signature :', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
          pw.Spacer(),
          pw.Text('Cachet et signature', style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey600)),
        ]),
      )),
      pw.SizedBox(height: 22),
      pw.Container(width: double.infinity, padding: const pw.EdgeInsets.all(9), color: PdfColors.black,
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(_companyAddress, style: const pw.TextStyle(color: PdfColors.white, fontSize: 7)),
          pw.SizedBox(height: 3),
          pw.Text(_companyIds, style: pw.TextStyle(color: PdfColor.fromInt(0xFFD4A84F), fontSize: 7, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 3),
          pw.Text(_companyPhones, style: const pw.TextStyle(color: PdfColors.white, fontSize: 7)),
        ]),
      ),
    ]),
  ));
  return doc.save();
}
pw.TableRow _totalRow(String label, String value) => pw.TableRow(children: [
  pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text(label, style: const pw.TextStyle(fontSize: 9))),
  pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Text(value, style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold))),
]);
Future<void> printInvoicePdf(Map<String, dynamic> invoice) async {
  final number = _text(invoice['invoiceNumber'], 'facture');
  await Printing.layoutPdf(name: 'Facture-$number.pdf', onLayout: (_) => buildInvoicePdf(invoice));
}
Future<Map<String, dynamic>> createInvoiceFromBooking(Map<String, dynamic> booking) async {
  final callable = FirebaseFunctions.instanceFor(region: 'europe-west1').httpsCallable('createAdminInvoice');
  final rate = (booking['dailyRateMad'] as num?)?.toDouble() ?? 0;
  final days = (booking['rentalDays'] as num?)?.toDouble() ?? 1;
  final total = (booking['estimatedTotalMad'] as num?)?.toDouble() ?? (booking['subtotalMad'] as num?)?.toDouble() ?? rate * days;
  final effectiveRate = days > 0 ? total / days : rate;
  final response = await callable.call({
    'bookingId': booking['id'],
    'clientName': booking['customerName'] ?? '',
    'clientIce': booking['ice'] ?? '',
    'invoiceDate': DateTime.now().toIso8601String().substring(0, 10),
    'paymentMethod': 'VIREMENT', 'vatRate': 20,
    'items': [{'description': booking['modelName'] ?? 'Location de voiture', 'quantity': days, 'unitPriceMad': effectiveRate, 'totalMad': total}],
    'notes': 'Facture générée depuis le contrat ' + (booking['trackingCode'] ?? booking['id']).toString(),
  });
  return Map<String, dynamic>.from(response.data as Map);
}
