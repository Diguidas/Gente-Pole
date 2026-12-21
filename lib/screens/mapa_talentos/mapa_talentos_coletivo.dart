import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/app_theme.dart';
import 'mapa_talentos_colab.dart';

SupabaseClient get _db => Supabase.instance.client;

void _msg(BuildContext context, String msg, {bool erro = false}) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(msg, style: GoogleFonts.poppins(color: Colors.white)),
    backgroundColor: erro ? AppColors.erro : AppColors.sucesso,
    behavior: SnackBarBehavior.floating,
  ));
}

List<Map<String, dynamic>> _mapas(dynamic v) => v is List
    ? [for (final x in v) Map<String, dynamic>.from(x as Map)]
    : <Map<String, dynamic>>[];

List<String> _textos(dynamic v) =>
    v is List ? [for (final x in v) '$x'] : <String>[];

/// Ações de "como ajudar" por perfil (texto que o RH cadastra em cada perfil), por nome do perfil.
Future<Map<String, List<String>>>? _acoesCache;
Future<Map<String, List<String>>> _acoesPerfis() {
  return _acoesCache ??= () async {
    try {
      final r = await _db.rpc('app_mt_acoes_perfis');
      return {for (final x in _mapas(r)) '${x['nome']}': _textos(x['acoes'])};
    } catch (_) {
      _acoesCache = null; // tenta de novo na próxima vez
      return <String, List<String>>{};
    }
  }();
}

/// Bloco com ações práticas: para cada perfil em [perfis], até 2 formas de ajudar um colega.
Widget _blocoAcoes(String titulo, List<String> perfis, Color cor) {
  if (perfis.isEmpty) return const SizedBox.shrink();
  return FutureBuilder<Map<String, List<String>>>(
    future: _acoesPerfis(),
    builder: (_, s) {
      final mapa = s.data ?? const <String, List<String>>{};
      final linhas = <Widget>[];
      for (final p in perfis) {
        for (final a in (mapa[p] ?? const <String>[]).take(2)) {
          linhas.add(Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                  padding: const EdgeInsets.only(top: 6, right: 8),
                  child: Icon(Icons.circle, size: 5, color: cor)),
              Expanded(
                child: Text.rich(TextSpan(children: [
                  TextSpan(
                      text: '$p: ',
                      style: GoogleFonts.poppins(
                          fontSize: 12, fontWeight: FontWeight.w700, color: cor)),
                  TextSpan(text: a, style: GoogleFonts.poppins(fontSize: 12)),
                ])),
              ),
            ]),
          ));
        }
      }
      if (linhas.isEmpty) return const SizedBox.shrink();
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
            color: cor.withOpacity(0.07), borderRadius: BorderRadius.circular(10)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(titulo,
              style: GoogleFonts.poppins(
                  fontSize: 12, fontWeight: FontWeight.w700, color: cor)),
          const SizedBox(height: 4),
          ...linhas,
        ]),
      );
    },
  );
}

BoxDecoration _caixa({Color cor = Colors.white}) => BoxDecoration(
      color: cor,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0xFFE2E8F0)),
    );

// ───────────────────────── Perfil coletivo ─────────────────────────

/// Perfil coletivo (setor ou equipe): médias dos 7 perfis e das 4 dimensões. Se vier o gestor,
/// mostra o perfil dele ao lado da média da equipe. Usado pelo RH (admin) e pelo gestor (app).
class MapaTalentosColetivoView extends StatelessWidget {
  final Map<String, dynamic> dados;
  const MapaTalentosColetivoView({super.key, required this.dados});

