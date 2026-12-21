import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../core/app_theme.dart';
import '../core/nivel_tempo_casa.dart';
import '../core/nome_foto.dart';
import '../models/colaborador_model.dart';
import '../services/api_service.dart';
import '../services/api_service_perfil.dart';
import '../widgets/avatar_colaborador.dart';
import '../widgets/cracha_virtual_dialog.dart';

class PessoasScreen extends StatefulWidget {
  const PessoasScreen({super.key});

  @override
  State<PessoasScreen> createState() => _PessoasScreenState();
}

class _PessoasScreenState extends State<PessoasScreen> {
  final _api = ApiService();
  final _picker = ImagePicker();
  ColaboradorModel? _supervisor;
  bool _loadingSupervisor = false;
  bool _uploadandoFoto = false;
  late final TextEditingController _apelidoCtrl =
      TextEditingController(text: _api.colaboradorAtual?.apelido ?? '');
  bool _salvandoApelido = false;

  @override
  void dispose() {
    _apelidoCtrl.dispose();
    super.dispose();
  }

  Future<void> _salvarApelido() async {
    setState(() => _salvandoApelido = true);
    try {
      await _api.salvarApelido(_apelidoCtrl.text);
      if (!mounted) return;
      setState(() => _salvandoApelido = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Nome salvo!'),
          backgroundColor: Colors.green,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _salvandoApelido = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Não foi possível salvar o nome.'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    }
  }

  Widget _campoApelido(ColaboradorModel c) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Nome que gosta de ser chamado(a)',
                style: AppTextStyles.corpoCinza),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _apelidoCtrl,
                    maxLength: 30,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      hintText: nomeCurto(c.nome),
                      counterText: '',
                      isDense: true,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                ElevatedButton(
                  onPressed: _salvandoApelido ? null : _salvarApelido,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.laranja,
                    foregroundColor: Colors.white,
                  ),
                  child: _salvandoApelido
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : const Text('Salvar'),
                ),
              ],
            ),
          ],
        ),
      );
  // Hierarquia resolvida (gerente geral, gestor, coordenador...). Quando
  // existe, substitui o "Supervisor" legado (supervisor_id).
  List<Map<String, String>> _hierarquia = [];

  static const _rotulosNivel = {
    'gerente_geral': 'Gerente Geral',
    'gestor': 'Gestor',
    'coordenador': 'Coordenador',
    'supervisor': 'Supervisor',
    'encarregado': 'Encarregado',
    'lider': 'Líder',
  };

  static String _rotuloNivel(String nivel) =>
      _rotulosNivel[nivel] ??
      nivel
          .split('_')
          .map((p) => p.isEmpty ? p : p[0].toUpperCase() + p.substring(1))
          .join(' ');

  String? _jornada;

  @override
  void initState() {
    super.initState();
    final idColab = _api.colaboradorAtual?.id;
    if (idColab != null) {
      // Jornada vem do RM e muda sem sair/entrar: relê ao abrir o perfil.
      _api.buscarHorarioTrabalho(idColab).then((h) {
        if (mounted) setState(() => _jornada = h);
      }).catchError((_) {});
    }
    _carregarSupervisor();
    _carregarHierarquia();
  }

  Future<void> _carregarHierarquia() async {
    final id = _api.colaboradorAtual?.id;
    if (id == null) return;
    try {
      final h = await _api.buscarHierarquiaDoColaborador(id);
      if (mounted) setState(() => _hierarquia = h);
    } catch (_) {}
  }

  Future<void> _carregarSupervisor() async {
    final supId = _api.colaboradorAtual?.supervisorId;
    if (supId == null) return;
    setState(() => _loadingSupervisor = true);
    final sup = await _api.buscarSupervisor(supId);
    if (mounted)
      setState(() {
        _supervisor = sup;
        _loadingSupervisor = false;
      });
  }

  Future<void> _escolherFoto() async {
    final origem = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.cinzaTextoOp30,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 20),
            Text('Alterar foto de perfil', style: AppTextStyles.tituloMedio),
            const SizedBox(height: 20),
            _opcaoFoto(
              Icons.camera_alt_outlined,
              'Tirar foto',
              () => Navigator.pop(ctx, ImageSource.camera),
            ),
            const SizedBox(height: 12),
            _opcaoFoto(
              Icons.photo_library_outlined,
              'Escolher da galeria',
              () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );

    if (origem == null) return;

    final arquivo = await _picker.pickImage(
      source: origem,
      maxWidth: 800,
      maxHeight: 800,
      imageQuality: 85,
    );
    if (arquivo == null) return;

    final bytes = await arquivo.readAsBytes();

    setState(() => _uploadandoFoto = true);
    final url = await _api.uploadFotoPerfil(bytes);
    if (mounted) {
      setState(() => _uploadandoFoto = false);
      if (url == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Erro ao salvar foto. Tente novamente.',
              style: AppTextStyles.corpoNormal.copyWith(color: Colors.white),
            ),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Widget _opcaoFoto(IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.laranjaOp08,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(icon, color: AppColors.laranja, size: 22),
            const SizedBox(width: 14),
            Text(label, style: AppTextStyles.corpoNormal),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = _api.colaboradorAtual;
    if (c == null) {
      return const Center(child: Text('Sem dados de colaborador.'));
    }

    return Scaffold(
      body: Stack(
        children: [
          ClipRRect(
            borderRadius:
                const BorderRadius.vertical(bottom: Radius.circular(10)),
            child: Image.asset(
              'assets/banner_perfil.png',
              height: 220,
              width: double.infinity,
              fit: BoxFit.cover,
            ),
          ),
          SafeArea(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  // ── Header ──────────────────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Meu Perfil',
                            style: AppTextStyles.tituloGrande.copyWith(
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // ── Card principal ───────────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          const BoxShadow(
                            color: AppColors.pretoOp08,
                            blurRadius: 20,
                            offset: Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          // Avatar + nome + cargo
                          const SizedBox(height: 28),
                          _avatarEditavel(c),
                          const SizedBox(height: 14),
                          Text(
                            c.nome,
                            style: AppTextStyles.tituloMedio.copyWith(
                              fontSize: 17,
                            ),
                            textAlign: TextAlign.center,
                            maxLines: 2,
                          ),
                          if (c.cargo != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                c.cargo!,
                                style: AppTextStyles.corpoCinza,
                              ),
                            ),
                          _seloTempoCasa(c),
                          _campoApelido(c),
                          const SizedBox(height: 16),
                          const Divider(height: 1, color: Color(0xFFF1F5F9)),

                          // Dados em lista
                          _itemInfo(
                            Icons.badge_outlined,
                            'Matrícula',
                            c.matricula,
                          ),
                          if (c.setor != null)
                            _itemInfo(
                              Icons.business_outlined,
                              'Setor',
                              c.setor!,
                            ),
                          if (_jornada != null && _jornada!.trim().isNotEmpty)
                            _itemInfo(Icons.schedule_outlined, 'Jornada',
                                _jornada!.trim()),
                          if (c.dataAdmissaoFormatada != null)
                            _itemInfo(
                              Icons.calendar_today_outlined,
                              'Admissão',
                              c.dataAdmissaoFormatada!,
                            ),
                          if (c.cpf != null)
                            _itemInfo(
                              Icons.fingerprint_outlined,
                              'CPF',
                              _mascaraCpf(c.cpf!),
                            ),

                          // Hierarquia (gerente geral, gestor, coordenador...)
                          for (final h in _hierarquia)
                            _itemInfo(
                              Icons.account_tree_outlined,
                              _rotuloNivel(h['nivel']!),
                              h['nome']!,
                            ),

                          // Supervisor (legado) — só quando não há hierarquia
                          if (_hierarquia.isNotEmpty)
                            const SizedBox.shrink()
                          else if (_loadingSupervisor)
                            const Padding(
                              padding: EdgeInsets.all(12),
                              child: CircularProgressIndicator(
                                color: AppColors.laranja,
                                strokeWidth: 2,
                              ),
                            )
                          else if (_supervisor != null)
                            _itemInfoWidget(
                              Icons.person_outline,
                              'Supervisor',
                              Row(
                                children: [
                                  _avatar(_supervisor!, raio: 12),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _supervisor!.nome,
                                      style: AppTextStyles.corpoMedio,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),

                          const Divider(height: 1, color: Color(0xFFF1F5F9)),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                            child: InkWell(
                              onTap: () {
                                final id = _api.colaboradorAtual?.id;
                                if (id != null) {
                                  abrirCrachaVirtual(context, colaboradorId: id);
                                }
                              },
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppColors.laranjaOp08,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: AppColors.laranjaOp15,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: const Icon(Icons.badge_outlined,
                                          size: 18, color: AppColors.laranja),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text('Crachá virtual',
                                              style: AppTextStyles.corpoMedio),
                                          Text('Veja a frente e o verso do seu crachá',
                                              style: AppTextStyles.corpoMinimo),
                                        ],
                                      ),
                                    ),
                                    const Icon(Icons.chevron_right_rounded,
                                        color: AppColors.laranja, size: 20),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const Divider(height: 1, color: Color(0xFFF1F5F9)),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 20, vertical: 12),
                            child: InkWell(
                              onTap: () => _abrirAlterarSenha(context),
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppColors.laranjaOp08,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: AppColors.laranja.withOpacity(0.15),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: const Icon(Icons.lock_outline_rounded,
                                          size: 18, color: AppColors.laranja),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text('Alterar senha',
                                              style: AppTextStyles.corpoMedio),
                                          Text('Atualize sua senha de acesso',
                                              style: AppTextStyles.corpoMinimo),
                                        ],
                                      ),
                                    ),
                                    const Icon(Icons.chevron_right_rounded,
                                        color: AppColors.laranja, size: 20),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'desenvolvido por ',
                          style: AppTextStyles.corpoMinimo,
                        ),
                        Image.asset('assets/poletech.png', height: 14),
                      ],
                    ),
                  ),
                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _abrirAlterarSenha(BuildContext context) {
    final senhaAtualCtrl = TextEditingController();
    final novaSenhaCtrl = TextEditingController();
    final confirmaSenhaCtrl = TextEditingController();
    bool enviando = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom +
                MediaQuery.of(ctx).padding.bottom,
          ),
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.cinzaTextoOp30,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text('Alterar senha', style: AppTextStyles.tituloMedio),
                const SizedBox(height: 20),
                TextField(
                  controller: senhaAtualCtrl,
                  obscureText: true,
                  style: AppTextStyles.corpoNormal,
                  decoration: const InputDecoration(
                    labelText: 'Senha atual',
                    prefixIcon: Icon(Icons.lock_outline_rounded),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: novaSenhaCtrl,
                  obscureText: true,
                  style: AppTextStyles.corpoNormal,
                  decoration: const InputDecoration(
                    labelText: 'Nova senha',
                    prefixIcon: Icon(Icons.lock_reset_rounded),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: confirmaSenhaCtrl,
                  obscureText: true,
                  style: AppTextStyles.corpoNormal,
                  decoration: const InputDecoration(
                    labelText: 'Confirmar nova senha',
                    prefixIcon: Icon(Icons.lock_reset_rounded),
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: enviando
                        ? null
                        : () async {
                            final atual = senhaAtualCtrl.text.trim();
                            final nova = novaSenhaCtrl.text.trim();
                            final confirma = confirmaSenhaCtrl.text.trim();
                            if (atual.isEmpty || nova.length < 6) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'A nova senha deve ter pelo menos 6 caracteres.',
                                    style: AppTextStyles.corpoNormal
                                        .copyWith(color: Colors.white),
                                  ),
                                  backgroundColor: Colors.red,
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                              return;
                            }
                            if (nova != confirma) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'As senhas não conferem.',
                                    style: AppTextStyles.corpoNormal
                                        .copyWith(color: Colors.white),
                                  ),
                                  backgroundColor: Colors.red,
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                              return;
                            }
                            setModalState(() => enviando = true);
                            final ok = await _api.alterarSenha(
                              senhaAtual: atual,
                              novaSenha: nova,
                            );
                            if (!mounted) return;
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  ok
                                      ? 'Senha alterada com sucesso!'
                                      : 'Senha atual incorreta.',
                                  style: AppTextStyles.corpoNormal
                                      .copyWith(color: Colors.white),
                                ),
                                backgroundColor:
                                    ok ? AppColors.laranja : Colors.red,
                                behavior: SnackBarBehavior.floating,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12)),
                              ),
                            );
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.laranja,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20)),
                    ),
                    child: enviando
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                                color: Colors.white, strokeWidth: 2),
                          )
                        : Text('Salvar', style: AppTextStyles.botaoPrimario),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _avatar(ColaboradorModel c, {double raio = 22}) {
    return FotoClicavel(
      url: c.fotoUrl,
      nome: c.nome,
      child: AvatarColaborador(fotoUrl: c.fotoUrl, nome: c.nome, raio: raio),
    );
  }

  /// Selo de tempo de casa, igual ao do painel web: bronze (5+), prata (10+), ouro (15+), diamante (20+).
  /// Quem tem menos de 5 anos de empresa não mostra selo.
  Widget _seloTempoCasa(ColaboradorModel c) {
    final anos = c.anosDeEmpresa;
    if (anos == null) return const SizedBox.shrink();
    final nivel = NivelTempoCasa.deCategoria(NivelTempoCasa.categoriaDeAnos(anos));
    if (nivel == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: nivel.cor.withOpacity(0.14),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: nivel.cor.withOpacity(0.5)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(nivel.icone, size: 18, color: nivel.cor),
          const SizedBox(width: 6),
          Text('${nivel.label} · $anos anos de casa',
              style: AppTextStyles.corpoMenor.copyWith(color: nivel.cor, fontWeight: FontWeight.w700)),
        ]),
      ),
    );
  }

  Widget _avatarEditavel(ColaboradorModel c) {
    return Stack(
      alignment: Alignment.center,
      children: [
        _uploadandoFoto
            ? Container(
                width: 80,
                height: 80,
                decoration: const BoxDecoration(
                  color: AppColors.laranjaOp15,
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: CircularProgressIndicator(
                    color: AppColors.laranja,
                    strokeWidth: 2,
                  ),
                ),
              )
            : AvatarColaborador(fotoUrl: c.fotoUrl, nome: c.nome, raio: 40),
        Positioned(
          bottom: 0,
          right: 0,
          child: GestureDetector(
            onTap: _uploadandoFoto ? null : _escolherFoto,
            child: Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: AppColors.laranja,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: const Icon(
                Icons.camera_alt_rounded,
                color: Colors.white,
                size: 14,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _itemInfo(IconData icon, String label, String valor) =>
      _itemInfoWidget(
        icon,
        label,
        Text(valor, style: AppTextStyles.corpoMedio),
      );

  Widget _itemInfoWidget(IconData icon, String label, Widget valor) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppColors.laranjaOp08,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 18, color: AppColors.laranja),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: AppTextStyles.corpoMinimo),
              const SizedBox(height: 2),
              valor,
            ],
          ),
        ),
      ],
    ),
  );

  String _iniciais(String nome) {
    final p = nome.trim().split(' ');
    return p.length >= 2
        ? '${p.first[0]}${p.last[0]}'.toUpperCase()
        : nome.isNotEmpty
        ? nome[0].toUpperCase()
        : '?';
  }

  String _mascaraCpf(String cpf) {
    if (cpf.length != 11) return cpf;
    return '${cpf.substring(0, 3)}.${cpf.substring(3, 6)}.${cpf.substring(6, 9)}-${cpf.substring(9)}';
  }
}
