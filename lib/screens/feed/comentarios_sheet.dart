import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:gentepole/core/app_theme.dart';
import 'package:gentepole/services/api_service.dart';
import 'package:gentepole/widgets/avatar_colaborador.dart';
import 'package:gentepole/widgets/mencao.dart';

/// Linha "💬 Comentar / N comentários" que fica embaixo das reações do post.
/// Some quando os comentários estão desligados ou não valem para este post
/// (a regra mora no servidor; aqui só escondemos o botão).
class ComentariosLinha extends StatefulWidget {
  final int postId; // negativo = comunicado
  final DateTime criadoEm;
  final bool permiteComunicado; // só vale para comunicado (postId < 0)
  const ComentariosLinha(
      {super.key,
      required this.postId,
      required this.criadoEm,
      this.permiteComunicado = false});

  @override
  State<ComentariosLinha> createState() => _ComentariosLinhaState();
}

class _ComentariosLinhaState extends State<ComentariosLinha> {
  final _api = ApiService();
  bool _liberado = false;
  int _total = 0;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    final cfg = await _api.comentariosConfig();
    final ok =
        _api.comentariosLiberadosPara(cfg, widget.postId, widget.criadoEm,
            permiteComunicado: widget.permiteComunicado);
    final total = ok ? await _api.contarComentarios(widget.postId) : 0;
    if (!mounted) return;
    setState(() {
      _liberado = ok;
      _total = total;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_liberado) return const SizedBox.shrink();
    // Mesmo visual do botão "Curtir", ao lado dele.
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () async {
          await abrirComentarios(context, postId: widget.postId);
          _carregar();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.chat_bubble_outline_rounded,
                  size: 16, color: AppColors.cinzaTexto.withOpacity(0.7)),
              const SizedBox(width: 6),
              Text(
                _total == 0
                    ? 'Comentar'
                    : _total == 1
                        ? '1 comentário'
                        : '$_total comentários',
                style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.cinzaTexto.withOpacity(0.7)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> abrirComentarios(BuildContext context, {required int postId}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.88,
      child: _ComentariosSheet(postId: postId),
    ),
  );
}

class _ComentariosSheet extends StatefulWidget {
  final int postId;
  const _ComentariosSheet({required this.postId});

  @override
  State<_ComentariosSheet> createState() => _ComentariosSheetState();
}

class _ComentariosSheetState extends State<_ComentariosSheet> {
  final _api = ApiService();
  final _ctrl = TextEditingController();
  final _foco = FocusNode();
  List<Map<String, dynamic>> _itens = [];
  bool _carregando = true;
  bool _enviando = false;

  /// Comentário-raiz sendo respondido (null = comentário novo).
  Map<String, dynamic>? _respondendo;
  List<Map<String, String>> _sugestoes = [];
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _carregar();
    _carregarRegras();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    _foco.dispose();
    super.dispose();
  }

