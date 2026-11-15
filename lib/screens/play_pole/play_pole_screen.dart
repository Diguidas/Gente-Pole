import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/app_theme.dart';
import '../../core/nome_foto.dart';
import '../../core/pontos_bus.dart';
import '../../services/api_service.dart';
import '../gamificacao/gamificacao_screen.dart';
import 'desafio_diario_screen.dart';
import 'memoria_produtos_screen.dart';
import 'trilha_screen.dart';

const _fundoTopo = Color(0xFF14102B);
const _fundoMeio = Color(0xFF2D1B69);
const _fundoBase = Color(0xFF6A1B6E);

/// Aba "Play Pole": a central de aprendizado e jogos. Visual escuro de jogo,
/// com o desafio do dia em destaque, sequência, trilhas, jogos e medalhas.
class PlayPoleScreen extends StatefulWidget {
  const PlayPoleScreen({super.key});

  @override
  State<PlayPoleScreen> createState() => _PlayPoleScreenState();
}

class _PlayPoleScreenState extends State<PlayPoleScreen>
    with SingleTickerProviderStateMixin {
  final _api = ApiService();
  // Relógio de 20 s em loop: bolhas do fundo, chama e brilho do cartão.
  late final AnimationController _anim =
      AnimationController(vsync: this, duration: const Duration(seconds: 20))
        ..repeat();

  Map<String, dynamic> _resumo = {};
  List<Map<String, dynamic>> _trilhas = [];
  int _saldo = 0;
  // Polecoin: meta do vaúcher, posição no ranking da filial e interruptor geral.
  Map<String, dynamic>? _meta;
  int? _posicao;
  int? _totalFilial;
  // O Play Pole NÃO segue o interruptor geral do Polecoin: sempre funciona
  // e sempre mostra saldo/meta/posição.
  static const _moedaAtiva = true;

  int get _streak => _resumo['streak'] as int? ?? 0;
  int get _maiorStreak => _resumo['maior_streak'] as int? ?? 0;
  bool get _feitoHoje => _resumo['desafio_hoje_concluido'] == true;
  List<Map<String, dynamic>> get _medalhas => List<Map<String, dynamic>>.from(
      (_resumo['medalhas'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e)));

  @override
  void initState() {
    super.initState();
    _carregar();
    PontosBus.versao.addListener(_carregar);
  }

  @override
  void dispose() {
    PontosBus.versao.removeListener(_carregar);
    _anim.dispose();
    super.dispose();
  }

  Future<void> _carregar() async {
    // Cada bloco falha sozinho: sem a migration, a tela ainda abre.
    final resumo = await _api.buscarResumoPlayPole().catchError((_) => <String, dynamic>{});
    final trilhas = await _api
        .buscarTrilhasPlayPole()
        .catchError((_) => <Map<String, dynamic>>[]);
    final saldo = await _api.buscarMeusPontos().catchError((_) => 0);
    final meta = await _api.buscarMetaPontos().catchError((_) => null);
    int? posicao;
    int? totalFilial;
    final filial = _api.colaboradorAtual?.filialEfetiva;
    if (filial != null && filial.isNotEmpty) {
      try {
        final r = await _api.buscarMinhaPosicaoRanking(
            branch: filial, meusPontos: saldo);
        posicao = r.posicao;
        totalFilial = r.totalFilial;
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _resumo = resumo;
      _trilhas = trilhas;
      _saldo = saldo;
      _meta = meta;
      _posicao = posicao;
      _totalFilial = totalFilial;
    });
  }

  Future<void> _abrirPolecoin() async {
    await Navigator.push(context,
        MaterialPageRoute(builder: (_) => const GamificacaoScreen()));
    _carregar();
  }

  Future<void> _abrirDesafio() async {
    await Navigator.push(context,
        MaterialPageRoute(builder: (_) => const DesafioDiarioScreen()));
    _carregar();
  }

  Future<void> _abrirTrilha(Map<String, dynamic> t) async {
    await Navigator.push(context,
        MaterialPageRoute(builder: (_) => TrilhaScreen(trilha: t)));
    _carregar();
  }

  Future<void> _abrirMemoria() async {
    await Navigator.push(context,
        MaterialPageRoute(builder: (_) => const MemoriaProdutosScreen()));
    _carregar();
  }

  void _emBreve(String o) {
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$o chega em breve no Play Pole!')));
  }

  void _mostrarMedalha(Map<String, dynamic> m) {
    final ganha = m['conquistada'] == true;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
        decoration: const BoxDecoration(
          color: _fundoMeio,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Opacity(
            opacity: ganha ? 1 : 0.35,
            child: Text(m['icone'] as String? ?? '🏅',
                style: const TextStyle(fontSize: 64)),
          ),
          const SizedBox(height: 8),
          Text(m['titulo'] as String? ?? '',
              style: GoogleFonts.poppins(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: Colors.white)),
          const SizedBox(height: 4),
          Text(m['descricao'] as String? ?? '',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(fontSize: 13, color: Colors.white70)),
          const SizedBox(height: 12),
          Text(ganha ? '✅ Conquistada' : '🔒 Ainda não conquistada',
              style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: ganha ? AppColors.amarelo : Colors.white54)),
        ]),
      ),
    );
  }

  // ─── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final colab = _api.colaboradorAtual;
    final nome = colab == null ? '' : nomeCurto(colab.nome, colab.apelido);
    final medalhas = _medalhas;
    final ganhas = medalhas.where((m) => m['conquistada'] == true).length;

    return Scaffold(
      backgroundColor: _fundoTopo,
      body: Stack(
        children: [
          Positioned.fill(child: _Fundo(anim: _anim)),
          SafeArea(
            bottom: false,
            child: RefreshIndicator(
              onRefresh: _carregar,
              color: AppColors.magenta,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 110),
                children: [
                  _Entrada(0, _cabecalho(nome)),
                  const SizedBox(height: 22),
                  _Entrada(80, _heroDesafio()),
                  const SizedBox(height: 16),
                  _Entrada(
                    160,
                    Row(children: [
                      Expanded(
                          child: _Stat(
                              emoji: '🔥',
                              valor: '$_streak',
                              rotulo: 'Sequência')),
                      const SizedBox(width: 10),
                      Expanded(
                          child: _Stat(
                              emoji: '🏅',
                              valor: medalhas.isEmpty
                                  ? '0'
                                  : '$ganhas/${medalhas.length}',
                              rotulo: 'Medalhas')),
                      const SizedBox(width: 10),
                      Expanded(
                          child: _Stat(
                              emoji: '👑',
                              valor: '$_maiorStreak',
                              rotulo: 'Recorde')),
                    ]),
                  ),
                  if (_moedaAtiva) ...[
                    const SizedBox(height: 16),
                    _Entrada(200, _carteira()),
                  ],
                  if (_trilhas.isNotEmpty) ...[
                    const SizedBox(height: 28),
                    _Entrada(240, _titulo('Trilhas', 'Aprenda em lições curtas')),
                    const SizedBox(height: 12),
                    _Entrada(300, _carrosselTrilhas()),
                  ],
                  const SizedBox(height: 28),
                  _Entrada(360, _titulo('Jogos',
                      _moedaAtiva ? 'Diversão que vale Polecoin' : 'Diversão e competição')),
                  const SizedBox(height: 12),
                  _Entrada(420, _cartaoJogo()),
                  const SizedBox(height: 12),
                  _Entrada(480, _cartaoMemoria()),
                  if (medalhas.isNotEmpty) ...[
                    const SizedBox(height: 28),
                    _Entrada(480, _titulo('Medalhas', 'Toque para ver como ganhar')),
                    const SizedBox(height: 12),
                    _Entrada(540, _prateleiraMedalhas(medalhas)),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _cabecalho(String nome) {
    return Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(nome.isEmpty ? 'Bem-vindo(a) ao' : 'Fala, $nome! 👋',
              style: GoogleFonts.poppins(fontSize: 13, color: Colors.white70)),
          ShaderMask(
            shaderCallback: (r) => const LinearGradient(
                    colors: [Colors.white, Color(0xFFFFD0EC)])
                .createShader(r),
            child: Text('Play Pole',
                style: GoogleFonts.poppins(
                    fontSize: 32,
                    height: 1.1,
                    fontWeight: FontWeight.w800,
                    color: Colors.white)),
          ),
        ]),
      ),
      if (_moedaAtiva)
        GestureDetector(
          onTap: _abrirPolecoin,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Text('🪙', style: TextStyle(fontSize: 18)),
              const SizedBox(width: 6),
              Text('$_saldo',
                  style: GoogleFonts.poppins(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.amarelo)),
            ]),
          ),
        ),
    ]);
  }

  Widget _heroDesafio() {
    return GestureDetector(
      onTap: _abrirDesafio,
      child: AnimatedBuilder(
        animation: _anim,
        builder: (_, child) {
          final brilho = 0.35 + 0.15 * math.sin(_anim.value * math.pi * 40);
          return Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: _feitoHoje
                    ? const [Color(0xFF16A34A), Color(0xFF0D9488)]
                    : const [AppColors.magenta, AppColors.laranja],
              ),
              boxShadow: [
                BoxShadow(
                    color: (_feitoHoje ? const Color(0xFF16A34A) : AppColors.magenta)
                        .withValues(alpha: brilho),
                    blurRadius: 32,
                    spreadRadius: 1,
                    offset: const Offset(0, 10)),
              ],
            ),
            child: child,
          );
        },
        child: Stack(children: [
          // Emoji gigante de marca d'água.
          Positioned(
            right: -10,
            bottom: -18,
            child: Opacity(
              opacity: 0.22,
              child: Text(_feitoHoje ? '🏆' : '🧠',
                  style: const TextStyle(fontSize: 130)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(22),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(_feitoHoje ? 'CONCLUÍDO HOJE' : 'DESAFIO DO DIA',
                    style: GoogleFonts.poppins(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1,
                        color: Colors.white)),
              ),
              const SizedBox(height: 12),
              Text(
                  _feitoHoje
                      ? 'Missão cumprida! 🎉'
                      : '3 perguntas.\nUm dia de cada vez.',
                  style: GoogleFonts.poppins(
                      fontSize: 24,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                      color: Colors.white)),
              const SizedBox(height: 8),
              Text(
                  _feitoHoje
                      ? 'Volte amanhã para manter a sequência.'
                      : (_streak > 0
                          ? 'Responda hoje e chegue a ${_streak + 1} ${_streak + 1 == 1 ? 'dia' : 'dias'} seguidos 🔥'
                          : 'Responda e comece sua sequência 🔥'),
                  style: GoogleFonts.poppins(
                      fontSize: 13, color: Colors.white.withValues(alpha: 0.9))),
              const SizedBox(height: 18),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(_feitoHoje ? 'Rever resultado' : 'Jogar agora',
                      style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: _feitoHoje
                              ? const Color(0xFF15803D)
                              : AppColors.magenta)),
                  const SizedBox(width: 6),
                  Icon(Icons.arrow_forward_rounded,
                      size: 18,
                      color: _feitoHoje
                          ? const Color(0xFF15803D)
                          : AppColors.magenta),
                ]),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  /// Carteira Polecoin: saldo, progresso até o vaúcher e posição na filial.
  Widget _carteira() {
    final metaPontos = _meta?['meta_pontos'] as int? ?? 0;
    final recompensa = _meta?['descricao_recompensa'] as String? ?? 'recompensa';
    final prog = metaPontos > 0 ? (_saldo / metaPontos).clamp(0.0, 1.0) : 0.0;
    final faltam = (metaPontos - _saldo).clamp(0, metaPontos);
    return GestureDetector(
      onTap: _abrirPolecoin,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppColors.amarelo.withValues(alpha: 0.5)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Text('🪙', style: TextStyle(fontSize: 30)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Meus Polecoin',
                    style: GoogleFonts.poppins(fontSize: 12, color: Colors.white60)),
                TweenAnimationBuilder<int>(
                  tween: IntTween(begin: 0, end: _saldo),
                  duration: const Duration(milliseconds: 900),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, _) => Text('$v',
                      style: GoogleFonts.poppins(
                          fontSize: 28,
                          height: 1.1,
                          fontWeight: FontWeight.w800,
                          color: AppColors.amarelo)),
                ),
              ]),
            ),
            if (_posicao != null && _totalFilial != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(children: [
                  Text('#$_posicao',
                      style: GoogleFonts.poppins(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: Colors.white)),
                  Text('de $_totalFilial na filial',
                      style: GoogleFonts.poppins(fontSize: 9.5, color: Colors.white60)),
                ]),
              ),
          ]),
          if (metaPontos > 0) ...[
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: prog),
                duration: const Duration(milliseconds: 900),
                curve: Curves.easeOutCubic,
                builder: (_, v, _) => LinearProgressIndicator(
                  value: v,
                  minHeight: 10,
                  backgroundColor: Colors.white24,
                  color: AppColors.amarelo,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
                faltam == 0
                    ? '🎁 Meta batida! O RH entra em contato: $recompensa'
                    : 'Faltam $faltam para: $recompensa',
                style: GoogleFonts.poppins(fontSize: 11.5, color: Colors.white70)),
          ],
          const SizedBox(height: 10),
          Row(children: [
            Text('Ranking e como ganhar',
                style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.amarelo)),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right_rounded,
                color: AppColors.amarelo, size: 18),
          ]),
        ]),
      ),
    );
  }

  Widget _titulo(String t, String sub) {
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Text(t,
          style: GoogleFonts.poppins(
              fontSize: 19, fontWeight: FontWeight.w800, color: Colors.white)),
      const SizedBox(width: 10),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: Text(sub,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(fontSize: 12, color: Colors.white54)),
        ),
      ),
    ]);
  }

  Widget _carrosselTrilhas() {
    return SizedBox(
      height: 150,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: _trilhas.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (_, i) {
          final t = _trilhas[i];
          final total = (t['total'] as num?)?.toInt() ?? 0;
          final feitas = (t['respondidas'] as num?)?.toInt() ?? 0;
          final concluida = t['concluida'] == true;
          final prog = total == 0 ? 0.0 : (feitas / total).clamp(0.0, 1.0);
          final cor = _corCategoria(t['categoria'] as String?);
          // "Em breve" = ainda sem conteúdo publicado; "bloqueada" = exige
          // concluir outra trilha antes.
          final emBreve = t['status'] == 'em_breve';
          final bloqueada = !emBreve && t['bloqueada'] == true;
          final trancada = emBreve || bloqueada;
          final exige = t['exige_titulo'] as String? ?? 'a trilha anterior';
          return GestureDetector(
            onTap: () {
              if (emBreve) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text('A trilha "${t['titulo']}" chega em breve!')));
              } else if (bloqueada) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text('Conclua a trilha "$exige" para liberar esta.')));
              } else {
                _abrirTrilha(t);
              }
            },
            child: Container(
              width: 168,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                color: Colors.white.withValues(alpha: trancada ? 0.05 : 0.10),
                border: Border.all(
                    color: trancada
                        ? Colors.white.withValues(alpha: 0.18)
                        : cor.withValues(alpha: 0.7),
                    width: 1.4),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Opacity(
                    opacity: trancada ? 0.45 : 1,
                    child: Text(t['icone'] as String? ?? '📘',
                        style: const TextStyle(fontSize: 30)),
                  ),
                  const Spacer(),
                  if (trancada)
                    const Icon(Icons.lock_rounded, color: Colors.white54, size: 22)
                  else if (concluida)
                    const Icon(Icons.verified_rounded,
                        color: AppColors.amarelo, size: 22),
                ]),
                const Spacer(),
                Text(t['titulo'] as String? ?? '',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                        fontSize: 14,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                        color: trancada ? Colors.white54 : Colors.white)),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: trancada ? 0 : prog,
                    minHeight: 6,
                    backgroundColor: Colors.white24,
                    color: cor,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                    emBreve
                        ? 'Em breve'
                        : bloqueada
                            ? 'Conclua: $exige'
                            : (total == 0
                                ? 'Sem perguntas ainda'
                                : '$feitas de $total perguntas'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                        fontSize: 10.5,
                        fontWeight: trancada ? FontWeight.w600 : FontWeight.w400,
                        color: trancada ? Colors.white54 : Colors.white60)),
              ]),
            ),
          );
        },
      ),
    );
  }

  Color _corCategoria(String? c) {
    switch (c) {
      case 'marca':
        return AppColors.laranja;
      case 'seguranca':
        return const Color(0xFF38BDF8);
      default:
        return AppColors.magenta;
    }
  }

  Widget _cartaoMemoria() {
    return GestureDetector(
      onTap: _abrirMemoria,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: LinearGradient(colors: [
            AppColors.magenta.withValues(alpha: 0.95),
            const Color(0xFF6A1B6E),
          ]),
        ),
        child: Row(children: [
          const Text('🛍️', style: TextStyle(fontSize: 50)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Memória Pole',
                  style: GoogleFonts.poppins(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: Colors.white)),
              Text('Ache os pares dos produtos da Lojinha',
                  style: GoogleFonts.poppins(
                      fontSize: 12, color: Colors.white.withValues(alpha: 0.92))),
            ]),
          ),
          const Icon(Icons.play_circle_fill_rounded,
              color: Colors.white, size: 34),
        ]),
      ),
    );
  }

  Widget _cartaoJogo() {
    final recorde = _resumo['recorde_galinha'] as int? ?? 0;
    return GestureDetector(
      onTap: () => _emBreve('A Galinha em Fuga'),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: LinearGradient(colors: [
            AppColors.amarelo.withValues(alpha: 0.9),
            AppColors.laranja.withValues(alpha: 0.9),
          ]),
        ),
        child: Row(children: [
          AnimatedBuilder(
            animation: _anim,
            builder: (_, child) => Transform.translate(
                offset: Offset(0, -5 * math.sin(_anim.value * math.pi * 60).abs()),
                child: child),
            child: const Text('🐔', style: TextStyle(fontSize: 54)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Galinha em Fuga',
                  style: GoogleFonts.poppins(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: Colors.white)),
              Text(
                  recorde > 0
                      ? 'Seu recorde: $recorde 🥚'
                      : 'Pule, desvie e colete ovos dourados!',
                  style: GoogleFonts.poppins(
                      fontSize: 12, color: Colors.white.withValues(alpha: 0.92))),
            ]),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text('EM BREVE',
                style: GoogleFonts.poppins(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: Colors.white)),
          ),
        ]),
      ),
    );
  }

  Widget _prateleiraMedalhas(List<Map<String, dynamic>> medalhas) {
    return SizedBox(
      height: 96,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: medalhas.length,
        separatorBuilder: (_, _) => const SizedBox(width: 14),
        itemBuilder: (_, i) {
          final m = medalhas[i];
          final ganha = m['conquistada'] == true;
          return GestureDetector(
            onTap: () => _mostrarMedalha(m),
            child: SizedBox(
              width: 68,
              child: Column(children: [
                Container(
                  width: 62,
                  height: 62,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: ganha
                        ? const LinearGradient(
                            colors: [AppColors.amarelo, AppColors.laranja],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight)
                        : null,
                    color: ganha ? null : Colors.white.withValues(alpha: 0.08),
                    border: Border.all(
                        color: ganha
                            ? Colors.white.withValues(alpha: 0.7)
                            : Colors.white.withValues(alpha: 0.18),
                        width: 1.5),
                    boxShadow: ganha
                        ? [
                            BoxShadow(
                                color: AppColors.amarelo.withValues(alpha: 0.4),
                                blurRadius: 14)
                          ]
                        : null,
                  ),
                  child: ganha
                      ? Text(m['icone'] as String? ?? '🏅',
                          style: const TextStyle(fontSize: 28))
                      : const Icon(Icons.lock_rounded,
                          color: Colors.white38, size: 24),
                ),
                const SizedBox(height: 6),
                Text(m['titulo'] as String? ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: ganha ? Colors.white : Colors.white38)),
              ]),
            ),
          );
        },
      ),
    );
  }
}

