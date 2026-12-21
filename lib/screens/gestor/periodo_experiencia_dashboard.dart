import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/app_theme.dart';
import '../../services/api_service.dart';
import '../../widgets/grid_9box.dart';

const _indigo = Color(0xFF6366F1);
const _borda = Color(0xFFE2E8F0);

/// Resposta da pesquisa "Período de Experiência" de um colaborador, organizada.
class PesquisaPeriodoExperiencia {
  final DateTime? respondidoEm;
  final String? unidade;
  final String? comentario;
  final Map<String, Map<String, int>> temas; // tema → (afirmação → nota)

  PesquisaPeriodoExperiencia(
      {this.respondidoEm, this.unidade, this.comentario, this.temas = const {}});

  factory PesquisaPeriodoExperiencia.fromRaw(Map<String, dynamic> raw) {
    final itens = List<Map<String, dynamic>>.from(raw['itens'] as List? ?? [])
      ..sort((a, b) => ((a['ordem'] as num?) ?? 0).compareTo((b['ordem'] as num?) ?? 0));
    String? unidade, comentario;
    final temas = <String, Map<String, int>>{};
    for (final i in itens) {
      final tipo = i['tipo'] as String?;
      final texto = i['texto'] as String? ?? '';
      final valor = i['valor_texto'] as String?;
      if (tipo == 'escala_matriz' && valor != null) {
        try {
          final m = jsonDecode(valor) as Map<String, dynamic>;
          final notas = <String, int>{};
          for (final e in m.entries) {
            final v = e.value;
            final n = v is num ? v.toInt() : int.tryParse(v?.toString() ?? '');
            if (n != null) notas[e.key] = n;
          }
          temas[texto] = notas;
        } catch (_) {}
      } else if (tipo == 'multipla_escolha') {
        unidade = valor;
      } else if (tipo == 'texto') {
        comentario = valor;
      }
    }
    return PesquisaPeriodoExperiencia(
      respondidoEm: DateTime.tryParse(raw['respondido_em'] as String? ?? '')?.toLocal(),
      unidade: unidade,
      comentario: (comentario ?? '').trim().isEmpty ? null : comentario!.trim(),
      temas: temas,
    );
  }

  static double? _m(Iterable<int> v) =>
      v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;

  Map<String, double> get mediaPorTema => {
        for (final e in temas.entries)
          if (_m(e.value.values) != null) e.key: _m(e.value.values)!
      };

  double? get media => _m(temas.values.expand((t) => t.values));
}

/// Painel das avaliações concluídas (mobile): filtros, indicadores, por mês,
/// faixas, rankings, líder × colaborador, média por pergunta e a lista.
class PeriodoExperienciaDashboard extends StatefulWidget {
  final List<Map<String, dynamic>> concluidas;
  final Map<int, Map<String, int>> pesos;
  final Map<String, String> legendas;
  final Set<int> respondentesPesquisa;
  final Map<int, PesquisaPeriodoExperiencia> pesquisas;
  final Map<int, String> lideres;
  final List<Map<String, dynamic>> respostasGestor;
  final void Function(Map<String, dynamic> avaliacao) onAbrirDetalhe;

  const PeriodoExperienciaDashboard({
    super.key,
    required this.concluidas,
    required this.pesos,
    required this.legendas,
    required this.respondentesPesquisa,
    required this.pesquisas,
    required this.lideres,
    required this.respostasGestor,
    required this.onAbrirDetalhe,
  });

  @override
  State<PeriodoExperienciaDashboard> createState() => _PeriodoExperienciaDashboardState();
}

class _PeriodoExperienciaDashboardState extends State<PeriodoExperienciaDashboard> {
  String? _mes;
  String? _setor;
  int? _lider;

  DateTime? _data(Map<String, dynamic> a) =>
      DateTime.tryParse('${a['gestor_em'] ?? a['criado_em'] ?? ''}')?.toLocal();

  String? _chaveMes(Map<String, dynamic> a) {
    final d = _data(a);
    return d == null ? null : '${d.year}-${d.month.toString().padLeft(2, '0')}';
  }

  String _rotuloMes(String c) {
    final p = c.split('-');
    return '${p[1]}/${p[0].substring(2)}';
  }

  String _setorDe(Map<String, dynamic> a) =>
      (a['colaboradores'] as Map?)?['setor'] as String? ?? 'Sem setor';
  int? _liderDe(Map<String, dynamic> a) => (a['gestor_id'] as num?)?.toInt();
  String _nomeLider(int? id) =>
      id == null ? 'Sem líder' : (widget.lideres[id] ?? 'Líder #$id');
  String _nome(Map<String, dynamic> a) =>
      (a['colaboradores'] as Map?)?['nome'] as String? ?? '—';

