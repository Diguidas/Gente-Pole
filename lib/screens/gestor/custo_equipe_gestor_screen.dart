import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/app_theme.dart';
import '../../services/api_service.dart';
import '../../services/api_service_custo_equipe.dart';
import '../../widgets/app_bar_gradiente.dart';
import '../contracheque/contracheque_pdf.dart' show formatarValorFolha;

const _cor = Color(0xFF0F766E);
const _corFgts = Color(0xFF6366F1);
const _corFora = Color(0xFFF59E0B);
const _corAlta = Color(0xFFDC2626);
const _corBaixa = Color(0xFF16A34A);
const _corNeutra = Color(0xFF64748B);
const _paletaEventos = [
  Color(0xFF0F766E), Color(0xFF6366F1), Color(0xFFF59E0B),
  Color(0xFF0EA5E9), Color(0xFFE11D48), Color(0xFF84CC16),
];
const _corOutros = Color(0xFF94A3B8);
const _borda = Color(0xFFE2E8F0);

// Variação "relevante": a partir de R$ 500 ou 10%.
const _minRelevanteValor = 500.0;
const _minRelevantePct = 0.10;

const _mesesAbrev = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez'];
const _mesesNome = [
  'Janeiro', 'Fevereiro', 'Março', 'Abril', 'Maio', 'Junho',
  'Julho', 'Agosto', 'Setembro', 'Outubro', 'Novembro', 'Dezembro',
];

String _moeda(num v) => 'R\$ ${formatarValorFolha(v)}';
String _moedaSinal(double v) => '${v >= 0 ? '+' : '−'}R\$ ${formatarValorFolha(v.abs())}';

String _compacto(double v) {
  if (v.abs() >= 1e6) return '${(v / 1e6).toStringAsFixed(1)} mi';
  if (v.abs() >= 1e3) return '${(v / 1e3).toStringAsFixed(0)} mil';
  return v.toStringAsFixed(0);
}

double _n(dynamic v) => (v as num?)?.toDouble() ?? 0;
String _k(int ano, int mes) => '$ano-$mes';

/// Um evento com o valor de cada mês (série).
class _Ev {
  final String codigo;
  final String descricao;
  final String tipo; // Provento | Desconto | Encargo | Por fora
  final Map<String, double> porMes = {};
  _Ev(this.codigo, this.descricao, this.tipo);

  bool get ehCusto => tipo != 'Desconto';
}

/// Variação de um evento no mês escolhido contra a base de comparação.
class _Mud {
  final _Ev ev;
  final double atual;
  final double base;
  _Mud(this.ev, this.atual, this.base);

  double get delta => atual - base;
  double? get pct => base > 0 ? delta / base : null;
  bool get novo => base == 0 && atual > 0;
  bool get zerou => atual == 0 && base > 0;
  bool get relevante =>
      delta.abs() >= _minRelevanteValor ||
      (pct != null && pct!.abs() >= _minRelevantePct && delta.abs() >= 50) ||
      (novo && atual >= 50) ||
      (zerou && base >= 50);
}

/// "Custo da Equipe" (gestor): folha da cadeia inteira abaixo do líder — proventos + FGTS +
/// pagamentos por fora, evolução mês a mês e detalhe por colaborador/evento. Só abre se o DP
/// liberou o líder em Administração de Folha.
class CustoEquipeGestorScreen extends StatefulWidget {
  const CustoEquipeGestorScreen({super.key});

  @override
  State<CustoEquipeGestorScreen> createState() => _CustoEquipeGestorScreenState();
}

class _CustoEquipeGestorScreenState extends State<CustoEquipeGestorScreen> {
  final _api = ApiService();
  bool _carregando = true;
  bool _liberado = false;
  String? _erro;
  List<String> _matriculas = [];

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final c = _api.colaboradorAtual;
      if (c == null) throw 'Perfil não encontrado.';
      final liberado = await _api.analiseLiberadaParaLider(c.matricula, c.empresa ?? '');
      if (!liberado) {
        if (!mounted) return;
        setState(() {
          _liberado = false;
          _carregando = false;
        });
        return;
      }
      final equipe = await _api.buscarEquipeCadeiaFolha();
      if (!mounted) return;
      setState(() {
        _liberado = true;
        _matriculas = [for (final e in equipe) e.matricula];
        _carregando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = 'Não foi possível carregar: $e';
        _carregando = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FC),
      appBar: const AppBarGradiente(titulo: 'Custo da Equipe'),
      body: _carregando
          ? const Center(child: CircularProgressIndicator(color: _cor))
          : _erro != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(_erro!,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.poppins(fontSize: 13, color: AppColors.cinzaTexto)),
                      const SizedBox(height: 12),
                      OutlinedButton(onPressed: _carregar, child: const Text('Tentar novamente')),
                    ]),
                  ),
                )
              : !_liberado
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text('Esta análise ainda não foi liberada para você. Fale com o DP.',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.poppins(fontSize: 13, color: AppColors.cinzaTexto)),
                      ),
                    )
                  : _AnaliseEquipeView(matriculas: _matriculas),
    );
  }
}

/// Custo de um grupo de colaboradores: totais do mês, resumo da variação, evolução mês a mês,
/// "o que mudou" por evento, colaboradores e pagamentos por fora. Custo = proventos + FGTS + por fora.
class _AnaliseEquipeView extends StatefulWidget {
  final List<String> matriculas;
  const _AnaliseEquipeView({required this.matriculas});

  @override
  State<_AnaliseEquipeView> createState() => _AnaliseEquipeViewState();
}

class _AnaliseEquipeViewState extends State<_AnaliseEquipeView> {
  final _api = ApiService();
  bool _carregando = true;
  bool _carregandoMes = false;
  String? _erro;
  List<Map<String, dynamic>> _mensal = [];
  Map<String, _Ev> _serie = {};
  int? _ano;
  int? _mes;
  List<Map<String, dynamic>> _colabs = [];
  List<Map<String, dynamic>> _eventos = [];
  List<Map<String, dynamic>> _externos = [];
  int _aba = 0; // 0 o que mudou, 1 colaboradores, 2 eventos, 3 por fora
  String _busca = '';
  bool _ordemCusto = true;
  String _tipoEvento = 'Provento';
  int _limite = 100;

  // comparação
  bool _baseMesAnterior = false; // false = média dos 3 meses anteriores
  String _filtroTipo = 'Custo'; // Custo | Provento | Por fora | Desconto
  int _filtroDirecao = 0; // 0 todos, 1 aumentos, 2 reduções
  bool _soRelevantes = true;

  // gráfico
  int _modoGrafico = 2; // 0 por tipo de custo, 1 eventos variáveis, 2 variação

  // Situação do RM de cada pessoa + filtro (todas marcadas; desmarque o que não quer considerar).
  Map<String, Map<String, dynamic>> _pessoas = {};
  List<({String cod, String desc, int qtd})> _sitOpcoes = [];
  Set<String> _sitSel = {};
  bool _pessoasCarregadas = false;

  /// Matrículas que entram na análise: as da equipe com a situação marcada.
  List<String> get _mats => widget.matriculas.where((m) {
        final p = _pessoas[m];
        if (p == null) return true;
        return _sitSel.contains('${p['situacao'] ?? ''}');
      }).toList();

  String _descSit(Map<String, dynamic>? p) {
    final d = '${p?['situacao_descricao'] ?? ''}'.trim();
    if (d.isNotEmpty) return d;
    final c = '${p?['situacao'] ?? ''}'.trim();
    return c.isEmpty ? 'Sem situação' : 'Situação $c';
  }

