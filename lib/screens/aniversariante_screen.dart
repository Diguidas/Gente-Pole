import 'package:gentepole/core/nome_foto.dart';
import 'package:flutter/material.dart';
import '../core/app_theme.dart';
import '../models/aniversariante_model.dart';
import '../services/api_service.dart';
import '../widgets/avatar_colaborador.dart';

const _douradoResposta = Color(0xFFB8860B);

class AniversariantesScreen extends StatefulWidget {
  const AniversariantesScreen({super.key});

  @override
  State<AniversariantesScreen> createState() => _AniversariantesScreenState();
}

class _AniversariantesScreenState extends State<AniversariantesScreen>
    with SingleTickerProviderStateMixin {
  final _api = ApiService();
  late TabController _tabCtrl;
  late Future<List<AniversarianteModel>> _future;
  late Future<List<Map<String, dynamic>>> _futureMensagens;

  late Future<Map<String, dynamic>?> _futureMensagemEmpresa;

  final Set<int> _jaParabenisei = {};

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
    _future = _api.buscarAniversariantesMes();
    _futureMensagens = _api.buscarMensagensParabens();
    _futureMensagemEmpresa = _api.buscarMensagemEmpresaAniversario(tipo: 'natalicio');
    _carregarJaParabenizados();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _carregarJaParabenizados() async {
    final ids = await _api.buscarParabensEnviadosHoje();
    if (!mounted) return;
    setState(() {
      _jaParabenisei
        ..clear()
        ..addAll(ids);
    });
  }

  void _recarregar() => setState(() {
    _future = _api.buscarAniversariantesMes();
    _futureMensagens = _api.buscarMensagensParabens();
    _futureMensagemEmpresa = _api.buscarMensagemEmpresaAniversario(tipo: 'natalicio');
    _carregarJaParabenizados();
  });

  // ─── Build principal ─────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          ClipRRect(
            borderRadius:
                const BorderRadius.vertical(bottom: Radius.circular(28)),
            child: Image.asset(
              'assets/banner_aniversario.png',
              height: 220,
              width: double.infinity,
              fit: BoxFit.cover,
            ),
          ),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 20,
                  ),
                  child: Row(
                    children: [
                      if (Navigator.canPop(context))
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.arrow_back_ios_new,
                              color: Colors.white, size: 18),
                        ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Aniversariantes',
                              style: AppTextStyles.tituloBranco,
                            ),
                            Text(_mesAtual(), style: AppTextStyles.corpoBranco),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: _recarregar,
                        icon: const Icon(
                          Icons.refresh_rounded,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),

                // TabBar
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: TabBar(
                    controller: _tabCtrl,
                    labelStyle: AppTextStyles.corpoBranco.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    unselectedLabelStyle: AppTextStyles.corpoBranco,
                    // Aba ativa = pílula branca com texto magenta; a inativa fica
                    // em branco pleno com fundo translúcido, bem visível no banner.
                    labelColor: AppColors.magenta,
                    unselectedLabelColor: Colors.white,
                    dividerColor: Colors.transparent,
                    indicatorSize: TabBarIndicatorSize.tab,
                    indicatorPadding: const EdgeInsets.symmetric(vertical: 4),
                    indicator: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    tabs: const [
                      Tab(text: 'Aniversariantes'),
                      Tab(text: 'Mensagens'),
                    ],
                  ),
                ),

                // Conteúdo
                Expanded(
                  child: Container(
                    width: double.infinity,
                    clipBehavior: Clip.antiAlias,
                    decoration: const BoxDecoration(
                      color: Color(0xFFF8F9FC),
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(28),
                      ),
                    ),
                    child: TabBarView(
                      controller: _tabCtrl,
                      children: [
                        _buildAbaAniversariantes(),
                        _buildAbaMensagens(),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── Aba 1: Aniversariantes ──────────────────────────────────────────────────

  Widget _buildAbaAniversariantes() {
    return FutureBuilder<List<AniversarianteModel>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(color: AppColors.magenta),
          );
        }
        if (snap.hasError) return _erroWidget();

        final lista = snap.data ?? [];
        if (lista.isEmpty) return _vazioWidget();

        final hoje = lista.where((a) => a.ehHoje).toList();
        final now = DateTime.now();
        final restante = lista
            .where((a) => !a.ehHoje && a.diaNascimento > now.day)
            .toList();

        // Dentro do FutureBuilder, após montar a lista hoje/restante:
        final meuAniv = _meuAniversario();
        final ehMeuAniversario =
            meuAniv != null &&
            hoje.any((a) => a.colaborador.id == _api.colaboradorAtual?.id);

        final hojeExcluindoEu = hoje
            .where((a) => a.colaborador.id != _api.colaboradorAtual?.id)
            .toList();

        // Agrupa por dia
        final Map<int, List<AniversarianteModel>> porDia = {};
        for (final a in restante) {
          porDia.putIfAbsent(a.diaNascimento, () => []).add(a);
        }
        final diasOrdenados = porDia.keys.toList()..sort();
        final pessoasDoMes = [
          for (final d in diasOrdenados)
            for (final a in porDia[d]!) (dia: d, pessoa: a),
        ];

        return RefreshIndicator(
          color: AppColors.magenta,
          onRefresh: () async => _recarregar(),
          child: CustomScrollView(
            slivers: [
              // ── Banner "meu aniversário" ────────────────────────
              if (ehMeuAniversario)
                SliverToBoxAdapter(
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(16, 24, 16, 0),
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF9B5DE5), Color(0xFFE040A0)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x599B5DE5),
                          blurRadius: 20,
                          offset: Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.cake_outlined, color: Colors.white, size: 40),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Parabéns pelo seu dia,',
                                style: AppTextStyles.corpoBranco.copyWith(
                                  color: const Color(0xD9FFFFFF),
                                ),
                              ),
                              Text(
                                '${_api.colaboradorAtual?.primeiroNome ?? 'Polevalente'}!',
                                style: AppTextStyles.tituloGrande.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Que este novo ciclo seja incrível!',
                                style: AppTextStyles.corpoMenor.copyWith(
                                  color: AppColors.brancoOp80,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              // Depois vem o restante normal (Hoje 🎉, Este mês...)
              // Hoje
              if (hojeExcluindoEu.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
                    child: Text('Hoje', style: AppTextStyles.labelSecao),
                  ),
                ),
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (ctx, i) => _cardHoje(hojeExcluindoEu[i]),
                    childCount: hojeExcluindoEu.length,
                  ),
                ),
              ],

              // Este mês — um card por aniversariante, em ordem de dia
              if (diasOrdenados.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
                    child: Text('Este mês', style: AppTextStyles.labelSecao),
                  ),
                ),
                SliverList(
                  delegate: SliverChildBuilderDelegate((ctx, i) {
                    final par = pessoasDoMes[i];
                    return _cardAniversarioMes(par.dia, par.pessoa);
                  }, childCount: pessoasDoMes.length),
                ),
              ],

              const SliverToBoxAdapter(child: SizedBox(height: 32)),
            ],
          ),
        );
      },
    );
  }

  // ─── Aba 2: Mensagens ────────────────────────────────────────────────────────

  /// Por quantos meses depois do aniversário os recados continuam na aba Mensagens (a Home mostra só no dia).
  static const int _mesesRecadosAniversario = 3;

  /// Data (sem hora) do aniversário mais recente: o de hoje, o deste ano que já passou, ou o do ano passado.
  DateTime? _ultimoAniversario() {
    final aniv = _meuAniversario();
    if (aniv == null || aniv.dia == 0 || aniv.mes == 0) return null;
    final agora = DateTime.now();
    final hoje = DateTime(agora.year, agora.month, agora.day);
    var d = DateTime(agora.year, aniv.mes, aniv.dia);
    if (d.isAfter(hoje)) d = DateTime(agora.year - 1, aniv.mes, aniv.dia);
    return d;
  }

  Widget _buildAbaMensagens() {
    final ultimo = _ultimoAniversario();
    final agora = DateTime.now();
    final hoje = DateTime(agora.year, agora.month, agora.day);
    final ehAniversarioHoje = ultimo != null && ultimo == hoje;
    final fimJanela = ultimo == null
        ? null
        : DateTime(ultimo.year, ultimo.month + _mesesRecadosAniversario, ultimo.day);
    final dentroDaJanela = ultimo != null && !hoje.isAfter(fimJanela!);

    if (!dentroDaJanela) return _buildAguardarSeuDia();
    final desde = ultimo;

    return RefreshIndicator(
      color: AppColors.magenta,
      onRefresh: () async => setState(() {
        _futureMensagens = _api.buscarMensagensParabens();
        _futureMensagemEmpresa = _api.buscarMensagemEmpresaAniversario(tipo: 'natalicio');
      }),
      child: FutureBuilder<List<dynamic>>(
        future: Future.wait([_futureMensagemEmpresa, _futureMensagens]),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: AppColors.magenta),
            );
          }

          final msgEmpresa = snap.data?[0] as Map<String, dynamic>?;
          final todasMensagens =
              (snap.data?[1] as List<Map<String, dynamic>>?) ?? [];
          final mensagens = todasMensagens.where((m) {
            final d = DateTime.tryParse('${m['criado_em']}')?.toLocal();
            return d != null && !d.isBefore(desde);
          }).toList();
          final nome = _api.colaboradorAtual?.primeiroNome ?? '';

          return CustomScrollView(
            slivers: [
              // ── Card Gente & Cultura sempre no topo ───────────────────────
              if (msgEmpresa != null && ehAniversarioHoje)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                    child: _cardEmpresa(msgEmpresa, nome),
                  ),
                ),

              // ── Seção mensagens dos colegas ───────────────────────────────
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
                  child: Text(
                    ehAniversarioHoje
                        ? 'Os Polevalentes desejam:'
                        : 'Recados do seu aniversário (${desde.day.toString().padLeft(2, '0')}/${desde.month.toString().padLeft(2, '0')}):',
                    style: AppTextStyles.labelSecao,  
                  ),
                ),
              ),

              if (mensagens.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 16,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.magentaOp15,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.magentaOp18),
                      ),
                      child: Text(
                        ehAniversarioHoje
                            ? 'As mensagens dos seus colegas aparecerão aqui ao longo do dia.'
                            : 'Você não recebeu recados no seu último aniversário.',
                        textAlign: TextAlign.center,
                        style: AppTextStyles.corpoMenor.copyWith(
                          color: AppColors.magenta,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (ctx, i) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _cardMensagem(mensagens[i]),
                      ),
                      childCount: mensagens.length,
                    ),
                  ),
                ),

              const SliverToBoxAdapter(child: SizedBox(height: 32)),
            ],
          );
        },
      ),
    );
  }

  Widget _cardEmpresa(Map<String, dynamic> msgEmpresa, String nome) {
    final titulo =
        (msgEmpresa['titulo'] as String? ?? '').replaceAll('{nome}', nome);
    final corpo = (msgEmpresa['corpo'] as String? ?? '').replaceAll('{nome}', nome);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4EC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.laranja.withOpacity(0.35)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x10E65C00),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.laranja.withOpacity(0.15),
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: Icon(Icons.favorite, color: AppColors.laranja, size: 18),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titulo,
                      style: AppTextStyles.tituloMedio.copyWith(
                        fontSize: 15,
                        color: AppColors.laranja,
                      ),
                    ),
                    Text('Gente & Cultura', style: AppTextStyles.corpoMinimo),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            corpo,
            style: AppTextStyles.corpoNormal.copyWith(
              height: 1.55,
              color: const Color(0xFF4A3728),
            ),
          ),
        ],
      ),
    );
  }

  Widget _cardMensagem(Map<String, dynamic> msg) {
    final remetente = msg['remetente_nome'] as String? ?? 'Colega';
    final setor = msg['remetente_setor'] as String?;
    final fotoUrl = msg['remetente_foto_url'] as String?;
    final texto = msg['mensagem'] as String? ?? '';
    final criadoEm = msg['criado_em'] as String? ?? '';
    final resposta = msg['resposta'] as String?;
    final hora = criadoEm.length >= 16 ? criadoEm.substring(11, 16) : '';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FotoClicavel(
            url: fotoUrl,
            nome: remetente,
            child: AvatarColaborador(fotoUrl: fotoUrl, nome: remetente, raio: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        remetente,
                        style: AppTextStyles.corpoMedio,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (hora.isNotEmpty)
                      Text(hora, style: AppTextStyles.corpoMinimo),
                  ],
                ),
                if (setor != null)
                  Text(setor, style: AppTextStyles.corpoMinimo),
                const SizedBox(height: 6),
                Text(
                  texto,
                  style: AppTextStyles.corpoCinza.copyWith(
                    color: AppColors.dark,
                    height: 1.4,
                  ),
                ),
                if (resposta != null && resposta.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _douradoResposta.withOpacity(.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _douradoResposta.withOpacity(.3)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Sua resposta',
                            style: AppTextStyles.corpoMinimo.copyWith(
                                fontWeight: FontWeight.w700, color: _douradoResposta)),
                        const SizedBox(height: 4),
                        Text(resposta,
                            style: AppTextStyles.corpoCinza.copyWith(color: AppColors.dark, height: 1.4)),
                      ],
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => _abrirModalResposta(msg),
                      icon: const Icon(Icons.reply_rounded, size: 15),
                      label: const Text('Responder', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      style: TextButton.styleFrom(
                        foregroundColor: _douradoResposta,
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── "Aguarde seu dia" (não é aniversário) ───────────────────────────────────

  Widget _buildAguardarSeuDia() {
    final colaborador = _api.colaboradorAtual;
    final aniv = _meuAniversario();
    final dia = aniv?.dia;
    final mes = aniv?.mes;

    String dataFormatada = '';
    if (dia != null && mes != null) {
      const meses = [
        '',
        'janeiro',
        'fevereiro',
        'março',
        'abril',
        'maio',
        'junho',
        'julho',
        'agosto',
        'setembro',
        'outubro',
        'novembro',
        'dezembro',
      ];
      dataFormatada = '$dia de ${meses[mes]}';
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: const BoxDecoration(
                color: AppColors.magentaOp15,
                shape: BoxShape.circle,
              ),
              child: const Center(
                child: Icon(Icons.card_giftcard_outlined, color: AppColors.magenta, size: 36),
              ),
            ),
            const SizedBox(height: 20),
            Text('Aguarde seu dia!', style: AppTextStyles.tituloMedio),
            const SizedBox(height: 8),
            Text(
              dataFormatada.isNotEmpty
                  ? 'Seu aniversário é dia $dataFormatada.\nQuando chegar, você verá as mensagens aqui!'
                  : 'No seu aniversário, as mensagens dos seus colegas aparecerão aqui.',
              textAlign: TextAlign.center,
              style: AppTextStyles.corpoCinza.copyWith(height: 1.5),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Card destaque hoje ──────────────────────────────────────────────────────

  Widget _cardHoje(AniversarianteModel a) {
    final jaParabenisei = _jaParabenisei.contains(a.colaborador.id);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.laranja.withOpacity(0.35), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: AppColors.laranja.withOpacity(0.12),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _avatar(a.colaborador, raio: 30, fonteGrande: true),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Nome e setor completos: sem corte, quebram em quantas
                      // linhas precisar.
                      Text(
                        a.colaborador.nome,
                        style: AppTextStyles.tituloPequeno.copyWith(
                          color: AppColors.dark,
                        ),
                      ),
                      if (a.colaborador.setor != null &&
                          a.colaborador.setor!.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          a.colaborador.setor!,
                          style: AppTextStyles.corpoMenor.copyWith(
                            color: AppColors.cinzaTexto,
                          ),
                        ),
                      ],
                      const SizedBox(height: 6),
                      Text(
                        'Hoje é dia de celebrar!',
                        style: AppTextStyles.corpoMenor.copyWith(
                          color: AppColors.laranja,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                      if (a.totalParabens > 0)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            '${a.totalParabens} parabéns recebidos',
                            style: AppTextStyles.corpoMinimo.copyWith(
                              color: AppColors.cinzaTexto,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            GestureDetector(
              onTap: jaParabenisei ? null : () => _abrirModalParabens(a),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: jaParabenisei
                      ? AppColors.laranja.withOpacity(0.08)
                      : AppColors.laranja,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  jaParabenisei ? 'Enviado' : 'Parabenizar',
                  style: AppTextStyles.corpoMenor.copyWith(
                    fontWeight: FontWeight.w700,
                    color: jaParabenisei ? AppColors.cinzaTexto : Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Aniversariante do mês (um card por pessoa) ─────────────────────────────

  Widget _cardAniversarioMes(int dia, AniversarianteModel a) {
    final setor = a.colaborador.setor;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Data do aniversário: deixa claro que o número é o dia.
          Container(
            width: 48,
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.magentaOp15,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  dia.toString().padLeft(2, '0'),
                  style: AppTextStyles.tituloMedio.copyWith(
                    color: AppColors.magenta,
                    height: 1.1,
                  ),
                ),
                Text(
                  'dia',
                  style: AppTextStyles.corpoMinimo.copyWith(
                    color: AppColors.magenta,
                    height: 1.1,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          _avatar(a.colaborador, raio: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  a.colaborador.nome,
                  style: AppTextStyles.corpoNormal.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (setor != null && setor.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(setor, style: AppTextStyles.corpoMenor),
                ],
              ],
            ),
          ),
          // Sem botão parabenizar — pessoa ainda não está aniversariando
        ],
      ),
    );
  }

  // ─── Modal de parabéns ───────────────────────────────────────────────────────

  void _abrirModalParabens(AniversarianteModel a) {
    final controller = TextEditingController(
      text:
          'Feliz aniversário, ${a.colaborador.primeiroNome}! Que seu dia seja incrível!',
    );

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _ModalParabens(
        aniversariante: a,
        controller: controller,
        onEnviar: (mensagem) async {
          final ok = await _api.enviarParabens(
            destinatarioId: a.colaborador.id,
            mensagem: mensagem,
          );
          if (!mounted) return;
          if (ok) {
            setState(() => _jaParabenisei.add(a.colaborador.id));
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Parabéns enviado para ${a.colaborador.primeiroNome}!',
                  style: AppTextStyles.corpoNormal.copyWith(
                    color: Colors.white,
                  ),
                ),
                backgroundColor: AppColors.magenta,
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            );
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Erro ao enviar. Tente novamente.',
                  style: AppTextStyles.corpoNormal.copyWith(
                    color: Colors.white,
                  ),
                ),
                backgroundColor: Colors.red,
                behavior: SnackBarBehavior.floating,
              ),
            );
          }
        },
      ),
    );
  }

  // ─── Modal de resposta aos parabéns ─────────────────────────────────────────

  void _abrirModalResposta(Map<String, dynamic> msg) {
    final remetenteNome = msg['remetente_nome'] as String? ?? 'Colega';
    final controller = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ModalResposta(
        remetenteNome: remetenteNome,
        controller: controller,
        onEnviar: (resposta) async {
          final ok = await _api.responderParabens(
            parabensId: msg['id'] as int,
            resposta: resposta,
            remetenteId: msg['remetente_id'] as int,
            remetenteNome: remetenteNome,
          );
          if (!mounted) return;
          if (ok) {
            setState(() {
              _futureMensagens = _api.buscarMensagensParabens();
            });
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Resposta enviada para $remetenteNome!',
                    style: AppTextStyles.corpoNormal.copyWith(color: Colors.white)),
                backgroundColor: _douradoResposta,
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            );
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Erro ao responder. Tente novamente.',
                    style: AppTextStyles.corpoNormal.copyWith(color: Colors.white)),
                backgroundColor: Colors.red,
                behavior: SnackBarBehavior.floating,
              ),
            );
          }
        },
      ),
    );
  }

  // ─── Helpers ────────────────────────────────────────────────────────────────

  Widget _avatar(colaborador, {double raio = 22, bool fonteGrande = false}) {
    return FotoClicavel(
      url: colaborador.fotoUrl,
      nome: colaborador.nome,
      child: AvatarColaborador(
        fotoUrl: colaborador.fotoUrl,
        nome: colaborador.nome,
        raio: raio,
      ),
    );
  }

  // Helper no _AniversariantesScreenState:
  ({int dia, int mes})? _meuAniversario() {
    final data = _api.colaboradorAtual?.dataNascimento;
    if (data == null) return null;
    final partes = data.split('-');
    if (partes.length < 3) return null;
    return (
      dia: int.tryParse(partes[2]) ?? 0,
      mes: int.tryParse(partes[1]) ?? 0,
    );
  }

  String _iniciais(String nome) {
    final p = nome.trim().split(' ');
    return p.length >= 2
        ? '${p.first[0]}${p.last[0]}'.toUpperCase()
        : nome.isNotEmpty
        ? nome[0].toUpperCase()
        : '?';
  }

  String _mesAtual() {
    const meses = [
      '',
      'Janeiro',
      'Fevereiro',
      'Março',
      'Abril',
      'Maio',
      'Junho',
      'Julho',
      'Agosto',
      'Setembro',
      'Outubro',
      'Novembro',
      'Dezembro',
    ];
    final now = DateTime.now();
    return '${meses[now.month]} ${now.year}';
  }

  Widget _erroWidget() => Center(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(
          Icons.error_outline_rounded,
          color: AppColors.cinzaTexto,
          size: 48,
        ),
        const SizedBox(height: 12),
        Text('Erro ao carregar', style: AppTextStyles.corpoCinza),
        TextButton(
          onPressed: _recarregar,
          child: const Text('Tentar novamente'),
        ),
      ],
    ),
  );

  Widget _vazioWidget() => Center(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.cake_outlined, color: Color(0xFFCBD5E1), size: 48),
        const SizedBox(height: 12),
        Text('Nenhum aniversariante este mês', style: AppTextStyles.corpoCinza),
      ],
    ),
  );
}

