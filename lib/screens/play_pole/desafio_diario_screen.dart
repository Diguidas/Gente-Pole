import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/app_theme.dart';
import '../../services/api_service.dart';

const _moeda = 'Polecoin';
const _fundoTopo = Color(0xFF14102B);
const _fundoMeio = Color(0xFF2D1B69);
const _fundoBase = Color(0xFF6A1B6E);

/// Desafio diário: 3 perguntas por dia, sorteadas por colaborador.
class DesafioDiarioScreen extends StatelessWidget {
  const DesafioDiarioScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final api = ApiService();
    return PlayPoleQuizScreen(
      tituloIntro: 'Desafio do dia',
      emojiIntro: '🧠',
      tituloFim: 'Desafio concluído!',
      rodapeFim: 'Volte amanhã para manter a sequência.',
      mostrarStreak: true,
      carregar: () async {
        final d = await api.buscarDesafioDoDia();
        if (d['disponivel'] != true) return [];
        return List<Map<String, dynamic>>.from(
            (d['perguntas'] as List? ?? [])
                .map((e) => Map<String, dynamic>.from(e)));
      },
      responder: api.responderDesafio,
    );
  }
}

/// Quiz imersivo do Play Pole, usado pelo desafio diário e pelas lições das
/// trilhas. O gabarito só chega depois de responder; pontos, streak e
/// medalhas são calculados no banco.
class PlayPoleQuizScreen extends StatefulWidget {
  final String tituloIntro;
  final String emojiIntro;
  final String? subtituloIntro;
  // Lição das trilhas: texto exibido antes das perguntas ("ensinar primeiro").
  final String? textoLicao;
  final String botaoComecar;
  final Future<List<Map<String, dynamic>>> Function() carregar;
  final Future<Map<String, dynamic>> Function(int perguntaId, int escolha)
      responder;
  // Chamado quando a pessoa começa as perguntas (ex.: marcar lição como lida).
  final VoidCallback? aoComecar;
  final String tituloFim;
  final String? rodapeFim;
  final bool mostrarStreak;

  const PlayPoleQuizScreen({
    super.key,
    required this.tituloIntro,
    required this.emojiIntro,
    required this.tituloFim,
    required this.carregar,
    required this.responder,
    this.subtituloIntro,
    this.textoLicao,
    this.botaoComecar = 'Bora!',
    this.aoComecar,
    this.rodapeFim,
    this.mostrarStreak = false,
  });

  @override
  State<PlayPoleQuizScreen> createState() => _PlayPoleQuizScreenState();
}

