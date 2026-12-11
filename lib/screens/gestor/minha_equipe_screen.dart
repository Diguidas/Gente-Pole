import 'package:gentepole/core/nome_foto.dart';
import 'dart:io';
import 'package:excel/excel.dart' hide Border, BorderStyle, Sheet;
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/app_theme.dart';
import '../../models/colaborador_model.dart';
import '../../services/api_service.dart';
import 'ponto_batidas_dialog.dart';

class MinhaEquipeScreen extends StatefulWidget {
  const MinhaEquipeScreen({super.key});

  @override
  State<MinhaEquipeScreen> createState() => _MinhaEquipeScreenState();
}

class _MinhaEquipeScreenState extends State<MinhaEquipeScreen> {
  final _api = ApiService();
  late Future<List<ColaboradorModel>> _futureEquipe;
  final _buscaCtrl = TextEditingController();
  String _busca = '';
  List<Map<String, dynamic>> _hierarquiaSetores = [];
  List<String> _setoresAcesso = [];
  // Situação no RM (Ativo, Férias, Afastado...) por colaborador, e o filtro escolhido.
  Map<int, String> _situacoes = {};
  String? _filtroSituacao; // null = todas
  // Padrão de acesso e humor médio (7 dias) por colaborador, igual ao painel web.
  Map<int, Map<String, dynamic>> _engajamento = {};

  static const _padroesAcesso = <String, ({String rotulo, Color cor})>{
    'constante': (rotulo: 'Acesso constante', cor: Color(0xFF16A34A)),
    'alternado': (rotulo: 'Acesso alternado', cor: Color(0xFFD97706)),
    'uma_vez': (rotulo: 'Acessou só uma vez', cor: Color(0xFF7C3AED)),
    'parou': (rotulo: 'Parou de acessar', cor: Color(0xFFEA580C)),
    'nunca': (rotulo: 'Nunca acessou', cor: Color(0xFFDC2626)),
  };

