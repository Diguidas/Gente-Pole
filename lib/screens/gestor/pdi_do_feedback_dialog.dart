import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../services/api_service.dart';

const _indigo = Color(0xFF6366F1);

String _semAcento(String t) => t
    .toLowerCase()
    .replaceAll(RegExp('[áàâãä]'), 'a')
    .replaceAll(RegExp('[éèêë]'), 'e')
    .replaceAll(RegExp('[íìîï]'), 'i')
    .replaceAll(RegExp('[óòôõö]'), 'o')
    .replaceAll(RegExp('[úùûü]'), 'u')
    .replaceAll('ç', 'c');

/// Quais perguntas de um modelo de feedback tratam de PDI / ações de
/// desenvolvimento, da MAIS provável para a menos (igual ao web). Casa por
/// PALAVRA INTEIRA.
List<int> indicesPerguntasPdi(List<String> titulos) {
  final pontos = <int, int>{};
  for (var i = 0; i < titulos.length; i++) {
    final t = _semAcento(titulos[i]);
    var p = 0;
    final temAcao = RegExp(r'\bacoes?\b').hasMatch(t);
    if (RegExp(r'\bpdi\b').hasMatch(t)) p = 3;
    if (temAcao && t.contains('desenvolvimento')) p = 3;
    if (p == 0 && (temAcao || RegExp(r'\bcursos?\b').hasMatch(t))) p = 1;
    if (p > 0) pontos[i] = p;
  }
  final ordem = pontos.keys.toList()
    ..sort((a, b) {
      final c = pontos[b]!.compareTo(pontos[a]!);
      return c != 0 ? c : a.compareTo(b);
    });
  return ordem;
}

/// Separa a resposta da pergunta de PDI do feedback em itens (um por linha / tópico "•").
List<String> itensPdiDoTexto(String texto) {
  return [
    for (final l in texto.split(RegExp(r'\r?\n')))
      if (l.replaceFirst(RegExp(r'^\s*[•\-–*]\s*'), '').trim().length >= 3)
        l.replaceFirst(RegExp(r'^\s*[•\-–*]\s*'), '').trim()
  ];
}

/// Depois de enviar o feedback: mostra os itens de PDI que o gestor acordou para ele
/// revisar (tirar, editar) e criar no PDI do colaborador. Devolve true se criou.
Future<bool> revisarECriarPdiDoFeedback(
  BuildContext context, {
  required int colaboradorId,
  required String colaboradorNome,
  required String criadoPor,
  required String textoPdi,
}) async {
  final itens = itensPdiDoTexto(textoPdi);
  if (itens.isEmpty) return false;
  final r = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _PdiDoFeedback(
        colaboradorId: colaboradorId,
        colaboradorNome: colaboradorNome,
        criadoPor: criadoPor,
        itens: itens),
  );
  return r == true;
}

class _PdiDoFeedback extends StatefulWidget {
  final int colaboradorId;
  final String colaboradorNome;
  final String criadoPor;
  final List<String> itens;
  const _PdiDoFeedback(
      {required this.colaboradorId,
      required this.colaboradorNome,
      required this.criadoPor,
      required this.itens});

  @override
  State<_PdiDoFeedback> createState() => _PdiDoFeedbackState();
}

class _PdiDoFeedbackState extends State<_PdiDoFeedback> {
  final _api = ApiService();
  late final List<TextEditingController> _ctrls;
  late final List<bool> _marcados;
  final _tituloPdi = TextEditingController(text: 'PDI ${DateTime.now().year}');
  final _tituloPlano = TextEditingController(text: 'Ações acordadas no feedback');
  List<Map<String, dynamic>> _grupos = [];
  List<Map<String, dynamic>> _catalogo = [];
  int _grupoId = -1; // -1 = novo PDI
  String _tipo = 'comportamental';
  DateTime? _prazo;
  bool _carregando = true;
  bool _salvando = false;

  @override
  void initState() {
    super.initState();
    _ctrls = [for (final i in widget.itens) TextEditingController(text: i)];
    _marcados = List.filled(widget.itens.length, true);
    _carregar();
  }

  @override
  void dispose() {
    for (final c in _ctrls) {
      c.dispose();
    }
    _tituloPdi.dispose();
    _tituloPlano.dispose();
    super.dispose();
  }

