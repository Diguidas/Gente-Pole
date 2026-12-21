import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

/// Ficha em PDF do resultado do DNA da Gente.
/// [dados] é o retorno de `app_mt_resultado` (perfis, dimensões e competências já com os textos).
class MapaTalentosPdf {
  static const _laranja = PdfColor.fromInt(0xFFE87722);
  static const _dark = PdfColor.fromInt(0xFF1A202C);
  static const _cinza = PdfColor.fromInt(0xFF718096);
  static const _claro = PdfColor.fromInt(0xFFF1F5F9);
  static const _borda = PdfColor.fromInt(0xFFE2E8F0);
  static const _verde = PdfColor.fromInt(0xFF16A34A);
  static const _slate = PdfColor.fromInt(0xFF64748B);

  static PdfColor _cor(dynamic hex, [PdfColor padrao = _slate]) {
    final h = '${hex ?? ''}'.replaceAll('#', '');
    final v = int.tryParse(h.length == 6 ? 'FF$h' : h, radix: 16);
    return v == null ? padrao : PdfColor.fromInt(v);
  }

  static List<Map<String, dynamic>> _maps(dynamic v) => v is List
      ? [for (final x in v) Map<String, dynamic>.from(x as Map)]
      : <Map<String, dynamic>>[];

  static List<String> _lista(dynamic v) =>
      v is List ? [for (final x in v) '$x'] : <String>[];

  static String _data(dynamic v) {
    final d = DateTime.tryParse('${v ?? ''}')?.toLocal();
    if (d == null) return '';
    String p(int n) => n.toString().padLeft(2, '0');
    return '${p(d.day)}/${p(d.month)}/${d.year}';
  }