class _PlayPoleQuizScreenState extends State<PlayPoleQuizScreen>
    with SingleTickerProviderStateMixin {
  final _api = ApiService();
  // Relógio compartilhado (20 s, em loop) para fundo, chama e pulsos.
  late final AnimationController _bg =
      AnimationController(vsync: this, duration: const Duration(seconds: 20))
        ..repeat();

  bool _loading = true;
  bool _enviando = false;
  bool _comecou = false;
  // Não segue o interruptor geral do Polecoin: o desafio sempre pontua.
  static const _moedaAtiva = true;
  String? _erro;
  bool _disponivel = true;
  List<Map<String, dynamic>> _perguntas = [];
  int _idx = 0;
  Map<String, dynamic>? _feedback;
  int? _escolhida;
  int _pontos = 0;
  int _streak = 0;
  int _ultimoGanho = 0;
  int _confeteN = 0;
  int _flutuaN = 0;
  final List<Map<String, dynamic>> _medalhas = [];

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _bg.dispose();
    super.dispose();
  }

  Future<void> _carregar() async {
    setState(() {
      _loading = true;
      _erro = null;
    });
    try {
      final perguntas = await widget.carregar();
      final resumo = await _api.buscarResumoPlayPole();
      final primeira = perguntas.indexWhere((p) => p['respondida'] != true);
      if (!mounted) return;
      setState(() {
        _disponivel = perguntas.isNotEmpty;
        _perguntas = perguntas;
        _idx = primeira == -1 ? perguntas.length : primeira;
        _comecou = primeira != 0; // já respondeu alguma: pula a abertura
        _streak = resumo['streak'] as int? ?? 0;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _erro = 'Não consegui carregar o desafio.';
          _loading = false;
        });
      }
    }
  }

  Future<void> _responder(int escolha) async {
    if (_enviando || _feedback != null) return;
    HapticFeedback.selectionClick();
    setState(() {
      _enviando = true;
      _escolhida = escolha;
    });
    try {
      final r = await widget.responder(
          _perguntas[_idx]['id'] as int, escolha);
      if (!mounted) return;
      final acertou = r['acertou'] == true;
      final ganho = r['pontos'] as int? ?? 0;
      acertou ? HapticFeedback.mediumImpact() : HapticFeedback.heavyImpact();
      setState(() {
        _feedback = r;
        _perguntas[_idx]['respondida'] = true;
        _perguntas[_idx]['acertou'] = acertou;
        _pontos += ganho;
        _streak = r['streak'] as int? ?? _streak;
        _medalhas.addAll(List<Map<String, dynamic>>.from(
            (r['medalhas_novas'] as List? ?? [])
                .map((e) => Map<String, dynamic>.from(e))));
        _enviando = false;
        if (acertou) _confeteN++;
        if (ganho > 0) {
          _ultimoGanho = ganho;
          _flutuaN++;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _enviando = false;
        _escolhida = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Não deu para enviar a resposta. Tente de novo.')));
    }
  }

  void _proxima() {
    setState(() {
      _idx++;
      _feedback = null;
      _escolhida = null;
      if (_idx >= _perguntas.length) {
        _confeteN++;
        HapticFeedback.mediumImpact();
      }
    });
  }

  // ─── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _fundoTopo,
      body: Stack(
        children: [
          Positioned.fill(child: _FundoAnimado(anim: _bg)),
          SafeArea(
            child: Column(children: [
              _topo(),
              Expanded(child: _corpo()),
            ]),
          ),
          if (_flutuaN > 0)
            Positioned.fill(
              child: IgnorePointer(
                child: _PontosFlutuantes(
                    key: ValueKey(_flutuaN), texto: '+$_ultimoGanho $_moeda'),
              ),
            ),
          if (_confeteN > 0)
            Positioned.fill(
              child: IgnorePointer(child: _Confete(key: ValueKey(_confeteN))),
            ),
        ],
      ),
    );
  }

  Widget _topo() {
    final total = _perguntas.length;
    final feitas = _idx + (_feedback != null ? 1 : 0);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 16, 0),
      child: Row(children: [
        IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.close_rounded, color: Colors.white),
        ),
        Expanded(
          child: total == 0
              ? const SizedBox.shrink()
              : Row(children: [
                  for (var i = 0; i < total; i++)
                    Expanded(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 400),
                        curve: Curves.easeOutCubic,
                        height: 8,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          color: i < feitas
                              ? AppColors.amarelo
                              : (i == _idx && _comecou
                                  ? Colors.white54
                                  : Colors.white24),
                        ),
                      ),
                    ),
                ]),
        ),
        const SizedBox(width: 12),
        if (_streak > 0)
          AnimatedBuilder(
            animation: _bg,
            builder: (_, _) {
              final pulso = 1 + 0.14 * math.sin(_bg.value * math.pi * 40);
              return Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Transform.scale(
                      scale: pulso,
                      child: const Text('🔥', style: TextStyle(fontSize: 16))),
                  const SizedBox(width: 4),
                  Text('$_streak',
                      style: GoogleFonts.poppins(
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          fontSize: 14)),
                ]),
              );
            },
          ),
      ]),
    );
  }

  Widget _corpo() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: Colors.white));
    }
    if (_erro != null) {
      return _mensagem('😕', _erro!, acao: 'Tentar de novo', onAcao: _carregar);
    }
    if (!_disponivel || _perguntas.isEmpty) {
      return _mensagem('🌙', 'Ainda não há perguntas para hoje.\nVolte mais tarde!');
    }
    if (_idx >= _perguntas.length) return _fim();
    if (!_comecou) return _intro();
    return _pergunta();
  }

  Widget _mensagem(String emoji, String texto,
      {String? acao, VoidCallback? onAcao}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(emoji, style: const TextStyle(fontSize: 56)),
          const SizedBox(height: 12),
          Text(texto,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                  fontSize: 15, color: Colors.white, height: 1.4)),
          if (acao != null) ...[
            const SizedBox(height: 20),
            _BotaoPrincipal(texto: acao, onTap: onAcao!),
          ],
        ]),
      ),
    );
  }

  // ─── Abertura ──────────────────────────────────────────────────────────────

  Widget _intro() {
    final licao = widget.textoLicao;
    final tamIcone = licao == null ? 130.0 : 96.0;
    return _Entrada(
      atrasoMs: 0,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AnimatedBuilder(
              animation: _bg,
              builder: (_, child) => Transform.scale(
                  scale: 1 + 0.06 * math.sin(_bg.value * math.pi * 40),
                  child: child),
              child: Container(
                width: tamIcone,
                height: tamIcone,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                      colors: [AppColors.magenta, AppColors.laranja],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight),
                  boxShadow: [
                    BoxShadow(
                        color: AppColors.magenta.withValues(alpha: 0.55),
                        blurRadius: 40,
                        spreadRadius: 4),
                  ],
                ),
                child: Text(widget.emojiIntro,
                    style: TextStyle(fontSize: licao == null ? 62 : 46)),
              ),
            ),
            SizedBox(height: licao == null ? 28 : 18),
            Text(widget.tituloIntro,
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                    fontSize: licao == null ? 28 : 22,
                    fontWeight: FontWeight.w800,
                    color: Colors.white)),
            const SizedBox(height: 6),
            Text(
                widget.subtituloIntro ??
                    (_moedaAtiva
                        ? '${_perguntas.length} perguntas valendo $_moeda'
                        : '${_perguntas.length} perguntas para testar seu conhecimento'),
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                    fontSize: 14, color: Colors.white70)),
            if (licao != null) ...[
              const SizedBox(height: 18),
              _CartaoVidro(
                child: Text(licao,
                    style: GoogleFonts.poppins(
                        fontSize: 15, height: 1.55, color: Colors.white)),
              ),
            ],
            if (widget.mostrarStreak && _streak > 0) ...[
              const SizedBox(height: 14),
              Text('🔥 $_streak ${_streak == 1 ? 'dia' : 'dias'} de sequência — não deixe quebrar!',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.amarelo)),
            ],
            SizedBox(height: licao == null ? 36 : 24),
            _BotaoPrincipal(
                texto: widget.botaoComecar,
                onTap: () {
                  widget.aoComecar?.call();
                  setState(() => _comecou = true);
                }),
          ]),
        ),
      ),
    );
  }

  // ─── Pergunta ──────────────────────────────────────────────────────────────

  Widget _pergunta() {
    final fb = _feedback;
    return Column(children: [
      Expanded(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 380),
            transitionBuilder: (child, a) => FadeTransition(
              opacity: a,
              child: SlideTransition(
                position: Tween(begin: const Offset(0.18, 0), end: Offset.zero)
                    .animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
                child: child,
              ),
            ),
            child: _blocoPergunta(key: ValueKey(_idx)),
          ),
        ),
      ),
      AnimatedSwitcher(
        duration: const Duration(milliseconds: 320),
        switchInCurve: Curves.easeOutCubic,
        transitionBuilder: (child, a) => SlideTransition(
          position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(a),
          child: child,
        ),
        child: fb == null
            ? const SizedBox.shrink(key: ValueKey('sem-feedback'))
            : _painelFeedback(fb, key: ValueKey('fb$_idx')),
      ),
    ]);
  }

  Widget _blocoPergunta({Key? key}) {
    final p = _perguntas[_idx];
    final opcoes = List<String>.from(p['opcoes'] as List);
    final verdadeMito = p['tipo'] == 'verdade_mito';
    final correta = _feedback?['correta'] as int?;
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: AppColors.magenta.withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            verdadeMito
                ? 'VERDADE OU MITO?'
                : 'PERGUNTA ${_idx + 1} DE ${_perguntas.length}',
            style: GoogleFonts.poppins(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
                color: Colors.white),
          ),
        ),
        const SizedBox(height: 14),
        _Entrada(
          atrasoMs: 0,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
            ),
            child: Text(p['enunciado'] as String,
                style: GoogleFonts.poppins(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                    color: Colors.white)),
          ),
        ),
        const SizedBox(height: 20),
        for (var i = 0; i < opcoes.length; i++)
          _Entrada(
            atrasoMs: 120 + i * 90,
            child: _Opcao(
              texto: opcoes[i],
              rotulo: verdadeMito ? null : String.fromCharCode(65 + i),
              icone: verdadeMito
                  ? (i == 0 ? Icons.check_rounded : Icons.close_rounded)
                  : null,
              estado: correta == null
                  ? (_escolhida == i
                      ? _EstadoOpcao.selecionada
                      : _EstadoOpcao.neutra)
                  : (i == correta
                      ? _EstadoOpcao.certa
                      : (i == _escolhida
                          ? _EstadoOpcao.errada
                          : _EstadoOpcao.apagada)),
              onTap: (_enviando || _feedback != null) ? null : () => _responder(i),
            ),
          ),
      ],
    );
  }

  Widget _painelFeedback(Map<String, dynamic> fb, {Key? key}) {
    final acertou = fb['acertou'] == true;
    final expl = (fb['explicacao'] as String?) ?? '';
    final ultima = _idx + 1 >= _perguntas.length;
    return Container(
      key: key,
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 0),
      decoration: BoxDecoration(
        color: acertou ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: const [
          BoxShadow(color: Colors.black38, blurRadius: 24, offset: Offset(0, -6)),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Text(acertou ? '🎉' : '💡', style: const TextStyle(fontSize: 26)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(acertou ? 'Mandou bem!' : 'Quase lá!',
                      style: GoogleFonts.poppins(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: acertou
                              ? const Color(0xFF15803D)
                              : const Color(0xFFB91C1C))),
                ),
                if ((fb['pontos'] as int? ?? 0) > 0)
                  Text('+${fb['pontos']} $_moeda',
                      style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppColors.magenta)),
              ]),
              if (expl.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(expl,
                    style: GoogleFonts.poppins(
                        fontSize: 13.5, height: 1.4, color: AppColors.dark)),
              ],
              const SizedBox(height: 16),
              _BotaoPrincipal(
                  texto: ultima ? 'Ver resultado' : 'Próxima',
                  onTap: _proxima),
            ],
          ),
        ),
      ),
    );
  }

  // ─── Resultado ─────────────────────────────────────────────────────────────

  Widget _fim() {
    final total = _perguntas.length;
    final acertos = _perguntas.where((p) => p['acertou'] == true).length;
    final frase = acertos == total
        ? 'Perfeito! Você gabaritou!'
        : (acertos > 0 ? 'Muito bem! Amanhã tem mais.' : 'Amanhã você vai melhor!');
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
      children: [
        const SizedBox(height: 12),
        Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 1000),
            curve: Curves.elasticOut,
            builder: (_, v, child) =>
                Transform.scale(scale: v.clamp(0.0, 1.4), child: child),
            child: const Text('🏆', style: TextStyle(fontSize: 96)),
          ),
        ),
        const SizedBox(height: 8),
        Text(widget.tituloFim,
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
                fontSize: 26, fontWeight: FontWeight.w800, color: Colors.white)),
        Text(frase,
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(fontSize: 14, color: Colors.white70)),
        const SizedBox(height: 22),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < total; i++)
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: Duration(milliseconds: 500 + i * 300),
              curve: Curves.elasticOut,
              builder: (_, v, child) =>
                  Transform.scale(scale: v.clamp(0.0, 1.5), child: child),
              child: Icon(
                Icons.star_rounded,
                size: 56,
                color: _perguntas[i]['acertou'] == true
                    ? AppColors.amarelo
                    : Colors.white24,
              ),
            ),
        ]),
        const SizedBox(height: 4),
        Text('$acertos de $total certas',
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
                fontSize: 13, color: Colors.white70, fontWeight: FontWeight.w600)),
        const SizedBox(height: 22),
        if (_pontos > 0)
          _CartaoVidro(
            child: Column(children: [
              TweenAnimationBuilder<int>(
                tween: IntTween(begin: 0, end: _pontos),
                duration: const Duration(milliseconds: 1100),
                curve: Curves.easeOutCubic,
                builder: (_, v, _) => Text('+$v',
                    style: GoogleFonts.poppins(
                        fontSize: 44,
                        fontWeight: FontWeight.w800,
                        color: AppColors.amarelo)),
              ),
              Text(_moeda,
                  style: GoogleFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Colors.white70)),
            ]),
          ),
        if (widget.mostrarStreak && _streak > 0) ...[
          const SizedBox(height: 12),
          _CartaoVidro(
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              AnimatedBuilder(
                animation: _bg,
                builder: (_, child) => Transform.scale(
                    scale: 1 + 0.14 * math.sin(_bg.value * math.pi * 40),
                    child: child),
                child: const Text('🔥', style: TextStyle(fontSize: 30)),
              ),
              const SizedBox(width: 10),
              Text('$_streak ${_streak == 1 ? 'dia seguido' : 'dias seguidos'}',
                  style: GoogleFonts.poppins(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: Colors.white)),
            ]),
          ),
        ],
        for (var i = 0; i < _medalhas.length; i++) ...[
          const SizedBox(height: 12),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: Duration(milliseconds: 700 + i * 250),
            curve: Curves.elasticOut,
            builder: (_, v, child) =>
                Transform.scale(scale: v.clamp(0.0, 1.2), child: child),
            child: _CartaoVidro(
              destaque: true,
              child: Row(children: [
                Text(_medalhas[i]['icone'] as String? ?? '🏅',
                    style: const TextStyle(fontSize: 36)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Nova medalha!',
                            style: GoogleFonts.poppins(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.amarelo)),
                        Text(_medalhas[i]['titulo'] as String? ?? '',
                            style: GoogleFonts.poppins(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: Colors.white)),
                        if ((_medalhas[i]['descricao'] as String?)?.isNotEmpty ??
                            false)
                          Text(_medalhas[i]['descricao'] as String,
                              style: GoogleFonts.poppins(
                                  fontSize: 12, color: Colors.white70)),
                      ]),
                ),
              ]),
            ),
          ),
        ],
        const SizedBox(height: 26),
        if (widget.rodapeFim != null)
          Text(widget.rodapeFim!,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(fontSize: 12, color: Colors.white60)),
        const SizedBox(height: 14),
        _BotaoPrincipal(texto: 'Voltar', onTap: () => Navigator.pop(context)),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Componentes
