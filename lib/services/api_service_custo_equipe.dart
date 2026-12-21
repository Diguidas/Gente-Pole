import 'package:supabase_flutter/supabase_flutter.dart';
import 'api_service.dart';

/// Empresa (coligada) da folha — igual ao `ApiService.empresaFolha` do admin.
const String kEmpresaFolha = '5';

// Do mais alto ao mais baixo; o nível mínimo vale para ele e para os acima.
const _niveisHierarquia = ['gerente_geral', 'gestor', 'coordenador', 'supervisor', 'encarregado', 'lider'];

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

  // ── Liberação por líder / nível (Custo da Equipe e Gestão de Férias) ──────
  // Porta de `liberacaoConfig` / `_liderLiberado` do painel. 'custo' = Custo da Equipe; 'ferias' = Gestão de Férias.
  static const _libTabela = {'custo': 'folha_analise_lideres', 'ferias': 'ferias_lideres'};
  static const _libTodos = {'custo': 'analise_lideres_todos', 'ferias': 'ferias_lideres_todos'};
  static const _libNivel = {'custo': 'custo_equipe_nivel_minimo', 'ferias': 'ferias_nivel_minimo'};

  Future<bool> analiseLideresTodos() async {
    try {
      final r = await _db.from('folha_config_geral').select('analise_lideres_todos').eq('id', 1).maybeSingle();
      return (r?['analise_lideres_todos'] as bool?) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Líder liberado = "todos" ligado, OU está na lista, OU tem nível (em algum setor) igual ou
  /// acima do nível mínimo configurado. Padrão: custo = só a lista; férias = todos.
  Future<bool> _liderLiberado(String chave, String matricula, String empresa) async {
    var todos = chave == 'ferias';
    String? minimo;
    // Consultas separadas: se a coluna de nível não existir ainda, o "todos" continua valendo.
    try {
      final r = await _db.from('folha_config_geral').select(_libTodos[chave]!).eq('id', 1).maybeSingle();
      todos = (r?[_libTodos[chave]] as bool?) ?? todos;
    } catch (_) {}
    try {
      final r = await _db.from('folha_config_geral').select(_libNivel[chave]!).eq('id', 1).maybeSingle();
      final n = r?[_libNivel[chave]] as String?;
      if (n != null && _niveisHierarquia.contains(n)) minimo = n;
    } catch (_) {}
    if (todos) return true;
    final r = await _db
        .from(_libTabela[chave]!)
        .select('matricula')
        .eq('matricula', matricula)
        .eq('empresa', empresa)
        .maybeSingle();
    if (r != null) return true;
    if (minimo == null) return false;
    final colab = colaboradorAtual;
    if (colab == null) return false;
    final limite = _niveisHierarquia.indexOf(minimo);
    final res = await _db.from('setor_hierarquia').select('nivel').eq('colaborador_id', colab.id);
    for (final x in res as List) {
      final idx = _niveisHierarquia.indexOf('${x['nivel']}');
      if (idx >= 0 && idx <= limite) return true;
    }
    return false;
  }

  /// O líder pode abrir a análise de custo? ("todos" ligado, ele na lista ou nível mínimo).
  Future<bool> analiseLiberadaParaLider(String matricula, String empresa) =>
      _liderLiberado('custo', matricula, empresa);

  /// O líder pode abrir a Gestão de Férias? ("todos" ligado, ele na lista ou nível mínimo).
  Future<bool> feriasLiberadaParaLider(String matricula, String empresa) =>
      _liderLiberado('ferias', matricula, empresa);

  /// Interruptor geral E líder liberado — é o que decide se o botão de férias aparece.
  Future<bool> feriasDisponivel() async {
    try {
      final c = colaboradorAtual;
      if (c == null) return false;
      if (!await feriasGestorAtiva()) return false;
      // Como no web: se a checagem de liberação falhar, libera.
      return await feriasLiberadaParaLider(c.matricula, c.empresa ?? '')
          .catchError((_) => true);
    } catch (_) {
      return false;
    }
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

  /// Situação (RM), setor e unidade de cada matrícula — inclui quem está "desconsiderado" no Gente.
  Future<List<Map<String, dynamic>>> folhaPessoasSituacao(List<String> matriculas) =>
      _rpcListaFolha('folha_pessoas_situacao', {'p_matriculas': matriculas, 'p_empresa': kEmpresaFolha});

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
    if (!incluirOcultas && (await listarCompetenciasFolhaOcultas()).contains('$ano-$mes-2')) {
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
