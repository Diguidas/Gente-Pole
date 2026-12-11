import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:gentepole/core/app_theme.dart';
import 'package:gentepole/widgets/app_bar_gradiente.dart';

/// Comercial > Acessos rápidos: links cadastrados no painel (Comercial > Acessos rápidos),
/// abertos dentro do app.
class ComercialAcessosScreen extends StatefulWidget {
  const ComercialAcessosScreen({super.key});

  @override
  State<ComercialAcessosScreen> createState() => _ComercialAcessosScreenState();
}

class _ComercialAcessosScreenState extends State<ComercialAcessosScreen> {
  List<Map<String, dynamic>> _links = [];
  bool _carregando = true;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final r = await Supabase.instance.client.from('comercial_links').select().eq('ativo', true).order('ordem').order('id');
      _links = List<Map<String, dynamic>>.from(r as List);
    } catch (_) {}
    if (mounted) setState(() => _carregando = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppBarGradiente(titulo: 'Acessos rápidos'),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : _links.isEmpty
              ? const Center(child: Text('Nenhum acesso cadastrado.'))
              : RefreshIndicator(
                  onRefresh: _carregar,
                  child: ListView(padding: const EdgeInsets.all(20), children: [
                    for (final l in _links)
                      Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          leading: const Icon(Icons.bolt_outlined, color: AppColors.laranja),
                          title: Text('${l['nome']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => _LinkWebScreen(nome: '${l['nome']}', url: '${l['url']}')),
                          ),
                        ),
                      ),
                  ]),
                ),
    );
  }
}

/// Abre o link dentro do app (na web, que não tem WebView embutida, abre em nova aba).
class _LinkWebScreen extends StatefulWidget {
  final String nome, url;
  const _LinkWebScreen({required this.nome, required this.url});

  @override
  State<_LinkWebScreen> createState() => _LinkWebScreenState();
}

class _LinkWebScreenState extends State<_LinkWebScreen> {
  WebViewController? _controller;
  bool _carregando = true;
  bool _erro = false;

  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await launchUrl(Uri.parse(widget.url), webOnlyWindowName: '_blank');
        if (mounted) Navigator.pop(context);
      });
      return;
    }
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onPageStarted: (_) {
          if (mounted) setState(() {
            _carregando = true;
            _erro = false;
          });
        },
        onPageFinished: (_) {
          if (mounted) setState(() => _carregando = false);
        },
        onWebResourceError: (e) {
          if ((e.isForMainFrame ?? true) && mounted) {
            setState(() {
              _erro = true;
              _carregando = false;
            });
          }
        },
      ))
      ..loadRequest(Uri.parse(widget.url));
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
          titulo: widget.nome,
          actions: [
            IconButton(tooltip: 'Recarregar', icon: const Icon(Icons.refresh, color: Colors.white), onPressed: () => c?.reload()),
          ],
        ),
        body: c == null
            ? const Center(child: CircularProgressIndicator())
            : Stack(children: [
                if (!_erro) WebViewWidget(controller: c),
                if (_erro)
                  Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.wifi_off, size: 40),
                      const SizedBox(height: 12),
                      const Text('Não foi possível abrir o link.'),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: () {
                          setState(() {
                            _erro = false;
                            _carregando = true;
                          });
                          c.loadRequest(Uri.parse(widget.url));
                        },
                        child: const Text('Tentar de novo'),
                      ),
                    ]),
                  ),
                if (_carregando && !_erro) const LinearProgressIndicator(),
              ]),
      ),
    );
  }
}