  List<Map<String, dynamic>> get _filtradas => widget.concluidas.where((a) {
        if (_mes != null && _chaveMes(a) != _mes) return false;
        if (_setor != null && _setorDe(a) != _setor) return false;
        if (_lider != null && _liderDe(a) != _lider) return false;
        return true;
      }).toList();

  double? _media(Iterable<double?> v) {
    final l = v.whereType<double>().toList();
    return l.isEmpty ? null : l.reduce((a, b) => a + b) / l.length;
  }

  PesquisaPeriodoExperiencia? _pesquisa(Map<String, dynamic> a) =>
      widget.pesquisas[a['colaborador_id'] as int?];
  double? _des(Map<String, dynamic> a) => nota9BoxDecimal(a, 'desempenho', widget.pesos);
  double? _pot(Map<String, dynamic> a) => nota9BoxDecimal(a, 'potencial', widget.pesos);
  double? _notaLider(Map<String, dynamic> a) {
    final d = _des(a), p = _pot(a);
    return (d != null && p != null) ? (d + p) / 2 : (d ?? p);
  }

  // ── Blocos ──

  Widget _filtro<T>(String rotulo, T? valor, List<DropdownMenuItem<T>> itens,
      ValueChanged<T?> onChanged) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _borda)),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: valor,
          isExpanded: true,
          hint: Text(rotulo,
              style: GoogleFonts.poppins(fontSize: 12.5, color: AppColors.cinzaTexto)),
          icon: const Icon(Icons.expand_more_rounded, size: 18),
          style: GoogleFonts.poppins(fontSize: 12.5, color: AppColors.dark),
          items: itens,
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _filtros() {
    final meses = widget.concluidas.map(_chaveMes).whereType<String>().toSet().toList()
      ..sort((a, b) => b.compareTo(a));
    final setores = widget.concluidas.map(_setorDe).toSet().toList()..sort();
    final lideres = widget.concluidas.map(_liderDe).whereType<int>().toSet().toList()
      ..sort((a, b) => _nomeLider(a).compareTo(_nomeLider(b)));
    final tem = _mes != null || _setor != null || _lider != null;
    return Column(children: [
      Row(children: [
        Expanded(
            child: _filtro<String>('Todos os meses', _mes,
                [for (final m in meses) DropdownMenuItem(value: m, child: Text(_rotuloMes(m)))],
                (v) => setState(() => _mes = v))),
        const SizedBox(width: 8),
        Expanded(
            child: _filtro<String>(
                'Todos os setores',
                _setor,
                [
                  for (final s in setores)
                    DropdownMenuItem(value: s, child: Text(s, overflow: TextOverflow.ellipsis))
                ],
                (v) => setState(() => _setor = v))),
      ]),
      const SizedBox(height: 8),
      _filtro<int>(
          'Todos os líderes',
          _lider,
          [
            for (final l in lideres)
              DropdownMenuItem(value: l, child: Text(_nomeLider(l), overflow: TextOverflow.ellipsis))
          ],
          (v) => setState(() => _lider = v)),
      if (tem)
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () => setState(() {
              _mes = null;
              _setor = null;
              _lider = null;
            }),
            icon: const Icon(Icons.close_rounded, size: 16),
            label: Text('Limpar filtros', style: GoogleFonts.poppins(fontSize: 12.5)),
          ),
        ),
    ]);
  }

  Widget _cartao(String titulo, String? sub, Widget child) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _borda)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(titulo, style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w700)),
          if (sub != null)
            Text(sub, style: GoogleFonts.poppins(fontSize: 11, color: AppColors.cinzaTexto)),
          const SizedBox(height: 12),
          child,
        ]),
      );

  Widget _kpi(String rotulo, String valor, IconData icone, Color cor, {String? detalhe}) =>
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _borda)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icone, size: 16, color: cor),
            const SizedBox(width: 6),
            Expanded(
                child: Text(rotulo,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(fontSize: 11, color: AppColors.cinzaTexto))),
          ]),
          const SizedBox(height: 4),
          Text(valor,
              style: GoogleFonts.poppins(fontSize: 20, fontWeight: FontWeight.w700, color: cor)),
          if (detalhe != null)
            Text(detalhe,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(fontSize: 10.5, color: AppColors.cinzaTexto)),
        ]),
      );

  Widget _barra(String rotulo, double valor, double maximo, String texto,
      {Color cor = _indigo}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
              child: Text(rotulo,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.dark))),
          Text(texto, style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 3),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: maximo <= 0 ? 0 : (valor / maximo).clamp(0.0, 1.0),
            minHeight: 8,
            color: cor,
            backgroundColor: const Color(0xFFF1F5F9),
          ),
        ),
      ]),
    );
  }

  Widget _vazio(String t) =>
      Text(t, style: GoogleFonts.poppins(fontSize: 12, color: AppColors.cinzaTexto));

  Widget _porMes(List<Map<String, dynamic>> lista) {
    final c = <String, int>{};
    for (final a in lista) {
      final k = _chaveMes(a);
      if (k != null) c[k] = (c[k] ?? 0) + 1;
    }
    final chaves = c.keys.toList()..sort();
    final ult = chaves.length > 8 ? chaves.sublist(chaves.length - 8) : chaves;
    final max = ult.isEmpty ? 0 : ult.map((k) => c[k]!).reduce((a, b) => a > b ? a : b);
    return _cartao(
        'Concluídas por mês',
        null,
        ult.isEmpty
            ? _vazio('Sem dados.')
            : Column(children: [
                for (final k in ult)
                  _barra(_rotuloMes(k), c[k]!.toDouble(), max.toDouble(), '${c[k]}'),
              ]));
  }

  Widget _faixas(List<Map<String, dynamic>> lista, Faixas9Box f) {
    const cores = [Color(0xFFE53935), Color(0xFF0288D1), Color(0xFF43A047)];
    Widget bloco(String t, double? Function(Map<String, dynamic>) nota) {
      final c = [0, 0, 0];
      for (final a in lista) {
        final n = nota(a);
        if (n != null) c[f.faixa(n)]++;
      }
      final total = c.reduce((a, b) => a + b);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t,
            style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w600, color: _indigo)),
        const SizedBox(height: 6),
        for (var i = 0; i < 3; i++)
          _barra(['Baixo', 'Médio', 'Alto'][i], c[i].toDouble(), total.toDouble(), '${c[i]}',
              cor: cores[i]),
      ]);
    }

    return _cartao(
        'Faixas de resultado',
        'Pela régua configurada da Matriz 9Box',
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          bloco('Desempenho', _des),
          const SizedBox(height: 6),
          bloco('Potencial', _pot),
          Text(f.descricao,
              style: GoogleFonts.poppins(fontSize: 10.5, color: AppColors.cinzaTexto)),
        ]));
  }

  Widget _ranking(String titulo, List<Map<String, dynamic>> lista,
      String Function(Map<String, dynamic>) chave) {
    final g = <String, List<Map<String, dynamic>>>{};
    for (final a in lista) {
      g.putIfAbsent(chave(a), () => []).add(a);
    }
    final linhas = g.entries
        .map((e) => (nome: e.key, qtd: e.value.length, media: _media(e.value.map(_des))))
        .toList()
      ..sort((a, b) => (b.media ?? 0).compareTo(a.media ?? 0));
    return _cartao(
        titulo,
        'Média de 1 a 5 (qtd. avaliada)',
        linhas.isEmpty
            ? _vazio('Sem dados.')
            : Column(children: [
                for (final l in linhas.take(8))
                  _barra('${l.nome} (${l.qtd})', l.media ?? 0, 5,
                      l.media == null ? '—' : fmtNota(l.media!)),
              ]));
  }

  Widget _comparativo(List<Map<String, dynamic>> lista) {
    final mLider = _media(lista.map(_notaLider));
    final mColab = _media(lista.map((a) => _pesquisa(a)?.media));
    final resp = lista.where((a) => _pesquisa(a) != null).length;
    final temas = <String, List<double>>{};
    for (final a in lista) {
      final p = _pesquisa(a);
      if (p == null) continue;
      for (final e in p.mediaPorTema.entries) {
        temas.putIfAbsent(e.key, () => []).add(e.value);
      }
    }
    final divergentes = <({String nome, double gap})>[];
    for (final a in lista) {
      final l = _notaLider(a), c = _pesquisa(a)?.media;
      if (l != null && c != null && (l - c).abs() >= 1) {
        divergentes.add((nome: _nome(a), gap: l - c));
      }
    }
    divergentes.sort((a, b) => b.gap.abs().compareTo(a.gap.abs()));
    return _cartao(
        'Líder × colaborador',
        'Nota do líder contra a satisfação na pesquisa ($resp responderam)',
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _barra('Líder (média geral)', mLider ?? 0, 5, mLider == null ? '—' : fmtNota(mLider)),
          _barra('Colaborador (satisfação)', mColab ?? 0, 5,
              mColab == null ? '—' : fmtNota(mColab),
              cor: AppColors.laranja),
          if (temas.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text('Pesquisa por tema',
                style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            for (final e in temas.entries)
              _barra(e.key, e.value.reduce((a, b) => a + b) / e.value.length, 5,
                  fmtNota(e.value.reduce((a, b) => a + b) / e.value.length),
                  cor: AppColors.laranja),
          ],
          if (divergentes.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text('Maior divergência (≥ 1 ponto)',
                style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            for (final d in divergentes.take(5))
              Text(
                  '${d.nome}: líder ${fmtNota(d.gap.abs())} ponto(s) ${d.gap > 0 ? 'acima' : 'abaixo'} do colaborador',
                  style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.cinzaTexto)),
          ],
        ]));
  }

  Widget _mediaPorPergunta(List<Map<String, dynamic>> lista) {
    final ids = lista.map((a) => a['id']).toSet();
    final porP = <String, List<int>>{};
    final ordem = <String, int>{};
    for (final r in widget.respostasGestor) {
      if (!ids.contains(r['avaliacao_id'])) continue;
      final p = r['avaliacao_perguntas'] as Map?;
      final nota = (r['nota'] as num?)?.toInt();
      final texto = p?['pergunta'] as String?;
      if (texto == null || nota == null) continue;
      porP.putIfAbsent(texto, () => []).add(nota);
      ordem[texto] = (p?['ordem'] as num?)?.toInt() ?? 0;
    }
    final ps = porP.keys.toList()..sort((a, b) => ordem[a]!.compareTo(ordem[b]!));
    return _cartao(
        'Média por pergunta',
        'Notas dadas pelos líderes (1 a 5)',
        ps.isEmpty
            ? _vazio('Sem respostas no filtro escolhido.')
            : Column(children: [
                for (final p in ps)
                  _barra(p, porP[p]!.reduce((a, b) => a + b) / porP[p]!.length, 5,
                      fmtNota(porP[p]!.reduce((a, b) => a + b) / porP[p]!.length)),
              ]));
  }

  Widget _lista(List<Map<String, dynamic>> lista, Faixas9Box f) {
    final ord = [...lista]
      ..sort((a, b) => (_data(b) ?? DateTime(2000)).compareTo(_data(a) ?? DateTime(2000)));
    String dt(Map<String, dynamic> a) {
      final d = _data(a);
      return d == null
          ? '—'
          : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
    }

    Widget chip(String t, double? n) {
      if (n == null) return const SizedBox.shrink();
      final cor = const [Color(0xFFE53935), Color(0xFF0288D1), Color(0xFF43A047)][f.faixa(n)];
      return Container(
        margin: const EdgeInsets.only(right: 6, top: 4),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
            color: cor.withOpacity(0.12), borderRadius: BorderRadius.circular(20)),
        child: Text('$t ${fmtNota(n)}',
            style: GoogleFonts.poppins(fontSize: 10.5, fontWeight: FontWeight.w600, color: cor)),
      );
    }

    return _cartao(
        'Resultados (${lista.length})',
        'Toque num colaborador para ver as respostas',
        ord.isEmpty
            ? _vazio('Nenhuma avaliação no filtro escolhido.')
            : Column(children: [
                for (final a in ord)
                  InkWell(
                    onTap: () => widget.onAbrirDetalhe(a),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(_nome(a),
                                style: GoogleFonts.poppins(
                                    fontSize: 13, fontWeight: FontWeight.w600)),
                            Text('${_setorDe(a)} · ${_nomeLider(_liderDe(a))} · ${dt(a)}',
                                style: GoogleFonts.poppins(
                                    fontSize: 11, color: AppColors.cinzaTexto)),
                            Wrap(children: [
                              chip('Desemp.', _des(a)),
                              chip('Pot.', _pot(a)),
                              if (_pesquisa(a)?.media != null)
                                chip('Satisf.', _pesquisa(a)!.media)
                              else
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text('Pesquisa pendente',
                                      style: GoogleFonts.poppins(
                                          fontSize: 10.5, color: AppColors.laranja)),
                                ),
                            ]),
                          ]),
                        ),
                        const Icon(Icons.chevron_right_rounded, color: AppColors.cinzaTexto),
                      ]),
                    ),
                  ),
              ]));
  }

  @override
  Widget build(BuildContext context) {
    if (widget.concluidas.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 40),
        child: Center(
          child: Text('Nenhuma avaliação concluída ainda.',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(color: AppColors.cinzaTexto)),
        ),
      );
    }
    final lista = _filtradas;
    final f = Faixas9Box.dasLegendas(widget.legendas);
    final mDes = _media(lista.map(_des));
    final mPot = _media(lista.map(_pot));
    final comPesq =
        lista.where((a) => widget.respondentesPesquisa.contains(a['colaborador_id'])).length;
    final pct = lista.isEmpty ? null : (comPesq * 100 / lista.length).round();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _filtros(),
      const SizedBox(height: 14),
      GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.7,
        children: [
          _kpi('Concluídas', '${lista.length}', Icons.task_alt_rounded, AppColors.sucesso,
              detalhe: lista.length == widget.concluidas.length
                  ? null
                  : 'de ${widget.concluidas.length}'),
          _kpi('Desempenho médio', mDes == null ? '—' : fmtNota(mDes), Icons.speed_rounded, _indigo,
              detalhe: mDes == null ? null : f.rotulo(mDes)),
          _kpi('Potencial médio', mPot == null ? '—' : fmtNota(mPot), Icons.trending_up_rounded,
              const Color(0xFF0288D1),
              detalhe: mPot == null ? null : f.rotulo(mPot)),
          _kpi('Pesquisa respondida', pct == null ? '—' : '$pct%', Icons.poll_outlined,
              AppColors.laranja,
              detalhe: '$comPesq de ${lista.length}'),
        ],
      ),
      const SizedBox(height: 14),
      _porMes(lista),
      _faixas(lista, f),
      _ranking('Desempenho por setor', lista, _setorDe),
      _ranking('Desempenho por líder', lista, (a) => _nomeLider(_liderDe(a))),
      _comparativo(lista),
      _mediaPorPergunta(lista),
      _lista(lista, f),
    ]);
  }
}

