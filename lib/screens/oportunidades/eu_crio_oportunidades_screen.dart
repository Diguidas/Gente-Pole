import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/app_theme.dart';
import '../../models/vaga_model.dart';
import '../../services/api_service.dart';

/// Tags fixas usadas para indicações sem cadastro ("Eu Crio Oportunidades"
/// → "Indicar um currículo"). Mesmo mapa de
/// `gentepole_admin/lib/core/models/banco_taleto.dart`.
const Map<String, String> _labelTagIndicacao = {
  'administrativo': 'Administrativo',
  'marketing': 'Marketing',
  'merchandising': 'Merchandising',
  'servicos_gerais': 'Serviços Gerais',
  'refeitorio': 'Refeitório',
  'comercial': 'Comercial',
  'producao': 'Produção',
  'qualidade': 'Qualidade',
  'almoxarifado': 'Almoxarifado',
  'manutencao': 'Manutenção',
  'jovem_aprendiz': 'Jovem Aprendiz',
  'estagiario': 'Estagiário',
};

class EuCrioOportunidadesScreen extends StatefulWidget {
  const EuCrioOportunidadesScreen({super.key});

  @override
  State<EuCrioOportunidadesScreen> createState() =>
      _EuCrioOportunidadesScreenState();
}

class _EuCrioOportunidadesScreenState
    extends State<EuCrioOportunidadesScreen> {
  final _api = ApiService();
  List<VagaModel> _vagas = [];
  List<Map<String, dynamic>> _indicacoesPendentes = [];
  Set<int> _vagasJaCandidatadas = {};
  Map<int, String> _vagasJaIndicadas = {};
  Map<int, Map<String, dynamic>> _pedidosPorVaga = {};
  bool _loading = true;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  /// Pedido mais recente por vaga (a lista já vem do mais novo pro mais
  /// antigo). Falha aqui não pode derrubar a tela.
  Future<Map<int, Map<String, dynamic>>> _carregarPedidosGestor() async {
    final meuId = _api.colaboradorAtual?.id;
    if (meuId == null) return {};
    try {
      final lista = await _api.listarPedidosCandidaturaColab(meuId);
      final mapa = <int, Map<String, dynamic>>{};
      for (final p in lista) {
        final vagaId = int.tryParse(p['vaga_id'].toString());
        if (vagaId != null) mapa.putIfAbsent(vagaId, () => p);
      }
      return mapa;
    } catch (_) {
      return {};
    }
  }

  Future<void> _carregar() async {
    setState(() {
      _loading = true;
      _erro = null;
    });
    try {
      final results = await Future.wait([
        _api.listarVagasAbertas(),
        _api.buscarIndicacoesPendentes(),
        _api.buscarVagasJaCandidatadas(),
        _api.buscarIndicacoesDoColaborador(),
        _carregarPedidosGestor(),
      ]);
      if (mounted) {
        setState(() {
          _pedidosPorVaga = results[4] as Map<int, Map<String, dynamic>>;
          _vagas = results[0] as List<VagaModel>;
          _indicacoesPendentes =
              results[1] as List<Map<String, dynamic>>;
          _vagasJaCandidatadas = results[2] as Set<int>;
          _vagasJaIndicadas = results[3] as Map<int, String>;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _erro = 'Erro ao carregar vagas.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _responderIndicacao(int candidaturaId, bool confirmar) async {
    try {
      await _api.confirmarIndicacao(
          candidaturaId: candidaturaId, confirmar: confirmar);
      if (mounted) {
        setState(() {
          _indicacoesPendentes
              .removeWhere((i) => i['id'] == candidaturaId);
        });
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(confirmar
              ? 'Indicação confirmada! ⭐'
              : 'Indicação recusada.'),
          backgroundColor:
              confirmar ? const Color(0xFFF59E0B) : Colors.grey.shade600,
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Erro ao registrar resposta. Tente novamente.'),
          backgroundColor: Colors.red,
        ));
      }
    }
  }

  void _abrirOpcoes(VagaModel vaga) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _OpcoesCandidaturaSheet(
        vaga: vaga,
        api: _api,
      ),
    );
  }

  void _abrirIndicarCurriculo() {
    final colaborador = _api.colaboradorAtual;
    if (colaborador == null) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _IndicarCurriculoSheet(api: _api),
    ).then((sucesso) {
      if (sucesso == true && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Indicação registrada no Banco de Talentos! O RH vai avaliar o currículo.'),
          backgroundColor: Color(0xFF10B981),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(12))),
        ));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 200,
            child: Stack(
              children: [
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(28)),
                    child: Image.asset(
                      'assets/oportunidade.png',
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                Positioned(
                  top: 0,
                  left: 0,
                  child: SafeArea(
                    child: GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        margin: const EdgeInsets.all(12),
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.3),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.arrow_back_ios_new_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Eu Crio Oportunidades',
                  style: GoogleFonts.poppins(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'Vagas abertas para indicação e candidatura',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: Colors.grey.shade600,
                  ),
                ),
              ],
            ),
          ),

          // ── Corpo ───────────────────────────────────────────────
          Expanded(
            child: Container(
              width: double.infinity,
              clipBehavior: Clip.antiAlias,
              decoration: const BoxDecoration(
                color: Color(0xFFF8F9FC),
                borderRadius:
                    BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: Color(0xFF10B981),
                      ),
                    )
                  : _erro != null
                      ? _buildErro()
                      : RefreshIndicator(
                          color: const Color(0xFF10B981),
                          onRefresh: _carregar,
                          child: ListView(
                            padding: const EdgeInsets.all(20),
                            children: [
                              // ── Indicações pendentes ─────────────────
                              if (_indicacoesPendentes.isNotEmpty) ...[
                                _sectionHeader(
                                  '⭐ Confirmação de indicação',
                                  'Alguém colocou seu nome como indicador',
                                  const Color(0xFFF59E0B),
                                ),
                                const SizedBox(height: 12),
                                ..._indicacoesPendentes.map((ind) =>
                                    _CardIndicacaoPendente(
                                      indicacao: ind,
                                      onConfirmar: () => _responderIndicacao(
                                          ind['id'] as int, true),
                                      onRecusar: () => _responderIndicacao(
                                          ind['id'] as int, false),
                                    )),
                                const SizedBox(height: 24),
                                const Divider(height: 1),
                                const SizedBox(height: 20),
                              ],

                              // ── Indicar um currículo (sem vaga aberta) ──
                              _CardIndicarCurriculo(
                                  onTap: _abrirIndicarCurriculo),
                              const SizedBox(height: 20),

                              // ── Vagas ────────────────────────────────
                              if (_vagas.isEmpty)
                                _buildVazio()
                              else ...[
                                _sectionHeader(
                                  'Vagas abertas',
                                  'Candidate-se ou indique alguém',
                                  const Color(0xFF10B981),
                                ),
                                const SizedBox(height: 12),
                                ..._vagas
                                    .asMap()
                                    .entries
                                    .expand((e) => [
                                          _CardVaga(
                                            vaga: e.value,
                                            jaCandidatado: _vagasJaCandidatadas
                                                .contains(e.value.id),
                                            nomeIndicado:
                                                _vagasJaIndicadas[e.value.id],
                                            pedidoGestor:
                                                _pedidosPorVaga[e.value.id],
                                            onTap: () =>
                                                _abrirOpcoes(e.value),
                                          ),
                                          if (e.key < _vagas.length - 1)
                                            const SizedBox(height: 12),
                                        ]),
                              ],
                            ],
                          ),
                        ),
            ),
          ),
              ],
            ),
    );
  }

  Widget _buildErro() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.wifi_off_rounded,
                size: 48, color: Colors.grey),
            const SizedBox(height: 16),
            Text(_erro!,
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(color: Colors.grey)),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _carregar,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              child: Text('Tentar novamente',
                  style: GoogleFonts.poppins(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVazio() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.search_off_rounded, color: Color(0xFFCBD5E1), size: 48),
            const SizedBox(height: 12),
            Text(
              'Nenhuma vaga aberta\nno momento.',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                  color: Colors.grey.shade600, fontSize: 15),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionHeader(String titulo, String subtitulo, Color cor) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 36,
          decoration: BoxDecoration(
            color: cor,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(titulo,
                style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: Colors.black87)),
            Text(subtitulo,
                style: GoogleFonts.poppins(
                    fontSize: 11, color: Colors.grey.shade500)),
          ],
        ),
      ],
    );
  }
}

