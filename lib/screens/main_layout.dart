import 'dart:async';
import 'package:flutter/material.dart';
import '../services/api_service.dart';
import 'login_screen.dart';
import 'package:gentepole/screens/feed/feed_screen.dart';
import '../core/app_theme.dart';
import '../core/app_navigator.dart';
import '../core/telas_config.dart';
import 'aniversariante_screen.dart';
import '../services/comercial_visitas_offline.dart';
import 'perfil_screen.dart';
import 'servicos_screen.dart';
import 'atalhos/atalhos_sheet.dart';
import 'package:google_fonts/google_fonts.dart';
import '../widgets/notificacoes_sino.dart';
import '../widgets/lojinha_fila_card.dart';
import '../services/lojinha_fila_service.dart';
import '../widgets/popup_aniversario.dart';
import '../widgets/popup_comunicado.dart';
import '../widgets/popup_documento.dart';
import 'contratos/contratos_pendentes_screen.dart';

class MainLayout extends StatefulWidget {
  const MainLayout({super.key});

  @override
  State<MainLayout> createState() => _MainLayoutState();
}

class _MainLayoutState extends State<MainLayout> with WidgetsBindingObserver {
  int _selectedIndex = 0;
  // Home (Feed): ao voltar para ela vindo de outra aba, o Feed é refeito (dados novos), desde que tenha ficado
  // fora há mais de 15 s. A chave nova faz o Flutter recriar a tela.
  int _feedVersao = 0;
  DateTime? _feedSaiuEm;
  final Set<int> _visitadas = {0};
  Timer? _timerAcesso;
  bool _encerrando = false;
  // Dia (aaaa-mm-dd) do último acesso registrado nesta execução: o app fica
  // aberto em segundo plano, então ao voltar num dia novo registra de novo.
  String? _acessoRegistradoEm;

