import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/app_theme.dart';
import '../../services/api_service.dart';
import 'desafio_diario_screen.dart';
import 'play_pole_visual.dart';

/// Uma trilha: lista de lições. Cada lição ensina com um texto curto e depois
/// faz as perguntas sobre ele.
class TrilhaScreen extends StatefulWidget {
  final Map<String, dynamic> trilha;
  const TrilhaScreen({super.key, required this.trilha});

  @override
  State<TrilhaScreen> createState() => _TrilhaScreenState();
}

class _TrilhaScreenState extends State<TrilhaScreen> {
  final _api = ApiService();
  bool _loading = true;
  bool _erro = false;
  List<Map<String, dynamic>> _licoes = [];

  int get _trilhaId => (widget.trilha['id'] as num).toInt();

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar({bool silencioso = false}) async {
    if (!silencioso) setState(() => _loading = true);
    try {
      final l = await _api.buscarLicoesDaTrilha(_trilhaId);
      if (!mounted) return;
      setState(() {
        _licoes = l;
        _erro = false;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _erro = true;
          _loading = false;
        });
      }
    }
  }

  Future<void> _abrirLicao(Map<String, dynamic> licao) async {
    final licaoId = (licao['id'] as num).toInt();
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PlayPoleQuizScreen(
          tituloIntro: licao['titulo'] as String? ?? 'Lição',
          emojiIntro: widget.trilha['icone'] as String? ?? '📘',
          subtituloIntro: 'Leia com atenção e depois responda',
          textoLicao: licao['conteudo'] as String?,
          botaoComecar: 'Li e entendi — vamos às perguntas',
          tituloFim: 'Lição concluída!',
          aoComecar: () => _api.marcarLicaoLida(licaoId).catchError((_) {}),
          // Recarrega a lição para pegar o estado mais recente das respostas.
          carregar: () async {
            final todas = await _api.buscarLicoesDaTrilha(_trilhaId);
            final atual = todas.firstWhere(
                (l) => (l['id'] as num).toInt() == licaoId,
                orElse: () => <String, dynamic>{});
            return List<Map<String, dynamic>>.from(
                (atual['perguntas'] as List? ?? [])
                    .map((e) => Map<String, dynamic>.from(e)));
          },
          responder: _api.responderPerguntaTrilha,
        ),
      ),
    );
    _carregar(silencioso: true);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.trilha;
    final total = _licoes.fold<int>(0, (s, l) => s + ((l['total'] as num?)?.toInt() ?? 0));
    final feitas =
        _licoes.fold<int>(0, (s, l) => s + ((l['respondidas'] as num?)?.toInt() ?? 0));
    final prog = total == 0 ? 0.0 : (feitas / total).clamp(0.0, 1.0);

    return Scaffold(
      backgroundColor: PlayPoleCores.topo,
      body: Stack(
        children: [
          const Positioned.fill(child: FundoPlayPole()),
          SafeArea(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 24, 0),
                child: Row(children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back_ios_new,
                        color: Colors.white, size: 18),
                  ),
                  Text('Trilha',
                      style: GoogleFonts.poppins(
                          fontSize: 14, color: Colors.white70)),
                ]),
              ),
              Expanded(
                child: _loading
                    ? const Center(
                        child: CircularProgressIndicator(color: Colors.white))
                    : _erro
                        ? Center(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text('Não consegui carregar a trilha.',
                                      style: GoogleFonts.poppins(
                                          color: Colors.white)),
                                  const SizedBox(height: 12),
                                  ElevatedButton(
                                      onPressed: _carregar,
                                      child: const Text('Tentar de novo')),
                                ]),
                          )
                        : RefreshIndicator(
                            onRefresh: _carregar,
                            color: AppColors.magenta,
                            child: ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding:
                                  const EdgeInsets.fromLTRB(20, 4, 20, 32),
                              children: [
                                EntradaPlayPole(
                                  0,
                                  Row(children: [
                                    Text(t['icone'] as String? ?? '📘',
                                        style: const TextStyle(fontSize: 44)),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(t['titulo'] as String? ?? '',
                                                style: GoogleFonts.poppins(
                                                    fontSize: 22,
                                                    height: 1.15,
                                                    fontWeight: FontWeight.w800,
                                                    color: Colors.white)),
                                            if ((t['descricao'] as String?)
                                                    ?.isNotEmpty ??
                                                false)
                                              Text(t['descricao'] as String,
                                                  style: GoogleFonts.poppins(
                                                      fontSize: 12.5,
                                                      color: Colors.white70)),
                                          ]),
                                    ),
                                  ]),
                                ),
                                const SizedBox(height: 18),
                                EntradaPlayPole(
                                  60,
                                  Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          child: LinearProgressIndicator(
                                            value: prog,
                                            minHeight: 10,
                                            backgroundColor: Colors.white24,
                                            color: AppColors.amarelo,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                            '$feitas de $total perguntas respondidas',
                                            style: GoogleFonts.poppins(
                                                fontSize: 11.5,
                                                color: Colors.white70)),
                                      ]),
                                ),
                                const SizedBox(height: 22),
                                if (_licoes.isEmpty)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 32),
                                    child: Center(
                                      child: Text(
                                          'Ainda não há lições nesta trilha.',
                                          style: GoogleFonts.poppins(
                                              color: Colors.white70)),
                                    ),
                                  ),
                                for (var i = 0; i < _licoes.length; i++)
                                  EntradaPlayPole(
                                      120 + i * 60,
                                      _CartaoLicao(
                                        numero: i + 1,
                                        licao: _licoes[i],
                                        ultima: i == _licoes.length - 1,
                                        onTap: () => _abrirLicao(_licoes[i]),
                                      )),
                              ],
                            ),
                          ),
              ),
            ]),
          ),
        ],
      ),
    );
  }
}

