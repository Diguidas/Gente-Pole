import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:gentepole/core/app_theme.dart';
import 'package:gentepole/widgets/app_bar_gradiente.dart';

SupabaseClient get _db => Supabase.instance.client;

String _fmtDh(dynamic v) {
  final d = DateTime.tryParse('${v ?? ''}')?.toLocal();
  if (d == null) return '—';
  String p(int n) => n.toString().padLeft(2, '0');
  return '${p(d.day)}/${p(d.month)} ${p(d.hour)}:${p(d.minute)}';
}

String _cron(Duration d) {
  String p(int n) => n.toString().padLeft(2, '0');
  return '${p(d.inHours)}:${p(d.inMinutes % 60)}:${p(d.inSeconds % 60)}';
}

/// Comercial > Roteirização: iniciar visita -> check-in -> formulário -> check-out -> finalizar.
/// Cada etapa grava data/hora e latitude/longitude.
class ComercialRoteirizacaoScreen extends StatefulWidget {
  const ComercialRoteirizacaoScreen({super.key});

  @override
  State<ComercialRoteirizacaoScreen> createState() => _ComercialRoteirizacaoScreenState();
}

class _ComercialRoteirizacaoScreenState extends State<ComercialRoteirizacaoScreen> {
  bool _carregando = true, _ocupado = false;
  List<Map<String, dynamic>> _visitas = [];
  Map<String, dynamic>? _form;
  final _resp = <int, String>{};
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _carregar();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _ativa != null) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Map<String, dynamic>? get _ativa {
    for (final v in _visitas) {
      if (v['status'] != 'finalizada') return v;
    }
    return null;
  }

  void _aviso(String msg, {bool erro = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: erro ? Colors.red[700] : Colors.green[700]));
  }

  Future<void> _carregar() async {
    try {
      final r = await _db.rpc('comercial_minhas_visitas', params: {'p_limite': 30});
      _visitas = List<Map<String, dynamic>>.from(r as List);
      final f = await _db.rpc('comercial_meu_formulario');
      _form = f is Map ? Map<String, dynamic>.from(f) : null;
    } catch (e) {
      _aviso('Erro ao carregar: $e', erro: true);
    }
    if (mounted) setState(() => _carregando = false);
  }

  /// Posição atual, pedindo permissão se preciso. Lança mensagem amigável se não der.
  Future<Position> _posicao() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw 'Ative a localização (GPS) do aparelho.';
    }
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
      throw 'Permita o acesso à localização para registrar a visita.';
    }
    return Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 25)));
  }

  Future<void> _etapa(String rpc, Map<String, dynamic> params) async {
    setState(() => _ocupado = true);
    try {
      final pos = await _posicao();
      await _db.rpc(rpc, params: {...params, 'p_lat': pos.latitude, 'p_lng': pos.longitude});
      await _carregar();
    } catch (e) {
      _aviso(e is PostgrestException ? e.message : '$e', erro: true);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _iniciar() async {
    final c = TextEditingController();
    final t = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nova visita'),
        content: TextField(controller: c, autofocus: true, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Título da visita (ex.: cliente)')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Iniciar')),
        ],
      ),
    );
    if (t == null || t.isEmpty) return;
    await _etapa('comercial_visita_iniciar', {'p_titulo': t});
  }

  Future<void> _salvarFormulario(Map<String, dynamic> v) async {
    final perguntas = List<Map<String, dynamic>>.from((_form?['perguntas'] as List?) ?? []);
    final respostas = <Map<String, dynamic>>[];
    for (final p in perguntas) {
      final r = (_resp[(p['id'] as num).toInt()] ?? '').trim();
      if (r.isEmpty && p['obrigatoria'] == true) {
        _aviso('Responda: ${p['texto']}', erro: true);
        return;
      }
      respostas.add({'pergunta_id': p['id'], 'pergunta': p['texto'], 'resposta': r.isEmpty ? null : r});
    }
    setState(() => _ocupado = true);
    try {
      if (perguntas.isEmpty) {
        await _db.rpc('comercial_visita_pular_formulario', params: {'p_id': v['id']});
      } else {
        await _db.rpc('comercial_visita_responder', params: {'p_id': v['id'], 'p_respostas': respostas});
      }
      _resp.clear();
      await _carregar();
    } catch (e) {
      _aviso(e is PostgrestException ? e.message : '$e', erro: true);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Widget _botao(String texto, IconData icone, VoidCallback onTap) => SizedBox(
        height: 54,
        child: ElevatedButton.icon(
          onPressed: _ocupado ? null : onTap,
          icon: _ocupado ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(icone),
          label: Text(texto, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        ),
      );

  Widget _campo(Map<String, dynamic> p) {
    final id = (p['id'] as num).toInt();
    final rotulo = '${p['texto']}${p['obrigatoria'] == true ? ' *' : ''}';
    final deco = InputDecoration(labelText: rotulo, border: const OutlineInputBorder());
    switch ('${p['tipo']}') {
      case 'sim_nao':
        return DropdownButtonFormField<String>(
          initialValue: _resp[id],
          decoration: deco,
          items: const [DropdownMenuItem(value: 'Sim', child: Text('Sim')), DropdownMenuItem(value: 'Não', child: Text('Não'))],
          onChanged: (x) => _resp[id] = x ?? '',
        );
      case 'escolha':
        return DropdownButtonFormField<String>(
          initialValue: _resp[id],
          isExpanded: true,
          decoration: deco,
          items: [for (final o in (p['opcoes'] as List? ?? [])) DropdownMenuItem(value: '$o', child: Text('$o'))],
          onChanged: (x) => _resp[id] = x ?? '',
        );
      default:
        return TextFormField(
          initialValue: _resp[id],
          keyboardType: p['tipo'] == 'numero' ? TextInputType.number : TextInputType.multiline,
          maxLines: p['tipo'] == 'texto' ? 3 : 1,
          decoration: deco,
          onChanged: (x) => _resp[id] = x,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = _ativa;
    final status = '${v?['status']}';
    return Scaffold(
      appBar: const AppBarGradiente(titulo: 'Roteirização'),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(20), children: [
              if (v == null) ...[
                const Text('Nenhuma visita em andamento.'),
                const SizedBox(height: 12),
                _botao('Iniciar nova visita', Icons.play_arrow, _iniciar),
              ] else ...[
                Text('${v['titulo']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20)),
                const SizedBox(height: 4),
                Text(_cron(DateTime.now().difference(DateTime.tryParse('${v['inicio_em']}') ?? DateTime.now())),
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 36, color: AppColors.laranja)),
                Text('Iniciada em ${_fmtDh(v['inicio_em'])}', style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 18),
                if (status == 'iniciada') _botao('Fazer check-in', Icons.login, () => _etapa('comercial_visita_checkin', {'p_id': v['id']})),
                if (status == 'em_visita') ...[
                  Text('Check-in feito em ${_fmtDh(v['checkin_em'])}. Responda o formulário:'),
                  const SizedBox(height: 12),
                  for (final p in List<Map<String, dynamic>>.from((_form?['perguntas'] as List?) ?? [])) ...[
                    _campo(p),
                    const SizedBox(height: 12),
                  ],
                  _botao('Salvar respostas', Icons.check, () => _salvarFormulario(v)),
                ],
                if (status == 'respondida') _botao('Fazer check-out', Icons.logout, () => _etapa('comercial_visita_checkout', {'p_id': v['id']})),
                if (status == 'saiu') _botao('Finalizar visita', Icons.flag, () => _etapa('comercial_visita_finalizar', {'p_id': v['id']})),
              ],
              const SizedBox(height: 28),
              const Text('Minhas visitas', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              const SizedBox(height: 8),
              for (final x in _visitas.where((x) => x['status'] == 'finalizada'))
                Card(
                  child: ListTile(
                    dense: true,
                    title: Text('${x['titulo']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('${_fmtDh(x['inicio_em'])} → ${_fmtDh(x['fim_em'])}'),
                  ),
                ),
            ]),
    );
  }
}
