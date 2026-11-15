import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/app_theme.dart';
import '../../core/pontos_bus.dart';
import '../../services/api_service.dart';
import '../play_pole/play_pole_visual.dart';

/// Nome da moeda do programa de pontos — trocar aqui muda em toda a tela.
const nomeMoeda = 'Polecoin';

class GamificacaoScreen extends StatefulWidget {
  const GamificacaoScreen({super.key});

  @override
  State<GamificacaoScreen> createState() => _GamificacaoScreenState();
}

class _GamificacaoScreenState extends State<GamificacaoScreen> {
  final _api = ApiService();
  bool _loading = true;
  List<Map<String, dynamic>> _acoes = [];
  List<Map<String, dynamic>> _ranking = [];
  Map<String, dynamic>? _meta;
  int _meusPontos = 0;
  int? _minhaPosicao;
  int? _totalFilial;

  @override
  void initState() {
    super.initState();
    _carregar();
    PontosBus.versao.addListener(_recarregarSilencioso);
  }

  @override
  void dispose() {
    PontosBus.versao.removeListener(_recarregarSilencioso);
    super.dispose();
  }

  void _recarregarSilencioso() => _carregar(silencioso: true);

  Future<void> _carregar({bool silencioso = false}) async {
    if (!silencioso) setState(() => _loading = true);
    try {
      final acoes = await _api.listarPontosConfig();
      final ranking = await _api.buscarRankingPontosDaMinhaFilial();
      final meta = await _api.buscarMetaPontos();
      final pontos = await _api.buscarMeusPontos();
      int? minhaPosicao;
      int? totalFilial;
      final filial = _api.colaboradorAtual?.filialEfetiva;
      if (filial != null && filial.isNotEmpty) {
        try {
          final r = await _api.buscarMinhaPosicaoRanking(
              branch: filial, meusPontos: pontos);
          minhaPosicao = r.posicao;
          totalFilial = r.totalFilial;
        } catch (_) {}
      }
      if (mounted) {
        setState(() {
          _minhaPosicao = minhaPosicao;
          _totalFilial = totalFilial;
          _acoes = acoes;
          _ranking = ranking;
          _meta = meta;
          _meusPontos = pontos;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final metaPontos = _meta?['meta_pontos'] as int? ?? 0;
    final recompensa = _meta?['descricao_recompensa'] as String? ?? 'recompensa';
    final progresso =
        metaPontos > 0 ? (_meusPontos / metaPontos).clamp(0.0, 1.0) : 0.0;
    final faltam = (metaPontos - _meusPontos).clamp(0, metaPontos);

    return Scaffold(
      backgroundColor: PlayPoleCores.topo,
      body: Stack(
        children: [
          const Positioned.fill(child: FundoPlayPole()),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 24, 0),
                  child: Row(children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.arrow_back_ios_new,
                          color: Colors.white, size: 18),
                    ),
                    Text('Meus $nomeMoeda',
                        style: GoogleFonts.poppins(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: Colors.white)),
                  ]),
                ),
                Expanded(
                  child: _loading
                      ? const Center(
                          child: CircularProgressIndicator(color: Colors.white))
                      : RefreshIndicator(
                          onRefresh: _carregar,
                          color: AppColors.magenta,
                          child: ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                            children: [
                              EntradaPlayPole(
                                  0,
                                  _CardSaldo(
                                    pontos: _meusPontos,
                                    metaPontos: metaPontos,
                                    faltam: faltam,
                                    progresso: progresso,
                                    recompensa: recompensa,
                                  )),
                              if (_minhaPosicao != null && _totalFilial != null) ...[
                                const SizedBox(height: 16),
                                EntradaPlayPole(
                                    80,
                                    _CardMinhaPosicao(
                                      posicao: _minhaPosicao!,
                                      total: _totalFilial!,
                                      pontos: _meusPontos,
                                    )),
                              ],
                              const SizedBox(height: 28),
                              EntradaPlayPole(
                                  140,
                                  _titulo('Como ganhar $nomeMoeda',
                                      'Cada ação vale pontos')),
                              const SizedBox(height: 12),
                              for (var i = 0; i < _acoes.length; i++)
                                EntradaPlayPole(
                                    180 + i * 40, _AcaoTile(acao: _acoes[i])),
                              const SizedBox(height: 28),
                              EntradaPlayPole(
                                  220,
                                  _titulo('Ranking da minha filial',
                                      'Só quem é da sua filial')),
                              const SizedBox(height: 12),
                              if (_ranking.isEmpty)
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 24),
                                  child: Center(
                                    child: Text('Ninguém pontuou ainda por aqui.',
                                        style: GoogleFonts.poppins(
                                            fontSize: 13, color: Colors.white60)),
                                  ),
                                )
                              else
                                for (final e in _ranking.asMap().entries)
                                  EntradaPlayPole(
                                      260 + (e.key.clamp(0, 10)) * 40,
                                      _RankingTile(
                                        posicao: e.key + 1,
                                        nome: e.value['nome'] as String? ?? '',
                                        pontos: e.value['total_pontos'] as int? ?? 0,
                                        souEu: e.value['colaborador_id'] ==
                                            _api.colaboradorAtual?.id,
                                      )),
                            ],
                          ),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _titulo(String t, String sub) {
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Text(t,
          style: GoogleFonts.poppins(
              fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white)),
      const SizedBox(width: 10),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: Text(sub,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(fontSize: 11.5, color: Colors.white54)),
        ),
      ),
    ]);
  }
}