// ─── Modal de parabéns ────────────────────────────────────────────────────────

class _ModalParabens extends StatefulWidget {
  final AniversarianteModel aniversariante;
  final TextEditingController controller;
  final Future<void> Function(String mensagem) onEnviar;

  const _ModalParabens({
    required this.aniversariante,
    required this.controller,
    required this.onEnviar,
  });

  @override
  State<_ModalParabens> createState() => _ModalParabensState();
}

class _ModalParabensState extends State<_ModalParabens> {
  bool _enviando = false;

  static const _sugestoes = [
    'Feliz aniversário! Muitas felicidades!',
    'Parabéns! Que venham muitas conquistas!',
    'Feliz aniversário! Que seu dia seja especial!',
    'Mais um ano de vida e conquistas. Parabéns!',
  ];

  @override
  Widget build(BuildContext context) {
    final a = widget.aniversariante;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom +
            MediaQuery.of(context).padding.bottom,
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
            Row(
              children: [
                FotoClicavel(
                  url: a.colaborador.fotoUrl,
                  nome: a.colaborador.nome,
                  child: AvatarColaborador(
                    fotoUrl: a.colaborador.fotoUrl,
                    nome: a.colaborador.nome,
                    raio: 26,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Parabenizar ${a.colaborador.primeiroNome}',
                        style: AppTextStyles.tituloMedio.copyWith(fontSize: 17),
                      ),
                      if (a.colaborador.setor != null)
                        Text(
                          a.colaborador.setor!,
                          style: AppTextStyles.corpoMenor,
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              'Sugestões',
              style: AppTextStyles.corpoMenor.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _sugestoes.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (ctx, i) => GestureDetector(
                  onTap: () =>
                      setState(() => widget.controller.text = _sugestoes[i]),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.magentaOp15,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.magentaOp18),
                    ),
                    child: Text(
                      _sugestoes[i],
                      style: AppTextStyles.corpoMenor.copyWith(
                        color: AppColors.magenta,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: widget.controller,
              maxLines: 3,
              maxLength: 280,
              style: AppTextStyles.corpoNormal,
              decoration: InputDecoration(
                hintText: 'Escreva sua mensagem...',
                hintStyle: AppTextStyles.corpoCinza,
                filled: true,
                fillColor: AppColors.cinzaClaro,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.all(16),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: _enviando
                    ? null
                    : () async {
                        final msg = widget.controller.text.trim();
                        if (msg.isEmpty) return;
                        setState(() => _enviando = true);
                        await widget.onEnviar(msg);
                        if (mounted) Navigator.pop(context);
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.magenta,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
                child: _enviando
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : Text(
                        'Enviar parabéns',
                        style: AppTextStyles.botaoPrimario,
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _iniciais(String nome) {
    final p = nome.trim().split(' ');
    return p.length >= 2
        ? '${p.first[0]}${p.last[0]}'.toUpperCase()
        : nome.isNotEmpty
        ? nome[0].toUpperCase()
        : '?';
  }
}

// ─── Modal de resposta aos parabéns ────────────────────────────────────────

class _ModalResposta extends StatefulWidget {
  final String remetenteNome;
  final TextEditingController controller;
  final Future<void> Function(String resposta) onEnviar;

  const _ModalResposta({
    required this.remetenteNome,
    required this.controller,
    required this.onEnviar,
  });

  @override
  State<_ModalResposta> createState() => _ModalRespostaState();
}

class _ModalRespostaState extends State<_ModalResposta> {
  bool _enviando = false;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom +
            MediaQuery.of(context).padding.bottom,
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
            Text('Responder a ${widget.remetenteNome}',
                style: AppTextStyles.tituloMedio.copyWith(fontSize: 17)),
            const SizedBox(height: 4),
            Text('Sua resposta aparece no feed só pra ${widget.remetenteNome}.',
                style: AppTextStyles.corpoMenor),
            const SizedBox(height: 16),
            TextField(
              controller: widget.controller,
              maxLines: 3,
              maxLength: 280,
              style: AppTextStyles.corpoNormal,
              decoration: InputDecoration(
                hintText: 'Escreva seu agradecimento...',
                hintStyle: AppTextStyles.corpoCinza,
                filled: true,
                fillColor: AppColors.cinzaClaro,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.all(16),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: _enviando
                    ? null
                    : () async {
                        final msg = widget.controller.text.trim();
                        if (msg.isEmpty) return;
                        setState(() => _enviando = true);
                        await widget.onEnviar(msg);
                        if (mounted) Navigator.pop(context);
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: _douradoResposta,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                ),
                child: _enviando
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : Text('Enviar resposta', style: AppTextStyles.botaoPrimario),
              ),
            ),
          ],
        ),
      ),
    );
  }
}