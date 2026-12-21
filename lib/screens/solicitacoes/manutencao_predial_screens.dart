import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/app_theme.dart';
import '../../models/colaborador_model.dart';
import '../../services/api_service.dart';
import '../../widgets/app_bar_gradiente.dart';
import 'anexos_nota.dart';
import 'solicitacao_form_widgets.dart';
import 'solicitacoes_screen.dart'
    show CampoRotulado, SolicitacaoDialogShell, decoracaoCampo, codigoSolicitacao;

/// Manutenção Predial no app (gestor/solicitante): abrir o pedido, acompanhar o fluxo, responder às
/// propostas do Facilites, conversar por anotações e avaliar o serviço encerrado.
/// Porta de `manutencao_predial_pagina.dart`/`manutencao_predial_dialogo.dart` e do formulário
/// `DialogManutencaoPredial` do gentepole_admin (mesmos campos, chaves de payload e RPCs).

const _borda = Color(0xFFE2E8F0);
const _verde = Color(0xFF16A34A);
const _vermelho = Color(0xFFDC2626);
const _ambar = Color(0xFFF59E0B);
const _tiposManutencaoPredial = ['Ar Condicionado', 'Prédio ADM', 'Serviço Externo', 'Área Externa Comum'];
const _extVideo = ['mp4', 'mov', 'avi', 'mkv', 'webm', 'm4v', '3gp'];

bool _ehVideoNome(String nome) => _extVideo.contains(nome.split('.').last.toLowerCase());

String _nomeSeguro(String nome) =>
    nome.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');

String _dia(dynamic iso) {
  final d = DateTime.tryParse('${iso ?? ''}');
  if (d == null) return '';
  String p(int n) => n.toString().padLeft(2, '0');
  return '${p(d.day)}/${p(d.month)}/${d.year}';
}

String _dataHora(dynamic iso) {
  final d = DateTime.tryParse('${iso ?? ''}')?.toLocal();
  if (d == null) return '';
  String p(int n) => n.toString().padLeft(2, '0');
  return '${p(d.day)}/${p(d.month)}/${d.year} ${p(d.hour)}:${p(d.minute)}';
}

String _reais(num v) => 'R\$ ${v.toStringAsFixed(2).replaceAll('.', ',')}';

Color _corHex(String? hex, {Color padrao = AppColors.cinzaTexto}) {
  final h = (hex ?? '').replaceAll('#', '');
  if (h.length != 6) return padrao;
  final v = int.tryParse(h, radix: 16);
  return v == null ? padrao : Color(0xFF000000 | v);
}

/// Situação do prazo (a data da proposta aceita; esperar a equipe interna não é atraso).
(String, Color)? situacaoPrazoManutencao(Map<String, dynamic> s) {
  final status = s['status'];
  if (status == 'cancelado') return null;
  final prazo = DateTime.tryParse('${s['prazo_conclusao'] ?? ''}');
  if (prazo == null) return null;
  DateTime dia(DateTime d) => DateTime(d.year, d.month, d.day);
  if (status == 'concluido') {
    final fim = DateTime.tryParse('${s['data_conclusao'] ?? ''}');
    if (fim == null) return null;
    final atraso = dia(fim).difference(dia(prazo)).inDays;
    return atraso > 0
        ? ('Concluído com $atraso dia${atraso == 1 ? '' : 's'} de atraso', _vermelho)
        : ('Concluído no prazo', _verde);
  }
  final dias = dia(prazo).difference(dia(DateTime.now())).inDays;
  if (dias < 0) return ('Atrasado há ${-dias} dia${dias == -1 ? '' : 's'}', _vermelho);
  if (s['execucao_origem'] == 'interna' && status == 'aprovado') {
    return ('Aguardando equipe interna até ${_dia(prazo.toIso8601String())} · sem atraso', const Color(0xFF0891B2));
  }
  if (dias == 0) return ('Prazo é hoje', const Color(0xFFD97706));
  return ('No prazo · até ${_dia(prazo.toIso8601String())}', _verde);
}

Widget chipPrazoManutencao(Map<String, dynamic> s) {
  final r = situacaoPrazoManutencao(s);
  if (r == null) return const SizedBox.shrink();
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: r.$2.withOpacity(0.12), borderRadius: BorderRadius.circular(20)),
    child: Text(r.$1, style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.w700, color: r.$2)),
  );
}

// ─── Formulário do gestor ───────────────────────────────────────────────────

class DialogManutencaoPredial extends StatefulWidget {
  final ColaboradorModel gestor;
  final ApiService api;
  const DialogManutencaoPredial({super.key, required this.gestor, required this.api});

  @override
  State<DialogManutencaoPredial> createState() => _DialogManutencaoPredialState();
}