  Widget _miniTag(String texto, Color cor) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: cor.withOpacity(0.12),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(texto,
            style: GoogleFonts.poppins(
                fontSize: 10.5, fontWeight: FontWeight.w600, color: cor)),
      );

  /// Tags de padrão de acesso e humor médio dos últimos 7 dias.
  Widget _tagsEngajamento(int id) {
    final e = _engajamento[id];
    if (e == null) return const SizedBox.shrink();
    final p = _padroesAcesso['${e['padrao']}'];
    final q = (e['humor_qtd'] as num?)?.toInt() ?? 0;
    final humor = q == 0 ? null : ((e['humor_soma'] as num?) ?? 0) / q;
    final corHumor = humor == null
        ? AppColors.cinzaTexto
        : humor >= 4
            ? const Color(0xFF16A34A)
            : humor >= 3
                ? const Color(0xFFD97706)
                : const Color(0xFFDC2626);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(spacing: 5, runSpacing: 3, children: [
        if (p != null) _miniTag(p.rotulo, p.cor),
        _miniTag(
            humor == null
                ? 'Humor 7d: sem registro'
                : 'Humor 7d: ${humor.toStringAsFixed(1)}',
            corHumor),
      ]),
    );
  }

  /// Verde = ativo; vermelho = demitido/rescisão; laranja = afastamentos e demais.
  Color _corSituacao(String desc) {
    final d = desc.toLowerCase();
    if (d.contains('ativ')) return const Color(0xFF16A34A);
    if (d.contains('demit') || d.contains('rescis')) return const Color(0xFFDC2626);
    return const Color(0xFFD97706);
  }

  Widget _tagSituacao(String desc) {
    final cor = _corSituacao(desc);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: cor.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(desc,
          style: GoogleFonts.poppins(
              fontSize: 10.5, fontWeight: FontWeight.w600, color: cor)),
    );
  }

  /// Busca a situação de cada pessoa da equipe (falha = só não mostra).
  Future<void> _carregarSituacoes(List<ColaboradorModel> equipe) async {
    try {
      final ids = [for (final c in equipe) c.id];
      final mapa = <int, String>{};
      for (var i = 0; i < ids.length; i += 200) {
        final fatia = ids.sublist(i, i + 200 > ids.length ? ids.length : i + 200);
        final res = await Supabase.instance.client
            .from('colaboradores')
            .select('id, situacao_descricao')
            .inFilter('id', fatia);
        for (final r in res as List) {
          final s = '${r['situacao_descricao'] ?? ''}'.trim();
          if (s.isNotEmpty) mapa[(r['id'] as num).toInt()] = s;
        }
      }
      _situacoes = mapa;
    } catch (_) {
      _situacoes = {};
    }
  }

  /// Chips de situação com contagem (Todas, Ativo, Férias...).
  Widget _filtroSituacaoChips(List<ColaboradorModel> equipe) {
    final contagem = <String, int>{};
    for (final c in equipe) {
      final s = _situacoes[c.id];
      if (s != null) contagem[s] = (contagem[s] ?? 0) + 1;
    }
    if (contagem.isEmpty) return const SizedBox.shrink();
    final nomes = contagem.keys.toList()..sort();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Wrap(spacing: 8, runSpacing: 6, children: [
        ChoiceChip(
          label: Text('Todas (${equipe.length})',
              style: GoogleFonts.poppins(fontSize: 12)),
          selected: _filtroSituacao == null,
          onSelected: (_) => setState(() => _filtroSituacao = null),
        ),
        for (final s in nomes)
          ChoiceChip(
            label: Text('$s (${contagem[s]})',
                style: GoogleFonts.poppins(fontSize: 12)),
            selected: _filtroSituacao == s,
            onSelected: (v) => setState(() => _filtroSituacao = v ? s : null),
          ),
      ]),
    );
  }

  String _dataBr(String? iso) {
    final d = DateTime.tryParse(iso ?? '');
    if (d == null) return '';
    String p(int n) => n.toString().padLeft(2, '0');
    return '${p(d.day)}/${p(d.month)}/${d.year}';
  }

  /// Gera o Excel da equipe (respeitando a busca/filtro) e abre o compartilhar.
  Future<void> _baixarExcel(List<ColaboradorModel> equipe) async {
    final lista = [...equipe]..sort((a, b) {
        final c = (a.setor ?? '').toLowerCase().compareTo((b.setor ?? '').toLowerCase());
        return c != 0 ? c : a.nome.toLowerCase().compareTo(b.nome.toLowerCase());
      });
    if (lista.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Não há colaboradores para baixar.',
              style: GoogleFonts.poppins())));
      return;
    }
    try {
      final ids = [for (final c in lista) c.id];
      final horarios = <int, String>{};
      final emails = <int, String>{};
      final client = Supabase.instance.client;
      for (var i = 0; i < ids.length; i += 200) {
        final fatia = ids.sublist(i, i + 200 > ids.length ? ids.length : i + 200);
        try {
          final res = await client
              .from('colaboradores')
              .select('id, horario_trabalho')
              .inFilter('id', fatia);
          for (final r in res as List) {
            horarios[(r['id'] as num).toInt()] = '${r['horario_trabalho'] ?? ''}';
          }
        } catch (_) {}
        try {
          final r = await client.rpc('app_contato_de', params: {'p_ids': fatia}) as List;
          for (final x in r) {
            final id = (x['id'] ?? x['colaborador_id']) as num?;
            if (id != null) emails[id.toInt()] = '${x['email'] ?? ''}';
          }
        } catch (_) {}
      }

      final excel = Excel.createExcel();
      final sheet = excel['Minha equipe'];
      excel.delete('Sheet1');
      const cabecalhos = [
        'Matrícula', 'Nome', 'Cargo', 'Setor', 'Data de admissão', 'Data de nascimento',
        'Horário de trabalho', 'E-mail', 'Padrão de acesso', 'Humor médio (7 dias)', 'Situação',
      ];
      final estilo = CellStyle(bold: true);
      for (var c = 0; c < cabecalhos.length; c++) {
        final cel = sheet.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0));
        cel.value = TextCellValue(cabecalhos[c]);
        cel.cellStyle = estilo;
      }
      for (var i = 0; i < lista.length; i++) {
        final colab = lista[i];
        final e = _engajamento[colab.id];
        final q = (e?['humor_qtd'] as num?)?.toInt() ?? 0;
        final humor =
            q == 0 ? '' : (((e?['humor_soma'] as num?) ?? 0) / q).toStringAsFixed(1);
        final valores = <String>[
          colab.matricula,
          colab.nome,
          colab.cargo ?? '',
          colab.setor ?? '',
          _dataBr(colab.dataAdmissao),
          _dataBr(colab.dataNascimento),
          horarios[colab.id] ?? '',
          emails[colab.id] ?? '',
          e == null ? '' : (_padroesAcesso['${e['padrao']}']?.rotulo ?? ''),
          humor,
          _situacoes[colab.id] ?? '',
        ];
        for (var c = 0; c < valores.length; c++) {
          sheet
              .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: i + 1))
              .value = TextCellValue(valores[c]);
        }
      }
      for (var c = 0; c < cabecalhos.length; c++) {
        sheet.setColumnWidth(c, c == 1 || c == 2 || c == 3 || c == 6 || c == 7 ? 34 : 18);
      }
      final bytes = excel.encode();
      if (bytes == null) return;
      final hoje = DateTime.now();
      String p(int n) => n.toString().padLeft(2, '0');
      final nomeArquivo =
          'minha_equipe_${hoje.year}-${p(hoje.month)}-${p(hoje.day)}.xlsx';
      final dir = await getTemporaryDirectory();
      final arq = File('${dir.path}/$nomeArquivo');
      await arq.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(ShareParams(
        files: [
          XFile(arq.path,
              mimeType:
                  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')
        ],
        subject: nomeArquivo,
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Erro ao gerar o Excel: $e', style: GoogleFonts.poppins())));
    }
  }

  @override
  void initState() {
    super.initState();
    _futureEquipe = _carregarEquipe();
    _buscaCtrl.addListener(() => setState(() => _busca = _buscaCtrl.text));
  }

  @override
  void dispose() {
    _buscaCtrl.dispose();
    super.dispose();
  }

  /// Carrega a equipe com as mesmas mensagens de erro do web.
  Future<List<ColaboradorModel>> _carregarEquipe() async {
    if (_api.colaboradorAtual == null) {
      throw 'Perfil de colaborador não encontrado.';
    }
    try {
      final setores = await _api.buscarSetoresEfetivosDoGestor();
      if (setores.isEmpty) throw 'Nenhum setor associado a este gestor.';
      _setoresAcesso = setores;
      final equipe = await _api.buscarMinhaEquipeVisao();
      await _carregarSituacoes(equipe);
      try {
        _engajamento = await _api.buscarEngajamentoEquipe(
            ids: [for (final c in equipe) c.id], dias: 7);
      } catch (_) {/* só não mostra as tags */}
      try {
        _hierarquiaSetores = await _api.listarHierarquiaDosSetores(setores);
      } catch (_) {/* sem lideranças: só a lista de colaboradores */}
      return equipe;
    } catch (e) {
      if (e is String) rethrow;
      throw 'Erro ao carregar equipe: $e';
    }
  }

  void _recarregar() {
    setState(() => _futureEquipe = _carregarEquipe());
  }

  List<ColaboradorModel> _filtrar(List<ColaboradorModel> equipe) {
    final q = _busca.trim().toLowerCase();
    var lista = equipe;
    if (q.isNotEmpty) {
      lista = lista.where((c) {
        final nome = c.nome.toLowerCase();
        final cargo = (c.cargo ?? '').toLowerCase();
        final matricula = c.matricula.toLowerCase();
        return nome.contains(q) || cargo.contains(q) || matricula.contains(q);
      }).toList();
    }
    if (_filtroSituacao != null) {
      lista = lista.where((c) => _situacoes[c.id] == _filtroSituacao).toList();
    }
    final ordenada = [...lista];
    ordenada.sort((a, b) {
      final diasA = _diasParaAniversario(a.dataNascimento);
      final diasB = _diasParaAniversario(b.dataNascimento);
      // Quem ainda vai fazer aniversário (dias >= 0) vem primeiro, do mais
      // próximo pro mais distante; quem já passou fica depois, em ordem
      // alfabética.
      if (diasA != null && diasB != null) return diasA.compareTo(diasB);
      if (diasA != null) return -1;
      if (diasB != null) return 1;
      return a.nome.toLowerCase().compareTo(b.nome.toLowerCase());
    });
    return ordenada;
  }

  /// Dias até o próximo aniversário, ou `null` se já passou este ano
  /// (aniversariante de hoje conta como 0).
  int? _diasParaAniversario(String? dataNascimento) {
    if (dataNascimento == null) return null;
    final nasc = DateTime.tryParse(dataNascimento);
    if (nasc == null) return null;
    final hoje = DateTime.now();
    final hojeSemHora = DateTime(hoje.year, hoje.month, hoje.day);
    var proximo = DateTime(hoje.year, nasc.month, nasc.day);
    if (proximo.isBefore(hojeSemHora)) return null;
    return proximo.difference(hojeSemHora).inDays;
  }

  @override
  Widget build(BuildContext context) {

    return Scaffold(
      body: Stack(
        children: [
          Container(
            height: 220,
            decoration: const BoxDecoration(
              gradient: AppColors.gradientePrincipal,
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 12, 24, 0),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.arrow_back_ios_new_rounded,
                            color: Colors.white, size: 20),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Minha Equipe',
                              style: GoogleFonts.poppins(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Colaboradores do seu setor',
                              style: GoogleFonts.poppins(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.only(top: 24),
                    clipBehavior: Clip.antiAlias,
                    decoration: const BoxDecoration(
                      color: Color(0xFFF8F9FC),
                      borderRadius:
                          BorderRadius.vertical(top: Radius.circular(28)),
                    ),
                    child: FutureBuilder<List<ColaboradorModel>>(
                      future: _futureEquipe,
                      builder: (context, snap) {
                        if (snap.connectionState == ConnectionState.waiting) {
                          return const Center(
                            child: CircularProgressIndicator(
                                color: AppColors.magenta),
                          );
                        }

                        if (snap.hasError) {
                          return Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.error_outline,
                                      size: 48, color: AppColors.cinzaTexto),
                                  const SizedBox(height: 12),
                                  Text(
                                    '${snap.error}',
                                    textAlign: TextAlign.center,
                                    style: GoogleFonts.poppins(
                                        color: AppColors.cinzaTexto),
                                  ),
                                  const SizedBox(height: 16),
                                  ElevatedButton(
                                    onPressed: _recarregar,
                                    style: ElevatedButton.styleFrom(
                                        backgroundColor: AppColors.laranja),
                                    child: Text('Tentar novamente',
                                        style: GoogleFonts.poppins(
                                            color: Colors.white)),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }

                        final equipeCompleta = snap.data ?? [];
                        final equipe = _filtrar(equipeCompleta);

                        if (equipeCompleta.isEmpty) {
                          return Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.group_outlined,
                                    size: 56, color: AppColors.cinzaTexto),
                                const SizedBox(height: 16),
                                Text(
                                  'Nenhum colaborador encontrado',
                                  style: GoogleFonts.poppins(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.dark,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Nenhum colaborador no seu setor.',
                                  style: GoogleFonts.poppins(
                                      fontSize: 13,
                                      color: AppColors.cinzaTexto),
                                ),
                              ],
                            ),
                          );
                        }

                        return RefreshIndicator(
                          color: AppColors.magenta,
                          onRefresh: () async {
                            _recarregar();
                          },
                          child: ListView(
                            padding:
                                const EdgeInsets.fromLTRB(16, 20, 16, 32),
                            children: [
                              TextField(
                                controller: _buscaCtrl,
                                style: GoogleFonts.poppins(fontSize: 13),
                                decoration: InputDecoration(
                                  hintText:
                                      'Buscar por nome, cargo ou matrícula...',
                                  hintStyle: GoogleFonts.poppins(
                                      fontSize: 13,
                                      color: AppColors.cinzaTexto),
                                  prefixIcon: const Icon(Icons.search_rounded,
                                      size: 20),
                                  suffixIcon: _busca.isEmpty
                                      ? null
                                      : IconButton(
                                          icon: const Icon(
                                              Icons.close_rounded,
                                              size: 18),
                                          onPressed: () =>
                                              _buscaCtrl.clear(),
                                        ),
                                  filled: true,
                                  fillColor: Colors.white,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: BorderSide.none,
                                  ),
                                  contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 16, vertical: 12),
                                ),
                              ),
                              _filtroSituacaoChips(equipeCompleta),
                              const SizedBox(height: 8),
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton.icon(
                                  onPressed: () => _baixarExcel(equipe),
                                  icon: const Icon(Icons.download_rounded, size: 18),
                                  label: Text('Baixar Excel',
                                      style: GoogleFonts.poppins(fontSize: 12.5)),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '${equipe.length} colaborador${equipe.length == 1 ? '' : 'es'}',
                                style: GoogleFonts.poppins(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.cinzaTexto,
                                ),
                              ),
                              const SizedBox(height: 12),
                              if (equipe.isEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 24),
                                  child: Center(
                                    child: Text(
                                      'Nenhum colaborador encontrado.',
                                      style: GoogleFonts.poppins(
                                          color: AppColors.cinzaTexto),
                                    ),
                                  ),
                                )
                              else
                                ..._cardsPorSetor(equipe),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _textoAniversario(int dias) {
    if (dias == 0) return 'Aniversário hoje!';
    if (dias == 1) return 'Aniversário amanhã';
    return 'Faltam $dias dias p/ aniversário';
  }

  static const _rotuloNivel = {
    'gerente_geral': 'Gerente Geral',
    'gestor': 'Gestor',
    'coordenador': 'Coordenador',
    'supervisor': 'Supervisor',
    'encarregado': 'Encarregado',
    'lider': 'Líder',
  };

  /// Lideranças do setor que estão abaixo de mim (chips nível: nome).
  Widget _liderancasDoSetor(String setor, Set<int> idsEquipe) {
    final itens = _hierarquiaSetores
        .where((h) =>
            h['setor'] == setor &&
            h['colaboradores'] is Map &&
            idsEquipe.contains((h['colaborador_id'] as num?)?.toInt()))
        .toList();
    if (itens.isEmpty) return const SizedBox.shrink();
    const ordem = [
      'gerente_geral', 'gestor', 'coordenador', 'supervisor', 'encarregado', 'lider'
    ];
    itens.sort((a, b) => ordem
        .indexOf(a['nivel'] as String)
        .compareTo(ordem.indexOf(b['nivel'] as String)));
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Lideranças abaixo de você',
                style: GoogleFonts.poppins(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.cinzaTexto)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 6, children: [
              for (final h in itens)
                Chip(
                  backgroundColor: AppColors.laranja.withOpacity(0.08),
                  side: BorderSide.none,
                  label: Text(
                      '${_rotuloNivel[h['nivel']] ?? h['nivel']}: ${(h['colaboradores'] as Map)['nome']}',
                      style: GoogleFonts.poppins(fontSize: 11)),
                ),
            ]),
          ],
        ),
      ),
    );
  }

  /// Quem lidera mais de um setor vê a equipe agrupada por setor (expansível,
  /// com as lideranças abaixo dele); com um setor só, a lista segue corrida.
  List<Widget> _cardsPorSetor(List<ColaboradorModel> equipe) {
    final grupos = <String, List<ColaboradorModel>>{};
    for (final c in equipe) {
      final s = (c.setor ?? '').trim();
      grupos.putIfAbsent(s.isEmpty ? 'Sem setor' : s, () => []).add(c);
    }
    // Setores com acesso mas sem ninguém na cadeia também aparecem (vazios).
    if (_busca.trim().isEmpty) {
      for (final s in _setoresAcesso) {
        grupos.putIfAbsent(s, () => []);
      }
    }
    if (grupos.length <= 1) return equipe.map(_cardColaborador).toList();
    final nomes = grupos.keys.toList()..sort();
    final buscando = _busca.trim().isNotEmpty;
    final idsEquipe = {for (final c in equipe) c.id};
    return [
      for (final setor in nomes)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          // Material (não Container com cor): o ListTile do ExpansionTile
          // pinta fundo e splash no Material mais próximo.
          child: Material(
            color: Colors.white,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: Color(0xFFE2E8F0)),
            ),
            child: Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                // ValueKey (nunca PageStorageKey: colide com a rolagem interna).
                key: ValueKey('equipe_$setor$buscando'),
                initiallyExpanded: buscando,
                tilePadding: const EdgeInsets.symmetric(horizontal: 16),
                childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                title: Text(setor,
                    style: GoogleFonts.poppins(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.dark)),
                subtitle: Text(
                    grupos[setor]!.isEmpty
                        ? 'Ninguém na sua equipe neste setor'
                        : '${grupos[setor]!.length} ${grupos[setor]!.length == 1 ? 'colaborador' : 'colaboradores'}',
                    style: GoogleFonts.poppins(
                        fontSize: 11, color: AppColors.cinzaTexto)),
                children: [
                  _liderancasDoSetor(setor, idsEquipe),
                  ...grupos[setor]!.map(_cardColaborador),
                ],
              ),
            ),
          ),
        ),
    ];
  }

  Widget _cardColaborador(ColaboradorModel c) {
    final iniciais = c.nome
        .trim()
        .split(' ')
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p[0].toUpperCase())
        .join();
    final dias = _diasParaAniversario(c.dataNascimento);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => showDialog(
        context: context,
        builder: (_) => _DadosColaboradorDialog(
            colaborador: c, situacao: _situacoes[c.id]),
      ),
      child: Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
              color: Color(0x08000000), blurRadius: 8, offset: Offset(0, 2)),
        ],
      ),
      child: Row(
        children: [
          // Avatar
          FotoClicavel(
            url: c.fotoUrl,
            nome: c.nome,
            child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppColors.laranja.withOpacity(0.12),
              shape: BoxShape.circle,
            ),
            child: c.fotoUrl != null
                ? ClipOval(
                    child: Image.network(c.fotoUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            _avatarIniciais(iniciais)),
                  )
                : _avatarIniciais(iniciais),
          ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  c.nome,
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.dark,
                  ),
                ),
                if (c.cargo != null && c.cargo!.isNotEmpty)
                  Text(
                    c.cargo!,
                    style: GoogleFonts.poppins(
                        fontSize: 12, color: AppColors.cinzaTexto),
                  ),
                if (dias != null)
                  Text(
                    _textoAniversario(dias),
                    style: GoogleFonts.poppins(
                      fontSize: 11.5,
                      fontWeight: dias == 0 ? FontWeight.w700 : FontWeight.w500,
                      color: dias == 0 ? AppColors.laranja : AppColors.magenta,
                    ),
                  ),
                if (_situacoes[c.id] != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: _tagSituacao(_situacoes[c.id]!),
                  ),
                _tagsEngajamento(c.id),
              ],
            ),
          ),
          Text(
            c.matricula,
            style: GoogleFonts.poppins(
              fontSize: 11,
              color: AppColors.cinzaTexto,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _avatarIniciais(String iniciais) {
    return Center(
      child: Text(
        iniciais,
        style: GoogleFonts.poppins(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: AppColors.laranja,
        ),
      ),
    );
  }
}

// ─── Dados do colaborador (abre ao tocar no card) ────────────────────────────
//
// Só dados cadastrais e hierarquia. Exames, pesquisas respondidas, SAP e CPF
// ficam de fora de propósito (mesma regra do web).

class _DadosColaboradorDialog extends StatefulWidget {
  final ColaboradorModel colaborador;
  final String? situacao;
  const _DadosColaboradorDialog({required this.colaborador, this.situacao});

  @override
  State<_DadosColaboradorDialog> createState() =>
      _DadosColaboradorDialogState();
}

class _DadosColaboradorDialogState extends State<_DadosColaboradorDialog> {
  List<Map<String, dynamic>> _hierarquia = [];
  Map<String, dynamic>? _extras;

  static const _niveis = {
    'gerente_geral': 'Gerente Geral',
    'gestor': 'Gestor',
    'coordenador': 'Coordenador',
    'supervisor': 'Supervisor',
    'encarregado': 'Encarregado',
    'lider': 'Líder',
  };

  @override
  void initState() {
    super.initState();
    final api = ApiService();
    final id = widget.colaborador.id;
    api.buscarHierarquiaResolvidaDoColaborador(id).then((h) {
      if (mounted) setState(() => _hierarquia = h);
    }).catchError((_) {});
    api.buscarDadosExtrasColaborador(id).then((e) {
      if (mounted) setState(() => _extras = e);
    }).catchError((_) {});
  }

  String _fmt(String? iso) {
    final dt = DateTime.tryParse(iso ?? '');
    if (dt == null) return '—';
    String p(int n) => n.toString().padLeft(2, '0');
    return '${p(dt.day)}/${p(dt.month)}/${dt.year}';
  }

  /// "2 anos e 3 meses" a partir da admissão.
  String? _tempoDeCasa(String? iso) {
    final dt = DateTime.tryParse(iso ?? '');
    if (dt == null) return null;
    final hoje = DateTime.now();
    var meses = (hoje.year - dt.year) * 12 + hoje.month - dt.month;
    if (hoje.day < dt.day) meses--;
    if (meses < 1) return 'menos de 1 mês';
    final anos = meses ~/ 12;
    final resto = meses % 12;
    final partes = [
      if (anos > 0) '$anos ${anos == 1 ? 'ano' : 'anos'}',
      if (resto > 0) '$resto ${resto == 1 ? 'mês' : 'meses'}',
    ];
    return partes.join(' e ');
  }

  Widget _item(String rotulo, String? valor) {
    if (valor == null || valor.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(rotulo,
            style: GoogleFonts.poppins(
                fontSize: 11, color: AppColors.cinzaTexto)),
        SelectableText(valor,
            style: GoogleFonts.poppins(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: AppColors.dark)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.colaborador;
    final nome = c.nome;
    final fotoUrl = c.fotoUrl;
    final iniciais = nome
        .trim()
        .split(' ')
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0].toUpperCase())
        .join();
    final admissao = c.dataAdmissao;
    final tempo = _tempoDeCasa(admissao);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 640),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: AppColors.laranja.withOpacity(0.12),
                  backgroundImage: fotoUrl != null && fotoUrl.isNotEmpty
                      ? NetworkImage(fotoUrl)
                      : null,
                  child: fotoUrl == null || fotoUrl.isEmpty
                      ? Text(iniciais,
                          style: GoogleFonts.poppins(
                              fontWeight: FontWeight.w700,
                              color: AppColors.laranja))
                      : null,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(nome,
                            style: GoogleFonts.poppins(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: AppColors.dark)),
                        Text(c.cargo ?? '',
                            style: GoogleFonts.poppins(
                                fontSize: 12, color: AppColors.cinzaTexto)),
                      ]),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close, size: 20),
                ),
              ]),
              const Divider(height: 28),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _item('Matrícula', c.matricula),
                      _item('Setor', c.setor),
                      _item('Situação', widget.situacao),
                      _item(
                          'Data de admissão',
                          admissao == null
                              ? null
                              : '${_fmt(admissao)}${tempo != null ? '  ·  $tempo de casa' : ''}'),
                      _item('Data de nascimento',
                          c.dataNascimento == null ? null : _fmt(c.dataNascimento)),
                      _item('Horário de trabalho',
                          _extras?['horario_trabalho']?.toString()),
                      _item('E-mail', _extras?['email']?.toString()),
                      if (_hierarquia.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text('Hierarquia',
                            style: GoogleFonts.poppins(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.laranja)),
                        const SizedBox(height: 8),
                        for (final h in _hierarquia)
                          _item(
                              _niveis[h['nivel']] ?? '${h['nivel']}',
                              (h['colaboradores'] as Map?)?['nome'] as String?),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => showDialog(
                    context: context,
                    builder: (_) => PontoBatidasDialog(colaboradorId: c.id, nome: nome),
                  ),
                  icon: const Icon(Icons.access_time_rounded, size: 18),
                  label: const Text('Ver ponto'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