  Future<void> _carregarPessoas() async {
    if (_pessoasCarregadas) return;
    _pessoasCarregadas = true;
    try {
      final l = widget.matriculas.isEmpty ? <Map<String, dynamic>>[] : await _api.folhaPessoasSituacao(widget.matriculas);
      final porSit = <String, ({String desc, int qtd})>{};
      for (final p in l) {
        final c = '${p['situacao'] ?? ''}';
        final atual = porSit[c];
        porSit[c] = (desc: atual?.desc ?? _descSit(p), qtd: (atual?.qtd ?? 0) + 1);
      }
      _pessoas = {for (final p in l) '${p['matricula']}': p};
      _sitOpcoes = [for (final e in porSit.entries) (cod: e.key, desc: e.value.desc, qtd: e.value.qtd)]
        ..sort((a, b) => b.qtd.compareTo(a.qtd));
      _sitSel = {for (final o in _sitOpcoes) o.cod};
    } catch (_) {
      // sem a situação: segue com todos
    }
  }

  Future<void> _escolherSituacoes() async {
    final sel = {..._sitSel};
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('O que levar em consideração',
              style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w700)),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Situação do colaborador no RM. Desmarque para tirar da análise.',
                  style: GoogleFonts.poppins(fontSize: 12, color: AppColors.cinzaTexto)),
              const SizedBox(height: 8),
              for (final o in _sitOpcoes)
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: sel.contains(o.cod),
                  activeColor: _cor,
                  title: Text('${o.desc} (${o.qtd})', style: GoogleFonts.poppins(fontSize: 13)),
                  onChanged: (v) => setD(() => v == true ? sel.add(o.cod) : sel.remove(o.cod)),
                ),
            ]),
          ),
          actions: [
            TextButton(
              onPressed: () => setD(() => sel
                ..clear()
                ..addAll(_sitOpcoes.map((o) => o.cod))),
              child: const Text('Marcar todas'),
            ),
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(backgroundColor: _cor, foregroundColor: Colors.white),
              child: const Text('Aplicar'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    setState(() => _sitSel = sel);
    _carregar();
  }

  Widget _filtroSituacoes() => _sitOpcoes.length <= 1
      ? const SizedBox.shrink()
      : OutlinedButton.icon(
          onPressed: _escolherSituacoes,
          icon: const Icon(Icons.filter_list_rounded, size: 18),
          label: Text('Situações (${_sitSel.length}/${_sitOpcoes.length})', style: GoogleFonts.poppins(fontSize: 12.5)),
        );

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      await _carregarPessoas();
      if (_mats.isEmpty) {
        setState(() {
          _mensal = [];
          _carregando = false;
        });
        return;
      }
      final r = await Future.wait<dynamic>([
        _api.folhaEquipeMensal(_mats),
        _api.folhaEquipeEventosSerie(_mats),
      ]);
      if (!mounted) return;
      _mensal = r[0] as List<Map<String, dynamic>>;
      final serie = <String, _Ev>{};
      for (final l in r[1] as List<Map<String, dynamic>>) {
        final cod = '${l['codigo']}';
        final ev = serie.putIfAbsent(cod, () => _Ev(cod, '${l['descricao']}', '${l['tipo']}'));
        ev.porMes[_k(l['ano'] as int, l['mes'] as int)] = _n(l['total']);
      }
      _serie = serie;
      if (_mensal.isNotEmpty) {
        _ano = _mensal.last['ano'] as int;
        _mes = _mensal.last['mes'] as int;
        await _carregarMes();
      }
      if (!mounted) return;
      setState(() => _carregando = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = 'Não foi possível carregar a análise: $e';
        _carregando = false;
      });
    }
  }

  Future<void> _carregarMes() async {
    final ano = _ano, mes = _mes;
    if (ano == null || mes == null) return;
    setState(() => _carregandoMes = true);
    try {
      final r = await Future.wait<dynamic>([
        _api.folhaEquipeColaboradores(_mats, ano, mes),
        _api.folhaEquipeEventos(_mats, ano, mes),
        _api.listarExternosDoGrupo(_mats, ano, mes),
      ]);
      if (!mounted) return;
      setState(() {
        _colabs = r[0] as List<Map<String, dynamic>>;
        _eventos = r[1] as List<Map<String, dynamic>>;
        _externos = r[2] as List<Map<String, dynamic>>;
        _limite = 100;
        _carregandoMes = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = 'Não foi possível carregar o mês: $e';
        _carregandoMes = false;
      });
    }
  }

  void _escolherMes(int ano, int mes) {
    if (ano == _ano && mes == _mes) return;
    setState(() {
      _ano = ano;
      _mes = mes;
    });
    _carregarMes();
  }

  Map<String, dynamic>? get _atual {
    for (final m in _mensal) {
      if (m['ano'] == _ano && m['mes'] == _mes) return m;
    }
    return null;
  }

  double _custo(Map<String, dynamic> m) => _n(m['proventos']) + _n(m['fgts']) + _n(m['externos']);

  // ── Comparação ────────────────────────────────────────────────────────────

  int get _idxAtual => _mensal.indexWhere((m) => m['ano'] == _ano && m['mes'] == _mes);

  /// Meses usados como base: os 3 anteriores (média) ou só o anterior.
  List<Map<String, dynamic>> get _mesesBase {
    final i = _idxAtual;
    if (i <= 0) return [];
    final ini = _baseMesAnterior ? i - 1 : math.max(0, i - 3);
    return _mensal.sublist(ini, i);
  }

  String get _rotuloBase {
    final n = _mesesBase.length;
    if (_baseMesAnterior || n == 1) return 'mês anterior';
    return 'média dos $n meses anteriores';
  }

  List<_Mud> _mudancas() {
    final base = _mesesBase;
    if (base.isEmpty || _ano == null) return [];
    final out = <_Mud>[];
    for (final ev in _serie.values) {
      final atual = ev.porMes[_k(_ano!, _mes!)] ?? 0;
      final soma = base.fold<double>(0, (s, m) => s + (ev.porMes[_k(m['ano'] as int, m['mes'] as int)] ?? 0));
      final b = soma / base.length;
      if (atual == 0 && b == 0) continue;
      out.add(_Mud(ev, atual, b));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    if (_carregando) return const Center(child: CircularProgressIndicator(color: _cor));
    if (_erro != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_erro!,
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(fontSize: 13, color: AppColors.cinzaTexto)),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: _carregar, child: const Text('Tentar novamente')),
          ]),
        ),
      );
    }
    if (widget.matriculas.isEmpty) return _vazio('Nenhum colaborador na equipe.');
    if (_mats.isEmpty || _mensal.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_mats.isEmpty ? 'Nenhuma situação marcada.' : 'Ainda não há folha liberada para a sua equipe.',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(fontSize: 13, color: AppColors.cinzaTexto)),
            const SizedBox(height: 12),
            _filtroSituacoes(),
          ]),
        ),
      );
    }
    final atual = _atual;
    return RefreshIndicator(
      color: _cor,
      onRefresh: _carregar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
        children: [
          Row(children: [
            Expanded(
              child: Text('${_mats.length} colaboradores na equipe (toda a cadeia abaixo de você)',
                  style: GoogleFonts.poppins(fontSize: 12.5, color: AppColors.cinzaTexto)),
            ),
            const SizedBox(width: 8),
            _filtroSituacoes(),
          ]),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            value: '$_ano-$_mes',
            isDense: true,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: 'Mês',
              isDense: true,
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
            items: [
              for (final m in _mensal.reversed)
                DropdownMenuItem(
                  value: '${m['ano']}-${m['mes']}',
                  child: Text('${_mesesNome[(m['mes'] as int) - 1]} / ${m['ano']}'),
                ),
            ],
            onChanged: (v) {
              if (v == null) return;
              final p = v.split('-');
              _escolherMes(int.parse(p[0]), int.parse(p[1]));
            },
          ),
          const SizedBox(height: 14),
          if (atual != null) _kpis(atual),
          const SizedBox(height: 14),
          _resumoVariacao(),
          const SizedBox(height: 16),
          _grafico(),
          const SizedBox(height: 16),
          Wrap(spacing: 8, runSpacing: 6, children: [
            _abaChip('O que mudou', 0),
            _abaChip('Colaboradores', 1),
            _abaChip('Eventos', 2),
            _abaChip('Adicionais (${_externos.length})', 3),
          ]),
          const SizedBox(height: 12),
          if (_carregandoMes)
            const Padding(
              padding: EdgeInsets.all(30),
              child: Center(child: CircularProgressIndicator(color: _cor)),
            )
          else if (_aba == 0)
            ..._tabelaMudancas()
          else if (_aba == 1)
            ..._listaColabs()
          else if (_aba == 2)
            ..._listaEventos()
          else
            ..._listaExternos(),
        ],
      ),
    );
  }

  Widget _vazio(String t) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(t,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(fontSize: 13, color: AppColors.cinzaTexto)),
        ),
      );

  Widget _abaChip(String label, int i) => ChoiceChip(
        label: Text(label, style: GoogleFonts.poppins(fontSize: 12.5)),
        selected: _aba == i,
        selectedColor: _cor.withOpacity(0.15),
        onSelected: (_) => setState(() {
          _aba = i;
          _busca = '';
          _limite = 100;
        }),
      );

  Widget _chip(String t, bool sel, VoidCallback f, {double size = 12}) => ChoiceChip(
        label: Text(t, style: GoogleFonts.poppins(fontSize: size)),
        selected: sel,
        selectedColor: _cor.withOpacity(0.15),
        onSelected: (_) => f(),
      );

  Widget _kpis(Map<String, dynamic> atual) {
    Widget kpi(String titulo, String valor, Color cor, {bool grande = false}) => Container(
          padding: EdgeInsets.all(grande ? 16 : 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _borda),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titulo, style: GoogleFonts.poppins(fontSize: 11, color: AppColors.cinzaTexto)),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(valor,
                  style: GoogleFonts.poppins(
                      fontSize: grande ? 20 : 14, fontWeight: FontWeight.w700, color: cor)),
            ),
          ]),
        );
    return Column(children: [
      SizedBox(
          width: double.infinity,
          child: kpi('Custo total do mês', _moeda(_custo(atual)), _cor, grande: true)),
      const SizedBox(height: 10),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: kpi('Proventos', _moeda(_n(atual['proventos'])), AppColors.sucesso)),
        const SizedBox(width: 10),
        Expanded(child: kpi('FGTS do mês', _moeda(_n(atual['fgts'])), _corFgts)),
      ]),
      const SizedBox(height: 10),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: kpi('Adicionais', _moeda(_n(atual['externos'])), _corFora)),
        const SizedBox(width: 10),
        Expanded(child: kpi('Descontos (do colaborador)', _moeda(_n(atual['descontos'])), AppColors.erro)),
      ]),
    ]);
  }

  // ── Camada 1: resumo da variação ──────────────────────────────────────────

  Widget _resumoVariacao() {
    final mud = _mudancas();
    final base = _mesesBase;
    if (base.isEmpty) {
      return _caixa(Text('Ainda não há meses anteriores para comparar.',
          style: GoogleFonts.poppins(fontSize: 12.5, color: AppColors.cinzaTexto)));
    }
    final custo = mud.where((m) => m.ev.ehCusto).toList();
    final atual = custo.fold<double>(0, (s, m) => s + m.atual);
    final b = custo.fold<double>(0, (s, m) => s + m.base);
    final delta = atual - b;
    final pct = b > 0 ? delta / b : null;
    final sobe = delta >= 0;
    final cor = delta.abs() < 1 ? _corNeutra : (sobe ? _corAlta : _corBaixa);
    final motivos = [...custo.where((m) => m.delta.abs() >= 1)]
      ..sort((a, b) => b.delta.abs().compareTo(a.delta.abs()));
    return _caixa(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Icon(delta.abs() < 1 ? Icons.horizontal_rule : (sobe ? Icons.trending_up : Icons.trending_down),
            color: cor, size: 26),
        const SizedBox(width: 10),
        Expanded(
          child: Text.rich(TextSpan(
            style: GoogleFonts.poppins(fontSize: 13.5, color: AppColors.dark),
            children: [
              TextSpan(text: 'O custo de ${_mesesNome[_mes! - 1].toLowerCase()} ficou '),
              TextSpan(
                  text: delta.abs() < 1
                      ? 'igual'
                      : '${_moeda(delta.abs())}${pct != null ? ' (${(pct.abs() * 100).toStringAsFixed(1)}%)' : ''} ${sobe ? 'acima' : 'abaixo'}',
                  style: TextStyle(fontWeight: FontWeight.w700, color: cor)),
              TextSpan(text: ' da $_rotuloBase.'),
            ],
          )),
        ),
      ]),
      if (motivos.isNotEmpty) ...[
        const SizedBox(height: 10),
        Text('O que mais explica:', style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.cinzaTexto)),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final m in motivos.take(3))
            InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => _abrirSerie(m.ev),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: (m.delta >= 0 ? _corAlta : _corBaixa).withOpacity(0.08),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: (m.delta >= 0 ? _corAlta : _corBaixa).withOpacity(0.35)),
                ),
                child: Text('${m.ev.descricao} ${_moedaSinal(m.delta)}',
                    style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: m.delta >= 0 ? _corAlta : _corBaixa)),
              ),
            ),
        ]),
      ],
      const SizedBox(height: 10),
      Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text('Comparar com:', style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.cinzaTexto)),
        _chip('Média de 3 meses', !_baseMesAnterior, () => setState(() => _baseMesAnterior = false), size: 11.5),
        _chip('Mês anterior', _baseMesAnterior, () => setState(() => _baseMesAnterior = true), size: 11.5),
      ]),
    ]));
  }

  Widget _caixa(Widget filho) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _borda),
        ),
        child: filho,
      );

  Widget _cartao(List<Widget> filhos) => Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _borda),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(children: filhos),
      );

  // ── Camada 2: o que mudou ─────────────────────────────────────────────────

  List<Widget> _tabelaMudancas() {
    final todas = _mudancas();
    if (todas.isEmpty) return [_vazio('Sem meses anteriores para comparar.')];
    bool tipoOk(_Mud m) => switch (_filtroTipo) {
          'Custo' => m.ev.ehCusto,
          'Provento' => m.ev.tipo == 'Provento',
          'Por fora' => m.ev.tipo == 'Por fora',
          _ => m.ev.tipo == 'Desconto',
        };
    var l = todas.where(tipoOk).toList();
    if (_filtroDirecao == 1) l = l.where((m) => m.delta > 0).toList();
    if (_filtroDirecao == 2) l = l.where((m) => m.delta < 0).toList();
    final totalAntesRelevantes = l.length;
    if (_soRelevantes) l = l.where((m) => m.relevante).toList();
    l.sort((a, b) => b.delta.abs().compareTo(a.delta.abs()));
    final maxDelta = l.fold<double>(0, (s, m) => math.max(s, m.delta.abs()));

    return [
      Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        _chip('Custo', _filtroTipo == 'Custo', () => setState(() => _filtroTipo = 'Custo')),
        _chip('Proventos', _filtroTipo == 'Provento', () => setState(() => _filtroTipo = 'Provento')),
        _chip('Adicionais', _filtroTipo == 'Por fora', () => setState(() => _filtroTipo = 'Por fora')),
        _chip('Descontos', _filtroTipo == 'Desconto', () => setState(() => _filtroTipo = 'Desconto')),
      ]),
      const SizedBox(height: 4),
      Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        _chip('Todos', _filtroDirecao == 0, () => setState(() => _filtroDirecao = 0)),
        _chip('Aumentos', _filtroDirecao == 1, () => setState(() => _filtroDirecao = 1)),
        _chip('Reduções', _filtroDirecao == 2, () => setState(() => _filtroDirecao = 2)),
      ]),
      Row(children: [
        Switch(value: _soRelevantes, activeColor: _cor, onChanged: (v) => setState(() => _soRelevantes = v)),
        Expanded(
          child: Text(
              _soRelevantes
                  ? 'Só variações relevantes (a partir de R\$ 500 ou 10%) · ${l.length} de $totalAntesRelevantes'
                  : 'Mostrando todas as variações · $totalAntesRelevantes eventos',
              style: GoogleFonts.poppins(fontSize: 12, color: AppColors.cinzaTexto)),
        ),
      ]),
      const SizedBox(height: 6),
      _cartao([
        if (l.isEmpty)
          Padding(
            padding: const EdgeInsets.all(20),
            child: Text('Nenhuma variação com esses filtros.',
                style: GoogleFonts.poppins(fontSize: 13, color: AppColors.cinzaTexto)),
          ),
        for (var i = 0; i < l.length; i++) _linhaMudanca(l[i], i, maxDelta),
      ]),
    ];
  }

  Widget _linhaMudanca(_Mud m, int i, double maxDelta) {
    final desconto = m.ev.tipo == 'Desconto';
    final subiu = m.delta > 0;
    final cor = m.delta.abs() < 1
        ? _corNeutra
        : desconto
            ? _corNeutra
            : (subiu ? _corAlta : _corBaixa);
    final larguraBarra = maxDelta <= 0 ? 0.0 : 60.0 * (m.delta.abs() / maxDelta);
    return InkWell(
      onTap: () => _abrirSerie(m.ev),
      child: Container(
        color: i.isEven ? Colors.white : const Color(0xFFF8FAFC),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text(m.ev.descricao,
                    style: GoogleFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w500, color: AppColors.dark)),
                if (m.novo) _etiqueta('novo', _corFgts),
                if (m.zerou) _etiqueta('zerou', _corNeutra),
                if (m.ev.tipo == 'Por fora') _etiqueta('adicional', _corFora),
                if (m.ev.tipo == 'Encargo') _etiqueta('encargo', _corFgts),
              ]),
              const SizedBox(height: 2),
              Text(
                  'Base ${m.base == 0 ? '—' : formatarValorFolha(m.base)} → Atual ${m.atual == 0 ? '—' : formatarValorFolha(m.atual)}',
                  style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.cinzaTexto)),
              const SizedBox(height: 4),
              Container(
                width: 60,
                height: 6,
                alignment: subiu ? Alignment.centerLeft : Alignment.centerRight,
                child: Container(
                  width: larguraBarra,
                  height: 6,
                  decoration: BoxDecoration(color: cor.withOpacity(0.55), borderRadius: BorderRadius.circular(4)),
                ),
              ),
            ]),
          ),
          const SizedBox(width: 8),
          Icon(m.delta.abs() < 1 ? Icons.remove : (subiu ? Icons.arrow_upward : Icons.arrow_downward),
              size: 14, color: cor),
          const SizedBox(width: 2),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(_moedaSinal(m.delta),
                style: GoogleFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w700, color: cor)),
            if (m.pct != null)
              Text('${m.pct! >= 0 ? '+' : '−'}${(m.pct!.abs() * 100).toStringAsFixed(1)}%',
                  style: GoogleFonts.poppins(fontSize: 10.5, color: cor)),
          ]),
          const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.cinzaTexto),
        ]),
      ),
    );
  }

  Widget _etiqueta(String t, Color c) => Container(
        margin: const EdgeInsets.only(left: 6),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: c.withOpacity(0.12), borderRadius: BorderRadius.circular(10)),
        child: Text(t, style: GoogleFonts.poppins(fontSize: 10, fontWeight: FontWeight.w600, color: c)),
      );

  Future<void> _abrirSerie(_Ev ev) async {
    final meses = _mensal.length > 12 ? _mensal.sublist(_mensal.length - 12) : _mensal;
    final podeQuem = ev.tipo == 'Provento' || ev.tipo == 'Desconto';
    await showDialog<void>(
      context: context,
      builder: (ctx) => _DialogSerieEvento(
        ev: ev,
        meses: meses,
        mesAtual: _k(_ano!, _mes!),
        onQuem: podeQuem
            ? () {
                Navigator.pop(ctx);
                _abrirEvento({
                  'codigo': ev.codigo,
                  'descricao': ev.descricao,
                  'total': ev.porMes[_k(_ano!, _mes!)] ?? 0,
                });
              }
            : null,
      ),
    );
  }

  // ── Gráfico ───────────────────────────────────────────────────────────────

  List<_Ev> _topEventosCusto(List<Map<String, dynamic>> dados, int n) {
    final totais = <_Ev, double>{};
    for (final ev in _serie.values.where((e) => e.ehCusto)) {
      var s = 0.0;
      for (final m in dados) {
        s += ev.porMes[_k(m['ano'] as int, m['mes'] as int)] ?? 0;
      }
      if (s > 0) totais[ev] = s;
    }
    final l = totais.keys.toList()..sort((a, b) => totais[b]!.compareTo(totais[a]!));
    return l.take(n).toList();
  }

  Widget _grafico() {
    final dados = _mensal.length > 12 ? _mensal.sublist(_mensal.length - 12) : _mensal;

    // Modo "Eventos variáveis": se um evento sozinho passa de 50% do custo (o salário base),
    // ele sai do empilhado — senão o resto vira um filete invisível.
    _Ev? dominante;
    var top = const <_Ev>[];
    if (_modoGrafico == 1) {
      final todos = _topEventosCusto(dados, 7);
      final totalCusto = dados.fold<double>(0, (s, m) => s + _custo(m));
      if (todos.isNotEmpty && totalCusto > 0) {
        final soma = dados.fold<double>(
            0, (s, m) => s + (todos.first.porMes[_k(m['ano'] as int, m['mes'] as int)] ?? 0));
        if (soma / totalCusto > 0.5) dominante = todos.first;
      }
      top = todos.where((e) => e != dominante).take(6).toList();
    }
    double custoVis(Map<String, dynamic> m) =>
        _custo(m) - (dominante?.porMes[_k(m['ano'] as int, m['mes'] as int)] ?? 0);
    final maxY = dados.fold<double>(0, (s, m) => custoVis(m) > s ? custoVis(m) : s) * 1.15;

    // Partes empilhadas de um mês, na ordem de baixo pra cima.
    List<(String, double, Color)> partes(Map<String, dynamic> m) {
      if (_modoGrafico == 0) {
        return [
          ('Proventos', _n(m['proventos']), _cor),
          ('FGTS', _n(m['fgts']), _corFgts),
          ('Adicionais', _n(m['externos']), _corFora),
        ];
      }
      final k = _k(m['ano'] as int, m['mes'] as int);
      final out = <(String, double, Color)>[];
      var soma = 0.0;
      for (var i = 0; i < top.length; i++) {
        final v = top[i].porMes[k] ?? 0;
        soma += v;
        out.add((top[i].descricao, v, _paletaEventos[i % _paletaEventos.length]));
      }
      out.add(('Outros', math.max(0, custoVis(m) - soma), _corOutros));
      return out;
    }

    final legenda = _modoGrafico == 0
        ? [('Proventos', _cor), ('FGTS', _corFgts), ('Adicionais', _corFora)]
        : [
            for (var i = 0; i < top.length; i++) (top[i].descricao, _paletaEventos[i % _paletaEventos.length]),
            ('Outros', _corOutros),
          ];

    final selIdx = dados.indexWhere((m) => m['ano'] == _ano && m['mes'] == _mes);
    final selMes = selIdx < 0 ? null : dados[selIdx];
    List<(String, double, Color)> selPartes = [];
    if (selMes != null && _modoGrafico != 2) {
      selPartes = partes(selMes).where((e) => e.$2 > 0).toList()..sort((a, b) => b.$2.compareTo(a.$2));
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borda),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_modoGrafico == 2 ? 'O que mudou no mês' : 'Evolução do custo',
            style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.dark)),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 4, children: [
          _chip('Variação', _modoGrafico == 2, () => setState(() => _modoGrafico = 2), size: 11.5),
          _chip('Por tipo', _modoGrafico == 0, () => setState(() => _modoGrafico = 0), size: 11.5),
          _chip('Eventos variáveis', _modoGrafico == 1, () => setState(() => _modoGrafico = 1), size: 11.5),
        ]),
        const SizedBox(height: 8),
        if (_modoGrafico == 2)
          _variacaoDivergente()
        else ...[
          if (dominante != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                  'Sem "${dominante.descricao}" (a maior parte do custo é estável) — assim dá para ver o que se mexe.',
                  style: GoogleFonts.poppins(fontSize: 11.5, color: _corNeutra)),
            ),
          Wrap(spacing: 0, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            for (final l in legenda) _legenda(l.$1, l.$2),
          ]),
          const SizedBox(height: 4),
          Text('Toque numa barra para ver o mês',
              style: GoogleFonts.poppins(fontSize: 11, color: AppColors.cinzaTexto)),
          const SizedBox(height: 10),
          _BarrasEmpilhadas(
            alturas: [for (final m in dados) custoVis(m)],
            partes: [
              for (final m in dados) [for (final p in partes(m)) (p.$2, p.$3)]
            ],
            rotulos: [
              for (final m in dados) '${_mesesAbrev[(m['mes'] as int) - 1]}/${(m['ano'] as int) % 100}'
            ],
            maxY: maxY <= 0 ? 1 : maxY,
            selecionada: selIdx,
            cor: _cor,
            onTap: (i) => _escolherMes(dados[i]['ano'] as int, dados[i]['mes'] as int),
          ),
          if (selMes != null) ...[
            const SizedBox(height: 10),
            Text(
                '${_mesesNome[(selMes['mes'] as int) - 1]}/${selMes['ano']} · ${dominante == null ? 'Custo' : 'Sem ${dominante.descricao}'} ${_moeda(custoVis(selMes))}',
                style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.dark)),
            for (final p in selPartes.take(5))
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Row(children: [
                  Container(width: 8, height: 8, decoration: BoxDecoration(color: p.$3, shape: BoxShape.circle)),
                  const SizedBox(width: 6),
                  Expanded(
                      child: Text(p.$1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.cinzaTexto))),
                  Text(_moeda(p.$2), style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.dark)),
                ]),
              ),
          ],
        ],
      ]),
    );
  }

  /// Barras divergentes: cada evento sai do centro para a direita (subiu, vermelho) ou para a
  /// esquerda (caiu, verde), no tamanho da variação contra a base.
  Widget _variacaoDivergente() {
    final base = _mesesBase;
    if (base.isEmpty) {
      return Text('Ainda não há meses anteriores para comparar.',
          style: GoogleFonts.poppins(fontSize: 12.5, color: AppColors.cinzaTexto));
    }
    final l = _mudancas().where((m) => m.ev.ehCusto && m.delta.abs() >= 1).toList()
      ..sort((a, b) => b.delta.abs().compareTo(a.delta.abs()));
    final top = l.take(10).toList();
    if (top.isEmpty) {
      return Text('Sem variação nos eventos de custo em relação à $_rotuloBase.',
          style: GoogleFonts.poppins(fontSize: 12.5, color: AppColors.cinzaTexto));
    }
    final maxD = top.fold<double>(0, (s, m) => math.max(s, m.delta.abs()));
    final sobem = l.where((m) => m.delta > 0).fold<double>(0, (s, m) => s + m.delta);
    final caem = l.where((m) => m.delta < 0).fold<double>(0, (s, m) => s + m.delta);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('${_mesesNome[_mes! - 1]} contra a $_rotuloBase · as 10 maiores variações de custo',
          style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.cinzaTexto)),
      const SizedBox(height: 6),
      Wrap(spacing: 0, runSpacing: 4, children: [
        _legenda('Aumentou', _corAlta),
        _legenda('Diminuiu', _corBaixa),
      ]),
      Text('Total que subiu ${_moedaSinal(sobem)} · que caiu ${_moedaSinal(caem)}',
          style: GoogleFonts.poppins(fontSize: 11, color: AppColors.cinzaTexto)),
      const SizedBox(height: 10),
      for (final m in top)
        InkWell(
          onTap: () => _abrirSerie(m.ev),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(m.ev.descricao,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(fontSize: 12, color: AppColors.dark)),
              LayoutBuilder(builder: (context, c) {
                final meio = c.maxWidth / 2;
                // reserva espaço para o rótulo do valor ao lado da barra
                final area = math.max(0.0, meio - 92);
                final w = maxD <= 0 ? 0.0 : area * (m.delta.abs() / maxD);
                final sobe = m.delta > 0;
                final cor = sobe ? _corAlta : _corBaixa;
                final rotulo = Text('${_moedaSinal(m.delta)}${m.novo ? ' · novo' : m.zerou ? ' · zerou' : ''}',
                    style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.w600, color: cor));
                // Largura cheia: sem ela o Stack encolhe pro tracinho central (1px) e
                // corta as barras/rótulos posicionados.
                return SizedBox(
                  width: c.maxWidth,
                  height: 24,
                  child: Stack(alignment: Alignment.center, children: [
                    Container(width: 1, height: 24, color: const Color(0xFFCBD5E1)),
                    Positioned(
                      left: sobe ? meio : meio - w,
                      top: 4,
                      child: Container(
                        width: math.max(w, 2),
                        height: 16,
                        decoration:
                            BoxDecoration(color: cor.withOpacity(0.75), borderRadius: BorderRadius.circular(3)),
                      ),
                    ),
                    Positioned(
                      left: sobe ? meio + math.max(w, 2) + 6 : null,
                      right: sobe ? null : meio + math.max(w, 2) + 6,
                      top: 4,
                      child: rotulo,
                    ),
                  ]),
                );
              }),
            ]),
          ),
        ),
    ]);
  }

  Widget _legenda(String t, Color c) => Padding(
        padding: const EdgeInsets.only(right: 14),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 5),
          Text(t, style: GoogleFonts.poppins(fontSize: 11, color: AppColors.cinzaTexto)),
        ]),
      );

  // ── Listas ────────────────────────────────────────────────────────────────

  Widget _campoBusca(String hint) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          decoration: InputDecoration(
            hintText: hint,
            prefixIcon: const Icon(Icons.search_rounded, size: 20),
            isDense: true,
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
          onChanged: (v) => setState(() {
            _busca = v;
            _limite = 100;
          }),
        ),
      );

  Widget _maisBotao(int total) => total > _limite
      ? TextButton(
          onPressed: () => setState(() => _limite += 100),
          child: Text('Mostrar mais (${total - _limite} restantes)'),
        )
      : const SizedBox.shrink();

  List<Widget> _listaColabs() {
    final q = _busca.trim().toLowerCase();
    final l = _colabs
        .where((c) =>
            q.isEmpty || '${c['nome']}'.toLowerCase().contains(q) || '${c['matricula']}'.contains(q))
        .toList();
    double custo(Map<String, dynamic> c) => _n(c['proventos']) + _n(c['fgts']) + _n(c['externos']);
    l.sort(_ordemCusto
        ? (a, b) => custo(b).compareTo(custo(a))
        : (a, b) => '${a['nome']}'.compareTo('${b['nome']}'));
    return [
      Row(children: [
        Expanded(child: _campoBusca('Buscar por nome ou matrícula...')),
        const SizedBox(width: 10),
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: ChoiceChip(
            label: Text(_ordemCusto ? 'Maior custo' : 'Nome', style: GoogleFonts.poppins(fontSize: 12)),
            selected: true,
            selectedColor: _cor.withOpacity(0.12),
            onSelected: (_) => setState(() => _ordemCusto = !_ordemCusto),
          ),
        ),
      ]),
      _cartao([
        if (l.isEmpty)
          Padding(
            padding: const EdgeInsets.all(20),
            child: Text('Nenhum colaborador com folha neste mês.',
                style: GoogleFonts.poppins(fontSize: 13, color: AppColors.cinzaTexto)),
          ),
        for (var i = 0; i < l.length && i < _limite; i++)
          InkWell(
            onTap: () => _abrirColab(l[i]),
            child: Container(
              color: i.isEven ? Colors.white : const Color(0xFFF8FAFC),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${l[i]['nome'] ?? '(sem cadastro)'} · ${l[i]['matricula']}',
                        style: GoogleFonts.poppins(
                            fontSize: 12.5, fontWeight: FontWeight.w500, color: AppColors.dark)),
                    Builder(builder: (_) {
                      final p = _pessoas['${l[i]['matricula']}'];
                      final setor = '${p?['setor'] ?? ''}'.trim();
                      final ativa = '${p?['situacao'] ?? ''}' == 'A';
                      final txt = [if (setor.isNotEmpty) setor, if (p != null) _descSit(p)].join(' · ');
                      if (txt.isEmpty) return const SizedBox.shrink();
                      return Text(txt,
                          style: GoogleFonts.poppins(
                              fontSize: 11, color: (p == null || ativa) ? AppColors.cinzaTexto : AppColors.laranja));
                    }),
                    const SizedBox(height: 2),
                    Wrap(spacing: 10, children: [
                      _miniValor('Proventos', _n(l[i]['proventos'])),
                      _miniValor('FGTS', _n(l[i]['fgts'])),
                      _miniValor('Adicionais', _n(l[i]['externos']), cor: _corFora),
                    ]),
                  ]),
                ),
                const SizedBox(width: 8),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text('Custo', style: GoogleFonts.poppins(fontSize: 10.5, color: AppColors.cinzaTexto)),
                  Text(custo(l[i]) == 0 ? '—' : formatarValorFolha(custo(l[i])),
                      style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w700, color: _cor)),
                ]),
                const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.cinzaTexto),
              ]),
            ),
          ),
      ]),
      _maisBotao(l.length),
    ];
  }

  Widget _miniValor(String rotulo, double v, {Color? cor}) => Text(
      '$rotulo ${v == 0 ? '—' : formatarValorFolha(v)}',
      style: GoogleFonts.poppins(fontSize: 11, color: v == 0 ? AppColors.cinzaTexto : (cor ?? AppColors.cinzaTexto)));

  List<Widget> _listaEventos() {
    final q = _busca.trim().toLowerCase();
    final l = _eventos
        .where((e) => e['tipo'] == _tipoEvento)
        .where((e) =>
            q.isEmpty ||
            '${e['codigo']}'.toLowerCase().contains(q) ||
            '${e['descricao']}'.toLowerCase().contains(q))
        .toList()
      ..sort((a, b) => _n(b['total']).compareTo(_n(a['total'])));
    final total = l.fold<double>(0, (s, e) => s + _n(e['total']));
    final cor = _tipoEvento == 'Provento' ? AppColors.sucesso : AppColors.erro;
    return [
      Wrap(spacing: 8, children: [
        for (final t in const ['Provento', 'Desconto'])
          _chip(t == 'Provento' ? 'Proventos' : 'Descontos', _tipoEvento == t, () => setState(() => _tipoEvento = t)),
      ]),
      const SizedBox(height: 10),
      _campoBusca('Buscar evento por código ou descrição...'),
      _cartao([
        for (var i = 0; i < l.length; i++)
          InkWell(
            onTap: () => _abrirEvento(l[i]),
            child: Container(
              color: i.isEven ? Colors.white : const Color(0xFFF8FAFC),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${l[i]['descricao']}',
                        style: GoogleFonts.poppins(
                            fontSize: 12.5, fontWeight: FontWeight.w500, color: AppColors.dark)),
                    Text('${l[i]['codigo']} · ${l[i]['colaboradores']} colab.',
                        style: GoogleFonts.poppins(fontSize: 11, color: AppColors.cinzaTexto)),
                  ]),
                ),
                const SizedBox(width: 8),
                Text(formatarValorFolha(_n(l[i]['total'])),
                    style: GoogleFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w600, color: cor)),
                const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.cinzaTexto),
              ]),
            ),
          ),
        if (l.isEmpty)
          Padding(
            padding: const EdgeInsets.all(20),
            child: Text('Nenhum evento.', style: GoogleFonts.poppins(fontSize: 13, color: AppColors.cinzaTexto)),
          ),
        Container(
          color: const Color(0xFFF1F5F9),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(children: [
            Expanded(child: Text('Total', style: GoogleFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w700))),
            Text(_moeda(total), style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w700, color: cor)),
          ]),
        ),
      ]),
    ];
  }

  List<Widget> _listaExternos() {
    final nomes = {for (final c in _colabs) '${c['matricula']}': '${c['nome']}'};
    final total = _externos.fold<double>(0, (s, e) => s + _n(e['valor']));
    if (_externos.isEmpty) return [_vazio('Nenhum adicional neste mês.')];
    return [
      _cartao([
        for (var i = 0; i < _externos.length; i++)
          Container(
            color: i.isEven ? Colors.white : const Color(0xFFF8FAFC),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${nomes['${_externos[i]['matricula']}'] ?? 'Matrícula ${_externos[i]['matricula']}'}',
                      style: GoogleFonts.poppins(
                          fontSize: 12.5, fontWeight: FontWeight.w500, color: AppColors.dark)),
                  Text('${_externos[i]['descricao']}',
                      style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.cinzaTexto)),
                ]),
              ),
              const SizedBox(width: 8),
              Text(formatarValorFolha(_n(_externos[i]['valor'])),
                  style: GoogleFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w600, color: _corFora)),
            ]),
          ),
        Container(
          color: const Color(0xFFF1F5F9),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(children: [
            Expanded(
                child: Text('Total de adicionais', style: GoogleFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w700))),
            Text(_moeda(total), style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w700, color: _corFora)),
          ]),
        ),
      ]),
    ];
  }

  // ── Detalhes ──────────────────────────────────────────────────────────────

  Future<void> _abrirEvento(Map<String, dynamic> e) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _DialogEventoPorSetor(
        titulo: '${e['codigo']} · ${e['descricao']}',
        pessoas: _pessoas,
        descSit: _descSit,
        carregar: () => _api.folhaEquipeEventoDetalhe(_mats, _ano!, _mes!, '${e['codigo']}'),
      ),
    );
  }

  Future<void> _abrirColab(Map<String, dynamic> c) async {
    final mat = '${c['matricula']}';
    await showDialog<void>(
      context: context,
      builder: (_) => _DialogCarrega(
        titulo: '${c['nome'] ?? 'Matrícula $mat'} · ${_mesesNome[_mes! - 1]}/$_ano'
            '${_pessoas[mat] == null ? '' : '\n${_descSit(_pessoas[mat])}${'${_pessoas[mat]?['setor'] ?? ''}'.isEmpty ? '' : ' · ${_pessoas[mat]?['setor']}'}'}',
        carregar: () async {
          final ev = await _api.folhaEquipeEventos([mat], _ano!, _mes!);
          final ex = await _api.listarExternosDoGrupo([mat], _ano!, _mes!);
          return [
            for (final e in ev.where((e) => e['tipo'] == 'Provento'))
              ('${e['descricao']}', 'Provento', _n(e['total']), false),
            for (final e in ex) ('${e['descricao']}', 'Por fora', _n(e['valor']), false),
            for (final e in ev.where((e) => e['tipo'] == 'Desconto'))
              ('${e['descricao']}', 'Desconto', _n(e['total']), true),
            ('FGTS do mês', 'Encargo', _n(c['fgts']), false),
          ];
        },
      ),
    );
  }
}

