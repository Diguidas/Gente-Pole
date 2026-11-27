import 'package:supabase_flutter/supabase_flutter.dart';
import 'api_service.dart';

/// Empresa (coligada) da folha — igual ao `ApiService.empresaFolha` do admin.
const String kEmpresaFolha = '5';

String _semZerosFolha(String m) => m.trim().replaceFirst(RegExp(r'^0+(?=\d)'), '');

/// "Custo da Equipe" do gestor: porta de `analiseLiberadaParaLider`, `buscarEquipeCadeiaFolha`,
/// `folhaEquipe*` e `listarExternosDoGrupo` do app admin. Fica à parte do `ApiService` principal.
extension CustoEquipeApi on ApiService {
  SupabaseClient get _db => Supabase.instance.client;

  /// Interruptor geral: "Custo da Equipe" no menu do gestor. Nasce ligado.
  Future<bool> custoEquipeAtiva() async {
    try {
      final r = await _db.from('folha_config_geral').select('custo_equipe_ativo').eq('id', 1).maybeSingle();
      return r?['custo_equipe_ativo'] as bool? ?? true;
    } catch (_) {
      return true;
    }
  }

  Future<bool> analiseLideresTodos() async {
    try {
      final r = await _db.from('folha_config_geral').select('analise_lideres_todos').eq('id', 1).maybeSingle();
      return (r?['analise_lideres_todos'] as bool?) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// O líder pode abrir a análise? ("todos os gestores" ligado, ou ele na lista).
  Future<bool> analiseLiberadaParaLider(String matricula, String empresa) async {
    if (await analiseLideresTodos()) return true;
    final r = await _db
        .from('folha_analise_lideres')
        .select('matricula')
        .eq('matricula', matricula)
        .eq('empresa', empresa)
        .maybeSingle();
    return r != null;
  }

  /// Interruptor geral E líder liberado — é o que decide se o botão aparece.
  Future<bool> custoEquipeDisponivel() async {
    try {
      final c = colaboradorAtual;
      if (c == null) return false;
      if (!await custoEquipeAtiva()) return false;
      return await analiseLiberadaParaLider(c.matricula, c.empresa ?? '');
    } catch (_) {
      return false;
    }
  }

  /// Toda a cadeia abaixo do líder (mesma regra de "Minha Equipe"), só quem é da empresa da folha.
  Future<List<({String matricula, String nome, String cargo})>> buscarEquipeCadeiaFolha() async {
    final colab = colaboradorAtual;
    if (colab == null) return [];
    final setores = await buscarSetoresEfetivosDoGestor();
    if (setores.isEmpty) return [];
    final equipe = await buscarEquipeGestorMultiSetor(setores,
        responsavelId: colab.id, funcionalidade: 'minha_equipe_gestor');
    return [
      for (final c in equipe)
        if ('${c['empresa']}' == kEmpresaFolha)
          (
            matricula: _semZerosFolha('${c['matricula']}'),
            nome: '${c['nome'] ?? ''}',
            cargo: '${c['cargo'] ?? ''}',
          ),
    ];
  }

  Future<List<Map<String, dynamic>>> _rpcListaFolha(String fn, Map<String, dynamic> p) async {
    final res = await _db.rpc(fn, params: p);
    return [for (final e in (res as List)) Map<String, dynamic>.from(e as Map)];
  }

  Future<List<Map<String, dynamic>>> folhaEquipeMensal(List<String> matriculas,
          {bool incluirOcultas = false}) =>
      _rpcListaFolha('folha_equipe_mensal', {
        'p_matriculas': matriculas,
        'p_incluir_ocultas': incluirOcultas,
        'p_empresa': kEmpresaFolha,
      });

  Future<List<Map<String, dynamic>>> folhaEquipeColaboradores(List<String> matriculas, int ano, int mes,
          {bool incluirOcultas = false}) =>
      _rpcListaFolha('folha_equipe_colaboradores', {
        'p_matriculas': matriculas,
        'p_ano': ano,
        'p_mes': mes,
        'p_incluir_ocultas': incluirOcultas,
        'p_empresa': kEmpresaFolha,
      });

  Future<List<Map<String, dynamic>>> folhaEquipeEventos(List<String> matriculas, int ano, int mes,
          {bool incluirOcultas = false}) =>
      _rpcListaFolha('folha_equipe_eventos', {
        'p_matriculas': matriculas,
        'p_ano': ano,
        'p_mes': mes,
        'p_incluir_ocultas': incluirOcultas,
        'p_empresa': kEmpresaFolha,
      });

  /// Série mês a mês de cada evento (proventos, descontos, FGTS e por fora).
  Future<List<Map<String, dynamic>>> folhaEquipeEventosSerie(List<String> matriculas,
          {bool incluirOcultas = false}) =>
      _rpcListaFolha('folha_equipe_eventos_serie', {
        'p_matriculas': matriculas,
        'p_incluir_ocultas': incluirOcultas,
        'p_empresa': kEmpresaFolha,
      });

  Future<List<Map<String, dynamic>>> folhaEquipeEventoDetalhe(
          List<String> matriculas, int ano, int mes, String codigo,
          {bool incluirOcultas = false}) =>
      _rpcListaFolha('folha_equipe_evento_detalhe', {
        'p_matriculas': matriculas,
        'p_ano': ano,
        'p_mes': mes,
        'p_codigo': codigo,
        'p_incluir_ocultas': incluirOcultas,
        'p_empresa': kEmpresaFolha,
      });

  /// Lançamentos por fora de um grupo de matrículas num mês.
  Future<List<Map<String, dynamic>>> listarExternosDoGrupo(List<String> matriculas, int ano, int mes,
      {bool incluirOcultas = false}) async {
    if (!incluirOcultas && (await listarCompetenciasFolhaOcultas()).contains('$ano-$mes')) {
      return [];
    }
    final res = await _db
        .from('folha_lancamentos_externos')
        .select()
        .eq('ano', ano)
        .eq('mes', mes)
        .inFilter('matricula', matriculas)
        .order('matricula');
    return List<Map<String, dynamic>>.from(res as List);
  }
}
