import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/app_theme.dart';
import '../../widgets/app_bar_gradiente.dart';
import '../../models/colaborador_model.dart';
import '../../services/api_service.dart';
import '../solicitacoes/solicitacoes_screen.dart'
    show PayloadSolicitacaoView, codigoSolicitacao, nomeTipoSolicitacao, tituloComCodigo;
import 'solicitacoes_gestor_formularios.dart';
import 'solicitacoes_gestor_beneficios.dart';
import 'liberacao_saida_dialog.dart';

// Só pra exibir o histórico corretamente — não controla o que pode ser
// criado (isso é _labelTipoSolicitacaoGestor, o grid de "novo pedido").
const Map<String, String> _labelTipoSolicitacaoAprovacao = {
  'incentivo_educacional': 'Incentivo Educacional',
  'rota': 'Rota',
  'moveis_administrativos': 'Móveis Administrativos',
  'uber': 'Uber',
  'uber_fixo': 'Uber Fixo',
};

// Uber (comum e fixo) agora é aqui (DP cuida); Móveis Administrativos e Rota diária
// ficam na tela Facilites (facilites_gestor_screen.dart), como no web.
const Map<String, String> _labelTipoSolicitacaoGestor = {
  'kpi': 'KPI',
  'beneficio_fixo': 'Adesão de Benefício (Fixo Mensal)',
  'valor_extra': 'Valor Extra',
  'apontamento_beneficios': 'Apontamento de Benefícios Mensal',
  'uber': 'Uber',
  'adiantamento_13': 'Adiantamento de 13º',
  'liberacao_saida': 'Aprovar Liberação',
};

const Map<String, IconData> _iconeTipoSolicitacaoGestor = {
  'liberacao_saida': Icons.exit_to_app_rounded,
  'kpi': Icons.trending_up_rounded,
  'beneficio_fixo': Icons.volunteer_activism_outlined,
  'valor_extra': Icons.add_card_outlined,
  'apontamento_beneficios': Icons.fact_check_outlined,
  'uber': Icons.local_taxi_outlined,
  'adiantamento_13': Icons.payments_outlined,
};

/// "Solicitações" do gestor — contrapartida de [SolicitacoesScreen]
/// (colaborador). Porta `solicitacoes_gestor_screen.dart` do gentepole_admin:
/// abre pedidos que não passam por aprovação (Móveis, Swile, Uber,
/// Adiantamento de 13º) e aprova/recusa os que exigem aprovação do gestor
/// (Rota), abertos pelos membros da equipe. Incentivo Educacional vai direto
/// para o DP, sem aprovação do gestor.
class SolicitacoesGestorScreen extends StatefulWidget {
  const SolicitacoesGestorScreen({super.key});

  @override
  State<SolicitacoesGestorScreen> createState() => _SolicitacoesGestorScreenState();
}

