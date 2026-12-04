import 'package:supabase_flutter/supabase_flutter.dart';
import 'api_service.dart';

/// Ponto (espelho de batidas do RM) para o gestor — mesmas chamadas do web.
extension ApiServicePonto on ApiService {
  /// Batidas de [colaboradorId] no mês (edge function `ponto-batidas`, que consulta o RM).
  /// Devolve `{ok, dias:[{data, batidas:[...]}], total}` ou `{ok:false, mensagem}`.
  Future<Map<String, dynamic>> buscarPontoBatidas({
    required int colaboradorId,
    required int ano,
    required int mes,
  }) async {
    const falha = {
      'ok': false,
      'mensagem': 'Não foi possível buscar o ponto agora. Tente de novo.'
    };
    try {
      final res = await Supabase.instance.client.functions.invoke('ponto-batidas',
          body: {'colaboradorId': colaboradorId, 'ano': ano, 'mes': mes});
      final d = res.data;
      return d is Map ? Map<String, dynamic>.from(d) : falha;
    } on FunctionException catch (e) {
      final d = e.details;
      if (d is Map) {
        final m = Map<String, dynamic>.from(d);
        return {'ok': false, 'mensagem': m['mensagem'] ?? m['error'] ?? falha['mensagem']};
      }
      return falha;
    } catch (_) {
      return falha;
    }
  }

  /// Carga horária mensal em minutos (MONTHLYWORKSHIFT do RM; 13200 = 220 h). null = não sincronizada.
  Future<int?> cargaHorariaMensalMin(int colaboradorId) async {
    try {
      final r = await Supabase.instance.client
          .from('colaboradores')
          .select('carga_horaria_mensal_min')
          .eq('id', colaboradorId)
          .maybeSingle();
      final v = r?['carga_horaria_mensal_min'];
      return v is num && v > 0 ? v.toInt() : null;
    } catch (_) {
      return null;
    }
  }
}
