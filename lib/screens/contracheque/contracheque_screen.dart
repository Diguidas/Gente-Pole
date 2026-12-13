import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/app_theme.dart';
import '../../services/api_service.dart';
import 'contracheque_pdf.dart';

const _corContracheque = Color(0xFF0F766E);

const _mesesNome = [
  'Janeiro', 'Fevereiro', 'Março', 'Abril', 'Maio', 'Junho',
  'Julho', 'Agosto', 'Setembro', 'Outubro', 'Novembro', 'Dezembro',
];

/// Lista de contracheques do colaborador, agrupados por competência
/// (mês/ano) — mais recente primeiro. Se o colaborador teve mais de um
/// período no mesmo mês (ex: Folha Mensal + Férias, ou + 13º Salário), cada
/// um aparece como um card separado — nunca somados num contracheque só.
class ContrachequeScreen extends StatefulWidget {
  const ContrachequeScreen({super.key});

  @override
  State<ContrachequeScreen> createState() => _ContrachequeScreenState();
}

class _ContrachequeScreenState extends State<ContrachequeScreen> {
  final _api = ApiService();
  bool _carregando = true;
  List<({int mes, int ano, List<Map<String, dynamic>> periodos})> _competencias = [];
  // null = todos os periodos
  int? _filtroPeriodo;
  // Prévias vigentes: 'ano-mes' -> data limite.
  Map<String, DateTime> _previas = {};

  /// Periodos que o colaborador realmente tem, na ordem do codigo.
  List<int> get _periodosPresentes {
    final s = <int>{};
    for (final c in _competencias) {
      for (final p in c.periodos) {
        s.add(p['periodo'] as int);
      }
    }
    return s.toList()..sort();
  }

