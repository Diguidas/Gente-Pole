import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/app_theme.dart';
import '../../models/colaborador_model.dart';
import '../../services/api_service.dart';
import '../solicitacoes/solicitacoes_screen.dart'
    show CampoRotulado, SolicitacaoDialogShell, decoracaoCampo, formatarDataAdmissao;
import '../solicitacoes/solicitacao_form_widgets.dart';

/// Formulários do módulo Gestor (Solicitações e Facilites). Porta de
/// `solicitacoes_gestor_formularios.dart` do gentepole_admin — mesmos campos,
/// dropdowns/enums e payloads.
const _corGestor = AppColors.laranja;

/// Meses completos de empresa a partir de `data_admissao` (ISO). Null se não
/// houver data válida.
int? mesesDeEmpresa(ColaboradorModel c) {
  if (c.dataAdmissao == null) return null;
  final d = DateTime.tryParse(c.dataAdmissao!);
  if (d == null) return null;
  final now = DateTime.now();
  var meses = (now.year - d.year) * 12 + now.month - d.month;
  if (now.day < d.day) meses--;
  return meses < 0 ? 0 : meses;
}

/// Dropdown de colaborador da equipe do gestor, reaproveitado nos formulários
/// abaixo que precisam "escolher o colaborador".
/// Escolha de colaborador da equipe com busca por nome ou matrícula (digite para filtrar).
class _DropdownColaboradorEquipe extends StatelessWidget {
  final List<ColaboradorModel> equipe;
  final ColaboradorModel? selecionado;
  final ValueChanged<ColaboradorModel?> onChanged;
  const _DropdownColaboradorEquipe(
      {required this.equipe, required this.selecionado, required this.onChanged});

