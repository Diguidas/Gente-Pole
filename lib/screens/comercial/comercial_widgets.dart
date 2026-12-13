import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:gentepole/core/app_theme.dart';

/// Fundo claro padrão das telas do app.
const corFundoComercial = Color(0xFFF8F9FC);

/// Cartão no padrão das demais telas (ex.: Gestão de Equipe): fundo branco, cantos arredondados,
/// borda e sombra suaves na cor do módulo e ícone num quadradinho claro.
class CartaoComercial extends StatelessWidget {
  final IconData icone;
  final String titulo;
  final String? subtitulo;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool compacto;

  const CartaoComercial({
    super.key,
    required this.icone,
    required this.titulo,
    this.subtitulo,
    this.onTap,
    this.trailing,
    this.compacto = false,
  });

  @override
  Widget build(BuildContext context) {
    const cor = AppColors.laranja;
    final lado = compacto ? 44.0 : 56.0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.all(compacto ? 14 : 20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [BoxShadow(color: cor.withValues(alpha: 0.12), blurRadius: 16, offset: const Offset(0, 4))],
            border: Border.all(color: cor.withValues(alpha: 0.1)),
          ),
          child: Row(children: [
            Container(
              width: lado,
              height: lado,
              decoration: BoxDecoration(color: cor.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(16)),
              child: Icon(icone, color: cor, size: compacto ? 22 : 28),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titulo,
                    style: GoogleFonts.poppins(fontSize: compacto ? 14 : 16, fontWeight: FontWeight.w700, color: AppColors.dark)),
                if (subtitulo != null) ...[
                  const SizedBox(height: 3),
                  Text(subtitulo!, style: GoogleFonts.poppins(fontSize: 12, color: AppColors.cinzaTexto)),
                ],
              ]),
            ),
            trailing ?? (onTap == null ? const SizedBox.shrink() : Icon(Icons.chevron_right_rounded, color: cor.withValues(alpha: 0.6))),
          ]),
        ),
      ),
    );
  }
}
