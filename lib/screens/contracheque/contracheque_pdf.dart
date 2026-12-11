import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../models/colaborador_model.dart';

/// 1234.5 -> "1.234,50"
String formatarValorFolha(num v) {
  final negativo = v < 0;
  final partes = v.abs().toStringAsFixed(2).split('.');
  final inteiro = partes[0].replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]}.');
  return '${negativo ? '-' : ''}$inteiro,${partes[1]}';
}

String _dataBr(String? iso) {
  if (iso == null || iso.length < 10) return '';
  final p = iso.substring(0, 10).split('-');
  return p.length == 3 ? '${p[2]}/${p[1]}/${p[0]}' : iso;
}

String _semAcento(String s) {
  const de = 'ÁÀÂÃÄáàâãäÉÈÊËéèêëÍÌÎÏíìîïÓÒÔÕÖóòôõöÚÙÛÜúùûüÇç';
  const para = 'AAAAAaaaaaEEEEeeeeIIIIiiiiOOOOOoooooUUUUuuuuCc';
  var r = s;
  for (var i = 0; i < de.length; i++) {
    r = r.replaceAll(de[i], para[i]);
  }
  return r;
}

const _meses = [
  'Janeiro', 'Fevereiro', 'Março', 'Abril', 'Maio', 'Junho',
  'Julho', 'Agosto', 'Setembro', 'Outubro', 'Novembro', 'Dezembro',
];

String _txt(dynamic v) => (v == null) ? '' : v.toString().trim();

String _valorOuVazio(Map<String, dynamic>? m, String chave) =>
    m == null || m[chave] == null ? '' : formatarValorFolha(m[chave] as num);