// ═══════════════════════════════════════════════════════════════════════════

/// Entrada suave (fade + subida) com atraso opcional.
class _Entrada extends StatelessWidget {
  final int atrasoMs;
  final Widget child;
  const _Entrada({required this.atrasoMs, required this.child});

  @override
  Widget build(BuildContext context) {
    final total = 450 + atrasoMs;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(atrasoMs / total, 1, curve: Curves.easeOutCubic),
      builder: (_, v, c) => Opacity(
        opacity: v.clamp(0.0, 1.0),
        child: Transform.translate(offset: Offset(0, 26 * (1 - v)), child: c),
      ),
      child: child,
    );
  }
}

class _CartaoVidro extends StatelessWidget {
  final Widget child;
  final bool destaque;
  const _CartaoVidro({required this.child, this.destaque = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: destaque ? 0.16 : 0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
            color: destaque
                ? AppColors.amarelo.withValues(alpha: 0.7)
                : Colors.white.withValues(alpha: 0.18)),
      ),
      child: child,
    );
  }
}

class _BotaoPrincipal extends StatefulWidget {
  final String texto;
  final VoidCallback onTap;
  const _BotaoPrincipal({required this.texto, required this.onTap});

  @override
  State<_BotaoPrincipal> createState() => _BotaoPrincipalState();
}

