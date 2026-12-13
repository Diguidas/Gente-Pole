import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'api_service.dart';

/// Comercial > Roteirização offline.
///
/// Cada etapa da visita (iniciar, check-in, formulário, check-out, finalizar) é gravada NO APARELHO, com a hora e o
/// GPS do aparelho, e enviada ao servidor quando houver sinal (`comercial_visita_sincronizar`, idempotente: o
/// `client_id` da visita evita duplicar e reenviar não sobrescreve o que já chegou).
/// Também guarda a última lista de visitas e o formulário para a tela abrir sem internet.
class ComercialVisitasOffline {
  ComercialVisitasOffline._();
  static final ComercialVisitasOffline instance = ComercialVisitasOffline._();

  /// Soma 1 a cada mudança nos dados locais (a tela escuta e recarrega).
  final ValueNotifier<int> mudou = ValueNotifier(0);
  bool _sincronizando = false;

  String get _sufixo => '${ApiService().colaboradorAtual?.id ?? 'x'}';
  String get _kLocais => 'comercial_visitas_locais_$_sufixo';
  String get _kVisitas => 'comercial_visitas_cache_$_sufixo';
  String get _kForm => 'comercial_form_cache_$_sufixo';

  // ── Visitas gravadas no aparelho ──────────────────────────────────────────

  Future<List<Map<String, dynamic>>> locais() async {
    final p = await SharedPreferences.getInstance();
    final s = p.getString(_kLocais);
    if (s == null || s.isEmpty) return [];
    try {
      return List<Map<String, dynamic>>.from((jsonDecode(s) as List).map((e) => Map<String, dynamic>.from(e as Map)));
    } catch (_) {
      return [];
    }
  }