/// Detalhe de uma avaliação concluída: líder × colaborador, pesquisa do
/// colaborador e as respostas (notas por pergunta) de quem avaliou.
class DetalhePeriodoExperienciaDialog extends StatefulWidget {
  final Map<String, dynamic> avaliacao;
  final PesquisaPeriodoExperiencia? pesquisa;
  final double? desempenho;
  final double? potencial;

  const DetalhePeriodoExperienciaDialog({
    super.key,
    required this.avaliacao,
    this.pesquisa,
    this.desempenho,
    this.potencial,
  });

  @override
  State<DetalhePeriodoExperienciaDialog> createState() =>
      _DetalhePeriodoExperienciaDialogState();
}

class _DetalhePeriodoExperienciaDialogState extends State<DetalhePeriodoExperienciaDialog> {
  final _api = ApiService();
  bool _loading = true;
  List<Map<String, dynamic>> _respostas = [];
  double? _notaFinal;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final id = widget.avaliacao['id'] as int;
      final r = await Future.wait<Object?>([
        _api.listarRespostasAvaliacaoComPergunta(id),
        _api.calcularNotaFinalPeriodoExperiencia(id),
      ]);
      if (!mounted) return;
      setState(() {
        _respostas = r[0] as List<Map<String, dynamic>>;
        _notaFinal = r[1] as double?;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _titulo(String t, Color c) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(t,
            style: GoogleFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w700, color: c)),
      );

