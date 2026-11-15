import 'dart:async';
import 'dart:math' as math;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/app_theme.dart';
import '../../models/lojinha_model.dart';
import '../../services/api_service.dart';
import 'play_pole_visual.dart';

/// Jogo da memória com os produtos da Lojinha que têm foto e estoque.
/// Cada partida sorteia produtos diferentes. (Protótipo: ainda sem Polecoin.)
class MemoriaProdutosScreen extends StatefulWidget {
  const MemoriaProdutosScreen({super.key});

  @override
  State<MemoriaProdutosScreen> createState() => _MemoriaProdutosScreenState();
}

class _Carta {
  final int par; // índice do produto
  final LojinhaProdutoModel produto;
  bool virada = false;
  bool achada = false;
  _Carta(this.par, this.produto);
}

class _MemoriaProdutosScreenState extends State<MemoriaProdutosScreen> {
  static const _pares = 8; // 16 cartas, grade 4x4

  final _api = ApiService();
  List<LojinhaProdutoModel> _disponiveis = [];
  List<_Carta> _cartas = [];
  bool _carregando = true;
  String? _erro;

  int _jogadas = 0;
  int _achados = 0;
  int? _primeira;
  bool _travado = false;
  final _cronometro = Stopwatch();
  Timer? _tick;
  bool _venceu = false;
  int? _melhorJogadas;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _carregar() async {
    try {
      final todos = await _api.buscarProdutosLojinha();
      // Só produtos com foto, um por foto (evita cartas "iguais" que não são par).
      final vistos = <String>{};
      final comFoto = <LojinhaProdutoModel>[];
      for (final p in todos) {
        final f = p.fotoUrl;
        if (f != null && f.isNotEmpty && vistos.add(f)) comFoto.add(p);
      }
      if (!mounted) return;
      if (comFoto.length < _pares) {
        setState(() {
          _erro = 'Ainda não há produtos com foto suficientes para jogar.';
          _carregando = false;
        });
        return;
      }
      _disponiveis = comFoto;
      _novaPartida();
      setState(() => _carregando = false);
    } catch (_) {
      if (mounted) {
        setState(() {
          _erro = 'Não foi possível carregar os produtos agora.';
          _carregando = false;
        });
      }
    }
  }

