import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/app_theme.dart';
import 'mapa_talentos_coletivo.dart';
import 'mapa_talentos_pdf.dart';

SupabaseClient get _db => Supabase.instance.client;

Color mtCor(dynamic hex, {Color padrao = const Color(0xFF455A64)}) {
  final h = '${hex ?? ''}'.replaceAll('#', '');
  final v = int.tryParse(h.length == 6 ? 'FF$h' : h, radix: 16);
  return v == null ? padrao : Color(v);
}

IconData mtIcone(dynamic nome) {
  switch ('$nome') {
    case 'groups':
      return Icons.groups_outlined;
    case 'bolt':
      return Icons.bolt_outlined;
    case 'query_stats':
      return Icons.query_stats_outlined;
    case 'workspace_premium':
      return Icons.workspace_premium_outlined;
    case 'forum':
      return Icons.forum_outlined;
    case 'event_note':
      return Icons.event_note_outlined;
    case 'lightbulb':
      return Icons.lightbulb_outline;
    default:
      return Icons.person_outline;
  }
}

String mtErro(Object e) {
  final s = '$e';
  final m = RegExp(r'message: ([^,}]+)').firstMatch(s);
  return (m?.group(1) ?? s).trim();
}

void _aviso(BuildContext context, String msg, {bool erro = false}) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(msg, style: GoogleFonts.poppins(color: Colors.white)),
    backgroundColor: erro ? AppColors.erro : AppColors.sucesso,
    behavior: SnackBarBehavior.floating,
  ));
}

List<String> _lista(dynamic v) =>
    v is List ? [for (final x in v) '$x'] : <String>[];

/// Quem enxerga o DNA da Gente no "Para Você": quem recebeu um mapa (em aberto ou concluído)
/// e os gestores que têm gente da equipe com mapa.
class MapaTalentosAcesso {
  MapaTalentosAcesso._();
  static final instance = MapaTalentosAcesso._();
  bool visivel = false; // recebeu um mapa (Você → DNA da Gente)
  bool temEquipe = false; // gestor com gente da equipe com mapa (Gestão de Equipe)

  Future<void> carregar() async {
    try {
      final e = await _db.rpc('app_mt_meu_estado');
      visivel = e is Map && e['visivel'] == true;
    } catch (_) {
      visivel = false;
    }
    try {
      final eq = await _db.rpc('app_mt_equipe');
      temEquipe = eq is List && eq.isNotEmpty;
    } catch (_) {
      temEquipe = false;
    }
  }

  /// null = a tela não é do DNA da Gente; senão, se a pessoa pode vê-la.
  /// "Para Você": só para quem recebeu um mapa (o próprio mapa, nunca o da equipe).
  /// "Gestão de Equipe": só para o gestor que tem alguém da equipe com mapa.
  bool? podeVer(String telaId, {required bool admin}) {
    if (telaId == 'mapa_talentos_colab') return visivel;
    if (telaId == 'mapa_talentos_gestor') return temEquipe;
    return null;
  }
}

// ───────────────────────── Tela do colaborador ─────────────────────────

class MapaTalentosColabScreen extends StatefulWidget {
  /// true = visão do gestor (Gestão de Equipe): só as abas da equipe.
  /// false = "Para Você": só o mapa da própria pessoa (e o Match).
  final bool soEquipe;
  const MapaTalentosColabScreen({super.key, this.soEquipe = false});
  @override
  State<MapaTalentosColabScreen> createState() =>
      _MapaTalentosColabScreenState();
}

class _MapaTalentosColabScreenState extends State<MapaTalentosColabScreen> {
  Map<String, dynamic>? _estado;
  List<Map<String, dynamic>> _equipe = [];
  Map<String, dynamic>? _resultado;
  List<Map<String, dynamic>>? _perguntas; // != null => respondendo
  int _idx = 0;
  bool _carregando = true;
  bool _ocupado = false;
  bool _aceitou = false;
  int _aba = 0; // 0 meu mapa, 1 equipe, 2 perfil da equipe, 3 match, 4 comparar
  bool _matchLigado = false;

  @override
  void initState() {
    super.initState();
    if (widget.soEquipe) _aba = 1;
    _carregar();
  }

