import 'package:flutter/material.dart';
import 'package:gentepole/screens/massoterapia/massoterapia_screen.dart';
import 'package:gentepole/screens/nutricionista/nutricionista_screen.dart';
import 'package:gentepole/screens/conexoes/conexoes_do_bem_screen.dart';
import 'package:gentepole/screens/fisioterapia/fisioterapia_screen.dart';
import 'plantao_psicologico_screen.dart';
import 'performance/performance_widgets.dart';
import '../core/telas_config.dart';

/// Verde do programa Bem na Pole (cabeçalho, bordas e faixa dos cartões).
const Color _verde = Color(0xFF059669);

class BemNaPoleScreen extends StatefulWidget {
  final bool massoterapiaDisponivel;
  final bool nutricaoDisponivel;

  const BemNaPoleScreen({
    super.key,
    required this.massoterapiaDisponivel,
    required this.nutricaoDisponivel,
  });

  @override
  State<BemNaPoleScreen> createState() => _BemNaPoleScreenState();
}

class _BemNaPoleScreenState extends State<BemNaPoleScreen> {
  bool get massoterapiaDisponivel => widget.massoterapiaDisponivel;
  bool get nutricaoDisponivel => widget.nutricaoDisponivel;

  void _aoMudar() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    TelasConfig.instance.addListener(_aoMudar);
    TelasConfig.instance.garantirCarregado();
  }

  @override
  void dispose() {
    TelasConfig.instance.removeListener(_aoMudar);
    super.dispose();
  }

  bool _off(String chave) => TelasConfig.instance.desligada(chave);

  void _abrir(BuildContext context, Widget tela) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => tela));

  @override
  Widget build(BuildContext context) {
    return PerformanceScaffold(
      cor: _verde,
      titulo: 'Bem na Pole',
      children: [
        if (massoterapiaDisponivel && !_off('massoterapia_colab'))
          PerformanceCard(
            cor: _verde,
            icone: Icons.self_improvement_rounded,
            titulo: 'Massoterapia',
            descricao: 'Agende sua sessão de bem-estar',
            onTap: () => _abrir(context, const MassoterapiaScreen()),
          ),
        if (nutricaoDisponivel && !_off('nutricionista_colab'))
          PerformanceCard(
            cor: _verde,
            icone: Icons.local_dining_outlined,
            titulo: 'Nutricionista',
            descricao: 'Agende uma consulta nutricional',
            onTap: () => _abrir(context, const NutricionistaScreen()),
          ),
        if (!_off('fisioterapia_colab'))
        PerformanceCard(
          cor: _verde,
          icone: Icons.accessibility_new_rounded,
          titulo: 'Fisioterapia',
          descricao: 'Acompanhe suas sessões e exercícios',
          onTap: () => _abrir(context, const FisioterapiaScreen()),
        ),
        if (!_off('plantao_psicologico_colab'))
        PerformanceCard(
          cor: _verde,
          icone: Icons.psychology_outlined,
          titulo: 'Plantão Psicológico',
          descricao: 'Apoio emocional e saúde mental',
          onTap: () => _abrir(context, const PlantaoPsicologicoScreen()),
        ),
        if (!_off('conexoes_do_bem_colab'))
        PerformanceCard(
          cor: _verde,
          icone: Icons.favorite_outline_rounded,
          titulo: 'Conexões do Bem',
          descricao: 'Voluntariado e indicação de instituições',
          onTap: () => _abrir(context, const ConexoesDoiemScreen()),
        ),
      ],
    );
  }
}
