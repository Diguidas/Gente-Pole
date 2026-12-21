import 'dart:typed_data';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'api_service.dart';

/// Documentos institucionais com aceite / assinatura (mesmas RPCs do web).
extension ApiServiceDocumentos on ApiService {
  SupabaseClient get _sb => Supabase.instance.client;

  /// Documentos que valem para mim (já filtrados por empresa/unidade/setor/pessoa
  /// no banco), com a minha resposta e se ainda estão pendentes.
  Future<List<Map<String, dynamic>>> documentosParaMim() async {
    final res = await _sb.rpc('documentos_para_mim');
    return List<Map<String, dynamic>>.from(res as List);
  }

  /// Documentos pendentes que abrem como pop-up (os obrigatórios bloqueiam o app).
  Future<List<Map<String, dynamic>>> documentosPopupPendentes() async {
    final todos = await documentosParaMim();
    return [
      for (final d in todos)
        if (d['pendente'] == true && d['exibir_popup'] == true) d
    ];
  }

  /// Registra a minha decisão: 'assinou' (com a imagem), 'aceitou', 'recusou' ou 'ciente'.
  Future<void> decidirDocumento({
    required int documentoId,
    required String decisao,
    Uint8List? assinaturaPng,
    Map<String, dynamic>? metricas,
    String? motivo,
  }) async {
    String? path;
    if (decisao == 'assinou') {
      final meuId = colaboradorAtual?.id;
      if (assinaturaPng == null || meuId == null) {
        throw Exception('Assinatura vazia.');
      }
      path = '$documentoId/$meuId/${DateTime.now().millisecondsSinceEpoch}.png';
      await _sb.storage.from('assinaturas-documentos').uploadBinary(
            path,
            assinaturaPng,
            fileOptions:
                const FileOptions(contentType: 'image/png', upsert: false),
          );
    }
    String aparelho = defaultTargetPlatform == TargetPlatform.iOS
        ? 'iOS'
        : defaultTargetPlatform == TargetPlatform.android
            ? 'Android'
            : defaultTargetPlatform.name;
    try {
      final info = await PackageInfo.fromPlatform();
      aparelho = '$aparelho · app ${info.version}+${info.buildNumber}';
    } catch (_) {}
    try {
      await _sb.rpc('documento_decidir', params: {
        'p_documento': documentoId,
        'p_decisao': decisao,
        'p_assinatura_path': path,
        'p_motivo': motivo,
        'p_dispositivo': aparelho,
        'p_metricas': metricas,
      });
    } on PostgrestException catch (e) {
      throw Exception(e.message);
    }
  }

  /// Link temporário da minha assinatura / do PDF assinado (para rever depois).
  Future<String?> linkArquivoDocumento(String bucket, String path) async {
    try {
      return await _sb.storage.from(bucket).createSignedUrl(path, 600);
    } catch (_) {
      return null;
    }
  }
}
