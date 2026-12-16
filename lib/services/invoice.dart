import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models.dart';
import '../util.dart';

/// Builds the A4 dispatch invoice.
Future<Uint8List> buildInvoicePdf({
  required String business,
  required Dispatch d,
  Customer? customer,
}) async {
  final doc = pw.Document(title: 'Invoice ${d.invoiceNo}', author: business);
  final dozen = pairsToDozen(d.pairs);
  final rate = d.pairs == 0 ? 0 : d.amount / d.pairs;

  pw.Widget kv(String k, String v) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 2),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.SizedBox(width: 90, child: pw.Text(k, style: const pw.TextStyle(color: PdfColors.grey700))),
          pw.Expanded(child: pw.Text(v, style: pw.TextStyle(fontWeight: pw.FontWeight.bold))),
        ]),
      );

  pw.Widget cell(String t, {bool head = false, pw.TextAlign align = pw.TextAlign.left}) => pw.Padding(
        padding: const pw.EdgeInsets.all(8),
        child: pw.Text(
          t,
          textAlign: align,
          style: pw.TextStyle(
            fontWeight: head ? pw.FontWeight.bold : pw.FontWeight.normal,
            color: head ? PdfColors.white : PdfColors.black,
          ),
        ),
      );

  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      build: (ctx) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Container(
          padding: const pw.EdgeInsets.all(18),
          decoration: const pw.BoxDecoration(
            color: PdfColor.fromInt(0xFF0B1A4A),
            borderRadius: pw.BorderRadius.all(pw.Radius.circular(10)),
          ),
          child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
            pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(business,
                  style: pw.TextStyle(color: PdfColors.white, fontSize: 24, fontWeight: pw.FontWeight.bold)),
              pw.Text('Socks Manufacturing', style: const pw.TextStyle(color: PdfColors.grey300)),
            ]),
            pw.Text('INVOICE',
                style: pw.TextStyle(color: PdfColors.white, fontSize: 22, fontWeight: pw.FontWeight.bold)),
          ]),
        ),
        pw.SizedBox(height: 22),
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text('BILL TO', style: pw.TextStyle(color: PdfColors.grey700, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 4),
              pw.Text(d.customerName, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
              if (customer != null && customer.phone.isNotEmpty) pw.Text(customer.phone),
              if (customer != null && customer.address.isNotEmpty) pw.Text(customer.address),
            ]),
          ),
          pw.Expanded(
            child: pw.Column(children: [
              kv('Invoice No', d.invoiceNo),
              kv('Date', fmtDate(d.date)),
              kv('Tracking No', d.tracking),
            ]),
          ),
        ]),
        pw.SizedBox(height: 26),
        pw.Table(
          border: pw.TableBorder.all(color: PdfColors.grey400),
          columnWidths: {
            0: const pw.FlexColumnWidth(3),
            1: const pw.FlexColumnWidth(1.3),
            2: const pw.FlexColumnWidth(1.3),
            3: const pw.FlexColumnWidth(1.4),
            4: const pw.FlexColumnWidth(1.8),
          },
          children: [
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF7C3AED)),
              children: [
                cell('Description', head: true),
                cell('Dozen', head: true, align: pw.TextAlign.right),
                cell('Pairs', head: true, align: pw.TextAlign.right),
                cell('Rate/Pair', head: true, align: pw.TextAlign.right),
                cell('Amount', head: true, align: pw.TextAlign.right),
              ],
            ),
            pw.TableRow(children: [
              cell(d.article),
              cell(trimNum(dozen), align: pw.TextAlign.right),
              cell(fmtInt(d.pairs), align: pw.TextAlign.right),
              cell(rate.toStringAsFixed(2), align: pw.TextAlign.right),
              cell(fmtMoney(d.amount), align: pw.TextAlign.right),
            ]),
          ],
        ),
        pw.SizedBox(height: 14),
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey600),
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
            ),
            child: pw.Row(mainAxisSize: pw.MainAxisSize.min, children: [
              pw.Text('TOTAL   ', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
              pw.Text(fmtMoney(d.amount),
                  style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
            ]),
          ),
        ),
        pw.Spacer(),
        pw.Divider(color: PdfColors.grey400),
        pw.Center(
          child: pw.Text('Thank you for your business - $business',
              style: const pw.TextStyle(color: PdfColors.grey700)),
        ),
      ]),
    ),
  );
  return doc.save();
}

/// Opens the system print / save-as-PDF preview.
Future<void> previewInvoice(String business, Dispatch d, Customer? c) async {
  final bytes = await buildInvoicePdf(business: business, d: d, customer: c);
  await Printing.layoutPdf(
    name: 'Invoice-${d.invoiceNo}',
    onLayout: (format) async => bytes,
  );
}

/// Shares the invoice as a PDF file (no internal paths are exposed).
Future<void> shareInvoice(String business, Dispatch d, Customer? c) async {
  final bytes = await buildInvoicePdf(business: business, d: d, customer: c);
  await Printing.sharePdf(bytes: bytes, filename: 'Invoice-${d.invoiceNo}.pdf');
}
