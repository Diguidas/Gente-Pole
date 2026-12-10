import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/app_theme.dart';
import '../../models/colaborador_model.dart';
import '../../models/vaga_model.dart';
import '../../services/api_service.dart';

class SolicitarVagaScreen extends StatefulWidget {
  const SolicitarVagaScreen({super.key});

  @override
  State<SolicitarVagaScreen> createState() => _SolicitarVagaScreenState();
}

class _SolicitarVagaScreenState extends State<SolicitarVagaScreen> {
  final _api = ApiService();

  // Etapa 1: picker de template
  List<Map<String, dynamic>> _templates = [];
  bool _carregandoTemplates = true;
  Map<String, dynamic>? _templateSelecionado;
  // Primeiro escolhe o setor; só então aparecem os templates dele.
  String? _setorEscolhido;
  final _buscaEtapa1Ctrl = TextEditingController();
  String _buscaEtapa1 = '';

  // Etapa 2: detalhes da requisição
  bool _ehSubstituicao = false;
  bool _sigilosa = false;
  ColaboradorModel? _colaboradorSubstituido;
  // Quantidade > 1: seleção múltipla de substituídos (limitada à quantidade).
  List<ColaboradorModel> _substitutos = [];
  List<ColaboradorModel> _equipe = [];
  // Demitidos que já foram indicados como substituídos em alguma vaga
  // (inclusive já preenchida) — não voltam a aparecer no picker.
  Set<int> _idsJaSubstituidosAlgumaVez = {};
  // Ativos já indicados como substituídos numa vaga ainda em aberto — também
  // não voltam a aparecer no picker (igual ao web).
  Set<int> _idsJaSubstitutos = {};
  bool _carregandoEquipe = false;
  final _motivoCtrl = TextEditingController();
  bool _enviando = false;

  // Novos campos
  int _quantidade = 1;
  TimeOfDay? _horarioEntrada;
  TimeOfDay? _horarioSaida;
  PlatformFile? _docAprovacao;

  // Campos da vaga
  final _centroCustoCtrl = TextEditingController();
  List<Map<String, dynamic>> _filiais = [];
  List<Map<String, String>> _centrosCusto = [];
  String? _filialSelecionada;

  // Liderança da vaga (aumento de quadro): um colaborador por nível da
  // hierarquia do setor. Vaga de substituição não usa isso — o novo
  // colaborador herda a hierarquia do substituído automaticamente quando o
  // TOTVS confirma a admissão (sync-colaboradores/migrarHierarquiaDeSubstituicao).
  Map<String, Map<String, dynamic>?> _liderancaSelecionada = {
    'gestor': null,
    'supervisor': null,
    'coordenador': null,
    'lider': null,
  };

