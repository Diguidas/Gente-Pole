import 'package:gentepole/core/nome_foto.dart';
import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../core/rascunho_notas.dart';
import '../../services/api_service.dart';
import '../../widgets/seletor_nota_widget.dart';

const _dimensoes = {'desempenho': 'Desempenho', 'potencial': 'Potencial'};

/// "Avaliar Colegas" — quem foi convidado a avaliar um colega como "equipe"
/// num ciclo 360 responde aqui. Porta a tela
/// `avaliar_colegas_colab_screen.dart` do app admin.
class AvaliarColegasScreen extends StatefulWidget {
  const AvaliarColegasScreen({super.key});

  @override
  State<AvaliarColegasScreen> createState() => _AvaliarColegasScreenState();
}

class _AvaliarColegasScreenState extends State<AvaliarColegasScreen> {
  final _api = ApiService();
  bool _loading = true;
  String? _erro;
  List<Map<String, dynamic>> _pendentes = [];

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    setState(() {
      _loading = true;
      _erro = null;
    });
    try {
      final col = _api.colaboradorAtual;
      if (col == null) {
        setState(() {
          _erro = 'Perfil não encontrado.';
          _loading = false;
        });
        return;
      }
      final todas = await _api.listarAvaliacoesEquipeParaAvaliar(col.id);
      // Só aparece pra avaliar depois que o gestor liberar as perguntas
      // daquele colaborador — antes disso não há o que responder ainda
      // (mesma regra do web).
      final pendentes = todas
          .where((item) =>
              (item['avaliacoes'] as Map?)?['perguntas_liberadas']
                  as bool? ??
              false)
          .toList();
      if (!mounted) return;
      setState(() {
        _pendentes = pendentes;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = 'Erro ao carregar: $e';
        _loading = false;
      });
    }
  }

  /// Prazo do ciclo da avaliação (`_ciclo_data_fim`); null se não definido.
  ({String texto, bool urgente, bool encerrado})? _prazoItem(
      Map<String, dynamic> item) {
    final fim = DateTime.tryParse('${item['_ciclo_data_fim'] ?? ''}');
    if (fim == null) return null;
    final hoje = DateTime.now();
    final dias = DateTime(fim.year, fim.month, fim.day)
        .difference(DateTime(hoje.year, hoje.month, hoje.day))
        .inDays;
    final data =
        '${fim.day.toString().padLeft(2, '0')}/${fim.month.toString().padLeft(2, '0')}/${fim.year}';
    if (dias < 0) {
      return (texto: 'Prazo encerrado em $data', urgente: true, encerrado: true);
    }
    if (dias == 0) {
      return (texto: 'Último dia! Termina hoje ($data)', urgente: true, encerrado: false);
    }
    return (
      texto: 'Responda até $data (faltam $dias ${dias == 1 ? 'dia' : 'dias'})',
      urgente: dias <= 3,
      encerrado: false
    );
  }

  Future<void> _abrirAvaliacao(Map<String, dynamic> item) async {
    final prazoItem = _prazoItem(item);
    if (prazoItem?.encerrado == true) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('O prazo desta avaliação já encerrou.'),
      ));
      return;
    }
    final avaliacao = item['avaliacoes'] as Map;
    final colab = avaliacao['colaboradores'] as Map?;
    final funcao = colab?['cargo'] as String? ?? '';
    final perguntas = await _api.perguntasDaAvaliacao(
        Map<String, dynamic>.from(avaliacao),
        funcao: funcao,
        setor: colab?['setor'] as String?);
    if (!mounted) return;
    if (perguntas.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Nenhuma pergunta cadastrada para a função "$funcao".'),
      ));
      return;
    }

    final notas = <int, int?>{};
    final comentarioCtrls = <int, TextEditingController>{};
    for (final p in perguntas) {
      final pid = p['id'] as int;
      notas[pid] = null;
      comentarioCtrls[pid] = TextEditingController();
    }

    // Rascunho no servidor (vale em outro aparelho e no web).
    final rascunho = RascunhoNotas(
        api: _api,
        tipo: 'avaliacao_colega',
        chave: '${avaliacao['id']}',
        notas: notas,
        comentarios: comentarioCtrls);
    final retomou = await rascunho.restaurar();
    if (!mounted) return;
    for (final c in comentarioCtrls.values) {
      c.addListener(rascunho.agendar);
    }

    String? erroDialog;
    final salvou = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setStateDialog) {
        return AlertDialog(
          title: Text('Avaliar ${colab?['nome'] as String? ?? ''}',
              style: AppTextStyles.tituloPequeno),
          content: SizedBox(
            width: 400,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (retomou)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                          'Retomamos de onde você parou. Suas respostas são salvas automaticamente até você enviar.',
                          style: AppTextStyles.corpoMinimo
                              .copyWith(color: AppColors.cinzaTexto)),
                    ),
                  ...perguntas.map((p) {
                  final pid = p['id'] as int;
                  final dimensao = p['dimensao'] as String? ?? 'desempenho';
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(p['pergunta'] as String? ?? '',
                                  style: AppTextStyles.corpoMedio
                                      .copyWith(fontWeight: FontWeight.w600)),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: AppColors.laranja.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(_dimensoes[dimensao] ?? dimensao,
                                  style: AppTextStyles.corpoMinimo.copyWith(
                                      fontWeight: FontWeight.w600, color: AppColors.laranja)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        SeletorNota1a5(
                            valor: notas[pid],
                            onChanged: (v) {
                              setStateDialog(() => notas[pid] = v);
                              rascunho.agendar();
                            },
                            legendaBaixa: p['legenda_nota_1'] as String?,
                            legendaAlta: p['legenda_nota_5'] as String?,
                      legendaMeio: [p['legenda_nota_2'] as String?, p['legenda_nota_3'] as String?, p['legenda_nota_4'] as String?]),
                        const SizedBox(height: 6),
                        TextField(
                          controller: comentarioCtrls[pid],
                          maxLines: 2,
                          decoration: const InputDecoration(hintText: 'Comentário (obrigatório)'),
                        ),
                      ],
                    ),
                  );
                }),
                if (erroDialog != null)
                  Text(erroDialog!,
                      style: AppTextStyles.corpoMinimo.copyWith(color: AppColors.erro)),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            ElevatedButton(
              onPressed: () {
                if (perguntas.any((p) => notas[p['id'] as int] == null)) {
                  setStateDialog(() =>
                      erroDialog = 'Escolha uma nota de 1 a 5 em todas as perguntas.');
                  return;
                }
                if (perguntas.any((p) =>
                    comentarioCtrls[p['id'] as int]!.text.trim().isEmpty)) {
                  setStateDialog(() => erroDialog =
                      'Escreva um comentário em todas as perguntas.');
                  return;
                }
                Navigator.pop(ctx, true);
              },
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.laranja),
              child: const Text('Salvar', style: TextStyle(color: Colors.white)),
            ),
          ],
        );
      }),
    );

    if (salvou != true) {
      await rascunho.salvarEEncerrar();
    }
    if (salvou == true) {
      final col = _api.colaboradorAtual;
      if (col == null) return;
      final respostasParaSalvar = perguntas
          .map((p) => {
                'perguntaId': p['id'],
                'dimensao': p['dimensao'],
                'nota': notas[p['id'] as int],
                'comentario': comentarioCtrls[p['id'] as int]!.text.trim().isEmpty
                    ? null
                    : comentarioCtrls[p['id'] as int]!.text.trim(),
              })
          .toList();
      try {
        await _api.salvarRespostasAvaliacao(
          avaliacaoId: avaliacao['id'] as int,
          origem: 'equipe',
          respostas: respostasParaSalvar,
          avaliadorId: col.id,
        );
        await rascunho.descartar();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Avaliação enviada!'),
          backgroundColor: AppColors.sucesso,
          behavior: SnackBarBehavior.floating,
        ));
        _carregar();
      } catch (e) {
        await rascunho.salvarEEncerrar();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Erro ao salvar: $e'),
          backgroundColor: AppColors.erro,
          behavior: SnackBarBehavior.floating,
        ));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          Container(
            height: 200,
            decoration: const BoxDecoration(gradient: AppColors.gradientePrincipal),
          ),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () => Navigator.pop(context),
                        child: const Icon(Icons.arrow_back_ios_new_rounded,
                            color: Colors.white, size: 20),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Avaliar Colegas',
                              style: AppTextStyles.tituloGrande.copyWith(color: Colors.white)),
                          Text('Avaliações de ciclo 360 pendentes',
                              style: AppTextStyles.corpoBranco.copyWith(color: AppColors.brancoOp80)),
                        ],
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Container(
                    width: double.infinity,
                    clipBehavior: Clip.antiAlias,
                    decoration: const BoxDecoration(
                      color: Color(0xFFF8F9FC),
                      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                    ),
                    child: _buildBody(),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: AppColors.laranja));
    }
    if (_erro != null) {
      return Center(child: Text(_erro!, style: AppTextStyles.corpoCinza));
    }
    if (_pendentes.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Nenhuma avaliação de colega pendente no momento.',
            textAlign: TextAlign.center,
            style: AppTextStyles.corpoCinza,
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _carregar,
      color: AppColors.laranja,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 40),
        children: _pendentes.map((item) {
          final avaliacao = item['avaliacoes'] as Map;
          final colab = avaliacao['colaboradores'] as Map?;
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: AppColors.laranja.withOpacity(0.08),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                onTap: () => _abrirAvaliacao(item),
                leading: FotoClicavel(url: colab?['foto_url'] as String?, nome: colab?['nome'] as String?, child: CircleAvatar(
                  backgroundColor: AppColors.laranja.withOpacity(0.12),
                  backgroundImage: (colab?['foto_url'] as String?)?.isNotEmpty == true
                      ? NetworkImage(colab!['foto_url'] as String)
                      : null,
                  child: (colab?['foto_url'] as String?)?.isNotEmpty != true
                      ? Text(
                          ((colab?['nome'] as String?)?.isNotEmpty == true)
                              ? colab!['nome'].toString()[0]
                              : '?',
                          style: const TextStyle(color: AppColors.laranja))
                      : null,
                )),
                title: Text(colab?['nome'] as String? ?? '',
                    style: AppTextStyles.corpoMedio.copyWith(fontWeight: FontWeight.w600)),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(colab?['cargo'] as String? ?? '', style: AppTextStyles.corpoMinimo),
                    if (_prazoItem(item) != null)
                      Text(_prazoItem(item)!.texto,
                          style: AppTextStyles.corpoMinimo.copyWith(
                              fontWeight: _prazoItem(item)!.urgente
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: _prazoItem(item)!.urgente ? AppColors.erro : null)),
                  ],
                ),
                trailing: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.laranja.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text('Avaliar',
                      style: AppTextStyles.corpoMinimo
                          .copyWith(fontWeight: FontWeight.w600, color: AppColors.laranja)),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
