import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gentepole/core/app_theme.dart';
import 'package:google_fonts/google_fonts.dart';

/// Abre um quadro para desenhar a assinatura e devolve o PNG (ou null se a
/// pessoa cancelar). Fica em pé mesmo (não gira a tela), para o colaborador
/// assinar no próprio celular.
Future<Uint8List?> coletarAssinatura(
  BuildContext context, {
  required String titulo,
  String? subtitulo,
}) async {
  final r = await Navigator.of(context).push<AssinaturaColetada>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _AssinaturaPad(titulo: titulo, subtitulo: subtitulo),
    ),
  );
  return r?.png;
}

/// Assinatura desenhada + medidas do traço (nº de traços, comprimento, área e
/// duração), guardadas junto da assinatura como evidência.
class AssinaturaColetada {
  final Uint8List png;
  final Map<String, dynamic> metricas;
  const AssinaturaColetada(this.png, this.metricas);
}

/// Igual a [coletarAssinatura], mas RECUSA assinatura que é só um ponto, uma
/// risca reta ou um rabisco mínimo (a pessoa precisa assinar de novo) e devolve
/// as medidas do traço. Usado nos documentos institucionais.
Future<AssinaturaColetada?> coletarAssinaturaDocumento(
  BuildContext context, {
  required String titulo,
  String? subtitulo,
}) {
  return Navigator.of(context).push<AssinaturaColetada>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _AssinaturaPad(
          titulo: titulo, subtitulo: subtitulo, rigorosa: true),
    ),
  );
}

class _AssinaturaPad extends StatefulWidget {
  final String titulo;
  final String? subtitulo;
  final bool rigorosa;
  const _AssinaturaPad(
      {required this.titulo, this.subtitulo, this.rigorosa = false});

  @override
  State<_AssinaturaPad> createState() => _AssinaturaPadState();
}

class _AssinaturaPadState extends State<_AssinaturaPad> {
  final List<List<Offset>> _tracos = [];
  DateTime? _inicio;
  DateTime? _fim;

  bool get _temAssinatura => _tracos.any((t) => t.length > 1);

  @override
  void initState() {
    super.initState();
    // Assinar na horizontal: o quadro fica largo (como o papel) e a assinatura sai direita.
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  @override
  void dispose() {
    // Volta para em pé (no iPhone o app inteiro é só em pé).
    SystemChrome.setPreferredOrientations(
      defaultTargetPlatform == TargetPlatform.iOS
          ? [DeviceOrientation.portraitUp]
          : [DeviceOrientation.portraitUp, DeviceOrientation.portraitDown],
    );
    super.dispose();
  }

  Future<void> _confirmar() async {
    if (!_temAssinatura) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Assine no quadro antes de confirmar.')),
      );
      return;
    }
    final metricas = _medir();
    if (widget.rigorosa) {
      final problema = _problema(metricas);
      if (problema != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(problema)));
        return;
      }
    }
    // Renderiza em PNG 600x250. A área de desenho é "em pé" (formato do
    // celular), então esticar a área inteira para 600x250 achatava e
    // distorcia a assinatura. Em vez disso, enquadra só o que foi desenhado,
    // com a MESMA escala nos dois eixos (sem deformar) e centralizado.
    const alvo = Size(600, 250);
    const margem = 20.0;
    double minX = double.infinity, minY = double.infinity;
    double maxX = -double.infinity, maxY = -double.infinity;
    for (final t in _tracos) {
      for (final o in t) {
        if (o.dx < minX) minX = o.dx;
        if (o.dy < minY) minY = o.dy;
        if (o.dx > maxX) maxX = o.dx;
        if (o.dy > maxY) maxY = o.dy;
      }
    }
    final w = (maxX - minX).clamp(1.0, double.infinity);
    final h = (maxY - minY).clamp(1.0, double.infinity);
    final escala = ((alvo.width - 2 * margem) / w)
        .clamp(0.0, (alvo.height - 2 * margem) / h)
        .clamp(0.0, 3.0);
    final dx = (alvo.width - w * escala) / 2 - minX * escala;
    final dy = (alvo.height - h * escala) / 2 - minY * escala;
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
      final p = Path()..moveTo(t.first.dx * escala + dx, t.first.dy * escala + dy);
      for (final o in t.skip(1)) {
        p.lineTo(o.dx * escala + dx, o.dy * escala + dy);
      }
      canvas.drawPath(p, paint);
    }
    final img = await recorder
        .endRecording()
        .toImage(alvo.width.toInt(), alvo.height.toInt());
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    if (mounted) {
      Navigator.pop(
          context, AssinaturaColetada(data!.buffer.asUint8List(), metricas));
    }
  }

  /// Medidas do desenho (em pixels do quadro).
  Map<String, dynamic> _medir() {
    double comprimento = 0;
    double minX = double.infinity, minY = double.infinity;
    double maxX = -double.infinity, maxY = -double.infinity;
    var pontos = 0;
    var tracosValidos = 0;
    double maiorRazao = 0; // comprimento / distância reta, do traço mais longo
    double maiorTraco = 0;
    for (final t in _tracos) {
      if (t.length < 2) continue;
      tracosValidos++;
      double c = 0;
      for (var i = 1; i < t.length; i++) {
        c += (t[i] - t[i - 1]).distance;
      }
      comprimento += c;
      if (c > maiorTraco) {
        maiorTraco = c;
        final reta = (t.last - t.first).distance;
        maiorRazao = reta < 1 ? 99 : c / reta;
      }
      for (final o in t) {
        pontos++;
        if (o.dx < minX) minX = o.dx;
        if (o.dy < minY) minY = o.dy;
        if (o.dx > maxX) maxX = o.dx;
        if (o.dy > maxY) maxY = o.dy;
      }
    }
    final largura = pontos == 0 ? 0.0 : maxX - minX;
    final altura = pontos == 0 ? 0.0 : maxY - minY;
    final ms = (_inicio != null && _fim != null)
        ? _fim!.difference(_inicio!).inMilliseconds
        : 0;
    return {
      'tracos': tracosValidos,
      'pontos': pontos,
      'comprimento': comprimento.round(),
      'largura': largura.round(),
      'altura': altura.round(),
      'duracao_ms': ms,
      'razao_traco_longo': double.parse(maiorRazao.toStringAsFixed(2)),
    };
  }

  /// Rejeita o que claramente não é uma assinatura: ponto, risca reta, rabisco mínimo.
  String? _problema(Map<String, dynamic> m) {
    const msg = 'Assinatura muito simples. Assine novamente, como você assina seus documentos.';
    final comprimento = m['comprimento'] as int;
    final largura = m['largura'] as int;
    final altura = m['altura'] as int;
    final maior = largura > altura ? largura : altura;
    final menor = largura > altura ? altura : largura;
    if (comprimento < 150 || maior < 70 || (m['pontos'] as int) < 20) return msg;
    // Uma risca reta: um traço só, quase sem curva e quase sem altura.
    if ((m['tracos'] as int) == 1 &&
        ((m['razao_traco_longo'] as num) < 1.25 || menor < 10)) {
      return 'Isso parece só um risco. Assine novamente, por favor.';
    }
    if ((m['duracao_ms'] as int) < 400) return msg;
    return null;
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
                            onPanStart: (d) => setState(() {
                              _inicio ??= DateTime.now();
                              _tracos.add([d.localPosition]);
                            }),
                            onPanUpdate: (d) => setState(() {
                              _fim = DateTime.now();
                              _tracos.last.add(d.localPosition);
                            }),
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
                    onPressed: () => setState(() {
                      _tracos.clear();
                      _inicio = null;
                      _fim = null;
                    }),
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