  Future<void> _gravarLocais(List<Map<String, dynamic>> l) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kLocais, jsonEncode(l));
    mudou.value++;
  }

  Future<bool> temPendencia() async => (await locais()).any((v) => v['pendente'] == true);

  static String _novoId() {
    final r = Random.secure();
    final b = List<int>.generate(16, (_) => r.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    String h(int i) => b[i].toRadixString(16).padLeft(2, '0');
    return '${h(0)}${h(1)}${h(2)}${h(3)}-${h(4)}${h(5)}-${h(6)}${h(7)}-${h(8)}${h(9)}-${h(10)}${h(11)}${h(12)}${h(13)}${h(14)}${h(15)}';
  }

  static String _agora() => DateTime.now().toUtc().toIso8601String();

  Future<Map<String, dynamic>> iniciar({required String titulo, int? formularioId, required double lat, required double lng}) async {
    final l = await locais();
    final v = <String, dynamic>{
      'client_id': _novoId(),
      'titulo': titulo,
      'formulario_id': formularioId,
      'status': 'iniciada',
      'inicio_em': _agora(),
      'inicio_lat': lat,
      'inicio_lng': lng,
      'pendente': true,
    };
    l.insert(0, v);
    await _gravarLocais(l);
    return v;
  }

  /// Garante que a visita [v] (vinda do servidor, ex.: iniciada antes do modo offline) exista também no aparelho,
  /// para poder registrar as próximas etapas. Devolve o `client_id`.
  Future<String> garantirLocal(Map<String, dynamic> v) async {
    final l = await locais();
    final cid = v['client_id']?.toString();
    if (cid != null && l.any((x) => x['client_id'] == cid)) return cid;
    final novo = Map<String, dynamic>.from(v);
    novo['client_id'] = cid ?? _novoId();
    novo['pendente'] = false;
    l.insert(0, novo);
    await _gravarLocais(l);
    return '${novo['client_id']}';
  }

  /// Registra uma etapa da visita [clientId]. [etapa]: checkin | responder | pular | checkout | finalizar.
  Future<void> registrar(String clientId, String etapa, {double? lat, double? lng, List<Map<String, dynamic>>? respostas}) async {
    final l = await locais();
    final i = l.indexWhere((v) => v['client_id'] == clientId);
    if (i < 0) return;
    final v = l[i];
    final agora = _agora();
    switch (etapa) {
      case 'checkin':
        v..['checkin_em'] = agora..['checkin_lat'] = lat..['checkin_lng'] = lng..['status'] = 'em_visita';
      case 'responder':
        v..['respondido_em'] = agora..['respostas'] = respostas..['status'] = 'respondida';
      case 'pular':
        v..['respondido_em'] = agora..['status'] = 'respondida';
      case 'checkout':
        v..['checkout_em'] = agora..['checkout_lat'] = lat..['checkout_lng'] = lng..['status'] = 'saiu';
      case 'finalizar':
        v..['fim_em'] = agora..['fim_lat'] = lat..['fim_lng'] = lng..['status'] = 'finalizada';
    }
    v['pendente'] = true;
    v.remove('erro');
    await _gravarLocais(l);
  }

  // ── Envio ─────────────────────────────────────────────────────────────────

  static const _camposEnvio = [
    'id',
    'client_id', 'titulo', 'formulario_id', 'inicio_em', 'inicio_lat', 'inicio_lng', 'checkin_em', 'checkin_lat', 'checkin_lng',
    'respondido_em', 'respostas', 'checkout_em', 'checkout_lat', 'checkout_lng', 'fim_em', 'fim_lat', 'fim_lng', 'offline',
  ];

  /// Envia o que está pendente. Devolve quantas visitas subiram. Sem sinal: mantém tudo no aparelho e marca a visita como
  /// "registrada offline". Erro do servidor (ex.: já existe outra visita em andamento) fica em `erro` na visita.
  Future<int> sincronizar() async {
    if (_sincronizando) return 0;
    _sincronizando = true;
    var enviadas = 0;
    try {
      var l = await locais();
      for (final v in List<Map<String, dynamic>>.from(l.where((v) => v['pendente'] == true))) {
        final payload = {for (final k in _camposEnvio) if (v[k] != null) k: v[k]};
        try {
          await Supabase.instance.client.rpc('comercial_visita_sincronizar', params: {'p': payload}).timeout(const Duration(seconds: 12));
          enviadas++;
          l = await locais();
          final i = l.indexWhere((x) => x['client_id'] == v['client_id']);
          if (i >= 0) {
            // Mudou durante o envio (nova etapa gravada)? continua pendente.
            final igual = _camposEnvio.every((k) => '${l[i][k]}' == '${v[k]}');
            if (igual && l[i]['status'] == 'finalizada') {
              l.removeAt(i);
            } else if (igual) {
              l[i]..['pendente'] = false..remove('erro');
            }
            await _gravarLocais(l);
          }
        } on PostgrestException catch (e) {
          l = await locais();
          final i = l.indexWhere((x) => x['client_id'] == v['client_id']);
          if (i >= 0) {
            l[i]['erro'] = e.message;
            await _gravarLocais(l);
          }
        } catch (_) {
          // sem sinal / tempo esgotado: guarda e tenta de novo depois
          l = await locais();
          final i = l.indexWhere((x) => x['client_id'] == v['client_id']);
          if (i >= 0 && l[i]['offline'] != true) {
            l[i]['offline'] = true;
            await _gravarLocais(l);
          }
          break;
        }
      }
    } finally {
      _sincronizando = false;
    }
    return enviadas;
  }

  // ── Cache de leitura (tela abre sem internet) ─────────────────────────────

  Future<void> salvarCache({required List<Map<String, dynamic>> visitas, required Map<String, dynamic>? form}) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kVisitas, jsonEncode(visitas));
    await p.setString(_kForm, jsonEncode({'form': form}));
  }

  Future<List<Map<String, dynamic>>> visitasCache() async {
    final s = (await SharedPreferences.getInstance()).getString(_kVisitas);
    if (s == null) return [];
    try {
      return List<Map<String, dynamic>>.from((jsonDecode(s) as List).map((e) => Map<String, dynamic>.from(e as Map)));
    } catch (_) {
      return [];
    }
  }

  /// `null` = nunca baixado; `{'form': null}` = baixado e não há formulário; `{'form': {...}}` = com formulário.
  Future<Map<String, dynamic>?> formCache() async {
    final s = (await SharedPreferences.getInstance()).getString(_kForm);
    if (s == null) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(s) as Map);
    } catch (_) {
      return null;
    }
  }
}
