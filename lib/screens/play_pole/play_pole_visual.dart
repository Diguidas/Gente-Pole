import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/app_theme.dart';

/// Visual compartilhado das telas do Play Pole (e do Polecoin): cores do
/// fundo, fundo animado e entrada em cascata.
class PlayPoleCores {
  PlayPoleCores._();
  static const topo = Color(0xFF14102B);
  static const meio = Color(0xFF2D1B69);
  static const base = Color(0xFF6A1B6E);
  // Cor da barra de navegação quando a aba Play Pole está aberta.
  static const barra = Color(0xFF1B1238);
}

/// Fundo escuro em gradiente com bolhas subindo e brilhos nos cantos.
class FundoPlayPole extends StatefulWidget {
  const FundoPlayPole({super.key});

  @override
  State<FundoPlayPole> createState() => _FundoPlayPoleState();
}

class _FundoPlayPoleState extends State<FundoPlayPole>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 20))
        ..repeat();

  static final _bolhas = () {
    final r = math.Random(5);
    return List.generate(
        20,
        (_) => (
              x: r.nextDouble(),
              tam: 4 + r.nextDouble() * 13,
              vel: 1 + r.nextInt(3),
              fase: r.nextDouble(),
              alpha: 0.05 + r.nextDouble() * 0.12,
            ));
  }();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [PlayPoleCores.topo, PlayPoleCores.meio, PlayPoleCores.base],
        ),
      ),
      child: CustomPaint(painter: _Bolhas(_c, _bolhas), size: Size.infinite),
    );
  }
}

class _Bolhas extends CustomPainter {
  final Animation<double> anim;
  final List<({double x, double tam, int vel, double fase, double alpha})> bolhas;
  _Bolhas(this.anim, this.bolhas) : super(repaint: anim);

  @override
  void paint(Canvas canvas, Size size) {
    final c1 = Offset(size.width * 0.92, size.height * 0.1);
    canvas.drawCircle(
      c1,
      size.width * 0.55,
      Paint()
        ..shader = RadialGradient(colors: [
          AppColors.magenta.withValues(alpha: 0.28),
          Colors.transparent,
        ]).createShader(Rect.fromCircle(center: c1, radius: size.width * 0.55)),
    );
    final c2 = Offset(size.width * 0.05, size.height * 0.95);
    canvas.drawCircle(
      c2,
      size.width * 0.6,
      Paint()
        ..shader = RadialGradient(colors: [
          AppColors.laranja.withValues(alpha: 0.22),
          Colors.transparent,
        ]).createShader(Rect.fromCircle(center: c2, radius: size.width * 0.6)),
    );
    for (final b in bolhas) {
      final p = (anim.value * b.vel * 3 + b.fase) % 1.0;
      final y = size.height * (1.05 - p * 1.15);
      final x = size.width * b.x + math.sin((p + b.fase) * math.pi * 4) * 18;
      canvas.drawCircle(
          Offset(x, y),
          b.tam,
          Paint()
            ..color = Colors.white.withValues(alpha: b.alpha * math.sin(p * math.pi)));
    }
  }

  @override
  bool shouldRepaint(covariant _Bolhas old) => false;
}

/// Entrada suave (fade + subida) com atraso — efeito de cascata.
class EntradaPlayPole extends StatelessWidget {
  final int atrasoMs;
  final Widget child;
  const EntradaPlayPole(this.atrasoMs, this.child, {super.key});

  @override
  Widget build(BuildContext context) {
    final total = 500 + atrasoMs;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(atrasoMs / total, 1, curve: Curves.easeOutCubic),
      builder: (_, v, c) => Opacity(
        opacity: v.clamp(0.0, 1.0),
        child: Transform.translate(offset: Offset(0, 28 * (1 - v)), child: c),
      ),
      child: child,
    );
  }
}
