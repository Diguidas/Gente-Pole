import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/app_theme.dart';

/// Título de uma parte do formulário ("O que você precisa", "Detalhes"...), para
/// separar os campos em blocos. Espelha `SecaoFormulario` do gentepole_admin.
class SecaoFormulario extends StatelessWidget {
  final String titulo;
  final String? descricao;
  final Color cor;
  const SecaoFormulario({super.key, required this.titulo, this.descricao, this.cor = AppColors.laranja});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
            width: 4,
            height: descricao == null ? 16 : 34,
            decoration: BoxDecoration(color: cor, borderRadius: BorderRadius.circular(4))),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titulo,
                style: GoogleFonts.poppins(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppColors.dark)),
            if (descricao != null)
              Text(descricao!, style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.cinzaTexto)),
          ]),
        ),
      ]),
    );
  }
}

/// "Solicitação em nome de": mostra quem está pedindo (dados do cadastro, não
/// editáveis). Espelha `CartaoSolicitante` do gentepole_admin.
class CartaoSolicitante extends StatelessWidget {
  final String nome;
  final List<String> detalhes;
  final Color cor;
  const CartaoSolicitante({super.key, required this.nome, this.detalhes = const [], this.cor = AppColors.laranja});

  @override
  Widget build(BuildContext context) {
    final iniciais = nome
        .trim()
        .split(' ')
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p[0].toUpperCase())
        .join();
    final det = detalhes.where((d) => d.trim().isNotEmpty).toList();
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(children: [
        CircleAvatar(
          radius: 19,
          backgroundColor: cor.withOpacity(0.12),
          child: Text(iniciais,
              style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w700, color: cor)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Solicitação em nome de',
                style: GoogleFonts.poppins(fontSize: 10.5, color: AppColors.cinzaTexto)),
            Text(nome,
                style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.dark)),
            if (det.isNotEmpty)
              Text(det.join(' · '),
                  style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.cinzaTexto)),
          ]),
        ),
      ]),
    );
  }
}