class _CartaoLicao extends StatelessWidget {
  final int numero;
  final Map<String, dynamic> licao;
  final bool ultima;
  final VoidCallback onTap;
  const _CartaoLicao({
    required this.numero,
    required this.licao,
    required this.ultima,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final total = (licao['total'] as num?)?.toInt() ?? 0;
    final feitas = (licao['respondidas'] as num?)?.toInt() ?? 0;
    final acertos = (licao['acertos'] as num?)?.toInt() ?? 0;
    final concluida = total > 0 && feitas >= total;
    final emAndamento = !concluida && (feitas > 0 || licao['lida'] == true);

    final String detalhe;
    if (concluida) {
      detalhe = '$acertos de $total certas';
    } else if (emAndamento) {
      detalhe = '$feitas de $total perguntas';
    } else {
      detalhe = '$total ${total == 1 ? 'pergunta' : 'perguntas'}';
    }

    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Trilho com bolinha numerada ligando as lições.
        SizedBox(
          width: 44,
          child: Column(children: [
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: concluida
                    ? const LinearGradient(
                        colors: [Color(0xFF16A34A), Color(0xFF22C55E)])
                    : (emAndamento
                        ? const LinearGradient(
                            colors: [AppColors.magenta, AppColors.laranja])
                        : null),
                color: (concluida || emAndamento)
                    ? null
                    : Colors.white.withValues(alpha: 0.12),
                border: Border.all(
                    color: Colors.white.withValues(alpha: 0.35), width: 1.4),
              ),
              child: concluida
                  ? const Icon(Icons.check_rounded, color: Colors.white)
                  : Text('$numero',
                      style: GoogleFonts.poppins(
                          fontWeight: FontWeight.w800, color: Colors.white)),
            ),
            if (!ultima)
              Expanded(
                child: Container(
                    width: 2, color: Colors.white.withValues(alpha: 0.2)),
              ),
          ]),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: GestureDetector(
              onTap: onTap,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                      color: concluida
                          ? const Color(0xFF22C55E).withValues(alpha: 0.7)
                          : Colors.white.withValues(alpha: 0.16)),
                ),
                child: Row(children: [
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(licao['titulo'] as String? ?? '',
                              style: GoogleFonts.poppins(
                                  fontSize: 15,
                                  height: 1.25,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white)),
                          const SizedBox(height: 2),
                          Text(detalhe,
                              style: GoogleFonts.poppins(
                                  fontSize: 11.5, color: Colors.white60)),
                        ]),
                  ),
                  Icon(
                      concluida
                          ? Icons.replay_rounded
                          : Icons.play_circle_fill_rounded,
                      color: concluida ? Colors.white54 : AppColors.amarelo,
                      size: 30),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