class _DialogManutencaoPredialState extends State<DialogManutencaoPredial> {
  static const _maxFotos = 5;
  static const _maxDescricao = 2000;

  String? _tipo;
  List<Map<String, String>> _setores = []; // {cod, setor}
  Map<String, String>? _setorSel;
  final _descricaoCtrl = TextEditingController();
  final _centroCustoCtrl = TextEditingController();
  final List<PlatformFile> _fotos = [];
  bool _confirmo = false;
  bool _enviando = false;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _carregarSetores();
  }

  @override
  void dispose() {
    _descricaoCtrl.dispose();
    _centroCustoCtrl.dispose();
    super.dispose();
  }

  Future<void> _carregarSetores() async {
    final g = widget.gestor;
    var lista = <Map<String, String>>[];
    try {
      final centros = await widget.api.listarCentrosCustoDoLider(g.id, g.matricula, g.codCentro, g.setor);
      lista = [
        for (final c in centros)
          if ((c['setor'] ?? '').isNotEmpty) {'cod': c['cod'] ?? '', 'setor': c['setor']!},
      ];
    } catch (_) {}
    // Sem equipe cadastrada: cai no setor do próprio gestor.
    if (lista.isEmpty && (g.setor ?? '').trim().isNotEmpty) {
      lista = [{'cod': g.codCentro ?? '', 'setor': g.setor!}];
    }
    lista.sort((a, b) => a['setor']!.compareTo(b['setor']!));
    if (!mounted) return;
    setState(() {
      _setores = lista;
      if (lista.length == 1) {
        _setorSel = lista.first;
        _centroCustoCtrl.text = lista.first['cod'] ?? '';
      }
    });
  }

  Future<void> _escolherFotos() async {
    final r = await FilePicker.platform.pickFiles(withData: true, allowMultiple: true, type: FileType.media);
    if (!mounted || r == null) return;
    setState(() {
      for (final f in r.files) {
        if (_fotos.length < _maxFotos && f.bytes != null) _fotos.add(f);
      }
    });
  }

  Future<void> _enviar() async {
    final erro = _tipo == null
        ? 'Escolha o tipo de solicitação.'
        : _setorSel == null
            ? 'Selecione o setor.'
            : _centroCustoCtrl.text.trim().isEmpty
                ? 'Informe o centro de custo.'
                : _descricaoCtrl.text.trim().isEmpty
                    ? 'Descreva a situação ou o serviço necessário.'
                    : !_confirmo
                        ? 'Confirme que as informações estão corretas.'
                        : null;
    if (erro != null) {
      setState(() => _erro = erro);
      return;
    }
    setState(() {
      _enviando = true;
      _erro = null;
    });
    try {
      final fotos = <String, String>{};
      for (var i = 0; i < _fotos.length; i++) {
        final f = _fotos[i];
        fotos['${_ehVideoNome(f.name) ? 'Vídeo' : 'Foto'} ${i + 1} (antes)'] =
            await widget.api.uploadAnexoSolicitacao(Uint8List.fromList(f.bytes!), _nomeSeguro(f.name));
      }
      await widget.api.criarSolicitacao(
        tipo: 'manutencao_predial',
        payload: {
          'Tipo de solicitação': _tipo!,
          'Matrícula': widget.gestor.matricula,
          'Setor': _setorSel!['setor']!,
          'Centro de custo': _centroCustoCtrl.text.trim(),
          'Descrição': _descricaoCtrl.text.trim(),
          ...fotos,
        },
        abertoPorId: widget.gestor.id,
        abertoPorNome: widget.gestor.nome,
        abertoPorPapel: 'gestor',
        setor: _setorSel!['setor'],
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      final txt = '$e'.contains('avaliacao_pendente')
          ? 'Avalie o serviço de Manutenção Predial encerrado antes de abrir outra solicitação.'
          : 'Erro ao enviar: $e';
      setState(() {
        _enviando = false;
        _erro = txt;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SolicitacaoDialogShell(
      titulo: 'Manutenção Predial',
      subtitulo: 'Ar condicionado, prédio, serviço externo ou área comum',
      cor: AppColors.laranja,
      erro: _erro,
      enviando: _enviando,
      onEnviar: _enviar,
      labelBotao: 'Enviar solicitação',
      campos: [
        CartaoSolicitante(
          nome: widget.gestor.nome,
          detalhes: ['Matrícula ${widget.gestor.matricula}', widget.gestor.cargo ?? '', widget.gestor.setor ?? ''],
          cor: AppColors.laranja,
        ),
        const SecaoFormulario(titulo: 'O que você precisa', descricao: 'Escolha o tipo e o setor atendido.'),
        CampoRotulado(
          label: 'Tipo de solicitação',
          obrigatorio: true,
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final t in _tiposManutencaoPredial)
              ChoiceChip(
                label: Text(t, style: GoogleFonts.poppins(fontSize: 12)),
                selected: _tipo == t,
                selectedColor: AppColors.laranja.withOpacity(0.15),
                onSelected: (_) => setState(() => _tipo = t),
              ),
          ]),
        ),
        CampoRotulado(
          label: 'Setor',
          obrigatorio: true,
          child: DropdownButtonFormField<Map<String, String>>(
            value: _setorSel,
            isExpanded: true,
            decoration: decoracaoCampo(hint: 'Selecione o setor'),
            items: [
              for (final s in _setores) DropdownMenuItem(value: s, child: Text(s['setor']!, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => setState(() {
              _setorSel = v;
              _centroCustoCtrl.text = v?['cod'] ?? '';
            }),
          ),
        ),
        CampoRotulado(
          label: 'Centro de custo',
          obrigatorio: true,
          ajuda: 'Vem do setor escolhido, mas você pode alterar.',
          child: TextField(controller: _centroCustoCtrl, decoration: decoracaoCampo(hint: 'Informe o centro de custo')),
        ),
        const SecaoFormulario(titulo: 'Detalhes', descricao: 'Quanto mais claro, mais rápido o atendimento.'),
        CampoRotulado(
          label: 'Descrição',
          obrigatorio: true,
          child: TextField(
            controller: _descricaoCtrl,
            maxLines: 5,
            maxLength: _maxDescricao,
            onChanged: (_) => setState(() {}),
            decoration: decoracaoCampo(hint: 'Descreva a situação / o serviço necessário'),
          ),
        ),
        CampoRotulado(
          label: 'Fotos e vídeos (opcional, até $_maxFotos)',
          ajuda: 'Ajudam a equipe a entender o problema. Ficam nos anexos "Antes". Errou um arquivo? Remova no X.',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            OutlinedButton.icon(
              onPressed: _fotos.length >= _maxFotos ? null : _escolherFotos,
              icon: const Icon(Icons.perm_media_outlined, size: 18),
              label: Text('Adicionar fotos ou vídeos (${_fotos.length}/$_maxFotos)'),
              style: OutlinedButton.styleFrom(
                alignment: Alignment.centerLeft,
                minimumSize: const Size(double.infinity, 44),
                side: const BorderSide(color: _borda),
              ),
            ),
            if (_fotos.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(spacing: 8, runSpacing: 4, children: [
                  for (final f in _fotos)
                    InputChip(
                      avatar: Icon(_ehVideoNome(f.name) ? Icons.videocam_outlined : Icons.image_outlined, size: 16),
                      label: Text(f.name, overflow: TextOverflow.ellipsis),
                      onDeleted: () => setState(() => _fotos.remove(f)),
                    ),
                ]),
              ),
          ]),
        ),
        CheckboxListTile(
          value: _confirmo,
          onChanged: (v) => setState(() => _confirmo = v ?? false),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          dense: true,
          activeColor: AppColors.laranja,
          title: Text('Confirmo que as informações estão corretas',
              style: GoogleFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.dark)),
        ),
      ],
    );
  }
}

