import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../services/api_service.dart';
import 'chamado_ti_detalhe_screen.dart';
import 'novo_chamado_ti_screen.dart';

const _corTi = Color(0xFFE64A19);
const _corTiEscuro = Color(0xFFC2410C);

const _etapasBoard = [
  'Triagem',
  'Backlog',
  'Em Andamento',
  'Liberado para Desenvolvimento',
  'Desenvolvimento',
  'Aguard. Def. Usuário',
  'Aguardando Fornecedor',
  'Validação Funcional',
  'Validação de Usuário',
  'Em Correção',
  'Concluído',
];

class ChamadosTiScreen extends StatefulWidget {
  /// Work item id vindo de uma notificação push (deep link) — se
  /// presente, assim que a lista carregar já abre o detalhe desse
  /// chamado direto, sem o colaborador precisar procurar na lista.
  final int? workItemIdParaAbrir;

  const ChamadosTiScreen({super.key, this.workItemIdParaAbrir});

  @override
  State<ChamadosTiScreen> createState() => _ChamadosTiScreenState();
}

class _ChamadosTiScreenState extends State<ChamadosTiScreen> {
  final _api = ApiService();
  List<Map<String, dynamic>> _chamados = [];
  Map<String, dynamic> _status = {};
  Set<int> _avaliados = {};
  // Pendências abertas do solicitante (por work item): definição da TI / validação.
  Map<int, Map<String, dynamic>> _pendencias = {};
  bool _loading = true;
  bool _jaAbriuDeepLink = false;
  // Grupo "Concluídos" recolhido por padrão.
  bool _mostrarConcluidos = false;

  /// Removido, ou concluído e já avaliado.
  bool _estaFinalizado(Map<String, dynamic> c) {
    final id = c['azure_work_item_id'] as int;
    final info = _status[id.toString()] as Map<String, dynamic>?;
    final estado = info?['state'] as String?;
    final coluna = info?['boardColumn'] as String?;
    if ((estado ?? '').toLowerCase() == 'removed') return true;
    final concluido =
        estado == 'Closed' || _etapaLimpa(coluna ?? '') == 'Concluído';
    return concluido && _avaliados.contains(id);
  }

  /// Em aberto (inclui concluído aguardando avaliação) × concluídos (avaliados ou removidos).
  List<Object> _linhasAgrupadas() {
    final abertos = <Map<String, dynamic>>[];
    final finalizados = <Map<String, dynamic>>[];
    for (final c in _chamados) {
      (_estaFinalizado(c) ? finalizados : abertos).add(c);
    }
    return <Object>[
      if (finalizados.isNotEmpty) 'h_abertos',
      ...abertos,
      if (finalizados.isNotEmpty) 'h_concluidos',
      if (finalizados.isNotEmpty && _mostrarConcluidos) ...finalizados,
    ];
  }

  Widget _cabecalhoGrupo(String titulo, int qtd, IconData icone,
      {bool margem = true}) {
    return Padding(
      padding: EdgeInsets.only(bottom: margem ? 12 : 0),
      child: Row(children: [
        Icon(icone, size: 18, color: AppColors.cinzaTexto),
        const SizedBox(width: 6),
        Text('$titulo ($qtd)',
            style: AppTextStyles.corpoMedio
                .copyWith(fontWeight: FontWeight.w700, fontSize: 13.5)),
      ]),
    );
  }

  @override
  void initState() {
    super.initState();
    // Já carregado em segundo plano ao entrar no app: mostra na hora e
    // atualiza em silêncio por cima.
    final cache = _api.chamadosTiEmCache();
    if (cache != null) {
      _chamados = cache.chamados;
      _status = cache.status;
      _avaliados = cache.avaliados;
      _loading = false;
    }
    _carregar(silencioso: cache != null);
  }

  // Quando a lista foi atualizada pela última vez, e se algo mudou no detalhe
  // (comentário, reabertura): sem mudança e com dados recentes, voltar do
  // detalhe não recarrega tudo de novo.
  DateTime? _carregadoEm;
  bool _mudouNoDetalhe = false;
  static const _validadeLista = Duration(minutes: 2);

  bool get _listaVelha =>
      _carregadoEm == null ||
      DateTime.now().difference(_carregadoEm!) > _validadeLista;