/// Quem recebeu o evento, AGRUPADO POR SETOR (com subtotal) e com a situação de cada pessoa.
class _DialogEventoPorSetor extends StatefulWidget {
  final String titulo;
  final Map<String, Map<String, dynamic>> pessoas;
  final String Function(Map<String, dynamic>?) descSit;
  final Future<List<Map<String, dynamic>>> Function() carregar;
  const _DialogEventoPorSetor(
      {required this.titulo, required this.pessoas, required this.descSit, required this.carregar});

  @override
  State<_DialogEventoPorSetor> createState() => _DialogEventoPorSetorState();
}

class _DialogEventoPorSetorState extends State<_DialogEventoPorSetor> {
  bool _carregando = true;
  String? _erro;
  List<Map<String, dynamic>> _linhas = [];

  @override
  void initState() {
    super.initState();
    widget.carregar().then((l) {
      if (!mounted) return;
      setState(() {
        _linhas = l;
        _carregando = false;
      });
    }).catchError((e) {
      if (!mounted) return;
      setState(() {
        _erro = '$e';
        _carregando = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final grupos = <String, List<Map<String, dynamic>>>{};
    for (final r in _linhas) {
      final setor = '${widget.pessoas['${r['matricula']}']?['setor'] ?? ''}'.trim();
      grupos.putIfAbsent(setor.isEmpty ? 'Sem setor' : setor, () => []).add(r);
    }
    double total(List<Map<String, dynamic>> l) => l.fold<double>(0, (s, r) => s + _n(r['valor']));
    final setores = grupos.keys.toList()..sort((a, b) => total(grupos[b]!).compareTo(total(grupos[a]!)));
    return AlertDialog(
      title: Text(widget.titulo, style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w700)),
      content: SizedBox(
        width: double.maxFinite,
        height: 460,
        child: _carregando
            ? const Center(child: CircularProgressIndicator(color: _cor))
            : _erro != null
                ? Text(_erro!, style: GoogleFonts.poppins(fontSize: 12.5))
                : ListView(children: [
                    for (final setor in setores) ...[
                      Container(
                        color: const Color(0xFFF1F5F9),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        child: Row(children: [
                          Expanded(
                            child: Text('$setor (${grupos[setor]!.length})',
                                style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.dark)),
                          ),
                          Text(formatarValorFolha(total(grupos[setor]!)),
                              style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w700, color: _cor)),
                        ]),
                      ),
                      for (final r in grupos[setor]!)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          child: Row(children: [
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('${r['nome'] ?? '(sem cadastro)'} · ${r['matricula']}',
                                    style: GoogleFonts.poppins(fontSize: 12.5, color: AppColors.dark)),
                                if (widget.pessoas['${r['matricula']}'] != null)
                                  Text(widget.descSit(widget.pessoas['${r['matricula']}']),
                                      style: GoogleFonts.poppins(
                                          fontSize: 11,
                                          color: '${widget.pessoas['${r['matricula']}']?['situacao']}' == 'A'
                                              ? AppColors.cinzaTexto
                                              : AppColors.laranja)),
                              ]),
                            ),
                            Text(formatarValorFolha(_n(r['valor'])),
                                style: GoogleFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w600)),
                          ]),
                        ),
                    ],
                  ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fechar'))],
    );
  }
}