// ─── Card de Indicação Pendente ───────────────────────────────────────────────

class _CardIndicacaoPendente extends StatelessWidget {
  final Map<String, dynamic> indicacao;
  final VoidCallback onConfirmar;
  final VoidCallback onRecusar;

  const _CardIndicacaoPendente({
    required this.indicacao,
    required this.onConfirmar,
    required this.onRecusar,
  });

  @override
  Widget build(BuildContext context) {
    final candidato = indicacao['candidatos'] as Map<String, dynamic>? ?? {};
    final vaga = indicacao['vagas'] as Map<String, dynamic>? ?? {};
    final nomeCandidato = candidato['nome'] as String? ?? 'Candidato';
    final tituloVaga = vaga['titulo'] as String? ?? 'Vaga';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFF59E0B).withOpacity(0.4)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFF59E0B).withOpacity(0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B).withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.person_outline,
                    color: Color(0xFFF59E0B), size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(nomeCandidato,
                        style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: Colors.black87)),
                    Text(tituloVaga,
                        style: GoogleFonts.poppins(
                            fontSize: 12,
                            color: const Color(0xFFF59E0B),
                            fontWeight: FontWeight.w500)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Este candidato disse que foi indicado por você.',
            style: GoogleFonts.poppins(
                fontSize: 12, color: Colors.grey.shade500),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onRecusar,
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: Colors.grey.shade300),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  child: Text('Não fui eu',
                      style: GoogleFonts.poppins(
                          fontSize: 13,
                          color: Colors.grey.shade600,
                          fontWeight: FontWeight.w600)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: ElevatedButton.icon(
                  onPressed: onConfirmar,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFF59E0B),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  icon: const Icon(Icons.star_rounded,
                      color: Colors.white, size: 18),
                  label: Text('Sim, indiquei!',
                      style: GoogleFonts.poppins(
                          fontSize: 13,
                          color: Colors.white,
                          fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Card da Vaga ─────────────────────────────────────────────────────────────

class _CardVaga extends StatelessWidget {
  final VagaModel vaga;
  final VoidCallback onTap;
  final bool jaCandidatado;
  final String? nomeIndicado;
  final Map<String, dynamic>? pedidoGestor;

  const _CardVaga({
    required this.vaga,
    required this.onTap,
    this.jaCandidatado = false,
    this.nomeIndicado,
    this.pedidoGestor,
  });

  /// Rótulo e cor do pedido de candidatura que passa pelo gestor.
  (String, Color)? get _chipPedido {
    final p = pedidoGestor;
    if (p == null) return null;
    switch (p['status']) {
      case 'pendente':
        return ('Aguardando aprovação do gestor', const Color(0xFFF59E0B));
      case 'aprovada':
        return ('Aprovada pelo gestor', const Color(0xFF10B981));
      case 'reprovada':
        final motivo = (p['motivo_reprovacao'] as String?)?.trim();
        return (
          motivo == null || motivo.isEmpty
              ? 'Reprovada pelo gestor'
              : 'Reprovada pelo gestor: $motivo',
          const Color(0xFFDC2626)
        );
    }
    return null;
  }

  String get _salario {
    if (!vaga.salarioAExibir) return 'Salário a combinar';
    final min = vaga.faixaSalarialMin;
    final max = vaga.faixaSalarialMax;
    if (min == null && max == null) return 'Salário a combinar';
    String fmt(double v) =>
        'R\$ ${v.toStringAsFixed(0).replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]}.')}';
    if (min != null && max != null) return '${fmt(min)} – ${fmt(max)}';
    if (min != null) return 'A partir de ${fmt(min)}';
    return 'Até ${fmt(max!)}';
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF10B981).withOpacity(0.08),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            // Ícone
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: const Color(0xFF10B981).withOpacity(0.1),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(
                Icons.work_outline_rounded,
                color: Color(0xFF10B981),
                size: 26,
              ),
            ),
            const SizedBox(width: 14),
            // Texto
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          vaga.titulo,
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                            color: Colors.black87,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (jaCandidatado) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withOpacity(.12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.check_circle,
                                  size: 11, color: Color(0xFF10B981)),
                              const SizedBox(width: 3),
                              Text('Você já se candidatou',
                                  style: GoogleFonts.poppins(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: const Color(0xFF10B981))),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (_chipPedido != null) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(Icons.how_to_reg_outlined,
                            size: 12, color: _chipPedido!.$2),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(_chipPedido!.$1,
                              style: GoogleFonts.poppins(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: _chipPedido!.$2),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis),
                        ),
                      ],
                    ),
                  ],
                  if (nomeIndicado != null) ...[
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const Icon(Icons.person_add_alt_1_outlined,
                            size: 12, color: Color(0xFF10B981)),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text('Você indicou $nomeIndicado',
                              style: GoogleFonts.poppins(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF10B981)),
                              overflow: TextOverflow.ellipsis),
                        ),
                      ],
                    ),
                  ],
                  if (vaga.departamento != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      vaga.departamento!,
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: Colors.grey.shade500,
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      if (vaga.localidadeExibida != null) ...[
                        Icon(Icons.location_on_outlined,
                            size: 13, color: Colors.grey.shade400),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            vaga.localidadeExibida!,
                            style: GoogleFonts.poppins(
                                fontSize: 11,
                                color: Colors.grey.shade500),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Icon(Icons.attach_money,
                          size: 13, color: Colors.grey.shade400),
                      const SizedBox(width: 2),
                      Flexible(
                        child: Text(
                          _salario,
                          style: GoogleFonts.poppins(
                              fontSize: 11,
                              color: Colors.grey.shade500),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded,
                color: Color(0xFF10B981), size: 22),
          ],
        ),
      ),
    );
  }
}