  Future<void> _carregar({bool silencioso = false}) async {
    // Com a lista já na tela, atualiza por baixo (sem o spinner de tela cheia).
    final emSilencio = silencioso || _chamados.isNotEmpty;
    if (!emSilencio) setState(() => _loading = true);
    final chamados = await _api.listarMeusChamadosTI();
    final ids = chamados.map((c) => c['azure_work_item_id'] as int).toList();
    // Status (Azure) e avaliações não dependem um do outro: juntos.
    final r = await Future.wait<Object?>([
      _api.buscarStatusChamadosAzure(ids),
      _api.listarChamadosTIAvaliados(ids),
      _api
          .listarPendenciasChamadoTI()
          .catchError((_) => <Map<String, dynamic>>[]),
    ]);
    final status = r[0] as Map<String, dynamic>;
    final avaliados = r[1] as Set<int>;
    final pendencias = <int, Map<String, dynamic>>{
      for (final p in r[2] as List<Map<String, dynamic>>)
        p['azure_work_item_id'] as int: p,
    };
    _carregadoEm = DateTime.now();
    final colabId = _api.colaboradorAtual?.id.toString();
    if (colabId != null) {
      _api.guardarChamadosTiCache(ChamadosTiSnapshot(
          colaboradorId: colabId,
          chamados: chamados,
          status: status,
          avaliados: avaliados));
    }
    if (!mounted) return;
    setState(() {
      _chamados = chamados;
      _status = status;
      _avaliados = avaliados;
      _pendencias = pendencias;
      _loading = false;
    });

    final idParaAbrir = widget.workItemIdParaAbrir;
    if (idParaAbrir != null && !_jaAbriuDeepLink) {
      final chamado = chamados.firstWhere(
        (c) => c['azure_work_item_id'] == idParaAbrir,
        orElse: () => const {},
      );
      if (chamado.isNotEmpty) {
        _jaAbriuDeepLink = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => _abrirDetalhe(chamado));
      }
    }
  }

  Future<void> _abrirAvaliacao({required int workItemId, required String titulo}) async {
    final avaliado = await showDialog<bool>(
      context: context,
      builder: (_) => _DialogAvaliacao(workItemId: workItemId, titulo: titulo),
    );
    if (avaliado == true) _carregar();
  }

  /// Primeiro chamado concluído e ainda não avaliado, se houver — usado
  /// pra travar a abertura de um novo chamado até avaliar o anterior.
  Map<String, dynamic>? get _chamadoAguardandoAvaliacao {
    for (final c in _chamados) {
      final workItemId = c['azure_work_item_id'] as int;
      final info = _status[workItemId.toString()] as Map<String, dynamic>?;
      final estado = info?['state'] as String?;
      final coluna = info?['boardColumn'] as String?;
      final removido = (estado ?? '').toLowerCase() == 'removed';
      final concluido = !removido && (estado == 'Closed' || _etapaLimpa(coluna ?? '') == 'Concluído');
      if (concluido && !_avaliados.contains(workItemId)) return c;
    }
    return null;
  }

  String _etapaLimpa(String coluna) => coluna.replaceFirst(RegExp(r'^\d+-\s*'), '').trim();

  int _indiceEtapa(String? coluna, String? estado) {
    if (coluna != null) {
      final limpa = _etapaLimpa(coluna);
      final i = _etapasBoard.indexWhere((e) => e.toLowerCase() == limpa.toLowerCase());
      if (i != -1) return i;
    }
    if (estado == 'Closed') return _etapasBoard.length - 1;
    return 0;
  }

  Color _corEtapa(int indice, bool concluido) {
    if (concluido) return AppColors.sucesso;
    if (indice == 0) return AppColors.cinzaTexto;
    return _corTi;
  }

  Color _corUrgencia(String? nivel) {
    if (nivel == null) return AppColors.cinzaTexto;
    if (nivel.startsWith('1')) return AppColors.erro;
    if (nivel.startsWith('2')) return const Color(0xFFF97316);
    if (nivel.startsWith('3')) return const Color(0xFFEAB308);
    return AppColors.sucesso;
  }

  Widget _tagInfo(String texto, {Color? cor}) {
    final c = cor ?? AppColors.cinzaTexto;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: c.withOpacity(.12), borderRadius: BorderRadius.circular(20)),
      child: Text(texto, style: AppTextStyles.corpoMinimo.copyWith(fontWeight: FontWeight.w600, color: c)),
    );
  }

  Future<void> _abrirNovoChamado() async {
    final chamadoPendente = _chamadoAguardandoAvaliacao;
    if (chamadoPendente != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Avalie o chamado anterior antes de abrir um novo.', style: AppTextStyles.corpoBranco),
        backgroundColor: AppColors.erro,
        behavior: SnackBarBehavior.floating,
      ));
      await _abrirAvaliacao(
        workItemId: chamadoPendente['azure_work_item_id'] as int,
        titulo: chamadoPendente['titulo'] as String? ?? 'Chamado #${chamadoPendente['azure_work_item_id']}',
      );
      return;
    }
    final escolha = await showModalBottomSheet<String>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const _EscolhaTipoChamadoSheet(),
    );
    if (escolha == null) return;
    final erroGentePole = escolha == 'erro_gente_pole';
    final aberto = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
          builder: (_) => NovoChamadoTiScreen(erroGentePole: erroGentePole)),
    );
    if (aberto == true) {
      _carregar();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Chamado aberto com sucesso!', style: AppTextStyles.corpoBranco),
        backgroundColor: AppColors.sucesso,
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  Future<void> _abrirDetalhe(Map<String, dynamic> chamado) async {
    final workItemId = chamado['azure_work_item_id'] as int?;
    if (workItemId != null) _api.marcarChamadoTIVisto(workItemId);
    final nome = _api.colaboradorAtual?.nome ?? '';
    await Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => ChamadoTiDetalheScreen(
              chamado: chamado,
              solicitanteNome: nome,
              onMudou: () => _mudouNoDetalhe = true)),
    );
    // Só recarrega se algo mudou no detalhe ou se a lista está velha.
    final recarregar = _mudouNoDetalhe || _listaVelha;
    _mudouNoDetalhe = false;
    if (recarregar && mounted) _carregar(silencioso: true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: _corTi,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(colors: [_corTi, _corTiEscuro], begin: Alignment.topLeft, end: Alignment.bottomRight),
          ),
        ),
        title: const Text('Chamados de TI'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _abrirNovoChamado,
        backgroundColor: _corTi,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded, color: Colors.white),
        label: const Text('Novo chamado', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _corTi))
          : _chamados.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.build_outlined, size: 48, color: AppColors.cinzaTexto),
                        const SizedBox(height: 12),
                        Text('Você ainda não abriu nenhum chamado.', style: AppTextStyles.corpoCinza, textAlign: TextAlign.center),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _carregar,
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                    itemCount: _linhasAgrupadas().length,
                    itemBuilder: (_, i) {
                      final linha = _linhasAgrupadas()[i];
                      if (linha == 'h_abertos') {
                        return _cabecalhoGrupo(
                            'Em aberto',
                            _chamados.where((x) => !_estaFinalizado(x)).length,
                            Icons.autorenew_rounded);
                      }
                      if (linha == 'h_concluidos') {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => setState(
                                () => _mostrarConcluidos = !_mostrarConcluidos),
                            child: Row(children: [
                              Expanded(
                                  child: _cabecalhoGrupo(
                                      'Concluídos',
                                      _chamados.where(_estaFinalizado).length,
                                      Icons.check_circle_rounded,
                                      margem: false)),
                              Icon(
                                  _mostrarConcluidos
                                      ? Icons.expand_less_rounded
                                      : Icons.expand_more_rounded,
                                  color: AppColors.cinzaTexto),
                            ]),
                          ),
                        );
                      }
                      final c = linha as Map<String, dynamic>;
                      final workItemId = c['azure_work_item_id'] as int;
                      final info = _status[workItemId.toString()] as Map<String, dynamic>?;
                      final estado = info?['state'] as String?;
                      final coluna = info?['boardColumn'] as String?;
                      final comentarios = (info?['comentarios'] as List?)?.cast<Map<String, dynamic>>() ?? [];
                      final tipoSolicitacao = (info?['tipoSolicitacao'] as String?) ?? (c['tipo_solicitacao'] as String?);
                      final departamento = (info?['departamento'] as String?) ?? (c['departamento'] as String?);
                      final nivelUrgencia = (info?['nivelUrgencia'] as String?) ?? (c['nivel_urgencia'] as String?);
                      // Card removido do board: fica vermelho e sem avaliação/andamento.
                      final removido = (estado ?? '').toLowerCase() == 'removed';
                      final concluido = !removido && (estado == 'Closed' || _etapaLimpa(coluna ?? '') == 'Concluído');
                      final etapaAtual = removido
                          ? 'Removido'
                          : (coluna != null ? _etapaLimpa(coluna) : (estado ?? 'Carregando...'));
                      final indiceEtapa = _indiceEtapa(coluna, estado);
                      final progresso = removido ? 1.0 : (indiceEtapa + 1) / _etapasBoard.length;
                      final semRetorno = !removido && tiSemRetorno(info);
                      final corEtapa = removido
                          ? AppColors.erro
                          : (semRetorno
                              ? const Color(0xFFD97706)
                              : (tiCorPorNomeEtapa(etapaAtual) ?? _corEtapa(indiceEtapa, concluido)));
                      // Pendência só vale se o Azure ainda mostra o card naquela etapa.
                      final pend = _pendencias[workItemId];
                      final pendAtiva = (!removido &&
                              !concluido &&
                              pend != null &&
                              tiTipoPendenciaDaEtapa(coluna) == pend['tipo'])
                          ? pend
                          : null;
                      final pedeAvaliacao = concluido && !_avaliados.contains(workItemId);
                      final temNovidade = c['notificacao_pendente'] as bool? ?? false;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                              color: removido ? const Color(0xFFFCA5A5) : const Color(0xFFE2E8F0),
                              width: removido ? 1.5 : 1),
                        ),
                        child: Material(
                          color: removido ? const Color(0xFFFEF2F2) : Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => _abrirDetalhe(c),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      if (temNovidade)
                                        Container(
                                          width: 8,
                                          height: 8,
                                          margin: const EdgeInsets.only(top: 5, right: 8),
                                          decoration: const BoxDecoration(color: AppColors.erro, shape: BoxShape.circle),
                                        ),
                                      Expanded(
                                        child: Text(c['titulo'] as String? ?? '—',
                                            style: AppTextStyles.corpoMedio.copyWith(fontWeight: FontWeight.w700, fontSize: 14.5)),
                                      ),
                                      Text('#$workItemId', style: AppTextStyles.corpoMinimo),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      if (tipoSolicitacao?.isNotEmpty == true) _tagInfo(tipoSolicitacao!),
                                      if (departamento?.isNotEmpty == true) _tagInfo(departamento!),
                                      if (nivelUrgencia != null) _tagInfo(nivelUrgencia, cor: _corUrgencia(nivelUrgencia)),
                                      if (tiTemTagReaberto(info)) _tagInfo('Reaberto', cor: const Color(0xFF7C3AED)),
                                    ],
                                  ),
                                  const SizedBox(height: 14),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                    decoration: BoxDecoration(color: corEtapa.withOpacity(.07), borderRadius: BorderRadius.circular(10)),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Icon(
                                                removido
                                                    ? Icons.cancel_rounded
                                                    : (concluido ? Icons.check_circle_rounded : Icons.autorenew_rounded),
                                                size: 15,
                                                color: corEtapa),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Text(etapaAtual,
                                                  style: AppTextStyles.corpoMedio.copyWith(color: corEtapa, fontWeight: FontWeight.w700)),
                                            ),
                                            if (comentarios.isNotEmpty) ...[
                                              const Icon(Icons.forum_outlined, size: 13, color: AppColors.cinzaTexto),
                                              const SizedBox(width: 3),
                                              Text('${comentarios.length}', style: AppTextStyles.corpoMinimo),
                                              const SizedBox(width: 6),
                                            ],
                                            const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.cinzaTexto),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(20),
                                          child: LinearProgressIndicator(
                                            value: progresso,
                                            minHeight: 6,
                                            backgroundColor: Colors.white,
                                            valueColor: AlwaysStoppedAnimation(corEtapa),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (semRetorno) ...[
                                    const SizedBox(height: 10),
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        gradient: const LinearGradient(
                                            colors: [Color(0xFFFFF7ED), Color(0xFFFFEDD5)],
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: const Color(0xFFD97706).withOpacity(.35)),
                                      ),
                                      child: Row(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.all(7),
                                            decoration: const BoxDecoration(color: Color(0xFFD97706), shape: BoxShape.circle),
                                            child: const Icon(Icons.notification_important_rounded, size: 18, color: Colors.white),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text('A TI está aguardando o seu retorno',
                                                    style: AppTextStyles.corpoMedio
                                                        .copyWith(fontWeight: FontWeight.w700, color: AppColors.dark)),
                                                const SizedBox(height: 3),
                                                Text(
                                                    'Abra o chamado, veja as anotações e clique em "Reabrir card" para continuar o atendimento.',
                                                    style: AppTextStyles.corpoMinimo.copyWith(height: 1.35)),
                                                const SizedBox(height: 8),
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                                  decoration: BoxDecoration(
                                                      color: const Color(0xFFD97706), borderRadius: BorderRadius.circular(20)),
                                                  child: Text('Ver e reabrir',
                                                      style: AppTextStyles.corpoMinimo
                                                          .copyWith(fontWeight: FontWeight.w700, color: Colors.white)),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                  if (pendAtiva != null) ...[
                                    const SizedBox(height: 10),
                                    _BannerPendenciaChamado(pendencia: pendAtiva),
                                  ],
                                  if (pedeAvaliacao) ...[
                                    const SizedBox(height: 10),
                                    InkWell(
                                      borderRadius: BorderRadius.circular(10),
                                      onTap: () => _abrirAvaliacao(
                                          workItemId: workItemId, titulo: c['titulo'] as String? ?? 'Chamado #$workItemId'),
                                      child: Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFDF4E3),
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(color: const Color(0xFFF59E0B).withOpacity(.3)),
                                        ),
                                        child: Row(
                                          children: [
                                            const Icon(Icons.star_rate_rounded, size: 18, color: Color(0xFFF59E0B)),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text('Avalie o atendimento deste chamado',
                                                  style: AppTextStyles.corpoMenor
                                                      .copyWith(fontWeight: FontWeight.w600, color: AppColors.dark)),
                                            ),
                                            const Icon(Icons.chevron_right_rounded, size: 18, color: Color(0xFFF59E0B)),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}

/// Faixa no card da lista quando o chamado depende do solicitante.
class _BannerPendenciaChamado extends StatelessWidget {
  final Map<String, dynamic> pendencia;
  const _BannerPendenciaChamado({required this.pendencia});

  @override
  Widget build(BuildContext context) {
    final definicao = pendencia['tipo'] == 'def_usuario';
    final cor = definicao ? const Color(0xFFD97706) : const Color(0xFF16A34A);
    final prazo = tiDataBr(pendencia['validar_ate'] as String?);
    final texto = definicao
        ? 'A TI precisa de uma definição sua. Toque para responder.'
        : (prazo.isNotEmpty
            ? 'Validação agendada até $prazo. Toque para validar.'
            : 'Pronto para você validar. Toque para validar, não validar ou agendar.');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: cor.withOpacity(.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cor.withOpacity(.4)),
      ),
      child: Row(children: [
        Icon(definicao ? Icons.help_outline_rounded : Icons.fact_check_outlined, size: 18, color: cor),
        const SizedBox(width: 8),
        Expanded(
          child: Text(texto,
              style: AppTextStyles.corpoMenor.copyWith(fontWeight: FontWeight.w600, color: AppColors.dark)),
        ),
      ]),
    );
  }
}

