import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:gentepole/core/app_theme.dart';
import 'package:gentepole/widgets/app_bar_gradiente.dart';
import 'package:gentepole/services/comercial_visitas_offline.dart';
import 'comercial_widgets.dart';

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

class _ComercialRoteirizacaoScreenState extends State<ComercialRoteirizacaoScreen> with WidgetsBindingObserver {
  final _off = ComercialVisitasOffline.instance;
  bool _carregando = true, _ocupado = false;
  bool _semConexao = false; // a última busca ao servidor falhou: mostrando o que está salvo no aparelho
  bool _formBaixado = false; // o formulário já foi baixado alguma vez (precisa disso para iniciar offline)
  List<Map<String, dynamic>> _visitas = [];
  Map<String, dynamic>? _form;
  final _resp = <int, String>{};
  Timer? _timer, _timerEnvio;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _off.mudou.addListener(_aoMudarLocal);
    _carregar();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _ativa != null) setState(() {});
    });
    // Enquanto a tela está aberta, tenta enviar o que ficou pendente (sem sinal) a cada 20 s.
    _timerEnvio = Timer.periodic(const Duration(seconds: 20), (_) async {
      if (mounted && !_ocupado && await _off.temPendencia()) _carregar(silencioso: true);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _off.mudou.removeListener(_aoMudarLocal);
    _timer?.cancel();
    _timerEnvio?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _carregar(silencioso: true);
  }

  void _aoMudarLocal() {
    if (mounted) _montarLista();
  }

  /// Junta o que veio do servidor (ou do cache) com o que está só no aparelho: o aparelho manda.
  Future<void> _montarLista({List<Map<String, dynamic>>? doServidor}) async {
    final locais = await _off.locais();
    final ids = {for (final x in locais) '${x['client_id']}'};
    final base = doServidor ?? _visitasServidor;
    _visitasServidor = base;
    final lista = [
      ...locais,
      ...base.where((x) => x['client_id'] == null || !ids.contains('${x['client_id']}')),
    ];
    if (mounted) setState(() => _visitas = lista);
  }

  List<Map<String, dynamic>> _visitasServidor = [];

  bool get _temPendente => _visitas.any((v) => v['pendente'] == true);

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

  /// Busca no servidor; sem sinal, abre com o que está salvo no aparelho. Com sinal, antes envia o que ficou pendente.
  Future<void> _carregar({bool silencioso = false}) async {
    var ok = false;
    try {
      var r = await _db.rpc('comercial_minhas_visitas', params: {'p_limite': 30}).timeout(const Duration(seconds: 10));
      if (await _off.temPendencia() && await _off.sincronizar() > 0) {
        r = await _db.rpc('comercial_minhas_visitas', params: {'p_limite': 30}).timeout(const Duration(seconds: 10));
      }
      final f = await _db.rpc('comercial_meu_formulario').timeout(const Duration(seconds: 10));
      _form = f is Map ? Map<String, dynamic>.from(f) : null;
      final lista = List<Map<String, dynamic>>.from(r as List);
      await _off.salvarCache(visitas: lista, form: _form);
      _formBaixado = true;
      _visitasServidor = lista;
      ok = true;
    } catch (e) {
      final cv = await _off.visitasCache();
      final cf = await _off.formCache();
      _visitasServidor = cv;
      _formBaixado = cf != null;
      final f = cf?['form'];
      _form = f is Map ? Map<String, dynamic>.from(f) : null;
      if (!silencioso && e is PostgrestException) _aviso('Erro ao carregar: ${e.message}', erro: true);
    }
    _semConexao = !ok;
    await _montarLista(doServidor: _visitasServidor);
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

  /// Grava a etapa NO APARELHO (hora e GPS do aparelho) e tenta enviar em seguida; sem sinal, fica na fila.
  Future<void> _etapa(String etapa, String clientId) async {
    setState(() => _ocupado = true);
    try {
      final pos = await _posicao();
      await _off.registrar(clientId, etapa, lat: pos.latitude, lng: pos.longitude);
      await _enviarEmSegundoPlano();
    } catch (e) {
      _aviso(e is PostgrestException ? e.message : '$e', erro: true);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _enviarEmSegundoPlano() async {
    final n = await _off.sincronizar();
    if (n > 0) {
      _carregar(silencioso: true);
    } else if (mounted) {
      setState(() => _semConexao = true);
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
    if (_ativa != null) {
      _aviso('Você já tem uma visita em andamento. Finalize-a antes de iniciar outra.', erro: true);
      return;
    }
    if (!_formBaixado) {
      _aviso('Conecte-se à internet uma vez para baixar o formulário da visita e depois use offline.', erro: true);
      return;
    }
    setState(() => _ocupado = true);
    try {
      final pos = await _posicao();
      final fid = (_form?['id'] as num?)?.toInt();
      await _off.iniciar(titulo: t, formularioId: fid, lat: pos.latitude, lng: pos.longitude);
      await _enviarEmSegundoPlano();
    } catch (e) {
      _aviso(e is PostgrestException ? e.message : '$e', erro: true);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _salvarFormulario(Map<String, dynamic> v0) async {
    final v = {...v0, 'client_id': await _off.garantirLocal(v0)};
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
      await _off.registrar('${v['client_id']}', perguntas.isEmpty ? 'pular' : 'responder', respostas: perguntas.isEmpty ? null : respostas);
      _resp.clear();
      await _enviarEmSegundoPlano();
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

  /// Aviso no topo: sem conexão e/ou etapas aguardando envio.
  Widget _faixaOffline() {
    final erro = _visitas.map((x) => x['erro']).whereType<String>().firstOrNull;
    final pend = _visitas.where((x) => x['pendente'] == true).length;
    final texto = erro != null
        ? 'Não foi possível enviar: $erro'
        : pend > 0
            ? 'Sem conexão: sua visita está salva no aparelho e será enviada assim que voltar o sinal (com a hora e o GPS de cada etapa).'
            : 'Sem conexão: mostrando o que está salvo no aparelho. Você pode continuar a visita normalmente.';
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: erro != null ? Colors.red[50] : Colors.orange[50], borderRadius: BorderRadius.circular(10), border: Border.all(color: erro != null ? Colors.red[200]! : Colors.orange[200]!)),
      child: Row(children: [
        Icon(erro != null ? Icons.error_outline : Icons.cloud_off_outlined, color: erro != null ? Colors.red[700] : Colors.orange[800]),
        const SizedBox(width: 10),
        Expanded(child: Text(texto, style: const TextStyle(fontSize: 12.5))),
        if (pend > 0) TextButton(onPressed: _ocupado ? null : () => _carregar(), child: const Text('Enviar')),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = _ativa;
    final status = '${v?['status']}';
    return Scaffold(
      backgroundColor: corFundoComercial,
      appBar: const AppBarGradiente(titulo: 'Roteirização'),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(20), children: [
              if (_semConexao || _temPendente) _faixaOffline(),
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
                if (status == 'iniciada') _botao('Fazer check-in', Icons.login, () async => _etapa('checkin', await _off.garantirLocal(v))),
                if (status == 'em_visita') ...[
                  Text('Check-in feito em ${_fmtDh(v['checkin_em'])}. Responda o formulário:'),
                  const SizedBox(height: 12),
                  for (final p in List<Map<String, dynamic>>.from((_form?['perguntas'] as List?) ?? [])) ...[
                    _campo(p),
                    const SizedBox(height: 12),
                  ],
                  _botao('Salvar respostas', Icons.check, () => _salvarFormulario(v)),
                ],
                if (status == 'respondida') _botao('Fazer check-out', Icons.logout, () async => _etapa('checkout', await _off.garantirLocal(v))),
                if (status == 'saiu') _botao('Finalizar visita', Icons.flag, () async => _etapa('finalizar', await _off.garantirLocal(v))),
              ],
              const SizedBox(height: 28),
              const Text('Minhas visitas', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              const SizedBox(height: 8),
              for (final x in _visitas.where((x) => x['status'] == 'finalizada'))
                CartaoComercial(
                  icone: Icons.place_outlined,
                  titulo: '${x['titulo']}',
                  subtitulo: '${_fmtDh(x['inicio_em'])} → ${_fmtDh(x['fim_em'])}',
                  compacto: true,
                  trailing: x['pendente'] == true
                      ? const Tooltip(message: 'Aguardando envio', child: Icon(Icons.cloud_upload_outlined, color: Colors.orange))
                      : (x['registrado_offline'] == true || x['offline'] == true)
                          ? const Tooltip(message: 'Registrada offline', child: Icon(Icons.cloud_done_outlined, color: Colors.grey))
                          : null,
                ),
            ]),
    );
  }
}
