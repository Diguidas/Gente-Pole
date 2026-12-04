import 'package:flutter/material.dart';
import 'gentia_ajuste.dart';
import 'pdi_catalogo_picker.dart';
import '../screens/gestor/pdi_do_feedback_dialog.dart' show indicesPerguntasPdi;
import 'package:google_fonts/google_fonts.dart';
import 'package:gentepole/core/app_theme.dart';
import 'package:gentepole/services/api_service.dart';

/// Botão "Resumo com Gent✦IA" do feedback: lê a AVD (comentários do gestor) e os
/// elogios do colaborador, mostra pontos curtos e deixa o gestor ESCOLHER o que
/// entra no feedback. O colaborador não vê nada disso, só o feedback enviado.
class GentIaResumoFeedback extends StatefulWidget {
  /// Id do colaborador que vai receber o feedback (null = ainda não escolhido).
  final int? colaboradorId;

  /// 'avd' | 'avpe' (null = a mais recente).
  final String? foco;

  /// Recebe o texto montado com os pontos escolhidos (para o gestor revisar).
  final void Function(String texto) onInserir;

  const GentIaResumoFeedback({
    super.key,
    required this.colaboradorId,
    required this.onInserir,
    this.foco,
  });

  @override
  State<GentIaResumoFeedback> createState() => _GentIaResumoFeedbackState();
}

class _GentIaResumoFeedbackState extends State<GentIaResumoFeedback> {
  bool _carregando = false;

  void _aviso(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg, style: GoogleFonts.poppins(color: Colors.white)),
        backgroundColor: AppColors.erro,
        behavior: SnackBarBehavior.floating,
        persist: false,
        duration: const Duration(seconds: 5),
        showCloseIcon: true,
        closeIconColor: Colors.white,
        width: 460,
      ));
  }

  Future<void> _gerar() async {
    final id = widget.colaboradorId;
    if (id == null) {
      _aviso('Escolha o colaborador antes de usar a Gent✦IA.');
      return;
    }
    setState(() => _carregando = true);
    final r = await ApiService().gentiaFeedbackResumo(id, foco: widget.foco);
    if (!mounted) return;
    setState(() => _carregando = false);
    if (r['ok'] != true) {
      _aviso((r['mensagem'] as String?) ??
          (r['error'] as String?) ??
          'A Gent✦IA não conseguiu responder agora. Tente de novo.');
      return;
    }
    final texto = await showDialog<String>(
      context: context,
      builder: (_) => _DialogoResumo(dados: r),
    );
    if (texto != null && texto.trim().isNotEmpty) widget.onInserir(texto);
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: OutlinedButton.icon(
        onPressed: _carregando ? null : _gerar,
        icon: _carregando
            ? const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: AppColors.magenta))
            : const Icon(Icons.auto_awesome_rounded,
                size: 16, color: AppColors.magenta),
        label: Text(
            _carregando ? 'Lendo a AVD e os elogios...' : 'Resumo com Gent✦IA',
            style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.magenta)),
        style: OutlinedButton.styleFrom(
          side: BorderSide(color: AppColors.magenta.withOpacity(.5)),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        ),
      ),
    );
  }
}

class _DialogoResumo extends StatefulWidget {
  final Map<String, dynamic> dados;
  const _DialogoResumo({required this.dados});

  @override
  State<_DialogoResumo> createState() => _DialogoResumoState();
}

class _DialogoResumoState extends State<_DialogoResumo> {
  late final List<(String titulo, List<String> itens)> _secoes;
  late final Map<String, Set<int>> _marcados;

  List<String> _lista(String k) =>
      ((widget.dados[k] as List?) ?? []).map((e) => '$e').toList();

  @override
  void initState() {
    super.initState();
    _secoes = [
      ('Pontos fortes', _lista('pontosFortes')),
      ('Pontos de desenvolvimento', _lista('pontosDesenvolvimento')),
      ('Reconhecimentos recebidos', _lista('reconhecimentos')),
    ];
    _marcados = {for (final s in _secoes) s.$1: <int>{}};
  }

  int get _total => _marcados.values.fold(0, (a, s) => a + s.length);