  @override
  Widget build(BuildContext context) {
    final perfis = _mapas(dados['perfis']);
    final dims = _mapas(dados['dimensoes']);
    final total = (dados['total'] as num?)?.toInt() ?? 0;
    final conc = (dados['concluidos'] as num?)?.toInt() ?? 0;
    final gestor = dados['gestor'] is Map
        ? Map<String, dynamic>.from(dados['gestor'] as Map)
        : null;
    final gPerfis = <String, int>{
      if (gestor != null)
        for (final p in _mapas(gestor['perfis']))
          '${p['chave']}': (p['pct'] as num?)?.toInt() ?? 0
    };
    final gConcluiu = gestor != null && gestor['concluiu'] == true;
    final topo = perfis.where((p) => ((p['media'] as num?) ?? 0) > 0).toList();

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('${dados['titulo'] ?? 'Perfil coletivo'}',
          style:
              GoogleFonts.poppins(fontSize: 20, fontWeight: FontWeight.w700)),
      const SizedBox(height: 4),
      Text(
          '$conc de $total pessoa(s) concluíram o mapa. Os números abaixo são a média dos percentuais de cada perfil, e não definem ninguém em particular.',
          style: GoogleFonts.poppins(
              fontSize: 12.5, color: AppColors.cinzaTexto, height: 1.4)),
      const SizedBox(height: 14),
      if (conc == 0)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: _caixa(),
          child: Text('Ainda ninguém deste grupo concluiu o mapa.',
              style: GoogleFonts.poppins(color: AppColors.cinzaTexto)),
        )
      else ...[
        if (topo.isNotEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: _caixa(),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('O que o grupo tem de mais forte',
                  style: GoogleFonts.poppins(
                      fontSize: 13, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(
                  '${topo.take(2).map((p) => p['nome']).join(' e ')} lideram a média. '
                  '${topo.length > 2 ? 'Os que menos aparecem: ${topo.reversed.take(2).map((p) => p['nome']).toList().reversed.join(' e ')}.' : ''}',
                  style: GoogleFonts.poppins(fontSize: 12.5, height: 1.5)),
            ]),
          ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: _caixa(),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Perfis do grupo',
                style: GoogleFonts.poppins(
                    fontSize: 14, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Row(children: [
              _legenda(const Color(0xFF455A64), 'Média do grupo'),
              if (gestor != null && gConcluiu) ...[
                const SizedBox(width: 14),
                _legenda(AppColors.laranja, 'Gestor'),
              ],
            ]),
            const SizedBox(height: 10),
            for (final p in perfis)
              _linhaPerfil(
                  p,
                  gestor != null && gConcluiu
                      ? gPerfis['${p['chave']}']
                      : null),
          ]),
        ),
        if (gestor != null) ...[
          const SizedBox(height: 10),
          Text(
              gConcluiu
                  ? '${gestor['nome']} (gestor) tem perfil predominante ${gestor['predominante'] ?? '—'}. A barra laranja mostra onde o gestor está acima ou abaixo da média do time: é um bom ponto de partida para conversar sobre o que o time tem e o que falta nos dois lados.'
                  : '${gestor['nome']} (gestor) ainda não concluiu o mapa, então não há comparação.',
              style: GoogleFonts.poppins(
                  fontSize: 12, color: AppColors.cinzaTexto, height: 1.5)),
        ],
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: _caixa(),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Valores da Pole no grupo',
                style: GoogleFonts.poppins(
                    fontSize: 14, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            for (final d in dims) _linhaDimensao(d),
          ]),
        ),
      ],
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: const Color(0xFFFFF7ED),
            borderRadius: BorderRadius.circular(12)),
        child: Text(
            'O perfil coletivo é um retrato do grupo para apoiar conversas de desenvolvimento e a montagem de ações. Ele não deve ser usado para avaliar pessoas, nem isoladamente para promoção, desligamento ou remuneração.',
            style: GoogleFonts.poppins(fontSize: 12, height: 1.5)),
      ),
    ]);
  }

  Widget _legenda(Color cor, String texto) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: cor, shape: BoxShape.circle)),
        const SizedBox(width: 5),
        Text(texto,
            style: GoogleFonts.poppins(
                fontSize: 11.5, color: AppColors.cinzaTexto)),
      ]);

  Widget _linhaPerfil(Map<String, dynamic> p, int? gestorPct) {
    final cor = mtCor(p['cor']);
    final media = (p['media'] as num?)?.toInt() ?? 0;
    final pred = (p['predominantes'] as num?)?.toInt() ?? 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(mtIcone(p['icone']), size: 18, color: cor),
          const SizedBox(width: 8),
          Expanded(
              child: Text('${p['nome']}',
                  style: GoogleFonts.poppins(
                      fontSize: 13, fontWeight: FontWeight.w600))),
          Text(
              pred == 0
                  ? 'ninguém predominante'
                  : '$pred ${pred == 1 ? 'pessoa predominante' : 'pessoas predominantes'}',
              style: GoogleFonts.poppins(
                  fontSize: 11.5, color: AppColors.cinzaTexto)),
          const SizedBox(width: 10),
          SizedBox(
              width: 40,
              child: Text('$media%',
                  textAlign: TextAlign.right,
                  style: GoogleFonts.poppins(
                      fontSize: 12.5, fontWeight: FontWeight.w700))),
        ]),
        const SizedBox(height: 5),
        _barra(media, cor),
        if (gestorPct != null) ...[
          const SizedBox(height: 3),
          Row(children: [
            Expanded(child: _barra(gestorPct, AppColors.laranja, altura: 6)),
            SizedBox(
                width: 40,
                child: Text('$gestorPct%',
                    textAlign: TextAlign.right,
                    style: GoogleFonts.poppins(
                        fontSize: 11.5, color: AppColors.laranja))),
          ]),
        ],
      ]),
    );
  }

  Widget _barra(int pct, Color cor, {double altura = 10}) => ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: LinearProgressIndicator(
            value: pct / 100,
            minHeight: altura,
            color: cor,
            backgroundColor: const Color(0xFFF1F5F9)),
      );

  Widget _linhaDimensao(Map<String, dynamic> d) {
    final faixa = '${d['faixa']}';
    final cor = faixa == 'alto'
        ? AppColors.sucesso
        : (faixa == 'medio' ? AppColors.laranja : const Color(0xFF64748B));
    final rotulo = faixa == 'alto'
        ? 'Em destaque'
        : (faixa == 'medio' ? 'Presente' : 'Para desenvolver');
    final media = (d['media'] as num?)?.toInt() ?? 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
              child: Text('${d['nome']}',
                  style: GoogleFonts.poppins(
                      fontSize: 13, fontWeight: FontWeight.w600))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
                color: cor.withOpacity(0.12),
                borderRadius: BorderRadius.circular(20)),
            child: Text(rotulo,
                style: GoogleFonts.poppins(
                    fontSize: 11, color: cor, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(width: 10),
          SizedBox(
              width: 40,
              child: Text('$media%',
                  textAlign: TextAlign.right,
                  style: GoogleFonts.poppins(
                      fontSize: 12.5, fontWeight: FontWeight.w700))),
        ]),
        const SizedBox(height: 5),
        _barra(media, cor, altura: 8),
      ]),
    );
  }
}

