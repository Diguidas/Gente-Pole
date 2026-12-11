import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/app_theme.dart';
import '../../models/colaborador_model.dart';
import '../../services/api_service.dart';
import '../../widgets/app_bar_gradiente.dart';

const _cor = Color(0xFF0EA5E9);

String _semZeros(String m) => m.trim().replaceFirst(RegExp(r'^0+(?=\d)'), '');

/// O RM de férias é da coligada 5 (a mesma matrícula pode existir em outra empresa, por isso a empresa conta).
bool _ehEmpresa5(ColaboradorModel c) => (c.empresa ?? '').trim().isEmpty || (c.empresa ?? '').trim() == '5';

DateTime? _d(dynamic v) {
  final s = '${v ?? ''}';
  return s.length >= 10 ? DateTime.tryParse(s.substring(0, 10)) : null;
}

String _fmt(DateTime? d) => d == null
    ? '—'
    : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

/// Gestão de Férias (gestor): mostra a equipe com o período aquisitivo, desde quando cada um pode tirar e até quando
/// pode começar, e deixa o gestor PROGRAMAR as férias (início, dias, venda). A solicitação chega ao DP.
/// Avisa quando outra pessoa da equipe já está de férias no mesmo período.
class FeriasGestorScreen extends StatefulWidget {
  const FeriasGestorScreen({super.key});

  @override
  State<FeriasGestorScreen> createState() => _FeriasGestorScreenState();
}

