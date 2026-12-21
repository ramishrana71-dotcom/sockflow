import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models.dart';
import '../util.dart';

/// Professional black-and-white A4 invoice.
/// [items] are all the dispatch rows that share ONE invoice number.
Future<Uint8List> buildInvoicePdf({
  required String business,
  required List<Dispatch> items,
  Customer? customer,
}) async {
  final first = items.first;
  final doc = pw.Document(title: 'Invoice ${first.invoiceNo}', author: business);

  final totalPairs = items.fold<int>(0, (a, d) => a + d.pairs);
  final totalAmount = items.fold<double>(0, (a, d) => a + d.amount);

  const ink = PdfColors.black;
  const soft = PdfColors.grey700;
  const line = PdfColors.grey500;
  const band = PdfColors.grey200;

  pw.TextStyle t(double size, {bool bold = false, PdfColor color = ink, double spacing = 0}) =>
      pw.TextStyle(fontSize: size, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal, color: color, letterSpacing: spacing);

  pw.Widget meta(String k, String v) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 2.5),
        child: pw.Row(children: [
          pw.SizedBox(width: 78, child: pw.Text(k, style: t(9.5, color: soft))),
          pw.Expanded(child: pw.Text(v, style: t(10.5, bold: true))),
        ]),
      );

  pw.Widget cell(String s,
          {bool head = false, bool bold = false, pw.TextAlign align = pw.TextAlign.left, PdfColor? fill}) =>
      pw.Container(
        color: fill,
        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        child: pw.Text(s, textAlign: align, style: t(head ? 9 : 10.5, bold: head || bold, spacing: head ? 0.6 : 0)),
      );

  final right = pw.TextAlign.right;

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(40, 40, 40, 44),
      footer: (ctx) => pw.Column(children: [
        pw.Divider(color: line, thickness: 0.5),
        pw.SizedBox(height: 2),
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          pw.Text('Thank you for your business.', style: t(9, color: soft)),
          pw.Text('${first.invoiceNo}   |   Page ${ctx.pageNumber} of ${ctx.pagesCount}', style: t(9, color: soft)),
        ]),
      ]),
      build: (ctx) => [
        // ---- letterhead
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(business.toUpperCase(), style: t(22, bold: true, spacing: 1.2)),
            pw.SizedBox(height: 2),
            pw.Text('Socks Manufacturing', style: t(10, color: soft, spacing: 0.6)),
          ]),
          pw.Text('INVOICE', style: t(26, bold: true, spacing: 3)),
        ]),
        pw.SizedBox(height: 10),
        pw.Container(height: 2.2, color: ink),
        pw.SizedBox(height: 1.5),
        pw.Container(height: 0.6, color: ink),
        pw.SizedBox(height: 18),

        // ---- bill to / invoice details
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(
            flex: 5,
            child: pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(border: pw.Border.all(color: ink, width: 0.8)),
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text('BILL TO', style: t(8.5, bold: true, color: soft, spacing: 1.2)),
                pw.SizedBox(height: 5),
                pw.Text(first.customerName, style: t(14, bold: true)),
                if (customer != null && customer.phone.isNotEmpty) ...[
                  pw.SizedBox(height: 3),
                  pw.Text('Phone: ${customer.phone}', style: t(10)),
                ],
                if (customer != null && customer.address.isNotEmpty) ...[
                  pw.SizedBox(height: 2),
                  pw.Text(customer.address, style: t(10)),
                ],
              ]),
            ),
          ),
          pw.SizedBox(width: 18),
          pw.Expanded(
            flex: 4,
            child: pw.Column(children: [
              meta('Invoice No', first.invoiceNo),
              meta('Date', fmtDate(first.date)),
              meta('Tracking No', first.tracking),
              meta('Items', '${items.length}'),
            ]),
          ),
        ]),
        pw.SizedBox(height: 22),

        // ---- items
        pw.Table(
          border: const pw.TableBorder(
            top: pw.BorderSide(color: ink, width: 1.2),
            bottom: pw.BorderSide(color: ink, width: 1.2),
            horizontalInside: pw.BorderSide(color: line, width: 0.4),
          ),
          columnWidths: const {
            0: pw.FixedColumnWidth(26),
            1: pw.FlexColumnWidth(3.6),
            2: pw.FlexColumnWidth(1.2),
            3: pw.FlexColumnWidth(1.2),
            4: pw.FlexColumnWidth(1.4),
            5: pw.FlexColumnWidth(1.8),
          },
          children: [
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: band),
              children: [
                cell('#', head: true),
                cell('DESCRIPTION', head: true),
                cell('DOZEN', head: true, align: right),
                cell('PAIRS', head: true, align: right),
                cell('RATE/PAIR', head: true, align: right),
                cell('AMOUNT', head: true, align: right),
              ],
            ),
            for (var i = 0; i < items.length; i++)
              pw.TableRow(children: [
                cell('${i + 1}'),
                cell(items[i].article, bold: true),
                cell(trimNum(pairsToDozen(items[i].pairs)), align: right),
                cell(fmtInt(items[i].pairs), align: right),
                cell((items[i].pairs == 0 ? 0 : items[i].amount / items[i].pairs).toStringAsFixed(2), align: right),
                cell(fmtMoney(items[i].amount), align: right),
              ]),
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: band),
              children: [
                cell(''),
                cell('TOTAL', head: true),
                cell(trimNum(pairsToDozen(totalPairs)), bold: true, align: right),
                cell(fmtInt(totalPairs), bold: true, align: right),
                cell(''),
                cell(fmtMoney(totalAmount), bold: true, align: right),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 16),

        // ---- grand total
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Container(
            width: 230,
            padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: pw.BoxDecoration(border: pw.Border.all(color: ink, width: 1.4)),
            child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
              pw.Text('GRAND TOTAL', style: t(10, bold: true, spacing: 1)),
              pw.Text(fmtMoney(totalAmount), style: t(16, bold: true)),
            ]),
          ),
        ),
        pw.SizedBox(height: 6),
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text('${fmtInt(totalPairs)} pairs  =  ${trimNum(pairsToDozen(totalPairs))} dozen',
              style: t(9, color: soft)),
        ),
        pw.SizedBox(height: 46),

        // ---- signatures
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          for (final label in ['Prepared by', 'Received by'])
            pw.SizedBox(
              width: 170,
              child: pw.Column(children: [
                pw.Container(height: 0.8, color: ink),
                pw.SizedBox(height: 4),
                pw.Text(label, style: t(9.5, color: soft)),
              ]),
            ),
        ]),
      ],
    ),
  );
  return doc.save();
}

/// Opens the system print / save-as-PDF preview.
Future<void> previewInvoice(String business, List<Dispatch> items, Customer? c) async {
  final bytes = await buildInvoicePdf(business: business, items: items, customer: c);
  await Printing.layoutPdf(
    name: 'Invoice-${items.first.invoiceNo}',
    onLayout: (format) async => bytes,
  );
}

/// Shares the invoice as a PDF file (no internal paths are exposed).
Future<void> shareInvoice(String business, List<Dispatch> items, Customer? c) async {
  final bytes = await buildInvoicePdf(business: business, items: items, customer: c);
  await Printing.sharePdf(bytes: bytes, filename: 'Invoice-${items.first.invoiceNo}.pdf');
}