/// Aba "Perfil da equipe" do gestor: o servidor só libera com o mínimo de pessoas que concluíram.
class MapaTalentosColetivoEquipeTab extends StatefulWidget {
  const MapaTalentosColetivoEquipeTab({super.key});
  @override
  State<MapaTalentosColetivoEquipeTab> createState() =>
      _MapaTalentosColetivoEquipeTabState();
}

class _MapaTalentosColetivoEquipeTabState
    extends State<MapaTalentosColetivoEquipeTab> {
  Map<String, dynamic>? _d;
  bool _carregando = true;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final r = await _db.rpc('app_mt_coletivo_equipe');
      _d = Map<String, dynamic>.from(r as Map);
    } catch (e) {
      _erro = mtErro(e);
    }
    if (mounted) setState(() => _carregando = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_carregando) return const Center(child: CircularProgressIndicator());
    if (_erro != null) {
      return Center(
          child: Text(_erro!,
              style: GoogleFonts.poppins(color: AppColors.cinzaTexto)));
    }
    final d = _d!;
    if (d['suficiente'] != true) {
      final conc = (d['concluidos'] as num?)?.toInt() ?? 0;
      final min = (d['minimo'] as num?)?.toInt() ?? 5;
      return ListView(padding: const EdgeInsets.all(16), children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: _caixa(),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Perfil da equipe ainda não disponível',
                style: GoogleFonts.poppins(
                    fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(
                'Para proteger o resultado de cada pessoa, o perfil coletivo só aparece quando pelo menos $min pessoas da equipe concluem o mapa. Hoje são $conc.',
                style: GoogleFonts.poppins(
                    fontSize: 13, color: AppColors.cinzaTexto, height: 1.5)),
          ]),
        ),
      ]);
    }
    return ListView(padding: const EdgeInsets.all(16), children: [
      MapaTalentosColetivoView(dados: d),
    ]);
  }
}

// ───────────────────────── Match (espelho e complemento) ─────────────────────────

/// Aba "Match" da pessoa que concluiu o mapa: adesão, sugestões, convites e matches ativos.
class MapaTalentosMatchTab extends StatefulWidget {
  const MapaTalentosMatchTab({super.key});
  @override
  State<MapaTalentosMatchTab> createState() => _MapaTalentosMatchTabState();
}

