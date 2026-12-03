import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:gentepole/core/app_theme.dart';
import 'package:gentepole/services/api_service.dart';

const _indigo = Color(0xFF6366F1);

String _sem(String t) {
  const de = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
  const para = 'aaaaaeeeeiiiiooooouuuucn';
  var s = t.toLowerCase();
  for (var i = 0; i < de.length; i++) {
    s = s.replaceAll(de[i], para[i]);
  }
  return s;
}

/// Modalidade da ação de PDI (chave de `_modalidadesAcao`) que corresponde ao `tipo`/`fonte` de um item da
/// Biblioteca. Devolve null quando o tipo não bate com nenhuma (aí a pessoa escolhe na mão).
String? modalidadePdiDoCatalogo(Map<String, dynamic> i) {
  final tipo = _sem('${i['tipo'] ?? ''}');
  final fonte = _sem('${i['fonte'] ?? ''}');
  if (fonte.startsWith('unipole') || tipo.contains('unipole')) return 'unipole';
  if (tipo.contains('ebook') || tipo.contains('e-book')) return 'ebook';
  if (tipo.contains('livro')) return tipo.contains('online') || tipo.contains('digital') ? 'livro_online' : 'livro_fisico';
  if (tipo.contains('podcast')) return 'podcast';
  if (tipo.contains('ted')) return 'ted_talk';
  if (tipo.contains('serie')) return 'serie';
  if (tipo.contains('filme')) return 'filme';
  if (tipo.contains('video')) return 'video';
  if (tipo.contains('webinar')) return 'webinar';
  if (tipo.contains('artigo')) return 'artigo';
  if (tipo.contains('benchmark')) return 'benchmarking';
  if (tipo.contains('presencial')) return 'presencial';
  if (tipo.contains('curso') || tipo.contains('trilha')) return tipo.contains('presencial') ? 'presencial' : 'curso_online';
  if (tipo.contains('online')) return 'online';
  return null;
}

/// Linha de texto de um item do catálogo para colar em respostas: "• Título (tipo · 8h)".
String linhaPdiCatalogo(Map<String, dynamic> i) {
  final extras = [
    i['tipo'],
    i['carga_horaria'] == null ? null : '${i['carga_horaria']}h',
  ].where((x) => x != null && '$x'.trim().isNotEmpty).join(' · ');
  return '• ${i['titulo']}${extras.isEmpty ? '' : ' ($extras)'}';
}

/// Abre a busca da Biblioteca de PDI (catálogo online). A busca aceita várias palavras e
/// acha o termo no título, tipo, competência, comportamento, área e descrição.
/// [textoSugerido]: texto (ex.: resposta da Gent✦IA); itens do catálogo citados nele
/// aparecem primeiro, em "Sugeridos". Devolve os itens marcados (null = cancelou).
Future<List<Map<String, dynamic>>?> escolherDoCatalogoPdi(
  BuildContext context, {
  String textoSugerido = '',
  String titulo = 'Biblioteca de PDI',
  bool multiplo = true,
}) {
  return showDialog<List<Map<String, dynamic>>>(
    context: context,
    builder: (_) => _PickerCatalogo(
        textoSugerido: textoSugerido, titulo: titulo, multiplo: multiplo),
  );
}

class _PickerCatalogo extends StatefulWidget {
  final String textoSugerido;
  final String titulo;
  final bool multiplo;
  const _PickerCatalogo(
      {required this.textoSugerido, required this.titulo, required this.multiplo});

  @override
  State<_PickerCatalogo> createState() => _PickerCatalogoState();
}

class _PickerCatalogoState extends State<_PickerCatalogo> {
  final _busca = TextEditingController();
  List<Map<String, dynamic>> _itens = [];
  final Set<int> _marcados = {};
  bool _carregando = true;
  String? _erro;
  bool _verTodos = false;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  Future<void> _carregar() async {
    try {
      final l = await ApiService().pdiCatalogoListarAtivos();
      if (!mounted) return;
      setState(() {
        _itens = [
          for (final i in l)
            if (i['ativo'] == true) i
        ];
        _carregando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = 'Não foi possível carregar a biblioteca: $e';
        _carregando = false;
      });
    }
  }

  int _id(Map<String, dynamic> i) => (i['id'] as num).toInt();

  String _alvo(Map<String, dynamic> i) => _sem([
        i['titulo'], i['tipo'], i['competencia'], i['comportamento'],
        i['area'], i['descricao'],
      ].where((x) => x != null).join(' '));

  bool _casa(Map<String, dynamic> i, List<String> palavras) {
    final a = _alvo(i);
    return palavras.every(a.contains);
  }