  List<({int mes, int ano, List<Map<String, dynamic>> periodos})> get _visiveis {
    if (_filtroPeriodo == null) return _competencias;
    final r = <({int mes, int ano, List<Map<String, dynamic>> periodos})>[];
    for (final c in _competencias) {
      final ps = c.periodos.where((p) => p['periodo'] == _filtroPeriodo).toList();
      if (ps.isNotEmpty) r.add((mes: c.mes, ano: c.ano, periodos: ps));
    }
    return r;
  }

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    setState(() => _carregando = true);
    try {
      // Tudo em paralelo: antes eram dezenas de consultas uma depois da outra.
      final r = await Future.wait([_api.listarFolhaPreviasVigentes(), _api.listarCompetenciasContracheque()]);
      final previas = r[0] as Map<String, DateTime>;
      final competencias = r[1] as List<Map<String, dynamic>>;
      final porCompetencia = await Future.wait([
        for (final c in competencias)
          _api.listarPeriodosContracheque(mes: c['mes'] as int, ano: c['ano'] as int),
      ]);
      final comPeriodos = <({int mes, int ano, List<Map<String, dynamic>> periodos})>[];
      for (var i = 0; i < competencias.length; i++) {
        if (porCompetencia[i].isNotEmpty) {
          comPeriodos.add((mes: competencias[i]['mes'] as int, ano: competencias[i]['ano'] as int, periodos: porCompetencia[i]));
        }
      }
      if (!mounted) return;
      setState(() {
        _competencias = comPeriodos;
        _previas = previas;
        // Se o periodo escolhido deixou de existir, volta para "todos".
        if (_filtroPeriodo != null && !_periodosPresentes.contains(_filtroPeriodo)) {
          _filtroPeriodo = null;
        }
        _carregando = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _carregando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FC),
      appBar: AppBar(
        backgroundColor: _corContracheque,
        foregroundColor: Colors.white,
        title: Text('Contracheque',
            style: GoogleFonts.poppins(
                fontSize: 18, fontWeight: FontWeight.w700, color: Colors.white)),
        centerTitle: false,
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : _competencias.isEmpty
              ? RefreshIndicator(
                  onRefresh: _carregar,
                  child: ListView(
                    padding: const EdgeInsets.all(24),
                    children: [
                      const SizedBox(height: 80),
                      const Icon(Icons.receipt_long_outlined, size: 48, color: Color(0xFFCBD5E1)),
                      const SizedBox(height: 12),
                      Text('Seu contracheque ainda não foi liberado pelo DP.',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.poppins(fontSize: 14, color: AppColors.cinzaTexto)),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _carregar,
                  child: ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      // Qual periodo? "Todos" mostra tudo; os demais filtram.
                      if (_periodosPresentes.length > 1) ...[
                        Text('Qual contracheque você quer ver?',
                            style: GoogleFonts.poppins(
                                fontSize: 12.5, color: AppColors.cinzaTexto)),
                        const SizedBox(height: 8),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          ChoiceChip(
                            label: Text('Todos', style: GoogleFonts.poppins(fontSize: 12)),
                            selected: _filtroPeriodo == null,
                            selectedColor: _corContracheque.withOpacity(0.15),
                            onSelected: (_) => setState(() => _filtroPeriodo = null),
                          ),
                          for (final per in _periodosPresentes)
                            ChoiceChip(
                              label: Text(
                                  ApiService.nomesPeriodoFolha[per] ?? 'Período $per',
                                  style: GoogleFonts.poppins(fontSize: 12)),
                              selected: _filtroPeriodo == per,
                              selectedColor: _corContracheque.withOpacity(0.15),
                              onSelected: (_) => setState(() => _filtroPeriodo = per),
                            ),
                        ]),
                        const SizedBox(height: 16),
                      ],
                      for (final c in _visiveis) ...[
                        Text('${_mesesNome[c.mes - 1]} de ${c.ano}',
                            style: GoogleFonts.poppins(
                                fontSize: 13, color: AppColors.cinzaTexto)),
                        const SizedBox(height: 12),
                        ...c.periodos.map((p) => _cardPeriodo(c.mes, c.ano, p)),
                        const SizedBox(height: 20),
                      ],
                    ],
                  ),
                ),
    );
  }

  Widget _cardPeriodo(int mes, int ano, Map<String, dynamic> p) {
    final periodo = p['periodo'] as int;
    final nome = p['nome'] as String;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ContrachequeDetalheScreen(
              mes: mes,
              ano: ano,
              periodo: periodo,
              nomePeriodo: nome,
              previaAte: _previas['$ano-$mes-$periodo'],
            ),
          ),
        ),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _corContracheque.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.receipt_long_outlined, size: 20, color: _corContracheque),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Row(children: [
                Flexible(
                  child: Text(nome,
                      style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.dark)),
                ),
                if (_previas.containsKey('$ano-$mes-$periodo'))
                  Container(
                    margin: const EdgeInsets.only(left: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                        color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(20)),
                    child: Text('PRÉVIA',
                        style: GoogleFonts.poppins(
                            fontSize: 10.5, fontWeight: FontWeight.w800, color: const Color(0xFF92400E))),
                  ),
              ]),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.cinzaTexto),
          ]),
        ),
      ),
    );
  }
}

/// Detalhe de UM período de contracheque (nunca mais de um junto).
class ContrachequeDetalheScreen extends StatefulWidget {
  final int mes;
  final int ano;
  final int periodo;
  final String nomePeriodo;
  /// Preenchido quando o mês é só prévia (data limite de visualização).
  final DateTime? previaAte;

  const ContrachequeDetalheScreen({
    super.key,
    required this.mes,
    required this.ano,
    required this.periodo,
    required this.nomePeriodo,
    this.previaAte,
  });

  @override
  State<ContrachequeDetalheScreen> createState() => _ContrachequeDetalheScreenState();
}

