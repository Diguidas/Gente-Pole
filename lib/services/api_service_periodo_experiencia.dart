import 'package:supabase_flutter/supabase_flutter.dart';
import 'api_service.dart';

/// Painel "Concluídas" do Período de Experiência (gestor) — mesmas tabelas do web.
extension ApiServicePeriodoExperiencia on ApiService {
  /// Respostas do colaborador à pesquisa "Período de Experiência" (a mais recente de cada um).
  /// Devolve colaboradorId → `{respondido_em, itens:[{texto,tipo,ordem,valor_texto,valor_numero}]}`.
  Future<Map<int, Map<String, dynamic>>> listarRespostasPesquisaPeriodoExperiencia(
      List<int> colaboradorIds) async {
    if (colaboradorIds.isEmpty) return {};
    final c = Supabase.instance.client;
    final pesquisa = await c
        .from('pesquisas')
        .select('id')
        .eq('tipo', 'periodo_experiencia')
        .order('criado_em', ascending: false)
        .limit(1)
        .maybeSingle();
    if (pesquisa == null) return {};
    final pesquisaId = pesquisa['id'] as int;

    final cabecalhos = <Map<String, dynamic>>[];
    for (var i = 0; i < colaboradorIds.length; i += 150) {
      final lote = colaboradorIds.sublist(
          i, i + 150 > colaboradorIds.length ? colaboradorIds.length : i + 150);
      cabecalhos.addAll(List<Map<String, dynamic>>.from(await c
          .from('pesquisa_respostas')
          .select('id, colaborador_alvo_id, respondido_em')
          .eq('pesquisa_id', pesquisaId)
          .inFilter('colaborador_alvo_id', lote)
          .order('respondido_em', ascending: false)));
    }
    if (cabecalhos.isEmpty) return {};

    final porColab = <int, Map<String, dynamic>>{};
    for (final h in cabecalhos) {
      final alvo = (h['colaborador_alvo_id'] as num?)?.toInt();
      if (alvo != null) porColab.putIfAbsent(alvo, () => h);
    }
    final respostaIds = porColab.values.map((h) => h['id']).toList();

    final itens = <Map<String, dynamic>>[];
    for (var i = 0; i < respostaIds.length; i += 150) {
      final lote = respostaIds.sublist(
          i, i + 150 > respostaIds.length ? respostaIds.length : i + 150);
      itens.addAll(List<Map<String, dynamic>>.from(await c
          .from('pesquisa_resposta_itens')
          .select('resposta_id, pergunta_id, valor_texto, valor_numero')
          .inFilter('resposta_id', lote)));
    }
    final pergs = await c
        .from('pesquisa_perguntas')
        .select('id, texto, tipo, ordem')
        .eq('pesquisa_id', pesquisaId);
    final perguntas = {for (final p in pergs as List) (p['id'] as num).toInt(): p};

    final itensPorResposta = <int, List<Map<String, dynamic>>>{};
    for (final i in itens) {
      final p = perguntas[(i['pergunta_id'] as num).toInt()];
      if (p == null) continue;
      itensPorResposta.putIfAbsent((i['resposta_id'] as num).toInt(), () => []).add({
        'texto': p['texto'],
        'tipo': p['tipo'],
        'ordem': p['ordem'],
        'valor_texto': i['valor_texto'],
        'valor_numero': i['valor_numero'],
      });
    }
    return {
      for (final e in porColab.entries)
        e.key: {
          'respondido_em': e.value['respondido_em'],
          'itens': itensPorResposta[(e.value['id'] as num).toInt()] ?? [],
        }
    };
  }

  /// Respostas do gestor (nota por pergunta) das avaliações informadas.
  Future<List<Map<String, dynamic>>> listarRespostasGestorAvaliacoes(
      List<int> avaliacaoIds) async {
    if (avaliacaoIds.isEmpty) return [];
    final out = <Map<String, dynamic>>[];
    for (var i = 0; i < avaliacaoIds.length; i += 150) {
      final lote = avaliacaoIds.sublist(
          i, i + 150 > avaliacaoIds.length ? avaliacaoIds.length : i + 150);
      out.addAll(List<Map<String, dynamic>>.from(await Supabase.instance.client
          .from('avaliacao_respostas')
          .select(
              'avaliacao_id, nota, avaliacao_perguntas!avaliacao_respostas_pergunta_id_fkey(pergunta, dimensao, ordem)')
          .eq('origem', 'gestor')
          .inFilter('avaliacao_id', lote) as List));
    }
    return out;
  }

  /// Nomes de colaboradores por id (líder que avaliou).
  Future<Map<int, String>> buscarNomesColaboradoresPe(List<int> ids) async {
    if (ids.isEmpty) return {};
    final data = await Supabase.instance.client
        .from('colaboradores')
        .select('id, nome')
        .inFilter('id', ids);
    return {
      for (final c in data as List) (c['id'] as num).toInt(): '${c['nome']}'
    };
  }
}