class _MapaTalentosMatchTabState extends State<MapaTalentosMatchTab> {
  Map<String, dynamic>? _e;
  Map<String, dynamic> _sug = {};
  bool _carregando = true;
  bool _ocupado = false;
  bool _aceitou = false;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final r = await _db.rpc('app_mt_match_estado');
      _e = Map<String, dynamic>.from(r as Map);
      _sug = {};
      if (_e!['aderiu'] == true) {
        try {
          final s = await _db.rpc('app_mt_match_sugestoes');
          _sug = Map<String, dynamic>.from(s as Map);
        } catch (_) {}
      }
    } catch (e) {
      if (mounted) _msg(context, 'Erro ao carregar: ${mtErro(e)}', erro: true);
    }
    if (mounted) setState(() => _carregando = false);
  }

  Future<void> _acao(String rpc, Map<String, dynamic> params, String ok,
      {String? confirmar}) async {
    if (confirmar != null) {
      final sim = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          content: Text(confirmar),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Não')),
            ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Sim')),
          ],
        ),
      );
      if (sim != true) return;
    }
    setState(() => _ocupado = true);
    try {
      await _db.rpc(rpc, params: params);
      if (mounted) _msg(context, ok);
      await _carregar();
    } catch (e) {
      if (mounted) _msg(context, mtErro(e), erro: true);
    }
    if (mounted) setState(() => _ocupado = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_carregando) return const Center(child: CircularProgressIndicator());
    final e = _e ?? {};
    if (e['ligado'] != true) {
      return Center(
          child: Text('O Match ainda não está disponível.',
              style: GoogleFonts.poppins(color: AppColors.cinzaTexto)));
    }
    if (e['aderiu'] != true) return _adesao(e);

    final matches = _mapas(e['matches']);
    final recebidos = _mapas(e['recebidos']);
    final enviados = _mapas(e['enviados']);
    bool tem(List<Map<String, dynamic>> l, String t) =>
        l.any((m) => m['tipo'] == t);
    final escopo = {
          'setor': 'do seu setor',
          'grupo': 'do seu grupo',
          'empresa': 'da empresa'
        }[e['escopo']] ??
        '';

    return ListView(padding: const EdgeInsets.all(16), children: [
      Text('Match do DNA da Gente',
          style:
              GoogleFonts.poppins(fontSize: 20, fontWeight: FontWeight.w700)),
      const SizedBox(height: 4),
      Text(
          'Sugestões de colegas $escopo que também entraram no Match. Você pode ter um match espelho (perfil parecido) e um match complemento (um ensina e o outro aprende). É sempre por convite.',
          style: GoogleFonts.poppins(
              fontSize: 12.5, color: AppColors.cinzaTexto, height: 1.4)),
      const SizedBox(height: 14),
      if (matches.isNotEmpty) ...[
        _titulo('Seus matches'),
        for (final m in matches) _cartaoMatch(m),
      ],
      if (recebidos.isNotEmpty) ...[
        _titulo('Convites recebidos'),
        for (final m in recebidos) _cartaoRecebido(m),
      ],
      if (enviados.isNotEmpty) ...[
        _titulo('Convites enviados'),
        for (final m in enviados) _cartaoEnviado(m),
      ],
      _titulo('Espelhos sugeridos'),
      _explica(
          'Pessoas com perfil parecido com o seu: costumam se entender rápido e trocar experiências de quem faz as coisas do mesmo jeito.'),
      if (tem(matches, 'espelho'))
        _aviso('Você já tem um match espelho.')
      else if (tem(enviados, 'espelho'))
        _aviso(
            'Você tem um convite espelho em aberto. Cancele-o para convidar outra pessoa.')
      else if (_mapas(_sug['espelho']).isEmpty)
        _aviso('Nenhuma sugestão por enquanto.'),
      if (!tem(matches, 'espelho') && !tem(enviados, 'espelho'))
        for (final s in _mapas(_sug['espelho'])) _cartaoSugestao(s, 'espelho'),
      _titulo('Complementos sugeridos'),
      _explica(
          'Pessoas com quem você pode ensinar e aprender: você tem força onde ela tem menos, e ela onde você tem menos. Perfil não é competência técnica; é um convite para conversar sobre jeitos de contribuir.'),
      if (tem(matches, 'complemento'))
        _aviso('Você já tem um match complemento.')
      else if (tem(enviados, 'complemento'))
        _aviso(
            'Você tem um convite de complemento em aberto. Cancele-o para convidar outra pessoa.')
      else if (_mapas(_sug['complemento']).isEmpty)
        _aviso('Nenhuma sugestão por enquanto.'),
      if (!tem(matches, 'complemento') && !tem(enviados, 'complemento'))
        for (final s in _mapas(_sug['complemento']))
          _cartaoSugestao(s, 'complemento'),
      const SizedBox(height: 18),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: _ocupado
              ? null
              : () => _acao('app_mt_match_sair', {}, 'Você saiu do Match.',
                  confirmar:
                      'Sair do Match? Seus convites e matches em aberto serão encerrados e você deixa de aparecer como sugestão.'),
          icon: const Icon(Icons.logout, size: 18),
          label: const Text('Sair do Match'),
        ),
      ),
    ]);
  }

  Widget _adesao(Map<String, dynamic> e) {
    final temMapa = e['tem_mapa'] == true;
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text('Match do DNA da Gente',
          style:
              GoogleFonts.poppins(fontSize: 20, fontWeight: FontWeight.w700)),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: _caixa(),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (e['reaceitar'] == true)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text('Os termos do Match mudaram. Leia e aceite de novo.',
                  style: GoogleFonts.poppins(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.laranja)),
            ),
          Text('${e['texto'] ?? ''}',
              style: GoogleFonts.poppins(fontSize: 13, height: 1.5)),
          const SizedBox(height: 8),
          if (!temMapa)
            Text('Para participar, conclua primeiro o seu DNA da Gente.',
                style:
                    GoogleFonts.poppins(fontSize: 12.5, color: AppColors.erro))
          else
            Row(children: [
              Expanded(
                child: Material(
                  type: MaterialType.transparency,
                  child: CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _aceitou,
                    onChanged: (v) => setState(() => _aceitou = v == true),
                    title: Text('Li e quero participar do Match',
                        style: GoogleFonts.poppins(
                            fontSize: 13, fontWeight: FontWeight.w600)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              ElevatedButton.icon(
                onPressed: _ocupado || !_aceitou
                    ? null
                    : () => _acao('app_mt_match_aderir', {},
                        'Pronto! Você está no Match.'),
                icon: const Icon(Icons.handshake_outlined, size: 18),
                label: const Text('Participar'),
              ),
            ]),
        ]),
      ),
    ]);
  }

  Widget _titulo(String t) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 8),
        child: Text(t,
            style:
                GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w700)),
      );

  Widget _explica(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(t,
            style: GoogleFonts.poppins(
                fontSize: 12, color: AppColors.cinzaTexto, height: 1.4)),
      );

  Widget _aviso(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(t,
            style: GoogleFonts.poppins(
                fontSize: 12.5,
                fontStyle: FontStyle.italic,
                color: AppColors.cinzaTexto)),
      );

  Widget _avatar(Map<String, dynamic> p) {
    final foto = '${p['foto_url'] ?? ''}';
    final nome = '${p['nome'] ?? '?'}'.trim();
    return CircleAvatar(
      radius: 22,
      backgroundColor: const Color(0xFFE2E8F0),
      backgroundImage: foto.isEmpty ? null : NetworkImage(foto),
      child: foto.isEmpty
          ? Text(nome.isEmpty ? '?' : nome[0].toUpperCase(),
              style: GoogleFonts.poppins(fontWeight: FontWeight.w700))
          : null,
    );
  }

  Widget _chips(String rotulo, List<String> itens, Color cor) {
    if (itens.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(
          spacing: 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(rotulo,
                style: GoogleFonts.poppins(
                    fontSize: 11.5, color: AppColors.cinzaTexto)),
            for (final i in itens)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                    color: cor.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(20)),
                child: Text(i,
                    style: GoogleFonts.poppins(
                        fontSize: 11.5,
                        color: cor,
                        fontWeight: FontWeight.w600)),
              ),
          ]),
    );
  }

  Widget _linhaPessoa(Map<String, dynamic> p,
      {Widget? direita, Widget? extra}) {
    final sub = [
      if ('${p['cargo'] ?? ''}'.isNotEmpty) '${p['cargo']}',
      if ('${p['setor'] ?? ''}'.isNotEmpty) '${p['setor']}',
    ].join(' · ');
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: _caixa(),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _avatar(p),
        const SizedBox(width: 12),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${p['nome']}',
                style: GoogleFonts.poppins(
                    fontSize: 14, fontWeight: FontWeight.w700)),
            if (sub.isNotEmpty)
              Text(sub,
                  style: GoogleFonts.poppins(
                      fontSize: 12, color: AppColors.cinzaTexto)),
            if (extra != null) extra,
          ]),
        ),
        if (direita != null) ...[const SizedBox(width: 10), direita],
      ]),
    );
  }

  Widget _detalhe(Map<String, dynamic> m, String tipo) {
    if (tipo == 'espelho') {
      final a = (m['afinidade'] as num?)?.toInt();
      return a == null
          ? const SizedBox.shrink()
          : _chips('Afinidade de perfil', ['$a%'], const Color(0xFF455A64));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _chips('Você pode ensinar:', _textos(m['eu_ensino']), AppColors.sucesso),
      _chips('Você pode aprender:', _textos(m['eu_aprendo']),
          const Color(0xFF3949AB)),
      _blocoAcoes('Como você pode ajudar', _textos(m['eu_ensino']),
          AppColors.sucesso),
      _blocoAcoes(
          'O que ${'${(m['pessoa'] as Map?)?['nome'] ?? 'essa pessoa'}'.split(' ').first} pode fazer por você',
          _textos(m['eu_aprendo']),
          const Color(0xFF3949AB)),
    ]);
  }

  Widget _tipoSelo(String tipo) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
            color: (tipo == 'espelho'
                    ? const Color(0xFF3949AB)
                    : AppColors.laranja)
                .withOpacity(0.12),
            borderRadius: BorderRadius.circular(20)),
        child: Text(tipo == 'espelho' ? 'Espelho' : 'Complemento',
            style: GoogleFonts.poppins(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: tipo == 'espelho'
                    ? const Color(0xFF3949AB)
                    : AppColors.laranja)),
      );

  Widget _cartaoMatch(Map<String, dynamic> m) {
    final tipo = '${m['tipo']}';
    return _linhaPessoa(
      Map<String, dynamic>.from(m['pessoa'] as Map),
      extra: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _tipoSelo(tipo),
          _detalhe(m, tipo),
        ]),
      ),
      direita: TextButton(
        onPressed: _ocupado
            ? null
            : () => _acao(
                'app_mt_match_encerrar', {'p_id': m['id']}, 'Match encerrado.',
                confirmar:
                    'Encerrar este match? Depois disso vocês dois ficam livres para outros convites.'),
        child: const Text('Encerrar'),
      ),
    );
  }

  Widget _cartaoRecebido(Map<String, dynamic> m) {
    final tipo = '${m['tipo']}';
    return _linhaPessoa(
      Map<String, dynamic>.from(m['pessoa'] as Map),
      extra: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _tipoSelo(tipo),
          _detalhe(m, tipo),
        ]),
      ),
      direita: Column(mainAxisSize: MainAxisSize.min, children: [
        ElevatedButton(
            onPressed: _ocupado
                ? null
                : () => _acao('app_mt_match_responder',
                    {'p_id': m['id'], 'p_aceitar': true}, 'Match fechado! 🎉'),
            child: const Text('Aceitar')),
        TextButton(
            onPressed: _ocupado
                ? null
                : () => _acao('app_mt_match_responder',
                    {'p_id': m['id'], 'p_aceitar': false}, 'Convite recusado.'),
            child: const Text('Recusar')),
      ]),
    );
  }

  Widget _cartaoEnviado(Map<String, dynamic> m) {
    final tipo = '${m['tipo']}';
    return _linhaPessoa(
      Map<String, dynamic>.from(m['pessoa'] as Map),
      extra: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(children: [
          _tipoSelo(tipo),
          const SizedBox(width: 8),
          Text('aguardando resposta',
              style: GoogleFonts.poppins(
                  fontSize: 11.5, color: AppColors.cinzaTexto)),
        ]),
      ),
      direita: TextButton(
          onPressed: _ocupado
              ? null
              : () => _acao('app_mt_match_encerrar', {'p_id': m['id']},
                  'Convite cancelado.'),
          child: const Text('Cancelar')),
    );
  }

  Widget _cartaoSugestao(Map<String, dynamic> s, String tipo) {
    final estado = '${s['estado']}';
    final p = Map<String, dynamic>.from(s['pessoa'] as Map);
    return _linhaPessoa(
      p,
      extra: _detalhe(s, tipo),
      direita: estado == 'livre'
          ? OutlinedButton.icon(
              onPressed: _ocupado
                  ? null
                  : () => _acao(
                      'app_mt_match_convidar',
                      {'p_tipo': tipo, 'p_colab': p['id']},
                      'Convite enviado para ${p['nome']}.'),
              icon: const Icon(Icons.handshake_outlined, size: 18),
              label: const Text('Convidar'))
          : Text(
              estado == 'convite_enviado' ? 'Convite enviado' : 'Convidou você',
              style: GoogleFonts.poppins(
                  fontSize: 12, color: AppColors.cinzaTexto)),
    );
  }
}