class _BotaoPrincipalState extends State<_BotaoPrincipal> {
  bool _p = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _p = true),
      onTapCancel: () => setState(() => _p = false),
      onTapUp: (_) => setState(() => _p = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _p ? 0.96 : 1,
        duration: const Duration(milliseconds: 100),
        child: Container(
          width: double.infinity,
          height: 54,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: const LinearGradient(
                colors: [AppColors.magenta, AppColors.laranja]),
            boxShadow: [
              BoxShadow(
                  color: AppColors.magenta.withValues(alpha: 0.45),
                  blurRadius: 18,
                  offset: const Offset(0, 6)),
            ],
          ),
          child: Text(widget.texto,
              style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: Colors.white)),
        ),
      ),
    );
  }
}

enum _EstadoOpcao { neutra, selecionada, certa, errada, apagada }

class _Opcao extends StatefulWidget {
  final String texto;
  final String? rotulo; // A, B, C...
  final IconData? icone; // verdade/mito
  final _EstadoOpcao estado;
  final VoidCallback? onTap;
  const _Opcao({
    required this.texto,
    required this.estado,
    this.rotulo,
    this.icone,
    this.onTap,
  });

  @override
  State<_Opcao> createState() => _OpcaoState();
}

class _OpcaoState extends State<_Opcao> {
  bool _p = false;

