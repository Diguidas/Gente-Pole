import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../services/api_service.dart';

class PesquisaRespostaScreen extends StatefulWidget {
  final int pesquisaId;
  final String titulo;
  final bool anonima;
  final bool pedirOptIn;
  final String? descricao;

  /// Imagem de topo (opcional) cadastrada no admin.
  final String? imagemUrl;

  /// Envio exato da pesquisa (quando a lista já sabe). Sem ele, o envio é deduzido.
  final int? envioId;

  const PesquisaRespostaScreen({
    super.key,
    this.envioId,
    required this.pesquisaId,
    required this.titulo,
    required this.anonima,
    this.pedirOptIn = false,
    this.descricao,
    this.imagemUrl,
  });

  @override
  State<PesquisaRespostaScreen> createState() =>
      _PesquisaRespostaScreenState();
}

class _PesquisaRespostaScreenState extends State<PesquisaRespostaScreen>
    with WidgetsBindingObserver {
  final _api = ApiService();
  List<Map<String, dynamic>> _perguntas = [];
  bool _loading = true;
  bool _enviando = false;

  // Guarda as respostas: pergunta_id → valor (String | int | bool | Set<String> | Map<String,String>)
  final Map<int, dynamic> _respostas = {};

  // Motivo obrigatorio ao responder "Não" em perguntas sim/não com
  // `pedir_motivo_se_nao` (mesma gravacao do web: vai em valor_texto).
  final Map<int, String> _motivosNao = {};
  final Map<int, TextEditingController> _motivoControllers = {};

  // Matriz com `pedir_motivo_linhas`: pergunta_id → {linha → motivo}.
  final Map<int, Map<String, String>> _motivosLinhas = {};
  final Map<String, TextEditingController> _motivoLinhaControllers = {};

  // Justificativa da resposta (qualquer tipo de pergunta com `pedir_justificativa`).
  final Map<int, String> _justificativas = {};
  final Map<int, TextEditingController> _justCtrls = {};

  bool _temResposta(int id) {
    final v = _respostas[id];
    if (v == null) return false;
    if (v is String) return v.trim().isNotEmpty;
    if (v is Iterable) return v.isNotEmpty;
    if (v is Map) return v.isNotEmpty;
    return true;
  }

  // Seções ("blocos"): índice da seção atual entre as seções distintas.
  int _secaoIdx = 0;
  final _scroll = ScrollController();

  int _secaoDe(Map<String, dynamic> p) => (p['secao'] as num?)?.toInt() ?? 1;

  List<int> get _secoes =>
      ({for (final p in _perguntas) _secaoDe(p)}.toList()..sort());

  List<Map<String, dynamic>> get _perguntasVisiveis {
    final s = _secoes;
    if (s.length <= 1) return _perguntas;
    final atual = s[_secaoIdx.clamp(0, s.length - 1)];
    return _perguntas.where((p) => _secaoDe(p) == atual).toList();
  }

  bool get _ultimaSecao => _secaoIdx >= _secoes.length - 1;

  void _irParaSecao(int idx) {
    setState(() => _secaoIdx = idx);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  // ── Gate de opt-in ────────────────────────────────────────────────
  bool? _optInRespondeu;
  bool _enviandoRecusa = false;
  final _motivoRecusaCtrl = TextEditingController();

  final Map<int, TextEditingController> _textoControllers = {};
  bool _enviouComSucesso = false;
  bool _rascunhoRestaurado = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _carregarPerguntas();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _debounce?.cancel();
    _guardarRascunho();
    for (final c in _motivoControllers.values) {
      c.dispose();
    }
    for (final c in _textoControllers.values) {
      c.dispose();
    }
    for (final c in _motivoLinhaControllers.values) {
      c.dispose();
    }
    for (final c in _justCtrls.values) {
      c.dispose();
    }
    _scroll.dispose();
    _motivoRecusaCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _guardarRascunho();
  }

  // ── Rascunho local: guarda o que já foi respondido até enviar ────────
  static const _tipoRascunho = 'pesquisa';
  Timer? _debounce;
  String get _chaveRascunho => '${widget.pesquisaId}';

  dynamic _codificar(dynamic v) {
    if (v is Set) return {'t': 'set', 'v': v.toList()};
    if (v is Map) return {'t': 'map', 'v': v};
    return v;
  }

  dynamic _decodificar(dynamic v) {
    if (v is Map && v['t'] == 'set') {
      return <String>{for (final e in (v['v'] as List)) '$e'};
    }
    if (v is Map && v['t'] == 'map') {
      return <String, String>{
        for (final e in (v['v'] as Map).entries) '${e.key}': '${e.value}'
      };
    }
    return v;
  }

  Map<String, dynamic> _dadosRascunho() => {
        'r': {
          for (final e in _respostas.entries) '${e.key}': _codificar(e.value)
        },
        'm': {for (final e in _motivosNao.entries) '${e.key}': e.value},
        'ml': {
          for (final e in _motivosLinhas.entries) '${e.key}': e.value
        },
        'j': {for (final e in _justificativas.entries) '${e.key}': e.value},
      };

  /// Salva no servidor (vale em outro aparelho e no web).
  Future<void> _guardarRascunho() async {
    if (_enviouComSucesso || _perguntas.isEmpty) return;
    if (_respostas.isEmpty && _motivosNao.isEmpty) return;
    await _api.salvarRascunho(_tipoRascunho, _chaveRascunho, _dadosRascunho());
  }

  /// Salva logo depois da última alteração (debounce).
  void _agendarRascunho() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 1500), _guardarRascunho);
  }

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    if (!_loading) _agendarRascunho();
  }

  Future<void> _restaurarRascunho() async {
    final m = await _api.buscarRascunho(_tipoRascunho, _chaveRascunho);
    if (m == null) return;
    final ids = {for (final p in _perguntas) p['id'] as int};
    (m['r'] as Map?)?.forEach((k, v) {
      final id = int.tryParse('$k');
      if (id != null && ids.contains(id)) {
        _respostas[id] = _decodificar(v);
      }
    });
    (m['m'] as Map?)?.forEach((k, v) {
      final id = int.tryParse('$k');
      if (id != null && ids.contains(id)) _motivosNao[id] = '$v';
    });
    (m['ml'] as Map?)?.forEach((k, v) {
      final id = int.tryParse('$k');
      if (id != null && ids.contains(id) && v is Map) {
        _motivosLinhas[id] = {for (final e in v.entries) '${e.key}': '${e.value}'};
      }
    });
    (m['j'] as Map?)?.forEach((k, v) {
      final id = int.tryParse('$k');
      if (id != null && ids.contains(id)) _justificativas[id] = '$v';
    });
    if (_respostas.isNotEmpty) {
      _rascunhoRestaurado = true;
      // Já tinha aceitado responder antes: não pergunta de novo.
      _optInRespondeu = true;
    }
  }

  Future<void> _limparRascunho() async {
    _debounce?.cancel();
    await _api.apagarRascunho(_tipoRascunho, _chaveRascunho);
  }

  Future<void> _carregarPerguntas() async {
    final lista = await _api.buscarPerguntasPesquisa(widget.pesquisaId);
    _perguntas = lista;
    await _restaurarRascunho();
    if (mounted) {
      setState(() {
        _loading = false;
      });
    }
  }

  Future<void> _recusar() async {
    final colaboradorId = _api.colaboradorAtual?.id;
    if (colaboradorId == null) return;
    if (_motivoRecusaCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Conte rapidamente o motivo antes de encerrar.'),
      ));
      return;
    }
    setState(() => _enviandoRecusa = true);
    final ok = await _api.recusarPesquisaColab(
      pesquisaId: widget.pesquisaId,
      envioFixoId: widget.envioId,
      anonima: widget.anonima,
      colaboradorId: colaboradorId,
      motivo: _motivoRecusaCtrl.text,
    );
    if (!mounted) return;
    setState(() => _enviandoRecusa = false);
    if (ok) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Tudo bem, obrigado pelo retorno!',
            style: AppTextStyles.corpoNormal.copyWith(color: Colors.white),
          ),
          backgroundColor: AppColors.magenta,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Não foi possível registrar. Tente novamente.',
            style: AppTextStyles.corpoNormal.copyWith(color: Colors.white),
          ),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  bool _validarObrigatorias([List<Map<String, dynamic>>? lista]) {
    for (final p in lista ?? _perguntas) {
      final obrigatoria = p['obrigatoria'] as bool? ?? true;
      final id = p['id'] as int;
      final tipo = p['tipo'] as String? ?? 'texto_livre';
      final valor = _respostas[id];

      if (tipo == 'sim_nao' &&
          p['pedir_motivo_se_nao'] == true &&
          valor == false &&
          (_motivosNao[id] ?? '').trim().isEmpty) {
        return false;
      }

      // Matriz com motivo obrigatório: toda linha respondida precisa do porquê.
      if (tipo == 'escala_matriz' &&
          p['pedir_motivo_linhas'] == true &&
          p['motivo_linhas_obrigatorio'] == true) {
        final mapa = (valor as Map?) ?? {};
        for (final linha in mapa.keys) {
          if ((_motivosLinhas[id]?['$linha'] ?? '').trim().isEmpty) {
            return false;
          }
        }
      }

      // Justificativa obrigatória: toda pergunta respondida precisa do texto.
      if (p['pedir_justificativa'] == true &&
          p['justificativa_obrigatoria'] == true &&
          _temResposta(id) &&
          (_justificativas[id] ?? '').trim().isEmpty) {
        return false;
      }

      if (!obrigatoria) continue;

      if (tipo == 'escala_matriz') {
        final linhas = (p['escala_linhas'] as List?)?.cast<String>() ?? [];
        final mapa = (valor as Map?) ?? {};
        if (mapa.length < linhas.length) return false;
        continue;
      }

      if (valor == null ||
          (valor is String && valor.trim().isEmpty) ||
          (valor is Iterable && valor.isEmpty)) {
        return false;
      }
    }
    return true;
  }

  /// Avança para a próxima seção, conferindo as obrigatórias da atual.
  void _proxima() {
    if (!_validarObrigatorias(_perguntasVisiveis)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Responda todas as perguntas obrigatórias desta parte.',
            style: AppTextStyles.corpoNormal.copyWith(color: Colors.white),
          ),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    _irParaSecao(_secaoIdx + 1);
  }

  Future<void> _enviar() async {
    // Valida obrigatórias
    if (!_validarObrigatorias()) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Responda todas as perguntas obrigatórias.',
              style: AppTextStyles.corpoNormal.copyWith(color: Colors.white),
            ),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }

    setState(() => _enviando = true);

    final ok = await _api.responderPesquisa(
      pesquisaId: widget.pesquisaId,
      envioFixoId: widget.envioId,
      anonima: widget.anonima,
      respostas: _respostas,
      motivosNao: _motivosNao,
      motivosLinhas: _motivosLinhas,
      justificativas: _justificativas,
    );

    if (!mounted) return;
    setState(() => _enviando = false);

    if (ok) {
      _enviouComSucesso = true;
      await _limparRascunho();
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Respostas enviadas com sucesso!',
            style: AppTextStyles.corpoNormal.copyWith(color: Colors.white),
          ),
          backgroundColor: AppColors.magenta,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Erro ao enviar. Tente novamente.',
            style: AppTextStyles.corpoNormal.copyWith(color: Colors.white),
          ),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          Container(
            height: 200,
            decoration: const BoxDecoration(
              gradient: AppColors.gradientePrincipal,
            ),
          ),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 20,
                  ),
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
                            Text(
                              widget.titulo,
                              style: AppTextStyles.tituloGrande
                                  .copyWith(color: Colors.white),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (widget.anonima)
                              Text(
                                'Pesquisa anônima',
                                style: AppTextStyles.corpoBranco
                                    .copyWith(color: AppColors.brancoOp80),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Corpo
                Expanded(
                  child: Container(
                    width: double.infinity,
                    clipBehavior: Clip.antiAlias,
                    decoration: const BoxDecoration(
                      color: Color(0xFFF8F9FC),
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(28),
                      ),
                    ),
                    child: _loading
                        ? const Center(
                            child: CircularProgressIndicator(
                              color: AppColors.magenta,
                            ),
                          )
                        : (widget.pedirOptIn && _optInRespondeu != true)
                        ? _buildOptInGate()
                        : Column(
                            children: [
                              if (_rascunhoRestaurado)
                                Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(16, 12, 16, 0),
                                  child: Text(
                                    'Retomamos de onde você parou. Suas respostas ficam salvas (também no web e em outro aparelho) até você enviar.',
                                    style: AppTextStyles.corpoMinimo.copyWith(
                                        color: AppColors.cinzaTexto),
                                  ),
                                ),
                              Expanded(
                                child: Builder(builder: (context) {
                                  final visiveis = _perguntasVisiveis;
                                  final primeira = _secaoIdx == 0;
                                  final comBanner = _temBanner && primeira;
                                  final comDescricao = _temDescricao && primeira;
                                  return ListView.separated(
                                    controller: _scroll,
                                    padding: const EdgeInsets.fromLTRB(
                                        16, 24, 16, 16),
                                    itemCount: visiveis.length +
                                        (comBanner ? 1 : 0) +
                                        (comDescricao ? 1 : 0),
                                    separatorBuilder: (_, __) =>
                                        const SizedBox(height: 16),
                                    itemBuilder: (context, i) {
                                      if (comBanner) {
                                        if (i == 0) return _bannerPesquisa();
                                        i -= 1;
                                      }
                                      if (comDescricao) {
                                        if (i == 0) return _descricaoPesquisa();
                                        i -= 1;
                                      }
                                      final p = visiveis[i];
                                      return _cardPergunta(
                                          p, _perguntas.indexOf(p));
                                    },
                                  );
                                }),
                              ),
                              // Botão enviar
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                    16, 8, 16, 24),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (_secoes.length > 1) ...[
                                      Text(
                                        'Parte ${_secaoIdx + 1} de ${_secoes.length}',
                                        style: AppTextStyles.corpoMinimo
                                            .copyWith(
                                                color: AppColors.cinzaTexto),
                                      ),
                                      if (_secaoIdx > 0)
                                        TextButton(
                                          onPressed: () =>
                                              _irParaSecao(_secaoIdx - 1),
                                          child: Text('Voltar',
                                              style: AppTextStyles.corpoNormal
                                                  .copyWith(
                                                      color:
                                                          AppColors.magenta)),
                                        ),
                                    ],
                                    SizedBox(
                                  width: double.infinity,
                                  height: 54,
                                  child: ElevatedButton(
                                    onPressed: _enviando
                                        ? null
                                        : (_ultimaSecao ? _enviar : _proxima),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.magenta,
                                      shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(20),
                                      ),
                                    ),
                                    child: _enviando
                                        ? const SizedBox(
                                            width: 22,
                                            height: 22,
                                            child: CircularProgressIndicator(
                                              color: Colors.white,
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : Text(
                                            _ultimaSecao
                                                ? 'Enviar respostas'
                                                : 'Próximo',
                                            style:
                                                AppTextStyles.botaoPrimario,
                                          ),
                                  ),
                                ),
                                  ],
                                ),
                              ),
                            ],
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

  // ── Gate de opt-in (aceitar/recusar responder) ────────────────────
  Widget _buildOptInGate() {
    if (_optInRespondeu == false) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Tudo bem! Pode nos contar o motivo?',
              textAlign: TextAlign.center,
              style: AppTextStyles.labelSecao,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _motivoRecusaCtrl,
              maxLines: 3,
              style: AppTextStyles.corpoNormal,
              decoration: InputDecoration(
                hintText: 'Por que você não quer responder agora?',
                hintStyle: AppTextStyles.corpoCinza,
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey[300]!),
                ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 54,
              child: ElevatedButton(
                onPressed: _enviandoRecusa ? null : _recusar,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.magenta,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
                child: _enviandoRecusa
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : Text('Enviar e encerrar',
                        style: AppTextStyles.botaoPrimario),
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Quer responder essa pesquisa?',
            textAlign: TextAlign.center,
            style: AppTextStyles.labelSecao,
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => setState(() => _optInRespondeu = true),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    side: const BorderSide(color: Colors.green),
                  ),
                  child: Text(
                    'Sim',
                    style: AppTextStyles.corpoNormal.copyWith(
                      color: Colors.green[700],
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => setState(() => _optInRespondeu = false),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    side: const BorderSide(color: Colors.red),
                  ),
                  child: Text(
                    'Não',
                    style: AppTextStyles.corpoNormal.copyWith(
                      color: Colors.red[700],
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  bool get _temBanner => (widget.imagemUrl ?? '').trim().isNotEmpty;

  bool get _temDescricao => (widget.descricao ?? '').trim().isNotEmpty;

  /// Descrição completa da pesquisa (antes ficava cortada em 3 linhas no
  /// cabeçalho). Rola junto com as perguntas.
  Widget _descricaoPesquisa() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Text(
        widget.descricao!.trim(),
        style: AppTextStyles.corpoNormal.copyWith(color: AppColors.cinzaTexto),
      ),
    );
  }

  /// Imagem de topo da pesquisa (opcional), cadastrada no admin.
  Widget _bannerPesquisa() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Image.network(
        widget.imagemUrl!.trim(),
        width: double.infinity,
        fit: BoxFit.fitWidth,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
        loadingBuilder: (_, child, prog) => prog == null
            ? child
            : const SizedBox(
                height: 120,
                child: Center(
                  child: CircularProgressIndicator(color: AppColors.magenta),
                ),
              ),
      ),
    );
  }

  Widget _cardPergunta(Map<String, dynamic> p, int index) {
    final id = p['id'] as int;
    final texto = p['texto'] as String? ?? '';
    final legenda = (p['legenda'] as String? ?? '').trim();
    final tipo = p['tipo'] as String? ?? 'texto_livre';
    final obrigatoria = p['obrigatoria'] as bool? ?? true;
    final opcoes = (p['opcoes'] as List?)?.cast<String>() ?? [];
    final escalaMin = p['escala_min'] as int? ?? 1;
    final escalaMax = p['escala_max'] as int? ?? 5;
    final escalaLinhas = (p['escala_linhas'] as List?)?.cast<String>() ?? [];
    final escalaColunas = (p['escala_colunas'] as List?)?.cast<String>() ?? [];

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Número + enunciado
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: AppColors.magenta.withOpacity(0.12),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    '${index + 1}',
                    style: AppTextStyles.corpoMenor.copyWith(
                      color: AppColors.magenta,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  texto + (obrigatoria ? ' *' : ''),
                  style: AppTextStyles.corpoNormal.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          if (legenda.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 38, top: 6),
              child: Text(
                legenda,
                style: AppTextStyles.corpoMenor
                    .copyWith(color: AppColors.cinzaTexto),
              ),
            ),
          const SizedBox(height: 14),

          // Resposta conforme o tipo
          if (tipo == 'texto' || tipo == 'texto_livre') _respostaTexto(id),
          if (tipo == 'texto_curto') _respostaTextoCurto(id),
          if (tipo == 'lista_suspensa') _respostaLista(id, opcoes),
          if (tipo == 'data') _respostaData(id),
          if (tipo == 'hora') _respostaHora(id),
          if (tipo == 'multipla_escolha') _respostaMultipla(id, opcoes),
          if (tipo == 'checkbox') _respostaCheckbox(id, opcoes),
          if (tipo == 'escala')
            _respostaEscala(id, escalaMin, escalaMax,
                p['escala_label_min'] as String? ?? '',
                p['escala_label_max'] as String? ?? ''),
          if (tipo == 'escala_matriz')
            _respostaEscalaMatriz(
              id,
              escalaMin,
              escalaMax,
              escalaLinhas,
              escalaColunas,
              p['pedir_motivo_linhas'] == true,
              p['motivo_linhas_obrigatorio'] == true,
            ),
          if (tipo == 'sim_nao')
            _respostaSimNao(id, p['pedir_motivo_se_nao'] == true),
          if (p['pedir_justificativa'] == true && _temResposta(id))
            _campoJustificativa(p),
        ],
      ),
    );
  }


  /// Campo de justificativa, para qualquer tipo de pergunta com `pedir_justificativa`.
  Widget _campoJustificativa(Map<String, dynamic> p) {
    final id = p['id'] as int;
    final obrig = p['justificativa_obrigatoria'] == true;
    _justCtrls[id] ??= TextEditingController(text: _justificativas[id]);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: TextField(
        controller: _justCtrls[id],
        maxLines: 3,
        maxLength: 500,
        onChanged: (v) {
          _justificativas[id] = v;
          _agendarRascunho();
        },
        decoration: InputDecoration(
          hintText: obrig ? 'Justifique sua resposta *' : 'Justifique sua resposta (opcional)',
          filled: true,
          fillColor: Colors.grey.shade100,
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
        ),
      ),
    );
  }

  // ── Texto livre ────────────────────────────────────────────────────
  Widget _respostaTexto(int id) {
    final ctrl = _textoControllers.putIfAbsent(
        id, () => TextEditingController(text: _respostas[id] as String? ?? ''));
    return TextField(
      controller: ctrl,
      maxLines: 3,
      maxLength: 500,
      style: AppTextStyles.corpoNormal,
      onChanged: (v) {
        _respostas[id] = v;
        _agendarRascunho();
      },
      decoration: InputDecoration(
        hintText: 'Digite sua resposta...',
        hintStyle: AppTextStyles.corpoCinza,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.magenta),
        ),
        contentPadding: const EdgeInsets.all(12),
      ),
    );
  }

  // ── Texto curto (uma linha) ────────────────────────────────────────
  InputDecoration _decoCampo(String hint, {IconData? icone}) => InputDecoration(
        hintText: hint,
        hintStyle: AppTextStyles.corpoCinza,
        suffixIcon:
            icone == null ? null : Icon(icone, color: AppColors.magenta),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.magenta),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      );

  Widget _respostaTextoCurto(int id) {
    final ctrl = _textoControllers.putIfAbsent(
        id, () => TextEditingController(text: _respostas[id] as String? ?? ''));
    return TextField(
      controller: ctrl,
      maxLines: 1,
      maxLength: 150,
      style: AppTextStyles.corpoNormal,
      onChanged: (v) {
        _respostas[id] = v;
        _agendarRascunho();
      },
      decoration:
          _decoCampo('Digite sua resposta...').copyWith(counterText: ''),
    );
  }

  // ── Lista suspensa ─────────────────────────────────────────────────
  Widget _respostaLista(int id, List<String> opcoes) {
    final atual = opcoes.contains(_respostas[id]) ? _respostas[id] as String : null;
    return DropdownButtonFormField<String>(
      value: atual,
      isExpanded: true,
      borderRadius: BorderRadius.circular(12),
      style: AppTextStyles.corpoNormal,
      decoration: _decoCampo('Selecione...'),
      items: [
        for (final o in opcoes)
          DropdownMenuItem(
              value: o, child: Text(o, overflow: TextOverflow.ellipsis)),
      ],
      onChanged: (v) {
        if (v != null) setState(() => _respostas[id] = v);
      },
    );
  }

  // ── Data ───────────────────────────────────────────────────────────
  Widget _respostaData(int id) {
    final ctrl = _textoControllers.putIfAbsent(
        id, () => TextEditingController(text: _respostas[id] as String? ?? ''));
    return TextField(
      controller: ctrl,
      readOnly: true,
      style: AppTextStyles.corpoNormal,
      decoration: _decoCampo('dd/mm/aaaa', icone: Icons.event_rounded),
      onTap: () async {
        final hoje = DateTime.now();
        var inicial = hoje;
        final m = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$').firstMatch(ctrl.text);
        if (m != null) {
          inicial = DateTime(int.parse(m.group(3)!), int.parse(m.group(2)!),
              int.parse(m.group(1)!));
        }
        final d = await showDatePicker(
          context: context,
          initialDate: inicial,
          firstDate: DateTime(1940),
          lastDate: DateTime(hoje.year + 10),
        );
        if (d == null) return;
        final txt =
            '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
        ctrl.text = txt;
        setState(() => _respostas[id] = txt);
      },
    );
  }

  // ── Hora ───────────────────────────────────────────────────────────
  Widget _respostaHora(int id) {
    final ctrl = _textoControllers.putIfAbsent(
        id, () => TextEditingController(text: _respostas[id] as String? ?? ''));
    return TextField(
      controller: ctrl,
      readOnly: true,
      style: AppTextStyles.corpoNormal,
      decoration: _decoCampo('hh:mm', icone: Icons.schedule_rounded),
      onTap: () async {
        var inicial = TimeOfDay.now();
        final m = RegExp(r'^(\d{2}):(\d{2})$').firstMatch(ctrl.text);
        if (m != null) {
          inicial = TimeOfDay(
              hour: int.parse(m.group(1)!), minute: int.parse(m.group(2)!));
        }
        final t = await showTimePicker(
          context: context,
          initialTime: inicial,
          builder: (ctx, child) => MediaQuery(
            data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
            child: child!,
          ),
        );
        if (t == null) return;
        final txt =
            '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
        ctrl.text = txt;
        setState(() => _respostas[id] = txt);
      },
    );
  }

  // ── Múltipla escolha ───────────────────────────────────────────────
  Widget _respostaMultipla(int id, List<String> opcoes) {
    return Column(
      children: opcoes.map((op) {
        final selecionado = _respostas[id] == op;
        return GestureDetector(
          onTap: () => setState(() => _respostas[id] = op),
          child: Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: selecionado
                  ? AppColors.magenta.withOpacity(0.08)
                  : const Color(0xFFF8F9FC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selecionado ? AppColors.magenta : Colors.grey[300]!,
                width: selecionado ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  selecionado
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: selecionado ? AppColors.magenta : AppColors.cinzaTexto,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(op, style: AppTextStyles.corpoNormal),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  // ── Checkbox (múltipla escolha real) ──────────────────────────────
  Widget _respostaCheckbox(int id, List<String> opcoes) {
    final selecionadas = (_respostas[id] as Set<String>?) ?? <String>{};
    _respostas[id] ??= selecionadas;
    return Column(
      children: opcoes.map((op) {
        final selecionado = selecionadas.contains(op);
        return GestureDetector(
          onTap: () => setState(() {
            if (selecionado) {
              selecionadas.remove(op);
            } else {
              selecionadas.add(op);
            }
            _respostas[id] = selecionadas;
          }),
          child: Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: selecionado
                  ? AppColors.magenta.withOpacity(0.08)
                  : const Color(0xFFF8F9FC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selecionado ? AppColors.magenta : Colors.grey[300]!,
                width: selecionado ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                Checkbox(
                  value: selecionado,
                  activeColor: AppColors.magenta,
                  onChanged: (v) => setState(() {
                    if (v == true) {
                      selecionadas.add(op);
                    } else {
                      selecionadas.remove(op);
                    }
                    _respostas[id] = selecionadas;
                  }),
                ),
                const SizedBox(width: 2),
                Expanded(
                  child: Text(op, style: AppTextStyles.corpoNormal),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  // ── Escala matriz (linhas × colunas) ──────────────────────────────
  Widget _respostaEscalaMatriz(
    int id,
    int min,
    int max,
    List<String> linhas,
    List<String> colunas, [
    bool pedirMotivo = false,
    bool motivoObrigatorio = false,
  ]) {
    final niveis = List.generate(max - min + 1, (i) => min + i);
    final valores = (_respostas[id] as Map<String, String>?) ?? <String, String>{};
    _respostas[id] ??= valores;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: linhas.map((linha) {
        return Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFF8F9FC),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                linha,
                style: AppTextStyles.corpoNormal
                    .copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 10),
              Row(
                children: List.generate(niveis.length, (i) {
                  final n = niveis[i];
                  final sel = valores[linha] == '$n';
                  final legenda = i < colunas.length ? colunas[i] : '';
                  return Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => valores[linha] = '$n'),
                      child: Column(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: sel ? AppColors.magenta : Colors.white,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: sel
                                    ? AppColors.magenta
                                    : Colors.grey[300]!,
                              ),
                            ),
                            child: Text(
                              '$n',
                              style: AppTextStyles.corpoMenor.copyWith(
                                fontWeight: FontWeight.w700,
                                color: sel ? Colors.white : AppColors.dark,
                              ),
                            ),
                          ),
                          if (legenda.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              legenda,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.corpoMinimo
                                  .copyWith(color: AppColors.cinzaTexto),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                }),
              ),
              if (pedirMotivo && valores[linha] != null) ...[
                const SizedBox(height: 10),
                Builder(builder: (_) {
                  final chave = '$id|$linha';
                  final ctrl = _motivoLinhaControllers.putIfAbsent(
                      chave,
                      () => TextEditingController(
                          text: _motivosLinhas[id]?[linha] ?? ''));
                  return TextField(
                    controller: ctrl,
                    maxLines: 2,
                    onChanged: (v) {
                      (_motivosLinhas[id] ??= {})[linha] = v;
                      _agendarRascunho();
                    },
                    decoration: InputDecoration(
                      hintText: motivoObrigatorio
                          ? 'Por quê? *'
                          : 'Por quê? (opcional)',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none),
                    ),
                  );
                }),
              ],
            ],
          ),
        );
      }).toList(),
    );
  }

  // ── Escala ─────────────────────────────────────────────────────────
  Widget _respostaEscala(int id, int min, int max,
      [String labelMin = '', String labelMax = '']) {
    final atual = _respostas[id] as int?;
    return Column(
      children: [
        Row(
          children: List.generate(max - min + 1, (i) {
            final valor = min + i;
            final selecionado = atual == valor;
            return Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _respostas[id] = valor),
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  height: 44,
                  decoration: BoxDecoration(
                    color: selecionado
                        ? AppColors.magenta
                        : AppColors.magenta.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Center(
                    child: Text(
                      '$valor',
                      style: AppTextStyles.corpoNormal.copyWith(
                        color:
                            selecionado ? Colors.white : AppColors.cinzaTexto,
                        fontWeight: selecionado
                            ? FontWeight.w700
                            : FontWeight.normal,
                      ),
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(labelMin.isNotEmpty ? labelMin : '$min = Mín.',
                style: AppTextStyles.corpoMinimo),
            Text(labelMax.isNotEmpty ? labelMax : '$max = Máx.',
                style: AppTextStyles.corpoMinimo),
          ],
        ),
      ],
    );
  }

  // ── Sim / Não ──────────────────────────────────────────────────────
  Widget _respostaSimNao(int id, [bool pedirMotivo = false]) {
    final atual = _respostas[id] as bool?;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _botoesSimNao(id, atual),
        if (pedirMotivo && atual == false) ...[
          const SizedBox(height: 10),
          Builder(builder: (_) {
            _motivoControllers[id] ??=
                TextEditingController(text: _motivosNao[id]);
            return TextField(
              controller: _motivoControllers[id],
              maxLines: 2,
              onChanged: (v) {
                _motivosNao[id] = v;
                _agendarRascunho();
              },
              decoration: InputDecoration(
                hintText: 'Por quê? *',
                filled: true,
                fillColor: Colors.grey.shade100,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none),
              ),
            );
          }),
        ],
      ],
    );
  }

  Widget _botoesSimNao(int id, bool? atual) {
    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            onTap: () => setState(() => _respostas[id] = true),
            child: Container(
              height: 48,
              decoration: BoxDecoration(
                color: atual == true
                    ? Colors.green
                    : Colors.green.withOpacity(0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: atual == true
                      ? Colors.green
                      : Colors.green.withOpacity(0.3),
                ),
              ),
              child: Center(
                child: Text(
                  'Sim',
                  style: AppTextStyles.corpoNormal.copyWith(
                    color: atual == true ? Colors.white : Colors.green[700],
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: GestureDetector(
            onTap: () => setState(() => _respostas[id] = false),
            child: Container(
              height: 48,
              decoration: BoxDecoration(
                color: atual == false
                    ? Colors.red
                    : Colors.red.withOpacity(0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: atual == false
                      ? Colors.red
                      : Colors.red.withOpacity(0.3),
                ),
              ),
              child: Center(
                child: Text(
                  'Não',
                  style: AppTextStyles.corpoNormal.copyWith(
                    color: atual == false ? Colors.white : Colors.red[700],
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