  void _todos() => setState(() {
        for (final s in _secoes) {
          _marcados[s.$1] = {for (var i = 0; i < s.$2.length; i++) i};
        }
      });

  String _montar() {
    final blocos = <String>[];
    for (final s in _secoes) {
      final sel = (_marcados[s.$1] ?? {}).toList()..sort();
      if (sel.isEmpty) continue;
      blocos.add('${s.$1}:\n' + sel.map((i) => '• ${s.$2[i]}').join('\n'));
    }
    return blocos.join('\n\n');
  }

  @override
  Widget build(BuildContext context) {
    final elogios = (widget.dados['totalElogios'] as num?)?.toInt() ?? 0;
    final avd = widget.dados['avd'] as String?;
    final plural = elogios == 1 ? '' : 's';
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text('Resumo da Gent✦IA',
          style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w700)),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                  'Marque o que quer levar para o feedback. Só você vê este resumo; o colaborador verá apenas o feedback que você enviar.',
                  style: GoogleFonts.poppins(
                      fontSize: 12, color: AppColors.cinzaTexto)),
              const SizedBox(height: 6),
              Text(
                  [
                    if (avd != null && avd.isNotEmpty) 'AVD: $avd',
                    elogios == 0
                        ? 'Nenhum elogio registrado'
                        : '$elogios elogio$plural recebido$plural',
                  ].join(' · '),
                  style: GoogleFonts.poppins(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.magenta)),
              const SizedBox(height: 10),
              for (final s in _secoes)
                if (s.$2.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 2),
                    child: Text(s.$1,
                        style: GoogleFonts.poppins(
                            fontSize: 13, fontWeight: FontWeight.w700)),
                  ),
                  for (var i = 0; i < s.$2.length; i++)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      activeColor: AppColors.magenta,
                      value: _marcados[s.$1]!.contains(i),
                      onChanged: (v) => setState(() {
                        v == true
                            ? _marcados[s.$1]!.add(i)
                            : _marcados[s.$1]!.remove(i);
                      }),
                      title: Text(s.$2[i],
                          style: GoogleFonts.poppins(fontSize: 12.5)),
                    ),
                ],
              if (_secoes.every((s) => s.$2.isEmpty))
                Text('A Gent✦IA não encontrou pontos para resumir.',
                    style: GoogleFonts.poppins(fontSize: 12.5)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: _todos,
            child: Text('Marcar tudo', style: GoogleFonts.poppins(fontSize: 12))),
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Cancelar', style: GoogleFonts.poppins(fontSize: 12))),
        ElevatedButton(
          onPressed: _total == 0 ? null : () => Navigator.pop(context, _montar()),
          style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.magenta, foregroundColor: Colors.white),
          child: Text('Inserir no feedback',
              style: GoogleFonts.poppins(fontSize: 12)),
        ),
      ],
    );
  }
}

/// Botão "Preencher com Gent✦IA": responde as perguntas do modelo de feedback escolhido
/// (ex.: Pós-AVD) com base na AVD/AVPE (colaborador + gestor), elogios e catálogo de PDI.
/// Só preenche campos vazios; o que o gestor já escreveu é mantido. Tudo é rascunho.
class GentIaPreencherModelo extends StatefulWidget {
  final int? colaboradorId;
  final int? modeloId;
  final String? foco;

  /// Campos de resposta, na ordem das perguntas do modelo.
  final List<TextEditingController> controllers;

  /// Títulos das perguntas, na mesma ordem (usados para escolher o que ajustar).
  final List<String> titulos;

  /// true quando o modelo escolhido é o Pós-AVD (já traz PDI da AVD).
  final bool posAvd;

  /// Cargo do colaborador, usado quando o gestor pede PDI sobre um tema.
  final String? cargo;

  /// Chamado depois que algum campo mudou (para a tela se atualizar).
  final VoidCallback onMudou;

  const GentIaPreencherModelo({
    super.key,
    required this.colaboradorId,
    required this.modeloId,
    required this.controllers,
    required this.onMudou,
    this.titulos = const [],
    this.foco,
    this.posAvd = false,
    this.cargo,
  });