/// Barras (empilhadas) por mês, sem pacote de gráfico. Toque numa barra para escolher o mês.
class _BarrasEmpilhadas extends StatelessWidget {
  final List<double> alturas;
  final List<List<(double, Color)>> partes; // por barra, de baixo pra cima
  final List<String> rotulos;
  final double maxY;
  final int selecionada;
  final Color cor;
  final void Function(int) onTap;
  final double altura;
  final bool empilhar;
  const _BarrasEmpilhadas({
    required this.alturas,
    required this.partes,
    required this.rotulos,
    required this.maxY,
    required this.selecionada,
    required this.cor,
    required this.onTap,
    this.altura = 200,
    this.empilhar = true,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final n = alturas.length;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) {
          if (n == 0) return;
          const eixo = 40.0;
          final w = (c.maxWidth - eixo) / n;
          final i = ((d.localPosition.dx - eixo) / w).floor();
          if (i >= 0 && i < n) onTap(i);
        },
        child: CustomPaint(
          size: Size(c.maxWidth, altura),
          painter: _BarrasPainter(
            alturas: alturas,
            partes: partes,
            rotulos: rotulos,
            maxY: maxY,
            selecionada: selecionada,
            cor: cor,
            empilhar: empilhar,
          ),
        ),
      );
    });
  }
}