// ─── Bottom Sheet de Opções ───────────────────────────────────────────────────

class _OpcoesCandidaturaSheet extends StatelessWidget {
  final VagaModel vaga;
  final ApiService api;

  const _OpcoesCandidaturaSheet({
    required this.vaga,
    required this.api,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 20),

          Text(
            vaga.titulo,
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.w700,
              fontSize: 17,
            ),
          ),
          if (vaga.departamento != null)
            Text(
              vaga.departamento!,
              style: GoogleFonts.poppins(
                fontSize: 13,
                color: Colors.grey.shade500,
              ),
            ),
          const SizedBox(height: 6),
          if (vaga.descricao != null && vaga.descricao!.isNotEmpty) ...[
            Text(
              vaga.descricao!,
              style: GoogleFonts.poppins(
                fontSize: 13,
                color: Colors.black87,
              ),
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 16),
          ],

          const Divider(),
          const SizedBox(height: 16),

          Text(
            'O que você quer fazer?',
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.w600,
              fontSize: 14,
              color: Colors.black54,
            ),
          ),
          const SizedBox(height: 14),

          // Candidatar-me
          _BotaoOpcao(
            icone: Icons.person_add_outlined,
            titulo: 'Candidatar-me',
            subtitulo: 'Quero me candidatar para esta vaga',
            cor: const Color(0xFF10B981),
            onTap: () {
              Navigator.pop(context);
              showModalBottomSheet(
                context: context,
                backgroundColor: Colors.transparent,
                isScrollControlled: true,
                builder: (_) => _CandidatarMeSheet(vaga: vaga, api: api),
              );
            },
          ),

          const SizedBox(height: 12),

          // Indicar
          _BotaoOpcao(
            icone: Icons.people_alt_outlined,
            titulo: 'Indicar alguém',
            subtitulo: 'Conheço alguém perfeito para esta vaga',
            cor: const Color(0xFFF59E0B),
            onTap: () {
              Navigator.pop(context);
              showModalBottomSheet(
                context: context,
                backgroundColor: Colors.transparent,
                isScrollControlled: true,
                builder: (_) => _IndicarSheet(vaga: vaga, api: api),
              );
            },
          ),

          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _BotaoOpcao extends StatelessWidget {
  final IconData icone;
  final String titulo;
  final String subtitulo;
  final Color cor;
  final VoidCallback onTap;

  const _BotaoOpcao({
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
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cor.withOpacity(0.06),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: cor.withOpacity(0.2)),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: cor.withOpacity(0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icone, color: cor, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titulo,
                      style: GoogleFonts.poppins(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: Colors.black87)),
                  Text(subtitulo,
                      style: GoogleFonts.poppins(
                          fontSize: 12, color: Colors.grey.shade500)),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded,
                color: cor.withOpacity(0.6), size: 20),
          ],
        ),
      ),
    );
  }
}

