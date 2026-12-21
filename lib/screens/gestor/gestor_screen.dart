import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/app_theme.dart';
import '../../services/api_service.dart';
import 'vagas_gestor_screen.dart';
import 'minha_equipe_screen.dart';
import 'solicitacoes_gestor_screen.dart';
import 'facilites_gestor_screen.dart';
import 'exames_gestor_screen.dart';
import '../ferias/ferias_gestor_screen.dart';
import '../../services/api_service_custo_equipe.dart';
import 'custo_equipe_gestor_screen.dart';
import 'candidaturas_gestor_screen.dart';
import '../performance/performance_gestor_screen.dart';
import '../mapa_talentos/mapa_talentos_colab.dart';
import '../mapa_talentos/mapa_talentos_screen.dart';
import '../../core/telas_config.dart';

class GestorScreen extends StatefulWidget {
  /// true quando quem abriu é só requisitante de vaga (sem ser gestor/líder
  /// de verdade) — restringe o menu só à "Nova Vaga", ignorando o
  /// bloqueio granular de [_bloqueadas] (que é pra quem já tem acesso pleno).
  final bool apenasVagas;

  /// Telas de Gestão de Equipe liberadas por pessoa (`gestor_liberacoes`). Valem mesmo
  /// quando [apenasVagas] (quem não lidera ninguém): só essas telas aparecem.
  final Set<String> telasLiberadas;

  const GestorScreen({super.key, this.apenasVagas = false, this.telasLiberadas = const {}});

  @override
  State<GestorScreen> createState() => _GestorScreenState();
}