// ───────────────────────── Comparar duas pessoas ─────────────────────────

/// Escolhe duas pessoas e mostra a comparação de perfis. Usado pelo RH (qualquer par) e pelo gestor (equipe).
/// [pessoas] precisa ter `colaborador_id`, `nome`, `cargo` e `setor`.
class MapaTalentosCompararPainel extends StatefulWidget {
  final List<Map<String, dynamic>> pessoas;
  final String rpc; // mt_comparar | app_mt_comparar
  const MapaTalentosCompararPainel(
      {super.key, required this.pessoas, required this.rpc});
  @override
  State<MapaTalentosCompararPainel> createState() =>
      _MapaTalentosCompararPainelState();
}

class _MapaTalentosCompararPainelState
    extends State<MapaTalentosCompararPainel> {
  int? _a;
  int? _b;
  Map<String, dynamic>? _r;
  bool _buscando = false;

  Future<void> _comparar() async {
    setState(() {
      _buscando = true;
      _r = null;
    });
    try {
      final r = await _db.rpc(widget.rpc, params: {'p_a': _a, 'p_b': _b});
      _r = Map<String, dynamic>.from(r as Map);
    } catch (e) {
      if (mounted) _msg(context, mtErro(e), erro: true);
    }
    if (mounted) setState(() => _buscando = false);
  }

  DropdownMenu<int> _escolha(String rotulo, int? valor, void Function(int?) f) {
    return DropdownMenu<int>(
      width: (MediaQuery.of(context).size.width - 72).clamp(200.0, 340.0),
      label: Text(rotulo),
      enableFilter: true,
      requestFocusOnTap: true,
      initialSelection: valor,
      dropdownMenuEntries: [
        for (final p in widget.pessoas)
          DropdownMenuEntry(
              value: (p['colaborador_id'] as num).toInt(),
              label:
                  '${p['nome']}${'${p['setor'] ?? ''}'.isEmpty ? '' : ' · ${p['setor']}'}'),
      ],
      onSelected: (v) => setState(() {
        f(v);
        _r = null;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pronto = _a != null && _b != null && _a != _b;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _escolha('Pessoa 1', _a, (v) => _a = v),
            _escolha('Pessoa 2', _b, (v) => _b = v),
            ElevatedButton.icon(
                onPressed: pronto && !_buscando ? _comparar : null,
                icon: const Icon(Icons.compare_arrows, size: 18),
                label: const Text('Comparar')),
          ]),
      const SizedBox(height: 6),
      Text(
          'Só aparecem pessoas que já concluíram o mapa. Cada comparação fica registrada no histórico de acessos.',
          style:
              GoogleFonts.poppins(fontSize: 11.5, color: AppColors.cinzaTexto)),
      const SizedBox(height: 16),
      if (_buscando)
        const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()))
      else if (_r != null)
        MapaTalentosCompararView(dados: _r!),
    ]);
  }
}

