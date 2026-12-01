import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/app_theme.dart';

/// Contratos (ClickSign) que o colaborador recém-admitido precisa assinar antes de usar o app.
///
/// A RPC `meus_contratos_pendentes()` usa a sessão do app (x-app-session) e devolve só os contratos
/// ainda não assinados do próprio colaborador. Vazio = nada pendente.
class ContratosPendentes {
  ContratosPendentes._();

  static bool _aberta = false;

  /// `null` = não deu para conferir (rede/erro): quem chama NÃO deve bloquear o app.
  static Future<List<Map<String, dynamic>>?> buscar() async {
    try {
      final r = await Supabase.instance.client.rpc('meus_contratos_pendentes');
      if (r is! List) return null;
      return r.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {
      return null;
    }
  }

  /// Confere e, se houver pendentes, mostra a tela bloqueante por cima do app. Falhou = segue sem bloquear.
  static Future<void> verificar(BuildContext context) async {
    if (_aberta) return;
    final lista = await buscar();
    if (lista == null || lista.isEmpty || !context.mounted) return;
    _aberta = true;
    try {
      await Navigator.of(context, rootNavigator: true).push<void>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => ContratosPendentesScreen(inicial: lista),
        ),
      );
    } finally {
      _aberta = false;
    }
  }
}

class ContratosPendentesScreen extends StatefulWidget {
  final List<Map<String, dynamic>> inicial;
  const ContratosPendentesScreen({super.key, required this.inicial});

  @override
  State<ContratosPendentesScreen> createState() =>
      _ContratosPendentesScreenState();
}

class _ContratosPendentesScreenState extends State<ContratosPendentesScreen>
    with WidgetsBindingObserver {
  late List<Map<String, dynamic>> _lista = widget.inicial;
  bool _verificando = false;
  String? _aviso;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Ao voltar do navegador (depois de assinar), já confere sozinho.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _verificar(silencioso: true);
  }

  Future<void> _verificar({bool silencioso = false}) async {
    if (_verificando) return;
    setState(() {
      _verificando = true;
      if (!silencioso) _aviso = null;
    });
    final r = await ContratosPendentes.buscar();
    if (!mounted) return;
    if (r == null) {
      // Falha de rede/erro: não prende a pessoa fora do app.
      Navigator.of(context).pop();
      return;
    }
    if (r.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _lista = r;
      _verificando = false;
      if (!silencioso) {
        _aviso = 'Ainda há documentos sem assinatura. Assine todos para continuar.';
      }
    });
  }

  Future<void> _abrir(Map<String, dynamic> c) async {
    final url = c['url'] as String?;
    if (url == null || url.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Link de assinatura indisponível. Fale com o DP.'),
        backgroundColor: AppColors.erro,
      ));
      return;
    }
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Não foi possível abrir o documento.'),
        backgroundColor: AppColors.erro,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: AppColors.fundo,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  const SizedBox(height: 12),
                  Center(
                    child: Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: AppColors.laranjaOp10,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.draw_outlined,
                          size: 36, color: AppColors.laranja),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text('Falta pouco para começar!',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: AppColors.dark)),
                  const SizedBox(height: 8),
                  Text(
                      'Para usar o app, leia e assine os documentos abaixo. '
                      'A assinatura é feita pelo ClickSign.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(
                          fontSize: 13.5,
                          height: 1.5,
                          color: AppColors.cinzaTexto)),
                  const SizedBox(height: 24),
                  for (final c in _lista) _cartao(c),
                  if (_aviso != null) ...[
                    const SizedBox(height: 4),
                    Text(_aviso!,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.poppins(
                            fontSize: 12, color: AppColors.erro)),
                  ],
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 48,
                    child: ElevatedButton.icon(
                      onPressed: _verificando ? null : () => _verificar(),
                      icon: _verificando
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.refresh, size: 18),
                      label: Text('Já assinei, verificar',
                          style: GoogleFonts.poppins(
                              fontSize: 14, fontWeight: FontWeight.w600)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.laranja,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _cartao(Map<String, dynamic> c) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(children: [
        const Icon(Icons.description_outlined,
            size: 24, color: AppColors.cinzaTexto),
        const SizedBox(width: 12),
        Expanded(
          child: Text('${c['titulo'] ?? 'Documento'}',
              style: GoogleFonts.poppins(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.dark)),
        ),
        const SizedBox(width: 8),
        TextButton(
          onPressed: () => _abrir(c),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.laranja,
            backgroundColor: AppColors.laranjaOp10,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10)),
          ),
          child: Text('Ler e assinar',
              style: GoogleFonts.poppins(
                  fontSize: 12.5, fontWeight: FontWeight.w600)),
        ),
      ]),
    );
  }
}