class _BarrasPainter extends CustomPainter {
  final List<double> alturas;
  final List<List<(double, Color)>> partes;
  final List<String> rotulos;
  final double maxY;
  final int selecionada;
  final Color cor;
  final bool empilhar;
  _BarrasPainter({
    required this.alturas,
    required this.partes,
    required this.rotulos,
    required this.maxY,
    required this.selecionada,
    required this.cor,
    required this.empilhar,
  });

  void _texto(Canvas canvas, String t, Offset pos, {double size = 9.5, bool bold = false, Color? cor, bool direita = false, bool centro = false}) {
    final tp = TextPainter(
      text: TextSpan(
          text: t,
          style: TextStyle(
              fontSize: size,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
              color: cor ?? AppColors.cinzaTexto)),
      textDirection: TextDirection.ltr,
    )..layout();
    var dx = pos.dx;
    if (direita) dx -= tp.width;
    if (centro) dx -= tp.width / 2;
    tp.paint(canvas, Offset(dx, pos.dy));
  }

  @override
  void paint(Canvas canvas, Size size) {
    const eixo = 40.0;
    const rodape = 18.0;
    final h = size.height - rodape;
    final n = alturas.length;
    if (n == 0) return;
    final grade = Paint()
      ..color = _borda
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final y = h - h * i / 4;
      canvas.drawLine(Offset(eixo, y), Offset(size.width, y), grade);
      if (i < 4) _texto(canvas, _compacto(maxY * i / 4), Offset(eixo - 4, y - 6), direita: true, size: 9);
    }
    final w = (size.width - eixo) / n;
    final largura = math.min(22.0, w * 0.62);
    for (var i = 0; i < n; i++) {
      final cx = eixo + w * i + w / 2;
      final sel = i == selecionada;
      var acc = 0.0;
      final base = alturas[i];
      if (empilhar) {
        for (final p in partes[i]) {
          if (p.$1 <= 0) continue;
          final y0 = h - h * (acc / maxY);
          final y1 = h - h * ((acc + p.$1) / maxY);
          canvas.drawRect(
              Rect.fromLTRB(cx - largura / 2, y1, cx + largura / 2, y0),
              Paint()..color = sel ? p.$2 : p.$2.withOpacity(0.55));
          acc += p.$1;
        }
      } else {
        canvas.drawRect(
            Rect.fromLTRB(cx - largura / 2, h - h * (base / maxY), cx + largura / 2, h),
            Paint()..color = sel ? cor : cor.withOpacity(0.4));
      }
      _texto(canvas, rotulos[i], Offset(cx, h + 4),
          centro: true, bold: sel, cor: sel ? cor : AppColors.cinzaTexto, size: w < 28 ? 8 : 9.5);
    }
  }

  @override
  bool shouldRepaint(covariant _BarrasPainter old) => true;
}

