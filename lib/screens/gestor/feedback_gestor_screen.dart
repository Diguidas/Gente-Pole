import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../models/colaborador_model.dart';
import '../../services/api_service.dart';
import '../../widgets/markdown_texto.dart';
import 'dar_feedback_screen.dart';

const _labelsEstrela = ['1', '2', '3', '4', '5'];

/// Tela "Feedback" do módulo Gestão de Equipe: solicitações de feedback recebidas da
/// equipe (Atender/Recusar), botão para dar um novo feedback estruturado e
/// o histórico do que o gestor já deu. Diferente da tela "Elogiar" (módulo
/// "Para Você"), que é reconhecimento livre entre colegas sem notas.
class FeedbackGestorScreen extends StatefulWidget {
  const FeedbackGestorScreen({super.key});

  @override
  State<FeedbackGestorScreen> createState() => _FeedbackGestorScreenState();
}

class _FeedbackGestorScreenState extends State<FeedbackGestorScreen> {
  final _api = ApiService();
  bool _carregando = true;

  Map<int, Map<String, dynamic>> _colaboradoresPorId = {};
  List<Map<String, dynamic>> _pendentes = [];
  List<Map<String, dynamic>> _dados = [];
  List<Map<String, dynamic>> _itensEmpresa = [];

  int get _meuId => _api.colaboradorAtual!.id;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    setState(() => _carregando = true);
    final meuId = _meuId;
    final resultados = await Future.wait([
      _api.buscarTodosColaboradores(),
      _api.listarSolicitacoesFeedbackRecebidas(meuId, apenasPendentes: true),
      _api.listarFeedbacksDadosPor(meuId),
      _api.listarItensEmpresaFeedback(),
    ]);
    if (!mounted) return;
    final colaboradores = resultados[0] as List<Map<String, dynamic>>;
    setState(() {
      _colaboradoresPorId = {
        for (final c in colaboradores) c['id'] as int: c,
      };
      // Adiciona o próprio gestor (não vem em buscarTodosColaboradores, que
      // exclui o usuário logado) pra resolver nomes no histórico se preciso.
      final eu = _api.colaboradorAtual;
      if (eu != null) {
        _colaboradoresPorId[eu.id] = {
          'id': eu.id,
          'nome': eu.nome,
          'setor': eu.setor,
          'cargo': eu.cargo,
        };
      }
      _pendentes = resultados[1] as List<Map<String, dynamic>>;
      _dados = resultados[2] as List<Map<String, dynamic>>;
      _itensEmpresa = resultados[3] as List<Map<String, dynamic>>;
      _carregando = false;
    });
  }

  Future<void> _abrirDarFeedback({
    Map<String, dynamic>? colaborador,
    int? solicitacaoId,
  }) async {
    ColaboradorModel? preSelecionado;
    if (colaborador != null) {
      preSelecionado = ColaboradorModel(
        id: colaborador['id'] as int,
        matricula: colaborador['matricula'] as String? ?? '',
        nome: colaborador['nome'] as String? ?? '',
        setor: colaborador['setor'] as String?,
        cargo: colaborador['cargo'] as String?,
      );
    }
    final enviado = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => DarFeedbackScreen(
          colaboradorPreSelecionado: preSelecionado,
          solicitacaoId: solicitacaoId,
        ),
      ),
    );
    if (enviado == true) {
      await _carregar();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Feedback enviado!',
            style: AppTextStyles.corpoNormal.copyWith(color: Colors.white)),
        backgroundColor: AppColors.sucesso,
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  Future<void> _recusarSolicitacao(int id) async {
    await _api.recusarSolicitacaoFeedback(id);
    await _carregar();
  }

  String _nomeItem(int itemId) {
    final item = _itensEmpresa.where((i) => i['id'] == itemId).toList();
    if (item.isEmpty) return 'Item $itemId';
    return item.first['nome'] as String? ?? 'Item $itemId';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          Container(
            height: 200,
            decoration: const BoxDecoration(gradient: AppColors.gradientePrincipal),
          ),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () => Navigator.pop(context),
                        child: const Icon(
                          Icons.arrow_back_ios_new_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Feedback',
                                style: AppTextStyles.tituloGrande.copyWith(color: Colors.white)),
                            Text('Avalie sua equipe e responda pedidos',
                                style: AppTextStyles.corpoBranco
                                    .copyWith(color: AppColors.brancoOp80)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Container(
                    width: double.infinity,
                    clipBehavior: Clip.antiAlias,
                    decoration: const BoxDecoration(
                      color: Color(0xFFF8F9FC),
                      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                    ),
                    child: _carregando
                        ? const Center(
                            child: CircularProgressIndicator(color: AppColors.magenta))
                        : SingleChildScrollView(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: ElevatedButton.icon(
                                    onPressed: () => _abrirDarFeedback(),
                                    icon: const Icon(Icons.rate_review_outlined, size: 16),
                                    label: Text('Dar Feedback',
                                        style: AppTextStyles.corpoNormal
                                            .copyWith(color: Colors.white)),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.magenta,
                                      foregroundColor: Colors.white,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 20),

                                if (_pendentes.isNotEmpty) ...[
                                  Text('Solicitações pendentes (${_pendentes.length})',
                                      style: AppTextStyles.labelSecao),
                                  const SizedBox(height: 10),
                                  ..._pendentes.map(_cardPendente),
                                  const SizedBox(height: 24),
                                ],

                                Text('Colaboradores com feedback (${_grupos().length})',
                                    style: AppTextStyles.labelSecao),
                                const SizedBox(height: 10),
                                if (_dados.isEmpty)
                                  Text('Você ainda não deu feedback pra ninguém da equipe. Toque no nome para ver o histórico.',
                                      style: AppTextStyles.corpoCinza)
                                else
                                  ..._grupos().map(_cardPessoa),
                                const SizedBox(height: 20),
                              ],
                            ),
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

  Widget _cardPendente(Map<String, dynamic> s) {
    // feedback_solicitacoes.solicitante_id é text no banco (guarda o id do
    // colaborador como string), não integer — 'as int' direto quebra.
    final solicitante =
        _colaboradoresPorId[int.parse(s['solicitante_id'].toString())];
    final mensagem = s['mensagem'] as String?;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.magentaOp18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${solicitante?['nome'] ?? 'Alguém'} pediu um feedback seu',
              style: AppTextStyles.corpoNormal.copyWith(fontWeight: FontWeight.w600)),
          if (mensagem != null && mensagem.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(mensagem, style: AppTextStyles.corpoMenor),
            ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                // feedback_solicitacoes.id é bigint — o PostgREST/Supabase
                // serializa como string, então 'as int' quebra.
                onPressed: () =>
                    _recusarSolicitacao(int.parse(s['id'].toString())),
                child: Text('Recusar', style: AppTextStyles.corpoMenor),
              ),
              const SizedBox(width: 4),
              ElevatedButton(
                onPressed: () => _abrirDarFeedback(
                  colaborador: solicitante,
                  solicitacaoId: int.parse(s['id'].toString()),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.magenta,
                  foregroundColor: Colors.white,
                ),
                child: Text('Atender',
                    style: AppTextStyles.corpoMenor.copyWith(color: Colors.white)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // Pessoas que já receberam feedback (a mais recente primeiro); tocar abre o histórico.
  final Set<int> _abertos = {};

  List<MapEntry<int, List<Map<String, dynamic>>>> _grupos() {
    final por = <int, List<Map<String, dynamic>>>{};
    for (final f in _dados) {
      por.putIfAbsent(f['colaborador_id'] as int, () => []).add(f);
    }
    return por.entries.toList(); // _dados já vem do mais novo para o mais antigo
  }

  String _dataHora(dynamic iso) {
    final d = DateTime.tryParse('${iso ?? ''}')?.toLocal();
    if (d == null) return '';
    String p(int n) => n.toString().padLeft(2, '0');
    return '${p(d.day)}/${p(d.month)}/${d.year} às ${p(d.hour)}:${p(d.minute)}';
  }

  Widget _cardPessoa(MapEntry<int, List<Map<String, dynamic>>> g) {
    final colab = _colaboradoresPorId[g.key];
    final aberto = _abertos.contains(g.key);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: aberto ? AppColors.magenta.withOpacity(0.5) : const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() => aberto ? _abertos.remove(g.key) : _abertos.add(g.key)),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${colab?['nome'] ?? 'Colaborador removido'}',
                            style: AppTextStyles.corpoMedio
                                .copyWith(color: AppColors.magenta, fontWeight: FontWeight.w700)),
                        Text(
                            '${g.value.length} feedback${g.value.length == 1 ? '' : 's'} · último em ${_dataHora(g.value.first['criado_em'])}',
                            style: AppTextStyles.corpoMinimo),
                      ],
                    ),
                  ),
                  Icon(aberto ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                      color: Colors.grey),
                ],
              ),
            ),
          ),
          if (aberto)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
              child: Column(children: [for (final f in g.value) _itemHistorico(f)]),
            ),
        ],
      ),
    );
  }

  Widget _itemHistorico(Map<String, dynamic> f) {
    final presencial = f['presencial'] as bool?;
    final itensNotas = (f['itens_notas'] as Map?)?.cast<String, dynamic>() ?? {};
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(10)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.schedule_rounded, size: 14, color: Colors.grey),
              const SizedBox(width: 4),
              Expanded(
                child: Text(_dataHora(f['criado_em']),
                    style: AppTextStyles.corpoMinimo.copyWith(fontWeight: FontWeight.w600)),
              ),
              if (presencial == true) _Selo(texto: 'Presencial', cor: AppColors.sucesso),
            ],
          ),
          const SizedBox(height: 6),
          MarkdownTexto(f['texto'] as String? ?? '', italicoCinza: true, style: AppTextStyles.corpoNormal),
          if (itensNotas.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final entry in itensNotas.entries)
                  if ((entry.value as num?) != null)
                    _Selo(
                      texto:
                          '${_nomeItem(int.parse(entry.key))}: ${_labelsEstrela[(entry.value as num).toInt() - 1]}★',
                      cor: AppColors.magenta,
                    ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Selo extends StatelessWidget {
  final String texto;
  final Color cor;
  const _Selo({required this.texto, required this.cor});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: cor.withOpacity(0.1), borderRadius: BorderRadius.circular(20)),
      child: Text(texto,
          style: AppTextStyles.corpoMinimo.copyWith(color: cor, fontWeight: FontWeight.w600)),
    );
  }
}