  Future<void> _carregar() async {
    setState(() => _carregando = true);
    try {
      final e = await _db.rpc('app_mt_meu_estado');
      _estado = Map<String, dynamic>.from(e as Map);
      try {
        final eq = await _db.rpc('app_mt_equipe');
        _equipe = List<Map<String, dynamic>>.from(
            (eq as List).map((x) => Map<String, dynamic>.from(x as Map)));
      } catch (_) {
        _equipe = [];
      }
      _resultado = null;
      if (_estado?['status'] == 'concluido' &&
          _estado?['mostrar_resultado'] == true) {
        final r = await _db
            .rpc('app_mt_resultado', params: {'p_envio': _estado!['envio_id']});
        _resultado = Map<String, dynamic>.from(r as Map);
      }
      // O Match só aparece para quem concluiu o mapa e se o RH ligou o recurso.
      _matchLigado = false;
      if (_estado?['status'] == 'concluido') {
        try {
          final m = await _db.rpc('app_mt_match_estado');
          _matchLigado = m is Map && m['ligado'] == true;
        } catch (_) {}
      }
    } catch (e) {
      if (mounted)
        _aviso(context, 'Erro ao carregar: ${mtErro(e)}', erro: true);
    }
    if (mounted) setState(() => _carregando = false);
  }

  Future<void> _comecar() async {
    final envio = _estado!['envio_id'];
    setState(() => _ocupado = true);
    try {
      await _db.rpc('app_mt_iniciar', params: {
        'p_envio': envio,
        'p_aceite': _aceitou || _estado!['ja_consentiu'] == true
      });
      await _abrirPerguntas();
    } catch (e) {
      if (mounted) _aviso(context, mtErro(e), erro: true);
    }
    if (mounted) setState(() => _ocupado = false);
  }

  Future<void> _abrirPerguntas() async {
    final r = await _db
        .rpc('app_mt_perguntas', params: {'p_envio': _estado!['envio_id']});
    final l = List<Map<String, dynamic>>.from(((r as Map)['perguntas'] as List)
        .map((x) => Map<String, dynamic>.from(x as Map)));
    var primeira = l.indexWhere((p) => p['resposta_opcao_id'] == null);
    if (primeira < 0) primeira = l.isEmpty ? 0 : l.length - 1;
    if (mounted) {
      setState(() {
        _perguntas = l;
        _idx = primeira;
      });
    }
  }

  Future<void> _responder(Map<String, dynamic> p, dynamic opcaoId) async {
    setState(() => p['resposta_opcao_id'] = opcaoId);
    try {
      await _db.rpc('app_mt_responder', params: {
        'p_envio': _estado!['envio_id'],
        'p_pergunta': p['id'],
        'p_opcao': opcaoId
      });
    } catch (e) {
      setState(() => p['resposta_opcao_id'] = null);
      if (mounted) _aviso(context, mtErro(e), erro: true);
    }
  }