/// Evolução de um evento nos últimos meses: barras + tabela com a variação mês a mês.
class _DialogSerieEvento extends StatelessWidget {
  final _Ev ev;
  final List<Map<String, dynamic>> meses; // ascendente
  final String mesAtual;
  final VoidCallback? onQuem;
  const _DialogSerieEvento({required this.ev, required this.meses, required this.mesAtual, this.onQuem});

  @override
  Widget build(BuildContext context) {
    final valores = [for (final m in meses) ev.porMes[_k(m['ano'] as int, m['mes'] as int)] ?? 0.0];
    final maxY = valores.fold<double>(0, math.max) * 1.2;
    final cor = ev.tipo == 'Desconto'
        ? AppColors.erro
        : ev.tipo == 'Por fora'
            ? _corFora
            : ev.tipo == 'Encargo'
                ? _corFgts
                : _cor;
    final selIdx = meses.indexWhere((m) => _k(m['ano'] as int, m['mes'] as int) == mesAtual);
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: Text(ev.descricao, style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w700)),
      content: SizedBox(
        width: double.maxFinite,
        height: 400,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _BarrasEmpilhadas(
            alturas: valores,
            partes: [for (final v in valores) [(v, cor)]],
            rotulos: [
              for (final m in meses) '${_mesesAbrev[(m['mes'] as int) - 1]}/${(m['ano'] as int) % 100}'
            ],
            maxY: maxY <= 0 ? 1 : maxY,
            selecionada: selIdx,
            cor: cor,
            empilhar: false,
            altura: 150,
            onTap: (_) {},
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.separated(
              itemCount: meses.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, idx) {
                final i = meses.length - 1 - idx; // mais recente primeiro
                final v = valores[i];
                final ant = i > 0 ? valores[i - 1] : null;
                final d = ant == null ? null : v - ant;
                final dc = d == null || d.abs() < 1
                    ? _corNeutra
                    : ev.tipo == 'Desconto'
                        ? _corNeutra
                        : (d > 0 ? _corAlta : _corBaixa);
                final atual = _k(meses[i]['ano'] as int, meses[i]['mes'] as int) == mesAtual;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(children: [
                    Expanded(
                      child: Text('${_mesesNome[(meses[i]['mes'] as int) - 1]} / ${meses[i]['ano']}',
                          style: GoogleFonts.poppins(
                              fontSize: 12, fontWeight: atual ? FontWeight.w700 : FontWeight.w400)),
                    ),
                    Text(v == 0 ? '—' : formatarValorFolha(v),
                        textAlign: TextAlign.right,
                        style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w600)),
                    SizedBox(
                      width: 92,
                      child: Text(d == null ? '' : _moedaSinal(d),
                          textAlign: TextAlign.right,
                          style: GoogleFonts.poppins(fontSize: 11.5, fontWeight: FontWeight.w600, color: dc)),
                    ),
                  ]),
                );
              },
            ),
          ),
        ]),
      ),
      actions: [
        if (onQuem != null) TextButton(onPressed: onQuem, child: const Text('Quem recebeu neste mês')),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fechar')),
      ],
    );
  }
}

