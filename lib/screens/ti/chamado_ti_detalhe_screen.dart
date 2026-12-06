import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/app_theme.dart';
import '../../services/api_service.dart';
import '../../widgets/texto_recolhivel.dart';

const _corTi = Color(0xFFE64A19);

String tiNormEstado(String? s) => (s ?? '')
    .toLowerCase()
    .replaceAll(RegExp(r'^\d+\s*-\s*'), '')
    .replaceAll(RegExp(r'[áàâã]'), 'a')
    .replaceAll(RegExp(r'[éê]'), 'e')
    .replaceAll('í', 'i')
    .replaceAll(RegExp(r'[óôõ]'), 'o')
    .replaceAll(RegExp(r'[úü]'), 'u')
    .replaceAll('ç', 'c')
    .trim();

bool tiSemRetorno(Map<String, dynamic>? info) =>
    tiNormEstado(info?['state'] as String?).contains('sem retorno') ||
    tiNormEstado(info?['boardColumn'] as String?).contains('sem retorno');

bool tiTemTagReaberto(Map<String, dynamic>? info) =>
    ((info?['tags'] as String?) ?? '').split(';').any((t) => tiNormEstado(t) == 'reaberto');

/// Cor própria de algumas etapas: Em Andamento verde, Em Correção amarelo.
Color? tiCorPorNomeEtapa(String etapa) {
  final n = tiNormEstado(etapa);
  if (n.contains('andamento')) return const Color(0xFF16A34A);
  if (n.contains('correcao')) return const Color(0xFFD4A017);
  return null;
}

/// Etapa em que o chamado depende do solicitante → tipo da pendência
/// ('def_usuario' | 'validacao'); null nas demais.
String? tiTipoPendenciaDaEtapa(String? coluna) {
  final n = tiNormEstado(coluna);
  if (n.contains('aguard') && n.contains('def')) return 'def_usuario';
  if (n.contains('validacao') && n.contains('usuario')) return 'validacao';
  return null;
}

String tiDataBr(String? iso) {
  final d = DateTime.tryParse(iso ?? '');
  if (d == null) return '';
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}

const _etapasBoard = [
  'Triagem',
  'Backlog',
  'Em Andamento',
  'Liberado para Desenvolvimento',
  'Desenvolvimento',
  'Aguard. Def. Usuário',
  'Aguardando Fornecedor',
  'Validação Funcional',
  'Validação de Usuário',
  'Em Correção',
  'Concluído',
];

class ChamadoTiDetalheScreen extends StatefulWidget {
  final Map<String, dynamic> chamado;
  final String solicitanteNome;
  /// Avisa a lista que algo mudou (comentário enviado, card reaberto) para ela
  /// recarregar ao voltar; sem mudança, a lista não recarrega.
  final VoidCallback? onMudou;
  const ChamadoTiDetalheScreen(
      {super.key, required this.chamado, required this.solicitanteNome, this.onMudou});

  @override
  State<ChamadoTiDetalheScreen> createState() => _ChamadoTiDetalheScreenState();
}