// ─── Sheet: Candidatar-me ─────────────────────────────────────────────────────

class _CandidatarMeSheet extends StatefulWidget {
  final VagaModel vaga;
  final ApiService api;

  const _CandidatarMeSheet({required this.vaga, required this.api});

  @override
  State<_CandidatarMeSheet> createState() => _CandidatarMeSheetState();
}

class _CandidatarMeSheetState extends State<_CandidatarMeSheet> {
  bool _enviando = false;
  String? _erro;
  bool _sucesso = false;
  bool _aguardaGestor = false;

  Future<void> _confirmar() async {
    final colaborador = widget.api.colaboradorAtual;
    if (colaborador == null) return;

    setState(() {
      _enviando = true;
      _erro = null;
    });

    try {
      final resultado = await widget.api.solicitarCandidaturaColab(
        vagaId: widget.vaga.id,
        vagaTitulo: widget.vaga.titulo,
        colaborador: colaborador,
      );
      if (resultado == 'ja_existe') {
        if (mounted) {
          setState(() => _erro = 'Você já está inscrito nesta vaga.');
        }
        return;
      }
      if (mounted) {
        setState(() {
          _aguardaGestor = resultado == 'pendente';
          _sucesso = true;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _erro = e.toString().contains('já inscrito')
              ? 'Você já está inscrito nesta vaga.'
              : 'Erro ao enviar candidatura. Tente novamente.';
        });
      }
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colaborador = widget.api.colaboradorAtual;

    return Padding(
      padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom +
              MediaQuery.of(context).padding.bottom),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
        child: _sucesso
            ? _buildSucesso()
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                          color: Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text('Confirmar candidatura',
                      style: GoogleFonts.poppins(
                          fontWeight: FontWeight.w700, fontSize: 17)),
                  const SizedBox(height: 6),
                  Text(widget.vaga.titulo,
                      style: GoogleFonts.poppins(
                          fontSize: 14,
                          color: const Color(0xFF10B981),
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 20),

                  // Card do colaborador
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                          color: const Color(0xFF10B981).withOpacity(0.3)),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 22,
                          backgroundColor:
                              const Color(0xFF10B981).withOpacity(0.15),
                          backgroundImage: colaborador?.fotoUrl != null
                              ? NetworkImage(colaborador!.fotoUrl!)
                              : null,
                          child: colaborador?.fotoUrl == null
                              ? Text(
                                  colaborador?.nome
                                          .split(' ')
                                          .map((p) => p[0])
                                          .take(2)
                                          .join() ??
                                      '?',
                                  style: GoogleFonts.poppins(
                                      fontWeight: FontWeight.w700,
                                      color: const Color(0xFF10B981)),
                                )
                              : null,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(colaborador?.nome ?? '',
                                  style: GoogleFonts.poppins(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 14)),
                              Text(colaborador?.cargo ?? '',
                                  style: GoogleFonts.poppins(
                                      fontSize: 12,
                                      color: Colors.grey.shade500)),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withOpacity(0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text('Colaborador',
                              style: GoogleFonts.poppins(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF10B981))),
                        ),
                      ],
                    ),
                  ),

                  if (_erro != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(_erro!,
                          style: GoogleFonts.poppins(
                              fontSize: 13, color: Colors.red.shade700)),
                    ),
                  ],

                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: _enviando ? null : _confirmar,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF10B981),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                      child: _enviando
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                  color: Colors.white, strokeWidth: 2))
                          : Text('Confirmar candidatura',
                              style: GoogleFonts.poppins(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15)),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildSucesso() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 16),
        const Icon(Icons.check_circle_rounded, color: AppColors.sucesso, size: 52),
        const SizedBox(height: 16),
        Text(_aguardaGestor ? 'Pedido enviado!' : 'Candidatura enviada!',
            style: GoogleFonts.poppins(
                fontWeight: FontWeight.w700, fontSize: 18)),
        const SizedBox(height: 8),
        Text(
          _aguardaGestor
              ? 'Seu pedido para "${widget.vaga.titulo}" foi enviado ao seu gestor. Quando ele aprovar, a candidatura segue para o RH.'
              : 'Sua candidatura para "${widget.vaga.titulo}" foi registrada. O RH entrará em contato.',
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(
              fontSize: 13, color: Colors.grey.shade600),
        ),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton(
            onPressed: () => Navigator.pop(context),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF10B981),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
            ),
            child: Text('Fechar',
                style: GoogleFonts.poppins(
                    color: Colors.white, fontWeight: FontWeight.w600)),
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