  @override
  void initState() {
    super.initState();
    TelasConfig.instance.garantirCarregado();
    AppNavigator.tabIndex.addListener(_onExternalTab);
    // Confere o acesso de quem já está logado: a cada poucos minutos e
    // quando o app volta ao primeiro plano.
    WidgetsBinding.instance.addObserver(this);
    _timerAcesso = Timer.periodic(
        const Duration(minutes: 5), (_) => _verificarAcesso());
    _registrarAcesso();
    // Aquece os chamados de TI em segundo plano: a tela abre já pronta.
    ApiService().precarregarChamadosTI().catchError((_) {});
    // Lojinha: deixa a consulta lenta do SAP pronta em segundo plano.
    ApiService().precarregarLojinha().catchError((_) {});
    // Pedido da Lojinha na fila de integração (se ficou algum em andamento).
    LojinhaFilaService.instance
        .iniciar('${ApiService().colaboradorAtual?.id ?? ''}');
    // Pop-up de aniversário (natalício / tempo de empresa), 1x por dia.
    // Depois, os pop-ups de comunicado do endomkt (um por vez, sem sobrepor).
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      // Recém-admitido: contratos pendentes bloqueiam o app até serem assinados.
      await ContratosPendentes.verificar(context);
      if (!mounted) return;
      // Documentos institucionais que pedem aceite/assinatura (os obrigatórios bloqueiam o app).
      await PopupDocumento.verificar(context);
      if (!mounted) return;
      await PopupAniversario.verificar(context);
      if (mounted) await PopupComunicado.verificar(context);
    });
  }

  @override
  void dispose() {
    AppNavigator.tabIndex.removeListener(_onExternalTab);
    WidgetsBinding.instance.removeObserver(this);
    _timerAcesso?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _verificarAcesso();
      _registrarAcesso();
      ContratosPendentes.verificar(context);
      PopupDocumento.verificar(context);
      _enviarVisitasComercialPendentes();
    }
  }

  /// Roteirização do Comercial: envia as etapas gravadas sem sinal (se houver).
  Future<void> _enviarVisitasComercialPendentes() async {
    try {
      final o = ComercialVisitasOffline.instance;
      if (await o.temPendencia()) await o.sincronizar();
    } catch (_) {}
  }

  void _registrarAcesso() {
    final h = DateTime.now();
    final hoje =
        '${h.year}-${h.month.toString().padLeft(2, '0')}-${h.day.toString().padLeft(2, '0')}';
    if (_acessoRegistradoEm == hoje) return;
    _acessoRegistradoEm = hoje;
    ApiService().registrarAcessoApp();
  }

  /// Desligado ou bloqueado no painel: encerra a sessão. Se a conferência
  /// falhar (sem internet), não derruba ninguém.
  Future<void> _verificarAcesso() async {
    if (_encerrando) return;
    final api = ApiService();
    final colab = api.colaboradorAtual;
    if (colab == null) return;
    final ok =
        await api.verificarAcessoAtivo(colab.matricula, colab.empresa ?? '');
    if (ok != false || !mounted) return;
    _encerrando = true;
    await api.limparSessao();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Acesso encerrado'),
        content: const Text('Seu acesso ao sistema foi encerrado.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
        ],
      ),
    );
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  void _onExternalTab() => _onTabTap(AppNavigator.tabIndex.value);

  void _onTabTap(int index) {
    if (index == 1 && TelasConfig.instance.desligada('aniversariantes_colab')) index = 0;
    if (index == 4) {
      abrirMenuAtalhos(context);
      return;
    }
    // Tocar na Home estando nela: volta ao topo do feed.
    if (index == 0 && _selectedIndex == 0) feedTopoSinal.value++;
    if (_selectedIndex == 0 && index != 0) _feedSaiuEm = DateTime.now();
    if (index == 0 && _selectedIndex != 0) {
      final saiu = _feedSaiuEm;
      if (saiu == null || DateTime.now().difference(saiu) > const Duration(seconds: 15)) _feedVersao++;
    }
    setState(() {
      _selectedIndex = index;
      _visitadas.add(index);
    });
  }

  Widget _buildPage(int index) {
    if (!_visitadas.contains(index)) return const SizedBox.shrink();

    switch (index) {
      case 0:
        return FeedScreen(key: ValueKey('feed_$_feedVersao'));
      case 1:
        return const AniversariantesScreen();
      case 2:
        return const ServicosScreen();
      case 3:
        return const PessoasScreen();
      default:
        return const SizedBox.shrink();
    }
  }

  static Widget _navItem(IconData icon, String label, bool ativo) {
    final cor = ativo ? AppColors.magenta : AppColors.cinzaTexto;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: cor),
        const SizedBox(height: 2),
        Text(
          label,
          style: GoogleFonts.poppins(
            fontSize: 10,
            color: cor,
            fontWeight: ativo ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          ...List.generate(4, (index) {
            return Offstage(
              offstage: _selectedIndex != index,
              child: _buildPage(index),
            );
          }),
          // Flutua perto da barra inferior (não no topo) pra nunca ficar por
          // cima dos ícones de cabeçalho de cada aba (atualizar, sair etc).
          const Positioned(
            right: 16,
            bottom: 16,
            child: NotificacoesSino(),
          ),
          // Pedido da Lojinha sendo integrado ao SAP (à esquerda do sino).
          const Positioned(
            left: 16,
            right: 80,
            bottom: 16,
            child: LojinhaFilaCard(),
          ),
        ],
      ),
      bottomNavigationBar: ListenableBuilder(
        listenable: TelasConfig.instance,
        builder: (context, _) {
      // Aba Parabéns some quando 'aniversariantes_colab' está desligada / bloqueada (mesmo do web).
      final abas = TelasConfig.instance.desligada('aniversariantes_colab') ? const [0, 2, 3, 4] : const [0, 1, 2, 3, 4];
      final pos = abas.indexOf(_selectedIndex);
      return BottomNavigationBar(
        currentIndex: pos < 0 ? 0 : pos,
        onTap: (i) => _onTabTap(abas[i]),
        selectedItemColor: AppColors.magenta,
        unselectedItemColor: AppColors.cinzaTexto,
        type: BottomNavigationBarType.fixed,
        elevation: 12,
        showSelectedLabels: false,
        showUnselectedLabels: false,
        items: [
          const BottomNavigationBarItem(
            icon: ImageIcon(
              AssetImage('assets/pole+conectada.png'),
              size: 50,
            ),
            activeIcon: ImageIcon(
              AssetImage('assets/pole+conectada.png'),
              size: 50,
              color: AppColors.magenta,
            ),
            label: '',
          ),
          BottomNavigationBarItem(
            icon: _navItem(Icons.cake_outlined, 'Parabéns', false),
            activeIcon: _navItem(Icons.cake_rounded, 'Parabéns', true),
            label: '',
          ),
          BottomNavigationBarItem(
            icon: _navItem(Icons.grid_view_rounded, 'Serviços', false),
            activeIcon: _navItem(Icons.grid_view_rounded, 'Serviços', true),
            label: '',
          ),
          BottomNavigationBarItem(
            icon: _navItem(Icons.people_outline_rounded, 'Perfil', false),
            activeIcon: _navItem(Icons.people_rounded, 'Perfil', true),
            label: '',
          ),
          BottomNavigationBarItem(
            icon: _navItem(Icons.star_outline_rounded, 'Atalhos', false),
            activeIcon: _navItem(Icons.star_outline_rounded, 'Atalhos', false),
            label: '',
          ),
        ].asMap().entries.where((e) => abas.contains(e.key)).map((e) => e.value).toList(),
      );
        },
      ),
    );
  }
}