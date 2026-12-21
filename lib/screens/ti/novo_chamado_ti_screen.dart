import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/app_theme.dart';
import '../../services/api_service.dart';

const _corTi = Color(0xFFE64A19);

/// E-mail do responsável pra quem "Erro no Gente Pole" abre automaticamente.
const _emailResponsavelErroGentePole = 'guilherme.franklin@polealimentos.com.br';

/// Chave usada no SharedPreferences como fallback rápido pro e-mail do
/// colaborador (o servidor, via [ApiService.buscarUltimoEmailChamadoTI], é
/// a fonte de verdade — sobrevive a limpar o cache/trocar de aparelho).
String _chaveEmailSalvo(String matricula) => 'ti_chamado_email_$matricula';

class NovoChamadoTiScreen extends StatefulWidget {
  final bool erroGentePole;
  const NovoChamadoTiScreen({super.key, this.erroGentePole = false});

  @override
  State<NovoChamadoTiScreen> createState() => _NovoChamadoTiScreenState();
}

class _NovoChamadoTiScreenState extends State<NovoChamadoTiScreen> {
  final _api = ApiService();
  final _formKey = GlobalKey<FormState>();

  final _tituloCtrl = TextEditingController();
  final _descricaoCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();

  String? _tipoSolicitacao;
  String? _departamento;
  String? _nivelUrgencia;
  String? _atribuidoPara; // guarda o id (string) do ti_membro selecionado
  final List<PlatformFile> _anexos = [];
  List<Map<String, dynamic>> _membros = [];
  List<String> _tiposSolicitacao = [];
  List<String> _departamentos = [];
  List<String> _niveisUrgencia = [];

  bool _loading = true;
  bool _enviando = false;
  // Eu sou o responsável fixo deste tipo de chamado (não posso abrir pra mim).
  bool _souOResponsavelPadrao = false;

  @override
  void initState() {
    super.initState();
    _carregarOpcoes();
  }