// ─── Componentes ────────────────────────────────────────────────────────────

class _Stat extends StatelessWidget {
  final String emoji;
  final String valor;
  final String rotulo;
  const _Stat({required this.emoji, required this.valor, required this.rotulo});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Column(children: [
        Text(emoji, style: const TextStyle(fontSize: 22)),
        const SizedBox(height: 2),
        Text(valor,
            style: GoogleFonts.poppins(
                fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white)),
        Text(rotulo,
            style: GoogleFonts.poppins(fontSize: 10.5, color: Colors.white60)),
      ]),
    );
  }
}

/// Entrada suave (fade + subida) com atraso — dá o efeito de cascata.
class _Entrada extends StatelessWidget {
  final int atrasoMs;
  final Widget child;
  const _Entrada(this.atrasoMs, this.child);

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

class _Fundo extends StatelessWidget {
  final Animation<double> anim;
  const _Fundo({required this.anim});

  static final _bolhas = () {
    final r = math.Random(11);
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
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_fundoTopo, _fundoMeio, _fundoBase],
        ),
      ),
      child: CustomPaint(painter: _BolhasPainter(anim, _bolhas), size: Size.infinite),
    );
  }
}

class _BolhasPainter extends CustomPainter {
  final Animation<double> anim;
  final List<({double x, double tam, int vel, double fase, double alpha})> bolhas;
  _BolhasPainter(this.anim, this.bolhas) : super(repaint: anim);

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
      canvas.drawCircle(Offset(x, y), b.tam,
          Paint()..color = Colors.white.withValues(alpha: b.alpha * math.sin(p * math.pi)));
    }
  }

  @override
  bool shouldRepaint(covariant _BolhasPainter old) => false;
}
