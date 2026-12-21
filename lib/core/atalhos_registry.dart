import 'package:flutter/material.dart';
import 'package:gentepole/screens/lojinha/lojinha_home_screen.dart';
import 'package:gentepole/screens/fisioterapia/fisioterapia_screen.dart';
import 'package:gentepole/screens/massoterapia/massoterapia_screen.dart';
import 'package:gentepole/screens/nutricionista/nutricionista_screen.dart';
import 'package:gentepole/screens/cardapio/cardapio_screen.dart';
import 'package:gentepole/screens/reserva_salas/reserva_salas_screen.dart';
import 'package:gentepole/screens/conexoes/conexoes_do_bem_screen.dart';
import 'package:gentepole/screens/ouvidoria/ouvidoria_screen.dart';
import 'package:gentepole/screens/oportunidades/eu_crio_oportunidades_screen.dart';
import 'package:gentepole/screens/pesquisa/pesquisa_list_screen.dart';
import 'package:gentepole/screens/plantao_psicologico_screen.dart';
import 'package:gentepole/screens/ti/chamados_ti_screen.dart';
import 'package:gentepole/screens/contracheque/contracheque_screen.dart';
import 'package:gentepole/screens/locomocao/locomocao_screen.dart';
import 'package:gentepole/screens/visitantes/visitantes_screen.dart';
import 'package:gentepole/screens/solicitacoes/solicitacoes_screen.dart';
import 'package:gentepole/screens/cadastro/atualizacao_cadastral_screen.dart';
import '../services/api_service.dart';
import 'telas_config.dart';

/// Serviços que podem ser marcados como atalho na barra de navegação.
/// Mantém só os serviços "gerais" (visíveis pra todo colaborador) — painéis
/// condicionais por papel (Gestor/Integração) ficam de fora de propósito.
class AtalhoDef {
  final String id;
  final String label;
  final IconData icon;
  final Color cor;
  final WidgetBuilder builder;

  const AtalhoDef({
    required this.id,
    required this.label,
    required this.icon,
    required this.cor,
    required this.builder,
  });
}

