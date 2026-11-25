import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:gentepole/core/app_theme.dart';

/// Pergunta ao usuário o que ele quer mudar num texto que a Gent✦IA já gerou.
/// Devolve o pedido (texto livre) ou null se cancelou. Assim o botão só AJUSTA o que já existe,
/// em vez de gerar tudo de novo.
Future<String?> pedirAjusteGentIa(BuildContext context,
    {String titulo = 'O que você quer ajustar?'}) async {
  final ctrl = TextEditingController();
  const atalhos = {
    'Mais curto': 'Deixar o texto mais curto',
    'Mais técnico': 'Usar uma linguagem mais técnica e profissional',
    'Mais direto': 'Deixar mais direto e objetivo',
    'Mais acolhedor': 'Deixar o tom mais acolhedor e empático',
    'Só corrigir': 'Corrigir apenas ortografia e redação, sem mudar o conteúdo',
  };
  final r = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(titulo,
          style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 15)),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
                'A Gent✦IA vai mexer só no que você pedir e manter o resto do texto.',
                style: GoogleFonts.poppins(fontSize: 12, color: AppColors.cinzaTexto)),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 6, children: [
              for (final e in atalhos.entries)
                ActionChip(
                  label: Text(e.key, style: GoogleFonts.poppins(fontSize: 11.5)),
                  onPressed: () {
                    ctrl.text = e.value;
                    ctrl.selection = TextSelection.collapsed(offset: ctrl.text.length);
                  },
                ),
            ]),
            const SizedBox(height: 10),
            TextField(
              controller: ctrl,
              autofocus: true,
              minLines: 2,
              maxLines: 4,
              maxLength: 300,
              style: GoogleFonts.poppins(fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Ex.: citar o impacto na equipe, ou tirar a segunda frase',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
        ElevatedButton(
          onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
          style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.magenta, foregroundColor: Colors.white),
          child: const Text('Ajustar'),
        ),
      ],
    ),
  );
  ctrl.dispose();
  return (r == null || r.isEmpty) ? null : r;
}