  Widget _linha(String r, String v) => Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: Row(children: [
          Expanded(
              child: Text(r,
                  style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.cinzaTexto))),
          Text(v, style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w700)),
        ]),
      );

  Widget _comparativo() {
    final p = widget.pesquisa;
    final d = widget.desempenho, pt = widget.potencial;
    final mLider = (d != null && pt != null) ? (d + pt) / 2 : (d ?? pt);
    final gap = (mLider != null && p?.media != null) ? mLider - p!.media! : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _titulo('Líder', _indigo),
      if (mLider == null)
        Text('Ainda não avaliou.',
            style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.cinzaTexto))
      else ...[
        _linha('Nota geral', fmtNota(mLider)),
        if (d != null) _linha('Desempenho', fmtNota(d)),
        if (pt != null) _linha('Potencial', fmtNota(pt)),
      ],
      const SizedBox(height: 10),
      _titulo('Colaborador (pesquisa)', AppColors.laranja),
      if (p == null)
        Text('Ainda não respondeu a pesquisa.',
            style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.cinzaTexto))
      else ...[
        if (p.media != null) _linha('Satisfação geral', fmtNota(p.media!)),
        for (final e in p.mediaPorTema.entries) _linha(e.key, fmtNota(e.value)),
      ],
      if (gap != null && gap.abs() >= 1)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
              gap > 0
                  ? 'Atenção: o líder avaliou ${fmtNota(gap)} ponto(s) acima da satisfação do colaborador.'
                  : 'Atenção: o colaborador está ${fmtNota(-gap)} ponto(s) mais satisfeito do que a nota do líder.',
              style: GoogleFonts.poppins(
                  fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.laranja)),
        ),
      const SizedBox(height: 10),
      const Divider(height: 1, color: _borda),
      const SizedBox(height: 12),
    ]);
  }

  Widget _pesquisaCompleta() {
    final p = widget.pesquisa;
    if (p == null) return const SizedBox.shrink();
    String resp() {
      final d = p.respondidoEm;
      if (d == null) return '';
      String z(int n) => n.toString().padLeft(2, '0');
      return ' · ${z(d.day)}/${z(d.month)}/${d.year}';
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _titulo('Pesquisa do colaborador${resp()}', AppColors.laranja),
        if (p.unidade != null && p.unidade!.isNotEmpty)
          Text('Unidade: ${p.unidade}',
              style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.cinzaTexto)),
        const SizedBox(height: 6),
        for (final t in p.temas.entries) ...[
          Text(t.key, style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          for (final a in t.value.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                    child: Text(a.key, style: GoogleFonts.poppins(fontSize: 12, height: 1.3))),
                const SizedBox(width: 8),
                Text('${a.value}/5',
                    style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: a.value >= 4
                            ? const Color(0xFF43A047)
                            : (a.value >= 3 ? const Color(0xFFFFA726) : AppColors.erro))),
              ]),
            ),
          const SizedBox(height: 6),
        ],
        if (p.comentario != null)
          Text('Comentário: ${p.comentario}',
              style: GoogleFonts.poppins(fontSize: 12, color: AppColors.cinzaTexto)),
        const SizedBox(height: 6),
        const Divider(height: 1, color: _borda),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colab = widget.avaliacao['colaboradores'] as Map?;
    final porOrigem = <String, List<Map<String, dynamic>>>{};
    for (final r in _respostas) {
      porOrigem.putIfAbsent('${r['origem']}', () => []).add(r);
    }
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.85, maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(colab?['nome'] as String? ?? '—',
                style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w700)),
            Text('Período de Experiência',
                style: GoogleFonts.poppins(fontSize: 12, color: AppColors.cinzaTexto)),
            if (_notaFinal != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                    color: _indigo.withOpacity(0.1), borderRadius: BorderRadius.circular(20)),
                child: Text('Nota final ponderada: $_notaFinal/5',
                    style: GoogleFonts.poppins(
                        fontSize: 12, fontWeight: FontWeight.w600, color: _indigo)),
              ),
            ],
            const SizedBox(height: 12),
            const Divider(height: 1, color: _borda),
            const SizedBox(height: 12),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator(color: _indigo))
                  : SingleChildScrollView(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        _comparativo(),
                        _pesquisaCompleta(),
                        if (_respostas.isEmpty)
                          Text('Nenhuma resposta registrada.',
                              style: GoogleFonts.poppins(color: AppColors.cinzaTexto)),
                        for (final e in porOrigem.entries)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              _titulo(
                                  switch (e.key) {
                                    'gestor' => 'Gestor',
                                    'equipe' => 'Equipe',
                                    _ => 'Colaborador',
                                  },
                                  _indigo),
                              for (final r in e.value)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                            (r['avaliacao_perguntas'] as Map?)?['pergunta']
                                                    as String? ??
                                                '',
                                            style: GoogleFonts.poppins(
                                                fontSize: 12.5, fontWeight: FontWeight.w600)),
                                        Text(
                                            'Nota: ${r['nota']}${(r['comentario'] as String?)?.isNotEmpty == true ? ' · ${r['comentario']}' : ''}',
                                            style: GoogleFonts.poppins(
                                                fontSize: 12, color: AppColors.cinzaTexto)),
                                      ]),
                                ),
                            ]),
                          ),
                      ]),
                    ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text('Fechar', style: GoogleFonts.poppins(fontSize: 13))),
            ),
          ]),
        ),
      ),
    );
  }
}