  @override
  Widget build(BuildContext context) {
    final e = widget.estado;
    final certa = e == _EstadoOpcao.certa;
    final errada = e == _EstadoOpcao.errada;

    Widget card = AnimatedContainer(
      duration: const Duration(milliseconds: 280),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        gradient: certa
            ? const LinearGradient(colors: [Color(0xFF16A34A), Color(0xFF22C55E)])
            : errada
                ? const LinearGradient(
                    colors: [Color(0xFFDC2626), Color(0xFFEF4444)])
                : null,
        color: (certa || errada)
            ? null
            : Colors.white.withValues(
                alpha: e == _EstadoOpcao.selecionada ? 0.24 : 0.10),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: certa
              ? const Color(0xFF86EFAC)
              : errada
                  ? const Color(0xFFFCA5A5)
                  : Colors.white.withValues(
                      alpha: e == _EstadoOpcao.selecionada ? 0.9 : 0.25),
          width: 1.6,
        ),
      ),
      child: Row(children: [
        Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: (certa || errada)
                ? Colors.white.withValues(alpha: 0.25)
                : Colors.white.withValues(alpha: 0.16),
          ),
          child: widget.icone != null
              ? Icon(widget.icone, color: Colors.white, size: 22)
              : Text(widget.rotulo ?? '',
                  style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w800, color: Colors.white)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(widget.texto,
              style: GoogleFonts.poppins(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: Colors.white)),
        ),
        if (certa || errada)
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 600),
            curve: Curves.elasticOut,
            builder: (_, v, child) =>
                Transform.scale(scale: v.clamp(0.0, 1.3), child: child),
            child: Icon(certa ? Icons.check_circle_rounded : Icons.cancel_rounded,
                color: Colors.white, size: 28),
          ),
        if (e == _EstadoOpcao.selecionada)
          const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                  strokeWidth: 2.4, color: Colors.white)),
      ]),
    );

    if (errada) {
      card = TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 520),
        builder: (_, v, child) => Transform.translate(
            offset: Offset(math.sin(v * math.pi * 7) * 11 * (1 - v), 0),
            child: child),
        child: card,
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AnimatedOpacity(
        opacity: e == _EstadoOpcao.apagada ? 0.4 : 1,
        duration: const Duration(milliseconds: 280),
        child: GestureDetector(
          onTapDown: widget.onTap == null ? null : (_) => setState(() => _p = true),
          onTapCancel: () => setState(() => _p = false),
          onTapUp: (_) => setState(() => _p = false),
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _p ? 0.97 : 1,
            duration: const Duration(milliseconds: 100),
            child: card,
          ),
        ),
      ),
    );
  }
}