  @override
  State<GentIaPreencherModelo> createState() => GentIaPreencherModeloState();
}

class GentIaPreencherModeloState extends State<GentIaPreencherModelo> {
  bool _carregando = false;

  // Depois do primeiro preenchimento, o botão só AJUSTA uma pergunta por vez
  // (pergunta o que mudar) em vez de preencher tudo de novo.
  bool _preencheu = false;
  // "Criar PDI" por tema (feedback que não é Pós-AVD): uma chamada de IA.
  bool _pdiIaUsada = false;

  // LIMITES (cada clique é uma chamada paga): preenchimento geral UMA vez e até [maxAjustes]
  // ajustes por pergunta.
  static const maxAjustes = 2;
  final Map<int, int> _usos = {};
  int ajustesRestantes(int i) => maxAjustes - (_usos[i] ?? 0);
  List<int> get _ajustaveis => [
        for (var i = 0; i < widget.controllers.length; i++)
          if (widget.controllers[i].text.trim().isNotEmpty && ajustesRestantes(i) > 0) i
      ];
  bool get _esgotou => _preencheu && _ajustaveis.isEmpty;

  void _aviso(String msg, {bool erro = false, SnackBarAction? acao}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg, style: GoogleFonts.poppins(color: Colors.white)),
        backgroundColor: erro ? AppColors.erro : AppColors.magenta,
        behavior: SnackBarBehavior.floating,
        persist: false,
        duration: Duration(seconds: acao == null ? 5 : 7),
        showCloseIcon: true,
        closeIconColor: Colors.white,
        width: 460,
        action: acao,
      ));
  }

  bool get ocupada => _carregando;

  String _titulo(int i) =>
      (i < widget.titulos.length && widget.titulos[i].trim().isNotEmpty)
          ? widget.titulos[i].trim()
          : 'Pergunta ${i + 1}';

  Future<void> _principal() async {
    if (_preencheu) {
      await _ajustar();
    } else {
      await _preencher();
    }
  }

  Future<void> _preencher() async {
    if (_preencheu || _carregando) return;
    final id = widget.colaboradorId;
    final modeloId = widget.modeloId;
    if (id == null) {
      _aviso('Escolha o colaborador antes de usar a Gent✦IA.', erro: true);
      return;
    }
    if (modeloId == null) return;
    setState(() => _carregando = true);
    final r = await ApiService().gentiaFeedbackPreencher(
        colaboradorId: id, modeloId: modeloId, foco: widget.foco);
    if (!mounted) return;
    setState(() => _carregando = false);
    if (r['ok'] != true) {
      _aviso(
          (r['mensagem'] as String?) ??
              (r['error'] as String?) ??
              'A Gent✦IA não conseguiu responder agora. Tente de novo.',
          erro: true);
      return;
    }
    final respostas =
        ((r['respostas'] as List?) ?? []).map((e) => '$e').toList();
    final antes = [for (final c in widget.controllers) c.text];
    var preenchidas = 0;
    for (var i = 0; i < widget.controllers.length && i < respostas.length; i++) {
      final c = widget.controllers[i];
      if (c.text.trim().isEmpty && respostas[i].trim().isNotEmpty) {
        c.text = respostas[i].trim();
        preenchidas++;
      }
    }
    widget.onMudou();
    if (preenchidas == 0) {
      _aviso(
          'A Gent✦IA não encontrou base para preencher estas perguntas (ou elas já estavam escritas).',
          erro: true);
      return;
    }
    setState(() => _preencheu = true);
    _aviso(
      'A Gent✦IA preencheu $preenchidas de ${widget.controllers.length} perguntas. Revise antes de enviar.',
      acao: SnackBarAction(
        label: 'Desfazer',
        textColor: Colors.white,
        onPressed: () async {
          // O preenchimento geral só roda uma vez: desfazer gasta essa vez. Avisa e oferece só corrigir.
          final escolha = await showDialog<String>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text('Desfazer o preenchimento?',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 16)),
              content: Text(
                  'O preenchimento da Gent✦IA só pode ser feito uma vez. Se você desfizer, perde essa vez e as respostas voltam como estavam. '
                  'Quer só corrigir alguma resposta em vez de desfazer tudo?',
                  style: GoogleFonts.poppins(fontSize: 13)),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx, 'desfazer'), child: const Text('Desfazer mesmo')),
                ElevatedButton(onPressed: () => Navigator.pop(ctx, 'corrigir'), child: const Text('Só corrigir')),
              ],
            ),
          );
          if (escolha == 'desfazer') {
            for (var i = 0; i < widget.controllers.length; i++) {
              widget.controllers[i].text = antes[i];
            }
            widget.onMudou();
          } else if (escolha == 'corrigir' && mounted) {
            await _ajustar();
          }
        },
      ),
    );
  }

  /// Perguntas do modelo que tratam de PDI / ações de desenvolvimento.
  List<int> get _perguntasPdi =>
      indicesPerguntasPdi([for (var i = 0; i < widget.controllers.length; i++) _titulo(i)]);

  /// Botão "Criar PDI".
  /// • Pós-AVD (já veio PDI da AVD): abre a Biblioteca com os sugeridos no topo e as demais
  ///   opções a um clique, com busca por palavra. Sem IA.
  /// • Outro feedback: pergunta o que o gestor quer trabalhar (a IA usa isso + o cargo) uma vez;
  ///   depois disso o botão abre a Biblioteca.
  Future<void> _criarPdi() async {
    final alvos = _perguntasPdi;
    if (alvos.isEmpty) {
      _aviso('Este modelo não tem pergunta de PDI / ações de desenvolvimento.', erro: true);
      return;
    }
    final alvo = alvos.first;
    final controller = widget.controllers[alvo];

    if (!widget.posAvd && !_pdiIaUsada && controller.text.trim().isEmpty) {
      final tema = await _perguntarTema();
      if (tema == null || !mounted) return;
      await _gerarPdiPorTema(tema, alvo);
      return;
    }
    await _abrirBiblioteca(alvo);
  }

  Future<void> _abrirBiblioteca(int alvo) async {
    final controller = widget.controllers[alvo];
    final escolhidos = await escolherDoCatalogoPdi(context,
        textoSugerido: controller.text, titulo: 'PDI: Biblioteca de cursos e ações');
    if (escolhidos == null || escolhidos.isEmpty || !mounted) return;
    final atual = controller.text.trim();
    final novas = [
      for (final i in escolhidos)
        if (!atual.contains('${i['titulo']}')) linhaPdiCatalogo(i)
    ];
    if (novas.isEmpty) {
      _aviso('Esses itens já estão no PDI.');
      return;
    }
    controller.text = atual.isEmpty ? novas.join('\n') : '$atual\n${novas.join('\n')}';
    widget.onMudou();
  }

  Future<String?> _perguntarTema() async {
    final ctrl = TextEditingController();
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('O que você quer trabalhar?',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 15)),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
                'Diga o tema ou a dificuldade. A Gent✦IA sugere cursos e ações da Biblioteca de PDI '
                'a partir disso e da função do colaborador${(widget.cargo ?? '').trim().isEmpty ? '' : ' (${widget.cargo})'}.',
                style: GoogleFonts.poppins(fontSize: 12, color: AppColors.cinzaTexto)),
            const SizedBox(height: 10),
            TextField(
              controller: ctrl,
              autofocus: true,
              maxLines: 3,
              maxLength: 300,
              style: GoogleFonts.poppins(fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Ex.: comunicação com a equipe, organização do tempo, Excel avançado',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
            Text('A IA sugere uma vez por feedback. Depois, use a busca na Biblioteca.',
                style: GoogleFonts.poppins(fontSize: 11, color: AppColors.cinzaTexto)),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, ''),
              child: const Text('Só buscar na Biblioteca')),
          ElevatedButton(
            onPressed: () {
              if (ctrl.text.trim().isEmpty) return;
              Navigator.pop(ctx, ctrl.text.trim());
            },
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.magenta, foregroundColor: Colors.white),
            child: const Text('Sugerir com Gent✦IA'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    return r;
  }

  Future<void> _gerarPdiPorTema(String tema, int alvo) async {
    if (tema.isEmpty) {
      await _abrirBiblioteca(alvo);
      return;
    }
    final id = widget.colaboradorId;
    final modeloId = widget.modeloId;
    if (id == null || modeloId == null) {
      _aviso('Escolha o colaborador antes de usar a Gent✦IA.', erro: true);
      return;
    }
    setState(() => _carregando = true);
    final r = await ApiService().gentiaFeedbackPreencher(
        colaboradorId: id,
        modeloId: modeloId,
        foco: widget.foco,
        somentePdi: true,
        trabalhar: tema,
        cargo: widget.cargo);
    if (!mounted) return;
    setState(() => _carregando = false);
    if (r['ok'] != true) {
      _aviso(
          (r['mensagem'] as String?) ??
              (r['error'] as String?) ??
              'A Gent✦IA não conseguiu responder agora. Tente de novo.',
          erro: true);
      return;
    }
    final respostas = ((r['respostas'] as List?) ?? []).map((e) => '$e').toList();
    final texto = alvo < respostas.length ? respostas[alvo].trim() : '';
    if (texto.isEmpty) {
      _aviso('A Gent✦IA não encontrou itens do catálogo para esse tema. Use a busca na Biblioteca.', erro: true);
      await _abrirBiblioteca(alvo);
      return;
    }
    final c = widget.controllers[alvo];
    final antes = c.text;
    c.text = texto;
    setState(() => _pdiIaUsada = true);
    widget.onMudou();
    _aviso(
      'PDI sugerido. Para ver outras opções, clique em "Criar PDI" e busque na Biblioteca.',
      acao: SnackBarAction(
        label: 'Desfazer',
        textColor: Colors.white,
        onPressed: () {
          c.text = antes;
          widget.onMudou();
        },
      ),
    );
  }

  /// Ajusta uma pergunta específica (botão ao lado de cada resposta). Até [maxAjustes] por pergunta.
  Future<void> ajustarPergunta(int i) async {
    if (_carregando || i < 0 || i >= widget.controllers.length) return;
    if (widget.controllers[i].text.trim().isEmpty) {
      _aviso('Escreva ou preencha a resposta antes de pedir um ajuste.', erro: true);
      return;
    }
    if (ajustesRestantes(i) <= 0) {
      _aviso('Os $maxAjustes ajustes da Gent✦IA desta pergunta já foram usados.', erro: true);
      return;
    }
    await _ajustar(alvoFixo: i);
  }

  /// Escolhe a pergunta (se houver mais de uma preenchida) e pede o ajuste.
  Future<void> _ajustar({int? alvoFixo}) async {
    final id = widget.colaboradorId;
    if (id == null) {
      _aviso('Escolha o colaborador antes de usar a Gent✦IA.', erro: true);
      return;
    }
    final preenchidas = alvoFixo != null ? [alvoFixo] : _ajustaveis;
    if (preenchidas.isEmpty) {
      _aviso('Cada pergunta aceita só $maxAjustes ajustes da Gent✦IA, e todos já foram usados.', erro: true);
      return;
    }
    var alvo = preenchidas.first;
    if (preenchidas.length > 1) {
      final escolhida = await showDialog<int>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: Text('Qual pergunta você quer ajustar?',
              style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 15)),
          children: [
            for (final i in preenchidas)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, i),
                child: Text(_titulo(i), style: GoogleFonts.poppins(fontSize: 13)),
              ),
          ],
        ),
      );
      if (escolhida == null || !mounted) return;
      alvo = escolhida;
    }
    final restantes = ajustesRestantes(alvo);
    final pedido = await pedirAjusteGentIa(context,
        titulo: 'O que você quer ajustar nesta resposta? '
            '($restantes ${restantes == 1 ? 'ajuste restante' : 'ajustes restantes'})');
    if (pedido == null || !mounted) return;

    final controller = widget.controllers[alvo];
    final antes = controller.text;
    setState(() => _carregando = true);
    final r = await ApiService().gentiaFeedbackMelhorar(
      colaboradorId: id,
      texto: antes,
      instrucao: pedido,
      contexto: _titulo(alvo),
      foco: widget.foco,
    );
    if (!mounted) return;
    setState(() => _carregando = false);
    final texto = (r['texto'] as String?)?.trim() ?? '';
    if (r['ok'] == true && texto.isNotEmpty) {
      controller.text = texto;
      setState(() => _usos[alvo] = (_usos[alvo] ?? 0) + 1);
      widget.onMudou();
      _aviso(
        'Resposta ajustada pela Gent✦IA. Revise antes de enviar.',
        acao: SnackBarAction(
          label: 'Desfazer',
          textColor: Colors.white,
          onPressed: () {
            controller.text = antes;
            widget.onMudou();
          },
        ),
      );
    } else {
      _aviso(
          (r['mensagem'] as String?) ??
              (r['error'] as String?) ??
              'A Gent✦IA não conseguiu responder agora. Tente de novo.',
          erro: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final temPdi = _perguntasPdi.isNotEmpty;
    final ajustando = _preencheu;
    final desligado = _carregando || _esgotou;
    return Align(
      alignment: Alignment.centerLeft,
      child: Wrap(spacing: 8, runSpacing: 6, children: [
        OutlinedButton.icon(
          onPressed: desligado ? null : _principal,
          icon: _carregando
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: AppColors.magenta))
              : const Icon(Icons.auto_awesome_rounded,
                  size: 16, color: AppColors.magenta),
          label: Text(
              _carregando
                  ? (ajustando ? 'Ajustando...' : 'Lendo a avaliação e preenchendo...')
                  : (_esgotou
                      ? 'Limite da Gent✦IA atingido'
                      : (ajustando ? 'Ajustar com Gent✦IA' : 'Preencher com Gent✦IA')),
              style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.magenta)),
          style: OutlinedButton.styleFrom(
            side: BorderSide(color: AppColors.magenta.withOpacity(.5)),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          ),
        ),
        if (temPdi)
          ElevatedButton.icon(
            onPressed: _carregando ? null : _criarPdi,
            icon: const Icon(Icons.school_rounded, size: 16),
            label: Text('Criar PDI',
                style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w600)),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.magenta,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            ),
          ),
      ]),
    );
  }
}