// ─── Sheet: Indicar alguém ────────────────────────────────────────────────────

class _IndicarSheet extends StatefulWidget {
  final VagaModel vaga;
  final ApiService api;

  const _IndicarSheet({required this.vaga, required this.api});

  @override
  State<_IndicarSheet> createState() => _IndicarSheetState();
}

class _IndicarSheetState extends State<_IndicarSheet> {
  final _cpfCtrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  // Candidato encontrado após busca
  Map<String, dynamic>? _candidatoEncontrado;

  bool _buscando  = false;
  bool _enviando  = false;
  String? _erro;
  bool _sucesso   = false;
  bool _cpfNaoEncontrado = false;

  /// CPF sem cadastro no portal: indica só com nome e currículo, guardando a
  /// vaga de origem (igual ao portal).
  Future<void> _indicarSemCadastro() async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _IndicarCurriculoSheet(
        api: widget.api,
        vagaOrigemTitulo: widget.vaga.titulo,
      ),
    );
    if (ok == true && mounted) {
      Navigator.pop(context);
      messenger.showSnackBar(const SnackBar(
        content: Text(
            'Indicação registrada no Banco de Talentos! O RH vai avaliar o currículo.'),
        backgroundColor: Color(0xFF10B981),
      ));
    }
  }

  @override
  void dispose() {
    _cpfCtrl.dispose();
    super.dispose();
  }

  void _onCpfChanged(String v) {
    // Limpa resultado anterior quando o usuário edita o CPF
    if (_candidatoEncontrado != null) setState(() => _candidatoEncontrado = null);

    final digits = v.replaceAll(RegExp(r'\D'), '');
    final buf = StringBuffer();
    for (int i = 0; i < digits.length && i < 11; i++) {
      if (i == 3 || i == 6) buf.write('.');
      if (i == 9) buf.write('-');
      buf.write(digits[i]);
    }
    final formatted = buf.toString();
    if (formatted != v) {
      _cpfCtrl.value = TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    }
  }

  bool _cpfValido(String cpf) {
    final d = cpf.replaceAll(RegExp(r'\D'), '');
    if (d.length != 11 || RegExp(r'^(\d)\1+$').hasMatch(d)) return false;
    int soma = 0;
    for (int i = 0; i < 9; i++) soma += int.parse(d[i]) * (10 - i);
    int r = (soma * 10) % 11;
    if (r == 10 || r == 11) r = 0;
    if (r != int.parse(d[9])) return false;
    soma = 0;
    for (int i = 0; i < 10; i++) soma += int.parse(d[i]) * (11 - i);
    r = (soma * 10) % 11;
    if (r == 10 || r == 11) r = 0;
    return r == int.parse(d[10]);
  }

  Future<void> _buscar() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() { _buscando = true; _erro = null; _cpfNaoEncontrado = false; _candidatoEncontrado = null; });
    try {
      final cpf = _cpfCtrl.text.replaceAll(RegExp(r'\D'), '');
      final candidato = await widget.api.buscarCandidatoPorCpf(cpf);
      if (!mounted) return;
      if (candidato == null) {
        setState(() {
          _cpfNaoEncontrado = true;
          _erro = 'Nenhum candidato encontrado com este CPF. Ele precisa ter se cadastrado no portal da Pole.';
        });
      } else {
        setState(() => _candidatoEncontrado = candidato);
      }
    } catch (_) {
      if (mounted) setState(() => _erro = 'Erro ao buscar candidato. Tente novamente.');
    } finally {
      if (mounted) setState(() => _buscando = false);
    }
  }

  Future<void> _confirmarIndicacao() async {
    final colaborador = widget.api.colaboradorAtual;
    final candidato   = _candidatoEncontrado;
    if (colaborador == null || candidato == null) return;

    setState(() { _enviando = true; _erro = null; });
    try {
      await widget.api.vincularIndicacao(
        candidatoId:   candidato['id'] as int,
        vagaId:        widget.vaga.id,
        colaboradorId: colaborador.id,
        matriculaIndicador: colaborador.matricula,
      );
      if (mounted) setState(() => _sucesso = true);
    } catch (e) {
      if (mounted) {
        setState(() => _erro = e.toString().contains('já indicado')
            ? 'Este candidato já possui uma indicação para esta vaga.'
            : 'Erro ao registrar indicação. Tente novamente.');
      }
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom +
            MediaQuery.of(context).padding.bottom,
      ),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
        child: _sucesso ? _buildSucesso() : _buildForm(),
      ),
    );
  }

  Widget _buildForm() {
    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Handle
          Center(
            child: Container(
              width: 40, height: 4,
              decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const SizedBox(height: 20),
          Text('Indicar para a vaga',
              style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 17)),
          const SizedBox(height: 4),
          Text(widget.vaga.titulo,
              style: GoogleFonts.poppins(
                  fontSize: 14, color: const Color(0xFFF59E0B), fontWeight: FontWeight.w600)),
          const SizedBox(height: 20),

          // Instrução
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFF59E0B).withOpacity(0.3)),
            ),
            child: Row(
              children: [
                const Icon(Icons.info_outline, size: 16, color: Color(0xFFF59E0B)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Informe o CPF do candidato que você quer indicar. Ele precisa ter se cadastrado no portal da Pole.',
                    style: GoogleFonts.poppins(fontSize: 11, color: Colors.orange.shade800),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Campo CPF + botão buscar
          Text('CPF do candidato',
              style: GoogleFonts.poppins(
                  fontSize: 13, fontWeight: FontWeight.w600, color: Colors.black87)),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextFormField(
                  controller: _cpfCtrl,
                  keyboardType: TextInputType.number,
                  onChanged: _onCpfChanged,
                  style: GoogleFonts.poppins(fontSize: 14),
                  decoration: InputDecoration(
                    hintText: '000.000.000-00',
                    hintStyle: GoogleFonts.poppins(color: Colors.grey.shade400, fontSize: 14),
                    filled: true,
                    fillColor: Colors.grey.shade50,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.grey.shade200)),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.grey.shade200)),
                    focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFF59E0B), width: 1.5)),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Informe o CPF';
                    if (!_cpfValido(v)) return 'CPF inválido';
                    return null;
                  },
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                height: 50,
                child: ElevatedButton(
                  onPressed: _buscando ? null : _buscar,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFF59E0B),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  child: _buscando
                      ? const SizedBox(
                          width: 18, height: 18,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : Text('Buscar',
                          style: GoogleFonts.poppins(
                              color: Colors.white, fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),

          // Candidato encontrado
          if (_candidatoEncontrado != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF0FDF4),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFF10B981).withOpacity(0.4)),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: const Color(0xFF10B981).withOpacity(0.15),
                    child: Text(
                      (_candidatoEncontrado!['nome'] as String? ?? '?')[0].toUpperCase(),
                      style: GoogleFonts.poppins(
                          fontWeight: FontWeight.w700, color: const Color(0xFF10B981)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_candidatoEncontrado!['nome'] as String? ?? '',
                            style: GoogleFonts.poppins(
                                fontWeight: FontWeight.w600, fontSize: 14)),
                        if ((_candidatoEncontrado!['area_interesse'] as String?)?.isNotEmpty == true)
                          Text(_candidatoEncontrado!['area_interesse'] as String,
                              style: GoogleFonts.poppins(
                                  fontSize: 12, color: Colors.grey.shade500)),
                      ],
                    ),
                  ),
                  const Icon(Icons.check_circle_rounded,
                      color: Color(0xFF10B981), size: 22),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _enviando ? null : _confirmarIndicacao,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFF59E0B),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: _enviando
                    ? const SizedBox(
                        width: 20, height: 20,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : Text('Confirmar indicação',
                        style: GoogleFonts.poppins(
                            color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
              ),
            ),
          ],

          // Erro
          if (_erro != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: Colors.red.shade50, borderRadius: BorderRadius.circular(10)),
              child: Text(_erro!,
                  style: GoogleFonts.poppins(fontSize: 13, color: Colors.red.shade700)),
            ),
          ],
          if (_cpfNaoEncontrado) ...[
            const SizedBox(height: 8),
            Center(
              child: TextButton(
                onPressed: _indicarSemCadastro,
                child: Text('Não tem cadastro? Indique só com nome e currículo',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.poppins(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFFF59E0B))),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSucesso() {
    final nome = _candidatoEncontrado?['nome'] as String? ?? 'O candidato';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 16),
        const Icon(Icons.check_circle_rounded, color: AppColors.sucesso, size: 52),
        const SizedBox(height: 16),
        Text('Indicação registrada!',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 18)),
        const SizedBox(height: 8),
        Text(
          '$nome foi vinculado como sua indicação para "${widget.vaga.titulo}".\nO RH verá seu nome como indicador.',
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(fontSize: 13, color: Colors.grey.shade600),
        ),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton(
            onPressed: () => Navigator.pop(context),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFF59E0B),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            child: Text('Fechar',
                style: GoogleFonts.poppins(color: Colors.white, fontWeight: FontWeight.w600)),
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

// ─── Card: Indicar um currículo (sem vaga aberta) ─────────────────────────

class _CardIndicarCurriculo extends StatelessWidget {
  final VoidCallback onTap;
  const _CardIndicarCurriculo({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF10B981).withOpacity(0.06),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFF10B981).withOpacity(0.25)),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: const Color(0xFF10B981).withOpacity(0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.badge_outlined,
                  color: Color(0xFF10B981), size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Indicar um currículo',
                      style: GoogleFonts.poppins(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: Colors.black87)),
                  const SizedBox(height: 2),
                  Text(
                    'Conhece alguém pra Pole? Indique o nome, a área e o currículo — a qualquer momento, sem precisar de vaga aberta.',
                    style: GoogleFonts.poppins(
                        fontSize: 12, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right_rounded,
                color: Color(0xFF10B981), size: 22),
          ],
        ),
      ),
    );
  }
}

