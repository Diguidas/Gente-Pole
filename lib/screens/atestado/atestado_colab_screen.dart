import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/app_theme.dart';
import '../../services/api_service.dart';

const _cor = Color(0xFF0D9488);
const _maxBytes = 8 * 1024 * 1024;

String _fmtData(DateTime? d) => d == null
    ? ''
    : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

/// "Enviar atestado": o colaborador informa o atestado e ele é lançado como pré-atestado no RM
/// (o SESMT acompanha e o DP valida). Mostra também os atestados que a pessoa já enviou.
class AtestadoColabScreen extends StatefulWidget {
  const AtestadoColabScreen({super.key});

  @override
  State<AtestadoColabScreen> createState() => _AtestadoColabScreenState();
}

class _AtestadoColabScreenState extends State<AtestadoColabScreen> {
  final _api = ApiService();
  bool _carregando = true;
  bool _enviando = false;
  bool _novo = false; // formulário aberto (começa na lista, com o botão "Novo atestado")
  int? _colaboradorId;
  List<Map<String, dynamic>> _tipos = [];
  List<Map<String, dynamic>> _motivos = [];
  List<Map<String, dynamic>> _meus = [];
  int _cidsNaBase = 0;

  String? _tipo;
  String? _motivo;
  DateTime? _inicio;
  DateTime? _fim;
  final _diasCtrl = TextEditingController();
  final _cidCtrl = TextEditingController();
  String? _cidCodigo; // escolhido na busca
  String? _cidDescricao;
  List<Map<String, dynamic>> _cidResultados = [];
  bool _buscandoCid = false;
  Timer? _debounce;
  final _medicoCtrl = TextEditingController();
  final _registroCtrl = TextEditingController();
  final _justCtrl = TextEditingController();
  PlatformFile? _arquivo;
  int? _reenviarDe; // atestado recusado que está sendo reenviado (nova imagem)
  String? _reenviarMotivo;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _diasCtrl.dispose();
    _cidCtrl.dispose();
    _medicoCtrl.dispose();
    _registroCtrl.dispose();
    _justCtrl.dispose();
    super.dispose();
  }

  void _aviso(String msg, {bool erro = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: GoogleFonts.poppins(color: Colors.white)),
      backgroundColor: erro ? AppColors.erro : AppColors.sucesso,
      behavior: SnackBarBehavior.floating,
    ));
  }

  Future<void> _carregar() async {
    setState(() => _carregando = true);
    try {
      final colab = _api.colaboradorAtual;
      final r = await Future.wait([
        _api.atestadoCodigos('atestado_tipos', soAtivos: true),
        _api.atestadoCodigos('atestado_motivos', soAtivos: true),
        _api.atestadosListar(limite: 50, colaboradorId: int.tryParse('') ?? -1),
        _api.cidTotal(),
      ]);
      if (!mounted) return;
      setState(() {
        _colaboradorId = colab?.id;
        _tipos = r[0] as List<Map<String, dynamic>>;
        _motivos = r[1] as List<Map<String, dynamic>>;
        _meus = r[2] as List<Map<String, dynamic>>;
        _cidsNaBase = r[3] as int;
        if (_tipos.length == 1) _tipo = '${_tipos.first['codigo']}';
        if (_motivos.length == 1) _motivo = '${_motivos.first['codigo']}';
        _carregando = false;
      });
      // Pergunta ao RM se algum atestado foi recusado/aprovado e recarrega a lista.
      _api.atestadoAtualizarStatus().then((_) => _carregarMeus());
    } catch (e) {
      if (!mounted) return;
      setState(() => _carregando = false);
      _aviso('Não foi possível carregar: $e', erro: true);
    }
  }

  /// Reenviar um atestado recusado: abre o formulário já preenchido; falta só a nova imagem.
  void _iniciarReenvio(Map<String, dynamic> a) {
    setState(() {
      _limparCampos();
      _tipo = '${a['tipo_codigo']}';
      _motivo = '${a['motivo_codigo']}';
      _inicio = DateTime.tryParse('${a['data_inicio']}');
      _fim = DateTime.tryParse('${a['data_fim']}');
      _recalcularDias();
      final cid = '${a['cid'] ?? ''}'.trim();
      if (cid.isNotEmpty) {
        _cidCtrl.text = cid;
        _cidCodigo = cid;
        _cidDescricao = a['cid_descricao'] as String?;
      }
      _medicoCtrl.text = '${a['profissional_nome'] ?? ''}';
      _registroCtrl.text = '${a['profissional_registro'] ?? ''}';
      _justCtrl.text = '${a['justificativa'] ?? ''}'.replaceAll(RegExp(r'\s*\(?Reenvio do protocolo [^)]*\)?\s*$'), '');
      _reenviarDe = (a['id'] as num).toInt();
      _reenviarMotivo = '${a['motivo_recusa'] ?? ''}'.trim();
      _novo = true;
    });
  }

  Future<void> _carregarMeus() async {
    try {
      final l = await _api.atestadosListar(limite: 50, colaboradorId: int.tryParse('${_colaboradorId}') ?? -1);
      if (mounted) setState(() => _meus = l);
    } catch (_) {}
  }

  // ── Datas e dias ───────────────────────────────────────────────────────────
  Future<void> _escolherData(bool inicio) async {
    final hoje = DateTime.now();
    final base = (inicio ? _inicio : _fim) ?? _inicio ?? hoje;
    final d = await showDatePicker(
      context: context,
      initialDate: base,
      firstDate: hoje.subtract(const Duration(days: 180)),
      lastDate: hoje.add(const Duration(days: 60)),
      helpText: inicio ? 'Primeiro dia do atestado' : 'Último dia do atestado',
    );
    if (d == null) return;
    setState(() {
      if (inicio) {
        _inicio = d;
        final n = int.tryParse(_diasCtrl.text);
        if (n != null && n > 0) {
          _fim = d.add(Duration(days: n - 1));
        } else if (_fim != null && _fim!.isBefore(d)) {
          _fim = d;
        }
      } else {
        _fim = d;
      }
      _recalcularDias();
    });
  }

  void _recalcularDias() {
    if (_inicio != null && _fim != null && !_fim!.isBefore(_inicio!)) {
      _diasCtrl.text = '${_fim!.difference(_inicio!).inDays + 1}';
    }
  }

  void _aoMudarDias(String v) {
    final n = int.tryParse(v);
    if (n == null || n < 1 || n > 365 || _inicio == null) return;
    setState(() => _fim = _inicio!.add(Duration(days: n - 1)));
  }

  // ── CID ────────────────────────────────────────────────────────────────────
  void _aoDigitarCid(String v) {
    _cidCodigo = null;
    _cidDescricao = null;
    _debounce?.cancel();
    if (v.trim().length < 2) {
      setState(() => _cidResultados = []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      setState(() => _buscandoCid = true);
      final r = await _api.cidBuscar(v);
      if (!mounted) return;
      setState(() {
        _cidResultados = r;
        _buscandoCid = false;
      });
    });
  }

  void _escolherCid(Map<String, dynamic> c) {
    setState(() {
      _cidCodigo = '${c['codigo']}';
      _cidDescricao = '${c['descricao']}';
      _cidCtrl.text = _cidCodigo!;
      _cidResultados = [];
    });
  }

  // ── Arquivo ────────────────────────────────────────────────────────────────
  Future<void> _escolherArquivo() async {
    final r = await FilePicker.platform.pickFiles(
        type: FileType.custom, allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'], withData: true);
    if (r == null || r.files.isEmpty) return;
    final f = r.files.first;
    if (f.bytes == null) return;
    if (f.size > _maxBytes) {
      _aviso('O arquivo passa de 8 MB. Envie um menor.', erro: true);
      return;
    }
    setState(() => _arquivo = f);
  }

  // ── Envio ──────────────────────────────────────────────────────────────────
  String? get _faltando {
    if (_tipo == null) return 'Escolha o tipo do atestado.';
    if (_motivo == null) return 'Escolha o motivo.';
    if (_inicio == null) return 'Informe o primeiro dia.';
    if (_fim == null) return 'Informe o último dia (ou a quantidade de dias).';
    if (_fim!.isBefore(_inicio!)) return 'O último dia não pode ser antes do primeiro.';
    if (_arquivo == null) return 'Anexe a foto ou o PDF do atestado.';
    return null;
  }

  Future<void> _enviar() async {
    final f = _faltando;
    if (f != null) {
      _aviso(f, erro: true);
      return;
    }
    if (_colaboradorId == null) {
      _aviso('Não consegui identificar o seu cadastro.', erro: true);
      return;
    }
    setState(() => _enviando = true);
    final cid = (_cidCodigo ?? _cidCtrl.text).trim();
    final r = await _api.atestadoEnviar(
      colaboradorId: _colaboradorId!,
      tipo: _tipo!,
      motivo: _motivo!,
      inicio: _inicio!,
      fim: _fim!,
      cid: cid.isEmpty ? null : cid,
      medicoNome: _medicoCtrl.text.trim().isEmpty ? null : _medicoCtrl.text.trim(),
      medicoRegistro: _registroCtrl.text.trim().isEmpty ? null : _registroCtrl.text.trim(),
      justificativa: _justCtrl.text.trim().isEmpty ? null : _justCtrl.text.trim(),
      anexoBytes: _arquivo!.bytes,
      anexoNome: _arquivo!.name,
      reenviarDe: _reenviarDe,
    );
    if (!mounted) return;
    setState(() => _enviando = false);
    if (r['ok'] == true) {
      _aviso('Atestado enviado! Protocolo ${r['codpreatestado'] ?? r['id']}.${r['aviso'] == null ? '' : ' ${r['aviso']}'}');
      _limpar();
      setState(() => _novo = false);
      _carregar();
    } else {
      _aviso('${r['mensagem'] ?? 'Não foi possível enviar.'}', erro: true);
      _carregarMeus(); // o envio com erro também fica registrado, sem apagar o formulário
    }
  }

  void _limpar() {
    setState(_limparCampos);
  }

  void _limparCampos() {
    {
      _reenviarDe = null;
      _reenviarMotivo = null;
      _inicio = null;
      _fim = null;
      _diasCtrl.clear();
      _cidCtrl.clear();
      _cidCodigo = null;
      _cidDescricao = null;
      _cidResultados = [];
      _medicoCtrl.clear();
      _registroCtrl.clear();
      _justCtrl.clear();
      _arquivo = null;
    }
  }

  // ── Visual ─────────────────────────────────────────────────────────────────
  InputDecoration _dec(String label, {String? hint}) => InputDecoration(
        labelText: label,
        hintText: hint,
        isDense: true,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      );

  Widget _secao(String titulo, List<Widget> filhos) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(titulo, style: GoogleFonts.poppins(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppColors.dark)),
          const SizedBox(height: 12),
          ...filhos,
        ]),
      );

  Widget _dropdown(String label, String? valor, List<Map<String, dynamic>> itens, ValueChanged<String?> onChanged) {
    return DropdownButtonFormField<String>(
      value: itens.any((i) => '${i['codigo']}' == valor) ? valor : null,
      isExpanded: true,
      decoration: _dec(label),
      items: [
        for (final i in itens)
          DropdownMenuItem(
            value: '${i['codigo']}',
            child: Text(
                ('${i['descricao_colab'] ?? ''}').trim().isNotEmpty
                    ? '${i['descricao_colab']}'
                    : '${i['descricao_rh'] ?? i['codigo']}',
                style: GoogleFonts.poppins(fontSize: 13)),
          )
      ],
      onChanged: onChanged,
    );
  }

  Widget _botaoData(String rotulo, DateTime? d, VoidCallback onTap) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: InputDecorator(
          decoration: _dec(rotulo),
          child: Row(children: [
            const Icon(Icons.event_rounded, size: 18, color: AppColors.cinzaTexto),
            const SizedBox(width: 8),
            Text(d == null ? 'Escolher' : _fmtData(d),
                style: GoogleFonts.poppins(fontSize: 13, color: d == null ? AppColors.cinzaTexto : AppColors.dark)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FC),
      appBar: AppBar(
        backgroundColor: _cor,
        foregroundColor: Colors.white,
        title: Text('Atestado',
            style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.w700, color: Colors.white)),
        centerTitle: false,
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator(color: _cor))
          : _corpo(),
    );
  }

  Widget _corpo() {
    return RefreshIndicator(
      onRefresh: _carregar,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_novo ? (_reenviarDe != null ? 'Reenviar atestado' : 'Novo atestado') : 'Atestados',
                        style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.dark)),
                    const SizedBox(height: 4),
                    Text(
                        _novo
                            ? 'Informe o atestado e anexe a foto ou o PDF. O SESMT e o DP recebem e validam.'
                            : 'Os atestados que você enviou e a situação de cada um.',
                        style: GoogleFonts.poppins(fontSize: 12.5, color: AppColors.cinzaTexto)),
                  ]),
                if (!_novo) const SizedBox(height: 12),
                if (!_novo)
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    OutlinedButton.icon(
                      onPressed: _carregando ? null : _carregar,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: Text('Atualizar', style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
                      style: OutlinedButton.styleFrom(
                          foregroundColor: _cor,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14)),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton.icon(
                      onPressed: () => setState(() => _novo = true),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: Text('Novo atestado', style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
                      style: ElevatedButton.styleFrom(
                          backgroundColor: _cor,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14)),
                    ),
                  ]),
              ]),
              const SizedBox(height: 18),
              if (_novo) ...[
              if (_reenviarDe != null)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFECACA))),
                  child: Text(
                      'Este atestado foi recusado${(_reenviarMotivo ?? '').isEmpty ? '' : ': "$_reenviarMotivo"'}. '
                      'Os dados abaixo já estão preenchidos: anexe uma nova foto ou PDF (legível, sem cortes) e envie de novo.',
                      style: GoogleFonts.poppins(fontSize: 12.5, color: const Color(0xFF7F1D1D))),
                ),
              _secao('Sobre o atestado', [
                _dropdown('Tipo', _tipo, _tipos, (v) => setState(() => _tipo = v)),
                const SizedBox(height: 12),
                _dropdown('Motivo', _motivo, _motivos, (v) => setState(() => _motivo = v)),
              ]),
              _secao('Período', [
                LayoutBuilder(builder: (_, c) {
                  final largo = c.maxWidth > 560;
                  final w = largo ? (c.maxWidth - 24) / 3 : c.maxWidth;
                  return Wrap(spacing: 12, runSpacing: 12, children: [
                    SizedBox(width: w, child: _botaoData('Primeiro dia', _inicio, () => _escolherData(true))),
                    SizedBox(
                      width: w,
                      child: TextField(
                        controller: _diasCtrl,
                        keyboardType: TextInputType.number,
                        onChanged: _aoMudarDias,
                        style: GoogleFonts.poppins(fontSize: 13),
                        decoration: _dec('Quantos dias', hint: 'Ex.: 3'),
                      ),
                    ),
                    SizedBox(width: w, child: _botaoData('Último dia', _fim, () => _escolherData(false))),
                  ]);
                }),
                const SizedBox(height: 6),
                Text('Preencha o primeiro dia e a quantidade de dias, e o último dia é calculado.',
                    style: GoogleFonts.poppins(fontSize: 11, color: AppColors.cinzaTexto)),
              ]),
              _secao('CID e profissional de saúde', [
                TextField(
                  controller: _cidCtrl,
                  onChanged: _aoDigitarCid,
                  textCapitalization: TextCapitalization.characters,
                  style: GoogleFonts.poppins(fontSize: 13),
                  decoration: _dec('CID (se constar no atestado)',
                          hint: _cidsNaBase > 0 ? 'Digite o código (J11) ou uma palavra (gripe)' : 'Digite o código, ex.: J11.1')
                      .copyWith(
                    suffixIcon: _buscandoCid
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)))
                        : const Icon(Icons.search_rounded),
                  ),
                ),
                if (_cidCodigo != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                          color: _cor.withOpacity(.08),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: _cor.withOpacity(.3))),
                      child: Row(children: [
                        const Icon(Icons.check_circle_rounded, size: 17, color: _cor),
                        const SizedBox(width: 8),
                        Expanded(
                            child: Text('$_cidCodigo — $_cidDescricao',
                                style: GoogleFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w600))),
                      ]),
                    ),
                  ),
                if (_cidResultados.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(top: 6),
                    constraints: const BoxConstraints(maxHeight: 220),
                    decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFE2E8F0))),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: _cidResultados.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final c = _cidResultados[i];
                        return ListTile(
                          dense: true,
                          title: Text('${c['codigo']} — ${c['descricao']}', style: GoogleFonts.poppins(fontSize: 12.5)),
                          onTap: () => _escolherCid(c),
                        );
                      },
                    ),
                  ),
                if (_cidsNaBase == 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('A lista de CIDs ainda não foi carregada: digite o código como está no atestado.',
                        style: GoogleFonts.poppins(fontSize: 11, color: AppColors.cinzaTexto)),
                  ),
                const SizedBox(height: 12),
                TextField(
                    controller: _medicoCtrl,
                    style: GoogleFonts.poppins(fontSize: 13),
                    decoration: _dec('Nome do profissional de saúde')),
                const SizedBox(height: 12),
                TextField(
                    controller: _registroCtrl,
                    style: GoogleFonts.poppins(fontSize: 13),
                    decoration: _dec('Número de registro do profissional', hint: 'Ex.: CRM-CE 12345')),
              ]),
              _secao('Arquivo e observação', [
                OutlinedButton.icon(
                  onPressed: _escolherArquivo,
                  icon: const Icon(Icons.attach_file_rounded, size: 18),
                  label: Text(_arquivo == null ? 'Anexar foto ou PDF do atestado *' : _arquivo!.name,
                      overflow: TextOverflow.ellipsis, style: GoogleFonts.poppins(fontSize: 12.5)),
                ),
                const SizedBox(height: 4),
                Text('Obrigatório. PDF, JPG ou PNG, até 8 MB.',
                    style: GoogleFonts.poppins(
                        fontSize: 11, color: _arquivo == null ? AppColors.erro : AppColors.cinzaTexto)),
                const SizedBox(height: 12),
                TextField(
                  controller: _justCtrl,
                  minLines: 2,
                  maxLines: 4,
                  maxLength: 1000,
                  style: GoogleFonts.poppins(fontSize: 13),
                  decoration: _dec('Justificativa (opcional)'),
                ),
              ]),
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                TextButton(
                  onPressed: _enviando ? null : () => setState(() {
                    _novo = false;
                    _reenviarDe = null;
                    _reenviarMotivo = null;
                  }),
                  child: Text('Cancelar', style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  onPressed: _enviando ? null : _enviar,
                  icon: _enviando
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.send_rounded, size: 18),
                  label: Text(_enviando ? 'Enviando...' : 'Enviar atestado', style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: _cor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14)),
                ),
              ]),
              ] else ...[
                if (_meus.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(28),
                    decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFE2E8F0))),
                    child: Column(children: [
                      const Icon(Icons.medical_services_outlined, size: 36, color: AppColors.cinzaTexto),
                      const SizedBox(height: 10),
                      Text('Você ainda não enviou nenhum atestado.',
                          style: GoogleFonts.poppins(fontSize: 13, color: AppColors.cinzaTexto)),
                    ]),
                  )
                else
                  for (final a in _raizes) _grupoMeu(a),
              ],
            ]),
          ),
        ),
      ),
    );
  }

  String _descCodigo(List<Map<String, dynamic>> lista, String? codigo) {
    final m = lista.where((i) => '${i['codigo']}' == codigo);
    if (m.isEmpty) return '$codigo';
    final d = '${m.first['descricao_colab'] ?? ''}'.trim();
    return d.isNotEmpty ? d : '${m.first['descricao_rh'] ?? codigo}';
  }

  /// Atestados sem "pai" na lista (o mais recente do grupo primeiro). Os reenvios ficam dentro do grupo do recusado.
  List<Map<String, dynamic>> get _raizes {
    final ids = {for (final a in _meus) a['id']};
    final raizes = [
      for (final a in _meus)
        if (a['reenviado_de'] == null || !ids.contains(a['reenviado_de'])) a
    ];
    raizes.sort((x, y) => _ultimoDoGrupo(y).compareTo(_ultimoDoGrupo(x)));
    return raizes;
  }

  String _ultimoDoGrupo(Map<String, dynamic> a) {
    var m = '${a['criado_em']}';
    for (final f in _reenviosDe(a)) {
      final u = _ultimoDoGrupo(f);
      if (u.compareTo(m) > 0) m = u;
    }
    return m;
  }

  List<Map<String, dynamic>> _reenviosDe(Map<String, dynamic> a) {
    final l = [for (final x in _meus) if (x['reenviado_de'] == a['id']) x];
    l.sort((x, y) => '${x['criado_em']}'.compareTo('${y['criado_em']}'));
    return l;
  }

  /// O atestado e, logo abaixo, o(s) reenvio(s) dele (no RM são envios separados; aqui ficam juntos, para controle).
  Widget _grupoMeu(Map<String, dynamic> a) {
    final filhos = _reenviosDe(a);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _cartaoMeu(a),
      for (final f in filhos)
        Padding(
          padding: const EdgeInsets.only(left: 22),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Padding(
              padding: EdgeInsets.only(top: 16, right: 6),
              child: Icon(Icons.subdirectory_arrow_right_rounded, size: 20, color: AppColors.cinzaTexto),
            ),
            Expanded(child: _grupoMeu(f)),
          ]),
        ),
    ]);
  }

  Widget _cartaoMeu(Map<String, dynamic> a) {
    final status = '${a['status']}';
    final recusado = a['rm_status'] == 2;
    final reenviado = a['reenviado_em'] != null;
    // Legenda do RM (STATUS): 0 Pendente de Aprovação · 1 Aprovado · 2 Rejeitado.
    final aprovado = a['rm_status'] == 1;
    final pendente = status == 'enviado' && !recusado && !aprovado;
    final ok = status == 'enviado' && !recusado;
    final erro = status == 'erro';
    final cor = recusado
        ? AppColors.erro
        : aprovado
            ? AppColors.sucesso
            : pendente
                ? const Color(0xFFD97706)
                : (erro ? AppColors.erro : AppColors.cinzaTexto);
    final ini = DateTime.tryParse('${a['data_inicio']}');
    final fim = DateTime.tryParse('${a['data_fim']}');
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(children: [
        Icon(
            recusado
                ? Icons.cancel_rounded
                : aprovado
                    ? Icons.check_circle_rounded
                    : (erro ? Icons.error_rounded : Icons.hourglass_top_rounded),
            color: cor),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${_fmtData(ini)} a ${_fmtData(fim)} · ${a['dias']} dia(s)',
                style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w600)),
            Text('${_descCodigo(_tipos, a['tipo_codigo'] as String?)} · ${_descCodigo(_motivos, a['motivo_codigo'] as String?)}',
                style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.cinzaTexto)),
            if (erro)
              Text('Não foi enviado. Fale com o SESMT ou tente de novo.',
                  style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.erro)),
            if (recusado)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                    'Rejeitado${'${a['motivo_recusa'] ?? ''}'.trim().isEmpty ? '' : ': ${a['motivo_recusa']}'}',
                    style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.erro)),
              ),
            if (a['reenviado_de'] != null)
              Text('Reenvio de um atestado recusado',
                  style: GoogleFonts.poppins(fontSize: 11, color: AppColors.cinzaTexto)),
            if (recusado && !reenviado)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: OutlinedButton.icon(
                  onPressed: () => _iniciarReenvio(a),
                  icon: const Icon(Icons.upload_file_rounded, size: 18),
                  label: Text('Reenviar com nova imagem', style: GoogleFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w600)),
                ),
              ),
          ]),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(recusado ? (reenviado ? 'Rejeitado · reenviado' : 'Rejeitado') : (aprovado ? 'Aprovado' : (pendente ? 'Pendente de aprovação' : (erro ? 'Com erro' : 'Enviando'))),
              style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w700, color: cor)),
          if (ok && a['codpreatestado'] != null)
            Text('Protocolo ${a['codpreatestado']}',
                style: GoogleFonts.poppins(fontSize: 11, color: AppColors.cinzaTexto)),
        ]),
      ]),
    );
  }
}