// ─── Página do pedido ───────────────────────────────────────────────────────

/// Abre a página do pedido (visão de quem abriu). Completa quando a pessoa volta.
Future<void> abrirManutencaoPredial(BuildContext context, int solicitacaoId) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => ManutencaoPredialScreen(solicitacaoId: solicitacaoId)));

const _passos = ['Solicitado', 'Proposta', 'Aprovado', 'Execução', 'Encerrado', 'Avaliação'];

/// Em qual passo o pedido está (6 = tudo concluído e avaliado; -1 = cancelado).
int passoAtualManutencao(Map<String, dynamic> s) {
  return switch (s['status']) {
    'cancelado' || 'recusado_gestor' => -1,
    'pendente' || 'pendente_gestor' => 0,
    'aprovado' => 2,
    'em_execucao' => 3,
    'concluido' => s['avaliacao_nota'] == null ? 5 : 6,
    _ => 1,
  };
}

class ManutencaoPredialScreen extends StatefulWidget {
  final int solicitacaoId;
  const ManutencaoPredialScreen({super.key, required this.solicitacaoId});

  @override
  State<ManutencaoPredialScreen> createState() => _ManutencaoPredialScreenState();
}

class _ManutencaoPredialScreenState extends State<ManutencaoPredialScreen> {
  final _api = ApiService();
  Map<String, dynamic>? _s;
  List<Map<String, dynamic>> _etapas = [];
  List<Map<String, dynamic>> _propostas = [];
  List<Map<String, dynamic>> _notas = [];
  bool _carregando = true;
  bool _ocupado = false;
  final List<AnexoNotaPendente> _anexosNota = [];
  String? _erroCarga;
  String? _erro;
  int? _escolhida;
  int _nota = 0;
  final _comentarioCtrl = TextEditingController();
  final _notaCtrl = TextEditingController();