// ─── Sheet: Indicar um currículo (sem vaga aberta) ────────────────────────

class _IndicarCurriculoSheet extends StatefulWidget {
  final ApiService api;
  /// Quando a indicação nasce dentro de uma vaga, guarda o título da vaga.
  final String? vagaOrigemTitulo;
  const _IndicarCurriculoSheet({required this.api, this.vagaOrigemTitulo});

  @override
  State<_IndicarCurriculoSheet> createState() =>
      _IndicarCurriculoSheetState();
}

class _IndicarCurriculoSheetState extends State<_IndicarCurriculoSheet> {
  final _nomeIndicadoCtrl = TextEditingController();
  final Set<String> _tagsSelecionadas = {};
  String? _filial;
  List<Map<String, dynamic>> _filiais = [];
  PlatformFile? _curriculoSelecionado;
  String? _erro;
  bool _enviando = false;

  @override
  void initState() {
    super.initState();
    _filial = widget.api.colaboradorAtual?.filialEfetiva;
    _carregarFiliais();
  }

  Future<void> _carregarFiliais() async {
    try {
      final lista = await widget.api.listarFiliais();
      if (!mounted) return;
      setState(() => _filiais = lista);
    } catch (_) {/* sem lista: dropdown mostra só a filial do colaborador */}
  }

