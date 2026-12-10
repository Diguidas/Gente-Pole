import 'package:flutter/services.dart';

/// Máscara de moeda em reais enquanto digita: só dígitos entram e o texto vira
/// "R$ 1.234,56" (os dois últimos dígitos são os centavos).
class MascaraReal extends TextInputFormatter {
  const MascaraReal();

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue antigo, TextEditingValue novo) {
    final digitos = novo.text.replaceAll(RegExp(r'\D'), '');
    if (digitos.isEmpty) return const TextEditingValue();
    final texto = formatarReais(int.parse(digitos) / 100);
    return TextEditingValue(
      text: texto,
      selection: TextSelection.collapsed(offset: texto.length),
    );
  }

  /// 1234.5 -> "R$ 1.234,50"
  static String formatarReais(double v) {
    final cent = (v * 100).round();
    final inteiro = (cent ~/ 100).toString().replaceAllMapped(
        RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]}.');
    return 'R\$ $inteiro,${(cent % 100).toString().padLeft(2, '0')}';
  }

  /// "R$ 1.234,56" -> 1234.56 (null se vazio).
  static double? lerReais(String texto) {
    final digitos = texto.replaceAll(RegExp(r'\D'), '');
    if (digitos.isEmpty) return null;
    return int.parse(digitos) / 100;
  }
}