class _FeriasGestorScreenState extends State<FeriasGestorScreen> {
  final _api = ApiService();
  final _buscaCtrl = TextEditingController();
  bool _carregando = true;
  String? _erro;
  String _matriculaGestor = '';
  List<ColaboradorModel> _equipe = [];
  Map<String, Map<String, dynamic>> _dados = {}; // matrícula sem zeros -> info do RM
  List<Map<String, dynamic>> _solic = []; // solicitações (da equipe)
  String _filtro = 'todos'; // todos | preparar | programadas | tiraram

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _buscaCtrl.dispose();
    super.dispose();
  }

  void _aviso(String msg, {bool erro = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: GoogleFonts.poppins(color: Colors.white)),
      backgroundColor: erro ? AppColors.erro : AppColors.sucesso,
      behavior: SnackBarBehavior.floating,
    ));
  }

  static String _msgErro(Object e) {
    final t = '$e';
    return RegExp(r'message: ([^,}]+)').firstMatch(t)?.group(1) ?? t.replaceFirst('Exception: ', '');
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final colab = _api.colaboradorAtual;
      if (colab != null) _matriculaGestor = _semZeros(colab.matricula);
      if (colab == null) {
        setState(() {
          _erro = 'Seu cadastro não foi encontrado.';
          _carregando = false;
        });
        return;
      }
      final equipe = (await _api.buscarMinhaEquipe()).toList()..sort((a, b) => a.nome.compareTo(b.nome));
      final r = await Future.wait([
        _api.feriasEquipe([for (final c in equipe) if (_ehEmpresa5(c)) c.matricula]),
        _api.feriasSolicitacoes().catchError((_) => <Map<String, dynamic>>[]),
      ]);
      if (!mounted) return;
      final rm = r[0] as Map<String, dynamic>;
      if (rm['ok'] != true) {
        setState(() {
          _equipe = equipe;
          _erro = '${rm['mensagem'] ?? 'Não foi possível consultar o RM.'}';
          _carregando = false;
        });
        return;
      }
      final pessoas = Map<String, dynamic>.from((rm['pessoas'] as Map?) ?? {});
      setState(() {
        _equipe = equipe;
        _dados = {for (final e in pessoas.entries) e.key: Map<String, dynamic>.from(e.value as Map)};
        _solic = r[1] as List<Map<String, dynamic>>;
        _carregando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = 'Erro ao carregar: $e';
        _carregando = false;
      });
    }
  }

  // ── Dados por pessoa ───────────────────────────────────────────────────────
  Map<String, dynamic>? _info(ColaboradorModel c) => _ehEmpresa5(c) ? _dados[_semZeros(c.matricula)] : null;

  List<Map<String, dynamic>> _solicDe(ColaboradorModel c, {bool soAtivas = true}) => _solic
      .where((s) =>
          _semZeros('${s['colaborador_matricula']}') == _semZeros(c.matricula) &&
          ('${s['empresa'] ?? ''}'.trim().isEmpty ? '5' : '${s['empresa']}'.trim()) == ((c.empresa ?? '').trim().isEmpty ? '5' : c.empresa!.trim()) &&
          (!soAtivas || s['status'] == 'pendente' || s['status'] == 'aprovada'))
      .toList();

  bool _preparar(ColaboradorModel c) {
    final i = _info(c);
    if (i == null) return false;
    return i['preparar'] == true && _solicDe(c).isEmpty;
  }

  bool _programada(ColaboradorModel c) => _info(c)?['situacao'] == 'programada' || _solicDe(c).isNotEmpty;

  bool _tirou(ColaboradorModel c) => _info(c)?['tirouEsteAno'] == true;

  List<ColaboradorModel> get _lista {
    final q = _buscaCtrl.text.trim().toLowerCase();
    var l = _equipe.where((c) => q.isEmpty || '${c.nome} ${c.matricula} ${c.cargo ?? ''} ${c.setor ?? ''}'.toLowerCase().contains(q)).toList();
    l = switch (_filtro) {
      'preparar' => l.where(_preparar).toList(),
      'programadas' => l.where(_programada).toList(),
      'tiraram' => l.where(_tirou).toList(),
      _ => l,
    };
    int ordem(ColaboradorModel c) {
      final i = _info(c);
      if (i == null) return 9999;
      final s = '${i['situacao']}';
      final base = switch (s) { 'vencido' => 0, 'pode_tirar' => 1, 'em_aquisicao' => 2, 'programada' => 3, _ => 4 };
      return base * 1000 + ((i['diasParaDireito'] as num?)?.toInt() ?? 999).clamp(-500, 500) + 500;
    }

    l.sort((a, b) => ordem(a).compareTo(ordem(b)));
    return l;
  }

  // ── Conflitos: outras pessoas da equipe de férias no mesmo período ─────────
  List<({String nome, String quando, String origem})> _conflitos(ColaboradorModel alvo, DateTime ini, DateTime fim) {
    final out = <({String nome, String quando, String origem})>[];
    bool sobrepoe(DateTime a, DateTime b) => !(b.isBefore(ini) || a.isAfter(fim));
    final vistos = <String>{};
    for (final c in _equipe) {
      if (_semZeros(c.matricula) == _semZeros(alvo.matricula)) continue;
      final i = _info(c);
      for (final f in List<Map<String, dynamic>>.from(((i?['ferias'] as List?) ?? []).map((x) => Map<String, dynamic>.from(x as Map)))) {
        final a = _d(f['inicio']), b = _d(f['fim']);
        if (a == null || b == null || !sobrepoe(a, b)) continue;
        final chave = '${c.matricula}|${f['inicio']}';
        if (vistos.add(chave)) out.add((nome: c.nome, quando: '${_fmt(a)} a ${_fmt(b)}', origem: 'marcada no RM'));
      }
      for (final s in _solicDe(c)) {
        final a = _d(s['data_inicio']), b = _d(s['data_fim']);
        if (a == null || b == null || !sobrepoe(a, b)) continue;
        final chave = '${c.matricula}|${s['data_inicio']}';
        if (vistos.add(chave)) {
          out.add((nome: c.nome, quando: '${_fmt(a)} a ${_fmt(b)}', origem: s['status'] == 'aprovada' ? 'aprovada pelo DP' : 'solicitada, aguardando o DP'));
        }
      }
    }
    return out;
  }

  // ── Programar férias ───────────────────────────────────────────────────────
  Future<void> _programar(ColaboradorModel c) async {
    final i = _info(c);
    final periodo = i?['periodo'] as Map?;
    final fimPer = _d(periodo?['fim']);
    final iniPer = _d(periodo?['inicio']);
    final direito = _d(i?['direitoApartir']);
    final limite = _d(i?['limite']);
    final hoje = DateTime.now();
    final hoje0 = DateTime(hoje.year, hoje.month, hoje.day);
    final primeiro = (direito != null && direito.isAfter(hoje0)) ? direito : hoje0;

    DateTime? inicio;
    var dias = 30;
    var abono = false;
    final obs = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setD) {
        final fim = inicio?.add(Duration(days: dias - 1));
        final conflitos = (inicio == null || fim == null) ? const <({String nome, String quando, String origem})>[] : _conflitos(c, inicio!, fim);
        return AlertDialog(
          title: Text('Programar férias · ${c.nome.split(' ').first}',
              style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 16)),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (fimPer != null)
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(10)),
                    child: Text(
                        'Período aquisitivo ${_fmt(iniPer)} a ${_fmt(fimPer)}.\n'
                        'Pode começar a tirar a partir de ${_fmt(direito)} e até ${_fmt(limite)}.',
                        style: GoogleFonts.poppins(fontSize: 12, color: AppColors.dark)),
                  ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: ctx,
                      initialDate: inicio ?? primeiro,
                      firstDate: primeiro,
                      lastDate: limite ?? hoje0.add(const Duration(days: 365)),
                      helpText: 'Primeiro dia das férias',
                    );
                    if (d != null) setD(() => inicio = d);
                  },
                  icon: const Icon(Icons.event_rounded, size: 18),
                  label: Text(inicio == null ? 'Escolher o primeiro dia *' : 'Início: ${_fmt(inicio)}', style: GoogleFonts.poppins(fontSize: 13)),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  value: dias,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: 'Dias de gozo', isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
                  items: [for (final n in const [30, 20, 15, 14, 10, 5]) DropdownMenuItem(value: n, child: Text('$n dias', style: GoogleFonts.poppins(fontSize: 13)))],
                  onChanged: (v) => setD(() {
                    dias = v ?? 30;
                    if (dias > 20) abono = false;
                  }),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Vender 10 dias (abono)', style: GoogleFonts.poppins(fontSize: 13)),
                  subtitle: Text(dias > 20 ? 'Só com até 20 dias de gozo (20 + 10 = 30).' : 'O colaborador recebe 10 dias em dinheiro.',
                      style: GoogleFonts.poppins(fontSize: 11, color: AppColors.cinzaTexto)),
                  value: abono,
                  activeColor: _cor,
                  onChanged: dias > 20 ? null : (v) => setD(() => abono = v),
                ),
                if (inicio != null && fim != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                        'Férias de ${_fmt(inicio)} a ${_fmt(fim)} (volta em ${_fmt(fim.add(const Duration(days: 1)))})'
                        '${abono ? ' · mais 10 dias vendidos' : ''}.',
                        style: GoogleFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.dark)),
                  ),
                if (conflitos.isNotEmpty)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFF59E0B)),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        const Icon(Icons.warning_amber_rounded, size: 18, color: Color(0xFFB45309)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text('Atenção: já tem gente da equipe de férias nesse período',
                              style: GoogleFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w700, color: const Color(0xFF92400E))),
                        ),
                      ]),
                      const SizedBox(height: 4),
                      for (final x in conflitos)
                        Text('• ${x.nome}: ${x.quando} (${x.origem})', style: GoogleFonts.poppins(fontSize: 12, color: const Color(0xFF92400E))),
                    ]),
                  ),
                TextField(
                  controller: obs,
                  maxLines: 2,
                  maxLength: 300,
                  style: GoogleFonts.poppins(fontSize: 13),
                  decoration: InputDecoration(labelText: 'Observação para o DP (opcional)', isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
                ),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            ElevatedButton(
              onPressed: inicio == null ? null : () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                  backgroundColor: conflitos.isEmpty ? _cor : const Color(0xFFF59E0B), foregroundColor: Colors.white),
              child: Text(conflitos.isEmpty ? 'Enviar ao DP' : 'Enviar mesmo assim'),
            ),
          ],
        );
      }),
    );
    final obsTxt = obs.text.trim();
    // sem dispose: o TextField ainda está na animação de saída do diálogo (assert _dependents.isEmpty)
    if (ok != true || inicio == null) return;
    try {
      await _api.feriasSolicitar(
        colaboradorId: c.id,
        inicioPeriodo: iniPer,
        fimPeriodo: fimPer,
        dataInicio: inicio!,
        diasGozo: dias,
        abono: abono,
        observacao: obsTxt,
      );
      _aviso('Solicitação enviada ao DP.');
      final s = await _api.feriasSolicitacoes().catchError((_) => <Map<String, dynamic>>[]);
      if (mounted) setState(() => _solic = s);
    } catch (e) {
      _aviso(_msgErro(e), erro: true);
    }
  }

  Future<void> _cancelar(Map<String, dynamic> s) async {
    try {
      await _api.feriasCancelar((s['id'] as num).toInt());
      _aviso('Solicitação cancelada.');
      final l = await _api.feriasSolicitacoes().catchError((_) => <Map<String, dynamic>>[]);
      if (mounted) setState(() => _solic = l);
    } catch (e) {
      _aviso(_msgErro(e), erro: true);
    }
  }

  // ── Agendadas e histórico de uma pessoa ────────────────────────────────────
  List<Map<String, dynamic>> _feriasDe(ColaboradorModel c) => [
        for (final x in ((_info(c)?['ferias'] as List?) ?? [])) Map<String, dynamic>.from(x as Map)
      ];

  /// Férias do RM que ainda não terminaram (agendadas ou em andamento).
  List<Map<String, dynamic>> _agendadas(ColaboradorModel c) {
    final hoje = DateTime.now();
    final h0 = DateTime(hoje.year, hoje.month, hoje.day);
    return _feriasDe(c).where((f) {
      final fim = _d(f['fim']);
      return fim != null && !fim.isBefore(h0);
    }).toList();
  }

  String _situacaoTexto(Map<String, dynamic> f) {
    final fim = _d(f['fim']);
    final ini = _d(f['inicio']);
    final hoje = DateTime.now();
    final h0 = DateTime(hoje.year, hoje.month, hoje.day);
    if (ini != null && fim != null && !h0.isBefore(ini) && !h0.isAfter(fim)) return 'Em andamento';
    if (fim != null && fim.isBefore(h0)) return 'Gozada';
    return 'Agendada';
  }

  Future<void> _abrirDetalhe(ColaboradorModel c) async {
    final i = _info(c);
    final todas = _feriasDe(c);
    final agendadasRm = _agendadas(c)..sort((a, b) => '${a['inicio']}'.compareTo('${b['inicio']}'));
    final gozadas = todas.where((f) => !agendadasRm.contains(f)).toList()
      ..sort((a, b) => '${b['inicio']}'.compareTo('${a['inicio']}'));
    final pedidas = _solicDe(c)..sort((a, b) => '${a['data_inicio']}'.compareTo('${b['data_inicio']}'));
    final periodo = i?['periodo'] as Map?;

    Widget linha(Map<String, dynamic> f, {bool gozada = false}) {
      final abono = (f['abono'] as num?)?.toInt() ?? 0;
      final st = _situacaoTexto(f);
      final cor = st == 'Gozada' ? AppColors.cinzaTexto : (st == 'Em andamento' ? AppColors.sucesso : _cor);
      return Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(border: Border.all(color: const Color(0xFFE2E8F0)), borderRadius: BorderRadius.circular(10)),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${_fmt(_d(f['inicio']))} a ${_fmt(_d(f['fim']))}',
                  style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w700)),
              Text(
                  '${f['dias'] ?? '—'} dias${abono > 0 ? ' + venda de $abono' : ''}'
                  '${f['fimperaquis'] == null ? '' : ' · período até ${_fmt(_d(f['fimperaquis']))}'}',
                  style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.cinzaTexto)),
            ]),
          ),
          _selo(st, cor),
        ]),
      );
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620, maxHeight: 680),
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(c.nome, style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w700)),
                    Text('${c.cargo ?? ''} · ${c.setor ?? ''}', style: GoogleFonts.poppins(fontSize: 12, color: AppColors.cinzaTexto)),
                  ]),
                ),
                IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close, size: 20)),
              ]),
              // Só o cabeçalho (nome + fechar) fica fixo; o resto rola junto (senão estoura em tela baixa).
              Flexible(
                child: SingleChildScrollView(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (periodo != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6, bottom: 4),
                        child: Text(
                            'Período aquisitivo atual: ${_fmt(_d(periodo['inicio']))} a ${_fmt(_d(periodo['fim']))}'
                            '${i?['direitoApartir'] == null ? '' : ' · direito a partir de ${_fmt(_d(i?['direitoApartir']))}'}'
                            '${i?['limite'] == null ? '' : ' · começar até ${_fmt(_d(i?['limite']))}'}',
                            style: GoogleFonts.poppins(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.dark)),
                      ),
                    if (_linhaPrazo(c).isNotEmpty)
                      Text(_linhaPrazo(c), style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.dark)),
                    if (i?['ultimaTirada'] is Map)
                      Text('Última vez: ${_fmt(_d((i!['ultimaTirada'] as Map)['inicio']))} a ${_fmt(_d((i['ultimaTirada'] as Map)['fim']))}',
                          style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.cinzaTexto)),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: ElevatedButton.icon(
                        onPressed: _podeProgramar(c)
                            ? () {
                                Navigator.pop(ctx);
                                _programar(c);
                              }
                            : null,
                        icon: const Icon(Icons.event_available_rounded, size: 17),
                        label: Text('Programar férias', style: GoogleFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w600)),
                        style: ElevatedButton.styleFrom(backgroundColor: _cor, foregroundColor: Colors.white),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text('Agendadas (ainda não gozadas)', style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    if (agendadasRm.isEmpty && pedidas.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text('Nenhuma férias agendada.', style: GoogleFonts.poppins(fontSize: 12, color: AppColors.cinzaTexto)),
                      ),
                    for (final f in agendadasRm) linha(f),
                    for (final s in pedidas)
                      Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                        decoration: BoxDecoration(
                            color: const Color(0xFFFFFBEB),
                            border: Border.all(color: const Color(0xFFF59E0B).withOpacity(.5)),
                            borderRadius: BorderRadius.circular(10)),
                        child: Row(children: [
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('${_fmt(_d(s['data_inicio']))} a ${_fmt(_d(s['data_fim']))}',
                                  style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w700)),
                              Text('${s['dias_gozo']} dias${s['abono'] == true ? ' + venda de 10' : ''} · pedido no Gente Pole (ainda não está no RM)',
                                  style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.cinzaTexto)),
                            ]),
                          ),
                          _selo(s['status'] == 'aprovada' ? 'Aprovada pelo DP' : 'Aguardando o DP',
                              s['status'] == 'aprovada' ? AppColors.sucesso : AppColors.amarelo),
                        ]),
                      ),
                    const SizedBox(height: 10),
                    Text('Histórico (já gozadas)', style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    if (gozadas.isEmpty)
                      Text('Sem férias gozadas nos últimos 3 anos no RM.', style: GoogleFonts.poppins(fontSize: 12, color: AppColors.cinzaTexto)),
                    for (final f in gozadas) linha(f, gozada: true),
                  ]),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  // ── Visual ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FC),
      appBar: AppBarGradiente(
        titulo: 'Gestão de Férias',
        actions: [
          IconButton(
            tooltip: 'Atualizar',
            onPressed: _carregar,
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
        child: _carregando
            ? const Center(child: CircularProgressIndicator(color: _cor))
            : _erro != null
                ? Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(_erro!, textAlign: TextAlign.center, style: GoogleFonts.poppins(color: AppColors.erro)),
                      const SizedBox(height: 10),
                      OutlinedButton(onPressed: _carregar, child: const Text('Tentar de novo')),
                    ]),
                  )
                : RefreshIndicator(onRefresh: _carregar, color: _cor, child: _corpo()),
      ),
    );
  }

  Widget _corpo() {
    final lista = _lista;
    final minhas = _solic.where((s) => _semZeros('${s['gestor_matricula']}') == _matriculaGestor).toList();

    Widget kpi(String rotulo, int qtd, Color c, String chave) => InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() => _filtro = _filtro == chave ? 'todos' : chave),
          child: Container(
            width: 156,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: c.withOpacity(.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _filtro == chave ? c : c.withOpacity(.25), width: _filtro == chave ? 1.6 : 1),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$qtd', style: GoogleFonts.poppins(fontSize: 22, fontWeight: FontWeight.w700, color: c, height: 1.1)),
              Text(rotulo, style: GoogleFonts.poppins(fontSize: 11.5, fontWeight: FontWeight.w600, color: c)),
            ]),
          ),
        );

    // Tudo numa lista só: com o topo fixo, teclado aberto (busca) ou tela baixa estouravam o Column.
    return ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.only(bottom: 24), children: [
      Text('Veja quando cada pessoa da equipe pode tirar férias e programe. O pedido vai para o DP.',
          style: GoogleFonts.poppins(fontSize: 12.5, color: AppColors.cinzaTexto)),
      const SizedBox(height: 14),
      Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
        kpi('Precisam se preparar', _equipe.where(_preparar).length, AppColors.laranja, 'preparar'),
        kpi('Com férias programadas', _equipe.where(_programada).length, _cor, 'programadas'),
        kpi('Já tiraram este ano', _equipe.where(_tirou).length, AppColors.sucesso, 'tiraram'),
        SizedBox(
          width: double.infinity,
          child: TextField(
            controller: _buscaCtrl,
            onChanged: (_) => setState(() {}),
            style: GoogleFonts.poppins(fontSize: 13),
            decoration: InputDecoration(
              hintText: 'Buscar nome, cargo ou setor',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              isDense: true,
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ),
      ]),
      const SizedBox(height: 10),
      if (minhas.isNotEmpty) ...[
        Text('Suas solicitações', style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        for (final s in minhas.take(12)) _linhaSolicitacao(s),
        const SizedBox(height: 14),
      ],
      Text('Equipe (${lista.length})', style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w700)),
      const SizedBox(height: 6),
      if (lista.isEmpty)
        Padding(
          padding: const EdgeInsets.all(24),
          child: Center(child: Text('Ninguém com esses filtros.', style: GoogleFonts.poppins(color: AppColors.cinzaTexto))),
        ),
      for (final c in lista) ...[_cartao(c), const SizedBox(height: 8)],
    ]);
  }

  Widget _selo(String t, Color c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(color: c.withOpacity(.12), borderRadius: BorderRadius.circular(20)),
        child: Text(t, style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.w700, color: c)),
      );

  Widget _linhaSolicitacao(Map<String, dynamic> s) {
    final st = '${s['status']}';
    final (cor, rotulo) = switch (st) {
      'aprovada' => (AppColors.sucesso, 'Aprovada pelo DP'),
      'recusada' => (AppColors.erro, 'Recusada'),
      'cancelada' => (AppColors.cinzaTexto, 'Cancelada'),
      _ => (AppColors.amarelo, 'Aguardando o DP'),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFE2E8F0))),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${s['colaborador_nome']}', style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w700)),
            Text(
                '${_fmt(_d(s['data_inicio']))} a ${_fmt(_d(s['data_fim']))} · ${s['dias_gozo']} dias${s['abono'] == true ? ' + venda de 10' : ''}',
                style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.cinzaTexto)),
            if (st == 'recusada' && ('${s['motivo_decisao'] ?? ''}').isNotEmpty)
              Text('Motivo: ${s['motivo_decisao']}', style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.erro)),
          ]),
        ),
        _selo(rotulo, cor),
        if (st == 'pendente')
          TextButton(onPressed: () => _cancelar(s), child: Text('Cancelar', style: GoogleFonts.poppins(fontSize: 12, color: AppColors.erro))),
      ]),
    );
  }

  (Color, String) _status(ColaboradorModel c) {
    final i = _info(c);
    final sit = '${i?['situacao'] ?? 'sem_periodo'}';
    final dias = (i?['diasParaDireito'] as num?)?.toInt();
    return switch (!_ehEmpresa5(c) ? 'fora' : sit) {
      'fora' => (AppColors.cinzaTexto, 'Fora da integração'),
      'vencido' => (AppColors.erro, 'Prazo vencido'),
      'pode_tirar' => (AppColors.laranja, 'Já pode tirar'),
      'em_aquisicao' => ((dias != null && dias <= 120) ? AppColors.laranja : AppColors.cinzaTexto, dias != null && dias <= 120 ? 'Direito em $dias dias' : 'Em aquisição'),
      'programada' => (_cor, 'Programada no RM'),
      'quitado' => (AppColors.sucesso, 'Férias já tiradas'),
      _ => (AppColors.cinzaTexto, 'Sem período no RM'),
    };
  }

  String _linhaPrazo(ColaboradorModel c) {
    final i = _info(c);
    final sit = '${i?['situacao'] ?? 'sem_periodo'}';
    final dias = (i?['diasParaDireito'] as num?)?.toInt();
    final direito = _d(i?['direitoApartir']);
    final limite = _d(i?['limite']);
    final programada = i?['programada'] as Map?;
    if (!_ehEmpresa5(c)) return 'Esta pessoa é da empresa ${c.empresa}: as férias dela ainda não estão integradas ao RM, então não dá para programar por aqui.';
    if (i?['periodo'] == null) return 'O RM não trouxe período aquisitivo para esta pessoa.';
    switch (sit) {
      case 'em_aquisicao':
        return 'Direito a partir de ${_fmt(direito)} (${dias ?? '?'} dias) · pode começar a tirar até ${_fmt(limite)}';
      case 'pode_tirar':
        return 'Pode tirar agora · precisa começar até ${_fmt(limite)}';
      case 'vencido':
        return 'O prazo para começar passou em ${_fmt(limite)}. Fale com o DP.';
      case 'programada':
        return 'Férias de ${_fmt(_d(programada?['inicio']))} a ${_fmt(_d(programada?['fim']))}';
      case 'quitado':
        return 'Férias deste período já tiradas · próximo período ainda não aberto no RM';
      default:
        return '';
    }
  }

  bool _podeProgramar(ColaboradorModel c) {
    final i = _info(c);
    return _ehEmpresa5(c) && i?['periodo'] != null && '${i?['situacao']}' != 'vencido' && '${i?['situacao']}' != 'quitado';
  }

  /// Card compacto: só o essencial. O resto aparece ao tocar (_abrirDetalhe).
  Widget _cartao(ColaboradorModel c) {
    final (cor, rotulo) = _status(c);
    final solic = _solicDe(c);
    final agendadas = _agendadas(c).length;
    final iniciais = c.nome.trim().split(' ').where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join();
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _abrirDetalhe(c),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _preparar(c) ? AppColors.laranja.withOpacity(.45) : const Color(0xFFE2E8F0)),
        ),
        child: Row(children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: cor.withOpacity(.12),
            child: Text(iniciais, style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w700, color: cor)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.nome, maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.dark)),
              Text(c.cargo ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.poppins(fontSize: 11, color: AppColors.cinzaTexto)),
              const SizedBox(height: 5),
              Wrap(spacing: 6, runSpacing: 4, children: [
                _selo(rotulo, cor),
                if (solic.isNotEmpty)
                  _selo(solic.first['status'] == 'aprovada' ? 'Aprovada' : 'Solicitada', solic.first['status'] == 'aprovada' ? AppColors.sucesso : AppColors.amarelo)
                else if (agendadas > 0)
                  _selo('$agendadas agendada(s)', _cor),
              ]),
            ]),
          ),
          const Icon(Icons.chevron_right_rounded, color: AppColors.cinzaTexto),
        ]),
      ),
    );
  }
}