/// Janela simples: carrega uma lista de linhas (título, subtítulo, valor, negativo?).
class _DialogCarrega extends StatefulWidget {
  final String titulo;
  final Future<List<(Object, String, double, bool)>> Function() carregar;
  const _DialogCarrega({required this.titulo, required this.carregar});

  @override
  State<_DialogCarrega> createState() => _DialogCarregaState();
}

class _DialogCarregaState extends State<_DialogCarrega> {
  bool _carregando = true;
  String? _erro;
  List<(Object, String, double, bool)> _linhas = [];

  @override
  void initState() {
    super.initState();
    widget.carregar().then((l) {
      if (!mounted) return;
      setState(() {
        _linhas = l;
        _carregando = false;
      });
    }).catchError((e) {
      if (!mounted) return;
      setState(() {
        _erro = '$e';
        _carregando = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: Text(widget.titulo, style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w700)),
      content: SizedBox(
        width: double.maxFinite,
        height: 400,
        child: _carregando
            ? const Center(child: CircularProgressIndicator(color: _cor))
            : _erro != null
                ? Text(_erro!, style: GoogleFonts.poppins(fontSize: 12.5))
                : ListView.separated(
                    itemCount: _linhas.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final l = _linhas[i];
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(children: [
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('${l.$1}',
                                  style: GoogleFonts.poppins(fontSize: 12.5, color: AppColors.dark)),
                              Text(l.$2 == 'Por fora' ? 'Adicional' : l.$2, style: GoogleFonts.poppins(fontSize: 11, color: AppColors.cinzaTexto)),
                            ]),
                          ),
                          const SizedBox(width: 8),
                          Text(formatarValorFolha(l.$3),
                              style: GoogleFonts.poppins(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: l.$4 ? AppColors.erro : AppColors.dark)),
                        ]),
                      );
                    },
                  ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fechar'))],
    );
  }
}