/// "+N Polecoin" subindo e sumindo.
class _PontosFlutuantes extends StatelessWidget {
  final String texto;
  const _PontosFlutuantes({super.key, required this.texto});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 1500),
      builder: (_, v, _) {
        final entrada = Curves.easeOutBack.transform((v * 3).clamp(0.0, 1.0));
        final opacidade = v < 0.6 ? 1.0 : (1 - (v - 0.6) / 0.4).clamp(0.0, 1.0);
        return Align(
          alignment: const Alignment(0, 0.15),
          child: Opacity(
            opacity: opacidade,
            child: Transform.translate(
              offset: Offset(0, -110 * v),
              child: Transform.scale(
                scale: 0.6 + 0.5 * entrada,
                child: Text(texto,
                    style: GoogleFonts.poppins(
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      color: AppColors.amarelo,
                      shadows: const [
                        Shadow(color: Colors.black54, blurRadius: 12),
                      ],
                    )),
              ),
            ),
          ),
        );
      },
    );
  }
}

// ─── Fundo animado (bolhas subindo + brilhos) ───────────────────────────────

class _FundoAnimado extends StatelessWidget {
  final Animation<double> anim;
  const _FundoAnimado({required this.anim});

  static final _bolhas = () {
    final r = math.Random(7);
    return List.generate(
        22,
        (_) => (
              x: r.nextDouble(),
              tam: 4 + r.nextDouble() * 14,
              vel: 1 + r.nextInt(3), // inteiro: o loop de 20 s fecha sem pulo
              fase: r.nextDouble(),
              alpha: 0.05 + r.nextDouble() * 0.12,
            ));
  }();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_fundoTopo, _fundoMeio, _fundoBase],
        ),
      ),
      child: CustomPaint(
        painter: _BolhasPainter(anim, _bolhas),
        size: Size.infinite,
      ),
    );
  }
}

