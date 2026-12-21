import 'package:supabase_flutter/supabase_flutter.dart';
import 'api_service.dart';

extension ApiServicePerfil on ApiService {
  /// Jornada atual do colaborador (horario_trabalho, vindo do RM), lida na hora.
  Future<String?> buscarHorarioTrabalho(int colaboradorId) async {
    final res = await Supabase.instance.client
        .from('colaboradores')
        .select('horario_trabalho')
        .eq('id', colaboradorId)
        .maybeSingle();
    final h = (res?['horario_trabalho'] as String?)?.trim();
    return (h == null || h.isEmpty) ? null : h;
  }
}