class MapaTalentosCompararView extends StatelessWidget {
  final Map<String, dynamic> dados;
  const MapaTalentosCompararView({super.key, required this.dados});

  @override
  Widget build(BuildContext context) {
    final a = Map<String, dynamic>.from(dados['a'] as Map);
    final b = Map<String, dynamic>.from(dados['b'] as Map);
    final perfis = _mapas(dados['perfis']);
    final afin = (dados['afinidade'] as num?)?.toInt() ?? 0;
    final faixa = {
          'muito_parecidos': 'Perfis muito parecidos',
          'parecidos': 'Perfis parecidos',
          'diferentes': 'Perfis diferentes',
          'bem_diferentes': 'Perfis bem diferentes',
        }['${dados['faixa']}'] ??
        '';
    final leitura = {
          'muito_parecidos':
              'Costumam se entender rápido e trabalhar do mesmo jeito. O risco é compartilharem os mesmos pontos cegos.',
          'parecidos':
              'Têm bastante em comum, com algumas diferenças que podem somar.',
          'diferentes':
              'Contribuem de jeitos diferentes. Vale combinar como cada um prefere trabalhar para as diferenças virarem complemento e não atrito.',
          'bem_diferentes':
              'Estilos bem distintos: grande potencial de complemento, mas exige conversa clara sobre ritmo, prioridades e forma de decidir.',
        }['${dados['faixa']}'] ??
        '';
    final aEns = _textos(dados['a_ensina']);
    final bEns = _textos(dados['b_ensina']);
    final fortes = _textos(dados['ambos_fortes']);
    final baixos = _textos(dados['ambos_baixos']);

    Widget titulo(Map<String, dynamic> p, Color cor) => Expanded(
          child: Row(children: [
            Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: cor, shape: BoxShape.circle)),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${p['nome']}',
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                            fontSize: 13.5, fontWeight: FontWeight.w700)),
                    Text('${p['predominante'] ?? '—'}',
                        style: GoogleFonts.poppins(
                            fontSize: 11.5, color: AppColors.cinzaTexto)),
                  ]),
            ),
          ]),
        );

    const corA = Color(0xFF3949AB);
    const corB = Color(0xFFEF6C00);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: _caixa(),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            titulo(a, corA),
            const SizedBox(width: 12),
            titulo(b, corB)
          ]),
          const Divider(height: 24),
          Row(children: [
            Text('$afin%',
                style: GoogleFonts.poppins(
                    fontSize: 26, fontWeight: FontWeight.w700)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(faixa,
                        style: GoogleFonts.poppins(
                            fontSize: 14, fontWeight: FontWeight.w700)),
                    Text(leitura,
                        style: GoogleFonts.poppins(
                            fontSize: 12.5,
                            color: AppColors.cinzaTexto,
                            height: 1.4)),
                  ]),
            ),
          ]),
        ]),
      ),
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: _caixa(),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('Perfil a perfil',
                style: GoogleFonts.poppins(
                    fontSize: 14, fontWeight: FontWeight.w700)),
            const Spacer(),
            _leg(corA, '${a['nome']}'.split(' ').first),
            const SizedBox(width: 12),
            _leg(corB, '${b['nome']}'.split(' ').first),
          ]),
          const SizedBox(height: 10),
          for (final p in perfis) _linha(p, corA, corB),
        ]),
      ),
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: _caixa(),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Para a conversa',
              style: GoogleFonts.poppins(
                  fontSize: 14, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          _ponto(aEns.isEmpty
              ? '${a['nome']} não tem um perfil forte onde ${b['nome']} esteja bem abaixo.'
              : '${a['nome']} pode contribuir com ${aEns.join(' e ')} para ${b['nome']}.'),
          _ponto(bEns.isEmpty
              ? '${b['nome']} não tem um perfil forte onde ${a['nome']} esteja bem abaixo.'
              : '${b['nome']} pode contribuir com ${bEns.join(' e ')} para ${a['nome']}.'),
          if (fortes.isNotEmpty)
            _ponto(
                'Os dois são fortes em ${fortes.join(' e ')}: tendem a se entender bem nisso.'),
          if (baixos.isNotEmpty)
            _ponto(
                'Atenção: os dois aparecem pouco em ${baixos.join(' e ')}. Vale combinar quem cuida disso.'),
        ]),
      ),
      if (aEns.isNotEmpty || bEns.isNotEmpty) ...[
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: _caixa(),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Como um pode ajudar o outro',
                style: GoogleFonts.poppins(
                    fontSize: 14, fontWeight: FontWeight.w700)),
            _blocoAcoes('${'${a['nome']}'.split(' ').first} pode ajudar ${'${b['nome']}'.split(' ').first}',
                aEns, corA),
            _blocoAcoes('${'${b['nome']}'.split(' ').first} pode ajudar ${'${a['nome']}'.split(' ').first}',
                bEns, corB),
          ]),
        ),
      ],
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: const Color(0xFFFFF7ED),
            borderRadius: BorderRadius.circular(12)),
        child: Text(
            'A comparação mostra jeitos de contribuir, e não a qualidade da relação nem o desempenho de ninguém. Use só como apoio para conversar; não use para decidir equipes, promoção, desligamento ou remuneração.',
            style: GoogleFonts.poppins(fontSize: 12, height: 1.5)),
      ),
    ]);
  }

  Widget _leg(Color c, String t) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        const SizedBox(width: 5),
        Text(t,
            style: GoogleFonts.poppins(
                fontSize: 11.5, color: AppColors.cinzaTexto)),
      ]);

  Widget _ponto(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(
              padding: EdgeInsets.only(top: 6, right: 8),
              child: Icon(Icons.circle, size: 6)),
          Expanded(
              child: Text(t,
                  style: GoogleFonts.poppins(fontSize: 12.5, height: 1.45))),
        ]),
      );

  Widget _linha(Map<String, dynamic> p, Color corA, Color corB) {
    final a = (p['a'] as num?)?.toInt() ?? 0;
    final b = (p['b'] as num?)?.toInt() ?? 0;
    Widget barra(int v, Color c) => Row(children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: LinearProgressIndicator(
                  value: v / 100,
                  minHeight: 7,
                  color: c,
                  backgroundColor: const Color(0xFFF1F5F9)),
            ),
          ),
          SizedBox(
              width: 38,
              child: Text('$v%',
                  textAlign: TextAlign.right,
                  style: GoogleFonts.poppins(
                      fontSize: 11.5, color: c, fontWeight: FontWeight.w600))),
        ]);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(mtIcone(p['icone']), size: 17, color: mtCor(p['cor'])),
          const SizedBox(width: 8),
          Text('${p['nome']}',
              style: GoogleFonts.poppins(
                  fontSize: 13, fontWeight: FontWeight.w600)),
        ]),
        const SizedBox(height: 4),
        barra(a, corA),
        const SizedBox(height: 3),
        barra(b, corB),
      ]),
    );
  }
}