/// Primeiro passo do "Novo chamado": escolher entre abrir um card normal
/// pra Sistemas Corporativos e Dados ou reportar um erro do próprio Gente
/// Pole (que já sai endereçado e priorizado, sem o colaborador escolher
/// responsável/tipo/urgência).
class _EscolhaTipoChamadoSheet extends StatelessWidget {
  const _EscolhaTipoChamadoSheet();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFE2E8F0),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            Text('Novo chamado',
                style: AppTextStyles.corpoMedio.copyWith(
                    fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.dark)),
            const SizedBox(height: 16),
            _OpcaoNovoChamado(
              icone: Icons.confirmation_number_outlined,
              titulo: 'Abertura de card',
              descricao: 'Ajuda com a equipe de sistemas corporativos e dados',
              onTap: () => Navigator.of(context).pop('abertura_card'),
            ),
            const SizedBox(height: 12),
            _OpcaoNovoChamado(
              icone: Icons.bug_report_outlined,
              titulo: 'Erro no Gente Pole',
              descricao: 'Ajuda com erro encontrado dentro do sistema Gente Pole',
              onTap: () => Navigator.of(context).pop('erro_gente_pole'),
            ),
          ],
        ),
      ),
    );
  }
}

class _OpcaoNovoChamado extends StatelessWidget {
  final IconData icone;
  final String titulo;
  final String descricao;
  final VoidCallback onTap;