  // Etapa 3: chamado de TI. null = ainda não respondido (obrigatório
  // responder Sim/Não em cada pergunta antes de poder enviar).
  bool _mostrarEtapa3 = false;
  bool _chamadoTiAtivo = false;
  bool? _abrirChamadoTI;
  bool? _precisaUsuarioRede;
  ColaboradorModel? _acessoIgualColaborador;
  bool? _precisaOffice365;
  bool? _precisaMaquina;
  final _observacaoTICtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _carregarTemplates();
    _api.tiVagaChamadoAtivo().then((v) {
      if (mounted) setState(() => _chamadoTiAtivo = v);
    });
    _carregarFiliais();
    _carregarCentrosCusto();
  }

  @override
  void dispose() {
    _motivoCtrl.dispose();
    _buscaEtapa1Ctrl.dispose();
    _centroCustoCtrl.dispose();
    _observacaoTICtrl.dispose();
    super.dispose();
  }

  Future<void> _carregarCentrosCusto() async {
    try {
      final lista = await _api.listarCentrosCustoParaVaga();
      if (mounted) setState(() => _centrosCusto = lista);
    } catch (_) {/* fallback: campo de texto livre */}
  }

  Future<void> _carregarFiliais() async {
    try {
      final lista = await _api.listarFiliais();
      if (mounted) setState(() => _filiais = lista);
    } catch (e, st) {
      debugPrint('[FILIAIS] ERRO: $e\n$st');
    }
  }

  Future<void> _carregarTemplates() async {
    try {
      final setores = await _api.buscarSetoresEfetivosDoGestor();
      // Requisitante de vaga: soma os templates dos pares (setor, função).
      final pares = await _api.listarParesRequisitante();
      final lista = await _api.listarTemplatesGestor(
          setor: _api.colaboradorAtual?.setor,
          setores: setores,
          paresSetorFuncao: pares);
      if (mounted) setState(() { _templates = lista; _carregandoTemplates = false; });
    } catch (_) {
      if (mounted) setState(() => _carregandoTemplates = false);
    }
  }

  List<ColaboradorModel> get _equipeDoSetorDaVaga {
    final setorVaga = _templateSelecionado?['departamento'] as String?;
    final funcaoTemplate = _templateSelecionado == null
        ? null
        : ApiService.normalizarFuncao(
            ApiService.funcaoEfetivaDoTemplate(_templateSelecionado!));
    final lista = _equipe
        .where((c) => c.demitido
            ? !_idsJaSubstituidosAlgumaVez.contains(c.id)
            : !_idsJaSubstitutos.contains(c.id))
        // Requisitante: só quem tem o cargo da função do template.
        .where((c) =>
            !c.origemRequisitante ||
            ApiService.normalizarFuncao(c.cargo) == funcaoTemplate);
    final base = (setorVaga == null || setorVaga.isEmpty)
        ? lista.toList()
        : lista.where((c) => c.setor == setorVaga).toList();
    // Quem o gestor achou na busca geral (fora da lista do setor).
    final ids = {for (final c in base) c.id};
    return [...base, ..._extras.where((c) => !ids.contains(c.id))];
  }

  // Colaboradores achados pela busca geral (última instância, quando não estão na lista do setor).
  final List<ColaboradorModel> _extras = [];

  bool _estaSelecionado(ColaboradorModel c) => _quantidade > 1
      ? _substitutos.any((s) => s.id == c.id)
      : _colaboradorSubstituido?.id == c.id;

  void _alternarSubstituto(ColaboradorModel c) {
    if (_quantidade > 1) {
      if (_substitutos.any((s) => s.id == c.id)) {
        _substitutos.removeWhere((s) => s.id == c.id);
      } else if (_substitutos.length < _quantidade) {
        _substitutos.add(c);
      }
    } else {
      _colaboradorSubstituido = _colaboradorSubstituido?.id == c.id ? null : c;
    }
  }

  Future<void> _carregarEquipe() async {
    setState(() => _carregandoEquipe = true);
    try {
      final lista = await _api.buscarMinhaEquipe(
          incluirDemitidos: true,
          incluirSetoresDeRequisitante: true);
      final jaSubstituidos = await _api
          .listarColaboradoresJaIndicadosComoSubstituto(incluirEncerradas: true);
      final jaSubstitutosEmAberto =
          await _api.listarColaboradoresJaIndicadosComoSubstituto();
      if (mounted) {
        setState(() {
          _equipe = lista;
          _idsJaSubstituidosAlgumaVez = jaSubstituidos;
          _idsJaSubstitutos = jaSubstitutosEmAberto;
          _carregandoEquipe = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _carregandoEquipe = false);
    }
  }

  void _selecionarTemplate(Map<String, dynamic> t) {
    setState(() {
      _templateSelecionado = t;
      _ehSubstituicao = false;
      _colaboradorSubstituido = null;
      _substitutos = [];
    });
  }

  /// Substituição completa: 1 colaborador (quantidade 1) ou exatamente
  /// [_quantidade] colaboradores (quantidade > 1).
  bool get _substituicaoCompleta => _quantidade > 1
      ? _substitutos.length == _quantidade
      : _colaboradorSubstituido != null;

  void _ajustarQuantidade(int nova) {
    setState(() {
      final antiga = _quantidade;
      _quantidade = nova;
      if (nova > 1 && antiga == 1 && _colaboradorSubstituido != null) {
        _substitutos = [_colaboradorSubstituido!];
        _colaboradorSubstituido = null;
      } else if (nova == 1 && _substitutos.isNotEmpty) {
        _colaboradorSubstituido = _substitutos.first;
        _substitutos = [];
      } else if (_substitutos.length > nova) {
        _substitutos = _substitutos.sublist(0, nova);
      }
    });
  }

  Future<void> _abrirSeletorSubstitutos() async {
    var filtro = '';
    var buscaGeral = '';
    var buscando = false;
    var achados = <ColaboradorModel>[];
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setStateDialog) {
        final lista = _equipeDoSetorDaVaga
            .where((c) =>
                filtro.isEmpty ||
                '${c.nome} ${c.matricula}'.toLowerCase().contains(filtro.toLowerCase()))
            .toList();
        Future<void> buscarGeral() async {
          setStateDialog(() => buscando = true);
          try {
            achados = await ApiService().buscarColaboradoresParaSubstituicao(buscaGeral);
          } catch (_) {
            achados = [];
          }
          setStateDialog(() => buscando = false);
        }

        final qtdSel = _quantidade > 1 ? _substitutos.length : (_colaboradorSubstituido == null ? 0 : 1);
        return AlertDialog(
          title: Text(_quantidade > 1 ? 'Colaboradores a substituir' : 'Colaborador a substituir',
              style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 16)),
          content: SizedBox(
            width: 380,
            height: 480,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$qtdSel de $_quantidade selecionados',
                    style: GoogleFonts.poppins(fontSize: 12, color: AppColors.cinzaTexto)),
                const SizedBox(height: 8),
                TextField(
                  decoration: const InputDecoration(
                    isDense: true,
                    prefixIcon: Icon(Icons.search, size: 18),
                    hintText: 'Pesquisar por nome ou matrícula',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) => setStateDialog(() => filtro = v.trim()),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: ListView.separated(
                    itemCount: lista.length + 1,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      if (i == lista.length) {
                        // Última instância: busca em todos os colaboradores (qualquer setor, inclusive desligados).
                        return Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Não achou? Busque entre todos os colaboradores',
                                  style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w600)),
                              const SizedBox(height: 6),
                              Row(children: [
                                Expanded(
                                  child: TextField(
                                    decoration: const InputDecoration(
                                      isDense: true,
                                      hintText: 'Nome ou matrícula (mín. 2 letras)',
                                      border: OutlineInputBorder(),
                                    ),
                                    onChanged: (v) => buscaGeral = v,
                                    onSubmitted: (_) => buscarGeral(),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                ElevatedButton(
                                  onPressed: buscando ? null : buscarGeral,
                                  child: buscando
                                      ? const SizedBox(
                                          width: 14,
                                          height: 14,
                                          child: CircularProgressIndicator(strokeWidth: 2))
                                      : const Text('Buscar'),
                                ),
                              ]),
                              for (final c in achados)
                                ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(
                                      '${c.cargo != null && c.cargo!.isNotEmpty ? '${c.nome} – ${c.cargo}' : c.nome}${c.demitido ? ' (desligado)' : ''}',
                                      style: GoogleFonts.poppins(fontSize: 13)),
                                  subtitle: Text('${c.setor ?? ''} · mat. ${c.matricula}',
                                      style: GoogleFonts.poppins(fontSize: 11)),
                                  trailing: const Icon(Icons.add_circle_outline),
                                  onTap: (_quantidade > 1 &&
                                          _substitutos.length >= _quantidade &&
                                          !_estaSelecionado(c))
                                      ? null
                                      : () {
                                          setStateDialog(() {
                                            if (!_extras.any((e) => e.id == c.id)) _extras.add(c);
                                            if (!_estaSelecionado(c)) {
                                              if (_quantidade > 1) {
                                                _substitutos.add(c);
                                              } else {
                                                _colaboradorSubstituido = c;
                                              }
                                            }
                                            achados = [];
                                          });
                                          if (mounted) setState(() {});
                                        },
                                ),
                            ],
                          ),
                        );
                      }
                      final c = lista[i];
                      final selecionado = _estaSelecionado(c);
                      final desabilitado =
                          _quantidade > 1 && !selecionado && _substitutos.length >= _quantidade;
                      return CheckboxListTile(
                        dense: true,
                        value: selecionado,
                        activeColor: AppColors.magenta,
                        onChanged: desabilitado
                            ? null
                            : (_) {
                                setStateDialog(() {
                                  if (_quantidade == 1 && !selecionado) {
                                    _colaboradorSubstituido = c;
                                  } else {
                                    _alternarSubstituto(c);
                                  }
                                });
                                if (mounted) setState(() {});
                              },
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(
                            '${c.cargo != null && c.cargo!.isNotEmpty ? '${c.nome} – ${c.cargo}' : c.nome}${c.demitido ? ' (desligado)' : ''}',
                            style: GoogleFonts.poppins(
                                fontSize: 13,
                                color: desabilitado ? AppColors.cinzaTexto : AppColors.dark)),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.magenta),
              child: Text('Concluir', style: GoogleFonts.poppins(color: Colors.white)),
            ),
          ],
        );
      }),
    );
    if (mounted) setState(() {});
  }

  void _voltarParaTemplates() {
    setState(() {
      _templateSelecionado = null;
      _ehSubstituicao = false;
      _colaboradorSubstituido = null;
      _substitutos = [];
      _motivoCtrl.clear();
      _quantidade = 1;
      _horarioEntrada = null;
      _horarioSaida = null;
      _docAprovacao = null;
      _filialSelecionada = null;
      _liderancaSelecionada = {
        'gestor': null,
        'supervisor': null,
        'coordenador': null,
        'lider': null,
      };
      _mostrarEtapa3 = false;
      _abrirChamadoTI = null;
      _precisaUsuarioRede = null;
      _acessoIgualColaborador = null;
      _precisaOffice365 = null;
      _precisaMaquina = null;
      _observacaoTICtrl.clear();
    });
  }

  void _onTipoAlterado(bool substituicao) {
    setState(() {
      _ehSubstituicao = substituicao;
      _colaboradorSubstituido = null;
      _substitutos = [];
    });
    if (substituicao && _equipe.isEmpty) _carregarEquipe();
  }

  bool get _podeEnviarEtapa3 {
    if (_abrirChamadoTI == null) return false;
    if (_abrirChamadoTI == false) return true;
    if (_precisaUsuarioRede == null) return false;
    if (_precisaUsuarioRede == true &&
        _acessoIgualColaborador == null &&
        _equipeDoSetorDaVaga.isNotEmpty) {
      return false;
    }
    if (_precisaOffice365 == null) return false;
    if (_precisaMaquina == null) return false;
    // Máquina: a observação (dados da máquina etc.) é obrigatória.
    if (_precisaMaquina == true && _observacaoTICtrl.text.trim().isEmpty) return false;
    return true;
  }

  String _rotuloNivel(String nivel) => switch (nivel) {
        'gestor' => 'Gestor',
        'supervisor' => 'Supervisor',
        'coordenador' => 'Coordenador',
        'encarregado' => 'Encarregado',
        'lider' => 'Líder',
        _ => nivel,
      };

  Future<void> _abrirSeletorLideranca() async {
    final setor = _templateSelecionado?['departamento'] as String?;
    if (setor == null || setor.isEmpty) return;
    final hierarquia = await _api.listarHierarquiaDoSetor(setor);
    final porNivel = <String, List<Map<String, dynamic>>>{
      'gestor': [],
      'supervisor': [],
      'coordenador': [],
      'encarregado': [],
      'lider': [],
    };
    for (final linha in hierarquia) {
      final nivel = linha['nivel'] as String?;
      final colaborador = linha['colaboradores'] as Map<String, dynamic>?;
      if (nivel == null || colaborador == null || !porNivel.containsKey(nivel)) {
        continue;
      }
      if (porNivel[nivel]!.any((c) => c['id'] == colaborador['id'])) continue;
      porNivel[nivel]!.add(colaborador);
    }
    if (!mounted) return;

    var selecaoTemp =
        Map<String, Map<String, dynamic>?>.from(_liderancaSelecionada);
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setStateDialog) {
        return AlertDialog(
          title: Text('Escolher liderança da vaga',
              style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 16)),
          content: SizedBox(
            width: 380,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final nivel in const [
                    'gestor',
                    'supervisor',
                    'coordenador',
                    'encarregado',
                    'lider'
                  ]) ...[
                    Text(_rotuloNivel(nivel),
                        style: GoogleFonts.poppins(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.dark)),
                    const SizedBox(height: 6),
                    if (porNivel[nivel]!.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Text('Nenhum $nivel configurado neste setor.',
                            style: GoogleFonts.poppins(
                                fontSize: 11, color: AppColors.cinzaTexto)),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            border: Border.all(color: const Color(0xFFE5E7EB)),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<int>(
                              value: selecaoTemp[nivel]?['id'] as int?,
                              hint: Text('Selecione...',
                                  style: GoogleFonts.poppins(
                                      fontSize: 13, color: AppColors.cinzaTexto)),
                              isExpanded: true,
                              items: porNivel[nivel]!.map((c) {
                                return DropdownMenuItem<int>(
                                  value: c['id'] as int,
                                  child: Text('${c['nome']} – ${c['cargo'] ?? ''}',
                                      style: GoogleFonts.poppins(fontSize: 13)),
                                );
                              }).toList(),
                              onChanged: (id) => setStateDialog(() {
                                selecaoTemp[nivel] = id == null
                                    ? null
                                    : porNivel[nivel]!
                                        .firstWhere((c) => c['id'] == id);
                              }),
                            ),
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            ElevatedButton(
              onPressed: () {
                setState(() => _liderancaSelecionada = selecaoTemp);
                Navigator.pop(ctx);
              },
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.magenta),
              child:
                  Text('Concluir', style: GoogleFonts.poppins(color: Colors.white)),
            ),
          ],
        );
      }),
    );
  }

  String _timeStr(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _enviar() async {
    final t = _templateSelecionado!;
    setState(() => _enviando = true);

    // O motivo é justificativa interna: igual ao web, não vai para a descrição
    // (pública) da vaga.
    final String descricao = t['descricao'] as String? ?? '';

    // Upload do documento se houver
    String? docUrl;
    if (!_ehSubstituicao && _docAprovacao != null) {
      final bytes = _docAprovacao!.bytes != null
          ? Uint8List.fromList(_docAprovacao!.bytes!)
          : null;
      if (bytes != null) {
        docUrl = await _api.uploadDocAprovacaoDiretoria(
          fileName: _docAprovacao!.name,
          bytes: bytes,
        );
      }
    }

    final vaga = VagaModel(
      id: 0,
      titulo: t['titulo'] as String,
      descricao: descricao.isEmpty ? null : descricao,
      departamento: t['departamento'] as String?,
      localidade: _api.colaboradorAtual?.setor,
      tipoContrato: t['tipo_contrato'] as String? ?? 'CLT',
      salarioAExibir: false,
      testePratico: t['teste_pratico'] as bool? ?? false,
      status: 'FECHADA',
      tipoVaga: _quantidade > 1 ? 'MULTIPLA' : (t['tipo_vaga'] as String? ?? 'UNICA'),
      requisitadoPorId: _api.colaboradorAtual?.id,
      statusRequisicao: 'AGUARDANDO_APROVACAO_RH',
      sigilosa: _sigilosa,
      createdAt: DateTime.now(),
      templateId: t['id'] as int?,
      quantidadeVagas: _quantidade,
      horarioEntrada: _horarioEntrada != null ? _timeStr(_horarioEntrada!) : null,
      horarioSaida: _horarioSaida != null ? _timeStr(_horarioSaida!) : null,
      docAprovacaoUrl: docUrl,
      centroCusto: _centroCustoCtrl.text.trim().isEmpty ? null : _centroCustoCtrl.text.trim(),
      filial: _filialSelecionada,
      colaboradorSubstituidoId: _ehSubstituicao
          ? (_quantidade > 1
              ? (_substitutos.isEmpty ? null : _substitutos.first.id)
              : _colaboradorSubstituido?.id)
          : null,
      // Igual ao web: a lista é gravada sempre, inclusive com 1 colaborador.
      colaboradoresSubstituidosIds: _ehSubstituicao
          ? (_quantidade > 1
              ? _substitutos.map((c) => c.id).toList()
              : (_colaboradorSubstituido == null
                  ? null
                  : [_colaboradorSubstituido!.id]))
          : null,
      vagaGestorId: _ehSubstituicao ? null : _liderancaSelecionada['gestor']?['id'] as int?,
      vagaSupervisorId: _ehSubstituicao ? null : _liderancaSelecionada['supervisor']?['id'] as int?,
      vagaCoordenadorId: _ehSubstituicao ? null : _liderancaSelecionada['coordenador']?['id'] as int?,
      vagaEncarregadoId: _ehSubstituicao ? null : _liderancaSelecionada['encarregado']?['id'] as int?,
      vagaLiderId: _ehSubstituicao ? null : _liderancaSelecionada['lider']?['id'] as int?,
    );

    final vagaId = await _api.solicitarVaga(vaga);
    if (vagaId != null && _abrirChamadoTI == true) {
      try {
        await _api.criarChamadoTIVaga(
          vagaId: vagaId,
          precisaUsuarioRede: _precisaUsuarioRede ?? false,
          acessoIgualColaboradorId:
              _precisaUsuarioRede == true ? _acessoIgualColaborador?.id : null,
          precisaOffice365: _precisaOffice365 ?? false,
          precisaMaquina: _precisaMaquina ?? false,
          observacao: _observacaoTICtrl.text.trim().isEmpty
              ? null
              : _observacaoTICtrl.text.trim(),
        );
      } catch (e, st) {
        // Vaga já foi criada; a falha em gravar o chamado de TI não deve
        // travar o fluxo do gestor. RH ainda vê a vaga normalmente.
        debugPrint('[CHAMADO_TI] ERRO ao criar chamado: $e\n$st');
      }
    }
    if (!mounted) return;
    setState(() => _enviando = false);

    if (vagaId != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Solicitação enviada! O RH será notificado.',
            style: GoogleFonts.poppins()),
        backgroundColor: const Color(0xFF10B981),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ));
      Navigator.pop(context, true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Erro ao enviar. Tente novamente.',
            style: GoogleFonts.poppins()),
        backgroundColor: AppColors.magenta,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          Container(
            height: 180,
            decoration: const BoxDecoration(gradient: AppColors.gradientePrincipal),
          ),
          SafeArea(
            child: Column(
              children: [
                // Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 12, 24, 0),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: _mostrarEtapa3
                            ? () => setState(() => _mostrarEtapa3 = false)
                            : _templateSelecionado != null
                                ? _voltarParaTemplates
                                : _voltaParaSetores
                                    ? _voltarParaSetores
                                    : () => Navigator.pop(context),
                        icon: const Icon(Icons.arrow_back_ios_new_rounded,
                            color: Colors.white, size: 20),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _templateSelecionado == null
                                  ? 'Solicitar Vaga'
                                  : _mostrarEtapa3
                                      ? 'Chamado de TI'
                                      : 'Detalhes da Solicitação',
                              style: GoogleFonts.poppins(
                                  color: Colors.white,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700),
                            ),
                            Text(
                              _templateSelecionado == null
                                  ? (_setorAtual == null
                                      ? 'Selecione o setor'
                                      : 'Selecione o cargo · $_setorAtual')
                                  : _mostrarEtapa3
                                      ? 'Passo 3 de 3'
                                      : 'Passo 2 de 3',
                              style: GoogleFonts.poppins(
                                  color: Colors.white.withOpacity(0.8),
                                  fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                Expanded(
                  child: Container(
                    margin: const EdgeInsets.only(top: 16),
                    clipBehavior: Clip.antiAlias,
                    decoration: const BoxDecoration(
                      color: Color(0xFFF8F9FC),
                      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                    ),
                    child: _templateSelecionado == null
                        ? _buildEtapa1()
                        : _mostrarEtapa3
                            ? _buildEtapa3()
                            : _buildEtapa2(),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Etapa 1: Picker de template ───────────────────────────────────────────────

  Widget _buildEtapa1() {
    if (_carregandoTemplates) {
      return const Center(child: CircularProgressIndicator(color: AppColors.magenta));
    }
    if (_templates.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.inbox_outlined, size: 56, color: AppColors.cinzaTexto),
              const SizedBox(height: 16),
              Text('Nenhum cargo disponível',
                  style: GoogleFonts.poppins(
                      fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.dark)),
              const SizedBox(height: 6),
              Text('Peça ao RH para cadastrar os templates de cargo.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(fontSize: 13, color: AppColors.cinzaTexto)),
            ],
          ),
        ),
      );
    }

    final setorAtual = _setorAtual;
    final termo = _buscaEtapa1.trim().toLowerCase();
    final porSetor = _templatesPorSetor;

    final List<Widget> itens;
    if (setorAtual == null) {
      final setores = porSetor.keys
          .where((s) => termo.isEmpty || s.toLowerCase().contains(termo))
          .toList()
        ..sort();
      itens = setores.isEmpty
          ? [_vazioBusca('Nenhum setor encontrado para "$termo".')]
          : setores.map((s) => _cardSetor(s, porSetor[s]!.length)).toList();
    } else {
      final templates = (porSetor[setorAtual] ?? [])
          .where((t) =>
              termo.isEmpty ||
              (t['titulo'] as String? ?? '').toLowerCase().contains(termo))
          .toList()
        ..sort((a, b) =>
            (a['titulo'] as String? ?? '').compareTo(b['titulo'] as String? ?? ''));
      itens = templates.isEmpty
          ? [_vazioBusca('Nenhuma vaga encontrada para "$termo".')]
          : templates.map(_cardTemplate).toList();
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
          child: TextField(
            controller: _buscaEtapa1Ctrl,
            onChanged: (v) => setState(() => _buscaEtapa1 = v),
            style: GoogleFonts.poppins(fontSize: 13),
            decoration: InputDecoration(
              hintText: setorAtual == null ? 'Pesquisar setor...' : 'Pesquisar vaga...',
              hintStyle:
                  GoogleFonts.poppins(fontSize: 13, color: AppColors.cinzaTexto),
              prefixIcon:
                  const Icon(Icons.search, size: 20, color: AppColors.cinzaTexto),
              suffixIcon: _buscaEtapa1.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close,
                          size: 18, color: AppColors.cinzaTexto),
                      onPressed: () => setState(_limparBuscaEtapa1),
                    )
                  : null,
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none),
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
            children: itens,
          ),
        ),
      ],
    );
  }

  // Templates agrupados pelo setor (departamento) da vaga.
  Map<String, List<Map<String, dynamic>>> get _templatesPorSetor {
    final mapa = <String, List<Map<String, dynamic>>>{};
    for (final t in _templates) {
      final d = (t['departamento'] as String?)?.trim() ?? '';
      mapa.putIfAbsent(d.isEmpty ? 'Sem setor' : d, () => []).add(t);
    }
    return mapa;
  }

  // Quem só enxerga um setor (ex: requisitante) pula direto pros templates.
  String? get _setorAtual {
    if (_setorEscolhido != null) return _setorEscolhido;
    final setores = _templatesPorSetor.keys;
    return setores.length == 1 ? setores.first : null;
  }

  bool get _voltaParaSetores =>
      _setorEscolhido != null && _templatesPorSetor.length > 1;

  void _limparBuscaEtapa1() {
    _buscaEtapa1Ctrl.clear();
    _buscaEtapa1 = '';
  }

  void _voltarParaSetores() {
    setState(() {
      _setorEscolhido = null;
      _limparBuscaEtapa1();
    });
  }

  Widget _vazioBusca(String msg) => Padding(
        padding: const EdgeInsets.only(top: 40),
        child: Center(
          child: Text(msg,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(fontSize: 13, color: AppColors.cinzaTexto)),
        ),
      );

  Widget _cardSetor(String setor, int quantidade) {
    return GestureDetector(
      onTap: () => setState(() {
        _setorEscolhido = setor;
        _limparBuscaEtapa1();
      }),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          boxShadow: const [
            BoxShadow(color: Color(0x08000000), blurRadius: 8, offset: Offset(0, 2)),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: const Color(0xFF6366F1).withOpacity(0.1),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(Icons.apartment_outlined, color: Color(0xFF6366F1)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(setor,
                      style: GoogleFonts.poppins(
                          fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.dark)),
                  const SizedBox(height: 2),
                  Text('$quantidade ${quantidade == 1 ? 'vaga' : 'vagas'}',
                      style: GoogleFonts.poppins(
                          fontSize: 12, color: AppColors.cinzaTexto)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.cinzaTexto),
          ],
        ),
      ),
    );
  }

  Widget _cardTemplate(Map<String, dynamic> t) {
    final titulo = t['titulo'] as String? ?? '';
    final departamento = t['departamento'] as String? ?? '';
    final tipoContrato = t['tipo_contrato'] as String? ?? '';
    final tipoVaga = t['tipo_vaga'] as String? ?? 'UNICA';
    final testePratico = t['teste_pratico'] as bool? ?? false;

    return GestureDetector(
      onTap: () => _selecionarTemplate(t),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          boxShadow: const [
            BoxShadow(color: Color(0x08000000), blurRadius: 8, offset: Offset(0, 2)),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: AppColors.laranja.withOpacity(0.1),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(Icons.work_outline_rounded, color: AppColors.laranja),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titulo,
                      style: GoogleFonts.poppins(
                          fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.dark)),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    children: [
                      if (departamento.isNotEmpty) _tag(departamento, const Color(0xFF6366F1)),
                      _tag(tipoContrato, AppColors.laranja),
                      if (tipoVaga == 'MULTIPLA') _tag('Múltiplas', const Color(0xFF10B981)),
                      if (testePratico) _tag('Teste prático', AppColors.magenta),
                    ],
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.cinzaTexto),
          ],
        ),
      ),
    );
  }

  // ── Etapa 2: Detalhes ─────────────────────────────────────────────────────────

  Widget _buildEtapa2() {
    final t = _templateSelecionado!;
    final titulo = t['titulo'] as String? ?? '';
    final departamento = t['departamento'] as String? ?? '';
    final tipoContrato = t['tipo_contrato'] as String? ?? '';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 40),
      children: [
        // Resumo do template selecionado (read-only)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.laranja.withOpacity(0.06),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.laranja.withOpacity(0.2)),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.laranja.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.work_outline_rounded, color: AppColors.laranja, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(titulo,
                        style: GoogleFonts.poppins(
                            fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.dark)),
                    if (departamento.isNotEmpty)
                      Text('$departamento · $tipoContrato',
                          style: GoogleFonts.poppins(
                              fontSize: 12, color: AppColors.cinzaTexto)),
                  ],
                ),
              ),
              GestureDetector(
                onTap: _voltarParaTemplates,
                child: Text('Trocar',
                    style: GoogleFonts.poppins(
                        fontSize: 12, color: AppColors.magenta, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Tipo de requisição
        _secao('Tipo de requisição'),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _botaoTipo(
                label: 'Aumento de quadro',
                icone: Icons.add_circle_outline_rounded,
                selecionado: !_ehSubstituicao,
                onTap: () => _onTipoAlterado(false),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _botaoTipo(
                label: 'Substituição',
                icone: Icons.swap_horiz_rounded,
                selecionado: _ehSubstituicao,
                onTap: () => _onTipoAlterado(true),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Material(
          color: Colors.transparent,
          child: CheckboxListTile(
            value: _sigilosa,
            onChanged: (v) => setState(() => _sigilosa = v ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            dense: true,
            activeColor: AppColors.magenta,
            title: Text('Vaga sigilosa (não divulgar publicamente)',
                style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w600)),
            subtitle: Text(
                'Não aparece no portal de vagas nem no Eu Crio Oportunidades. '
                'Aprovadores e responsáveis pela seleção são notificados.',
                style: GoogleFonts.poppins(fontSize: 11, color: AppColors.cinzaTexto)),
          ),
        ),
        const SizedBox(height: 20),

        // Picker de colaborador (só se substituição)
        if (_ehSubstituicao) ...[
          _secao(
              _quantidade > 1
                  ? 'Colaboradores a substituir (${_substitutos.length} de $_quantidade selecionados)'
                  : 'Quem será substituído?',
              obrigatorio: true),
          const SizedBox(height: 12),
          if (_carregandoEquipe)
            const Center(
                child: Padding(
              padding: EdgeInsets.all(16),
              child: CircularProgressIndicator(color: AppColors.magenta),
            ))
          else
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: _abrirSeletorSubstitutos,
              child: Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(
                    color: (_quantidade > 1 ? _substitutos.isNotEmpty : _colaboradorSubstituido != null)
                        ? AppColors.magenta
                        : const Color(0xFFE5E7EB),
                    width: (_quantidade > 1 ? _substitutos.isNotEmpty : _colaboradorSubstituido != null) ? 1.5 : 1,
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(children: [
                  Expanded(
                    child: Text(
                      _equipeDoSetorDaVaga.isEmpty && _substitutos.isEmpty && _colaboradorSubstituido == null
                          ? 'Ninguém na lista do setor — toque para buscar'
                          : (_quantidade > 1
                              ? (_substitutos.isEmpty ? 'Selecione...' : _substitutos.map((c) => c.nome).join(', '))
                              : (_colaboradorSubstituido == null ? 'Selecione...' : _colaboradorSubstituido!.nome)),
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                          fontSize: 13,
                          color: (_quantidade > 1 ? _substitutos.isEmpty : _colaboradorSubstituido == null)
                              ? AppColors.cinzaTexto
                              : AppColors.dark),
                    ),
                  ),
                  const Icon(Icons.arrow_drop_down_rounded,
                      color: AppColors.cinzaTexto),
                ]),
              ),
            ),
          const SizedBox(height: 20),
        ],

        // Quantidade de vagas
        _secao('Quantidade de vagas', obrigatorio: true),
        const SizedBox(height: 4),
        Text(
          'A vaga é encerrada automaticamente quando o número for atingido.',
          style: GoogleFonts.poppins(fontSize: 11, color: AppColors.cinzaTexto),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              IconButton(
                onPressed: _quantidade > 1
                    ? () => _ajustarQuantidade(_quantidade - 1)
                    : null,
                icon: const Icon(Icons.remove_circle_outline_rounded),
                color: AppColors.magenta,
                disabledColor: AppColors.cinzaTexto.withOpacity(0.3),
              ),
              Expanded(
                child: Text(
                  '$_quantidade',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: AppColors.dark),
                ),
              ),
              IconButton(
                onPressed: () => _ajustarQuantidade(_quantidade + 1),
                icon: const Icon(Icons.add_circle_outline_rounded),
                color: AppColors.magenta,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Horário
        _secao('Horário da vaga', obrigatorio: true),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _horarioPicker(
              label: 'Entrada',
              valor: _horarioEntrada,
              onSelecionado: (t) => setState(() => _horarioEntrada = t),
            )),
            const SizedBox(width: 12),
            Expanded(child: _horarioPicker(
              label: 'Saída',
              valor: _horarioSaida,
              onSelecionado: (t) => setState(() => _horarioSaida = t),
            )),
          ],
        ),
        const SizedBox(height: 20),

        // Documento de aprovação (só nova vaga)
        if (!_ehSubstituicao) ...[
          _secao('Documento de aprovação da diretoria'),
          const SizedBox(height: 4),
          Text(
            'Obrigatório para aumento de quadro.',
            style: GoogleFonts.poppins(fontSize: 11, color: AppColors.cinzaTexto),
          ),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: () async {
              final result = await FilePicker.platform.pickFiles(
                type: FileType.custom,
                allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
                withData: true,
              );
              if (result != null && result.files.isNotEmpty) {
                if (mounted) setState(() => _docAprovacao = result.files.first);
              }
            },
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: _docAprovacao != null
                      ? AppColors.magenta
                      : const Color(0xFFE5E7EB),
                  width: _docAprovacao != null ? 1.5 : 1,
                ),
              ),
              child: _docAprovacao == null
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.upload_file_outlined,
                            color: AppColors.cinzaTexto.withOpacity(0.6), size: 22),
                        const SizedBox(width: 10),
                        Text('Selecionar documento',
                            style: GoogleFonts.poppins(
                                fontSize: 13, color: AppColors.cinzaTexto)),
                      ],
                    )
                  : Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppColors.magenta.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(Icons.description_outlined,
                              color: AppColors.magenta, size: 20),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_docAprovacao!.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.poppins(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.dark)),
                              Text(
                                '${(_docAprovacao!.size / 1024).toStringAsFixed(0)} KB',
                                style: GoogleFonts.poppins(
                                    fontSize: 11, color: AppColors.cinzaTexto),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => setState(() => _docAprovacao = null),
                          icon: const Icon(Icons.close_rounded,
                              size: 18, color: AppColors.cinzaTexto),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                        ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 20),
        ],

        // Informações da vaga
        _secao('Informações da vaga', obrigatorio: true),
        const SizedBox(height: 10),
        _centrosCusto.isEmpty
            ? _campoTexto(
                ctrl: _centroCustoCtrl,
                label: 'Centro de custo',
                icone: Icons.account_balance_outlined,
              )
            : _dropdownCentroCusto(),
        if (!_ehSubstituicao) ...[
          const SizedBox(height: 10),
          GestureDetector(
            onTap: _abrirSeletorLideranca,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: _liderancaSelecionada.values.every((v) => v == null)
                      ? const Color(0xFFE5E7EB)
                      : AppColors.laranja,
                  width: _liderancaSelecionada.values.every((v) => v == null) ? 1 : 1.5,
                ),
              ),
              child: Row(children: [
                Icon(Icons.groups_outlined, size: 18, color: AppColors.cinzaTexto),
                const SizedBox(width: 10),
                Expanded(
                  child: _liderancaSelecionada.values.every((v) => v == null)
                      ? Text('Escolher líderes...',
                          style: GoogleFonts.poppins(
                              fontSize: 13, color: AppColors.cinzaTexto))
                      : Text(
                          _liderancaSelecionada.entries
                              .where((e) => e.value != null)
                              .map((e) => '${_rotuloNivel(e.key)}: ${e.value!['nome']}')
                              .join(' · '),
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(fontSize: 13, color: AppColors.dark),
                        ),
                ),
                const Icon(Icons.chevron_right_rounded, color: AppColors.cinzaTexto),
              ]),
            ),
          ),
        ],
        const SizedBox(height: 10),
        _dropdownFilial(),
        const SizedBox(height: 20),

        // Motivo
        _secao('Motivo / Justificativa'),
        const SizedBox(height: 8),
        Text(
          'Opcional — explique brevemente a necessidade.',
          style: GoogleFonts.poppins(fontSize: 11, color: AppColors.cinzaTexto),
        ),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
          ),
          child: TextField(
            controller: _motivoCtrl,
            maxLines: 4,
            style: GoogleFonts.poppins(fontSize: 14, color: AppColors.dark),
            decoration: InputDecoration(
              hintText: 'Ex: Aumento de demanda no setor, saída de colaborador...',
              hintStyle:
                  GoogleFonts.poppins(fontSize: 13, color: AppColors.cinzaTexto.withOpacity(0.6)),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.all(16),
            ),
          ),
        ),
        const SizedBox(height: 32),

        // Botão enviar
        SizedBox(
          width: double.infinity,
          height: 54,
          child: ElevatedButton(
            onPressed: (_ehSubstituicao && !_substituicaoCompleta) ||
                    (!_ehSubstituicao && _docAprovacao == null) ||
                    _horarioEntrada == null ||
                    _horarioSaida == null ||
                    _centroCustoCtrl.text.trim().isEmpty ||
                    (!_ehSubstituicao &&
                        _liderancaSelecionada.values.every((v) => v == null)) ||
                    _filialSelecionada == null
                ? null
                : () async {
                    if (_chamadoTiAtivo) {
                      setState(() => _mostrarEtapa3 = true);
                    } else {
                      await _enviar();
                    }
                  },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.magenta,
              disabledBackgroundColor: AppColors.cinzaTexto.withOpacity(0.3),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              elevation: 0,
            ),
            child: Text(
              _ehSubstituicao && !_substituicaoCompleta
                  ? (_quantidade > 1
                      ? 'Selecione $_quantidade colaboradores a substituir'
                      : 'Selecione quem será substituído')
                  : (_chamadoTiAtivo ? 'Continuar' : 'Enviar solicitação'),
              style: GoogleFonts.poppins(
                  fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ],
    );
  }

  // ── Etapa 3: Chamado de TI ──────────────────────────────────────────────────────

  Widget _buildEtapa3() {
    final precisaObservacao =
        _precisaOffice365 == true || _precisaMaquina == true;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 40),
      children: [
        _secao('Essa vaga vai precisar de chamado de TI?', obrigatorio: true),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _botaoTipo(
                label: 'Não',
                icone: Icons.close_rounded,
                selecionado: _abrirChamadoTI == false,
                onTap: () => setState(() {
                  _abrirChamadoTI = false;
                  _precisaUsuarioRede = null;
                  _acessoIgualColaborador = null;
                  _precisaOffice365 = null;
                  _precisaMaquina = null;
                  _observacaoTICtrl.clear();
                }),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _botaoTipo(
                label: 'Sim',
                icone: Icons.build_outlined,
                selecionado: _abrirChamadoTI == true,
                onTap: () => setState(() => _abrirChamadoTI = true),
              ),
            ),
          ],
        ),
        if (_abrirChamadoTI == true) ...[
          const SizedBox(height: 24),
          _secao('Precisa de usuário de rede?', obrigatorio: true),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _botaoTipo(
                  label: 'Não',
                  icone: Icons.close_rounded,
                  selecionado: _precisaUsuarioRede == false,
                  onTap: () => setState(() {
                    _precisaUsuarioRede = false;
                    _acessoIgualColaborador = null;
                  }),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _botaoTipo(
                  label: 'Sim',
                  icone: Icons.person_outline_rounded,
                  selecionado: _precisaUsuarioRede == true,
                  onTap: () {
                    setState(() => _precisaUsuarioRede = true);
                    if (_equipe.isEmpty) _carregarEquipe();
                  },
                ),
              ),
            ],
          ),
          if (_precisaUsuarioRede == true) ...[
            const SizedBox(height: 16),
            _secao('Acesso igual ao de qual colaborador?', obrigatorio: true),
            const SizedBox(height: 8),
            Text(
              'Colaboradores do mesmo setor da vaga.',
              style: GoogleFonts.poppins(fontSize: 11, color: AppColors.cinzaTexto),
            ),
            const SizedBox(height: 8),
            if (_carregandoEquipe)
              const Center(
                  child: Padding(
                padding: EdgeInsets.all(16),
                child: CircularProgressIndicator(color: AppColors.magenta),
              ))
            else if (_equipeDoSetorDaVaga.isEmpty)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  'Nenhum colaborador encontrado no setor desta vaga.',
                  style: GoogleFonts.poppins(fontSize: 13, color: AppColors.cinzaTexto),
                ),
              )
            else
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _acessoIgualColaborador != null
                        ? AppColors.laranja
                        : const Color(0xFFE5E7EB),
                    width: _acessoIgualColaborador != null ? 1.5 : 1,
                  ),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: DropdownButtonHideUnderline(
                  // Value é a matrícula — mesmo motivo do dropdown de
                  // "Colaborador a substituir" acima.
                  child: DropdownButton<String>(
                    value: _acessoIgualColaborador?.matricula,
                    isExpanded: true,
                    hint: Text('Selecione...',
                        style:
                            GoogleFonts.poppins(fontSize: 13, color: AppColors.cinzaTexto)),
                    style: GoogleFonts.poppins(fontSize: 13, color: AppColors.dark),
                    items: _equipeDoSetorDaVaga.map((c) {
                      return DropdownMenuItem(
                        value: c.matricula,
                        child: Text(
                            '${c.nome} – ${c.cargo}${c.demitido ? ' (desligado)' : ''}',
                            overflow: TextOverflow.ellipsis),
                      );
                    }).toList(),
                    onChanged: (matricula) => setState(() {
                      _acessoIgualColaborador = matricula == null
                          ? null
                          : _equipeDoSetorDaVaga
                              .firstWhere((c) => c.matricula == matricula);
                    }),
                  ),
                ),
              ),
          ],
          const SizedBox(height: 24),
          _secao('Precisa de Office 365 (Excel, Word e Power Point)?', obrigatorio: true),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _botaoTipo(
                  label: 'Não',
                  icone: Icons.close_rounded,
                  selecionado: _precisaOffice365 == false,
                  onTap: () => setState(() => _precisaOffice365 = false),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _botaoTipo(
                  label: 'Sim',
                  icone: Icons.email_outlined,
                  selecionado: _precisaOffice365 == true,
                  onTap: () => setState(() => _precisaOffice365 = true),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          _secao('Precisa de máquina?', obrigatorio: true),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _botaoTipo(
                  label: 'Não',
                  icone: Icons.close_rounded,
                  selecionado: _precisaMaquina == false,
                  onTap: () => setState(() => _precisaMaquina = false),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _botaoTipo(
                  label: 'Sim',
                  icone: Icons.computer_outlined,
                  selecionado: _precisaMaquina == true,
                  onTap: () => setState(() => _precisaMaquina = true),
                ),
              ),
            ],
          ),
          if (precisaObservacao) ...[
            const SizedBox(height: 24),
            _secao('Alguma especificidade?', obrigatorio: _precisaMaquina == true),
            const SizedBox(height: 4),
            Text(
              _precisaMaquina == true
                  ? 'Obrigatório: informe os dados da máquina (configuração, sistemas, periféricos...).'
                  : 'Ex: versão do Office, configuração da máquina, sistema específico...',
              style: GoogleFonts.poppins(fontSize: 11, color: AppColors.cinzaTexto),
            ),
            const SizedBox(height: 8),
            _campoTexto(
              ctrl: _observacaoTICtrl,
              label: 'Observação',
              icone: Icons.notes_outlined,
            ),
          ],
        ],
        const SizedBox(height: 32),
        SizedBox(
          width: double.infinity,
          height: 54,
          child: ElevatedButton(
            onPressed: (_enviando || !_podeEnviarEtapa3)
                ? null
                : _enviar,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.magenta,
              disabledBackgroundColor: AppColors.cinzaTexto.withOpacity(0.3),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              elevation: 0,
            ),
            child: _enviando
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : Text('Enviar para o RH',
                    style: GoogleFonts.poppins(
                        fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
          ),
        ),
      ],
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────────────

  Widget _secao(String titulo, {bool obrigatorio = false}) => RichText(
        text: TextSpan(
          style: GoogleFonts.poppins(
              fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.dark),
          children: [
            TextSpan(text: titulo),
            if (obrigatorio)
              TextSpan(
                text: ' *',
                style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.magenta),
              ),
          ],
        ),
      );

  Widget _horarioPicker({
    required String label,
    required TimeOfDay? valor,
    required ValueChanged<TimeOfDay> onSelecionado,
  }) {
    return GestureDetector(
      onTap: () async {
        final picked = await showTimePicker(
          context: context,
          initialTime: valor ?? const TimeOfDay(hour: 8, minute: 0),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
            child: child!,
          ),
        );
        if (picked != null) onSelecionado(picked);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: valor != null ? AppColors.laranja : const Color(0xFFE5E7EB),
            width: valor != null ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(Icons.access_time_rounded,
                size: 18,
                color: valor != null ? AppColors.laranja : AppColors.cinzaTexto),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                valor != null ? _timeStr(valor) : label,
                style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: valor != null ? FontWeight.w600 : FontWeight.normal,
                    color: valor != null ? AppColors.dark : AppColors.cinzaTexto),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _botaoTipo({
    required String label,
    required IconData icone,
    required bool selecionado,
    required VoidCallback onTap,
  }) {
    final cor = selecionado ? AppColors.laranja : AppColors.cinzaTexto.withOpacity(0.5);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: selecionado ? AppColors.laranja.withOpacity(0.08) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selecionado ? AppColors.laranja : const Color(0xFFE5E7EB),
            width: selecionado ? 1.5 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icone, color: cor, size: 26),
            const SizedBox(height: 6),
            Text(label,
                style: GoogleFonts.poppins(
                    fontSize: 13, fontWeight: FontWeight.w600, color: cor)),
          ],
        ),
      ),
    );
  }

  Widget _dropdownCentroCusto() {
    final atual = _centroCustoCtrl.text.trim();
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: DropdownButtonFormField<String>(
        value: _centrosCusto.any((c) => c['cod'] == atual) ? atual : null,
        isExpanded: true,
        onChanged: (v) => setState(() => _centroCustoCtrl.text = v ?? ''),
        style: GoogleFonts.poppins(fontSize: 14, color: AppColors.dark),
        decoration: InputDecoration(
          labelText: 'Centro de custo',
          labelStyle:
              GoogleFonts.poppins(fontSize: 12, color: AppColors.cinzaTexto),
          prefixIcon: const Icon(Icons.account_balance_outlined,
              size: 18, color: AppColors.cinzaTexto),
          filled: true,
          fillColor: Colors.white,
          border: InputBorder.none,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        ),
        items: _centrosCusto.map((c) {
          final setor = c['setor'] ?? '';
          return DropdownMenuItem(
            value: c['cod'],
            child: Text(
              setor.isEmpty ? c['cod']! : '${c['cod']} · $setor',
              overflow: TextOverflow.ellipsis,
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _campoTexto({
    required TextEditingController ctrl,
    required String label,
    required IconData icone,
  }) =>
      Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE5E7EB)),
        ),
        child: TextField(
          controller: ctrl,
          onChanged: (_) => setState(() {}),
          style: GoogleFonts.poppins(fontSize: 14, color: AppColors.dark),
          decoration: InputDecoration(
            labelText: label,
            labelStyle:
                GoogleFonts.poppins(fontSize: 12, color: AppColors.cinzaTexto),
            prefixIcon:
                Icon(icone, size: 18, color: AppColors.cinzaTexto),
            filled: true,
            fillColor: Colors.white,
            border: InputBorder.none,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          ),
        ),
      );

  Widget _dropdownFilial() {
    // O value do DropdownButton precisa bater com exatamente um item. Usar o
    // 'nome' como value quebra silenciosamente (dropdown não abre, sem erro
    // visível em build de produção) quando duas filiais têm o mesmo nome de
    // exibição — a 'chave' (código da filial) é a que garante unicidade.
    final chaveSelecionada = _filiais
        .firstWhere((f) => f['nome'] == _filialSelecionada, orElse: () => const {})['chave']
        as String?;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: _filialSelecionada != null
              ? AppColors.laranja
              : const Color(0xFFE5E7EB),
          width: _filialSelecionada != null ? 1.5 : 1,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: Row(children: [
        Icon(Icons.location_city_outlined,
            size: 18, color: AppColors.cinzaTexto),
        const SizedBox(width: 8),
        Expanded(
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: chaveSelecionada,
              hint: Text('Filial',
                  style: GoogleFonts.poppins(
                      fontSize: 13, color: AppColors.cinzaTexto)),
              isExpanded: true,
              style: GoogleFonts.poppins(fontSize: 14, color: AppColors.dark),
              items: _filiais.map((f) {
                final nome = f['nome'] as String;
                final chave = f['chave'] as String;
                return DropdownMenuItem<String>(
                  value: chave,
                  child: Text('$nome ($chave)'),
                );
              }).toList(),
              onChanged: (novaChave) {
                final nome = _filiais.firstWhere(
                    (f) => f['chave'] == novaChave)['nome'] as String;
                setState(() => _filialSelecionada = nome);
              },
            ),
          ),
        ),
      ]),
    );
  }

  Widget _tag(String label, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(label,
            style: GoogleFonts.poppins(
                fontSize: 10, fontWeight: FontWeight.w500, color: color)),
      );
}
