import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/telas_config.dart';
import '../services/api_service.dart';
import '../screens/atestado/atestado_colab_screen.dart';
import '../screens/bazar/bazar_sustentavel_screen.dart';
import '../screens/cardapio/cardapio_screen.dart';
import '../screens/contracheque/contracheque_screen.dart';
import '../screens/documentos/documentos_institucionais_screen.dart';
import '../screens/locomocao/locomocao_screen.dart';
import '../screens/lojinha/lojinha_home_screen.dart';
import '../screens/ouvidoria/ouvidoria_screen.dart';
import '../screens/performance/performance_colab_screen.dart';
import '../screens/pesquisa/pesquisa_list_screen.dart';
import '../screens/reserva_salas/reserva_salas_screen.dart';
import '../screens/solicitacoes/solicitacoes_screen.dart';
import '../screens/visitantes/visitantes_screen.dart';

/// Destinos que o RH pode escolher para o banner da Home (mesmas chaves do painel web).
/// 'link' abre o endereço informado no navegador.
const destinosBanner = <String, String>{
  'contracheque': 'Contracheque',
  'lojinha': 'Lojinha',
  'pesquisas': 'Pesquisas',
  'cardapio': 'Cardápio',
  'reserva_salas': 'Reserva de salas',
  'ouvidoria': 'Ouvidoria',
  'atestado': 'Atestado',
  'solicitacoes': 'Solicitações',
  'performance': 'Performance',
  'documentos': 'Documentos institucionais',
  'bazar': 'Bazar sustentável',
  'locomocao': 'Locomoção',
  'visitantes': 'Visitantes',
  'link': 'Link externo',
};

/// Imagem do banner no app: a do app (1080 x 400), se o RH definiu; senão a mesma do web.
String urlBannerApp(Map<String, dynamic> b) {
  final app = '${b['url_app'] ?? ''}'.trim();
  return app.isNotEmpty ? app : '${b['url']}';
}

/// Proporção do banner no app: 1080 x 400 com imagem do app; 1128 x 191 (web) sem ela.
double ratioBannerApp(Map<String, dynamic> b) => '${b['url_app'] ?? ''}'.trim().isNotEmpty ? 1080 / 400 : 1128 / 191;

bool bannerTemDestino(Map<String, dynamic> banner) {
  final d = '${banner['destino'] ?? ''}'.trim();
  if (d.isEmpty) return false;
  if (d == 'link') return '${banner['link'] ?? ''}'.trim().isNotEmpty;
  return destinosBanner.containsKey(d);
}

/// Abre o destino configurado no banner (não faz nada se não houver).
Future<void> abrirDestinoBanner(BuildContext context, Map<String, dynamic> banner) async {
  if (!bannerTemDestino(banner)) return;
  final d = '${banner['destino']}'.trim();
  if (d != 'link') {
    // Tela desligada pelo admin / bloqueada para a pessoa, ou chave geral desligada (contracheque, atestado).
    await TelasConfig.instance.garantirCarregado();
    var indisponivel = false;
    final chave = chaveTelaPorDestino[d];
    if (chave != null && TelasConfig.instance.desligada(chave)) indisponivel = true;
    try {
      if (!indisponivel && d == 'contracheque') indisponivel = !await ApiService().folhaContrachequeAtiva();
      if (!indisponivel && d == 'atestado') indisponivel = !await ApiService().atestadoAtivo();
    } catch (_) {
      // na dúvida, não bloqueia
    }
    if (indisponivel) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Esta tela não está disponível no momento.')),
        );
      }
      return;
    }
  }
  if (!context.mounted) return;
  Widget? tela;
  switch (d) {
    case 'contracheque':
      tela = const ContrachequeScreen();
    case 'lojinha':
      tela = const LojinhaHomeScreen();
    case 'pesquisas':
      tela = const PesquisaListScreen();
    case 'cardapio':
      tela = const CardapioScreen();
    case 'reserva_salas':
      tela = const ReservaSalasScreen();
    case 'ouvidoria':
      tela = const OuvidoriaScreen();
    case 'atestado':
      tela = const AtestadoColabScreen();
    case 'solicitacoes':
      tela = const SolicitacoesScreen();
    case 'performance':
      tela = const PerformanceColabScreen();
    case 'documentos':
      tela = const DocumentosInstitucionaisScreen();
    case 'bazar':
      tela = const BazarSustentavelScreen();
    case 'locomocao':
      tela = const LocomocaoScreen();
    case 'visitantes':
      tela = const VisitantesScreen();
    case 'link':
      var url = '${banner['link']}'.trim();
      if (!url.startsWith('http')) url = 'https://$url';
      final uri = Uri.tryParse(url);
      if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication);
      return;
  }
  if (tela == null) return;
  final t = tela;
  if (!context.mounted) return;
  await Navigator.push(context, MaterialPageRoute(builder: (_) => t));
}