  void _novaPartida() {
    final rnd = math.Random();
    final sorteados = ([..._disponiveis]..shuffle(rnd)).take(_pares).toList();
    final cartas = <_Carta>[
      for (var i = 0; i < sorteados.length; i++) ...[
        _Carta(i, sorteados[i]),
        _Carta(i, sorteados[i]),
      ]
    ]..shuffle(rnd);
    _tick?.cancel();
    _cronometro
      ..stop()
      ..reset();
    setState(() {
      _cartas = cartas;
      _jogadas = 0;
      _achados = 0;
      _primeira = null;
      _travado = false;
      _venceu = false;
    });
    // Pré-carrega as fotos para a virada não ficar em branco.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final c in cartas) {
        precacheImage(CachedNetworkImageProvider(c.produto.fotoUrl!), context);
      }
    });
  }

  void _virar(int i) {
    final c = _cartas[i];
    if (_travado || c.virada || c.achada || _venceu) return;

    if (!_cronometro.isRunning) {
      _cronometro.start();
      _tick = Timer.periodic(
          const Duration(seconds: 1), (_) => mounted ? setState(() {}) : null);
    }

    setState(() => c.virada = true);

    if (_primeira == null) {
      _primeira = i;
      return;
    }

    final a = _cartas[_primeira!];
    final b = c;
    _jogadas++;
    _primeira = null;

    if (a.par == b.par) {
      setState(() {
        a.achada = true;
        b.achada = true;
        _achados++;
      });
      if (_achados == _pares) _terminar();
    } else {
      _travado = true;
      Future.delayed(const Duration(milliseconds: 800), () {
        if (!mounted) return;
        setState(() {
          a.virada = false;
          b.virada = false;
          _travado = false;
        });
      });
    }
  }

  void _terminar() {
    _cronometro.stop();
    _tick?.cancel();
    final melhor = _melhorJogadas;
    final recorde = melhor == null || _jogadas < melhor;
    if (recorde) _melhorJogadas = _jogadas;
    setState(() => _venceu = true);
    Future.delayed(const Duration(milliseconds: 500), () {
      if (mounted) _mostrarVitoria(recorde);
    });
  }

  String _tempo() {
    final s = _cronometro.elapsed.inSeconds;
    return '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
  }

  void _mostrarVitoria(bool recorde) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        backgroundColor: PlayPoleCores.topo,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('🎉', style: TextStyle(fontSize: 56)),
            const SizedBox(height: 8),
            Text('Você achou todos os pares!',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Colors.white)),
            const SizedBox(height: 10),
            Text('$_jogadas jogadas · ${_tempo()}',
                style: GoogleFonts.poppins(
                    fontSize: 14, color: Colors.white.withValues(alpha: 0.8))),
            if (recorde)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('⭐ Novo recorde da sessão!',
                    style: GoogleFonts.poppins(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.amarelo)),
              ),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    Navigator.pop(context);
                  },
                  style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white38)),
                  child: const Text('Sair'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _novaPartida();
                  },
                  style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.laranja,
                      foregroundColor: Colors.white),
                  child: const Text('Jogar de novo'),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PlayPoleCores.topo,
      body: Stack(children: [
        const Positioned.fill(child: FundoPlayPole()),
        SafeArea(
          child: Column(children: [
            _topo(),
            Expanded(child: _corpo()),
          ]),
        ),
      ]),
    );
  }

  Widget _topo() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 4),
      child: Row(children: [
        IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: Colors.white, size: 20),
        ),
        Expanded(
          child: Text('Memória Pole',
              style: GoogleFonts.poppins(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: Colors.white)),
        ),
        IconButton(
          tooltip: 'Reiniciar',
          onPressed: _carregando || _erro != null ? null : _novaPartida,
          icon: const Icon(Icons.refresh_rounded, color: Colors.white),
        ),
      ]),
    );
  }

  Widget _corpo() {
    if (_carregando) {
      return const Center(
          child: CircularProgressIndicator(color: AppColors.laranja));
    }
    if (_erro != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_erro!,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(color: Colors.white70)),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          _chip(Icons.touch_app_rounded, '$_jogadas jogadas'),
          _chip(Icons.timer_rounded, _tempo()),
          _chip(Icons.check_circle_rounded, '$_achados/$_pares'),
        ]),
        const SizedBox(height: 14),
        Expanded(
          child: LayoutBuilder(builder: (context, box) {
            const gap = 10.0;
            const cols = 4;
            const linhas = 4;
            final w = (box.maxWidth - gap * (cols - 1)) / cols;
            final h = (box.maxHeight - gap * (linhas - 1)) / linhas;
            final lado = math.min(w, h);
            return Center(
              child: SizedBox(
                width: lado * cols + gap * (cols - 1),
                child: GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _cartas.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    mainAxisSpacing: gap,
                    crossAxisSpacing: gap,
                  ),
                  itemBuilder: (_, i) => _CartaView(
                    carta: _cartas[i],
                    onTap: () => _virar(i),
                  ),
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 8),
        Text('Ache os pares dos produtos da Lojinha',
            style: GoogleFonts.poppins(
                fontSize: 12, color: Colors.white.withValues(alpha: 0.6))),
      ]),
    );
  }

  Widget _chip(IconData icone, String texto) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icone, size: 15, color: AppColors.amarelo),
        const SizedBox(width: 6),
        Text(texto,
            style: GoogleFonts.poppins(
                fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white)),
      ]),
    );
  }
}

/// Carta com animação de virada (rotação no eixo Y).
class _CartaView extends StatelessWidget {
  final _Carta carta;
  final VoidCallback onTap;
  const _CartaView({required this.carta, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final aberta = carta.virada || carta.achada;
    return GestureDetector(
      onTap: onTap,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: aberta ? 1 : 0),
        duration: const Duration(milliseconds: 350),
        builder: (_, t, __) {
          final mostraFrente = t >= 0.5;
          final ang = t * math.pi;
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.001)
              ..rotateY(ang),
            child: mostraFrente
                // Espelha a frente para não aparecer invertida após 90°.
                ? Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.rotationY(math.pi),
                    child: _frente(),
                  )
                : _costas(),
          );
        },
      ),
    );
  }

  Widget _costas() {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: const LinearGradient(
          colors: [AppColors.magenta, AppColors.laranja],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
      ),
      alignment: Alignment.center,
      child: const Text('🛍️', style: TextStyle(fontSize: 26)),
    );
  }

  Widget _frente() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: carta.achada ? const Color(0xFF43A047) : Colors.white,
          width: carta.achada ? 3 : 1,
        ),
      ),
      padding: const EdgeInsets.all(4),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: CachedNetworkImage(
          imageUrl: carta.produto.fotoUrl!,
          fit: BoxFit.contain,
          placeholder: (_, __) => const Center(
              child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2))),
          errorWidget: (_, __, ___) =>
              const Icon(Icons.image_not_supported_outlined, color: Colors.grey),
        ),
      ),
    );
  }
}
