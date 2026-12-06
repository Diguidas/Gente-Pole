import 'dart:typed_data';
import 'package:excel/excel.dart' hide Border, BorderStyle;
import 'package:file_picker/file_picker.dart';

/// Porta de `pedido_valor_planilha.dart` do gentepole_admin: modelo e leitura da planilha de
/// KPI / Apontamento de Benefícios (colunas MATRÍCULA e uma por valor).

String _txt(Data? d) {
  final v = d?.value;
  if (v == null) return '';
  if (v is TextCellValue) return v.value.toString().trim();
  if (v is IntCellValue) return '${v.value}';
  if (v is DoubleCellValue) {
    final n = v.value;
    return n == n.roundToDouble() ? '${n.toInt()}' : '$n';
  }
  return v.toString().trim();
}

String _semAcento(String s) => s
    .toLowerCase()
    .replaceAll(RegExp('[áàâã]'), 'a')
    .replaceAll(RegExp('[éê]'), 'e')
    .replaceAll('í', 'i')
    .replaceAll(RegExp('[óôõ]'), 'o')
    .replaceAll('ú', 'u')
    .replaceAll('ç', 'c')
    .trim();

/// Matrícula comparável: só dígitos, sem zeros à esquerda.
String chaveMatricula(String m) {
  final d = m.replaceAll(RegExp(r'\D'), '');
  return d.replaceFirst(RegExp(r'^0+'), '');
}

/// Gera a planilha modelo (MATRÍCULA + uma coluna por valor) e deixa a pessoa salvar/compartilhar.
/// Devolve true se salvou.
Future<bool> salvarModeloPedidoValor({
  required List<String> colunasValor,
  required String nomeArquivo,
}) async {
  final excel = Excel.createExcel();
  final aba = excel['Modelo'];
  excel.delete('Sheet1');
  aba.appendRow([
    TextCellValue('MATRÍCULA'),
    for (final c in colunasValor) TextCellValue(c.toUpperCase()),
  ]);
  final bytes = excel.encode();
  if (bytes == null) return false;
  final caminho = await FilePicker.platform.saveFile(
    dialogTitle: 'Salvar planilha modelo',
    fileName: nomeArquivo,
    bytes: Uint8List.fromList(bytes),
    type: FileType.custom,
    allowedExtensions: ['xlsx'],
  );
  return caminho != null;
}

/// Lê a planilha preenchida: {chaveMatricula: {coluna: texto}} só com as colunas pedidas
/// (cabeçalho sem acento/caixa). [erro] vem preenchido se faltar a coluna MATRÍCULA.
({Map<String, Map<String, String>> linhas, String? erro}) lerPedidoValor(
    Uint8List bytes, List<String> colunasValor) {
  final Excel excel;
  try {
    excel = Excel.decodeBytes(bytes);
  } catch (_) {
    return (
      linhas: <String, Map<String, String>>{},
      erro: 'Não consegui abrir o arquivo. Use .xlsx.'
    );
  }
  for (final aba in excel.tables.values) {
    final rows = aba.rows;
    for (var h = 0; h < rows.length && h < 6; h++) {
      final cab = rows[h].map((c) => _semAcento(_txt(c))).toList();
      final iMat = cab.indexOf('matricula');
      if (iMat < 0) continue;
      final idx = <String, int>{
        for (final c in colunasValor)
          if (cab.indexOf(_semAcento(c)) >= 0) c: cab.indexOf(_semAcento(c)),
      };
      if (idx.isEmpty) {
        return (
          linhas: <String, Map<String, String>>{},
          erro:
              'Não achei as colunas ${colunasValor.map((c) => c.toUpperCase()).join(', ')}.'
        );
      }
      final out = <String, Map<String, String>>{};
      for (var i = h + 1; i < rows.length; i++) {
        final r = rows[i];
        final mat = iMat < r.length ? chaveMatricula(_txt(r[iMat])) : '';
        if (mat.isEmpty) continue;
        out[mat] = {
          for (final e in idx.entries) e.key: e.value < r.length ? _txt(r[e.value]) : ''
        };
      }
      return (linhas: out, erro: null);
    }
  }
  return (
    linhas: <String, Map<String, String>>{},
    erro: 'Não achei a coluna MATRÍCULA na planilha.'
  );
}
