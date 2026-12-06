import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../models/colaborador_model.dart';
import '../../services/api_service.dart';
import '../../widgets/gentia_resumo_feedback.dart';
import 'pdi_do_feedback_dialog.dart';

/// Tela "Dar Feedback" do módulo Gestão de Equipe — feedback estruturado e avaliado
/// por estrelas que o gestor dá a um colaborador da equipe. Diferente da
/// tela "Elogiar" (reconhecimento livre, sem notas, entre quaisquer
/// colegas): aqui sempre há itens da empresa avaliados de 1 a 5 estrelas,
/// modelo de texto opcional, marcação de presencial e anotações internas
/// visíveis só para o autor.
///
/// Pode ser aberta em duas situações:
/// - Standalone, a partir do botão "Dar Feedback" — [colaboradorPreSelecionado]
///   e [solicitacaoId] nulos, o gestor escolhe o colaborador na busca.
/// - Atendendo uma solicitação pendente da equipe — ambos os parâmetros
///   preenchidos, o colaborador já vem travado e ao enviar a solicitação é
///   marcada como atendida.
class DarFeedbackScreen extends StatefulWidget {
  final ColaboradorModel? colaboradorPreSelecionado;
  final int? solicitacaoId;

  const DarFeedbackScreen({
    super.key,
    this.colaboradorPreSelecionado,
    this.solicitacaoId,
  });

  @override
  State<DarFeedbackScreen> createState() => _DarFeedbackScreenState();
}

class _DarFeedbackScreenState extends State<DarFeedbackScreen> {
  final _api = ApiService();
  final _buscaCtrl = TextEditingController();
  final _textoCtrl = TextEditingController();
  final _notasInternasCtrl = TextEditingController();

  bool _carregando = true;
  bool _enviando = false;

  // Equipe que já está pronta para feedback (AVD/AVPE concluída, ainda sem feedback).
  List<Map<String, dynamic>> _prontos = [];

  // 'avd' | 'avpe' quando o colaborador veio de um chip "Prontos para feedback".
  String? _foco;

  List<Map<String, dynamic>> _todosColaboradores = [];
  List<Map<String, dynamic>> _filtrados = [];
  Map<String, dynamic>? _colaboradorSelecionado;

  List<Map<String, dynamic>> _gruposItensEmpresa = [];
  List<Map<String, dynamic>> _itensEmpresa = [];
  List<Map<String, dynamic>> _modelos = [];
  int? _modeloSelecionadoId;

  bool get _modeloEhPosAvd {
    final id = _modeloSelecionadoId;
    if (id == null) return false;
    final m = _modelos.where((x) => x['id'] == id);
    if (m.isEmpty) return false;
    var t = '${m.first['titulo'] ?? ''} ${m.first['titulo_feedback'] ?? ''}'.toLowerCase();
    const de = 'áàâãäéèêëíìîïóòôõöúùûüç';
    const para = 'aaaaaeeeeiiiiooooouuuuc';
    for (var i = 0; i < de.length; i++) {
      t = t.replaceAll(de[i], para[i]);
    }
    return t.contains('avd') && RegExp(r'pos').hasMatch(t);
  }
  final Map<int, int> _notasPorItem = {}; // item id -> nota 1-5

  bool _presencial = false;

  // Quando o modelo escolhido tem perguntas estruturadas, cada uma ganha seu
  // próprio campo de resposta (em vez do único _textoCtrl).
  List<Map<String, dynamic>> _perguntasModelo = [];
  final List<TextEditingController> _respostasPerguntas = [];
  GlobalKey<GentIaPreencherModeloState> _gentiaKey = GlobalKey<GentIaPreencherModeloState>();
  String? _tituloFeedbackModelo;
  String? _objetivoModelo;

  @override
  void initState() {
    super.initState();
    if (widget.colaboradorPreSelecionado != null) {
      final c = widget.colaboradorPreSelecionado!;
      _colaboradorSelecionado = {
        'id': c.id,
        'nome': c.nome,
        'setor': c.setor,
        'cargo': c.cargo,
      };
    }
    _carregar();
    _buscaCtrl.addListener(_filtrar);
  }