  Future<void> _concluir() async {
    setState(() => _ocupado = true);
    try {
      await _db
          .rpc('app_mt_concluir', params: {'p_envio': _estado!['envio_id']});
      _perguntas = null;
      await MapaTalentosAcesso.instance.carregar();
      await _carregar();
    } catch (e) {
      if (mounted) _aviso(context, mtErro(e), erro: true);
    }
    if (mounted) setState(() => _ocupado = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_carregando) return const Center(child: CircularProgressIndicator());
    final soEquipe = widget.soEquipe;
    final temEquipe = _equipe.isNotEmpty;
    if (soEquipe && !temEquipe) {
      return _vazio('Ninguém da sua equipe tem DNA da Gente liberado.');
    }
    final temAbas = soEquipe ? true : (_matchLigado && _perguntas == null);
    Widget corpo;
    if (soEquipe && _aba == 0) _aba = 1;
    if (!temAbas || _aba == 0) {
      corpo = _meuMapa();
    } else if (_aba == 1 && temEquipe) {
      corpo = _centro(_equipeView(), 960);
    } else if (_aba == 2 && temEquipe) {
      corpo = _centro(const MapaTalentosColetivoEquipeTab(), 960);
    } else if (_aba == 4 && temEquipe) {
      corpo = _centro(const MapaTalentosCompararEquipeTab(), 960);
    } else if (_aba == 3 && _matchLigado) {
      corpo = _centro(const MapaTalentosMatchTab(), 960);
    } else {
      corpo = _meuMapa();
    }
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1240),
        child: Column(children: [
          if (temAbas)
            _centro(
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                  child: Container(
                    decoration: const BoxDecoration(
                        border: Border(
                            bottom: BorderSide(color: Color(0xFFE2E8F0)))),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(children: [
                        if (!soEquipe)
                          _aba_(0, 'Meu mapa', Icons.person_outline),
                        if (soEquipe)
                          _aba_(1, 'Minha equipe', Icons.groups_outlined),
                        if (soEquipe)
                          _aba_(2, 'Perfil da equipe', Icons.insights_outlined),
                        if (soEquipe)
                          _aba_(4, 'Comparar', Icons.compare_arrows),
                        if (!soEquipe && _matchLigado)
                          _aba_(3, 'Match', Icons.handshake_outlined),
                      ]),
                    ),
                  ),
                ),
                1000),
          Expanded(child: corpo),
        ]),
      ),
    );
  }

  Widget _aba_(int i, String rotulo, IconData icone) {
    final sel = _aba == i;
    final cor = sel ? AppColors.laranja : AppColors.cinzaTexto;
    return InkWell(
      onTap: () => setState(() => _aba = i),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
            border: Border(
                bottom: BorderSide(
                    color: sel ? AppColors.laranja : Colors.transparent,
                    width: 3))),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icone, size: 18, color: cor),
          const SizedBox(width: 6),
          Text(rotulo,
              style: GoogleFonts.poppins(
                  fontSize: 13.5,
                  fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                  color: cor)),
        ]),
      ),
    );
  }

  /// Convite para o Match no fim do resultado.
  Widget _convitematch() => Container(
        margin: const EdgeInsets.only(top: 16, bottom: 8),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
            color: const Color(0xFFFFF7ED),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFFED7AA))),
        child: Row(children: [
          const Icon(Icons.handshake_outlined,
              size: 34, color: AppColors.laranja),
          const SizedBox(width: 14),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Conheça colegas com quem trocar',
                  style: GoogleFonts.poppins(
                      fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(
                  'Encontre alguém com perfil parecido com o seu ou com quem você pode ensinar e aprender. É opcional e sempre por convite.',
                  style: GoogleFonts.poppins(
                      fontSize: 12.5,
                      color: AppColors.cinzaTexto,
                      height: 1.4)),
            ]),
          ),
          const SizedBox(width: 12),
          ElevatedButton(
              onPressed: () => setState(() => _aba = 3),
              child: const Text('Ver Match')),
        ]),
      );

  Widget _meuMapa() {
    if (_perguntas != null) return _centro(_questionario(), 860);
    final e = _estado ?? {};
    if (e['visivel'] != true) {
      return _vazio('Nenhum DNA da Gente foi enviado para você.');
    }
    final status = '${e['status']}';
    if (status == 'concluido') {
      if (_resultado == null) {
        return _vazio(
            'Você concluiu o seu DNA da Gente. O RH ainda vai liberar o resultado.');
      }
      return _centro(
          ListView(padding: const EdgeInsets.all(16), children: [
            _banner(e),
            MapaTalentosResultadoView(dados: _resultado!),
            if (_matchLigado) _convitematch(),
          ]),
          1000);
    }
    // pendente / em andamento: apresentação + consentimento
    return _intro(e, status, e['ja_consentiu'] == true,
        DateTime.tryParse('${e['prazo'] ?? ''}'));
  }

  Widget _centro(Widget filho, double largura) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: largura), child: filho),
      );

  /// Banner configurado pelo RH (Ajustes). Some se não houver imagem.
  Widget _banner(Map<String, dynamic> e) {
    final url = '${e['banner_url'] ?? ''}';
    if (url.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.network(url,
            width: double.infinity,
            fit: BoxFit.fitWidth,
            errorBuilder: (_, __, ___) => const SizedBox.shrink()),
      ),
    );
  }

  Widget _intro(Map<String, dynamic> e, String status, bool jaConsentiu,
      DateTime? prazo) {
    final temBanner = '${e['banner_url'] ?? ''}'.isNotEmpty;
    final complemento = e['tipo'] == 'complemento';
    final cabecalho = temBanner
        ? _banner(e)
        : Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('DNA da Gente',
                  style: GoogleFonts.poppins(
                      fontSize: 22, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(
                'Cada pessoa tem um jeito único de contribuir. Nosso papel é reconhecer talentos, desenvolver potenciais e fortalecer relações de confiança.',
                style: GoogleFonts.poppins(
                    color: AppColors.cinzaTexto, fontSize: 13),
              ),
            ]),
          );
    final info = _Cartao(children: [
      if (complemento) ...[
        Text('Novidade: agora o Mapa também mostra as suas competências',
            style: GoogleFonts.poppins(
                fontWeight: FontWeight.w700, fontSize: 14)),
        const SizedBox(height: 6),
        Text(
            'Você já concluiu o seu DNA da Gente. Para incluir as competências da Jornada das Competências (Interdependência, Agilidade e adaptabilidade, Transformação e adesão digital, Autoresponsabilidade e Liderança), responda só estas perguntas novas. O seu resultado anterior continua valendo.',
            style: GoogleFonts.poppins(fontSize: 12.5, height: 1.5)),
        const SizedBox(height: 10),
      ],
      Text(
          '${e['total_perguntas']} perguntas · ${e['respondidas']} respondidas${prazo == null ? '' : ' · até ${_dm(prazo)}'}',
          style:
              GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 13)),
      if ('${e['mensagem'] ?? ''}'.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text('${e['mensagem']}', style: GoogleFonts.poppins(fontSize: 13)),
      ],
      const SizedBox(height: 4),
      Text(
          complemento
              ? 'Leva cerca de 5 minutos. Você pode parar e continuar depois: as respostas ficam salvas.'
              : 'Leva cerca de 10 a 15 minutos. Você pode parar e continuar depois: as respostas ficam salvas.',
          style:
              GoogleFonts.poppins(fontSize: 12, color: AppColors.cinzaTexto)),
    ]);
    final botao = ElevatedButton.icon(
      onPressed: _ocupado || (!jaConsentiu && !_aceitou) ? null : _comecar,
      icon: _ocupado
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(Icons.play_arrow_rounded),
      label: Text(status == 'em_andamento' ? 'Continuar' : 'Começar'),
    );
    // Uma coluna só: banner grande no topo, resumo e termo logo abaixo, e o botão ao lado do "Li e concordo".
    final consentimento = jaConsentiu
        ? null
        : _Cartao(children: [
            Text('${e['consentimento_texto'] ?? ''}',
                style: GoogleFonts.poppins(fontSize: 13, height: 1.5)),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: Material(
                  type: MaterialType.transparency,
                  child: CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _aceitou,
                    onChanged: (v) => setState(() => _aceitou = v == true),
                    title: Text('Li e concordo',
                        style: GoogleFonts.poppins(
                            fontSize: 13, fontWeight: FontWeight.w600)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              botao,
            ]),
          ]);
    return _centro(
        ListView(padding: const EdgeInsets.all(16), children: [
          cabecalho,
          info,
          const SizedBox(height: 12),
          if (consentimento != null)
            consentimento
          else
            Align(alignment: Alignment.centerLeft, child: botao),
        ]),
        1100);
  }

  Widget _questionario() {
    final l = _perguntas!;
    if (l.isEmpty) return _vazio('Não há perguntas disponíveis.');
    final p = l[_idx];
    final respondidas = l.where((x) => x['resposta_opcao_id'] != null).length;
    final ultima = _idx == l.length - 1;
    final opcoes = List<Map<String, dynamic>>.from(
        (p['opcoes'] as List).map((x) => Map<String, dynamic>.from(x as Map)));
    final escala = p['tipo'] == 'escala';
    return ListView(padding: const EdgeInsets.all(16), children: [
      Row(children: [
        Text('Pergunta ${_idx + 1} de ${l.length}',
            style:
                GoogleFonts.poppins(fontSize: 12, color: AppColors.cinzaTexto)),
        const Spacer(),
        TextButton(
            onPressed: () => setState(() => _perguntas = null),
            child: const Text('Salvar e sair')),
      ]),
      ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: LinearProgressIndicator(
            value: respondidas / l.length,
            minHeight: 8,
            color: AppColors.laranja,
            backgroundColor: AppColors.cinzaClaro),
      ),
      const SizedBox(height: 18),
      if (escala)
        Text(
            'Pensando no seu dia a dia, com que frequência isso acontece com você?',
            style:
                GoogleFonts.poppins(fontSize: 12, color: AppColors.cinzaTexto))
      else
        Text('Escolha a opção que MAIS combina com o que você costuma fazer:',
            style:
                GoogleFonts.poppins(fontSize: 12, color: AppColors.cinzaTexto)),
      const SizedBox(height: 6),
      Text('${p['texto']}',
          style: GoogleFonts.poppins(
              fontSize: 17, fontWeight: FontWeight.w600, height: 1.4)),
      const SizedBox(height: 14),
      for (final o in opcoes)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _responder(p, o['id']),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: p['resposta_opcao_id'] == o['id']
                    ? AppColors.laranja.withOpacity(0.10)
                    : Colors.white,
                border: Border.all(
                    color: p['resposta_opcao_id'] == o['id']
                        ? AppColors.laranja
                        : const Color(0xFFE2E8F0),
                    width: p['resposta_opcao_id'] == o['id'] ? 2 : 1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(children: [
                Icon(
                    p['resposta_opcao_id'] == o['id']
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    color: p['resposta_opcao_id'] == o['id']
                        ? AppColors.laranja
                        : AppColors.cinzaTexto),
                const SizedBox(width: 12),
                Expanded(
                    child: Text('${o['texto']}',
                        style: GoogleFonts.poppins(fontSize: 14, height: 1.4))),
              ]),
            ),
          ),
        ),
      const SizedBox(height: 10),
      Row(children: [
        OutlinedButton(
            onPressed: _idx == 0 ? null : () => setState(() => _idx--),
            child: const Text('Voltar')),
        const Spacer(),
        if (!ultima)
          ElevatedButton(
              onPressed: p['resposta_opcao_id'] == null
                  ? null
                  : () => setState(() => _idx++),
              child: const Text('Próxima'))
        else
          ElevatedButton.icon(
            onPressed: _ocupado || respondidas < l.length ? null : _concluir,
            icon: _ocupado
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.check_rounded),
            label: const Text('Concluir'),
          ),
      ]),
      if (ultima && respondidas < l.length)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
              'Ainda há perguntas sem resposta. Use "Voltar" para completar.',
              style: GoogleFonts.poppins(fontSize: 12, color: AppColors.erro)),
        ),
    ]);
  }

  Widget _equipeView() {
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text('DNA da Gente da minha equipe',
          style:
              GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.w700)),
      const SizedBox(height: 4),
      Text(
          'Use o resultado como apoio para conversas de desenvolvimento. Ele não deve ser usado isoladamente para promoção, desligamento ou remuneração.',
          style:
              GoogleFonts.poppins(fontSize: 12, color: AppColors.cinzaTexto)),
      const SizedBox(height: 12),
      for (final r in _equipe)
        Card(
          child: ListTile(
            title: Text('${r['nome']}',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
            subtitle: Text(
              r['status'] == 'concluido'
                  ? '${r['predominante_nome'] ?? '—'}${_lista(r['secundarios']).isEmpty ? '' : ' + ${_lista(r['secundarios']).length} secundário(s)'}'
                  : (r['status'] == 'em_andamento'
                      ? 'Respondendo'
                      : 'Ainda não respondeu'),
              style: GoogleFonts.poppins(fontSize: 12),
            ),
            trailing: r['status'] == 'concluido'
                ? const Icon(Icons.chevron_right)
                : null,
            onTap: r['status'] == 'concluido'
                ? () => _abrirResultado(r['envio_id'])
                : null,
          ),
        ),
    ]);
  }

  Future<void> _abrirResultado(dynamic envioId) async {
    try {
      final r = await _db.rpc('app_mt_resultado', params: {'p_envio': envioId});
      if (!mounted) return;
      await mostrarResultadoMapa(context, Map<String, dynamic>.from(r as Map));
    } catch (e) {
      if (mounted) _aviso(context, mtErro(e), erro: true);
    }
  }

  Widget _vazio(String msg) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(msg,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(color: AppColors.cinzaTexto)),
        ),
      );
}