class _BolhasPainter extends CustomPainter {
  final Animation<double> anim;
  final List<({double x, double tam, int vel, double fase, double alpha})> bolhas;
  _BolhasPainter(this.anim, this.bolhas) : super(repaint: anim);

  @override
  void paint(Canvas canvas, Size size) {
    // Brilhos fixos nos cantos.
    canvas.drawCircle(
      Offset(size.width * 0.9, size.height * 0.12),
      size.width * 0.55,
      Paint()
        ..shader = RadialGradient(colors: [
          AppColors.magenta.withValues(alpha: 0.28),
          Colors.transparent,
        ]).createShader(Rect.fromCircle(
            center: Offset(size.width * 0.9, size.height * 0.12),
            radius: size.width * 0.55)),
    );
    canvas.drawCircle(
      Offset(size.width * 0.05, size.height * 0.95),
      size.width * 0.6,
      Paint()
        ..shader = RadialGradient(colors: [
          AppColors.laranja.withValues(alpha: 0.22),
          Colors.transparent,
        ]).createShader(Rect.fromCircle(
            center: Offset(size.width * 0.05, size.height * 0.95),
            radius: size.width * 0.6)),
    );

    final t = anim.value * 20; // segundos decorridos no ciclo
    for (final b in bolhas) {
      final p = ((t * b.vel / 20) * 3 + b.fase) % 1.0; // 0 = base, 1 = topo
      final y = size.height * (1.05 - p * 1.15);
      final x = size.width * b.x + math.sin((p + b.fase) * math.pi * 4) * 18;
      final fade = math.sin(p * math.pi); // some nas pontas
      canvas.drawCircle(Offset(x, y), b.tam,
          Paint()..color = Colors.white.withValues(alpha: b.alpha * fade));
    }
  }

  @override
  bool shouldRepaint(covariant _BolhasPainter old) => false;
}

// ─── Confete ────────────────────────────────────────────────────────────────

class _Confete extends StatefulWidget {
  const _Confete({super.key});

  @override
  State<_Confete> createState() => _ConfeteState();
}

typedef _Particula = ({
  double vx,
  double vy,
  double rot,
  double vr,
  Color cor,
  double tam,
});

class _ConfeteState extends State<_Confete>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2400))
    ..forward();
  late final List<_Particula> _ps;

  static const _cores = [
    AppColors.magenta,
    AppColors.laranja,
    AppColors.amarelo,
    Color(0xFF22C55E),
    Color(0xFF38BDF8),
    Colors.white,
  ];

  @override
  void initState() {
    super.initState();
    final r = math.Random();
    _ps = List.generate(
        70,
        (_) => (
              vx: (r.nextDouble() - 0.5) * 1.5,
              vy: -(0.55 + r.nextDouble() * 0.95),
              rot: r.nextDouble() * math.pi * 2,
              vr: (r.nextDouble() - 0.5) * 16,
              cor: _cores[r.nextInt(_cores.length)],
              tam: 6 + r.nextDouble() * 7,
            ));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _ConfetePainter(_c, _ps),
      size: Size.infinite,
    );
  }
}

class _ConfetePainter extends CustomPainter {
  final Animation<double> anim;
  final List<_Particula> ps;
  _ConfetePainter(this.anim, this.ps) : super(repaint: anim);

  @override
  void paint(Canvas canvas, Size size) {
    final t = anim.value;
    final fade = t < 0.7 ? 1.0 : (1 - (t - 0.7) / 0.3).clamp(0.0, 1.0);
    for (final p in ps) {
      final x = (0.5 + p.vx * t) * size.width;
      final y = (0.55 + p.vy * t + 1.7 * t * t) * size.height;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.rot + p.vr * t);
      canvas.drawRect(
        Rect.fromCenter(center: Offset.zero, width: p.tam, height: p.tam * 0.55),
        Paint()..color = p.cor.withValues(alpha: fade),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfetePainter old) => false;
}