  Map<String, dynamic> get _sol => _s!;
  Map<String, dynamic> get _payload => (_sol['payload'] as Map?)?.cast<String, dynamic>() ?? {};

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _comentarioCtrl.dispose();
    _notaCtrl.dispose();
    super.dispose();
  }

  Future<void> _carregar() async {
    try {
      final nova = await _api.buscarSolicitacaoPorId(widget.solicitacaoId);
      final etapas = await _api.listarSolicitacaoEtapasDoTipo('manutencao_predial');
      final propostas = await _api.listarPropostasSolicitacao(widget.solicitacaoId);
      final notas = (await _api.listarNotasSolicitacoes([widget.solicitacaoId]))[widget.solicitacaoId] ?? [];
      if (!mounted) return;
      setState(() {
        _s = nova;
        _etapas = etapas;
        _propostas = propostas;
        _notas = notas;
        _carregando = false;
        _erroCarga = nova == null ? 'Solicitação não encontrada.' : null;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _carregando = false;
          _erroCarga = 'Não foi possível carregar: $e';
        });
      }
    }
  }

  Map<String, dynamic>? _etapa(String chave) => _etapas.where((e) => e['chave'] == chave).firstOrNull;

  String _proximoPasso() {
    final st = _sol['status'] as String? ?? 'pendente';
    final avaliada = _sol['avaliacao_nota'] != null;
    return switch (st) {
      'pendente' || 'em_andamento' => 'O Facilites está analisando o seu pedido e vai enviar uma proposta.',
      'proposta_enviada' => 'Há proposta aguardando a sua resposta. Aceite ou rejeite abaixo.',
      'proposta_recusada' => 'Você recusou as propostas. O Facilites vai enviar outra ou encerrar o chamado.',
      'aprovado' => 'Proposta aprovada. O Facilites vai iniciar o serviço na data combinada.',
      'em_execucao' => 'O serviço está em execução.',
      'concluido' => avaliada ? 'Serviço encerrado. Obrigado pela avaliação!' : 'Serviço encerrado. Avalie o atendimento.',
      'cancelado' => 'Este chamado foi encerrado sem execução.',
      _ => 'Acompanhe o andamento do pedido.',
    };
  }

  Future<void> _executar(Future<void> Function() acao, String msgErro) async {
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      await acao();
      await _carregar();
    } catch (e) {
      _erro = '$msgErro: $e';
    }
    if (mounted) setState(() => _ocupado = false);
  }

  Future<void> _aceitar(Map<String, dynamic> p) async {
    final outraPendente = _propostas.any((x) => x['status'] == 'pendente' && x['id'] != p['id']);
    final interna = p['origem'] == 'interna';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Confirmar a opção escolhida?', style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 16)),
        content: Text(
            'Você escolheu: ${interna ? 'Equipe interna' : 'Terceirizada'}. O Facilites será avisado.'
            '${interna ? '\n\nO prazo passa a ser a data informada pela equipe interna e você não terá atraso até lá.' : ''}'
            '${outraPendente ? '\n\nA outra opção será encerrada.' : ''}',
            style: GoogleFonts.poppins(fontSize: 13)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Voltar')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: _verde, foregroundColor: Colors.white),
            child: const Text('Aceitar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    _escolhida = null;
    await _executar(() => _api.responderPropostaSolicitacao(p['id'] as int, aceita: true), 'Não foi possível responder');
  }

  Future<void> _rejeitar() async {
    final ctrl = TextEditingController();
    final motivo = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Rejeitar as propostas', style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 16)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: 4,
          decoration: decoracaoCampo(hint: 'Diga o motivo, para o Facilites ajustar a proposta'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Voltar')),
          ElevatedButton(
            onPressed: () {
              if (ctrl.text.trim().isNotEmpty) Navigator.pop(ctx, ctrl.text.trim());
            },
            style: ElevatedButton.styleFrom(backgroundColor: _vermelho, foregroundColor: Colors.white),
            child: const Text('Rejeitar'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (motivo == null) return;
    await _executar(() => _api.rejeitarPropostasSolicitacao(widget.solicitacaoId, motivo), 'Não foi possível responder');
  }

  Future<void> _avaliar() async {
    if (_nota == 0) {
      setState(() => _erro = 'Escolha de 1 a 5 estrelas.');
      return;
    }
    final c = _comentarioCtrl.text.trim();
    await _executar(
        () => _api.avaliarSolicitacao(widget.solicitacaoId, nota: _nota, comentario: c.isEmpty ? null : c),
        'Não foi possível enviar a avaliação');
  }

  Future<void> _enviarNota() async {
    final texto = _notaCtrl.text.trim();
    if (texto.isEmpty && _anexosNota.isEmpty) return;
    await _executar(() async {
      final anexos = await enviarAnexosNota(_api, _anexosNota);
      await _api.adicionarNotaSolicitacao(
          solicitacaoId: widget.solicitacaoId, texto: texto, autorNome: _api.colaboradorAtual?.nome, anexos: anexos);
      _notaCtrl.clear();
      _anexosNota.clear();
    }, 'Erro ao enviar');
  }

  // ─── Visual ───────────────────────────────────────────────────────────────

  Widget _cartao({String? titulo, IconData? icone, required Widget child, Color? borda}) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borda ?? _borda, width: borda == null ? 1 : 2),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (titulo != null) ...[
            Row(children: [
              if (icone != null) ...[Icon(icone, size: 18, color: AppColors.laranja), const SizedBox(width: 8)],
              Text(titulo, style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.dark)),
            ]),
            const SizedBox(height: 12),
          ],
          child,
        ]),
      );

  Widget _rotuloValor(String rotulo, String valor) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(rotulo, style: GoogleFonts.poppins(fontSize: 11, color: AppColors.cinzaTexto)),
          SelectableText(valor.isEmpty ? '—' : valor,
              style: GoogleFonts.poppins(fontSize: 13.5, fontWeight: FontWeight.w600, color: AppColors.dark)),
        ]),
      );

  Widget _estrelas(int nota, {ValueChanged<int>? aoEscolher, double tamanho = 30}) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 1; i <= 5; i++)
          InkWell(
            onTap: aoEscolher == null ? null : () => aoEscolher(i),
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: Icon(i <= nota ? Icons.star_rounded : Icons.star_outline_rounded,
                  size: tamanho, color: i <= nota ? _ambar : const Color(0xFFCBD5E1)),
            ),
          ),
      ]);

  Widget _fluxo() {
    final atual = passoAtualManutencao(_sol);
    final cancelado = atual == -1;
    final recusada = _sol['status'] == 'proposta_recusada';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: List.generate(_passos.length * 2 - 1, (k) {
        if (k.isOdd) {
          final feito = !cancelado && atual > k ~/ 2;
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Container(height: 2, color: feito ? AppColors.laranja : _borda),
            ),
          );
        }
        final i = k ~/ 2;
        final feito = !cancelado && atual > i || (cancelado && i == 0);
        final ativo = !cancelado && atual == i;
        final cor = ativo && recusada ? AppColors.erro : AppColors.laranja;
        return SizedBox(
          width: 48,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: feito ? AppColors.laranja : (ativo ? Colors.white : const Color(0xFFF1F5F9)),
                shape: BoxShape.circle,
                border: Border.all(color: feito || ativo ? cor : const Color(0xFFCBD5E1), width: ativo ? 3 : 2),
              ),
              child: feito
                  ? const Icon(Icons.check, color: Colors.white, size: 15)
                  : (ativo && recusada ? Icon(Icons.priority_high_rounded, size: 15, color: cor) : null),
            ),
            const SizedBox(height: 4),
            Text(_passos[i],
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 9.5,
                  fontWeight: ativo ? FontWeight.w700 : FontWeight.w500,
                  color: ativo ? cor : (feito ? AppColors.dark : AppColors.cinzaTexto),
                )),
          ]),
        );
      }),
    );
  }

  Widget _miniatura(Map<String, String> f) {
    final video = _ehVideoNome(f['nome'] ?? '');
    return InkWell(
      onTap: () => launchUrl(Uri.parse(f['url']!), mode: LaunchMode.externalApplication),
      borderRadius: BorderRadius.circular(10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 84,
          height: 84,
          color: const Color(0xFFF1F5F9),
          child: video
              ? const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.play_circle_fill_rounded, size: 34, color: AppColors.laranja),
                  Text('Vídeo', style: TextStyle(fontSize: 10, color: AppColors.cinzaTexto)),
                ])
              : Image.network(
                  f['url']!,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const Icon(Icons.insert_drive_file_outlined, color: AppColors.cinzaTexto),
                ),
        ),
      ),
    );
  }

  Widget _colunaFotos(String titulo, List<Map<String, String>> fotos) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: _borda)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(titulo.toUpperCase(),
              style: GoogleFonts.poppins(
                  fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: AppColors.cinzaTexto)),
          const SizedBox(height: 8),
          if (fotos.isEmpty)
            Text('Nenhum arquivo.', style: GoogleFonts.poppins(fontSize: 12, color: AppColors.cinzaTexto))
          else
            Wrap(spacing: 8, runSpacing: 8, children: [for (final f in fotos) _miniatura(f)]),
        ]),
      );

  List<Map<String, String>> _doBanco(String k) {
    final salvos = (_sol['anexos'] as Map?)?.cast<String, dynamic>() ?? {};
    return [
      for (final a in (salvos[k] as List? ?? const []))
        if (a is Map) {'nome': '${a['nome']}', 'url': '${a['url']}'},
    ];
  }

  Widget _propostaCard(Map<String, dynamic> p) {
    final st = p['status'] as String?;
    final (rotulo, cor) = switch (st) {
      'aceita' => ('Aceita', _verde),
      'rejeitada' => ('Rejeitada', _vermelho),
      'cancelada' => ('Cancelada', AppColors.cinzaTexto),
      _ => ('Aguardando resposta', const Color(0xFFD97706)),
    };
    final pendente = st == 'pendente';
    final origem = p['origem'] as String?;
    final interna = origem == 'interna';
    final corOrigem = interna ? const Color(0xFF0891B2) : const Color(0xFF7C3AED);
    final valor = p['valor'] as num?;
    final dataServico = DateTime.tryParse('${p['data_servico'] ?? ''}');
    final anexos = [
      for (final a in (p['anexos'] as List? ?? const []))
        if (a is Map) {'nome': '${a['nome']}', 'url': '${a['url']}'},
    ];
    final marcada = _escolhida == p['id'];
    final conteudo = Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: marcada ? _verde : (pendente ? cor.withOpacity(0.5) : _borda), width: marcada ? 2 : 1),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(interna ? 'Equipe interna' : '${p['titulo']}',
                style: GoogleFonts.poppins(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppColors.dark)),
          ),
          if (pendente)
            Icon(marcada ? Icons.radio_button_checked : Icons.radio_button_off,
                color: marcada ? _verde : AppColors.cinzaTexto),
        ]),
        const SizedBox(height: 4),
        Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(color: corOrigem.withOpacity(0.12), borderRadius: BorderRadius.circular(8)),
            child: Text(interna ? 'Equipe interna' : 'Terceirizada',
                style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.w700, color: corOrigem)),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(color: cor.withOpacity(0.12), borderRadius: BorderRadius.circular(20)),
            child: Text(rotulo, style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.w700, color: cor)),
          ),
        ]),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
              'Enviada em ${_dataHora(p['criado_em'])}${p['criado_por_nome'] != null ? ' por ${p['criado_por_nome']}' : ''}',
              style: GoogleFonts.poppins(fontSize: 11, color: AppColors.cinzaTexto)),
        ),
        if (valor != null) ...[
          const SizedBox(height: 8),
          Text(_reais(valor), style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.dark)),
        ],
        if (dataServico != null) ...[
          const SizedBox(height: 4),
          Text(interna ? 'Poderá fazer em ${_dia(dataServico.toIso8601String())}' : 'Serviço em ${_dia(dataServico.toIso8601String())}',
              style: GoogleFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.dark)),
        ],
        if ((p['descricao'] ?? '').toString().isNotEmpty) ...[
          const SizedBox(height: 6),
          SelectableText('${p['descricao']}', style: GoogleFonts.poppins(fontSize: 12.5, height: 1.4, color: AppColors.dark)),
        ],
        if (anexos.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 6, children: [
            for (final a in anexos)
              OutlinedButton.icon(
                onPressed: () => launchUrl(Uri.parse(a['url']!), mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.attach_file_rounded, size: 15),
                label: Text(a['nome']!, overflow: TextOverflow.ellipsis, style: GoogleFonts.poppins(fontSize: 12)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.laranja,
                  side: BorderSide(color: AppColors.laranja.withOpacity(0.5)),
                ),
              ),
          ]),
        ],
        if ((p['motivo_resposta'] ?? '').toString().isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: cor.withOpacity(0.07), borderRadius: BorderRadius.circular(8)),
            child: Text('Motivo: ${p['motivo_resposta']}', style: GoogleFonts.poppins(fontSize: 12, color: AppColors.dark)),
          ),
        ],
      ]),
    );
    if (!pendente) return conteudo;
    return InkWell(
      onTap: _ocupado ? null : () => setState(() => _escolhida = p['id'] as int),
      borderRadius: BorderRadius.circular(12),
      child: conteudo,
    );
  }

  Widget _propostas_() {
    if (_propostas.isEmpty) return const SizedBox.shrink();
    final pend = _propostas.where((p) => p['status'] == 'pendente').toList();
    final sel = pend.where((p) => p['id'] == _escolhida).firstOrNull ?? (pend.length == 1 ? pend.first : null);
    return _cartao(
      titulo: 'Propostas',
      icone: Icons.request_quote_outlined,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (pend.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
                pend.length > 1
                    ? 'Escolha uma opção: contratar a terceirizada ou esperar a equipe interna. Esperar a equipe interna não conta como atraso do chamado.'
                    : 'Escolha a opção abaixo para aceitar, ou rejeite informando o motivo.',
                style: GoogleFonts.poppins(fontSize: 12, height: 1.4, color: AppColors.cinzaTexto)),
          ),
        for (final p in _propostas) _propostaCard(p),
        if (pend.isNotEmpty) ...[
          ElevatedButton.icon(
            onPressed: _ocupado || sel == null ? null : () => _aceitar(sel),
            icon: const Icon(Icons.check_rounded, size: 18),
            label: Text('Aceitar opção escolhida', style: GoogleFonts.poppins(fontWeight: FontWeight.w700)),
            style: ElevatedButton.styleFrom(
                backgroundColor: _verde, foregroundColor: Colors.white, minimumSize: const Size(double.infinity, 46)),
          ),
          const SizedBox(height: 8),
          ElevatedButton.icon(
            onPressed: _ocupado ? null : _rejeitar,
            icon: const Icon(Icons.close_rounded, size: 18),
            label: Text('Rejeitar', style: GoogleFonts.poppins(fontWeight: FontWeight.w700)),
            style: ElevatedButton.styleFrom(
                backgroundColor: _vermelho, foregroundColor: Colors.white, minimumSize: const Size(double.infinity, 46)),
          ),
        ],
      ]),
    );
  }

  Widget _avaliacaoPendente() => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFBEB),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _ambar, width: 2),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.star_rounded, color: _ambar, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Text('Avalie o serviço para finalizar',
                  style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.dark)),
            ),
          ]),
          const SizedBox(height: 4),
          Text('O serviço foi encerrado. Sem a sua avaliação não é possível abrir uma nova Manutenção Predial.',
              style: GoogleFonts.poppins(fontSize: 12, color: AppColors.cinzaTexto)),
          const SizedBox(height: 10),
          _estrelas(_nota, aoEscolher: (n) => setState(() => _nota = n), tamanho: 38),
          const SizedBox(height: 8),
          TextField(controller: _comentarioCtrl, minLines: 2, maxLines: 5, decoration: decoracaoCampo(hint: 'Comentário (opcional)')),
          const SizedBox(height: 8),
          ElevatedButton(
            onPressed: _ocupado ? null : _avaliar,
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.laranja, foregroundColor: Colors.white, minimumSize: const Size(double.infinity, 46)),
            child: const Text('Enviar avaliação'),
          ),
        ]),
      );

  Widget _avaliacaoFeita() {
    final nota = (_sol['avaliacao_nota'] as num?)?.toInt() ?? 0;
    final comentario = (_sol['avaliacao_comentario'] ?? '').toString();
    return _cartao(
      titulo: 'Avaliação do serviço',
      icone: Icons.star_rounded,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          _estrelas(nota, tamanho: 26),
          const SizedBox(width: 8),
          Text('$nota de 5', style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.dark)),
        ]),
        if (comentario.isNotEmpty) ...[
          const SizedBox(height: 6),
          SelectableText(comentario, style: GoogleFonts.poppins(fontSize: 13, height: 1.4, color: AppColors.dark)),
        ],
      ]),
    );
  }

  Widget _anotacoes() {
    final solicitante = (_sol['aberto_por_nome'] ?? '').toString().trim().toLowerCase();
    return _cartao(
      titulo: 'Anotações e respostas',
      icone: Icons.chat_bubble_outline_rounded,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (_notas.isEmpty)
          Text('Nenhuma anotação ainda. Escreva abaixo para registrar o contexto ou responder.',
              style: GoogleFonts.poppins(fontSize: 12, color: AppColors.cinzaTexto))
        else
          for (final n in _notas)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: (n['autor_nome'] ?? '').toString().trim().toLowerCase() == solicitante
                    ? const Color(0xFFFFF7ED)
                    : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _borda),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${n['autor_nome'] ?? 'Sem nome'} · ${_dataHora(n['criado_em'])}',
                    style: GoogleFonts.poppins(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.dark)),
                const SizedBox(height: 4),
                if ('${n['texto']}' != '(anexo)')
                  SelectableText('${n['texto']}', style: GoogleFonts.poppins(fontSize: 13, height: 1.4, color: AppColors.dark)),
                AnexosDaNotaView(nota: n),
              ]),
            ),
        const SizedBox(height: 4),
        TextField(controller: _notaCtrl, minLines: 2, maxLines: 6, decoration: decoracaoCampo(hint: 'Escreva uma anotação ou resposta...')),
        const SizedBox(height: 8),
        AnexosNotaPendentesView(anexos: _anexosNota, aoRemover: (a) => setState(() => _anexosNota.remove(a))),
        Row(children: [
          TextButton.icon(
            onPressed: _ocupado
                ? null
                : () async {
                    final a = await escolherAnexoNota(context);
                    if (a != null && mounted) setState(() => _anexosNota.add(a));
                  },
            icon: const Icon(Icons.attach_file_rounded, size: 18),
            label: const Text('Anexar'),
          ),
          const Spacer(),
          ElevatedButton.icon(
            onPressed: _ocupado ? null : _enviarNota,
            icon: const Icon(Icons.send_rounded, size: 16),
            label: const Text('Enviar'),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.laranja, foregroundColor: Colors.white),
          ),
        ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBarGradiente(
          titulo: _s == null ? 'Manutenção Predial' : 'Manutenção Predial ${codigoSolicitacao(_s!)}'.trim()),
      body: SafeArea(
        top: false,
        child: _carregando
            ? const Center(child: CircularProgressIndicator(color: AppColors.laranja))
            : _erroCarga != null
                ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_erroCarga!)))
                : RefreshIndicator(onRefresh: _carregar, child: _corpo()),
      ),
    );
  }

  Widget _corpo() {
    final s = _sol;
    final etapa = _etapa(s['status'] as String? ?? 'pendente');
    final cor = _corHex(etapa?['cor'] as String?);
    final rotuloStatus = etapa?['rotulo'] as String? ?? '${s['status']}';
    final fotosDoGestor = [
      for (final e in _payload.entries)
        if (e.key.toLowerCase().contains('(antes)') && '${e.value}'.startsWith('http'))
          {'nome': e.key, 'url': '${e.value}'},
    ];
    final antes = [...fotosDoGestor, ..._doBanco('antes')];
    final depois = _doBanco('depois');
    final documentos = _doBanco('documentos');
    final pendenteAvaliar = s['status'] == 'concluido' && s['avaliacao_nota'] == null;
    final recusada = s['status'] == 'proposta_recusada';

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        if (pendenteAvaliar) _avaliacaoPendente(),
        _cartao(
          titulo: 'Andamento',
          icone: Icons.timeline_rounded,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(color: cor.withOpacity(0.12), borderRadius: BorderRadius.circular(20)),
              child: Text(rotuloStatus, style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w700, color: cor)),
            ),
            const SizedBox(height: 14),
            _fluxo(),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: (recusada ? AppColors.erro : AppColors.laranja).withOpacity(0.07),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(_proximoPasso(), style: GoogleFonts.poppins(fontSize: 12.5, height: 1.4, color: AppColors.dark)),
            ),
            if (situacaoPrazoManutencao(s) != null) ...[
              const SizedBox(height: 10),
              chipPrazoManutencao(s),
            ],
          ]),
        ),
        _propostas_(),
        _cartao(
          titulo: 'Solicitação',
          icone: Icons.assignment_outlined,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _rotuloValor('Tipo', '${_payload['Tipo de solicitação'] ?? ''}'),
            _rotuloValor('Setor', '${s['setor'] ?? _payload['Setor'] ?? ''}'),
            _rotuloValor('Centro de custo', '${_payload['Centro de custo'] ?? ''}'),
            _rotuloValor('Aberta em', _dia(s['criado_em'])),
            _rotuloValor('Prazo de conclusão', _dia(s['prazo_conclusao'])),
            _rotuloValor(
                'Quem executa',
                s['execucao_origem'] == null ? '' : (s['execucao_origem'] == 'interna' ? 'Equipe interna' : 'Terceirizada')),
            _rotuloValor('Concluída em', _dia(s['data_conclusao'])),
            _rotuloValor('Descrição', '${_payload['Descrição'] ?? ''}'.trim()),
            if (documentos.isNotEmpty)
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final d in documentos)
                  OutlinedButton.icon(
                    onPressed: () => launchUrl(Uri.parse(d['url']!), mode: LaunchMode.externalApplication),
                    icon: const Icon(Icons.attach_file_rounded, size: 15),
                    label: Text('Documento · ${d['nome']}', overflow: TextOverflow.ellipsis, style: GoogleFonts.poppins(fontSize: 12)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.laranja,
                      side: BorderSide(color: AppColors.laranja.withOpacity(0.5)),
                    ),
                  ),
              ]),
          ]),
        ),
        if (antes.isNotEmpty || depois.isNotEmpty)
          _cartao(
            titulo: 'Antes e depois',
            icone: Icons.photo_library_outlined,
            child: Column(children: [_colunaFotos('Antes', antes), _colunaFotos('Depois', depois)]),
          ),
        if (s['avaliacao_nota'] != null) _avaliacaoFeita(),
        _anotacoes(),
        if (_erro != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(_erro!, style: GoogleFonts.poppins(fontSize: 12, color: AppColors.erro)),
          ),
        if (_ocupado) const LinearProgressIndicator(color: AppColors.laranja),
      ],
    );
  }
}