class _CardSaldo extends StatelessWidget {
  final int pontos;
  final int metaPontos;
  final int faltam;
  final double progresso;
  final String recompensa;
  const _CardSaldo({
    required this.pontos,
    required this.metaPontos,
    required this.faltam,
    required this.progresso,
    required this.recompensa,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.amarelo.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            const Text('🪙', style: TextStyle(fontSize: 38)),
            const SizedBox(width: 12),
            TweenAnimationBuilder<int>(
              tween: IntTween(begin: 0, end: pontos),
              duration: const Duration(milliseconds: 1000),
              curve: Curves.easeOutCubic,
              builder: (_, v, _) => Text('$v',
                  style: GoogleFonts.poppins(
                      fontSize: 38,
                      height: 1.1,
                      fontWeight: FontWeight.w800,
                      color: AppColors.amarelo)),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Text(nomeMoeda,
                  style: GoogleFonts.poppins(fontSize: 14, color: Colors.white60)),
            ),
          ]),
          if (metaPontos > 0) ...[
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: progresso),
                duration: const Duration(milliseconds: 1000),
                curve: Curves.easeOutCubic,
                builder: (_, v, _) => LinearProgressIndicator(
                  value: v,
                  minHeight: 12,
                  backgroundColor: Colors.white24,
                  color: AppColors.amarelo,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              faltam > 0
                  ? 'Faltam $faltam $nomeMoeda para o RH te chamar pro $recompensa'
                  : '🎁 Você bateu a meta! O RH vai entrar em contato sobre o $recompensa',
              style: GoogleFonts.poppins(fontSize: 12, color: Colors.white70),
            ),
          ],
        ],
      ),
    );
  }
}

class _AcaoTile extends StatelessWidget {
  final Map<String, dynamic> acao;
  const _AcaoTile({required this.acao});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Row(children: [
        Expanded(
          child: Text(acao['rotulo'] as String? ?? '',
              style: GoogleFonts.poppins(
                  fontSize: 13, fontWeight: FontWeight.w500, color: Colors.white)),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.amarelo.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text('+${acao['pontos']}',
              style: GoogleFonts.poppins(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.amarelo)),
        ),
      ]),
    );
  }
}

String? _emojiPosicao(int posicao) => switch (posicao) {
      1 => '🥇',
      2 => '🥈',
      3 => '🥉',
      _ => null,
    };

class _RankingTile extends StatelessWidget {
  final int posicao;
  final String nome;
  final int pontos;
  final bool souEu;
  const _RankingTile({
    required this.posicao,
    required this.nome,
    required this.pontos,
    required this.souEu,
  });

  @override
  Widget build(BuildContext context) {
    final emoji = _emojiPosicao(posicao);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: souEu ? 0.18 : 0.09),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: souEu
                ? AppColors.amarelo
                : Colors.white.withValues(alpha: 0.14),
            width: souEu ? 1.5 : 1),
      ),
      child: Row(children: [
        SizedBox(
          width: 32,
          child: emoji != null
              ? Text(emoji, style: const TextStyle(fontSize: 20))
              : Text('$posicao',
                  style: GoogleFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Colors.white54)),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(souEu ? '$nome (você)' : nome,
              style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: souEu ? FontWeight.w700 : FontWeight.w500,
                  color: Colors.white),
              maxLines: 1,
              overflow: TextOverflow.ellipsis),
        ),
        Text('$pontos pts',
            style: GoogleFonts.poppins(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: AppColors.amarelo)),
      ]),
    );
  }
}

/// Card fixo com a posição do colaborador no ranking da filial — sempre
/// visível, mesmo quando ele não aparece na lista abaixo.
class _CardMinhaPosicao extends StatelessWidget {
  final int posicao;
  final int total;
  final int pontos;
  const _CardMinhaPosicao({
    required this.posicao,
    required this.total,
    required this.pontos,
  });

  @override
  Widget build(BuildContext context) {
    final emoji = _emojiPosicao(posicao);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.magenta, AppColors.laranja],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.magenta.withValues(alpha: 0.4),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(children: [
        Container(
          width: 56,
          height: 56,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.22),
            shape: BoxShape.circle,
          ),
          child: emoji != null
              ? Text(emoji, style: const TextStyle(fontSize: 30))
              : Text('$posicaoº',
                  style: GoogleFonts.poppins(
                      fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white)),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Sua posição no ranking',
                  style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: Colors.white.withValues(alpha: 0.9))),
              const SizedBox(height: 2),
              Text('$posicaoº lugar de $total na filial',
                  style: GoogleFonts.poppins(
                      fontSize: 17, fontWeight: FontWeight.w800, color: Colors.white)),
            ],
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text('$pontos',
                style: GoogleFonts.poppins(
                    fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white)),
            Text(nomeMoeda,
                style: GoogleFonts.poppins(
                    fontSize: 11, color: Colors.white.withValues(alpha: 0.9))),
          ],
        ),
      ]),
    );
  }
}