  static String _rot(ColaboradorModel c) => '${c.nome} (${c.matricula})';

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => Autocomplete<ColaboradorModel>(
        initialValue: TextEditingValue(text: selecionado == null ? '' : _rot(selecionado!)),
        displayStringForOption: _rot,
        optionsBuilder: (v) {
          final q = v.text.trim().toLowerCase();
          if (q.isEmpty || (selecionado != null && v.text == _rot(selecionado!))) return equipe;
          final partes = q.split(RegExp(r'\s+'));
          return equipe.where((c) {
            final t = _rot(c).toLowerCase();
            return partes.every(t.contains);
          });
        },
        onSelected: onChanged,
        fieldViewBuilder: (context, ctrl, foco, _) => TextField(
          controller: ctrl,
          focusNode: foco,
          decoration: decoracaoCampo(hint: 'Digite o nome ou a matrícula').copyWith(
            prefixIcon: const Icon(Icons.search, size: 18),
            suffixIcon: selecionado == null
                ? null
                : IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () {
                      ctrl.clear();
                      onChanged(null);
                    },
                  ),
          ),
          onChanged: (t) {
            if (selecionado != null && t != _rot(selecionado!)) onChanged(null);
          },
        ),
        optionsViewBuilder: (context, onSel, opcoes) => Align(
          alignment: Alignment.topLeft,
          child: Material(
            elevation: 4,
            borderRadius: BorderRadius.circular(10),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: 240, maxWidth: box.maxWidth),
              child: ListView(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                children: [
                  for (final c in opcoes)
                    ListTile(dense: true, title: Text(_rot(c), overflow: TextOverflow.ellipsis), onTap: () => onSel(c)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Widget _botaoAnexo(String? nome, String vazio, IconData icone, VoidCallback onTap) {
  return OutlinedButton.icon(
    onPressed: onTap,
    icon: Icon(icone, size: 18),
    label: Text(nome ?? vazio, overflow: TextOverflow.ellipsis),
    style: OutlinedButton.styleFrom(
      alignment: Alignment.centerLeft,
      minimumSize: const Size(double.infinity, 44),
      side: const BorderSide(color: Color(0xFFE2E8F0)),
    ),
  );
}

// ─── Móveis Administrativos ─────────────────────────────────────────────────

class DialogMoveisAdministrativos extends StatefulWidget {
  final ColaboradorModel gestor;
  final List<ColaboradorModel> equipe;
  final ApiService api;
  const DialogMoveisAdministrativos(
      {super.key, required this.gestor, required this.equipe, required this.api});

  @override
  State<DialogMoveisAdministrativos> createState() =>
      _DialogMoveisAdministrativosState();
}

class _DialogMoveisAdministrativosState
    extends State<DialogMoveisAdministrativos> {
  String _tipo = 'material';
  final _ordemInvestimentoCtrl = TextEditingController();
  final _descricaoCtrl = TextEditingController();
  final _linkCtrl = TextEditingController();
  PlatformFile? _foto;
  bool _enviando = false;
  String? _erro;

  @override
  void dispose() {
    _ordemInvestimentoCtrl.dispose();
    _descricaoCtrl.dispose();
    _linkCtrl.dispose();
    super.dispose();
  }

  Future<void> _escolherFoto() async {
    final resultado =
        await FilePicker.platform.pickFiles(withData: true, type: FileType.image);
    if (!mounted) return;
    if (resultado != null && resultado.files.isNotEmpty) {
      setState(() => _foto = resultado.files.first);
    }
  }

  Future<void> _enviar() async {
    if (_descricaoCtrl.text.trim().isEmpty) {
      setState(() => _erro = 'Descreva o pedido.');
      return;
    }
    setState(() {
      _enviando = true;
      _erro = null;
    });
    try {
      String? fotoUrl;
      if (_foto != null) {
        fotoUrl = await widget.api.uploadAnexoSolicitacao(
            Uint8List.fromList(_foto!.bytes!), _foto!.name);
      }
      await widget.api.criarSolicitacao(
        tipo: 'moveis_administrativos',
        payload: {
          'Tipo de solicitação': _tipo == 'material' ? 'Material' : 'Serviço',
          'Ordem de investimento': _ordemInvestimentoCtrl.text.trim(),
          'Descrição': _descricaoCtrl.text.trim(),
          'Referência (link)': _linkCtrl.text.trim(),
          if (fotoUrl != null) 'Referência (foto)': fotoUrl,
        },
        abertoPorId: widget.gestor.id,
        abertoPorNome: widget.gestor.nome,
        abertoPorPapel: 'gestor',
        setor: widget.gestor.setor,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _enviando = false;
        _erro = 'Erro ao enviar: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SolicitacaoDialogShell(
      titulo: 'Móveis Administrativos',
      subtitulo: 'Peça material ou serviço de mobiliário para o setor',
      cor: _corGestor,
      erro: _erro,
      enviando: _enviando,
      onEnviar: _enviar,
      campos: [
        CartaoSolicitante(
          nome: widget.gestor.nome,
          detalhes: ['Matrícula ${widget.gestor.matricula}', widget.gestor.cargo ?? '', widget.gestor.setor ?? ''],
          cor: _corGestor,
        ),
        const SecaoFormulario(
            titulo: 'O que você precisa',
            descricao: 'Material (comprar um item) ou serviço (reparo, montagem).',
            cor: _corGestor),
        CampoRotulado(
          label: 'Tipo de solicitação',
          obrigatorio: true,
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'material', label: Text('Material')),
              ButtonSegment(value: 'servico', label: Text('Serviço')),
            ],
            selected: {_tipo},
            onSelectionChanged: (v) => setState(() => _tipo = v.first),
          ),
        ),
        CampoRotulado(
            label: 'Ordem de investimento',
            ajuda: 'Número da ordem (OI) a que este gasto será ligado.',
            child: TextField(
                controller: _ordemInvestimentoCtrl, decoration: decoracaoCampo())),
        CampoRotulado(
            label: 'Descrição',
            obrigatorio: true,
            ajuda: 'Descreva o item ou o serviço, com medidas e quantidade se for o caso.',
            child: TextField(
                controller: _descricaoCtrl,
                maxLines: 3,
                decoration: decoracaoCampo())),
        const SizedBox(height: 4),
        const SecaoFormulario(
            titulo: 'Referências',
            descricao: 'Ajudam o Facilites a entender o que você quer.',
            cor: _corGestor),
        CampoRotulado(
            label: 'Link de referência',
            ajuda: 'Um anúncio ou página com o produto desejado.',
            child: TextField(
                controller: _linkCtrl,
                decoration: decoracaoCampo(hint: 'https://...'))),
        CampoRotulado(
          label: 'Foto de referência',
          ajuda: 'Opcional.',
          child: _botaoAnexo(
              _foto?.name, 'Escolher foto', Icons.image_outlined, _escolherFoto),
        ),
      ],
    );
  }
}

// ─── Uber ───────────────────────────────────────────────────────────────────

const _trajetosUber = [
  'Evento/Reunião Externa - Casa',
  'Casa - Evento/Reunião Externa',
  'Evento/Reunião Externa - Trabalho',
  'Trabalho - Evento/Reunião Externa',
  'Trabalho - Trabalho',
  'Casa - Trabalho',
  'Trabalho - Casa',
  'Encomenda Flash',
  'Evento Marketing/Trade',
  'Aeroporto - Pole Piauí',
  'Pole Piauí - Aeroporto',
  'Casa - Aeroporto',
  'Aeroporto - Casa',
  'Granja - Filial',
  'Filial - Granja',
  'Granja - Casa',
  'Casa - Granja',
];

class DialogUber extends StatefulWidget {
  final ColaboradorModel gestor;
  final List<ColaboradorModel> equipe;
  final ApiService api;

  /// Rota que originou este Uber (escolha "Uber Flash"): pré-preenche o
  /// formulário com os dados da rota e registra o vínculo no pedido.
  final Map<String, dynamic>? rotaOrigem;
  const DialogUber(
      {super.key,
      required this.gestor,
      required this.equipe,
      required this.api,
      this.rotaOrigem});

  @override
  State<DialogUber> createState() => _DialogUberState();
}

// Tipo de campo pedido para cada ponta (partida/destino) do trajeto.
enum _TipoPonta { unidade, aeroporto, endereco }

class _DialogUberState extends State<DialogUber> {
  DateTime _data = DateTime.now();
  DateTime _dataFim = DateTime.now();
  ColaboradorModel? _passageiro;
  bool _externo = false;
  final _nomeExternoCtrl = TextEditingController();
  final _docExternoCtrl = TextEditingController();
  final _emailUberCtrl = TextEditingController();
  String? _trajeto;
  List<Map<String, dynamic>> _filiais = [];
  bool _carregandoFiliais = true;
  String? _unidadePartida;
  String? _unidadeDestino;
  final _enderecoPartidaCtrl = TextEditingController();
  final _enderecoDestinoCtrl = TextEditingController();
  final _centroCustoCtrl = TextEditingController();
  // 'comum' = corridas pontuais (com prazo); 'fixo' = Uber ativo em tempo integral.
  String _modo = 'comum';
  final _justificativaFixoCtrl = TextEditingController();
  bool _aceiteFixo = false;
  final _obsCtrl = TextEditingController();
  bool _enviando = false;
  String? _erro;

  /// Uber Flash escolhido numa rota: traz data, solicitante, trajeto
  /// "Encomenda Flash" (partida/destino livres), endereços e centro de custo.
  void _preencherDaRota() {
    final rota = widget.rotaOrigem;
    if (rota == null) return;
    final p = (rota['payload'] as Map?)?.cast<String, dynamic>() ?? const {};
    String t(String k) => (p[k] ?? '').toString();

    final partes = t('Data da rota').split('/');
    if (partes.length == 3) {
      final d = int.tryParse(partes[0]),
          m = int.tryParse(partes[1]),
          a = int.tryParse(partes[2]);
      if (d != null && m != null && a != null) _data = DateTime(a, m, d);
    }
    _dataFim = _data;
    final mat = t('Matrícula');
    for (final c in widget.equipe) {
      if (c.matricula == mat) _passageiro = c;
    }
    _trajeto = 'Encomenda Flash';
    _enderecoPartidaCtrl.text = t('Local de saída');
    _enderecoDestinoCtrl.text = t('Local de destino');
    _centroCustoCtrl.text = t('Centro de custo');
    final tarefa = t('Descrição da tarefa');
    _obsCtrl.text =
        'Uber Flash da rota nº ${rota['id']}${tarefa.isEmpty ? '' : ' — $tarefa'}';
  }

  @override
  void initState() {
    super.initState();
    _preencherDaRota();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final filiais = await widget.api.listarFiliais();
      if (!mounted) return;
      setState(() {
        _filiais = filiais;
        _carregandoFiliais = false;
      });
    });
  }

  @override
  void dispose() {
    _emailUberCtrl.dispose();
    _enderecoPartidaCtrl.dispose();
    _enderecoDestinoCtrl.dispose();
    _centroCustoCtrl.dispose();
    _justificativaFixoCtrl.dispose();
    _obsCtrl.dispose();
    super.dispose();
  }

  // "A - B" vira duas pontas; um trajeto sem hífen (Encomenda Flash, Evento
  // Marketing/Trade) pede partida e destino livres, os dois genéricos.
  (String, String) get _pontas {
    if (_trajeto == null) return ('', '');
    final partes = _trajeto!.split(' - ');
    if (partes.length == 2) return (partes[0], partes[1]);
    return (_trajeto!, _trajeto!);
  }

  _TipoPonta _tipoDaPonta(String ponta) {
    if (ponta.contains('Trabalho') || ponta == 'Filial') {
      return _TipoPonta.unidade;
    }
    if (ponta.contains('Aeroporto') ||
        ponta.contains('Pole Piauí') ||
        ponta == 'Granja') {
      return _TipoPonta.aeroporto;
    }
    return _TipoPonta.endereco;
  }

  bool get _passageiroOk =>
      _externo ? _nomeExternoCtrl.text.trim().isNotEmpty : _passageiro != null;

  /// Texto gravado na solicitação: "Nome (matrícula)" ou "Nome (EXTERNO)".
  String get _passageiroTexto {
    if (!_externo) return '${_passageiro!.nome} (${_passageiro!.matricula})';
    final doc = _docExternoCtrl.text.trim();
    return '${_nomeExternoCtrl.text.trim()} (EXTERNO${doc.isEmpty ? '' : ' — doc. $doc'})';
  }

  Widget _campoPassageiro(String label) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        dense: true,
        value: _externo,
        onChanged: (v) => setState(() => _externo = v ?? false),
        title: Text('Pessoa externa (não é colaborador)',
            style: GoogleFonts.poppins(fontSize: 12.5)),
      ),
      if (_externo) ...[
        CampoRotulado(
          label: 'Nome completo',
          obrigatorio: true,
          child: TextField(
              controller: _nomeExternoCtrl, decoration: decoracaoCampo()),
        ),
        CampoRotulado(
          label: 'CPF ou documento (opcional)',
          child: TextField(
              controller: _docExternoCtrl, decoration: decoracaoCampo()),
        ),
      ] else
        CampoRotulado(
          label: label,
          obrigatorio: true,
          child: _DropdownColaboradorEquipe(
              equipe: widget.equipe,
              selecionado: _passageiro,
              onChanged: (c) => setState(() => _passageiro = c)),
        ),
    ]);
  }

  Future<void> _enviar() async {
    if (!_passageiroOk ||
        _emailUberCtrl.text.trim().isEmpty ||
        _trajeto == null ||
        _centroCustoCtrl.text.trim().isEmpty) {
      setState(() =>
          _erro = 'Preencha passageiro, e-mail, trajeto e centro de custo.');
      return;
    }
    final (partida, destino) = _pontas;
    final tipoPartida = _tipoDaPonta(partida);
    final tipoDestino = _tipoDaPonta(destino);
    if (tipoPartida == _TipoPonta.unidade && _unidadePartida == null) {
      setState(() => _erro = 'Selecione a unidade de partida.');
      return;
    }
    if (tipoDestino == _TipoPonta.unidade && _unidadeDestino == null) {
      setState(() => _erro = 'Selecione a unidade de destino.');
      return;
    }
    if (tipoPartida == _TipoPonta.endereco &&
        _enderecoPartidaCtrl.text.trim().isEmpty) {
      setState(() => _erro = 'Informe o endereço de partida.');
      return;
    }
    if (tipoDestino == _TipoPonta.endereco &&
        _enderecoDestinoCtrl.text.trim().isEmpty) {
      setState(() => _erro = 'Informe o endereço de destino.');
      return;
    }
    setState(() {
      _enviando = true;
      _erro = null;
    });
    try {
      final dataStr =
          '${_data.day.toString().padLeft(2, '0')}/${_data.month.toString().padLeft(2, '0')}/${_data.year}';
      final fimStr =
          '${_dataFim.day.toString().padLeft(2, '0')}/${_dataFim.month.toString().padLeft(2, '0')}/${_dataFim.year}';
      String descreverPonta(_TipoPonta tipo, String ponta, String? unidade,
          TextEditingController enderecoCtrl) {
        return switch (tipo) {
          _TipoPonta.unidade => 'Unidade: ${unidade ?? ''}',
          _TipoPonta.aeroporto => ponta,
          _TipoPonta.endereco => enderecoCtrl.text.trim(),
        };
      }

      await widget.api.criarSolicitacao(
        tipo: 'uber',
        payload: {
          'Data inicial': dataStr,
          'Data final': fimStr,
          'Passageiro': _passageiroTexto,
          'E-mail Uber do passageiro': _emailUberCtrl.text.trim(),
          'Trajeto': _trajeto,
          'Partida': descreverPonta(
              tipoPartida, partida, _unidadePartida, _enderecoPartidaCtrl),
          'Destino': descreverPonta(
              tipoDestino, destino, _unidadeDestino, _enderecoDestinoCtrl),
          'Centro de custo solicitante': _centroCustoCtrl.text.trim(),
          'Observação': _obsCtrl.text.trim(),
          if (widget.rotaOrigem != null)
            'Rota de origem':
                'Rota nº ${widget.rotaOrigem!['id']} (escolha: Uber Flash)',
        },
        abertoPorId: widget.gestor.id,
        abertoPorNome: widget.gestor.nome,
        abertoPorPapel: 'gestor',
        setor: widget.gestor.setor,
        colunasExtras: {
          'prazo_fim': _dataFim.toIso8601String().substring(0, 10),
        },
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _enviando = false;
        _erro = 'Erro ao enviar: $e';
      });
    }
  }

  Future<void> _enviarFixo() async {
    if (!_passageiroOk ||
        _emailUberCtrl.text.trim().isEmpty ||
        _centroCustoCtrl.text.trim().isEmpty ||
        _justificativaFixoCtrl.text.trim().isEmpty) {
      setState(() => _erro =
          'Preencha colaborador, e-mail Uber, centro de custo e justificativa.');
      return;
    }
    if (!_aceiteFixo) {
      setState(() => _erro =
          'Marque que você entende e aceita o Uber fixo em tempo integral.');
      return;
    }
    setState(() {
      _enviando = true;
      _erro = null;
    });
    try {
      await widget.api.criarSolicitacao(
        tipo: 'uber_fixo',
        payload: {
          'Colaborador': _passageiroTexto,
          'E-mail Uber do colaborador': _emailUberCtrl.text.trim(),
          'Centro de custo solicitante': _centroCustoCtrl.text.trim(),
          'Justificativa': _justificativaFixoCtrl.text.trim(),
          'Aceite':
              'O gestor entende e aceita que o Uber ficará ativo para este colaborador em tempo integral, até solicitar o cancelamento.',
        },
        abertoPorId: widget.gestor.id,
        abertoPorNome: widget.gestor.nome,
        abertoPorPapel: 'gestor',
        setor: widget.gestor.setor,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _enviando = false;
        _erro = 'Erro ao enviar: $e';
      });
    }
  }

  Widget _campoPonta(String label, String ponta, String? unidadeSelecionada,
      ValueChanged<String?> onUnidade, TextEditingController enderecoCtrl) {
    final tipo = _tipoDaPonta(ponta);
    switch (tipo) {
      case _TipoPonta.unidade:
        return CampoRotulado(
          label: 'Unidade ($label)',
          child: _carregandoFiliais
              ? const SizedBox(
                  height: 24,
                  width: 24,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : DropdownButtonFormField<String>(
                  value: unidadeSelecionada,
                  isExpanded: true,
                  decoration: decoracaoCampo(),
                  items: _filiais
                      .map((f) => DropdownMenuItem(
                          value: f['nome'] as String,
                          child: Text(f['nome'] as String)))
                      .toList(),
                  onChanged: onUnidade,
                ),
        );
      case _TipoPonta.aeroporto:
        return CampoRotulado(
          label: label,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(10)),
            child: Text(ponta,
                style: GoogleFonts.poppins(
                    fontSize: 13, color: AppColors.cinzaTexto)),
          ),
        );
      case _TipoPonta.endereco:
        return CampoRotulado(
            label: 'Endereço de $label',
            child: TextField(
                controller: enderecoCtrl, decoration: decoracaoCampo()));
    }
  }

  @override
  Widget build(BuildContext context) {
    return SolicitacaoDialogShell(
      titulo: 'Solicitar Uber',
      subtitulo: _modo == 'fixo'
          ? 'Uber ativo em tempo integral para um colaborador'
          : 'Corrida avulsa, com data inicial e final',
      cor: _corGestor,
      erro: _erro,
      enviando: _enviando,
      onEnviar: _modo == 'fixo' ? _enviarFixo : _enviar,
      campos: [
        CartaoSolicitante(
          nome: widget.gestor.nome,
          detalhes: ['Matrícula ${widget.gestor.matricula}', widget.gestor.cargo ?? '', widget.gestor.setor ?? ''],
          cor: _corGestor,
        ),
        const SecaoFormulario(
            titulo: 'Tipo de Uber',
            descricao: 'Comum: corrida por um período. Fixo: ativo até você pedir o cancelamento.',
            cor: _corGestor),
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'comum', label: Text('Comum')),
              ButtonSegment(value: 'fixo', label: Text('Fixo')),
            ],
            selected: {_modo},
            onSelectionChanged: (v) => setState(() {
              _modo = v.first;
              _erro = null;
            }),
          ),
        ),
        if (_modo == 'fixo') ...[
          const SecaoFormulario(titulo: 'Quem vai usar', cor: _corGestor),
          _campoPassageiro('Colaborador'),
          CampoRotulado(
              label: 'E-mail do colaborador cadastrado na Uber',
              obrigatorio: true,
              ajuda: 'O mesmo e-mail da conta Uber da pessoa.',
              child: TextField(
                  controller: _emailUberCtrl, decoration: decoracaoCampo())),
          const SizedBox(height: 4),
          const SecaoFormulario(titulo: 'Custo e motivo', cor: _corGestor),
          CampoRotulado(
              label: 'Centro de custo solicitante',
              obrigatorio: true,
              child: TextField(
                  controller: _centroCustoCtrl, decoration: decoracaoCampo())),
          CampoRotulado(
              label: 'Justificativa',
              obrigatorio: true,
              child: TextField(
                  controller: _justificativaFixoCtrl,
                  maxLines: 3,
                  decoration: decoracaoCampo())),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _aceiteFixo,
            onChanged: (v) => setState(() => _aceiteFixo = v ?? false),
            title: Text(
              'Entendo e aceito que o Uber ficará ativo para este colaborador em tempo integral, até eu solicitar o cancelamento.',
              style: GoogleFonts.poppins(fontSize: 12),
            ),
          ),
        ] else ...[
          const SecaoFormulario(
              titulo: 'Quando',
              descricao: 'Primeiro e último dia em que o Uber fica liberado.',
              cor: _corGestor),
          Row(children: [
            Expanded(
              child: CampoRotulado(
                label: 'Data inicial',
                obrigatorio: true,
                child: OutlinedButton(
                  onPressed: () async {
                    final d = await showDatePicker(
                        context: context,
                        initialDate: _data,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2100));
                    if (d != null) {
                      setState(() {
                        _data = d;
                        if (_dataFim.isBefore(d)) _dataFim = d;
                      });
                    }
                  },
                  child: Text(
                      '${_data.day.toString().padLeft(2, '0')}/${_data.month.toString().padLeft(2, '0')}/${_data.year}'),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: CampoRotulado(
                label: 'Data final',
                obrigatorio: true,
                child: OutlinedButton(
                  onPressed: () async {
                    final d = await showDatePicker(
                        context: context,
                        initialDate: _dataFim,
                        firstDate: _data,
                        lastDate: DateTime(2100));
                    if (d != null) setState(() => _dataFim = d);
                  },
                  child: Text(
                      '${_dataFim.day.toString().padLeft(2, '0')}/${_dataFim.month.toString().padLeft(2, '0')}/${_dataFim.year}'),
                ),
              ),
            ),
          ]),
          const SizedBox(height: 4),
          const SecaoFormulario(titulo: 'Passageiro', cor: _corGestor),
          _campoPassageiro('Passageiro'),
          CampoRotulado(
              label: 'E-mail do passageiro cadastrado na Uber',
              obrigatorio: true,
              ajuda: 'O mesmo e-mail da conta Uber da pessoa.',
              child: TextField(
                  controller: _emailUberCtrl, decoration: decoracaoCampo())),
          const SizedBox(height: 4),
          const SecaoFormulario(
              titulo: 'Trajeto',
              descricao: 'Escolha o tipo de trajeto para informar as pontas.',
              cor: _corGestor),
          CampoRotulado(
            label: 'Trajeto',
            obrigatorio: true,
            child: DropdownButtonFormField<String>(
              value: _trajeto,
              isExpanded: true,
              decoration: decoracaoCampo(),
              items: _trajetosUber
                  .map((t) => DropdownMenuItem(
                      value: t, child: Text(t, overflow: TextOverflow.ellipsis)))
                  .toList(),
              onChanged: (v) => setState(() {
                _trajeto = v;
                _unidadePartida = null;
                _unidadeDestino = null;
              }),
            ),
          ),
          if (_trajeto != null) ...[
            Builder(builder: (_) {
              final (partida, destino) = _pontas;
              return Column(children: [
                _campoPonta('partida', partida, _unidadePartida,
                    (v) => setState(() => _unidadePartida = v), _enderecoPartidaCtrl),
                _campoPonta('destino', destino, _unidadeDestino,
                    (v) => setState(() => _unidadeDestino = v), _enderecoDestinoCtrl),
              ]);
            }),
          ],
          const SizedBox(height: 4),
          const SecaoFormulario(titulo: 'Custo e observações', cor: _corGestor),
          CampoRotulado(
              label: 'Centro de custo solicitante',
              obrigatorio: true,
              child: TextField(
                  controller: _centroCustoCtrl, decoration: decoracaoCampo())),
          CampoRotulado(
              label: 'Observação',
              ajuda: 'Opcional. Horário, ponto de encontro ou qualquer cuidado.',
              child: TextField(
                  controller: _obsCtrl,
                  maxLines: 2,
                  decoration: decoracaoCampo())),
        ],
      ],
    );
  }
}