/// Aba "Comparar" do gestor: compara duas pessoas da equipe que concluíram o mapa.
class MapaTalentosCompararEquipeTab extends StatefulWidget {
  const MapaTalentosCompararEquipeTab({super.key});
  @override
  State<MapaTalentosCompararEquipeTab> createState() =>
      _MapaTalentosCompararEquipeTabState();
}

class _MapaTalentosCompararEquipeTabState
    extends State<MapaTalentosCompararEquipeTab> {
  List<Map<String, dynamic>>? _pessoas;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final l = _mapas(await _db.rpc('app_mt_equipe'));
      _pessoas = [
        for (final p in l)
          if (p['status'] == 'concluido') p
      ];
    } catch (_) {
      _pessoas = [];
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (_pessoas == null)
      return const Center(child: CircularProgressIndicator());
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text('Comparar duas pessoas da equipe',
          style:
              GoogleFonts.poppins(fontSize: 20, fontWeight: FontWeight.w700)),
      const SizedBox(height: 10),
      if (_pessoas!.length < 2)
        Text('Ainda não há duas pessoas da equipe com o mapa concluído.',
            style: GoogleFonts.poppins(color: AppColors.cinzaTexto))
      else
        MapaTalentosCompararPainel(pessoas: _pessoas!, rpc: 'app_mt_comparar'),
    ]);
  }
}