  const _OpcaoNovoChamado({
    required this.icone,
    required this.titulo,
    required this.descricao,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.cinzaClaro,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _corTi.withOpacity(.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icone, size: 20, color: _corTi),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titulo,
                      style: AppTextStyles.corpoMedio.copyWith(
                          fontWeight: FontWeight.w700, color: AppColors.dark)),
                  const SizedBox(height: 2),
                  Text(descricao,
                      style: AppTextStyles.corpoMinimo.copyWith(color: AppColors.cinzaTexto)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.cinzaTexto),
          ]),
        ),
      ),
    );
  }
}

class _DialogAvaliacao extends StatefulWidget {
  final int workItemId;
  final String titulo;
  const _DialogAvaliacao({required this.workItemId, required this.titulo});

  @override
  State<_DialogAvaliacao> createState() => _DialogAvaliacaoState();
}

class _DialogAvaliacaoState extends State<_DialogAvaliacao> {
  final _comentarioCtrl = TextEditingController();
  int? _nota;
  bool _enviando = false;

  static const _rotulos = {
    1: 'Muito insatisfeito',
    2: 'Insatisfeito',
    3: 'Neutro',
    4: 'Satisfeito',
    5: 'Muito satisfeito',
  };

  @override
  void dispose() {
    _comentarioCtrl.dispose();
    super.dispose();
  }