/// Feedback livre: o gestor digita um pouco e a Gent✦IA completa/melhora, usando a
/// AVD ou a AVPE (visão do colaborador e do gestor) como base. Sempre é rascunho.
class GentIaMelhorarFeedback extends StatefulWidget {
  final int? colaboradorId;
  final String? foco;
  final TextEditingController controller;
  final VoidCallback? onMudou;

  const GentIaMelhorarFeedback({
    super.key,
    required this.colaboradorId,
    required this.controller,
    this.foco,
    this.onMudou,
  });

  @override
  State<GentIaMelhorarFeedback> createState() => _GentIaMelhorarFeedbackState();
}

class _GentIaMelhorarFeedbackState extends State<GentIaMelhorarFeedback> {
  bool _carregando = false;

  // Depois que a Gent✦IA gerou texto neste campo, o botão só AJUSTA (pergunta o que mudar).
  bool _gerou = false;

  // Limite: UMA geração (resumo ou texto) e até DOIS ajustes por feedback.
  static const _maxAjustes = 2;
  int _ajustes = 0;
  bool get _esgotou => _gerou && _ajustes >= _maxAjustes;

  void _aviso(String msg, {bool erro = false, SnackBarAction? acao}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg, style: GoogleFonts.poppins(color: Colors.white)),
        backgroundColor: erro ? AppColors.erro : AppColors.magenta,
        behavior: SnackBarBehavior.floating,
        persist: false,
        duration: Duration(seconds: acao == null ? 5 : 7),
        showCloseIcon: true,
        closeIconColor: Colors.white,
        width: 460,
        action: acao,
      ));
  }

  /// Campo vazio: mostra o resumo da avaliação para escolher pontos. Já gerou: pergunta o que
  /// ajustar. Tem texto seu e ainda não gerou: completa/melhora.
  Future<void> _principal() async {
    if (_esgotou) {
      _aviso('Limite da Gent✦IA atingido neste feedback (1 texto + $_maxAjustes ajustes).', erro: true);
      return;
    }
    if (widget.controller.text.trim().isEmpty) {
      await _resumo();
    } else if (_gerou) {
      await _pedirAjuste();
    } else {
      await _melhorar();
    }
  }

  Future<void> _pedirAjuste() async {
    final pedido = await pedirAjusteGentIa(context);
    if (pedido == null || !mounted) return;
    await _melhorar(instrucao: pedido);
  }

  Future<void> _resumo() async {
    final id = widget.colaboradorId;
    if (id == null) {
      _aviso('Escolha o colaborador antes de usar a Gent✦IA.', erro: true);
      return;
    }
    setState(() => _carregando = true);
    final r = await ApiService().gentiaFeedbackResumo(id, foco: widget.foco);
    if (!mounted) return;
    setState(() => _carregando = false);
    if (r['ok'] != true) {
      _aviso(
          (r['mensagem'] as String?) ??
              (r['error'] as String?) ??
              'A Gent✦IA não conseguiu responder agora. Tente de novo.',
          erro: true);
      return;
    }
    final texto = await showDialog<String>(
      context: context,
      builder: (_) => _DialogoResumo(dados: r),
    );
    if (texto == null || texto.trim().isEmpty) return;
    final atual = widget.controller.text.trimRight();
    widget.controller.text = atual.isEmpty ? texto : '$atual\n\n$texto';
    _gerou = true;
    widget.onMudou?.call();
  }

  Future<void> _melhorar({String intensidade = 'elaborar', String? instrucao}) async {
    final id = widget.colaboradorId;
    if (id == null) {
      _aviso('Escolha o colaborador antes de usar a Gent✦IA.', erro: true);
      return;
    }
    final antes = widget.controller.text;
    if (antes.trim().isEmpty) {
      _aviso(
          'Escreva pelo menos uma ideia sua no feedback. A Gent✦IA completa a partir dela.',
          erro: true);
      return;
    }
    setState(() => _carregando = true);
    final r = await ApiService().gentiaFeedbackMelhorar(
        colaboradorId: id,
        texto: antes,
        intensidade: intensidade,
        instrucao: instrucao,
        foco: widget.foco);
    if (!mounted) return;
    setState(() => _carregando = false);
    final texto = (r['texto'] as String?)?.trim() ?? '';
    if (r['ok'] == true && texto.isNotEmpty) {
      widget.controller.text = texto;
      widget.controller.selection =
          TextSelection.collapsed(offset: widget.controller.text.length);
      if (instrucao != null) {
        _ajustes++;
      } else {
        _gerou = true;
      }
      widget.onMudou?.call();
      _aviso(
        instrucao != null
            ? 'Feedback ajustado pela Gent✦IA. Revise antes de enviar.'
            : (intensidade == 'ajustar'
                ? 'Redação ajustada pela Gent✦IA. Revise antes de enviar.'
                : 'Feedback elaborado pela Gent✦IA. Revise antes de enviar.'),
        acao: SnackBarAction(
          label: 'Desfazer',
          textColor: Colors.white,
          onPressed: () {
            widget.controller.text = antes;
            widget.onMudou?.call();
          },
        ),
      );
    } else {
      _aviso(
          (r['mensagem'] as String?) ??
              (r['error'] as String?) ??
              'A Gent✦IA não conseguiu responder agora. Tente de novo.',
          erro: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: widget.controller,
      builder: (context, valor, _) {
        final vazio = valor.text.trim().isEmpty;
        final ajustando = _gerou && !vazio;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            OutlinedButton.icon(
              onPressed: (_carregando || _esgotou) ? null : _principal,
              icon: _carregando
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: AppColors.magenta))
                  : const Icon(Icons.auto_awesome_rounded,
                      size: 16, color: AppColors.magenta),
              label: Text(
                  _carregando
                      ? 'Gent✦IA trabalhando...'
                      : (_esgotou
                          ? 'Limite da Gent✦IA atingido'
                          : vazio
                          ? 'Sugerir com Gent✦IA'
                          : (ajustando
                              ? 'Ajustar com Gent✦IA'
                              : 'Completar com Gent✦IA')),
                  style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.magenta)),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: AppColors.magenta.withOpacity(.5)),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20)),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              ),
            ),
          ],
        );
      },
    );
  }
}