  @override
  void dispose() {
    _nomeIndicadoCtrl.dispose();
    super.dispose();
  }

  /// Filiais do dropdown; garante que a filial do próprio colaborador esteja
  /// na lista mesmo se a consulta de filiais falhar.
  List<MapEntry<String, String>> _filialItens() {
    final itens = <MapEntry<String, String>>[
      for (final f in _filiais)
        MapEntry(f['chave'] as String, f['nome'] as String),
    ];
    final minha = widget.api.colaboradorAtual?.filialEfetiva;
    if (minha != null && !itens.any((i) => i.key == minha)) {
      itens.insert(0, MapEntry(minha, 'Filial $minha'));
    }
    return itens;
  }

  Future<void> _escolherCurriculo() async {
    final resultado = await FilePicker.platform.pickFiles(
      withData: true,
      type: FileType.custom,
      allowedExtensions: ['pdf', 'doc', 'docx'],
    );
    if (resultado == null || resultado.files.isEmpty) return;
    setState(() {
      _curriculoSelecionado = resultado.files.first;
      _erro = null;
    });
  }

  Future<void> _enviar() async {
    final colaborador = widget.api.colaboradorAtual;
    if (colaborador == null) return;
    if (_nomeIndicadoCtrl.text.trim().isEmpty) {
      setState(() => _erro = 'Informe o nome da pessoa indicada.');
      return;
    }
    if (_tagsSelecionadas.isEmpty) {
      setState(() => _erro = 'Selecione ao menos uma área/tag.');
      return;
    }
    if (_curriculoSelecionado == null || _curriculoSelecionado!.bytes == null) {
      setState(() => _erro = 'Anexe o currículo (PDF ou Word).');
      return;
    }
    setState(() {
      _enviando = true;
      _erro = null;
    });
    try {
      final curriculoUrl = await widget.api.uploadCurriculoIndicacao(
        _curriculoSelecionado!.bytes!,
        _curriculoSelecionado!.name,
      );
      await widget.api.indicarSemCadastro(
        nomeIndicado: _nomeIndicadoCtrl.text.trim(),
        tags: _tagsSelecionadas.toList(),
        filial: _filial,
        curriculoUrl: curriculoUrl,
        curriculoNome: _curriculoSelecionado!.name,
        indicadoPorId: colaborador.id,
        indicadoPorNome: colaborador.nome,
        vagaOrigemTitulo: widget.vagaOrigemTitulo,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _enviando = false;
        _erro = 'Não foi possível enviar a indicação: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom +
            MediaQuery.of(context).padding.bottom,
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text('Indicar um currículo',
                  style: GoogleFonts.poppins(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: Colors.black87)),
              const SizedBox(height: 6),
              Text(
                  'Indique alguém que você conhece — o currículo cai direto no Banco de Talentos do RH.',
                  style: GoogleFonts.poppins(
                      fontSize: 12.5, color: Colors.grey.shade600)),
              const SizedBox(height: 18),
              TextField(
                controller: _nomeIndicadoCtrl,
                style: GoogleFonts.poppins(fontSize: 13.5),
                decoration: InputDecoration(
                  hintText: 'Nome da pessoa indicada',
                  filled: true,
                  fillColor: Colors.grey.shade100,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none),
                ),
              ),
              const SizedBox(height: 14),
              Text('Áreas/tags (pode marcar mais de uma)',
                  style: GoogleFonts.poppins(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.black87)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _labelTagIndicacao.entries.map((e) {
                  final selecionado = _tagsSelecionadas.contains(e.key);
                  return FilterChip(
                    label:
                        Text(e.value, style: GoogleFonts.poppins(fontSize: 12)),
                    selected: selecionado,
                    selectedColor: const Color(0xFF10B981).withOpacity(.18),
                    onSelected: (v) => setState(() => v
                        ? _tagsSelecionadas.add(e.key)
                        : _tagsSelecionadas.remove(e.key)),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              Text('Filial',
                  style: GoogleFonts.poppins(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.black87)),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: _filialItens().any((i) => i.key == _filial) ? _filial : null,
                isExpanded: true,
                onChanged: (v) => setState(() => _filial = v),
                style: GoogleFonts.poppins(fontSize: 13.5, color: Colors.black87),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: Colors.grey.shade100,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none),
                ),
                items: _filialItens()
                    .map((i) => DropdownMenuItem(value: i.key, child: Text(i.value)))
                    .toList(),
              ),
              const SizedBox(height: 14),
              InkWell(
                onTap: _escolherCurriculo,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(children: [
                    const Icon(Icons.attach_file_rounded,
                        color: Color(0xFF10B981)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                          _curriculoSelecionado?.name ??
                              'Anexar currículo (PDF ou Word)',
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                              fontSize: 13, color: Colors.black87)),
                    ),
                  ]),
                ),
              ),
              if (_erro != null) ...[
                const SizedBox(height: 10),
                Text(_erro!,
                    style: GoogleFonts.poppins(
                        fontSize: 12.5, color: Colors.red.shade700)),
              ],
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _enviando ? null : _enviar,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _enviando
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : Text('Enviar indicação',
                          style: GoogleFonts.poppins(
                              color: Colors.white, fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}