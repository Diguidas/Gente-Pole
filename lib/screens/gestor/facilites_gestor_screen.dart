import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/app_theme.dart';
import '../../widgets/app_bar_gradiente.dart';
import '../../models/colaborador_model.dart';
import '../../services/api_service.dart';
import '../reserva_salas/layout_sala_screens.dart';
import '../solicitacoes/escolha_cotacao_dialog.dart';
import '../solicitacoes/manutencao_predial_screens.dart';
import '../solicitacoes/solicitacoes_screen.dart'
    show DialogRota, PayloadSolicitacaoView, tituloComCodigo;
import 'solicitacoes_gestor_formularios.dart';

const _tiposFacilites = {
  'uber': 'Uber',
  'uber_fixo': 'Uber Fixo',
  'moveis_administrativos': 'Móveis Administrativos',
  'manutencao_predial': 'Manutenção Predial',
  'rota': 'Rota diária',
};

/// Módulo Gestor → Facilites: pedidos de Uber (comum e fixo), Móveis
/// Administrativos e Rota diária, e acompanhamento do que já foi aberto.
/// Porta de `facilites_gestor_screen.dart` do gentepole_admin.
class FacilitesGestorScreen extends StatefulWidget {
  const FacilitesGestorScreen({super.key});

  @override
  State<FacilitesGestorScreen> createState() => _FacilitesGestorScreenState();
}

