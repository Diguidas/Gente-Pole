import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:gentepole/widgets/app_bar_gradiente.dart';

const _urlBazar = 'https://bazarsustentavel.polealimentos.com.br/';

/// Bazar Sustentável: abre o site do bazar dentro do app.
/// Na versão web (que não tem WebView embutida) abre em nova aba.
class BazarSustentavelScreen extends StatefulWidget {
  const BazarSustentavelScreen({super.key});

  @override
  State<BazarSustentavelScreen> createState() => _BazarSustentavelScreenState();
}

class _BazarSustentavelScreenState extends State<BazarSustentavelScreen> {
  WebViewController? _controller;
  bool _carregando = true;
  bool _erro = false;

  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await launchUrl(Uri.parse(_urlBazar), webOnlyWindowName: '_blank');
        if (mounted) Navigator.pop(context);
      });
      return;
    }
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (mounted)
              setState(() {
                _carregando = true;
                _erro = false;
              });
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _carregando = false);
          },
          onWebResourceError: (e) {
            if (e.isForMainFrame ?? true) {
              if (mounted)
                setState(() {
                  _erro = true;
                  _carregando = false;
                });
            }
          },
        ),
      )
      ..loadRequest(Uri.parse(_urlBazar));
  }

  Future<void> _voltar() async {
    final c = _controller;
    if (c != null && await c.canGoBack()) {
      await c.goBack();
    } else if (mounted) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _voltar();
      },
      child: Scaffold(
        appBar: AppBarGradiente(
          titulo: 'Bazar Sustentável',
          actions: [
            IconButton(
              tooltip: 'Recarregar',
              icon: const Icon(Icons.refresh, color: Colors.white),
              onPressed: () => c?.reload(),
            ),
          ],
        ),
        body: c == null
            ? const Center(child: CircularProgressIndicator())
            : Stack(
                children: [
                  if (!_erro) WebViewWidget(controller: c),
                  if (_erro)
                    Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.wifi_off, size: 40),
                          const SizedBox(height: 12),
                          const Text('Não foi possível abrir o Bazar.'),
                          const SizedBox(height: 12),
                          ElevatedButton(
                            onPressed: () {
                              setState(() {
                                _erro = false;
                                _carregando = true;
                              });
                              c.loadRequest(Uri.parse(_urlBazar));
                            },
                            child: const Text('Tentar de novo'),
                          ),
                        ],
                      ),
                    ),
                  if (_carregando && !_erro) const LinearProgressIndicator(),
                ],
              ),
      ),
    );
  }
}