  Future<void> _carregar() async {
    try {
      final r = await Future.wait([
        _api.listarPdiGrupos(widget.colaboradorId),
        _api.pdiCatalogoListar().catchError((_) => <Map<String, dynamic>>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _grupos = r[0];
        _catalogo = r[1];
        if (_grupos.isNotEmpty) _grupoId = (_grupos.first['id'] as num).toInt();
        _carregando = false;
      });
    } catch (_) {
      if (mounted) setState(() => _carregando = false);
    }
  }

  /// Link do catálogo quando o título do item aparece na linha.
  String? _linkDe(String linha) {
    final l = _semAcento(linha);
    for (final c in _catalogo) {
      final t = _semAcento('${c['titulo'] ?? ''}').trim();
      final link = (c['link'] ?? '').toString().trim();
      if (t.isNotEmpty && link.isNotEmpty && l.contains(t)) return link;
    }
    return null;
  }

  String? _modalidade(String linha) {
    final l = _semAcento(linha);
    if (l.contains('curso online') ||
        l.contains('unipole') ||
        l.contains('e-learning') ||
        l.contains('elearning')) {
      return 'elearning';
    }
    if (l.contains('benchmarking')) return 'benchmarking';
    return null;
  }

  Future<void> _criar() async {
    final escolhidos = [
      for (var i = 0; i < _ctrls.length; i++)
        if (_marcados[i] && _ctrls[i].text.trim().isNotEmpty) _ctrls[i].text.trim()
    ];
    if (escolhidos.isEmpty || _salvando) return;
    setState(() => _salvando = true);
    try {
      var grupoId = _grupoId;
      if (grupoId == -1) {
        grupoId = await _api.criarPdiGrupo(
          colaboradorId: widget.colaboradorId,
          titulo: _tituloPdi.text.trim().isEmpty
              ? 'PDI ${DateTime.now().year}'
              : _tituloPdi.text.trim(),
          criadoPor: widget.criadoPor,
        );
      }
      final planoId = await _api.criarPdiPlanoEmGrupo(
        colaboradorId: widget.colaboradorId,
        pdiGrupoId: grupoId,
        titulo: _tituloPlano.text.trim().isEmpty
            ? 'Ações acordadas no feedback'
            : _tituloPlano.text.trim(),
        tipo: _tipo,
        criadoPor: widget.criadoPor,
      );
      var ordem = 0;
      for (final linha in escolhidos) {
        await _api.adicionarAcaoPdi(
          planoId: planoId,
          descricao: linha,
          prazo: _prazo,
          link: _linkDe(linha),
          modalidade: _modalidade(linha),
          ordem: ordem++,
        );
      }
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _salvando = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Não foi possível criar o PDI: $e',
            style: AppTextStyles.corpoNormal.copyWith(color: Colors.white)),
        backgroundColor: AppColors.erro,
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  InputDecoration _dec(String label) => InputDecoration(
        labelText: label,
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      );

  @override
  Widget build(BuildContext context) {
    final qtd = _marcados.where((m) => m).length;
    return AlertDialog(
      title: Text('Criar o PDI de ${widget.colaboradorNome.split(' ').first}?',
          style: AppTextStyles.corpoMedio.copyWith(fontWeight: FontWeight.w700)),
      content: SizedBox(
        width: 560,
        child: _carregando
            ? const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()))
            : SingleChildScrollView(
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          'O feedback foi enviado. Estas são as ações de desenvolvimento acordadas. '
                          'Revise e crie o PDI, para elas aparecerem no plano do colaborador.',
                          style: AppTextStyles.corpoMinimo),
                      const SizedBox(height: 12),
                      for (var i = 0; i < _ctrls.length; i++)
                        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Checkbox(
                            value: _marcados[i],
                            activeColor: _indigo,
                            onChanged: (v) => setState(() => _marcados[i] = v ?? false),
                          ),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: TextField(
                                controller: _ctrls[i],
                                enabled: _marcados[i],
                                minLines: 1,
                                maxLines: 3,
                                decoration: _dec('Ação'),
                              ),
                            ),
                          ),
                        ]),
                      const Divider(height: 22),
                      DropdownButtonFormField<int>(
                        value: _grupoId,
                        isExpanded: true,
                        decoration: _dec('Em qual PDI'),
                        items: [
                          const DropdownMenuItem(value: -1, child: Text('Novo PDI')),
                          for (final g in _grupos)
                            DropdownMenuItem(
                                value: (g['id'] as num).toInt(),
                                child: Text('${g['titulo'] ?? 'PDI'}',
                                    overflow: TextOverflow.ellipsis)),
                        ],
                        onChanged: (v) => setState(() => _grupoId = v ?? -1),
                      ),
                      if (_grupoId == -1) ...[
                        const SizedBox(height: 10),
                        TextField(controller: _tituloPdi, decoration: _dec('Título do novo PDI')),
                      ],
                      const SizedBox(height: 10),
                      TextField(controller: _tituloPlano, decoration: _dec('Título do plano')),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        value: _tipo,
                        isExpanded: true,
                        decoration: _dec('Tipo de desenvolvimento'),
                        items: const [
                          DropdownMenuItem(
                              value: 'tecnico', child: Text('Desenvolvimento Técnico')),
                          DropdownMenuItem(
                              value: 'comportamental',
                              child: Text('Desenvolvimento Comportamental')),
                        ],
                        onChanged: (v) => setState(() => _tipo = v ?? 'comportamental'),
                      ),
                      const SizedBox(height: 10),
                      Row(children: [
                        Flexible(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final d = await showDatePicker(
                                context: context,
                                initialDate:
                                    _prazo ?? DateTime.now().add(const Duration(days: 90)),
                                firstDate: DateTime.now(),
                                lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
                              );
                              if (d != null) setState(() => _prazo = d);
                            },
                            icon: const Icon(Icons.event_rounded, size: 18),
                            label: Text(
                                _prazo == null
                                    ? 'Prazo das ações (opcional)'
                                    : 'Prazo: ${_prazo!.day.toString().padLeft(2, '0')}/${_prazo!.month.toString().padLeft(2, '0')}/${_prazo!.year}',
                                overflow: TextOverflow.ellipsis),
                          ),
                        ),
                        if (_prazo != null)
                          IconButton(
                              tooltip: 'Remover prazo',
                              onPressed: () => setState(() => _prazo = null),
                              icon: const Icon(Icons.close_rounded, size: 18)),
                      ]),
                    ]),
              ),
      ),
      actions: [
        TextButton(
          onPressed: _salvando ? null : () => Navigator.pop(context, false),
          child: const Text('Agora não'),
        ),
        ElevatedButton(
          onPressed: (_salvando || _carregando || qtd == 0) ? null : _criar,
          style: ElevatedButton.styleFrom(
              backgroundColor: _indigo, foregroundColor: Colors.white),
          child: _salvando
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : Text('Criar PDI ($qtd ${qtd == 1 ? 'ação' : 'ações'})'),
        ),
      ],
    );
  }
}
