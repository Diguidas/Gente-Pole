import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:gentepole/core/app_theme.dart';
import 'package:gentepole/widgets/app_bar_gradiente.dart';
import 'comercial_acessos_screen.dart';
import 'comercial_roteirizacao_screen.dart';

/// Módulo Comercial: Acessos rápidos (links abertos dentro do app) e Roteirização (visitas com check-in/out).
class ComercialScreen extends StatefulWidget {
  const ComercialScreen({super.key});

  @override
  State<ComercialScreen> createState() => _ComercialScreenState();
}

class _ComercialScreenState extends State<ComercialScreen> {
  bool _roteirizacao = false;
  bool _carregando = true;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final r = await Supabase.instance.client.rpc('comercial_sou_roteirizacao');
      _roteirizacao = r == true;
    } catch (_) {}
    if (mounted) setState(() => _carregando = false);
  }

  Widget _opcao(IconData icone, String titulo, String sub, Widget tela) => Card(
        margin: const EdgeInsets.only(bottom: 14),
        child: ListTile(
          contentPadding: const EdgeInsets.all(16),
          leading: CircleAvatar(
            radius: 24,
            backgroundColor: AppColors.laranja.withValues(alpha: 0.12),
            child: Icon(icone, color: AppColors.laranja),
          ),
          title: Text(titulo, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(sub),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => tela)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppBarGradiente(titulo: 'Comercial'),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(20), children: [
              _opcao(Icons.bolt_outlined, 'Acessos rápidos', 'Links e sistemas do Comercial', const ComercialAcessosScreen()),
              if (_roteirizacao)
                _opcao(Icons.route_outlined, 'Roteirização', 'Registre suas visitas com check-in e check-out', const ComercialRoteirizacaoScreen()),
            ]),
    );
  }
}
