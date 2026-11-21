import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:gentepole/core/app_theme.dart';
import 'package:google_fonts/google_fonts.dart';

/// Abre um quadro para desenhar a assinatura e devolve o PNG (ou null se a
/// pessoa cancelar). Fica em pé mesmo (não gira a tela), para o colaborador
/// assinar no próprio celular.
Future<Uint8List?> coletarAssinatura(
  BuildContext context, {
  required String titulo,
  String? subtitulo,
}) {
  return Navigator.of(context).push<Uint8List>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _AssinaturaPad(titulo: titulo, subtitulo: subtitulo),
    ),
  );
}

class _AssinaturaPad extends StatefulWidget {
  final String titulo;
  final String? subtitulo;
  const _AssinaturaPad({required this.titulo, this.subtitulo});

  @override
  State<_AssinaturaPad> createState() => _AssinaturaPadState();
}

class _AssinaturaPadState extends State<_AssinaturaPad> {
  final List<List<Offset>> _tracos = [];
  Size _areaSize = const Size(600, 300);

  bool get _temAssinatura => _tracos.any((t) => t.length > 1);

  Future<void> _confirmar() async {
    if (!_temAssinatura) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Assine no quadro antes de confirmar.')),
      );
      return;
    }
    // Renderiza em PNG 600x250, escalando do tamanho real da área.
    const alvo = Size(600, 250);
    final sx = alvo.width / _areaSize.width;
    final sy = alvo.height / _areaSize.height;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(Offset.zero & alvo, Paint()..color = Colors.white);
    final paint = Paint()
      ..color = Colors.black
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final t in _tracos) {
      if (t.length < 2) continue;
      final p = Path()..moveTo(t.first.dx * sx, t.first.dy * sy);
      for (final o in t.skip(1)) {
        p.lineTo(o.dx * sx, o.dy * sy);
      }
      canvas.drawPath(p, paint);
    }
    final img = await recorder
        .endRecording()
        .toImage(alvo.width.toInt(), alvo.height.toInt());
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    if (mounted) Navigator.pop(context, data!.buffer.asUint8List());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: AppColors.dark,
        elevation: 0,
        title: Text(widget.titulo,
            style: GoogleFonts.poppins(
                fontSize: 16, fontWeight: FontWeight.w700)),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.subtitulo != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(widget.subtitulo!,
                      style: GoogleFonts.poppins(
                          fontSize: 13, color: AppColors.cinzaTexto)),
                ),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(16),
                    border:
                        Border.all(color: const Color(0xFFE2E8F0), width: 2),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: LayoutBuilder(builder: (context, c) {
                      _areaSize = Size(c.maxWidth, c.maxHeight);
                      return Stack(
                        children: [
                          Positioned(
                            bottom: 48,
                            left: 24,
                            right: 24,
                            child: Container(
                                height: 1, color: const Color(0xFFE2E8F0)),
                          ),
                          if (!_temAssinatura)
                            const Center(
                              child: Text('Assine aqui',
                                  style: TextStyle(
                                      fontSize: 16,
                                      color: Color(0xFFCBD5E1))),
                            ),
                          GestureDetector(
                            onPanStart: (d) => setState(
                                () => _tracos.add([d.localPosition])),
                            onPanUpdate: (d) => setState(
                                () => _tracos.last.add(d.localPosition)),
                            child: CustomPaint(
                              painter: _TracosPainter(_tracos),
                              size: Size.infinite,
                            ),
                          ),
                        ],
                      );
                    }),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  OutlinedButton(
                    onPressed: () => setState(_tracos.clear),
                    child: const Text('Limpar'),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _confirmar,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.magenta,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: Text('Confirmar assinatura',
                          style: GoogleFonts.poppins(
                              fontWeight: FontWeight.w600)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TracosPainter extends CustomPainter {
  final List<List<Offset>> tracos;
  _TracosPainter(this.tracos);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final t in tracos) {
      if (t.length < 2) continue;
      final p = Path()..moveTo(t.first.dx, t.first.dy);
      for (final o in t.skip(1)) {
        p.lineTo(o.dx, o.dy);
      }
      canvas.drawPath(p, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _TracosPainter old) => true;
}