class _ChamadoTiDetalheScreenState extends State<ChamadoTiDetalheScreen> {
  final _api = ApiService();
  final _comentarioCtrl = TextEditingController();
  Map<String, dynamic>? _info;
  List<Map<String, dynamic>> _comentariosExtra = [];
  final List<PlatformFile> _anexos = [];
  bool _loading = true;
  bool _enviando = false;
  // Anexos da resposta à definição da TI (painel de pendência).
  List<PlatformFile> _anexosResposta = [];
  bool _reabrindo = false;
  // Pendência do solicitante (definição da TI / validação) e o que ele digitou.
  Map<String, dynamic>? _pendencia;
  final _respostaCtrl = TextEditingController();
  bool _agindo = false;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _comentarioCtrl.dispose();
    _respostaCtrl.dispose();
    super.dispose();
  }

  Future<void> _carregar() async {
    setState(() => _loading = true);
    final workItemId = widget.chamado['azure_work_item_id'] as int;
    final r = await Future.wait<Object?>([
      _api.buscarStatusChamadosAzure([workItemId]),
      _api
          .listarPendenciasChamadoTI()
          .catchError((_) => <Map<String, dynamic>>[]),
    ]);
    final status = r[0] as Map<String, dynamic>;
    Map<String, dynamic>? pend;
    for (final p in r[1] as List<Map<String, dynamic>>) {
      if (p['azure_work_item_id'] == workItemId) pend = p;
    }
    if (!mounted) return;
    setState(() {
      _pendencia = pend;
      _info = status[workItemId.toString()] as Map<String, dynamic>?;
      // Os comentários "extra" (otimistas, adicionados na hora do envio)
      // já vêm de volta dentro de `_info.comentarios` assim que recarrega
      // do Azure — mantê-los aqui duplicaria a mensagem na tela.
      _comentariosExtra = [];
      _loading = false;
    });
  }

  String _etapaLimpa(String coluna) => coluna.replaceFirst(RegExp(r'^\d+-\s*'), '').trim();

  int _indiceEtapa(String? coluna, String? estado) {
    if (coluna != null) {
      final limpa = _etapaLimpa(coluna);
      final i = _etapasBoard.indexWhere((e) => e.toLowerCase() == limpa.toLowerCase());
      if (i != -1) return i;
    }
    if (estado == 'Closed') return _etapasBoard.length - 1;
    return 0;
  }

  Color _corEtapa(int indice, bool concluido) {
    if (concluido) return AppColors.sucesso;
    if (indice == 0) return AppColors.cinzaTexto;
    return _corTi;
  }

  Color _corUrgencia(String? nivel) {
    if (nivel == null) return AppColors.cinzaTexto;
    if (nivel.startsWith('1')) return AppColors.erro;
    if (nivel.startsWith('2')) return const Color(0xFFF97316);
    if (nivel.startsWith('3')) return const Color(0xFFEAB308);
    return AppColors.sucesso;
  }

  String _semHtml(String html) => html.replaceAll(RegExp(r'<[^>]*>'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

  String _formatarData(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    final data = DateTime.tryParse(iso);
    if (data == null) return '';
    final local = data.toLocal();
    return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')} às '
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _escolherAnexo() async {
    final resultado =
        await FilePicker.platform.pickFiles(withData: true, allowMultiple: true);
    if (!mounted) return;
    if (resultado != null && resultado.files.isNotEmpty) {
      setState(() => _anexos.addAll(resultado.files));
    }
  }

  Future<void> _enviarComentario() async {
    final texto = _comentarioCtrl.text.trim();
    final anexos = List<PlatformFile>.of(_anexos);
    if (texto.isEmpty && anexos.isEmpty) return;
    setState(() => _enviando = true);
    try {
      final workItemId = widget.chamado['azure_work_item_id'] as int;
      final enviados = await _api.comentarChamadoAzureTI(
        workItemId: workItemId,
        texto: texto,
        anexos: [
          for (final a in anexos)
            if (a.bytes != null) (bytes: Uint8List.fromList(a.bytes!), nome: a.name),
        ],
      );
      if (!mounted) return;
      setState(() {
        _comentariosExtra = [
          ..._comentariosExtra,
          {
            'texto': texto,
            'autor': widget.solicitanteNome,
            'data': DateTime.now().toIso8601String(),
            'viaApp': true,
            'anexos': enviados,
          },
        ];
        _comentarioCtrl.clear();
        _anexos.clear();
        _enviando = false;
      });
      widget.onMudou?.call();
    } catch (e) {
      if (!mounted) return;
      setState(() => _enviando = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Não foi possível enviar: $e', style: AppTextStyles.corpoBranco),
        backgroundColor: AppColors.erro,
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  Future<void> _reabrir() async {
    setState(() => _reabrindo = true);
    try {
      final workItemId = widget.chamado['azure_work_item_id'] as int;
      final r = await _api.reabrirChamadoAzureTI(workItemId: workItemId);
      if (!mounted) return;
      setState(() {
        _info = {...?_info, 'state': r.estado, 'boardColumn': r.estado, 'tags': r.tags};
        _reabrindo = false;
      });
      widget.onMudou?.call();
    } catch (e) {
      if (!mounted) return;
      setState(() => _reabrindo = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Não foi possível reabrir: $e', style: AppTextStyles.corpoBranco),
        backgroundColor: AppColors.erro,
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  void _aviso(String msg, {bool erro = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: AppTextStyles.corpoBranco),
      backgroundColor: erro ? AppColors.erro : AppColors.sucesso,
      behavior: SnackBarBehavior.floating,
    ));
  }

  /// Executa a ação no servidor e reflete na tela: o card muda de etapa (cor
  /// nova), a pendência some e o que foi dito entra na conversa.
  Future<void> _executarAcao(
    String acao, {
    String? texto,
    DateTime? data,
    required String comentarioLocal,
    required String msgOk,
    List<PlatformFile> anexos = const [],
  }) async {
    setState(() => _agindo = true);
    try {
      final r = await _api.acaoChamadoTI(
        workItemId: widget.chamado['azure_work_item_id'] as int,
        acao: acao,
        texto: texto,
        data: data,
        anexos: _paraUpload(anexos),
      );
      final novoEstado = r.estado;
      if (!mounted) return;
      setState(() {
        _agindo = false;
        _comentariosExtra = [
          ..._comentariosExtra,
          {
            'texto': comentarioLocal,
            'autor': widget.solicitanteNome,
            'data': DateTime.now().toIso8601String(),
            'viaApp': true,
            'anexos': r.anexos,
          },
        ];
        if (novoEstado != null) {
          _info = {...?_info, 'state': novoEstado, 'boardColumn': novoEstado};
          _pendencia = null;
          _respostaCtrl.clear();
          _anexosResposta = [];
        } else if (data != null) {
          _pendencia = {
            ...?_pendencia,
            'validar_ate':
                '${data.year.toString().padLeft(4, '0')}-${data.month.toString().padLeft(2, '0')}-${data.day.toString().padLeft(2, '0')}',
          };
        }
      });
      widget.onMudou?.call();
      _aviso(msgOk);
    } catch (e) {
      if (!mounted) return;
      setState(() => _agindo = false);
      _aviso(e.toString().replaceFirst('Exception: ', ''), erro: true);
    }
  }

  List<({Uint8List bytes, String nome})> _paraUpload(List<PlatformFile> arquivos) => [
        for (final a in arquivos)
          if (a.bytes != null) (bytes: Uint8List.fromList(a.bytes!), nome: a.name),
      ];

  Future<List<PlatformFile>> _escolherArquivos() async {
    final r = await FilePicker.platform.pickFiles(withData: true, allowMultiple: true);
    return r?.files ?? const [];
  }

  /// Chips dos arquivos escolhidos, cada um com X para remover.
  Widget _chipsAnexos(List<PlatformFile> arquivos, void Function(int) remover) {
    if (arquivos.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Wrap(spacing: 6, runSpacing: 6, children: [
        for (var i = 0; i < arquivos.length; i++)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: AppColors.cinzaClaro, borderRadius: BorderRadius.circular(20)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.attach_file_rounded, size: 14, color: _corTi),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 180),
                child: Text(arquivos[i].name, overflow: TextOverflow.ellipsis, style: AppTextStyles.corpoMinimo),
              ),
              const SizedBox(width: 6),
              InkWell(
                onTap: () => remover(i),
                child: const Icon(Icons.close_rounded, size: 14, color: AppColors.cinzaTexto),
              ),
            ]),
          ),
      ]),
    );
  }

  Future<({String texto, List<PlatformFile> anexos})?> _pedirTexto(String titulo, String dica) async {
    final ctrl = TextEditingController();
    var arquivos = <PlatformFile>[];
    final r = await showDialog<({String texto, List<PlatformFile> anexos})>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(titulo, style: AppTextStyles.tituloPequeno),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextField(
                controller: ctrl,
                autofocus: true,
                minLines: 3,
                maxLines: 5,
                decoration: InputDecoration(hintText: dica),
              ),
              const SizedBox(height: 8),
              _chipsAnexos(arquivos, (i) => setD(() => arquivos.removeAt(i))),
              TextButton.icon(
                onPressed: () async {
                  final novos = await _escolherArquivos();
                  if (novos.isNotEmpty) setD(() => arquivos = [...arquivos, ...novos]);
                },
                icon: const Icon(Icons.attach_file_rounded, size: 18, color: _corTi),
                label: Text(arquivos.isEmpty ? 'Anexar prints ou fotos' : 'Adicionar mais anexos',
                    style: const TextStyle(color: _corTi)),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancelar')),
            ElevatedButton(
              onPressed: () {
                if (ctrl.text.trim().isEmpty) return;
                Navigator.of(ctx).pop((texto: ctrl.text.trim(), anexos: arquivos));
              },
              style: ElevatedButton.styleFrom(backgroundColor: _corTi),
              child: const Text('Enviar', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
    // Não dar dispose aqui: o TextField ainda está na animação de saída do diálogo (assert _dependents.isEmpty).
    // O controller sem listeners é coletado pelo GC.
    return r;
  }

  Future<void> _naoValidar() async {
    final r = await _pedirTexto('Por que não validou?', 'Conte o que não funcionou ou o que faltou...');
    if (r == null) return;
    final motivo = r.texto;
    await _executarAcao('reprovar',
        texto: motivo,
        anexos: r.anexos,
        comentarioLocal: 'Chamado NÃO validado. Motivo: $motivo',
        msgOk: 'Registrado. O chamado voltou para Em Correção.');
  }

  Future<void> _agendarValidacao() async {
    final hoje = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: hoje.add(const Duration(days: 2)),
      firstDate: DateTime(hoje.year, hoje.month, hoje.day),
      lastDate: hoje.add(const Duration(days: 90)),
      helpText: 'Até que dia você valida?',
    );
    if (d == null) return;
    final dd = '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
    await _executarAcao('agendar',
        data: d,
        comentarioLocal: 'Validação agendada: o solicitante informou que vai validar até $dd.',
        msgOk: 'Validação agendada até $dd. Vamos te lembrar todo dia até lá.');
  }

  /// Painel de ação quando o card depende do solicitante.
  Widget _painelPendencia(Map<String, dynamic> pend) {
    final definicao = pend['tipo'] == 'def_usuario';
    final cor = definicao ? const Color(0xFFD97706) : const Color(0xFF16A34A);
    final prazo = tiDataBr(pend['validar_ate'] as String?);
    final pergunta = (pend['pergunta'] as String?)?.trim() ?? '';

    final Widget corpo;
    if (definicao) {
      corpo = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (pergunta.isNotEmpty) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
            child: Text(pergunta, style: AppTextStyles.corpoNormal.copyWith(height: 1.4)),
          ),
          const SizedBox(height: 10),
        ],
        TextField(
          controller: _respostaCtrl,
          minLines: 2,
          maxLines: 5,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(hintText: 'Escreva a sua definição...', filled: true, fillColor: Colors.white),
        ),
        const SizedBox(height: 6),
        _chipsAnexos(_anexosResposta, (i) => setState(() => _anexosResposta.removeAt(i))),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _agindo
                ? null
                : () async {
                    final novos = await _escolherArquivos();
                    if (!mounted || novos.isEmpty) return;
                    setState(() => _anexosResposta = [..._anexosResposta, ...novos]);
                  },
            icon: const Icon(Icons.attach_file_rounded, size: 18, color: _corTi),
            label: Text(_anexosResposta.isEmpty ? 'Anexar prints ou fotos' : 'Adicionar mais anexos',
                style: const TextStyle(color: _corTi)),
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: (_agindo || _respostaCtrl.text.trim().isEmpty)
                ? null
                : () => _executarAcao('responder',
                    anexos: List<PlatformFile>.from(_anexosResposta),
                    texto: _respostaCtrl.text.trim(),
                    comentarioLocal: _respostaCtrl.text.trim(),
                    msgOk: 'Resposta enviada. O chamado voltou para Em Andamento.'),
            style: ElevatedButton.styleFrom(backgroundColor: cor, padding: const EdgeInsets.symmetric(vertical: 13)),
            icon: _agindo
                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.send_rounded, size: 16, color: Colors.white),
            label: const Text('Enviar resposta', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
          ),
        ),
      ]);
    } else {
      corpo = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (prazo.isNotEmpty) ...[
          Text('Você agendou a validação até $prazo.',
              style: AppTextStyles.corpoMenor.copyWith(fontWeight: FontWeight.w600, color: AppColors.dark)),
          const SizedBox(height: 10),
        ],
        Wrap(spacing: 8, runSpacing: 8, children: [
          ElevatedButton.icon(
            onPressed: _agindo
                ? null
                : () => _executarAcao('validar',
                    comentarioLocal: 'Chamado validado pelo solicitante.',
                    msgOk: 'Chamado validado. Ele voltou para Em Andamento.'),
            style: ElevatedButton.styleFrom(backgroundColor: cor),
            icon: const Icon(Icons.check_circle_outline_rounded, size: 17, color: Colors.white),
            label: const Text('Validar', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
          ),
          OutlinedButton.icon(
            onPressed: _agindo ? null : _naoValidar,
            style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.erro, side: const BorderSide(color: AppColors.erro)),
            icon: const Icon(Icons.highlight_off_rounded, size: 17),
            label: const Text('Não validar', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
          OutlinedButton.icon(
            onPressed: _agindo ? null : _agendarValidacao,
            style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.dark, side: const BorderSide(color: AppColors.cinzaTexto)),
            icon: const Icon(Icons.event_rounded, size: 17),
            label: Text(prazo.isEmpty ? 'Agendar validação' : 'Mudar a data',
                style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ]),
      ]);
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cor.withOpacity(.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cor.withOpacity(.4)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(definicao ? Icons.help_outline_rounded : Icons.fact_check_outlined, size: 18, color: cor),
          const SizedBox(width: 8),
          Expanded(
            child: Text(definicao ? 'A TI precisa de uma definição sua' : 'Seu chamado está pronto para validar',
                style: AppTextStyles.corpoMedio.copyWith(fontWeight: FontWeight.w700, color: AppColors.dark)),
          ),
        ]),
        const SizedBox(height: 10),
        corpo,
      ]),
    );
  }

  Widget _blocoSemRetorno() {
    const ambar = Color(0xFFD97706);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7ED),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ambar.withOpacity(.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.notification_important_rounded, size: 20, color: ambar),
            const SizedBox(width: 8),
            Expanded(
              child: Text('Este chamado está sem retorno do usuário',
                  style: AppTextStyles.corpoMedio.copyWith(fontWeight: FontWeight.w700, color: AppColors.dark)),
            ),
          ]),
          const SizedBox(height: 6),
          Text('Veja as anotações acima e clique em "Reabrir card" para continuar o atendimento.',
              style: AppTextStyles.corpoCinza.copyWith(height: 1.35)),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _reabrindo ? null : _reabrir,
              style: ElevatedButton.styleFrom(backgroundColor: ambar, foregroundColor: Colors.white),
              icon: _reabrindo
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.replay_rounded, size: 18, color: Colors.white),
              label: const Text('Reabrir card', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _linha(String rotulo, String? valor, {IconData? icone}) {
    if (valor == null || valor.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icone ?? Icons.circle, size: 14, color: AppColors.cinzaTexto),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(rotulo, style: AppTextStyles.corpoMinimo.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(valor, style: AppTextStyles.corpoNormal),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chamado = widget.chamado;
    final info = _info;
    final workItemId = chamado['azure_work_item_id'] as int;
    final estado = info?['state'] as String?;
    final coluna = info?['boardColumn'] as String?;
    final comentarios = [
      ...(info?['comentarios'] as List?)?.cast<Map<String, dynamic>>() ?? [],
      ..._comentariosExtra,
    ];
    final descricao = info != null ? _semHtml((info['descricao'] as String?) ?? '') : (chamado['descricao'] as String? ?? '');
    final tipoSolicitacao = (info?['tipoSolicitacao'] as String?) ?? (chamado['tipo_solicitacao'] as String?);
    final departamento = (info?['departamento'] as String?) ?? (chamado['departamento'] as String?);
    final nivelUrgencia = (info?['nivelUrgencia'] as String?) ?? (chamado['nivel_urgencia'] as String?);
    // Card removido do board: vermelho, sem andamento nem avaliação.
    final removido = (estado ?? '').toLowerCase() == 'removed';
    final concluido = !removido && (estado == 'Closed' || _etapaLimpa(coluna ?? '') == 'Concluído');
    final etapaAtual = removido
        ? 'Removido'
        : (coluna != null ? _etapaLimpa(coluna) : (estado ?? 'Carregando...'));
    final indice = _indiceEtapa(coluna, estado);
    final progresso = removido ? 1.0 : (indice + 1) / _etapasBoard.length;
    final semRetorno = !removido && tiSemRetorno(info);
    final cor = removido
        ? AppColors.erro
        : (semRetorno
            ? const Color(0xFFD97706)
            : (tiCorPorNomeEtapa(etapaAtual) ?? _corEtapa(indice, concluido)));
    // Pendência só vale se o card ainda está naquela etapa.
    final pendAtiva = (!removido &&
            !concluido &&
            _pendencia != null &&
            tiTipoPendenciaDaEtapa(coluna) == _pendencia!['tipo'])
        ? _pendencia
        : null;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: _corTi,
        title: Text(chamado['titulo'] as String? ?? 'Chamado #$workItemId', overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(onPressed: _carregar, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _corTi))
          : SafeArea(
              child: Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.all(20),
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text('#$workItemId', style: AppTextStyles.corpoMinimo),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            if (tipoSolicitacao?.isNotEmpty == true) _Tag(texto: tipoSolicitacao!),
                            if (departamento?.isNotEmpty == true) _Tag(texto: departamento!),
                            if (nivelUrgencia != null) _Tag(texto: nivelUrgencia, cor: _corUrgencia(nivelUrgencia)),
                            if (tiTemTagReaberto(info)) const _Tag(texto: 'Reaberto', cor: Color(0xFF7C3AED)),
                          ],
                        ),
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            Icon(
                                removido
                                    ? Icons.cancel_rounded
                                    : (concluido ? Icons.check_circle_rounded : Icons.autorenew_rounded),
                                size: 16,
                                color: cor),
                            const SizedBox(width: 6),
                            Text(etapaAtual, style: AppTextStyles.corpoMedio.copyWith(color: cor, fontWeight: FontWeight.w700)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: LinearProgressIndicator(
                            value: progresso,
                            minHeight: 6,
                            backgroundColor: const Color(0xFFE5E7EB),
                            valueColor: AlwaysStoppedAnimation(cor),
                          ),
                        ),
                        const SizedBox(height: 20),
                        if (pendAtiva != null) ...[
                          _painelPendencia(pendAtiva),
                          const SizedBox(height: 20),
                        ],
                        if (descricao.isNotEmpty) ...[
                          Text('Descrição', style: AppTextStyles.corpoMenor.copyWith(fontWeight: FontWeight.w700, color: AppColors.dark)),
                          const SizedBox(height: 6),
                          // Só o começo; "Ver mais..." abre o texto inteiro.
                          TextoRecolhivel(
                            texto: descricao,
                            corLink: _corTi,
                            child: Text(descricao, style: AppTextStyles.corpoCinza.copyWith(height: 1.4)),
                          ),
                          const SizedBox(height: 20),
                        ],
                        if (info != null) ...[
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(color: AppColors.cinzaClaro, borderRadius: BorderRadius.circular(12)),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Preenchido pela TI',
                                    style: AppTextStyles.corpoMenor.copyWith(fontWeight: FontWeight.w700, color: AppColors.dark)),
                                const SizedBox(height: 12),
                                _linha('Responsável', info['responsavelAtribuido'] as String?, icone: Icons.person_outline_rounded),
                                _linha('Complexidade', info['complexidade'] as String?, icone: Icons.speed_outlined),
                                _linha('Desenvolvedor', info['desenvolvedor'] as String?, icone: Icons.code_rounded),
                                _linha('Objetivo', info['objetivo'] as String?, icone: Icons.flag_outlined),
                                _linha('Contato', info['contato'] as String?, icone: Icons.phone_outlined),
                                _linha('Satisfação do cliente', info['satisfacaoCliente'] as String?,
                                    icone: Icons.sentiment_satisfied_outlined),
                                _linha(
                                    'Prazo',
                                    _formatarData(info['prazo'] as String?).isEmpty ? null : _formatarData(info['prazo'] as String?),
                                    icone: Icons.event_outlined),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),
                        ],
                        Text('Conversa (${comentarios.length})',
                            style: AppTextStyles.corpoMenor.copyWith(fontWeight: FontWeight.w700, color: AppColors.dark)),
                        const SizedBox(height: 8),
                        if (comentarios.isEmpty)
                          Text('Ainda sem comentários.', style: AppTextStyles.corpoCinza)
                        else
                          ...comentarios.map((com) {
                            final autor = com['autor'] as String? ?? 'TI';
                            final mine = com['viaApp'] == true;
                            // Lista `anexos` (vários) com fallback para o formato
                            // antigo (anexoUrl/anexoNome).
                            final anexosCom = <({String url, String nome})>[];
                            final listaAnexos = com['anexos'];
                            if (listaAnexos is List) {
                              for (final a in listaAnexos) {
                                if (a is Map && a['url'] != null) {
                                  anexosCom.add((
                                    url: a['url'].toString(),
                                    nome: (a['nome'] ?? 'Anexo').toString(),
                                  ));
                                }
                              }
                            }
                            if (anexosCom.isEmpty && com['anexoUrl'] != null) {
                              anexosCom.add((
                                url: com['anexoUrl'].toString(),
                                nome: (com['anexoNome'] ?? 'Anexo').toString(),
                              ));
                            }
                            final textoLimpo = com['texto'] is String ? _semHtml(com['texto'] as String) : '';
                            return _CardComentario(
                              mine: mine,
                              autor: autor,
                              texto: textoLimpo,
                              hora: _formatarData(com['data'] as String?),
                              anexos: anexosCom,
                              imagens: [
                                for (final i in (com['imagens'] as List? ?? const []))
                                  if (i is String) i
                              ],
                            );
                          }),
                      ],
                    ),
                  ),
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                      child: (concluido || removido)
                          ? Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                  color: AppColors.cinzaClaro,
                                  borderRadius: BorderRadius.circular(12)),
                              child: Row(children: [
                                const Icon(Icons.lock_outline_rounded,
                                    size: 18, color: AppColors.cinzaTexto),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                      removido
                                          ? 'Este chamado foi removido. Não é possível comentar.'
                                          : 'Este chamado foi concluído. Não é possível comentar. Se precisar, abra um novo chamado.',
                                      style: AppTextStyles.corpoCinza),
                                ),
                              ]),
                            )
                          : semRetorno
                          ? _blocoSemRetorno()
                          : Column(
                        children: [
                          if (_anexos.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    for (final a in _anexos)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                        decoration: BoxDecoration(color: AppColors.cinzaClaro, borderRadius: BorderRadius.circular(20)),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(Icons.attach_file_rounded, size: 14, color: _corTi),
                                            const SizedBox(width: 6),
                                            ConstrainedBox(
                                              constraints: const BoxConstraints(maxWidth: 180),
                                              child: Text(a.name, overflow: TextOverflow.ellipsis, style: AppTextStyles.corpoMinimo),
                                            ),
                                            const SizedBox(width: 6),
                                            InkWell(
                                              onTap: () => setState(() => _anexos.remove(a)),
                                              child: const Icon(Icons.close_rounded, size: 14, color: AppColors.cinzaTexto),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              IconButton(
                                onPressed: _enviando ? null : _escolherAnexo,
                                icon: Icon(Icons.attach_file_rounded, size: 20, color: _anexos.isEmpty ? AppColors.cinzaTexto : _corTi),
                              ),
                              Expanded(
                                child: TextField(
                                  controller: _comentarioCtrl,
                                  minLines: 1,
                                  maxLines: 3,
                                  decoration: InputDecoration(
                                    hintText: 'Escreva um comentário...',
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton(
                                onPressed: _enviando ? null : _enviarComentario,
                                style: IconButton.styleFrom(
                                  backgroundColor: _corTi,
                                  padding: const EdgeInsets.all(12),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                                icon: _enviando
                                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                    : const Icon(Icons.send_rounded, size: 18, color: Colors.white),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _Tag extends StatelessWidget {
  final String texto;
  final Color? cor;
  const _Tag({required this.texto, this.cor});

  @override
  Widget build(BuildContext context) {
    final c = cor ?? AppColors.cinzaTexto;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: c.withOpacity(.12), borderRadius: BorderRadius.circular(20)),
      child: Text(texto, style: AppTextStyles.corpoMinimo.copyWith(fontWeight: FontWeight.w600, color: c)),
    );
  }
}

class _CardComentario extends StatelessWidget {
  final bool mine;
  final String autor;
  final String texto;
  final String hora;
  final List<({String url, String nome})> anexos;
  final List<String> imagens; // data URIs de imagens coladas no Azure

  const _CardComentario({
    required this.mine,
    required this.autor,
    required this.texto,
    required this.hora,
    this.anexos = const [],
    this.imagens = const [],
  });

  @override
  Widget build(BuildContext context) {
    final corFaixa = mine ? _corTi : const Color(0xFF16A34A);
    final corFundo = mine ? _corTi.withOpacity(.06) : const Color(0xFF16A34A).withOpacity(.06);

    final faixa = Container(width: 3, color: corFaixa);
    final conteudo = Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(autor, style: AppTextStyles.corpoMenor.copyWith(fontWeight: FontWeight.w700, color: corFaixa)),
                const SizedBox(width: 6),
                Text(mine ? '· solicitante' : '· TI', style: AppTextStyles.corpoMinimo),
                const Spacer(),
                if (hora.isNotEmpty) Text(hora, style: AppTextStyles.corpoMinimo),
              ],
            ),
            if (texto.isNotEmpty) ...[
              const SizedBox(height: 5),
              Text(texto, style: AppTextStyles.corpoNormal.copyWith(height: 1.35)),
            ],
            for (final img in imagens) ...[
              const SizedBox(height: 6),
              GestureDetector(
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (_) => Dialog(
                    insetPadding: const EdgeInsets.all(12),
                    child: InteractiveViewer(child: Image.memory(_bytesDataUri(img))),
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(_bytesDataUri(img),
                      fit: BoxFit.fitWidth,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                ),
              ),
            ],
            for (final a in anexos) ...[
              const SizedBox(height: 6),
              InkWell(
                onTap: () => launchUrl(Uri.parse(a.url), mode: LaunchMode.externalApplication),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.attach_file_rounded, size: 14, color: corFaixa),
                    const SizedBox(width: 4),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 220),
                      child: Text(a.nome,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.corpoMenor.copyWith(color: corFaixa, decoration: TextDecoration.underline)),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: corFundo, borderRadius: BorderRadius.circular(10)),
      child: Row(children: mine ? [conteudo, faixa] : [faixa, conteudo]),
    );
  }
}

Uint8List _bytesDataUri(String uri) => base64Decode(uri.substring(uri.indexOf(',') + 1));