// ─── Adiantamento de 13º ────────────────────────────────────────────────────

/// Aviso de prazo exibido na abertura da solicitação — pedido só até o dia
/// 10, com depósito no dia 15 do mesmo mês da solicitação.
class _RegrasPrazoAdiantamento13 extends StatelessWidget {
  const _RegrasPrazoAdiantamento13();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1F2),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFFECDD3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.push_pin_outlined,
                size: 14, color: Color(0xFFE11D48)),
            const SizedBox(width: 6),
            Text('Regras de Prazo',
                style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.dark)),
          ]),
          const SizedBox(height: 8),
          RichText(
            text: TextSpan(
              style: GoogleFonts.poppins(
                  fontSize: 12, color: AppColors.dark, height: 1.4),
              children: const [
                TextSpan(text: 'Solicitação até o dia '),
                TextSpan(
                    text: '10', style: TextStyle(fontWeight: FontWeight.w700)),
                TextSpan(text: ' → Depósito no dia '),
                TextSpan(
                    text: '15', style: TextStyle(fontWeight: FontWeight.w700)),
                TextSpan(text: ' do mesmo mês da solicitação.'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class DialogAdiantamento13 extends StatefulWidget {
  final ColaboradorModel gestor;
  final List<ColaboradorModel> equipe;
  final ApiService api;
  const DialogAdiantamento13(
      {super.key, required this.gestor, required this.equipe, required this.api});

  @override
  State<DialogAdiantamento13> createState() => _DialogAdiantamento13State();
}

class _DialogAdiantamento13State extends State<DialogAdiantamento13> {
  ColaboradorModel? _colabAlvo;
  bool _enviando = false;
  String? _erro;

  /// Só quem já tem 6 meses ou mais de empresa pode pedir adiantamento de 13º.
  List<ColaboradorModel> get _equipeElegivel =>
      widget.equipe.where((c) => (mesesDeEmpresa(c) ?? 0) >= 6).toList();

  Future<void> _enviar() async {
    if (_colabAlvo == null) {
      setState(() => _erro = 'Selecione o colaborador.');
      return;
    }
    setState(() {
      _enviando = true;
      _erro = null;
    });
    try {
      await widget.api.criarSolicitacao(
        tipo: 'adiantamento_13',
        payload: {
          'Colaborador': _colabAlvo!.nome,
          'Matrícula': _colabAlvo!.matricula,
          'Cargo': _colabAlvo!.cargo,
          if (formatarDataAdmissao(_colabAlvo!.dataAdmissao) != null)
            'Data de admissão': formatarDataAdmissao(_colabAlvo!.dataAdmissao),
        },
        abertoPorId: widget.gestor.id,
        abertoPorNome: widget.gestor.nome,
        abertoPorPapel: 'gestor',
        setor: widget.gestor.setor,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _enviando = false;
        _erro = 'Erro ao enviar: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SolicitacaoDialogShell(
      titulo: 'Adiantamento de 13º',
      subtitulo: 'Peça o adiantamento para um colaborador da equipe',
      cor: _corGestor,
      erro: _erro,
      enviando: _enviando,
      onEnviar: _enviar,
      campos: [
        CartaoSolicitante(
          nome: widget.gestor.nome,
          detalhes: ['Matrícula ${widget.gestor.matricula}', widget.gestor.cargo ?? '', widget.gestor.setor ?? ''],
          cor: _corGestor,
        ),
        const _RegrasPrazoAdiantamento13(),
        const SecaoFormulario(
            titulo: 'Quem recebe',
            descricao: 'Só aparecem colaboradores com 6 meses ou mais de empresa.',
            cor: _corGestor),
        if (_equipeElegivel.isEmpty)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(10)),
            child: Text(
              'Nenhum colaborador da sua equipe já tem 6 meses ou mais de empresa — o adiantamento de 13º só pode ser solicitado depois de completar 6 meses de admissão.',
              style: GoogleFonts.poppins(
                  fontSize: 12, color: AppColors.cinzaTexto),
            ),
          )
        else
          CampoRotulado(
            label: 'Colaborador',
            obrigatorio: true,
            child: _DropdownColaboradorEquipe(
                equipe: _equipeElegivel,
                selecionado: _colabAlvo,
                onChanged: (c) => setState(() => _colabAlvo = c)),
          ),
      ],
    );
  }
}