  Future<void> _carregar() async {
    try {
      final r = await _api.listarComentarios(widget.postId);
      if (!mounted) return;
      setState(() {
        _itens = r;
        _carregando = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _carregando = false);
    }
  }

  String _nome(Map<String, dynamic> c) =>
      ((c['colaboradores'] as Map?)?['nome'] as String?) ?? 'Colaborador';

  String _quando(String? iso) {
    final d = DateTime.tryParse(iso ?? '')?.toLocal();
    if (d == null) return '';
    final dif = DateTime.now().difference(d);
    if (dif.inMinutes < 1) return 'agora';
    if (dif.inMinutes < 60) return '${dif.inMinutes} min';
    if (dif.inHours < 24) return '${dif.inHours} h';
    if (dif.inDays < 7) return '${dif.inDays} d';
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
  }

  // ── Regras de uso (aceite antes do 1º comentário) ───────────────────
  bool _aceitou = true; // só vira false depois de confirmar que falta aceitar
  String _regras = '';
  int _versaoRegras = 1;

  Future<void> _carregarRegras() async {
    final cfg = await _api.comentariosConfig(forcar: true);
    final versao = (cfg['regras_versao'] as num?)?.toInt() ?? 1;
    final aceitou = await _api.aceitouRegrasComentario(versao);
    if (!mounted) return;
    setState(() {
      _regras = (cfg['regras_texto'] as String?) ?? '';
      _versaoRegras = versao;
      _aceitou = aceitou;
    });
  }

  /// Mostra as regras; devolve true se a pessoa aceitou (e o aceite foi salvo).
  Future<bool> _pedirAceite() async {
    _foco.unfocus();
    var marcado = false;
    var salvando = false;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text('Regras para comentar',
              style: GoogleFonts.poppins(
                  fontSize: 17, fontWeight: FontWeight.w700)),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _regras.isEmpty
                        ? 'Comente com respeito. O descumprimento pode levar à exclusão do comentário e à suspensão do direito de comentar.'
                        : _regras,
                    style: GoogleFonts.poppins(fontSize: 13, height: 1.5),
                  ),
                  const SizedBox(height: 14),
                  InkWell(
                    onTap: () => setD(() => marcado = !marcado),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Checkbox(
                          value: marcado,
                          activeColor: AppColors.magenta,
                          onChanged: (v) => setD(() => marcado = v == true),
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Text(
                                'Li e aceito as regras da empresa para comentar.',
                                style: GoogleFonts.poppins(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: salvando ? null : () => Navigator.pop(ctx, false),
                child: const Text('Agora não')),
            ElevatedButton(
              onPressed: (!marcado || salvando)
                  ? null
                  : () async {
                      setD(() => salvando = true);
                      try {
                        await _api.aceitarRegrasComentario();
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (_) {
                        setD(() => salvando = false);
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                              content: Text(
                                  'Não foi possível registrar o aceite. Tente de novo.')));
                        }
                      }
                    },
              style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.magenta,
                  foregroundColor: Colors.white),
              child: const Text('Aceitar e comentar'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      if (mounted) setState(() => _aceitou = true);
      return true;
    }
    return false;
  }

  // ── Marcação @ ──────────────────────────────────────────────────────
  void _aoDigitar(String texto) {
    _debounce?.cancel();
    final cursor = _ctrl.selection.baseOffset;
    if (cursor < 0 || cursor > texto.length) {
      if (_sugestoes.isNotEmpty) setState(() => _sugestoes = []);
      return;
    }
    final m = RegExp(r'@([^\s@\[\]]{1,})$').firstMatch(texto.substring(0, cursor));
    if (m == null) {
      if (_sugestoes.isNotEmpty) setState(() => _sugestoes = []);
      return;
    }
    final q = m.group(1)!;
    _debounce = Timer(const Duration(milliseconds: 250), () async {
      final r = (await _api.buscarSugestoesMencao(q))
          .where((s) => s['tipo'] == 'colaborador')
          .take(5)
          .toList();
      if (mounted) setState(() => _sugestoes = r);
    });
  }

  void _marcar(Map<String, String> s) {
    final nome = (s['label'] ?? '').replaceFirst('@', '');
    final texto = _ctrl.text;
    final cursor = _ctrl.selection.baseOffset.clamp(0, texto.length);
    final antes = texto
        .substring(0, cursor)
        .replaceFirst(RegExp(r'@[^\s@\[\]]*$'), '@[$nome] ');
    final depois = texto.substring(cursor);
    _ctrl.value = TextEditingValue(
      text: antes + depois,
      selection: TextSelection.collapsed(offset: antes.length),
    );
    setState(() => _sugestoes = []);
  }

  // ── Ações ───────────────────────────────────────────────────────────
  void _responder(Map<String, dynamic> alvo) {
    final raizId = (alvo['parent_id'] as int?) ?? alvo['id'] as int;
    final raiz = _itens.firstWhere((c) => c['id'] == raizId, orElse: () => alvo);
    setState(() => _respondendo = raiz);
    // Respondendo a uma resposta: já marca a pessoa.
    if (alvo['parent_id'] != null && _ctrl.text.trim().isEmpty) {
      final t = '@[${_nome(alvo)}] ';
      _ctrl.value = TextEditingValue(
          text: t, selection: TextSelection.collapsed(offset: t.length));
    }
    _foco.requestFocus();
  }

  Future<void> _enviar() async {
    final texto = _ctrl.text.trim();
    if (texto.isEmpty || _enviando) return;
    if (!_aceitou && !await _pedirAceite()) return;
    setState(() => _enviando = true);
    try {
      await _api.comentarPost(
        postId: widget.postId,
        texto: texto,
        parentId: _respondendo?['id'] as int?,
      );
      _ctrl.clear();
      _respondendo = null;
      _sugestoes = [];
      await _carregar();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e.toString().replaceFirst('Exception: ', '')),
        behavior: SnackBarBehavior.floating,
      ));
      // Se foi desligado/suspenso, a config pode ter mudado.
      unawaited(_api.comentariosConfig(forcar: true));
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Future<void> _apagar(Map<String, dynamic> c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Apagar comentário?'),
        content: const Text('As respostas a ele também serão apagadas.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Apagar')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _api.apagarComentario(c['id'] as int);
      await _carregar();
    } catch (_) {}
  }

  // ── Visual ──────────────────────────────────────────────────────────
  /// Toque no avatar: mostra a foto da pessoa em tamanho grande.
  void _verFoto(String? url, String nome) {
    if (url == null || url.isEmpty) return;
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: InteractiveViewer(
                  child: Image.network(url, fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const SizedBox(
                          height: 160,
                          child: Center(child: Icon(Icons.broken_image)))),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(nome,
                style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 14)),
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Fechar',
                    style: TextStyle(color: Colors.white))),
          ],
        ),
      ),
    );
  }

  Widget _texto(String texto) {
    final base = GoogleFonts.poppins(
        fontSize: 13, height: 1.4, color: AppColors.dark);
    final spans = <InlineSpan>[];
    var ultimo = 0;
    for (final m in regexMencaoColchetes.allMatches(texto)) {
      if (m.start > ultimo) {
        spans.add(TextSpan(text: texto.substring(ultimo, m.start)));
      }
      final bruto = m.group(0)!;
      spans.add(WidgetSpan(
        alignment: PlaceholderAlignment.baseline,
        baseline: TextBaseline.alphabetic,
        child: MencaoChip(
            nome: bruto.substring(2, bruto.length - 1), fontSize: 13),
      ));
      ultimo = m.end;
    }
    if (ultimo < texto.length) spans.add(TextSpan(text: texto.substring(ultimo)));
    return RichText(text: TextSpan(style: base, children: spans));
  }

  Widget _comentario(Map<String, dynamic> c, {bool resposta = false}) {
    final meuId = _api.colaboradorAtual?.id;
    final colab = c['colaboradores'] as Map?;
    return Padding(
      padding: EdgeInsets.only(left: resposta ? 40 : 0, top: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: () => _verFoto(colab?['foto_url'] as String?, _nome(c)),
            child: AvatarColaborador(
              fotoUrl: colab?['foto_url'] as String?,
              nome: _nome(c),
              raio: resposta ? 13 : 16,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF4F5F9),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(_nome(c),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.dark)),
                      ),
                      Text(_quando(c['criado_em'] as String?),
                          style: GoogleFonts.poppins(
                              fontSize: 11, color: AppColors.cinzaTexto)),
                    ],
                  ),
                  if (((colab?['setor'] as String?) ?? '').isNotEmpty)
                    Text(colab!['setor'] as String,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                            fontSize: 10.5, color: AppColors.cinzaTexto)),
                  const SizedBox(height: 2),
                  _texto(c['conteudo'] as String? ?? ''),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      InkWell(
                        onTap: () => _responder(c),
                        child: Text('Responder',
                            style: GoogleFonts.poppins(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.magenta)),
                      ),
                      if (c['autor_id'] == meuId) ...[
                        const SizedBox(width: 16),
                        InkWell(
                          onTap: () => _apagar(c),
                          child: Text('Apagar',
                              style: GoogleFonts.poppins(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.cinzaTexto)),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final raizes = _itens.where((c) => c['parent_id'] == null).toList();
    final respostas = <int, List<Map<String, dynamic>>>{};
    for (final c in _itens) {
      final p = c['parent_id'] as int?;
      if (p != null) (respostas[p] ??= []).add(c);
    }

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2))),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
            child: Row(
              children: [
                Text('Comentários',
                    style: GoogleFonts.poppins(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.dark)),
                const Spacer(),
                IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded)),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _carregando
                ? const Center(
                    child: CircularProgressIndicator(color: AppColors.magenta))
                : raizes.isEmpty
                    ? Center(
                        child: Text('Seja a primeira pessoa a comentar.',
                            style: GoogleFonts.poppins(
                                fontSize: 13, color: AppColors.cinzaTexto)))
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                        children: [
                          for (final c in raizes) ...[
                            _comentario(c),
                            for (final r in respostas[c['id']] ?? [])
                              _comentario(r, resposta: true),
                          ],
                        ],
                      ),
          ),
          if (_sugestoes.isNotEmpty)
            Material(
              color: Colors.white,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: Colors.grey[200]!)),
                ),
                child: Column(
                  children: [
                    for (final s in _sugestoes)
                      ListTile(
                        dense: true,
                        title: Text((s['label'] ?? '').replaceFirst('@', ''),
                            style: GoogleFonts.poppins(
                                fontSize: 13, fontWeight: FontWeight.w600)),
                        subtitle: Text(s['sublabel'] ?? '',
                            style: GoogleFonts.poppins(fontSize: 11)),
                        onTap: () => _marcar(s),
                      ),
                  ],
                ),
              ),
            ),
          if (_respondendo != null)
            Container(
              width: double.infinity,
              color: const Color(0xFFF4F5F9),
              padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text('Respondendo a ${_nome(_respondendo!)}',
                        style: GoogleFonts.poppins(
                            fontSize: 12, color: AppColors.cinzaTexto)),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => setState(() => _respondendo = null),
                  ),
                ],
              ),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      focusNode: _foco,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 500,
                      textCapitalization: TextCapitalization.sentences,
                      inputFormatters: [MencaoApagaInteira()],
                      onTap: () {
                        if (!_aceitou) _pedirAceite();
                      },
                      onChanged: _aoDigitar,
                      style: GoogleFonts.poppins(fontSize: 13.5),
                      decoration: InputDecoration(
                        hintText: _respondendo == null
                            ? 'Escreva um comentário... (@ para marcar)'
                            : 'Escreva sua resposta...',
                        hintStyle: GoogleFonts.poppins(
                            fontSize: 13, color: AppColors.cinzaTexto),
                        counterText: '',
                        filled: true,
                        fillColor: const Color(0xFFF4F5F9),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 10),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide: BorderSide.none),
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _enviando ? null : _enviar,
                    icon: _enviando
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.send_rounded,
                            color: AppColors.magenta),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