  static Future<void> gerar(Map<String, dynamic> dados) async {
    final font = await PdfGoogleFonts.poppinsRegular();
    final bold = await PdfGoogleFonts.poppinsBold();
    final medium = await PdfGoogleFonts.poppinsMedium();
    final italic = await PdfGoogleFonts.poppinsItalic();

    final colab = dados['colaborador'] is Map
        ? Map<String, dynamic>.from(dados['colaborador'] as Map)
        : <String, dynamic>{};
    final pred = dados['predominante'] is Map
        ? Map<String, dynamic>.from(dados['predominante'] as Map)
        : null;
    final secs = _maps(dados['secundarios']);
    final perfis = _maps(dados['perfis']);
    final dims = _maps(dados['dimensoes']);
    final comps = _maps(dados['competencias']);
    final nome = '${colab['nome'] ?? ''}';

    pw.Widget titulo(String t) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 16, bottom: 8),
          child: pw.Text(t,
              style: pw.TextStyle(font: bold, fontSize: 13, color: _dark)),
        );

    pw.Widget barra(double pct, PdfColor cor, {double largura = 230}) =>
        pw.Stack(children: [
          pw.Container(
              width: largura,
              height: 7,
              decoration: pw.BoxDecoration(
                  color: _claro, borderRadius: pw.BorderRadius.circular(4))),
          pw.Container(
              width: largura * (pct.clamp(0, 100)) / 100,
              height: 7,
              decoration: pw.BoxDecoration(
                  color: cor, borderRadius: pw.BorderRadius.circular(4))),
        ]);

    pw.Widget topicos(String t, List<String> itens, PdfColor cor) {
      if (itens.isEmpty) return pw.SizedBox();
      return pw.Padding(
        padding: const pw.EdgeInsets.only(top: 8),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(t, style: pw.TextStyle(font: bold, fontSize: 10, color: cor)),
          pw.SizedBox(height: 3),
          for (final i in itens)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 2, left: 4),
              child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('•  ',
                        style: pw.TextStyle(font: font, fontSize: 9.5)),
                    pw.Expanded(
                        child: pw.Text(i,
                            style: pw.TextStyle(
                                font: font, fontSize: 9.5, lineSpacing: 2))),
                  ]),
            ),
        ]),
      );
    }

    pw.Widget texto(String t, String corpo) {
      if (corpo.trim().isEmpty) return pw.SizedBox();
      return pw.Padding(
        padding: const pw.EdgeInsets.only(top: 8),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(t, style: pw.TextStyle(font: bold, fontSize: 10, color: _dark)),
          pw.SizedBox(height: 2),
          pw.Text(corpo,
              style: pw.TextStyle(font: font, fontSize: 9.5, lineSpacing: 2)),
        ]),
      );
    }

    pw.Widget perfilBox(Map<String, dynamic> p, String rotulo,
        {bool completo = true}) {
      final cor = _cor(p['cor']);
      return pw.Container(
        padding: const pw.EdgeInsets.all(14),
        decoration: pw.BoxDecoration(
            border: pw.Border.all(color: cor, width: 1),
            borderRadius: pw.BorderRadius.circular(10)),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(rotulo.toUpperCase(),
              style: pw.TextStyle(font: bold, fontSize: 8, color: cor)),
          pw.Text('${p['nome']}',
              style: pw.TextStyle(font: bold, fontSize: 18, color: _dark)),
          if ('${p['resumo'] ?? ''}'.isNotEmpty)
            pw.Text('${p['resumo']}',
                style: pw.TextStyle(font: font, fontSize: 9.5, color: _cinza)),
          if (completo && '${p['descricao'] ?? ''}'.isNotEmpty) ...[
            pw.SizedBox(height: 8),
            pw.Text('${p['descricao']}',
                style: pw.TextStyle(font: font, fontSize: 10, lineSpacing: 2)),
          ],
          if (completo)
            topicos('Como costuma agir', _lista(p['comportamentos']), cor),
          topicos('Pontos fortes', _lista(p['pontos_fortes']), cor),
          if (completo)
            topicos('Possibilidades de desenvolvimento',
                _lista(p['desenvolvimento']), cor),
          if (completo) texto('Em equipe', '${p['em_equipe'] ?? ''}'),
          if (completo)
            texto('Caminhos de carreira', '${p['carreira'] ?? ''}'),
        ]),
      );
    }

    pw.Widget cartaoNivel(Map<String, dynamic> d) {
      final faixa = '${d['faixa']}';
      final cor = faixa == 'alto'
          ? _verde
          : (faixa == 'medio' ? _laranja : _slate);
      final rotulo = faixa == 'alto'
          ? 'Em destaque'
          : (faixa == 'medio' ? 'Presente no dia a dia' : 'Para desenvolver');
      final pct = ((d['pct'] as num?) ?? 0).toDouble();
      return pw.Container(
        margin: const pw.EdgeInsets.only(bottom: 8),
        padding: const pw.EdgeInsets.all(10),
        decoration: pw.BoxDecoration(
            border: pw.Border.all(color: _borda),
            borderRadius: pw.BorderRadius.circular(8)),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Row(children: [
            pw.Expanded(
                child: pw.Text('${d['nome']}',
                    style: pw.TextStyle(font: bold, fontSize: 11))),
            pw.Text('$rotulo · ${pct.round()}%',
                style: pw.TextStyle(font: medium, fontSize: 9, color: cor)),
          ]),
          pw.SizedBox(height: 5),
          barra(pct, cor, largura: 480),
          pw.SizedBox(height: 6),
          pw.Text('${d['texto'] ?? ''}',
              style: pw.TextStyle(font: font, fontSize: 9.5, lineSpacing: 2)),
          if ('${d['nota'] ?? ''}'.isNotEmpty) ...[
            pw.SizedBox(height: 6),
            pw.Container(
              padding: const pw.EdgeInsets.all(7),
              decoration: pw.BoxDecoration(
                  color: const PdfColor.fromInt(0xFFEFF6FF),
                  borderRadius: pw.BorderRadius.circular(6)),
              child: pw.Text('${d['nota']}',
                  style: pw.TextStyle(
                      font: italic, fontSize: 8.5, lineSpacing: 2)),
            ),
          ],
        ]),
      );
    }

    final pdf = pw.Document(title: 'DNA da Gente - $nome');
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 36, vertical: 36),
        theme: pw.ThemeData.withFont(base: font, bold: bold),
        footer: (ctx) => pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('DNA da Gente · documento confidencial',
                  style: pw.TextStyle(font: font, fontSize: 8, color: _cinza)),
              pw.Text('${ctx.pageNumber}/${ctx.pagesCount}',
                  style: pw.TextStyle(font: font, fontSize: 8, color: _cinza)),
            ]),
        build: (ctx) => [
          pw.Container(
            padding: const pw.EdgeInsets.all(16),
            decoration: pw.BoxDecoration(
                color: _laranja, borderRadius: pw.BorderRadius.circular(10)),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text('DNA da Gente',
                  style: pw.TextStyle(
                      font: bold, fontSize: 18, color: PdfColors.white)),
              pw.SizedBox(height: 6),
              pw.Text(nome,
                  style: pw.TextStyle(
                      font: bold, fontSize: 13, color: PdfColors.white)),
              pw.Text(
                  [
                    '${colab['cargo'] ?? ''}',
                    '${colab['setor'] ?? ''}'
                  ].where((s) => s.isNotEmpty).join(' · '),
                  style: pw.TextStyle(
                      font: font, fontSize: 9.5, color: PdfColors.white)),
              if (_data(dados['concluido_em']).isNotEmpty)
                pw.Text('Concluído em ${_data(dados['concluido_em'])}',
                    style: pw.TextStyle(
                        font: font, fontSize: 9.5, color: PdfColors.white)),
            ]),
          ),
          if (pred != null) ...[
            pw.SizedBox(height: 14),
            perfilBox(pred, 'Perfil predominante'),
          ],
          for (final s in secs) ...[
            pw.SizedBox(height: 10),
            perfilBox(s, 'Perfil secundário', completo: false),
          ],
          if (perfis.isNotEmpty) ...[
            titulo('Perfis em números'),
            for (final p in perfis)
              pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 5),
                child: pw.Row(children: [
                  pw.SizedBox(
                      width: 110,
                      child: pw.Text('${p['nome']}',
                          style: pw.TextStyle(font: font, fontSize: 9.5))),
                  barra(((p['pct'] as num?) ?? 0).toDouble(), _cor(p['cor'])),
                  pw.SizedBox(width: 8),
                  pw.Text('${(p['pct'] as num?)?.toInt() ?? 0}%',
                      style: pw.TextStyle(font: bold, fontSize: 9.5)),
                ]),
              ),
          ],
          if (dims.isNotEmpty) ...[
            titulo('Como você vive os valores da Pole'),
            for (final d in dims) cartaoNivel(d),
          ],
          if (comps.isNotEmpty) ...[
            titulo('Competências'),
            for (final c in comps) cartaoNivel(c),
          ],
          pw.SizedBox(height: 10),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
                color: const PdfColor.fromInt(0xFFFFF7ED),
                borderRadius: pw.BorderRadius.circular(8)),
            child: pw.Text('${dados['aviso'] ?? ''}',
                style: pw.TextStyle(
                    font: italic, fontSize: 8.5, lineSpacing: 2)),
          ),
        ],
      ),
    );

    final arquivo = 'dna_da_gente_${nome.trim().replaceAll(RegExp(r'\s+'), '_').toLowerCase()}.pdf';
    await Printing.sharePdf(bytes: await pdf.save(), filename: arquivo);
  }
}
