import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/app_theme.dart';
import '../../models/colaborador_model.dart';
import '../../services/api_service.dart';

/// Treinamento & Desenvolvimento: banner, "Solicitar acesso" à UniPole, "Acessar UniPole" e a faixa de baixo.
/// Link e imagens vêm da Configuração do módulo no painel.
class TreinamentoScreen extends StatefulWidget {
  const TreinamentoScreen({super.key});

  @override
  State<TreinamentoScreen> createState() => _TreinamentoScreenState();
}

class _TreinamentoScreenState extends State<TreinamentoScreen> {
  final _api = ApiService();
  bool _carregando = true;
  Map<String, dynamic> _cfg = {};
  Map<String, dynamic>? _ultima;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final cfg = await _api.tdConfig();
      Map<String, dynamic>? ultima;
      final colab = _api.colaboradorAtual;
      if (colab != null) {
        final l = await _api.tdMinhasSolicitacoes(colab.id);
        ultima = l.cast<Map<String, dynamic>?>().firstWhere((s) => s!['status'] != 'cancelado', orElse: () => null);
      }
      if (!mounted) return;
      setState(() {
        _cfg = cfg;
        _ultima = ultima;
        _carregando = false;
      });
    } catch (_) {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _abrirSolicitacao() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const TdSolicitarAcessoScreen()));
    _carregar();
  }

  Future<void> _acessar() async {
    final link = '${_cfg['link_plataforma'] ?? ''}'.trim();
    if (link.isEmpty) return;
    final uri = Uri.tryParse(link.startsWith('http') ? link : 'https://$link');
    final ok = uri != null && await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Text('Não foi possível abrir a plataforma.'),
        backgroundColor: AppColors.erro,
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  Widget _imagem(String? url) {
    if (url == null || url.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Image.network(url, width: double.infinity, fit: BoxFit.fitWidth, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
      ),
    );
  }

  Widget _botao({
    required IconData icon,
    required String titulo,
    required String texto,
    required VoidCallback? onTap,
    Widget? selo,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: onTap == null ? .55 : 1,
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(color: AppColors.laranja.withOpacity(.12), shape: BoxShape.circle),
              child: Icon(icon, size: 26, color: AppColors.laranja),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titulo, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.dark)),
                const SizedBox(height: 3),
                Text(texto, style: const TextStyle(fontSize: 12.5, color: AppColors.cinzaTexto)),
                if (selo != null) ...[const SizedBox(height: 8), selo],
              ]),
            ),
            const Icon(Icons.chevron_right, color: AppColors.cinzaTexto),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final temLink = '${_cfg['link_plataforma'] ?? ''}'.trim().isNotEmpty;
    final st = _ultima?['status'];
    final seloTxt = switch (st) {
      'solicitado' => 'Solicitação enviada · aguardando o T&D',
      'em_andamento' => 'Em andamento · criando seu acesso',
      'acesso_criado' => 'Acesso criado · toque para ver',
      _ => null,
    };
    final seloCor = st == 'acesso_criado' ? AppColors.sucesso : AppColors.laranja;
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FC),
      appBar: AppBar(
        backgroundColor: AppColors.laranja,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text('Treinamento & Desenvolvimento', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.white)),
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator(color: AppColors.laranja))
          : RefreshIndicator(
              onRefresh: _carregar,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  _imagem(_cfg['banner_url'] as String?),
                  _botao(
                    icon: Icons.person_add_alt_1_outlined,
                    titulo: 'Solicitar acesso',
                    texto: 'Ainda não tem cadastro na UniPole? Solicite seu acesso e comece a aprender.',
                    onTap: _abrirSolicitacao,
                    selo: seloTxt == null
                        ? null
                        : Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(color: seloCor.withOpacity(.12), borderRadius: BorderRadius.circular(20)),
                            child: Text(seloTxt, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: seloCor)),
                          ),
                  ),
                  _botao(
                    icon: Icons.open_in_new_rounded,
                    titulo: 'Acessar UniPole',
                    texto: temLink
                        ? 'Já possui acesso? Entre na plataforma e continue sua jornada de desenvolvimento.'
                        : 'O link da plataforma ainda não foi configurado.',
                    onTap: temLink ? _acessar : null,
                  ),
                  const SizedBox(height: 4),
                  _imagem(_cfg['rodape_url'] as String?),
                ],
              ),
            ),
    );
  }
}

