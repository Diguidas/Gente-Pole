import 'package:flutter/material.dart';
import 'gentia_ajuste.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:gentepole/core/app_theme.dart';
import 'package:gentepole/services/api_service.dart';

/// Nome da IA do RH: "Gent✦IA".
const gentIaNome = 'Gent✦IA';

/// Botão "Completar com Gent✦IA" abaixo do comentário de uma pergunta da AVD.
///
/// Regras: precisa da nota primeiro; sem texto nenhum, pede para escrever
/// pelo menos uma ideia; com texto no meio, só complementa; com texto pronto,
/// melhora. O resultado entra no campo como RASCUNHO (dá para desfazer e editar).
class GentIaBotao extends StatefulWidget {
  final String pergunta;
  final String? dimensao;
  final String? cargo;
  final int? nota;
  final String? legendaNota;
  final TextEditingController controller;

  /// Chamado depois que o texto do campo mudou (para atualizar a tela).
  final VoidCallback? onMudou;

  const GentIaBotao({
    super.key,
    required this.pergunta,
    required this.nota,
    required this.controller,
    this.dimensao,
    this.cargo,
    this.legendaNota,
    this.onMudou,
  });

  @override
  State<GentIaBotao> createState() => _GentIaBotaoState();
}

class _GentIaBotaoState extends State<GentIaBotao> {
  bool _carregando = false;

  // Depois que a Gent✦IA gerou texto neste campo, o botão só AJUSTA (pergunta o que mudar)
  // em vez de refazer tudo.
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

  Future<void> _principal() async {
    if (widget.controller.text.trim().isEmpty) _gerou = false;
    if (_gerou) {
      await _pedirAjuste();
    } else {
      await _chamar();
    }
  }

  Future<void> _pedirAjuste() async {
    if (widget.controller.text.trim().isEmpty) {
      _aviso('Escreva pelo menos uma ideia sua no comentário.', erro: true);
      return;
    }
    final pedido = await pedirAjusteGentIa(context);
    if (pedido == null || !mounted) return;
    await _chamar(instrucao: pedido);
  }

  Future<void> _chamar({String intensidade = 'elaborar', String? instrucao}) async {
    if (widget.nota == null) {
      _aviso('Escolha a nota antes de usar a $gentIaNome.', erro: true);
      return;
    }
    final antes = widget.controller.text;
    if (antes.trim().isEmpty) {
      _aviso(
          'Escreva pelo menos uma ideia sua no comentário. A $gentIaNome completa a partir dela.',
          erro: true);
      return;
    }
    setState(() => _carregando = true);
    final r = await ApiService().gentiaAvd(
      pergunta: widget.pergunta,
      dimensao: widget.dimensao,
      cargo: widget.cargo,
      nota: widget.nota!,
      legendaNota: widget.legendaNota,
      texto: antes,
      intensidade: intensidade,
      instrucao: instrucao,
    );
    if (!mounted) return;
    setState(() => _carregando = false);
    if (r['ok'] == true && (r['texto'] as String?)?.isNotEmpty == true) {
      widget.controller.text = r['texto'] as String;
      widget.controller.selection =
          TextSelection.collapsed(offset: widget.controller.text.length);
      _gerou = true;
      widget.onMudou?.call();
      _aviso(
        instrucao != null
            ? 'Texto ajustado pela $gentIaNome. Revise antes de salvar.'
            : (intensidade == 'ajustar'
                ? 'Redação ajustada pela $gentIaNome. Revise antes de salvar.'
                : 'Texto elaborado pela $gentIaNome. Revise antes de salvar.'),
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
              'A $gentIaNome não conseguiu responder agora. Tente de novo.',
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
        return Align(
          alignment: Alignment.centerLeft,
          child: Row(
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
                        ? 'Escrevendo...'
                        : (ajustando
                            ? 'Ajustar com $gentIaNome'
                            : 'Completar com $gentIaNome'),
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
                tooltip: 'Mais opções da $gentIaNome',
                icon: const Icon(Icons.more_vert_rounded,
                    size: 18, color: AppColors.magenta),
                onSelected: (v) {
                  if (v == 'ajuste') {
                    _pedirAjuste();
                  } else if (v == 'redacao') {
                    _chamar(intensidade: 'ajustar');
                  } else {
                    _chamar();
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                      enabled: !vazio,
                      value: 'ajuste',
                      child: Text('Pedir um ajuste ao texto',
                          style: GoogleFonts.poppins(fontSize: 13))),
                  PopupMenuItem(
                      enabled: !vazio,
                      value: 'redacao',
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
          ),
        );
      },
    );
  }
}