String _dm(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';

class _Cartao extends StatelessWidget {
  final List<Widget> children;
  const _Cartao({required this.children});
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: children),
      );
}

Future<void> mostrarResultadoMapa(
    BuildContext context, Map<String, dynamic> dados) {
  return showDialog(
    context: context,
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820, maxHeight: 760),
        child: Column(children: [
          Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(ctx))),
          Expanded(
            child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                children: [
                  MapaTalentosResultadoView(dados: dados),
                ]),
          ),
        ]),
      ),
    ),
  );
}

// ───────────────────────── Resultado ─────────────────────────

/// Resultado do Mapa (usado pelo colaborador, pelo gestor e pelo RH). [dados] vem de app_mt_resultado.
class MapaTalentosResultadoView extends StatelessWidget {
  final Map<String, dynamic> dados;
  const MapaTalentosResultadoView({super.key, required this.dados});

  @override
  Widget build(BuildContext context) {
    final pred = dados['predominante'] is Map
        ? Map<String, dynamic>.from(dados['predominante'] as Map)
        : null;
    final secs = dados['secundarios'] is List
        ? [
            for (final s in dados['secundarios'] as List)
              Map<String, dynamic>.from(s as Map)
          ]
        : <Map<String, dynamic>>[];
    final perfis = dados['perfis'] is List
        ? [
            for (final s in dados['perfis'] as List)
              Map<String, dynamic>.from(s as Map)
          ]
        : <Map<String, dynamic>>[];
    final dims = dados['dimensoes'] is List
        ? [
            for (final s in dados['dimensoes'] as List)
              Map<String, dynamic>.from(s as Map)
          ]
        : <Map<String, dynamic>>[];
    final comps = dados['competencias'] is List
        ? [
            for (final s in dados['competencias'] as List)
              Map<String, dynamic>.from(s as Map)
          ]
        : <Map<String, dynamic>>[];
    final colab = dados['colaborador'] is Map
        ? Map<String, dynamic>.from(dados['colaborador'] as Map)
        : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (colab != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
              '${colab['nome']} · ${colab['cargo'] ?? ''}${'${colab['setor'] ?? ''}'.isEmpty ? '' : ' · ${colab['setor']}'}',
              style: GoogleFonts.poppins(
                  fontSize: 13,
                  color: AppColors.cinzaTexto,
                  fontWeight: FontWeight.w600)),
        ),
      Row(children: [
        Expanded(
          child: Text('Seu DNA da Gente',
              style: GoogleFonts.poppins(
                  fontSize: 22, fontWeight: FontWeight.w700)),
        ),
        OutlinedButton.icon(
          icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
          label: const Text('Exportar PDF'),
          onPressed: () async {
            try {
              await MapaTalentosPdf.gerar(dados);
            } catch (e) {
              _aviso(context, 'Não foi possível gerar o PDF: ${mtErro(e)}',
                  erro: true);
            }
          },
        ),
      ]),
      const SizedBox(height: 12),
      if (pred != null)
        _PerfilDestaque(perfil: pred, rotulo: 'Perfil predominante'),
      for (final s in secs) ...[
        const SizedBox(height: 10),
        _PerfilDestaque(perfil: s, rotulo: 'Perfil secundário', compacto: true)
      ],
      const SizedBox(height: 18),
      Text('Seus perfis em números',
          style:
              GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      for (final p in perfis)
        _Barra(
            nome: '${p['nome']}',
            pct: (p['pct'] as num?)?.toInt() ?? 0,
            cor: mtCor(p['cor']),
            icone: mtIcone(p['icone'])),
      const SizedBox(height: 18),
      Text('Como você vive os valores da Pole',
          style:
              GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      for (final d in dims) _DimensaoCard(d: d),
      if (comps.isNotEmpty) ...[
        const SizedBox(height: 18),
        Text('Suas competências',
            style: GoogleFonts.poppins(
                fontSize: 15, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(
            'Mostram o quanto você pratica, no dia a dia, comportamentos da Jornada das Competências.',
            style: GoogleFonts.poppins(
                fontSize: 12, color: AppColors.cinzaTexto)),
        const SizedBox(height: 8),
        for (final c in comps) _DimensaoCard(d: c),
      ],
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: const Color(0xFFFFF7ED),
            borderRadius: BorderRadius.circular(12)),
        child: Text('${dados['aviso'] ?? ''}',
            style: GoogleFonts.poppins(fontSize: 12, height: 1.5)),
      ),
    ]);
  }
}