  /// Nota 3 ou menos exige o motivo por escrito.
  bool get _comentarioObrigatorio => _nota != null && _nota! <= 3;
  bool get _podeEnviar =>
      _nota != null &&
      !_enviando &&
      (!_comentarioObrigatorio || _comentarioCtrl.text.trim().isNotEmpty);

  Future<void> _enviar() async {
    if (!_podeEnviar) return;
    setState(() => _enviando = true);
    try {
      await ApiService().avaliarChamadoTI(
        workItemId: widget.workItemId,
        nota: _nota!,
        comentario: _comentarioCtrl.text,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _enviando = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Não foi possível enviar: $e', style: AppTextStyles.corpoBranco),
        backgroundColor: AppColors.erro,
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text('Como foi o atendimento?', style: AppTextStyles.tituloPequeno),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.titulo, style: AppTextStyles.corpoCinza, maxLines: 2, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 14),
            Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(5, (i) {
                  final valor = i + 1;
                  final marcada = _nota != null && valor <= _nota!;
                  return IconButton(
                    onPressed: () => setState(() => _nota = valor),
                    icon: Icon(
                      marcada ? Icons.star_rounded : Icons.star_border_rounded,
                      size: 32,
                      color: const Color(0xFFF59E0B),
                    ),
                  );
                }),
              ),
            ),
            if (_nota != null)
              Center(
                child: Text(_rotulos[_nota]!,
                    style: AppTextStyles.corpoMedio.copyWith(fontWeight: FontWeight.w600)),
              ),
            const SizedBox(height: 14),
            TextField(
              controller: _comentarioCtrl,
              maxLines: 3,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                  hintText: _comentarioObrigatorio
                      ? 'Conta pra gente o que aconteceu (obrigatório)'
                      : 'Quer contar mais alguma coisa? (opcional)'),
            ),
          ],
        ),
      ),
      actions: [
        ElevatedButton(
          onPressed: _podeEnviar ? _enviar : null,
          style: ElevatedButton.styleFrom(backgroundColor: _corTi),
          child: _enviando
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Text('Enviar', style: TextStyle(color: Colors.white)),
        ),
      ],
    );
  }
}