  List<Map<String, dynamic>> get _sugeridos {
    final t = _sem(widget.textoSugerido);
    if (t.trim().isEmpty) return [];
    // A IA costuma reescrever o título ("Competência — Comportamento: Curso online: ..."),
    // então além do título exato vale a linha que contém a maior parte das palavras dele.
    final linhas = [for (final l in t.split('\n')) if (l.trim().isNotEmpty) l];
    List<String> palavras(String s) => [
          for (final p in s.split(RegExp(r'[^a-z0-9]+')))
            if (p.length >= 4) p
        ];
    bool casa(Map<String, dynamic> i) {
      final titulo = _sem('${i['titulo'] ?? ''}').trim();
      if (titulo.isEmpty) return false;
      if (t.contains(titulo)) return true;
      final pt = palavras(titulo);
      if (pt.length < 2) return false;
      return linhas.any((l) {
        final achou = pt.where(l.contains).length;
        return achou / pt.length >= 0.75;
      });
    }

    return [for (final i in _itens) if (casa(i)) i];
  }

  Widget _linha(Map<String, dynamic> i) {
    final id = _id(i);
    final marcado = _marcados.contains(id);
    final detalhes = [
      i['tipo'],
      i['comportamento'] ?? i['competencia'],
      i['area'],
      i['carga_horaria'] == null ? null : '${i['carga_horaria']}h',
    ].where((x) => x != null && '$x'.trim().isNotEmpty).join(' · ');
    return CheckboxListTile(
      dense: true,
      value: marcado,
      activeColor: _indigo,
      controlAffinity: ListTileControlAffinity.leading,
      title: Text('${i['titulo']}',
          style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w600)),
      subtitle: detalhes.isEmpty
          ? null
          : Text(detalhes,
              style: GoogleFonts.poppins(fontSize: 11, color: AppColors.cinzaTexto)),
      onChanged: (v) => setState(() {
        if (!widget.multiplo) _marcados.clear();
        v == true ? _marcados.add(id) : _marcados.remove(id);
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palavras = _sem(_busca.text.trim()).split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    final buscando = palavras.isNotEmpty;
    final sug = _sugeridos;
    final sugIds = {for (final i in sug) _id(i)};
    final lista = buscando
        ? _itens.where((i) => _casa(i, palavras)).toList()
        : (sug.isNotEmpty && !_verTodos ? <Map<String, dynamic>>[] : _itens.where((i) => !sugIds.contains(_id(i))).toList());
    const maximo = 60;

    return AlertDialog(
      title: Text(widget.titulo,
          style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 15)),
      content: SizedBox(
        width: double.maxFinite,
        height: MediaQuery.of(context).size.height * 0.6,
        child: _carregando
            ? const Center(child: CircularProgressIndicator())
            : _erro != null
                ? Center(child: Text(_erro!, style: GoogleFonts.poppins(fontSize: 13)))
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    TextField(
                      controller: _busca,
                      autofocus: true,
                      onChanged: (_) => setState(() {}),
                      style: GoogleFonts.poppins(fontSize: 13),
                      decoration: InputDecoration(
                        hintText: 'Buscar curso, palavra ou tema (ex.: liderança, excel)...',
                        prefixIcon: const Icon(Icons.search_rounded),
                        isDense: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ListView(children: [
                        if (!buscando && sug.isNotEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.only(top: 4, bottom: 2),
                            child: Text('Sugeridos pela Gent✦IA',
                                style: GoogleFonts.poppins(
                                    fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.magenta)),
                          ),
                          for (final i in sug) _linha(i),
                          if (!_verTodos)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: TextButton.icon(
                                onPressed: () => setState(() => _verTodos = true),
                                icon: const Icon(Icons.expand_more_rounded, size: 18),
                                label: Text('Ver as demais opções do catálogo',
                                    style: GoogleFonts.poppins(fontSize: 12.5)),
                              ),
                            ),
                          if (_verTodos)
                            Padding(
                              padding: const EdgeInsets.only(top: 10, bottom: 2),
                              child: Text('Demais opções',
                                  style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w700)),
                            ),
                        ],
                        if (lista.isEmpty && (buscando || sug.isEmpty))
                          Padding(
                            padding: const EdgeInsets.all(20),
                            child: Text('Nenhum item encontrado.',
                                style: GoogleFonts.poppins(color: AppColors.cinzaTexto)),
                          ),
                        for (final i in lista.take(maximo)) _linha(i),
                        if (lista.length > maximo)
                          Padding(
                            padding: const EdgeInsets.all(10),
                            child: Text('Mostrando $maximo de ${lista.length}. Refine a busca.',
                                style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.cinzaTexto)),
                          ),
                      ]),
                    ),
                  ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        ElevatedButton(
          onPressed: _marcados.isEmpty
              ? null
              : () => Navigator.pop(context, [
                    for (final i in _itens)
                      if (_marcados.contains(_id(i))) i
                  ]),
          style: ElevatedButton.styleFrom(backgroundColor: _indigo, foregroundColor: Colors.white),
          child: Text(_marcados.isEmpty ? 'Adicionar' : 'Adicionar (${_marcados.length})'),
        ),
      ],
    );
  }
}