class _SolicitacoesGestorScreenState extends State<SolicitacoesGestorScreen> {
  final _api = ApiService();
  bool _loading = true;
  List<Map<String, dynamic>> _todas = [];
  List<ColaboradorModel> _equipe = [];
  List<Map<String, dynamic>> _liberacoes = []; // liberações de saída que o líder aprovou

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    setState(() => _loading = true);
    final gestor = _api.colaboradorAtual;
    if (gestor == null) {
      setState(() => _loading = false);
      return;
    }
    final equipe = await _api.buscarMinhaEquipe();
    // Junta o que precisa da aprovação dele (gestorId) com o que ele mesmo
    // abriu direto (Móveis, Swile, Uber, Adiantamento de 13º).
    final results = await Future.wait([
      _api.listarSolicitacoes(gestorId: gestor.id),
      _api.listarSolicitacoes(abertoPorId: gestor.id, abertoPorPapel: 'gestor'),
    ]);
    final porId = <int, Map<String, dynamic>>{};
    for (final lista in results) {
      for (final s in lista) {
        porId[s['id'] as int] = s;
      }
    }
    final todas = porId.values.toList()
      ..sort((a, b) =>
          (b['criado_em'] as String).compareTo(a['criado_em'] as String));
    List<Map<String, dynamic>> liberacoes = [];
    try {
      liberacoes = await _api.liberacoesSaidaDoGestor();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _liberacoes = liberacoes;
      _equipe = equipe;
      _todas = todas;
      _loading = false;
    });
  }

  // Filtro por situação (igual ao painel): null = tudo.
  String? _filtro; // aguardando | andamento | concluido | encerrado

  static const _grupos = <(String, String, Color, IconData)>[
    ('aguardando', 'Aguardando você', Color(0xFFD97706), Icons.hourglass_top_rounded),
    ('andamento', 'Em andamento', Color(0xFF2563EB), Icons.autorenew_rounded),
    ('concluido', 'Concluídas', Color(0xFF16A34A), Icons.check_circle_outline_rounded),
    ('encerrado', 'Recusadas / canceladas', Color(0xFFDC2626), Icons.cancel_outlined),
  ];

  String _grupoDe(String status) => switch (status) {
        'pendente_gestor' => 'aguardando',
        'concluido' => 'concluido',
        'recusado_gestor' || 'cancelado' => 'encerrado',
        _ => 'andamento',
      };

  List<Map<String, dynamic>> get _pendentes => _todas
      .where((s) => s['status'] == 'pendente_gestor' && (_filtro == null || _filtro == 'aguardando'))
      .toList();

  List<Map<String, dynamic>> get _historico => _todas
      .where((s) =>
          s['status'] != 'pendente_gestor' &&
          (_filtro == null || _grupoDe(s['status'] as String? ?? 'pendente') == _filtro))
      .toList();

  /// Contadores clicáveis (clicar filtra; clicar de novo limpa).
  Widget _filtros() {
    final conta = <String, int>{for (final g in _grupos) g.$1: 0};
    for (final s in _todas) {
      final g = _grupoDe(s['status'] as String? ?? 'pendente_gestor');
      conta[g] = (conta[g] ?? 0) + 1;
    }
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final g in _grupos)
        InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => setState(() => _filtro = _filtro == g.$1 ? null : g.$1),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: g.$3.withOpacity(_filtro == g.$1 ? 0.16 : 0.07),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _filtro == g.$1 ? g.$3 : g.$3.withOpacity(0.25), width: _filtro == g.$1 ? 1.6 : 1),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(g.$4, size: 15, color: g.$3),
              const SizedBox(width: 6),
              Text('${g.$2} · ${conta[g.$1] ?? 0}',
                  style: GoogleFonts.poppins(fontSize: 11.5, fontWeight: FontWeight.w600, color: g.$3)),
            ]),
          ),
        ),
    ]);
  }

  Future<void> _abrirFormulario(String tipo) async {
    final gestor = _api.colaboradorAtual;
    if (gestor == null) return;
    final pedidoValor = TipoPedidoValorInfo.porTipoDb(tipo);
    final bool? enviado = pedidoValor != null
        // KPI / benefício fixo / valor extra / apontamento: tela cheia em dois passos.
        ? await Navigator.push<bool>(
            context,
            MaterialPageRoute(
                builder: (_) => PedidoValorScreen(pedido: pedidoValor, gestor: gestor, equipe: [gestor, ..._equipe.where((c) => c.id != gestor.id)])),
          )
        : await showDialog<bool>(
            context: context,
            builder: (_) => switch (tipo) {
              'liberacao_saida' => DialogLiberacaoSaida(equipe: _equipe, api: _api),
              'uber' => DialogUber(gestor: gestor, equipe: [gestor, ..._equipe.where((c) => c.id != gestor.id)], api: _api),
              _ => DialogAdiantamento13(gestor: gestor, equipe: _equipe, api: _api),
            },
          );
    if (enviado == true) {
      if (tipo == 'liberacao_saida' && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Liberação aprovada. A portaria já consegue ver.'),
          backgroundColor: AppColors.sucesso,
        ));
      }
      _carregar();
    }
  }

  Widget _cartaoLiberacao(Map<String, dynamic> l) {
    final d = DateTime.tryParse('${l['data']}');
    final hoje = DateTime.now();
    final passou = d != null && DateTime(d.year, d.month, d.day).isBefore(DateTime(hoje.year, hoje.month, hoje.day));
    final h = '${l['horario'] ?? ''}';
    final dia = d == null
        ? ''
        : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(children: [
        const Icon(Icons.exit_to_app_rounded, color: AppColors.laranja),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${l['colaborador_nome']}', style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w700)),
            Text(
                '$dia${h.length >= 5 ? ' às ${h.substring(0, 5)}' : ''}'
                '${('${l['motivo'] ?? ''}').isEmpty ? '' : ' · ${l['motivo']}'}',
                style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.cinzaTexto)),
          ]),
        ),
        if (!passou)
          TextButton(
            onPressed: () async {
              try {
                await _api.liberacaoSaidaCancelar((l['id'] as num).toInt());
                _carregar();
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Não foi possível cancelar: $e')));
                }
              }
            },
            child: Text('Cancelar', style: GoogleFonts.poppins(fontSize: 12, color: AppColors.erro)),
          ),
      ]),
    );
  }

  Future<void> _aprovar(Map<String, dynamic> s) async {
    await _api.aprovarSolicitacaoGestor(s['id'] as int);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Solicitação aprovada e encaminhada.'),
        backgroundColor: AppColors.sucesso,
      ));
    }
    _carregar();
  }

  void _recusar(Map<String, dynamic> s) {
    final motivoCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Recusar solicitação ${codigoSolicitacao(s)}'.trim(),
            style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w700)),
        content: SizedBox(
          width: 380,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_labelTipoSolicitacaoAprovacao[s['tipo']] ?? nomeTipoSolicitacao(s['tipo'] as String),
                style: GoogleFonts.poppins(
                    fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.laranja)),
            const SizedBox(height: 4),
            Text('Aberto por ${s['aberto_por_nome']}',
                style: GoogleFonts.poppins(fontSize: 12, color: AppColors.cinzaTexto)),
            const SizedBox(height: 16),
            TextField(
              controller: motivoCtrl,
              maxLines: 3,
              style: GoogleFonts.poppins(fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Motivo da recusa (opcional)',
                hintStyle: GoogleFonts.poppins(fontSize: 12, color: AppColors.cinzaTexto),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                contentPadding: const EdgeInsets.all(12),
              ),
            ),
          ]),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('Cancelar', style: GoogleFonts.poppins(color: AppColors.cinzaTexto)),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              await _api.recusarSolicitacaoGestor(
                s['id'] as int,
                motivo: motivoCtrl.text.trim().isEmpty ? null : motivoCtrl.text.trim(),
              );
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('Solicitação recusada.'),
                  backgroundColor: AppColors.erro,
                ));
              }
              _carregar();
            },
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.erro, foregroundColor: Colors.white),
            child: const Text('Recusar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pendentes = _pendentes;
    final historico = _historico;
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: const AppBarGradiente(titulo: 'Solicitações'),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.laranja))
          : RefreshIndicator(
              onRefresh: _carregar,
              child: CustomScrollView(
                slivers: [
                  // Tudo numa tela só: novo pedido, o que espera a aprovação
                  // do gestor e o acompanhamento das já abertas/decididas.
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate([
                        _tituloSecao('Abrir um novo pedido'),
                        _gridNovoPedido(),
                        if (_liberacoes.isNotEmpty) ...[
                          const SizedBox(height: 24),
                          _tituloSecao('Liberações de saída que você aprovou (${_liberacoes.length})'),
                          for (final l in _liberacoes.take(10)) _cartaoLiberacao(l),
                        ],
                        if (pendentes.isNotEmpty) ...[
                          const SizedBox(height: 24),
                          _tituloSecao(
                              'Aguardando sua aprovação (${pendentes.length})'),
                          for (final s in pendentes) ...[
                            _card(s),
                            const SizedBox(height: 12),
                          ],
                        ],
                        const SizedBox(height: 24),
                        _filtros(),
                        const SizedBox(height: 16),
                        _tituloSecao(_filtro == null
                            ? 'Acompanhamento'
                            : 'Acompanhamento · ${_grupos.firstWhere((g) => g.$1 == _filtro).$2}'),
                        if (historico.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 24),
                            child: Center(
                              child: Text('Nenhuma solicitação por aqui ainda.',
                                  style: GoogleFonts.poppins(
                                      fontSize: 13,
                                      color: AppColors.cinzaTexto)),
                            ),
                          )
                        else
                          for (final s in historico) ...[
                            _card(s),
                            const SizedBox(height: 12),
                          ],
                      ]),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _gridNovoPedido() {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 220,
        mainAxisExtent: 124,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
      ),
      itemCount: _labelTipoSolicitacaoGestor.length,
      itemBuilder: (_, i) {
        final tipo = _labelTipoSolicitacaoGestor.keys.elementAt(i);
        final label = _labelTipoSolicitacaoGestor[tipo]!;
        final icone = _iconeTipoSolicitacaoGestor[tipo]!;
        return GestureDetector(
          onTap: () => _abrirFormulario(tipo),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withOpacity(0.03), blurRadius: 8, offset: const Offset(0, 2))
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(icone, color: AppColors.laranja, size: 24),
                Text(label,
                    style: GoogleFonts.poppins(
                        fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.dark)),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _tituloSecao(String texto) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(texto,
          style: GoogleFonts.poppins(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.dark)),
    );
  }

  Widget _card(Map<String, dynamic> s) {
    final status = s['status'] as String? ?? 'pendente_gestor';
    final tipo = s['tipo'] as String;
    final payload = (s['payload'] as Map?)?.cast<String, dynamic>() ?? {};

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        tituloComCodigo(
                            s,
                            _labelTipoSolicitacaoAprovacao[tipo] ??
                                _labelTipoSolicitacaoGestor[tipo] ??
                                nomeTipoSolicitacao(tipo)),
                        style: GoogleFonts.poppins(
                            fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.dark)),
                    const SizedBox(height: 2),
                    Text('Aberto por ${s['aberto_por_nome']}',
                        style: GoogleFonts.poppins(fontSize: 12, color: AppColors.cinzaTexto)),
                  ],
                ),
              ),
              _statusChip(status),
            ],
          ),
          if (payload.isNotEmpty) ...[
            const SizedBox(height: 10),
            PayloadSolicitacaoView(payload: payload),
          ],
          if (status == 'recusado_gestor' && s['motivo_recusa_gestor'] != null) ...[
            const SizedBox(height: 8),
            Text('Motivo: ${s['motivo_recusa_gestor']}',
                style: GoogleFonts.poppins(
                    fontSize: 12, color: AppColors.cinzaTexto, fontStyle: FontStyle.italic)),
          ],
          if (status == 'pendente_gestor') ...[
            const SizedBox(height: 12),
            Row(children: [
              TextButton(
                onPressed: () => _recusar(s),
                child: Text('Recusar',
                    style: GoogleFonts.poppins(
                        fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.erro)),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: () => _aprovar(s),
                style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.sucesso, foregroundColor: Colors.white),
                child: const Text('Aprovar'),
              ),
            ]),
          ],
        ],
      ),
    );
  }

  Widget _statusChip(String status) {
    final Color cor;
    final String label;
    switch (status) {
      case 'recusado_gestor':
        cor = const Color(0xFFDC2626);
        label = 'Recusada';
        break;
      case 'em_andamento':
        cor = const Color(0xFF2563EB);
        label = 'Em andamento (RH)';
        break;
      case 'concluido':
        cor = const Color(0xFF16A34A);
        label = 'Concluído';
        break;
      case 'cancelado':
        cor = const Color(0xFFDC2626);
        label = 'Cancelado';
        break;
      case 'pendente':
        cor = const Color(0xFFD97706);
        label = 'Aprovado · aguardando RH';
        break;
      case 'aguardando_escolha':
        cor = const Color(0xFF7C3AED);
        label = 'Escolha o frete';
        break;
      default:
        cor = const Color(0xFFD97706);
        label = 'Aguardando você';
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: cor.withOpacity(0.1), borderRadius: BorderRadius.circular(20)),
      child: Text(label,
          style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.w700, color: cor)),
    );
  }
}
