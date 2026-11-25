import 'package:flutter/material.dart';
import 'gentia_ajuste.dart';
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
  });

  @override
  State<GentIaPreencherModelo> createState() => _GentIaPreencherModeloState();
}

class _GentIaPreencherModeloState extends State<GentIaPreencherModelo> {
  bool _carregando = false;

  // Depois do primeiro preenchimento, o botão só AJUSTA uma pergunta por vez
  // (pergunta o que mudar) em vez de preencher tudo de novo.
  bool _preencheu = false;

  void _aviso(String msg, {bool erro = false, SnackBarAction? acao}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg, style: GoogleFonts.poppins(color: Colors.white)),
        backgroundColor: erro ? AppColors.erro : AppColors.magenta,
        behavior: SnackBarBehavior.floating,
        action: acao,
      ));
  }

  bool get _temTexto => widget.controllers.any((c) => c.text.trim().isNotEmpty);

  String _titulo(int i) =>
      (i < widget.titulos.length && widget.titulos[i].trim().isNotEmpty)
          ? widget.titulos[i].trim()
          : 'Pergunta ${i + 1}';

  Future<void> _principal() async {
    if (!_temTexto) _preencheu = false;
    if (_preencheu) {
      await _ajustar();
    } else {
      await _preencher();
    }
  }

  Future<void> _preencher() async {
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
    _preencheu = true;
    _aviso(
      'A Gent✦IA preencheu $preenchidas de ${widget.controllers.length} perguntas. Revise antes de enviar.',
      acao: SnackBarAction(
        label: 'Desfazer',
        textColor: Colors.white,
        onPressed: () {
          for (var i = 0; i < widget.controllers.length; i++) {
            widget.controllers[i].text = antes[i];
          }
          _preencheu = false;
          widget.onMudou();
        },
      ),
    );
  }

  /// Escolhe a pergunta (se houver mais de uma preenchida) e pede o ajuste.
  Future<void> _ajustar() async {
    final id = widget.colaboradorId;
    if (id == null) {
      _aviso('Escolha o colaborador antes de usar a Gent✦IA.', erro: true);
      return;
    }
    final preenchidas = [
      for (var i = 0; i < widget.controllers.length; i++)
        if (widget.controllers[i].text.trim().isNotEmpty) i
    ];
    if (preenchidas.isEmpty) return;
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
    final pedido = await pedirAjusteGentIa(context,
        titulo: 'O que você quer ajustar nesta resposta?');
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
    final ajustando = _preencheu && _temTexto;
    return Align(
      alignment: Alignment.centerLeft,
      child: OutlinedButton.icon(
        onPressed: _carregando ? null : _principal,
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
                : (ajustando ? 'Ajustar com Gent✦IA' : 'Preencher com Gent✦IA'),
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

  void _aviso(String msg, {bool erro = false, SnackBarAction? acao}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg, style: GoogleFonts.poppins(color: Colors.white)),
        backgroundColor: erro ? AppColors.erro : AppColors.magenta,
        behavior: SnackBarBehavior.floating,
        action: acao,
      ));
  }

  /// Campo vazio: mostra o resumo da avaliação para escolher pontos. Já gerou: pergunta o que
  /// ajustar. Tem texto seu e ainda não gerou: completa/melhora.
  Future<void> _principal() async {
    if (widget.controller.text.trim().isEmpty) {
      _gerou = false;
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
      _gerou = true;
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
              onPressed: _carregando ? null : _principal,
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
                      : (vazio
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
            PopupMenuButton<String>(
              enabled: !_carregando,
              tooltip: 'Mais opções da Gent✦IA',
              icon: const Icon(Icons.more_vert_rounded,
                  size: 18, color: AppColors.magenta),
              onSelected: (v) {
                if (v == 'resumo') {
                  _resumo();
                } else if (v == 'ajuste') {
                  _pedirAjuste();
                } else if (v == 'ajustar') {
                  _melhorar(intensidade: 'ajustar');
                } else {
                  _melhorar();
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                    value: 'resumo',
                    child: Text('Escolher pontos da avaliação',
                        style: GoogleFonts.poppins(fontSize: 13))),
                PopupMenuItem(
                    enabled: !vazio,
                    value: 'ajuste',
                    child: Text('Pedir um ajuste ao texto',
                        style: GoogleFonts.poppins(fontSize: 13))),
                PopupMenuItem(
                    enabled: !vazio,
                    value: 'ajustar',
                    child: Text('Só ajustar a redação',
                        style: GoogleFonts.poppins(fontSize: 13))),
                PopupMenuItem(
                    enabled: !vazio,
                    value: 'elaborar',
                    child: Text('Elaborar de novo (refaz o texto)',
                        style: GoogleFonts.poppins(fontSize: 13))),
              ],
            ),
          ],
        );
      },
    );
  }
}