  @override
  void dispose() {
    _buscaCtrl.dispose();
    _textoCtrl.dispose();
    _notasInternasCtrl.dispose();
    for (final c in _respostasPerguntas) {
      c.dispose();
    }
    super.dispose();
  }

  /// Só quem está sob a liderança do gestor logado (mesma regra do web:
  /// equipe do gestor via setores efetivos + colaborador_hierarquia).
  Future<List<Map<String, dynamic>>> _minhaEquipe() async {
    final equipe = await _api.buscarMinhaEquipe();
    return equipe
        .map((c) => <String, dynamic>{
              'id': c.id,
              'nome': c.nome,
              'setor': c.setor,
              'cargo': c.cargo,
            })
        .toList();
  }

  Future<void> _carregar() async {
    setState(() => _carregando = true);
    final resultados = await Future.wait([
      _minhaEquipe(),
      _api.listarItensEmpresaFeedback(),
      _api.listarModelosFeedback(apenasAtivos: true),
      _api.listarGruposItensEmpresaFeedback(),
    ]);
    if (!mounted) return;
    setState(() {
      _todosColaboradores = resultados[0] as List<Map<String, dynamic>>;
      _filtrados = _todosColaboradores;
      _itensEmpresa = resultados[1] as List<Map<String, dynamic>>;
      _modelos = resultados[2] as List<Map<String, dynamic>>;
      _gruposItensEmpresa = resultados[3] as List<Map<String, dynamic>>;
      _carregando = false;
    });
    _carregarProntos();
  }

  Future<void> _carregarProntos() async {
    final autorId = _api.colaboradorAtual?.id;
    if (autorId == null) return;
    final ids = [
      for (final c in _todosColaboradores)
        if (c['id'] is int) c['id'] as int
    ];
    final r = await _api.listarProntosParaFeedback(
        colaboradorIds: ids, autorId: autorId);
    if (!mounted) return;
    setState(() => _prontos = r);
  }