class _PerfilDestaque extends StatelessWidget {
  final Map<String, dynamic> perfil;
  final String rotulo;
  final bool compacto;
  const _PerfilDestaque(
      {required this.perfil, required this.rotulo, this.compacto = false});

  @override
  Widget build(BuildContext context) {
    final cor = mtCor(perfil['cor']);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cor.withOpacity(0.08),
        border: Border.all(color: cor.withOpacity(0.5)),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          CircleAvatar(
              backgroundColor: cor,
              radius: 22,
              child: Icon(mtIcone(perfil['icone']), color: Colors.white)),
          const SizedBox(width: 12),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(rotulo.toUpperCase(),
                  style: GoogleFonts.poppins(
                      fontSize: 10,
                      letterSpacing: 1,
                      color: cor,
                      fontWeight: FontWeight.w700)),
              Text('${perfil['nome']}',
                  style: GoogleFonts.poppins(
                      fontSize: 20, fontWeight: FontWeight.w700)),
              Text('${perfil['resumo'] ?? ''}',
                  style: GoogleFonts.poppins(
                      fontSize: 12, color: AppColors.cinzaTexto)),
            ]),
          ),
        ]),
        if (!compacto) ...[
          const SizedBox(height: 12),
          Text('${perfil['descricao'] ?? ''}',
              style: GoogleFonts.poppins(fontSize: 13, height: 1.5)),
        ],
        _Secao(
            titulo: 'Como costuma agir',
            itens: _lista(perfil['comportamentos']),
            cor: cor,
            aberta: !compacto),
        _Secao(
            titulo: 'Pontos fortes',
            itens: _lista(perfil['pontos_fortes']),
            cor: cor),
        _Secao(
            titulo: 'Possibilidades de desenvolvimento',
            itens: _lista(perfil['desenvolvimento']),
            cor: cor),
        _Texto(titulo: 'Em equipe', texto: '${perfil['em_equipe'] ?? ''}'),
        _Texto(
            titulo: 'Caminhos de carreira',
            texto: '${perfil['carreira'] ?? ''}'),
        if ('${perfil['conexao_cultural'] ?? ''}'.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
                'Conexão com a nossa cultura: “${perfil['conexao_cultural']}”',
                style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontStyle: FontStyle.italic,
                    color: AppColors.cinzaTexto)),
          ),
      ]),
    );
  }
}