/// PDF do contracheque no mesmo desenho do demonstrativo de pagamento da folha
/// (cabeçalho com dados do colaborador, eventos e bases/totais). Os dados de
/// endereço, documentos e banco vêm da folha (`resumo`); função, admissão e
/// CPF vêm do cadastro. Abre a folha de compartilhar do celular (salvar, enviar, imprimir).
Future<void> compartilharContrachequePdf({
  required Map<String, dynamic> folha,
  required String nomePeriodo,
  required int mes,
  required int ano,
  required String matricula,
  ColaboradorModel? colab,
  bool previa = false,
}) async {
  const borda = PdfColor.fromInt(0xFF222222);
  const fundoCab = PdfColor.fromInt(0xFFD9D9D9);
  const cinza = PdfColor.fromInt(0xFF666666);

  final doc = pw.Document();

  pw.MemoryImage? logo;
  try {
    final bytes = await rootBundle.load('assets/logo_pole_trim.png');
    logo = pw.MemoryImage(bytes.buffer.asUint8List());
  } catch (_) {}

  final eventos = (folha['eventos'] as List).cast<Map<String, dynamic>>();
  final resumo = folha['resumo'] as Map<String, dynamic>?;
  final filial = folha['filial'] as Map<String, dynamic>?;
  final totalProventos = (folha['totalProventos'] as num).toDouble();
  final totalDescontos = (folha['totalDescontos'] as num).toDouble();
  final liquido = (folha['liquido'] as num).toDouble();
  final pensao = (folha['pensao'] as num?)?.toDouble() ?? 0;

  final cidade = _txt(resumo?['cidade']);
  var razao = _txt(filial?['razao_social_filial'] ?? filial?['razao_social_empresa']);
  // O demonstrativo do RH mostra "RAZÃO SOCIAL - CIDADE" (sem acento).
  if (razao.isNotEmpty && cidade.isNotEmpty && !razao.contains(' - ')) {
    razao = '$razao - ${_semAcento(cidade).toUpperCase()}';
  }
  final cnpj = _txt(filial?['cnpj_filial'] ?? filial?['cnpj_empresa']);

  final endereco = [
    _txt(resumo?['endereco']),
    _txt(resumo?['numero_endereco']),
  ].where((e) => e.isNotEmpty).join(', ');
  final agencia = [
    _txt(resumo?['nome_agencia']),
    _txt(resumo?['cod_agencia']),
  ].where((e) => e.isNotEmpty).join(' - ');
  final salCalculo = _valorOuVazio(resumo, 'sal_calculo');

  // Uma linha de campos com bordas (rótulo em negrito em cima, valor embaixo).
  pw.Widget linha(List<({int flex, String rotulo, String valor, bool direita})> campos) =>
      pw.Container(
        decoration: const pw.BoxDecoration(
            border: pw.Border(
                left: pw.BorderSide(color: borda),
                right: pw.BorderSide(color: borda),
                bottom: pw.BorderSide(color: borda))),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          for (final c in campos)
            pw.Expanded(
              flex: c.flex,
              child: pw.Padding(
                padding: const pw.EdgeInsets.fromLTRB(5, 3, 5, 3),
                child: pw.Column(
                  crossAxisAlignment:
                      c.direita ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(c.rotulo,
                        style: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold)),
                    pw.SizedBox(height: 2),
                    pw.Text(c.valor, style: const pw.TextStyle(fontSize: 9)),
                  ],
                ),
              ),
            ),
        ]),
      );

  ({int flex, String rotulo, String valor, bool direita}) c(
          int flex, String rotulo, String valor, {bool direita = false}) =>
      (flex: flex, rotulo: rotulo, valor: valor, direita: direita);

  pw.Widget celulaTotal(String rotulo, String valor, {bool destaque = false}) =>
      pw.Expanded(
        child: pw.Container(
          color: destaque ? fundoCab : null,
          padding: const pw.EdgeInsets.fromLTRB(6, 4, 6, 4),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(rotulo,
                  style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 3),
              pw.Align(
                  alignment: pw.Alignment.centerRight,
                  child: pw.Text(valor, style: const pw.TextStyle(fontSize: 10))),
            ],
          ),
        ),
      );

  pw.Widget celulaEvento(String t,
          {bool direita = false, bool negrito = false, bool cabecalho = false}) =>
      pw.Padding(
        padding: const pw.EdgeInsets.fromLTRB(4, 3, 4, 3),
        child: pw.Text(t,
            textAlign: direita ? pw.TextAlign.right : pw.TextAlign.left,
            style: pw.TextStyle(
                fontSize: cabecalho ? 8.5 : 9,
                fontWeight: negrito ? pw.FontWeight.bold : pw.FontWeight.normal)),
      );

  final tituloDoc = nomePeriodo == 'Folha Mensal'
      ? 'DEMONSTRATIVO DE PAGAMENTO MENSAL'
      : 'DEMONSTRATIVO DE PAGAMENTO - ${nomePeriodo.toUpperCase()}';
  final tituloFinal = previa ? '$tituloDoc - PRÉVIA' : tituloDoc;

  doc.addPage(
    pw.MultiPage(
      pageTheme: pw.PageTheme(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        // Prévia: marca d'água grande na diagonal em todas as páginas.
        buildBackground: previa
            ? (_) => pw.FullPage(
                  ignoreMargins: true,
                  child: pw.Center(
                    child: pw.Transform.rotate(
                      angle: 0.6,
                      child: pw.Opacity(
                        opacity: 0.14,
                        child: pw.Text('PREVIA',
                            style: pw.TextStyle(fontSize: 130, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700)),
                      ),
                    ),
                  ),
                )
            : null,
      ),
      build: (_) => [
        // Cabeçalho
        pw.Container(
          decoration: pw.BoxDecoration(border: pw.Border.all(color: borda)),
          padding: const pw.EdgeInsets.all(8),
          child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
            if (logo != null) pw.SizedBox(height: 44, child: pw.Image(logo)),
            pw.SizedBox(width: 10),
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 6),
              child: pw.Text(tituloFinal, style: const pw.TextStyle(fontSize: 10)),
            ),
          ]),
        ),
        linha([c(5, 'Razão Social', razao), c(2, 'CNPJ', cnpj, direita: true)]),
        linha([
          c(1, 'Matrícula', matricula.padLeft(8, '0')),
          c(5, 'Nome', _txt(colab?.nome)),
        ]),
        linha([
          c(3, 'Função', colab == null || colab.cargo == null || colab.cargo == '—' ? '' : colab.cargo!),
          c(2, 'Data de Admissão', _dataBr(colab?.dataAdmissao)),
          c(3, 'Endereço', endereco),
        ]),
        linha([
          c(4, 'Bairro', _txt(resumo?['bairro'])),
          c(3, 'Cidade', cidade),
          c(2, 'CEP', _txt(resumo?['cep'])),
          c(1, 'UF', _txt(resumo?['uf'])),
        ]),
        linha([
          c(3, 'PIS', _txt(resumo?['pis'])),
          c(3, 'CPF', _txt(colab?.cpf)),
          c(3, 'Identidade', _txt(resumo?['rg'])),
          c(3, 'Competência', '${_meses[mes - 1]}/$ano'),
          c(3, 'Dep. Sal. Família', _txt(resumo?['dep_sal_familia'])),
          c(2, 'Dep. IRRF', _txt(resumo?['dep_irrf'])),
        ]),
        linha([
          c(2, 'Sal. do Cálculo', salCalculo),
          c(2, 'Data Pagto', _dataBr(_txt(resumo?['data_pagamento']))),
          c(4, 'Banco', _txt(resumo?['nome_banco'])),
          c(3, 'Agência', agencia),
          c(2, 'Conta', _txt(resumo?['conta_bancaria'])),
        ]),
        pw.SizedBox(height: 8),

        // Eventos (a área mantém uma altura mínima, como no demonstrativo do RH)
        pw.Container(
          constraints: const pw.BoxConstraints(minHeight: 300),
          child: pw.Table(
            columnWidths: {
              0: const pw.FixedColumnWidth(44),
              1: const pw.FlexColumnWidth(),
              2: const pw.FixedColumnWidth(60),
              3: const pw.FixedColumnWidth(82),
              4: const pw.FixedColumnWidth(82),
            },
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: fundoCab),
                children: [
                  celulaEvento('Código', cabecalho: true),
                  celulaEvento('Descrição', cabecalho: true),
                  celulaEvento('Referência', direita: true, cabecalho: true),
                  celulaEvento('Provento', direita: true, cabecalho: true),
                  celulaEvento('Desconto', direita: true, cabecalho: true),
                ],
              ),
              for (final e in eventos)
                pw.TableRow(children: [
                  celulaEvento('${e['codigo']}'),
                  celulaEvento('${e['descricao']}'),
                  celulaEvento(
                      e['referencia'] == null ? '' : formatarValorFolha(e['referencia'] as num),
                      direita: true),
                  celulaEvento(
                      e['tipo'] == 'Provento' ? formatarValorFolha(e['valor'] as num) : '',
                      direita: true),
                  celulaEvento(
                      e['tipo'] == 'Desconto' ? formatarValorFolha(e['valor'] as num) : '',
                      direita: true),
                ]),
            ],
          ),
        ),
        pw.SizedBox(height: 8),

        // Bases e totais
        pw.Container(
          decoration: pw.BoxDecoration(border: pw.Border.all(color: borda)),
          child: pw.Column(children: [
            pw.Row(children: [
              celulaTotal('Base para FGTS', _valorOuVazio(resumo, 'base_fgts')),
              celulaTotal('FGTS do Mês', _valorOuVazio(resumo, 'fgts_mes')),
              celulaTotal('Total de Proventos', formatarValorFolha(totalProventos)),
            ]),
            pw.Divider(height: 0, color: borda, thickness: 0.6),
            pw.Row(children: [
              celulaTotal('Base Cálc. IRRF (bruta)', _valorOuVazio(resumo, 'base_irrf')),
              celulaTotal('Pensão Alimentícia Judicial',
                  resumo == null ? '' : formatarValorFolha(pensao)),
              celulaTotal('Total de Descontos', formatarValorFolha(totalDescontos)),
            ]),
            pw.Divider(height: 0, color: borda, thickness: 0.6),
            pw.Row(children: [
              celulaTotal('Sal. Contribuição. INSS', _valorOuVazio(resumo, 'base_inss')),
              celulaTotal('Base IR PLR Anual', _valorOuVazio(resumo, 'base_irpl_anual')),
              celulaTotal('Líquido a Receber', formatarValorFolha(liquido), destaque: true),
            ]),
          ]),
        ),
        pw.SizedBox(height: 8),
        pw.Text('Documento gerado pelo Gente Pole.',
            style: const pw.TextStyle(fontSize: 7.5, color: cinza)),
      ],
    ),
  );

  final bytes = await doc.save();
  final nome = (colab?.nome ?? matricula)
      .trim()
      .toUpperCase()
      .replaceAll(RegExp(r'[^A-Z0-9]+'), '_');
  await Printing.sharePdf(
    bytes: bytes,
    filename: 'contracheque_${nome}_$ano${mes.toString().padLeft(2, '0')}.pdf',
  );
}