  /// "Prontos para feedback": atalhos para quem já fechou AVD/AVPE.
  Widget _sugestoesProntos() {
    final lista = [
      for (final p in _prontos)
        if (_todosColaboradores.any((c) => c['id'] == p['colaborador_id'])) p
    ];
    if (lista.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Prontos para feedback',
              style: AppTextStyles.corpoMedio.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text('Quem da sua equipe já fechou a AVD ou a AVPE e ainda não recebeu feedback depois dela.',
              style: AppTextStyles.corpoMenor),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final p in lista.take(12))
                Builder(builder: (_) {
                  final colab = _todosColaboradores
                      .firstWhere((c) => c['id'] == p['colaborador_id']);
                  final rotulo =
                      p['tipo'] == 'periodo_experiencia' ? 'AVPE' : 'AVD';
                  final selecionado =
                      _colaboradorSelecionado?['id'] == colab['id'];
                  return ActionChip(
                    avatar: Icon(
                        selecionado
                            ? Icons.check_circle_rounded
                            : Icons.person_add_alt_1_rounded,
                        size: 16,
                        color: AppColors.magenta),
                    label: Text('${colab['nome']} · $rotulo',
                        style: AppTextStyles.corpoMenor),
                    backgroundColor: selecionado
                        ? AppColors.magentaOp15
                        : Colors.white,
                    side: BorderSide(
                        color: selecionado
                            ? AppColors.magenta
                            : const Color(0xFFE2E8F0)),
                    onPressed: () => setState(() {
                      _colaboradorSelecionado = colab;
                      _foco = rotulo == 'AVPE' ? 'avpe' : 'avd';
                      _buscaCtrl.clear();
                    }),
                  );
                }),
            ],
          ),
        ],
      ),
    );
  }

  List<Map<String, dynamic>> _itensDoGrupo(int grupoId) =>
      _itensEmpresa.where((i) => i['grupo_id'] == grupoId).toList();

  void _filtrar() {
    final q = _buscaCtrl.text.toLowerCase().trim();
    setState(() {
      _filtrados = q.isEmpty
          ? _todosColaboradores
          : _todosColaboradores.where((c) {
              final nome = (c['nome'] as String? ?? '').toLowerCase();
              final setor = (c['setor'] as String? ?? '').toLowerCase();
              return nome.contains(q) || setor.contains(q);
            }).toList();
    });
  }

  void _selecionarModelo(int? modeloId) {
    setState(() {
      _modeloSelecionadoId = modeloId;
      for (final c in _respostasPerguntas) {
        c.dispose();
      }
      _respostasPerguntas.clear();
      _gentiaKey = GlobalKey<GentIaPreencherModeloState>();
      _perguntasModelo = [];
      _tituloFeedbackModelo = null;
      _objetivoModelo = null;
      if (modeloId == null) {
        _textoCtrl.clear();
        return;
      }
      final modelo = _modelos.firstWhere((m) => m['id'] == modeloId);
      final perguntas = modelo['perguntas'] as List?;
      if (perguntas != null && perguntas.isNotEmpty) {
        _textoCtrl.clear();
        _perguntasModelo = List<Map<String, dynamic>>.from(perguntas);
        _respostasPerguntas.addAll(
            List.generate(_perguntasModelo.length, (_) => TextEditingController()));
        _tituloFeedbackModelo = modelo['titulo_feedback'] as String?;
        _objetivoModelo = modelo['objetivo'] as String?;
      } else {
        _textoCtrl.text = modelo['texto'] as String? ?? '';
      }
    });
  }

  bool get _podeEnviar =>
      _colaboradorSelecionado != null &&
      (_perguntasModelo.isNotEmpty
          ? _respostasPerguntas.every((c) => c.text.trim().isNotEmpty)
          : _textoCtrl.text.trim().isNotEmpty) &&
      _itensEmpresa.every((item) => _notasPorItem[item['id'] as int] != null);

  /// Texto final em markdown: com perguntas, título/objetivo do modelo +
  /// "**pergunta**/legenda/resposta" (igual ao web).
  String get _textoFinal {
    if (_perguntasModelo.isEmpty) return _textoCtrl.text.trim();
    final buffer = StringBuffer();
    if ((_tituloFeedbackModelo ?? '').isNotEmpty) {
      buffer.writeln('**$_tituloFeedbackModelo**');
      buffer.writeln();
    }
    if ((_objetivoModelo ?? '').isNotEmpty) {
      buffer.writeln('**Objetivo:** $_objetivoModelo');
      buffer.writeln();
    }
    for (var i = 0; i < _perguntasModelo.length; i++) {
      final titulo = _perguntasModelo[i]['titulo'] as String? ?? '';
      final legenda = _perguntasModelo[i]['legenda'] as String? ?? '';
      buffer.writeln('**$titulo**');
      if (legenda.isNotEmpty) buffer.writeln('*$legenda*'); // orientação do modelo em itálico
      buffer.writeln('**Resposta do gestor:** ${_respostasPerguntas[i].text.trim()}');
      if (i < _perguntasModelo.length - 1) buffer.writeln();
    }
    return buffer.toString().trim();
  }

  /// Resposta da pergunta do modelo que trata de PDI / ações de desenvolvimento ('' se não houver).
  String get _textoPerguntaPdi {
    final idx = indicesPerguntasPdi([for (final p in _perguntasModelo) '${p['titulo'] ?? ''}'])
        .where((i) => i < _respostasPerguntas.length);
    for (final i in idx) {
      final t = _respostasPerguntas[i].text.trim();
      if (t.isNotEmpty) return t;
    }
    return '';
  }

  Future<void> _enviar() async {
    if (!_podeEnviar || _enviando) return;
    final autorId = _api.colaboradorAtual?.id;
    if (autorId == null) return;
    setState(() => _enviando = true);

    try {
      final feedbackId = await _api.criarFeedbackAvaliacao(
        colaboradorId: _colaboradorSelecionado!['id'] as int,
        autorId: autorId,
        texto: _textoFinal,
        anonimo: false,
        presencial: _presencial,
        anotacoesInternas: _notasInternasCtrl.text.trim().isEmpty
            ? null
            : _notasInternasCtrl.text.trim(),
        modeloId: _modeloSelecionadoId,
        itensNotas: _notasPorItem,
      );

      if (widget.solicitacaoId != null) {
        await _api.marcarSolicitacaoFeedbackAtendida(
            widget.solicitacaoId!, feedbackId);
      }

      if (!mounted) return;
      // Ações de desenvolvimento acordadas no feedback viram PDI (o gestor revisa antes de criar).
      final textoPdi = _textoPerguntaPdi;
      if (textoPdi.isNotEmpty) {
        final criou = await revisarECriarPdiDoFeedback(context,
            colaboradorId: _colaboradorSelecionado!['id'] as int,
            colaboradorNome: '${_colaboradorSelecionado!['nome'] ?? ''}',
            criadoPor: '$autorId',
            textoPdi: textoPdi);
        if (!mounted) return;
        if (criou) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('PDI criado. Ele já aparece no plano do colaborador.',
                style: AppTextStyles.corpoNormal.copyWith(color: Colors.white)),
            backgroundColor: AppColors.sucesso,
            behavior: SnackBarBehavior.floating,
          ));
        }
      }
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Erro ao enviar feedback: $e',
            style: AppTextStyles.corpoNormal.copyWith(color: Colors.white)),
        backgroundColor: AppColors.erro,
        behavior: SnackBarBehavior.floating,
      ));
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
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
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Dar Feedback',
                              style: AppTextStyles.tituloGrande.copyWith(color: Colors.white)),
                          Text('Avalie e oriente um colaborador da sua equipe',
                              style: AppTextStyles.corpoBranco
                                  .copyWith(color: AppColors.brancoOp80)),
                        ],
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
                                Text('Colaborador', style: AppTextStyles.labelSecao),
                                const SizedBox(height: 8),
                                if (widget.solicitacaoId != null)
                                  _cardColaboradorTravado()
                                else
                                  _buscaColaborador(),
                                const SizedBox(height: 18),

                                for (final grupo in _gruposItensEmpresa) ...[
                                  Builder(builder: (_) {
                                    final itensDoGrupo = _itensDoGrupo(grupo['id'] as int);
                                    if (itensDoGrupo.isEmpty) return const SizedBox.shrink();
                                    return Padding(
                                      padding: const EdgeInsets.only(bottom: 12),
                                      child: Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.all(14),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius: BorderRadius.circular(14),
                                          border: Border.all(color: const Color(0xFFE2E8F0)),
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            if ((grupo['titulo'] as String? ?? '').isNotEmpty) ...[
                                              Text(grupo['titulo'] as String,
                                                  style: AppTextStyles.corpoMedio
                                                      .copyWith(fontWeight: FontWeight.w700)),
                                              const SizedBox(height: 10),
                                            ],
                                            for (var i = 0; i < itensDoGrupo.length; i++) ...[
                                              if (i > 0) const Divider(height: 20),
                                              _CardItemEmpresa(
                                                nome: itensDoGrupo[i]['nome'] as String? ?? '',
                                                legenda: itensDoGrupo[i]['legenda'] as String? ?? '',
                                                nota: _notasPorItem[itensDoGrupo[i]['id'] as int] ?? 0,
                                                onChanged: (n) => setState(() =>
                                                    _notasPorItem[itensDoGrupo[i]['id'] as int] = n),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    );
                                  }),
                                ],

                                Text('Modelo de feedback (opcional)',
                                    style: AppTextStyles.labelSecao),
                                const SizedBox(height: 8),
                                if (_modelos.isEmpty)
                                  Text('Nenhum modelo cadastrado ainda.',
                                      style: AppTextStyles.corpoCinza)
                                else
                                  Container(
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: const Color(0xFFE2E8F0)),
                                    ),
                                    padding: const EdgeInsets.symmetric(horizontal: 12),
                                    child: DropdownButtonHideUnderline(
                                      child: DropdownButton<int?>(
                                        value: _modeloSelecionadoId,
                                        isExpanded: true,
                                        hint: Text('Escrever livremente',
                                            style: AppTextStyles.corpoNormal),
                                        onChanged: _selecionarModelo,
                                        items: [
                                          DropdownMenuItem<int?>(
                                            value: null,
                                            child: Text('Escrever livremente',
                                                style: AppTextStyles.corpoNormal),
                                          ),
                                          ..._modelos.map((m) => DropdownMenuItem<int?>(
                                                value: m['id'] as int,
                                                child: Text(m['titulo'] as String? ?? '',
                                                    style: AppTextStyles.corpoNormal),
                                              )),
                                        ],
                                      ),
                                    ),
                                  ),
                                const SizedBox(height: 14),

                                // Gent✦IA: resumo da AVD + elogios; o gestor escolhe o que entra.
                                if (_perguntasModelo.isNotEmpty)
                                  GentIaPreencherModelo(
                                    key: _gentiaKey,
                                    posAvd: _modeloEhPosAvd,
                                    cargo: _colaboradorSelecionado?['cargo'] as String?,
                                    colaboradorId:
                                        _colaboradorSelecionado?['id'] as int?,
                                    modeloId: _modeloSelecionadoId,
                                    foco: _foco,
                                    controllers: _respostasPerguntas,
                                    titulos: [for (final p in _perguntasModelo) '${p['titulo'] ?? ''}'],
                                    onMudou: () => setState(() {}),
                                  ),
                                const SizedBox(height: 14),

                                if (_perguntasModelo.isNotEmpty) ...[
                                  if ((_tituloFeedbackModelo ?? '').isNotEmpty) ...[
                                    Text(_tituloFeedbackModelo!,
                                        style: AppTextStyles.corpoMedio
                                            .copyWith(fontWeight: FontWeight.w700)),
                                    const SizedBox(height: 4),
                                  ],
                                  if ((_objetivoModelo ?? '').isNotEmpty) ...[
                                    Text('Objetivo: $_objetivoModelo',
                                        style: AppTextStyles.corpoMenor),
                                    const SizedBox(height: 12),
                                  ],
                                  for (var i = 0; i < _perguntasModelo.length; i++)
                                    Container(
                                      width: double.infinity,
                                      margin: const EdgeInsets.only(bottom: 12),
                                      padding: const EdgeInsets.all(14),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: const Color(0xFFE2E8F0)),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(_perguntasModelo[i]['titulo'] as String? ?? '',
                                              style: AppTextStyles.corpoMedio
                                                  .copyWith(fontWeight: FontWeight.w700)),
                                          if ((_perguntasModelo[i]['legenda'] as String? ?? '')
                                              .isNotEmpty) ...[
                                            const SizedBox(height: 2),
                                            Text(_perguntasModelo[i]['legenda'] as String,
                                                style: AppTextStyles.corpoMenor),
                                          ],
                                          const SizedBox(height: 8),
                                          TextField(
                                            controller: _respostasPerguntas[i],
                                            maxLines: 4,
                                            onChanged: (_) => setState(() {}),
                                            style: AppTextStyles.corpoNormal,
                                            decoration: InputDecoration(
                                              hintText: 'Sua resposta...',
                                              hintStyle: AppTextStyles.corpoCinza,
                                              filled: true,
                                              fillColor: AppColors.cinzaClaro,
                                              border: OutlineInputBorder(
                                                borderRadius: BorderRadius.circular(12),
                                                borderSide: BorderSide.none,
                                              ),
                                            ),
                                          ),
                                          // Ajuste por pergunta: corrige/melhora a partir do que o gestor editou.
                                          if (_respostasPerguntas[i].text.trim().isNotEmpty)
                                            Builder(builder: (context) {
                                              final g = _gentiaKey.currentState;
                                              final restantes = g?.ajustesRestantes(i) ?? 2;
                                              return Padding(
                                                padding: const EdgeInsets.only(top: 6),
                                                child: TextButton.icon(
                                                  onPressed: (g == null || g.ocupada || restantes <= 0)
                                                      ? null
                                                      : () => g.ajustarPergunta(i),
                                                  icon: const Icon(Icons.auto_awesome_rounded,
                                                      size: 15, color: AppColors.magenta),
                                                  label: Text(
                                                      restantes <= 0
                                                          ? 'Ajustes da Gent✦IA esgotados'
                                                          : 'Corrigir / melhorar com Gent✦IA ($restantes ${restantes == 1 ? 'restante' : 'restantes'})',
                                                      style: TextStyle(
                                                          fontSize: 11.5,
                                                          fontWeight: FontWeight.w600,
                                                          color: restantes <= 0
                                                              ? AppColors.cinzaTexto
                                                              : AppColors.magenta)),
                                                ),
                                              );
                                            }),
                                        ],
                                      ),
                                    ),
                                ] else ...[
                                TextField(
                                  controller: _textoCtrl,
                                  maxLines: 5,
                                  maxLength: 1000,
                                  style: AppTextStyles.corpoNormal,
                                  decoration: InputDecoration(
                                    hintText: 'Escreva o feedback...',
                                    hintStyle: AppTextStyles.corpoCinza,
                                    filled: true,
                                    fillColor: Colors.white,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: const BorderSide(color: AppColors.magenta),
                                    ),
                                  ),
                                  onChanged: (_) => setState(() {}),
                                ),
                                const SizedBox(height: 8),
                                GentIaMelhorarFeedback(
                                  colaboradorId:
                                      _colaboradorSelecionado?['id'] as int?,
                                  foco: _foco,
                                  controller: _textoCtrl,
                                  onMudou: () => setState(() {}),
                                ),
                                ],
                                const SizedBox(height: 14),

                                _switchCard(
                                  label: 'Feedback presencial',
                                  descricao: 'Marque se essa conversa aconteceu pessoalmente.',
                                  valor: _presencial,
                                  onChanged: (v) => setState(() => _presencial = v),
                                ),
                                const SizedBox(height: 18),

                                Text('Anotações internas', style: AppTextStyles.labelSecao),
                                const SizedBox(height: 4),
                                Text(
                                  'Registre aqui pontos de desenvolvimentos, oportunidades de melhoria e ideias de ação que vão ajudar a construir o PDI do colaborador.',
                                  style: AppTextStyles.corpoMenor,
                                ),
                                const SizedBox(height: 8),
                                TextField(
                                  controller: _notasInternasCtrl,
                                  maxLines: 3,
                                  style: AppTextStyles.corpoNormal,
                                  decoration: InputDecoration(
                                    hintText: 'Anotações pessoais sobre essa conversa (opcional)...',
                                    hintStyle: AppTextStyles.corpoCinza,
                                    filled: true,
                                    fillColor: AppColors.cinzaClaro,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide.none,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 24),

                                Align(
                                  alignment: Alignment.centerRight,
                                  child: ElevatedButton.icon(
                                    onPressed: (_podeEnviar && !_enviando) ? _enviar : null,
                                    icon: _enviando
                                        ? const SizedBox(
                                            width: 14,
                                            height: 14,
                                            child: CircularProgressIndicator(
                                                strokeWidth: 2, color: Colors.white),
                                          )
                                        : const Icon(Icons.send_rounded, size: 16),
                                    label: Text('Enviar feedback',
                                        style: AppTextStyles.corpoNormal
                                            .copyWith(color: Colors.white)),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.magenta,
                                      foregroundColor: Colors.white,
                                    ),
                                  ),
                                ),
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

  Widget _cardColaboradorTravado() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          const Icon(Icons.lock_outline_rounded, size: 16, color: AppColors.cinzaTexto),
          const SizedBox(width: 8),
          Expanded(
            child: Text(_colaboradorSelecionado?['nome'] as String? ?? '—',
                style: AppTextStyles.corpoMedio.copyWith(fontWeight: FontWeight.w600)),
          ),
          Text('atendendo solicitação', style: AppTextStyles.corpoMenor),
        ],
      ),
    );
  }

  Widget _buscaColaborador() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sugestoesProntos(),
        TextField(
          controller: _buscaCtrl,
          style: AppTextStyles.corpoNormal,
          decoration: InputDecoration(
            hintText: 'Buscar colaborador...',
            hintStyle: AppTextStyles.corpoCinza,
            prefixIcon: const Icon(Icons.search_rounded),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
            ),
          ),
        ),
        if (_colaboradorSelecionado != null) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.magentaOp15,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Selecionado: ${_colaboradorSelecionado!['nome']}',
                    style: AppTextStyles.corpoMedio,
                  ),
                ),
                GestureDetector(
                  onTap: () => setState(() => _colaboradorSelecionado = null),
                  child: const Icon(Icons.close_rounded, size: 18, color: AppColors.cinzaTexto),
                ),
              ],
            ),
          ),
        ],
        if (_buscaCtrl.text.isNotEmpty && _colaboradorSelecionado == null)
          Container(
            margin: const EdgeInsets.only(top: 6),
            constraints: const BoxConstraints(maxHeight: 220),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: _filtrados.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text('Nenhum colaborador encontrado', style: AppTextStyles.corpoCinza),
                  )
                : ListView.builder(
                    padding: EdgeInsets.zero,
                    shrinkWrap: true,
                    itemCount: _filtrados.length,
                    itemBuilder: (context, i) {
                      final c = _filtrados[i];
                      return ListTile(
                        dense: true,
                        title: Text(c['nome'] as String? ?? '', style: AppTextStyles.corpoNormal),
                        subtitle: Text(c['setor'] as String? ?? '', style: AppTextStyles.corpoMenor),
                        onTap: () {
                          setState(() {
                            _colaboradorSelecionado = c;
                            _foco = null;
                            _buscaCtrl.clear();
                          });
                        },
                      );
                    },
                  ),
          ),
      ],
    );
  }

  Widget _switchCard({
    required String label,
    required String descricao,
    required bool valor,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: AppTextStyles.corpoNormal.copyWith(fontWeight: FontWeight.w600)),
                Text(descricao, style: AppTextStyles.corpoMenor),
              ],
            ),
          ),
          Switch(value: valor, onChanged: onChanged, activeColor: AppColors.magenta),
        ],
      ),
    );
  }
}