class _Secao extends StatelessWidget {
  final String titulo;
  final List<String> itens;
  final Color cor;
  final bool aberta;
  const _Secao(
      {required this.titulo,
      required this.itens,
      required this.cor,
      this.aberta = false});
  @override
  Widget build(BuildContext context) {
    if (itens.isEmpty) return const SizedBox.shrink();
    // Material próprio: o cartão do perfil tem cor de fundo e esconderia o efeito do ListTile interno.
    return Material(
      type: MaterialType.transparency,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(bottom: 6),
          initiallyExpanded: aberta,
          title: Text(titulo,
              style: GoogleFonts.poppins(
                  fontSize: 13, fontWeight: FontWeight.w700, color: cor)),
          children: [
            for (final i in itens)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                          padding: const EdgeInsets.only(top: 6, right: 8),
                          child: Icon(Icons.circle, size: 6, color: cor)),
                      Expanded(
                          child: Text(i,
                              style: GoogleFonts.poppins(
                                  fontSize: 13, height: 1.4))),
                    ]),
              ),
          ],
        ),
      ),
    );
  }
}

class _Texto extends StatelessWidget {
  final String titulo, texto;
  const _Texto({required this.titulo, required this.texto});
  @override
  Widget build(BuildContext context) {
    if (texto.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(titulo,
            style:
                GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w700)),
        const SizedBox(height: 2),
        Text(texto, style: GoogleFonts.poppins(fontSize: 13, height: 1.4)),
      ]),
    );
  }
}