class _ContrachequeDetalheScreenState extends State<ContrachequeDetalheScreen> {
  final _api = ApiService();
  bool _carregando = true;
  String? _erro;
  Map<String, dynamic>? _folha;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final folha = await _api.buscarContracheque(
        mes: widget.mes,
        ano: widget.ano,
        periodo: widget.periodo,
      );
      if (!mounted) return;
      setState(() {
        _folha = folha;
        _carregando = false;
        if (folha == null) _erro = 'Não foi possível carregar seu contracheque.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = 'Erro ao carregar: $e';
        _carregando = false;
      });
    }
  }

  bool _exportando = false;

  String _moeda(num v) => 'R\$ ${formatarValorFolha(v)}';

  /// Gera o PDF do demonstrativo e abre a folha de compartilhar do celular.
  Future<void> _exportarPdf() async {
    final folha = _folha;
    final colab = _api.colaboradorAtual;
    if (folha == null || colab == null || _exportando) return;
    setState(() => _exportando = true);
    try {
      await compartilharContrachequePdf(
        folha: folha,
        nomePeriodo: widget.nomePeriodo,
        mes: widget.mes,
        ano: widget.ano,
        matricula: colab.matricula,
        colab: colab,
        previa: widget.previaAte != null,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Não foi possível gerar o PDF: $e')));
      }
    } finally {
      if (mounted) setState(() => _exportando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FC),
      appBar: AppBar(
        backgroundColor: _corContracheque,
        foregroundColor: Colors.white,
        title: Text(widget.previaAte == null ? widget.nomePeriodo : '${widget.nomePeriodo} · PRÉVIA',
            style: GoogleFonts.poppins(
                fontSize: 18, fontWeight: FontWeight.w700, color: Colors.white)),
        centerTitle: false,
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : _erro != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.receipt_long_outlined,
                            size: 48, color: Color(0xFFCBD5E1)),
                        const SizedBox(height: 12),
                        Text(_erro!,
                            textAlign: TextAlign.center,
                            style: GoogleFonts.poppins(
                                fontSize: 14, color: AppColors.cinzaTexto)),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: _carregar,
                          style: ElevatedButton.styleFrom(backgroundColor: _corContracheque),
                          child: Text('Tentar novamente',
                              style: GoogleFonts.poppins(color: Colors.white)),
                        ),
                      ],
                    ),
                  ),
                )
              : (widget.previaAte == null
                  ? _buildFolha()
                  : Column(children: [
                      Container(
                        width: double.infinity,
                        color: const Color(0xFFFEF3C7),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        child: Text(
                            'PRÉVIA: valores sujeitos a alteração até a liberação oficial. Disponível até '
                            '${widget.previaAte!.day.toString().padLeft(2, '0')}/${widget.previaAte!.month.toString().padLeft(2, '0')}.',
                            style: GoogleFonts.poppins(
                                fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFF92400E))),
                      ),
                      Expanded(
                        child: Stack(children: [
                          _buildFolha(),
                          IgnorePointer(
                            child: Center(
                              child: Transform.rotate(
                                angle: -0.5,
                                child: Text('PRÉVIA',
                                    style: GoogleFonts.poppins(
                                        fontSize: 90,
                                        fontWeight: FontWeight.w900,
                                        color: Colors.black.withOpacity(0.07))),
                              ),
                            ),
                          ),
                        ]),
                      ),
                    ])),
    );
  }

  Widget _buildFolha() {
    final folha = _folha!;
    final eventos = (folha['eventos'] as List).cast<Map<String, dynamic>>();
    final proventos = eventos.where((e) => e['tipo'] == 'Provento').toList();
    final descontos = eventos.where((e) => e['tipo'] == 'Desconto').toList();
    final totalProventos = (folha['totalProventos'] as num).toDouble();
    final totalDescontos = (folha['totalDescontos'] as num).toDouble();
    final liquido = (folha['liquido'] as num).toDouble();
    final pensao = (folha['pensao'] as num?)?.toDouble() ?? 0;
    final resumo = folha['resumo'] as Map<String, dynamic>?;
    final filial = folha['filial'] as Map<String, dynamic>?;

    if (eventos.isEmpty) {
      return Center(
        child: Text('Nenhum evento encontrado pra esse período.',
            style: GoogleFonts.poppins(fontSize: 14, color: AppColors.cinzaTexto)),
      );
    }

    final razao = (filial?['razao_social_filial'] ?? filial?['razao_social_empresa'])?.toString();
    final cnpj = (filial?['cnpj_filial'] ?? filial?['cnpj_empresa'])?.toString();

    return RefreshIndicator(
      onRefresh: _carregar,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [_corContracheque, Color(0xFF115E59)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${_mesNome(widget.mes)} de ${widget.ano} · ${widget.nomePeriodo}',
                    style: GoogleFonts.poppins(
                        fontSize: 12, color: Colors.white.withOpacity(0.8))),
                if (razao != null) ...[
                  const SizedBox(height: 2),
                  Text(cnpj != null ? '$razao · CNPJ $cnpj' : razao,
                      style: GoogleFonts.poppins(
                          fontSize: 10.5, color: Colors.white.withOpacity(0.65))),
                ],
                const SizedBox(height: 8),
                Text('Líquido a receber',
                    style: GoogleFonts.poppins(
                        fontSize: 12, color: Colors.white.withOpacity(0.8))),
                Text(_moeda(liquido),
                    style: GoogleFonts.poppins(
                        fontSize: 30, fontWeight: FontWeight.w800, color: Colors.white)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              onPressed: _exportando ? null : _exportarPdf,
              icon: _exportando
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: _corContracheque))
                  : const Icon(Icons.picture_as_pdf_outlined, size: 18),
              label: Text('Exportar PDF', style: GoogleFonts.poppins(fontSize: 13)),
              style: OutlinedButton.styleFrom(
                foregroundColor: _corContracheque,
                side: const BorderSide(color: _corContracheque),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: _cardResumo('Total de proventos', totalProventos, AppColors.sucesso),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _cardResumo('Total de descontos', totalDescontos, AppColors.erro),
            ),
          ]),
          const SizedBox(height: 24),
          if (proventos.isNotEmpty) ...[
            Text('Proventos',
                style: GoogleFonts.poppins(
                    fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.dark)),
            const SizedBox(height: 8),
            ...proventos.map((e) => _linhaEvento(e, AppColors.sucesso)),
            const SizedBox(height: 20),
          ],
          if (descontos.isNotEmpty) ...[
            Text('Descontos',
                style: GoogleFonts.poppins(
                    fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.dark)),
            const SizedBox(height: 8),
            ...descontos.map((e) => _linhaEvento(e, AppColors.erro)),
          ],
          if (resumo != null) ...[
            const SizedBox(height: 24),
            _bases(resumo, pensao),
          ],
        ],
      ),
    );
  }

  String _mesNome(int mes) => const [
        'Janeiro', 'Fevereiro', 'Março', 'Abril', 'Maio', 'Junho',
        'Julho', 'Agosto', 'Setembro', 'Outubro', 'Novembro', 'Dezembro',
      ][mes - 1];

  Widget _cardResumo(String titulo, double valor, Color cor) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(titulo,
              style: GoogleFonts.poppins(fontSize: 11, color: AppColors.cinzaTexto)),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(_moeda(valor),
                style: GoogleFonts.poppins(
                    fontSize: 16, fontWeight: FontWeight.w700, color: cor)),
          ),
        ],
      ),
    );
  }

  /// Um evento: descrição com código e referência embaixo, e o valor.
  Widget _linhaEvento(Map<String, dynamic> e, Color cor) {
    final ref = (e['referencia'] as num?)?.toDouble();
    final detalhe = [
      'Cód. ${e['codigo']}',
      if (ref != null && ref != 0) 'Ref. ${formatarValorFolha(ref)}',
    ].join(' · ');
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(e['descricao'] as String? ?? '',
                  style: GoogleFonts.poppins(
                      fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.dark)),
              Text(detalhe,
                  style: GoogleFonts.poppins(fontSize: 10.5, color: AppColors.cinzaTexto)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(_moeda((e['valor'] as num)),
            style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w700, color: cor)),
      ]),
    );
  }

  /// Bases de cálculo e FGTS do mês (só aparecem quando o mês foi buscado com
  /// a consulta atualizada).
  Widget _bases(Map<String, dynamic> resumo, double pensao) {
    final itens = <(String, double)>[
      ('Base para FGTS', ((resumo['base_fgts'] ?? 0) as num).toDouble()),
      ('FGTS do mês', ((resumo['fgts_mes'] ?? 0) as num).toDouble()),
      ('Base de cálculo IRRF (bruta)', ((resumo['base_irrf'] ?? 0) as num).toDouble()),
      ('Salário de contribuição INSS', ((resumo['base_inss'] ?? 0) as num).toDouble()),
      if (pensao > 0) ('Pensão alimentícia', pensao),
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Bases e encargos',
              style: GoogleFonts.poppins(
                  fontSize: 13.5, fontWeight: FontWeight.w700, color: AppColors.dark)),
          const SizedBox(height: 10),
          for (final it in itens)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                Expanded(
                  child: Text(it.$1,
                      style: GoogleFonts.poppins(fontSize: 12.5, color: AppColors.cinzaTexto)),
                ),
                Text(_moeda(it.$2),
                    style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w700)),
              ]),
            ),
        ],
      ),
    );
  }
}