  @override
  void dispose() {
    _tituloCtrl.dispose();
    _descricaoCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _carregarOpcoes() async {
    setState(() => _loading = true);
    final todosMembros = await _api.listarTiMembros();
    // Ninguém abre chamado para si mesmo: tira a própria pessoa da lista de
    // responsáveis (cruza por colaborador_id ou matrícula do ti_membro).
    final eu = _api.colaboradorAtual;
    bool souEu(Map<String, dynamic> m) =>
        eu != null &&
        (m['colaborador_id']?.toString() == eu.id.toString() ||
            ((m['matricula']?.toString().trim() ?? '').isNotEmpty &&
                m['matricula'].toString().trim() == eu.matricula.trim()));
    final membros = todosMembros.where((m) => !souEu(m)).toList();
    _souOResponsavelPadrao = widget.erroGentePole &&
        todosMembros.any((m) =>
            souEu(m) && m['azure_email'] == _emailResponsavelErroGentePole);
    final tipos = await _api.listarTiChamadoOpcoes('tipo_solicitacao');
    final departamentos = await _api.listarTiChamadoOpcoes('departamento');
    final urgencias = await _api.listarTiChamadoOpcoes('nivel_urgencia');
    final prefs = await SharedPreferences.getInstance();
    String? emailSalvo;
    try {
      emailSalvo = await _api.buscarUltimoEmailChamadoTI();
    } catch (_) {
      emailSalvo = null;
    }
    final matricula = _api.colaboradorAtual?.matricula;
    if (matricula != null) emailSalvo ??= prefs.getString(_chaveEmailSalvo(matricula));
    if (!mounted) return;
    setState(() {
      if (emailSalvo != null && emailSalvo!.isNotEmpty) _emailCtrl.text = emailSalvo!;
      _membros = membros;
      _tiposSolicitacao = tipos.map((o) => o['valor'] as String).toList();
      _departamentos = departamentos.map((o) => o['valor'] as String).toList();
      _niveisUrgencia = urgencias.map((o) => o['valor'] as String).toList();
      if (widget.erroGentePole) {
        final responsavel = _membros.firstWhere(
          (m) => m['azure_email'] == _emailResponsavelErroGentePole,
          orElse: () => const {},
        );
        _atribuidoPara = responsavel['id']?.toString();
        _tipoSolicitacao = 'Suporte Gente Pole';
        _nivelUrgencia = '1 - Crítica';
      }
      _loading = false;
    });
  }

  Future<void> _escolherAnexo() async {
    final resultado =
        await FilePicker.platform.pickFiles(withData: true, allowMultiple: true);
    if (!mounted) return;
    if (resultado != null && resultado.files.isNotEmpty) {
      setState(() => _anexos.addAll(resultado.files.where((f) => f.bytes != null)));
    }
  }

  Future<void> _enviar() async {
    final formValido = _formKey.currentState?.validate() ?? false;
    if (!formValido) return;
    if (_tipoSolicitacao == null) {
      _snack('Selecione o tipo de solicitação.', erro: true);
      return;
    }
    if (_departamento == null) {
      _snack('Selecione seu setor.', erro: true);
      return;
    }
    if (_nivelUrgencia == null) {
      _snack('Selecione o nível de urgência.', erro: true);
      return;
    }
    if (_souOResponsavelPadrao) {
      _snack('Você é o responsável por este tipo de chamado — não dá para abrir um chamado para si mesmo.', erro: true);
      return;
    }
    if (_atribuidoPara == null) {
      _snack('Selecione para quem será o chamado.', erro: true);
      return;
    }

    final membro = _membros.firstWhere((m) => m['id'].toString() == _atribuidoPara);

    setState(() => _enviando = true);
    try {
      await _api.abrirChamadoAzureTI(
        titulo: _tituloCtrl.text,
        descricao: _descricaoCtrl.text,
        tipoSolicitacao: _tipoSolicitacao!,
        departamento: _departamento!,
        nivelUrgencia: _nivelUrgencia!,
        atribuidoPara: membro['azure_email'] as String,
        tiMembroId: membro['id'] as int,
        solicitanteEmail: _emailCtrl.text.trim(),
        anexos: [
          for (final a in _anexos)
            (bytes: Uint8List.fromList(a.bytes!), nome: a.name),
        ],
      );
      final matricula = _api.colaboradorAtual?.matricula;
      if (matricula != null) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_chaveEmailSalvo(matricula), _emailCtrl.text.trim());
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _enviando = false);
      _snack('Não foi possível abrir o chamado: $e', erro: true);
    }
  }

  void _snack(String msg, {bool erro = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: AppTextStyles.corpoBranco),
      backgroundColor: erro ? AppColors.erro : AppColors.sucesso,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
  }

  InputDecoration _decoracao(String hint) => InputDecoration(hintText: hint);

  Widget _label(String texto) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(texto, style: AppTextStyles.corpoMedio.copyWith(fontWeight: FontWeight.w600)),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: _corTi,
        title: Text(widget.erroGentePole ? 'Erro no Gente Pole' : 'Abrir chamado de TI'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _corTi))
          : SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                20,
                20,
                20,
                20 + MediaQuery.of(context).padding.bottom,
              ),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _label('Para quem será'),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      value: _atribuidoPara,
                      onChanged: widget.erroGentePole
                          ? null
                          : (v) => setState(() => _atribuidoPara = v),
                      decoration: _decoracao('Selecione o responsável...'),
                      items: _membros
                          .map((m) => DropdownMenuItem(
                                value: m['id'].toString(),
                                child: Text(m['nome'] as String, overflow: TextOverflow.ellipsis),
                              ))
                          .toList(),
                    ),
                    const SizedBox(height: 18),
                    _label('Seu e-mail'),
                    TextFormField(
                      controller: _emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: _decoracao('Para a TI poder retornar o contato...'),
                      validator: (v) {
                        final email = v?.trim() ?? '';
                        if (email.isEmpty) return 'Informe seu e-mail.';
                        if (!email.contains('@') || !email.contains('.')) return 'E-mail inválido.';
                        return null;
                      },
                    ),
                    const SizedBox(height: 18),
                    _label(widget.erroGentePole ? 'Tela do erro' : 'Título'),
                    TextFormField(
                      controller: _tituloCtrl,
                      decoration: _decoracao(widget.erroGentePole
                          ? 'Em qual tela do app aconteceu o erro?'
                          : 'Resuma o problema em poucas palavras...'),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? (widget.erroGentePole ? 'Informe a tela do erro.' : 'Informe o título.')
                          : null,
                    ),
                    const SizedBox(height: 18),
                    _label('Tipo de solicitação'),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      value: _tipoSolicitacao,
                      onChanged: widget.erroGentePole
                          ? null
                          : (v) => setState(() => _tipoSolicitacao = v),
                      decoration: _decoracao('Selecione...'),
                      items: _tiposSolicitacao.map((v) => DropdownMenuItem(value: v, child: Text(v, overflow: TextOverflow.ellipsis))).toList(),
                    ),
                    const SizedBox(height: 18),
                    _label('Qual seu setor?'),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      value: _departamento,
                      onChanged: (v) => setState(() => _departamento = v),
                      decoration: _decoracao('Selecione...'),
                      items: _departamentos.map((v) => DropdownMenuItem(value: v, child: Text(v, overflow: TextOverflow.ellipsis))).toList(),
                    ),
                    const SizedBox(height: 18),
                    _label('Nível de urgência'),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      value: _nivelUrgencia,
                      onChanged: (v) => setState(() => _nivelUrgencia = v),
                      decoration: _decoracao('Selecione...'),
                      items: _niveisUrgencia.map((v) => DropdownMenuItem(value: v, child: Text(v, overflow: TextOverflow.ellipsis))).toList(),
                    ),
                    const SizedBox(height: 18),
                    _label('Descrição'),
                    TextFormField(
                      controller: _descricaoCtrl,
                      maxLines: 5,
                      decoration: _decoracao('Descreva com o máximo de detalhes possível...'),
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Descreva o problema.' : null,
                    ),
                    const SizedBox(height: 18),
                    _label('Anexos (opcional)'),
                    for (var i = 0; i < _anexos.length; i++)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: AppColors.cinzaClaro,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(children: [
                          const Icon(Icons.attach_file_rounded, size: 18, color: _corTi),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _anexos[i].name,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.corpoNormal.copyWith(color: AppColors.dark),
                            ),
                          ),
                          InkWell(
                            onTap: () => setState(() => _anexos.removeAt(i)),
                            child: const Icon(Icons.close_rounded, size: 16, color: AppColors.cinzaTexto),
                          ),
                        ]),
                      ),
                    InkWell(
                      onTap: _escolherAnexo,
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                        decoration: BoxDecoration(
                          color: AppColors.cinzaClaro,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(children: [
                          const Icon(Icons.add_rounded, size: 18, color: AppColors.cinzaTexto),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _anexos.isEmpty ? 'Anexar print ou foto' : 'Adicionar outro anexo',
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.corpoNormal.copyWith(color: AppColors.cinzaTexto),
                            ),
                          ),
                        ]),
                      ),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _enviando ? null : _enviar,
                        style: ElevatedButton.styleFrom(backgroundColor: _corTi, padding: const EdgeInsets.symmetric(vertical: 16)),
                        child: _enviando
                            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : Text('Abrir chamado', style: AppTextStyles.botaoPrimario),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