class _Barra extends StatelessWidget {
  final String nome;
  final int pct;
  final Color cor;
  final IconData icone;
  const _Barra(
      {required this.nome,
      required this.pct,
      required this.cor,
      required this.icone});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          Icon(icone, size: 18, color: cor),
          const SizedBox(width: 8),
          SizedBox(
              width: 110,
              child: Text(nome, style: GoogleFonts.poppins(fontSize: 13))),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                  value: pct / 100,
                  minHeight: 10,
                  color: cor,
                  backgroundColor: const Color(0xFFF1F5F9)),
            ),
          ),
          SizedBox(
              width: 44,
              child: Text('$pct%',
                  textAlign: TextAlign.right,
                  style: GoogleFonts.poppins(
                      fontSize: 12, fontWeight: FontWeight.w600))),
        ]),
      );
}

class _DimensaoCard extends StatelessWidget {
  final Map<String, dynamic> d;
  const _DimensaoCard({required this.d});
  @override
  Widget build(BuildContext context) {
    final faixa = '${d['faixa']}';
    final cor = faixa == 'alto'
        ? AppColors.sucesso
        : (faixa == 'medio' ? AppColors.laranja : const Color(0xFF64748B));
    final rotulo = faixa == 'alto'
        ? 'Em destaque'
        : (faixa == 'medio' ? 'Presente no dia a dia' : 'Para desenvolver');
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE2E8F0))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
              child: Text('${d['nome']}',
                  style: GoogleFonts.poppins(
                      fontSize: 14, fontWeight: FontWeight.w700))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
                color: cor.withOpacity(0.12),
                borderRadius: BorderRadius.circular(20)),
            child: Text(rotulo,
                style: GoogleFonts.poppins(
                    fontSize: 11, color: cor, fontWeight: FontWeight.w600)),
          ),
        ]),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
              value: ((d['pct'] as num?) ?? 0) / 100,
              minHeight: 8,
              color: cor,
              backgroundColor: const Color(0xFFF1F5F9)),
        ),
        const SizedBox(height: 8),
        Text('${d['texto'] ?? ''}',
            style: GoogleFonts.poppins(fontSize: 12.5, height: 1.5)),
        if ('${d['nota'] ?? ''}'.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(8)),
            child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.info_outline,
                      size: 16, color: Color(0xFF2563EB)),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Text('${d['nota']}',
                          style: GoogleFonts.poppins(
                              fontSize: 11.5, height: 1.5))),
                ]),
          ),
        ],
      ]),
    );
  }
}

// ───────────────────────── Pré-visualizações (usadas nos editores do admin) ─────────────────────────

/// Cartão do perfil exatamente como aparece no resultado da pessoa.
class MapaTalentosPerfilPreview extends StatelessWidget {
  final Map<String, dynamic> perfil;
  final String rotulo;
  const MapaTalentosPerfilPreview(
      {super.key, required this.perfil, this.rotulo = 'Perfil predominante'});
  @override
  Widget build(BuildContext context) =>
      _PerfilDestaque(perfil: perfil, rotulo: rotulo);
}

/// Cartão de uma dimensão cultural como aparece no resultado.
class MapaTalentosDimensaoPreview extends StatelessWidget {
  final String nome, faixa, texto;
  final int pct;
  const MapaTalentosDimensaoPreview(
      {super.key,
      required this.nome,
      required this.faixa,
      required this.texto,
      required this.pct});
  @override
  Widget build(BuildContext context) => _DimensaoCard(
      d: {'nome': nome, 'faixa': faixa, 'texto': texto, 'pct': pct});
}