/// Pedido de acesso à UniPole (dados do cadastro + o que a pessoa quer desenvolver) e o andamento depois de enviado.
class TdSolicitarAcessoScreen extends StatefulWidget {
  const TdSolicitarAcessoScreen({super.key});

  @override
  State<TdSolicitarAcessoScreen> createState() => _TdSolicitarAcessoScreenState();
}

class _TdSolicitarAcessoScreenState extends State<TdSolicitarAcessoScreen> {
  final _api = ApiService();
  final _interesseCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _telefoneCtrl = TextEditingController();
  String _cpf = '';
  String _emailOriginal = '';
  String _telefoneOriginal = '';
  bool _carregando = true;
  bool _enviando = false;
  String? _erro;
  ColaboradorModel? _colab;
  String _unidade = '—';
  List<Map<String, dynamic>> _minhas = [];

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _interesseCtrl.dispose();
    _emailCtrl.dispose();
    _telefoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _carregar() async {
    try {
      final colab = _api.colaboradorAtual;
      if (colab == null) {
        setState(() {
          _erro = 'Seu cadastro não foi encontrado.';
          _carregando = false;
        });
        return;
      }
      final r = await Future.wait([_api.tdUnidadeDe(colab), _api.tdMinhasSolicitacoes(colab.id)]);
      final contato = await _api.tdMeuContato();
      if (!mounted) return;
      if (_emailCtrl.text.isEmpty && _telefoneCtrl.text.isEmpty) {
        _emailCtrl.text = contato.email;
        _telefoneCtrl.text = _fmtTelefone(contato.telefone);
      }
      _cpf = contato.cpf;
      _emailOriginal = contato.email;
      _telefoneOriginal = contato.telefone;
      setState(() {
        _colab = colab;
        _unidade = r[0] as String;
        _minhas = r[1] as List<Map<String, dynamic>>;
        _carregando = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _erro = 'Erro ao carregar: $e';
          _carregando = false;
        });
      }
    }
  }

  void _aviso(String msg, {bool erro = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: erro ? AppColors.erro : AppColors.sucesso,
      behavior: SnackBarBehavior.floating,
    ));
  }

  Future<void> _enviar() async {
    final texto = _interesseCtrl.text.trim();
    if (texto.length < 5) {
      _aviso('Conte um pouco do que você quer desenvolver.', erro: true);
      return;
    }
    if (_cpf.replaceAll(RegExp(r'\D'), '').length != 11) {
      _aviso('Seu CPF não está no cadastro. Fale com o RH para atualizar antes de solicitar.', erro: true);
      return;
    }
    final email = _emailCtrl.text.trim();
    final tel = _emailTelSoDigitos(_telefoneCtrl.text);
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      _aviso('Informe um e-mail válido.', erro: true);
      return;
    }
    if (tel.length < 10 || tel.length > 11) {
      _aviso('Informe o telefone com DDD.', erro: true);
      return;
    }
    setState(() => _enviando = true);
    try {
      // Se a pessoa corrigiu e-mail/telefone, guarda no cadastro dela também.
      if (email != _emailOriginal || tel != _telefoneOriginal) {
        await _api.atualizarMeuContato(email: email, telefone: tel);
        _emailOriginal = email;
        _telefoneOriginal = tel;
      }
      await _api.tdSolicitarAcesso(
          colab: _colab!, unidade: _unidade, interesse: texto, cpf: _cpf, email: email, telefone: tel);
      _interesseCtrl.clear();
      _aviso('Solicitação enviada! Acompanhe o andamento por aqui.');
      await _carregar();
    } catch (e) {
      _aviso('Não foi possível enviar: ${e.toString().replaceFirst('Exception: ', '')}', erro: true);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Future<void> _cancelar(int id) async {
    try {
      await _api.tdCancelarSolicitacao(id);
      await _carregar();
    } catch (_) {
      _aviso('Não foi possível cancelar.', erro: true);
    }
  }

  String _emailTelSoDigitos(String s) => s.replaceAll(RegExp(r'\D'), '');

  String _fmtTelefone(String s) {
    final d = _emailTelSoDigitos(s);
    if (d.length == 11) return '(${d.substring(0, 2)}) ${d.substring(2, 7)}-${d.substring(7)}';
    if (d.length == 10) return '(${d.substring(0, 2)}) ${d.substring(2, 6)}-${d.substring(6)}';
    return s;
  }

  String _fmtCpf(String s) {
    final d = _emailTelSoDigitos(s);
    return d.length == 11 ? '${d.substring(0, 3)}.${d.substring(3, 6)}.${d.substring(6, 9)}-${d.substring(9)}' : s;
  }

  String _fmt(dynamic v) {
    final d = DateTime.tryParse('$v')?.toLocal();
    if (d == null) return '';
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  }

  Widget _campo(String rotulo, String valor) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(rotulo, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.cinzaTexto)),
          Text(valor.isEmpty ? '—' : valor, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.dark)),
        ]),
      );

  Widget _passo(String titulo, String? sub, bool feito, bool atual) {
    final cor = feito ? AppColors.sucesso : (atual ? AppColors.laranja : const Color(0xFFCBD5E1));
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(feito ? Icons.check_circle_rounded : (atual ? Icons.timelapse_rounded : Icons.radio_button_unchecked), color: cor, size: 22),
      const SizedBox(width: 10),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titulo,
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: feito || atual ? AppColors.dark : AppColors.cinzaTexto)),
            if (sub != null && sub.isNotEmpty) Text(sub, style: const TextStyle(fontSize: 12.5, color: AppColors.dark)),
          ]),
        ),
      ),
    ]);
  }

  Widget _andamento(Map<String, dynamic> s) {
    final st = '${s['status']}';
    final i = ['solicitado', 'em_andamento', 'acesso_criado'].indexOf(st);
    final info = '${s['acesso_info'] ?? ''}'.trim();
    final obs = '${s['observacao_td'] ?? ''}'.trim();
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE2E8F0))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Sua solicitação · ${_fmt(s['criado_em'])}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text('"${s['interesse']}"', style: const TextStyle(fontSize: 12.5, fontStyle: FontStyle.italic, color: AppColors.cinzaTexto)),
        const SizedBox(height: 16),
        _passo('Solicitação enviada', _fmt(s['criado_em']), true, false),
        _passo('Em andamento', i >= 1 ? 'O T&D está criando seu acesso.' : null, i >= 1, i == 1),
        _passo('Acesso criado', i >= 2 ? (info.isEmpty ? 'Seu acesso foi criado.' : info) : null, i >= 2, false),
        if (obs.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text('Recado do T&D: $obs', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.dark)),
        ],
        if (st == 'solicitado')
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
                onPressed: () => _cancelar((s['id'] as num).toInt()),
                child: const Text('Cancelar solicitação', style: TextStyle(color: AppColors.erro, fontSize: 12.5))),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ativa = _minhas.cast<Map<String, dynamic>?>().firstWhere((s) => s!['status'] != 'cancelado', orElse: () => null);
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FC),
      appBar: AppBar(
        backgroundColor: AppColors.laranja,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text('Solicitar acesso à UniPole', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.white)),
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator(color: AppColors.laranja))
          : _erro != null
              ? Center(child: Text(_erro!, style: const TextStyle(color: AppColors.erro)))
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: ativa != null
                      ? _andamento(ativa)
                      : Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                              color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE2E8F0))),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            const Text('Seus dados', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 12),
                            _campo('Nome', _colab!.nome),
                            _campo('Matrícula', _colab!.matricula),
                            _campo('Setor', _colab!.setor ?? ''),
                            _campo('Unidade', _unidade),
                            _campo('CPF', _fmtCpf(_cpf)),
                            const SizedBox(height: 6),
                            const Text('Contato para criar seu acesso. Pode corrigir: o cadastro também é atualizado.',
                                style: TextStyle(fontSize: 12, color: AppColors.cinzaTexto)),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _emailCtrl,
                              keyboardType: TextInputType.emailAddress,
                              decoration: InputDecoration(
                                labelText: 'E-mail *',
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _telefoneCtrl,
                              keyboardType: TextInputType.phone,
                              decoration: InputDecoration(
                                labelText: 'Telefone com DDD *',
                                hintText: '(98) 91234-5678',
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _interesseCtrl,
                              maxLines: 4,
                              maxLength: 500,
                              decoration: InputDecoration(
                                labelText: 'O que você gostaria de desenvolver? *',
                                hintText: 'Ex.: liderança, Excel avançado, comunicação...',
                                alignLabelWithHint: true,
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton(
                                onPressed: _enviando ? null : _enviar,
                                style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.laranja,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(vertical: 14)),
                                child: _enviando
                                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                    : const Text('Solicitar acesso', style: TextStyle(fontWeight: FontWeight.w600)),
                              ),
                            ),
                          ]),
                        ),
                ),
    );
  }
}