class _FacilitesGestorScreenState extends State<FacilitesGestorScreen> {
  final _api = ApiService();
  bool _loading = true;
  String? _erro;
  ColaboradorModel? _gestor;
  List<ColaboradorModel> _equipe = [];
  List<Map<String, dynamic>> _minhas = [];
  // Propostas de cada Manutenção Predial (para o aviso "Proposta aguardando você").
  Map<int, List<Map<String, dynamic>>> _propostas = {};

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    setState(() => _loading = true);
    try {
      final gestor = _api.colaboradorAtual;
      if (gestor == null) {
        if (!mounted) return;
        setState(() {
          _erro = 'Perfil não encontrado.';
          _loading = false;
        });
        return;
      }
      final equipe = await _api.buscarMinhaEquipe();
      final todas = await _api.listarSolicitacoes(abertoPorId: gestor.id);
      final minhas =
          todas.where((s) => _tiposFacilites.containsKey(s['tipo'])).toList();
      var propostas = <int, List<Map<String, dynamic>>>{};
      try {
        propostas = await _api.listarPropostasDeSolicitacoes([
          for (final s in minhas)
            if (s['tipo'] == 'manutencao_predial') s['id'] as int,
        ]);
      } catch (_) {/* sem o aviso de proposta */}
      if (!mounted) return;
      setState(() {
        _propostas = propostas;
        _gestor = gestor;
        _equipe = equipe;
        _minhas = minhas;
        _erro = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = 'Erro ao carregar: $e';
        _loading = false;
      });
    }
  }

  /// Manutenção Predial encerrada ainda sem avaliação (a mais antiga), ou null.
  Map<String, dynamic>? _paraAvaliar() => _minhas
      .where((s) =>
          s['tipo'] == 'manutencao_predial' &&
          s['status'] == 'concluido' &&
          s['avaliacao_nota'] == null)
      .firstOrNull;

  Future<void> _abrirManutencao(Map<String, dynamic> s) async {
    await abrirManutencaoPredial(context, s['id'] as int);
    if (mounted) _carregar();
  }

  Future<void> _novo(String tipo) async {
    final gestor = _gestor;
    if (gestor == null) return;
    if (tipo == 'manutencao_predial') {
      // Só abre outra manutenção quem já avaliou o serviço encerrado anterior.
      final pendente = _paraAvaliar();
      if (pendente != null) {
        final avaliar = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Text('Avalie o serviço anterior',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 16)),
            content: Text(
                'A Manutenção Predial ${pendente['codigo'] != null ? '#${pendente['codigo']}' : 'nº ${pendente['id']}'} foi encerrada e ainda não foi avaliada. '
                'Para abrir uma nova solicitação, avalie o serviço primeiro.',
                style: GoogleFonts.poppins(fontSize: 13)),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Agora não')),
              ElevatedButton.icon(
                onPressed: () => Navigator.pop(ctx, true),
                icon: const Icon(Icons.star_rounded, size: 18),
                label: const Text('Avaliar agora'),
                style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFF59E0B), foregroundColor: Colors.white),
              ),
            ],
          ),
        );
        if (avaliar == true) await _abrirManutencao(pendente);
        return;
      }
    }
    final enviado = await showDialog<bool>(
      context: context,
      builder: (_) => switch (tipo) {
        'uber' => DialogUber(gestor: gestor, equipe: [gestor, ..._equipe.where((c) => c.id != gestor.id)], api: _api),
        'manutencao_predial' => DialogManutencaoPredial(gestor: gestor, api: _api),
        'moveis_administrativos' =>
          DialogMoveisAdministrativos(gestor: gestor, equipe: _equipe, api: _api),
        _ => DialogRota(colab: gestor, api: _api, comoGestor: true),
      },
    );
    if (enviado == true) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Solicitação enviada ao Facilites.')));
      }
      _carregar();
    }
  }

  /// Escolheu Uber Flash na rota: abre a solicitação de Uber já preenchida
  /// com os dados da rota.
  Future<void> _abrirUberDaRota(Map<String, dynamic> rota) async {
    final gestor = _gestor;
    if (gestor == null || !mounted) return;
    final enviado = await showDialog<bool>(
      context: context,
      builder: (_) => DialogUber(
          gestor: gestor, equipe: [gestor, ..._equipe.where((c) => c.id != gestor.id)], api: _api, rotaOrigem: rota),
    );
    if (enviado == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Solicitação de Uber enviada ao Facilites.')));
    }
  }

  Future<void> _cancelarFixo(Map<String, dynamic> s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancelar Uber fixo?'),
        content: const Text(
            'O Facilites será avisado para desativar o Uber deste colaborador.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Voltar')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Solicitar cancelamento')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _api.solicitarCancelamentoUberFixo(s['id'] as int);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Erro: $e')));
      }
    }
    _carregar();
  }

  String _data(String? iso) {
    final d = DateTime.tryParse(iso ?? '')?.toLocal();
    if (d == null) return '';
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  }

  (Color, String) _status(Map<String, dynamic> s) {
    final st = s['status'] as String? ?? 'pendente';
    if (s['desativado_em'] != null) return (AppColors.cinzaTexto, 'Desativado');
    return switch (st) {
      'aguardando_escolha' => (const Color(0xFF7C3AED), 'Escolha o frete'),
      'em_andamento' => (const Color(0xFF2563EB), 'Em andamento'),
      'proposta_enviada' => (const Color(0xFFD97706), 'Proposta enviada'),
      'proposta_recusada' => (const Color(0xFFDC2626), 'Proposta recusada'),
      'aprovado' => (const Color(0xFF0891B2), 'Aprovado'),
      'em_execucao' => (const Color(0xFF7C3AED), 'Em execução'),
      'concluido' when s['tipo'] == 'manutencao_predial' =>
        (const Color(0xFF16A34A), 'Encerrado'),
      'concluido' => (const Color(0xFF16A34A), 'Concluído'),
      'cancelado' => (const Color(0xFFDC2626), 'Cancelado'),
      _ => (const Color(0xFFD97706), 'Aguardando Facilites'),
    };
  }

  Widget _botaoNovo(String tipo, IconData icone) => InkWell(
        onTap: () => _novo(tipo),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: 160,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icone, color: AppColors.laranja, size: 26),
            const SizedBox(height: 14),
            Text(tipo == 'uber' ? 'Uber (comum ou fixo)' : _tiposFacilites[tipo]!,
                style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.dark)),
          ]),
        ),
      );

  Widget _card(Map<String, dynamic> s) {
    final tipo = s['tipo'] as String;
    final (cor, label) = _status(s);
    final payload = (s['payload'] as Map?)?.cast<String, dynamic>() ?? {};
    final ativoFixo = tipo == 'uber_fixo' &&
        s['status'] == 'concluido' &&
        s['desativado_em'] == null;
    final cotacao = resumoCotacao(s);
    final manutencao = tipo == 'manutencao_predial';
    final propostasPendentes = (_propostas[s['id'] as int] ?? const [])
        .where((p) => p['status'] == 'pendente')
        .length;
    final cartao = Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(
                tituloComCodigo(s, '${_tiposFacilites[tipo]} · ${_data(s['criado_em'] as String?)}'),
                style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.dark)),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
                color: cor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(20)),
            child: Text(label,
                style: GoogleFonts.poppins(
                    fontSize: 11, fontWeight: FontWeight.w700, color: cor)),
          ),
        ]),
        const SizedBox(height: 8),
        PayloadSolicitacaoView(payload: payload),
        if (cotacao != null) ...[
          const SizedBox(height: 8),
          Text(cotacao,
              style: GoogleFonts.poppins(
                  fontSize: 12, color: const Color(0xFF92400E))),
        ],
        if (tipo == 'uber' && s['prazo_fim'] != null) ...[
          const SizedBox(height: 6),
          Text('Prazo do Uber: até ${_data(s['prazo_fim'] as String?)}',
              style: GoogleFonts.poppins(
                  fontSize: 12, color: AppColors.cinzaTexto)),
        ],
        if (tipo == 'rota' && s['status'] == 'aguardando_escolha')
          Align(
            alignment: Alignment.centerRight,
            child: ElevatedButton(
              onPressed: () async {
                final escolha = await mostrarEscolhaCotacao(context, s);
                if (escolha == null) return;
                if (escolha == 'uber_flash') await _abrirUberDaRota(s);
                _carregar();
              },
              style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.laranja,
                  foregroundColor: Colors.white),
              child: const Text('Escolher Frete ou Uber Flash'),
            ),
          ),
        if (ativoFixo)
          Align(
            alignment: Alignment.centerRight,
            child: s['cancelamento_solicitado_em'] != null
                ? Text('Cancelamento solicitado — aguardando o Facilites desativar',
                    style: GoogleFonts.poppins(
                        fontSize: 12, color: const Color(0xFFB45309)))
                : TextButton(
                    onPressed: () => _cancelarFixo(s),
                    child: Text('Solicitar cancelamento',
                        style: GoogleFonts.poppins(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.erro)),
                  ),
          ),
        if (manutencao && s['status'] == 'concluido' && s['avaliacao_nota'] == null) ...[
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF59E0B).withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFF59E0B).withOpacity(0.5)),
            ),
            child: Row(children: [
              const Icon(Icons.star_rounded, color: Color(0xFFF59E0B)),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Serviço encerrado: avalie para poder abrir uma nova manutenção.',
                    style: GoogleFonts.poppins(
                        fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.dark)),
              ),
              ElevatedButton(
                onPressed: () => _abrirManutencao(s),
                style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFF59E0B), foregroundColor: Colors.white),
                child: Text('Avaliar',
                    style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w700)),
              ),
            ]),
          ),
        ],
        if (manutencao) ...[
          const SizedBox(height: 10),
          Row(children: [
            if (propostasPendentes > 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                    color: const Color(0xFFD97706).withOpacity(0.12),
                    borderRadius: BorderRadius.circular(20)),
                child: Text(
                    propostasPendentes == 1
                        ? 'Proposta aguardando você'
                        : '$propostasPendentes propostas aguardando você',
                    style: GoogleFonts.poppins(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFFB45309))),
              ),
            if (situacaoPrazoManutencao(s) != null) ...[
              if (propostasPendentes > 0) const SizedBox(width: 8),
              chipPrazoManutencao(s),
            ],
            const Spacer(),
            Text('Ver detalhes, propostas e anotações',
                style: GoogleFonts.poppins(
                    fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.laranja)),
            const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.laranja),
          ]),
        ],
      ]),
    );
    if (!manutencao) return cartao;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => _abrirManutencao(s),
      child: cartao,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: const AppBarGradiente(titulo: 'Facilites'),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(color: AppColors.laranja))
                  : _erro != null
                      ? Center(child: Text(_erro!))
                      : RefreshIndicator(
                          onRefresh: _carregar,
                          child: ListView(
                            padding: const EdgeInsets.all(20),
                            children: [
                              Text(
                                  'Solicite Móveis Administrativos, Manutenção Predial, Rota diária e alteração de layout de sala.',
                                  style: GoogleFonts.poppins(
                                      fontSize: 12.5,
                                      color: AppColors.cinzaTexto)),
                              const SizedBox(height: 16),
                              Wrap(spacing: 14, runSpacing: 14, children: [
                                _botaoNovo('moveis_administrativos',
                                    Icons.chair_outlined),
                                _botaoNovo('manutencao_predial', Icons.handyman_outlined),
                                _botaoNovo('rota', Icons.two_wheeler_outlined),
                                // Alteração de layout de sala: exclusivo do gestor.
                                InkWell(
                                  onTap: () => Navigator.of(context).push(
                                      MaterialPageRoute(
                                          builder: (_) =>
                                              const LayoutSalaListaScreen())),
                                  borderRadius: BorderRadius.circular(16),
                                  child: Container(
                                    width: 160,
                                    padding: const EdgeInsets.all(16),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                          color: const Color(0xFFE2E8F0)),
                                    ),
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Icon(
                                              Icons.dashboard_customize_outlined,
                                              color: AppColors.laranja,
                                              size: 26),
                                          const SizedBox(height: 14),
                                          Text('Layout de sala',
                                              style: GoogleFonts.poppins(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w700,
                                                  color: AppColors.dark)),
                                        ]),
                                  ),
                                ),
                              ]),
                              const SizedBox(height: 24),
                              Text('Minhas solicitações',
                                  style: GoogleFonts.poppins(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.dark)),
                              const SizedBox(height: 10),
                              if (_minhas.isEmpty)
                                Text('Nenhuma solicitação ainda.',
                                    style: GoogleFonts.poppins(
                                        fontSize: 12.5,
                                        color: AppColors.cinzaTexto))
                              else
                                for (final s in _minhas) _card(s),
                            ],
                          ),
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