class _CardItemEmpresa extends StatelessWidget {
  final String nome;
  final String legenda;
  final int nota;
  final ValueChanged<int> onChanged;

  const _CardItemEmpresa(
      {required this.nome, required this.legenda, required this.nota, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(nome, style: AppTextStyles.corpoMedio.copyWith(fontWeight: FontWeight.w700)),
        if (legenda.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(legenda, style: AppTextStyles.corpoMenor),
          ),
        const SizedBox(height: 8),
        _Estrelas(nota: nota, onChanged: onChanged),
        if (nota > 0)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(_legendasEstrela[nota - 1],
                style: AppTextStyles.corpoMenor.copyWith(fontWeight: FontWeight.w600)),
          ),
      ],
    );
  }
}

const _legendasEstrela = [
  'Insatisfatório',
  'Abaixo do esperado',
  'Dentro do esperado',
  'Acima do esperado',
  'Excelente',
];

class _Estrelas extends StatelessWidget {
  final int nota;
  final ValueChanged<int> onChanged;

  const _Estrelas({required this.nota, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: List.generate(5, (i) {
        final valor = i + 1;
        final preenchida = valor <= nota;
        return Tooltip(
          message: _legendasEstrela[i],
          triggerMode: TooltipTriggerMode.longPress,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => onChanged(valor),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Icon(
                preenchida ? Icons.star_rounded : Icons.star_outline_rounded,
                size: 28,
                color: preenchida ? const Color(0xFFF59E0B) : AppColors.cinzaTexto.withOpacity(0.5),
              ),
            ),
          ),
        );
      }),
    );
  }
}