final List<AtalhoDef> atalhosDisponiveis = [
  AtalhoDef(
    id: 'lojinha',
    label: 'Lojinha',
    icon: Icons.storefront_outlined,
    cor: AppColorsAtalho.laranja,
    builder: (_) => const LojinhaHomeScreen(),
  ),
  AtalhoDef(
    id: 'pesquisas',
    label: 'Pesquisas',
    icon: Icons.poll_outlined,
    cor: AppColorsAtalho.magenta,
    builder: (_) => const PesquisaListScreen(),
  ),
  AtalhoDef(
    id: 'cardapio',
    label: 'Cardápio',
    icon: Icons.restaurant_menu_outlined,
    cor: const Color(0xFFF59E0B),
    builder: (_) => const CardapioScreen(),
  ),
  AtalhoDef(
    id: 'reserva_salas',
    label: 'Reserva de Salas',
    icon: Icons.meeting_room_outlined,
    cor: const Color(0xFF0891B2),
    builder: (_) => const ReservaSalasScreen(),
  ),
  AtalhoDef(
    id: 'massoterapia',
    label: 'Massoterapia',
    icon: Icons.self_improvement_rounded,
    cor: AppColorsAtalho.magenta,
    builder: (_) => const MassoterapiaScreen(),
  ),
  AtalhoDef(
    id: 'nutricionista',
    label: 'Nutricionista',
    icon: Icons.local_dining_outlined,
    cor: const Color(0xFF10B981),
    builder: (_) => const NutricionistaScreen(),
  ),
  AtalhoDef(
    id: 'fisioterapia',
    label: 'Fisioterapia',
    icon: Icons.accessibility_new_rounded,
    cor: AppColorsAtalho.magenta,
    builder: (_) => const FisioterapiaScreen(),
  ),
  AtalhoDef(
    id: 'plantao_psicologico',
    label: 'Plantão Psicológico',
    icon: Icons.psychology_outlined,
    cor: const Color(0xFF7C3AED),
    builder: (_) => const PlantaoPsicologicoScreen(),
  ),
  AtalhoDef(
    id: 'conexoes_do_bem',
    label: 'Conexões do Bem',
    icon: Icons.favorite_outline_rounded,
    cor: const Color(0xFFEC4899),
    builder: (_) => const ConexoesDoiemScreen(),
  ),
  AtalhoDef(
    id: 'eu_crio_oportunidades',
    label: 'Eu Crio Oportunidades',
    icon: Icons.volunteer_activism_outlined,
    cor: const Color(0xFF10B981),
    builder: (_) => const EuCrioOportunidadesScreen(),
  ),
  AtalhoDef(
    id: 'ouvidoria',
    label: 'Ouvidoria',
    icon: Icons.record_voice_over_outlined,
    cor: const Color(0xFF64748B),
    builder: (_) => const OuvidoriaScreen(),
  ),
  AtalhoDef(
    id: 'chamado_ti',
    label: 'Chamado de TI',
    icon: Icons.build_outlined,
    cor: const Color(0xFFE64A19),
    builder: (_) => const ChamadosTiScreen(),
  ),
  AtalhoDef(
    id: 'contracheque',
    label: 'Contracheque',
    icon: Icons.receipt_long_outlined,
    cor: const Color(0xFF0F766E),
    builder: (_) => const ContrachequeScreen(),
  ),
  AtalhoDef(
    id: 'meus_veiculos',
    label: 'Locomoção',
    icon: Icons.directions_car_outlined,
    cor: const Color(0xFF334155),
    builder: (_) => const LocomocaoScreen(),
  ),
  AtalhoDef(
    id: 'visitantes',
    label: 'Visitantes',
    icon: Icons.badge_outlined,
    cor: const Color(0xFF0D9488),
    builder: (_) => const VisitantesScreen(),
  ),
  AtalhoDef(
    id: 'solicitacoes',
    label: 'Solicitações',
    icon: Icons.assignment_outlined,
    cor: const Color(0xFF2563EB),
    builder: (_) => const SolicitacoesScreen(),
  ),
  AtalhoDef(
    id: 'atualizacao_cadastral',
    label: 'Atualização cadastral',
    icon: Icons.folder_shared_outlined,
    cor: const Color(0xFF0369A1),
    builder: (_) => const AtualizacaoCadastralScreen(),
  ),
];

AtalhoDef? buscarAtalho(String id) {
  for (final a in atalhosDisponiveis) {
    if (a.id == id) return a;
  }
  return null;
}

/// [atalhosDisponiveis] filtrado pelos que o colaborador atual pode
/// realmente usar. Massoterapia e Nutrição dependem disso — somem da
/// lista (favoritos e editor de atalhos) quando a filial do colaborador
/// não tem nenhuma configuração própria.
Future<List<AtalhoDef>> atalhosVisiveis() async {
  final api = ApiService();
  await TelasConfig.instance.garantirCarregado();
  final filial = api.colaboradorAtual?.filialEfetiva;
  final resultados = await Future.wait([
    api.setorTemMassoterapia(api.colaboradorAtual?.setor),
    api.filialTemNutricaoConfigurada(filial),
    // Contracheque: só aparece com a chave geral ligada pelo DP/RH E com ao
    // menos uma competência liberada (igual ao menu de Serviços).
    (() async {
      try {
        if (!await api.folhaContrachequeAtiva()) return false;
        return (await api.listarCompetenciasContracheque()).isNotEmpty;
      } catch (_) {
        return true; // na dúvida, não esconde
      }
    })(),
  ]);
  final massoterapiaDisponivel = resultados[0];
  final nutricaoDisponivel = resultados[1];
  final contrachequeDisponivel = resultados[2];
  return atalhosDisponiveis
      .where((a) => a.id != 'massoterapia' || massoterapiaDisponivel)
      .where((a) => a.id != 'nutricionista' || nutricaoDisponivel)
      .where((a) => a.id != 'contracheque' || contrachequeDisponivel)
      .where((a) {
        final chave = chaveTelaPorAtalho[a.id];
        return chave == null || !TelasConfig.instance.desligada(chave);
      })
      .toList();
}

/// Cores usadas nos ícones dos atalhos, sem depender de app_theme.dart para
/// evitar import circular.
class AppColorsAtalho {
  static const laranja = Color(0xFFFF6B00);
  static const magenta = Color(0xFFE91E8C);
}