class _GestorScreenState extends State<GestorScreen> {
  final _api = ApiService();
  bool _loading = true;
  Set<String> _bloqueadas = {};
  bool _feriasAtiva = false;
  bool _custoEquipeAtivo = false;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    final bloqueadas = await _api.listarFuncionalidadesGestorBloqueadas();
    // Interruptor geral E líder liberado (lista, "todos" ou nível mínimo), como no painel.
    final feriasAtiva = await _api.feriasDisponivel();
    final custoAtivo = await _api.custoEquipeDisponivel();
    await MapaTalentosAcesso.instance.carregar();
    await TelasConfig.instance.garantirCarregado();
    if (!mounted) return;
    setState(() {
      _bloqueadas = bloqueadas;
      _feriasAtiva = feriasAtiva;
      _custoEquipeAtivo = custoAtivo;
      _loading = false;
    });
  }

  /// A tela aparece? Líder vê tudo que não foi bloqueado; quem só é requisitante vê Vagas;
  /// quem recebeu liberação por pessoa vê as telas liberadas (a Administração de Setor ainda bloqueia).
  bool _mostra(String id) {
    if (_bloqueadas.contains(id)) return false;
    // Desligada pelo admin (global) ou bloqueada para esta pessoa, como o _telaVisivel do web (tela ou área 'gestor').
    if (TelasConfig.instance.desligada(id) || TelasConfig.instance.desligada('gestor')) return false;
    if (!widget.apenasVagas) return true;
    return id == 'vagas_gestor' || widget.telasLiberadas.contains(id);
  }

  @override
  Widget build(BuildContext context) {
    final nome = _api.colaboradorAtual?.primeiroNome ?? 'Gestor';

    return Scaffold(
      body: Stack(
        children: [
          Container(
            height: 260,
            decoration: const BoxDecoration(
              gradient: AppColors.gradientePrincipal,
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                // ── Header ──────────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 12, 24, 0),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.arrow_back_ios_new_rounded,
                            color: Colors.white, size: 20),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Gestão de Equipe',
                              style: GoogleFonts.poppins(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Olá, $nome',
                              style: GoogleFonts.poppins(
                                color: Colors.white.withOpacity(0.85),
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // ── Corpo ────────────────────────────────────────────────
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.only(top: 28),
                    clipBehavior: Clip.antiAlias,
                    decoration: const BoxDecoration(
                      color: Color(0xFFF8F9FC),
                      borderRadius:
                          BorderRadius.vertical(top: Radius.circular(28)),
                    ),
                    child: _loading
                        ? const Center(child: CircularProgressIndicator())
                        : ListView(
                            padding: const EdgeInsets.fromLTRB(20, 32, 20, 40),
                            children: [
                              Text(
                                'O que deseja fazer?',
                                style: GoogleFonts.poppins(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.cinzaTexto,
                                ),
                              ),
                              const SizedBox(height: 20),

                              if (_mostra('vagas_gestor')) ...[
                                _BotaoGestor(
                                  icone: Icons.work_outline_rounded,
                                  titulo: 'Nova Vaga',
                                  subtitulo:
                                      'Solicite vagas e acompanhe candidatos',
                                  cor: AppColors.laranja,
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => const VagasGestorScreen(),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                              ],

                              if (_mostra('minha_equipe_gestor')) ...[
                                _BotaoGestor(
                                  icone: Icons.group_outlined,
                                  titulo: 'Minha Equipe',
                                  subtitulo:
                                      'Veja os colaboradores da sua equipe',
                                  cor: const Color(0xFF6366F1),
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => const MinhaEquipeScreen(),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                              ],

                              if (MapaTalentosAcesso.instance.temEquipe &&
                                  _mostra('mapa_talentos_gestor') &&
                                  !TelasConfig.instance.desligada('mapa_talentos_gestor')) ...[
                                _BotaoGestor(
                                  icone: Icons.diversity_3_outlined,
                                  titulo: 'DNA da Gente',
                                  subtitulo: 'Perfil da sua equipe, comparar e coletivo',
                                  cor: const Color(0xFF0F766E),
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => const MapaTalentosScreen(soEquipe: true),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                              ],

                              if (_mostra('performance_gestor')) ...[
                              _BotaoGestor(
                                icone: Icons.trending_up_rounded,
                                titulo: 'Performance',
                                subtitulo:
                                    'Avaliações, feedbacks, PDI e carreira da sua equipe',
                                cor: const Color(0xFF5B2C9F),
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        const PerformanceGestorScreen(),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),
                              ],

                              if (_mostra('solicitacoes_gestor')) ...[
                                _BotaoGestor(
                                  icone: Icons.assignment_outlined,
                                  titulo: 'Solicitações',
                                  subtitulo: 'Abra e aprove pedidos da equipe',
                                  cor: const Color(0xFF7C3AED),
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          const SolicitacoesGestorScreen(),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                              ],

                              if (_mostra('facilites_gestor')) ...[
                                _BotaoGestor(
                                  icone: Icons.apartment_outlined,
                                  titulo: 'Facilites',
                                  subtitulo:
                                      'Uber, Móveis Administrativos e Rota diária',
                                  cor: const Color(0xFFF59E0B),
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          const FacilitesGestorScreen(),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                              ],

                              if (_custoEquipeAtivo && _mostra('custo_equipe_gestor')) ...[
                                _BotaoGestor(
                                  icone: Icons.payments_outlined,
                                  titulo: 'Custo da Equipe',
                                  subtitulo: 'Folha da sua equipe: custo, variação e detalhe por evento',
                                  cor: const Color(0xFF0F766E),
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => const CustoEquipeGestorScreen(),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                              ],

                              if (_feriasAtiva && _mostra('ferias_gestor')) ...[
                                _BotaoGestor(
                                  icone: Icons.beach_access_outlined,
                                  titulo: 'Gestão de Férias',
                                  subtitulo: 'Veja os prazos e programe as férias da equipe',
                                  cor: const Color(0xFF0EA5E9),
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => const FeriasGestorScreen(),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                              ],

                              if (_mostra('exames_gestor')) ...[
                                _BotaoGestor(
                                  icone: Icons.medical_information_outlined,
                                  titulo: 'Exames',
                                  subtitulo:
                                      'Confirme os exames marcados pelo SESMT',
                                  cor: const Color(0xFF16A34A),
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => const ExamesGestorScreen(),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                              ],

                              if (_mostra('candidaturas_gestor')) ...[
                                _BotaoGestor(
                                  icone: Icons.how_to_reg_outlined,
                                  titulo: 'Candidaturas',
                                  subtitulo:
                                      'Aprove quem da equipe quer se candidatar a vagas',
                                  cor: const Color(0xFF0EA5E9),
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          const CandidaturasGestorScreen(),
                                    ),
                                  ),
                                ),
                              ],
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
}

class _BotaoGestor extends StatelessWidget {
  final IconData icone;
  final String titulo;
  final String subtitulo;
  final Color cor;
  final VoidCallback onTap;

  const _BotaoGestor({
    required this.icone,
    required this.titulo,
    required this.subtitulo,
    required this.cor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: cor.withOpacity(0.12),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
          border: Border.all(color: cor.withOpacity(0.1)),
        ),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: cor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icone, color: cor, size: 28),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titulo,
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.dark,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitulo,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: AppColors.cinzaTexto,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: cor.withOpacity(0.6)),
          ],
        ),
      ),
    );
  }
}
