import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/app_theme.dart';
import '../../core/mascara_real.dart';
import '../../models/colaborador_model.dart';
import '../../services/api_service.dart';
import '../../widgets/app_bar_gradiente.dart';
import '../solicitacoes/solicitacao_form_widgets.dart';
import '../solicitacoes/solicitacoes_screen.dart' show CampoRotulado, decoracaoCampo;
import 'pedido_valor_planilha.dart';

/// Porta de `solicitacoes_gestor_beneficios.dart` do gentepole_admin: os 4 cards de valor da
/// Gestão de Equipe (KPI, Adesão de Benefício Fixo Mensal, Valor Extra, Apontamento de Benefícios
/// Mensal). Substituem Swile e Adesão de Benefício. Cada pedido grava, em `payload._itens`, um item
/// por colaborador (nome, CPF, matrícula, setor, centro de custo, tipo, valor e conta razão).

/// Contas razão que o gestor escolhe, por colaborador, em todos os pedidos de valor.
const contasRazao = ['31103029', '31209022', '32204026', '32304008'];

enum TipoPedidoValor { kpi, beneficioFixo, valorExtra, apontamento }

extension TipoPedidoValorInfo on TipoPedidoValor {
  String get tipoDb => switch (this) {
        TipoPedidoValor.kpi => 'kpi',
        TipoPedidoValor.beneficioFixo => 'beneficio_fixo',
        TipoPedidoValor.valorExtra => 'valor_extra',
        TipoPedidoValor.apontamento => 'apontamento_beneficios',
      };
  String get titulo => switch (this) {
        TipoPedidoValor.kpi => 'KPI',
        TipoPedidoValor.beneficioFixo => 'Adesão de Benefício (Fixo Mensal)',
        TipoPedidoValor.valorExtra => 'Valor Extra',
        TipoPedidoValor.apontamento => 'Apontamento de Benefícios Mensal',
      };
  String get subtitulo => switch (this) {
        TipoPedidoValor.kpi => 'Inserção mensal de valor de KPI',
        TipoPedidoValor.beneficioFixo => 'Quem recebe o mesmo valor da empresa todo mês',
        TipoPedidoValor.valorExtra => 'Valor avulso para custear um serviço',
        TipoPedidoValor.apontamento => 'Valores do mês: combustível e alimentação',
      };
  IconData get icone => switch (this) {
        TipoPedidoValor.kpi => Icons.trending_up_rounded,
        TipoPedidoValor.beneficioFixo => Icons.volunteer_activism_outlined,
        TipoPedidoValor.valorExtra => Icons.add_card_outlined,
        TipoPedidoValor.apontamento => Icons.fact_check_outlined,
      };

  static TipoPedidoValor? porTipoDb(String tipo) {
    for (final t in TipoPedidoValor.values) {
      if (t.tipoDb == tipo) return t;
    }
    return null;
  }
}

const _tiposFixo = ['Alimentação', 'Combustível', 'Ajuda de Custo'];
const _docsCombustivel = ['Comprovante de endereço', 'CNH', 'Documento do veículo'];
const _camposApontamento = ['Combustível', 'Alimentação'];

/// Uma linha = um colaborador escolhido, com o que ele recebe.
class _Linha {
  final ColaboradorModel colab;
  String? tipo; // só no benefício fixo
  final valor = TextEditingController();
  final apontamento = {for (final c in _camposApontamento) c: TextEditingController()};
  final docs = <String, PlatformFile>{};
  _Linha(this.colab);

  void dispose() {
    valor.dispose();
    for (final c in apontamento.values) {
      c.dispose();
    }
  }
}

/// "1.234,56" / "250.00" / "250,5" -> número (null se não for número).
double? _numero(String t) {
  var s = t.trim().replaceAll(RegExp(r'[^\d,.\-]'), '');
  if (s.isEmpty) return null;
  if (s.contains(',')) s = s.replaceAll('.', '').replaceAll(',', '.');
  return double.tryParse(s);
}

/// Texto vindo de planilha/importação -> "R$ 1.234,56" (vazio se não for número), para o campo com máscara.
String _fmtReais(String? t) {
  final n = _numero(t ?? '');
  return n == null ? '' : MascaraReal.formatarReais(n);
}

String _brl(double v) => 'R\$ ${v.toStringAsFixed(2).replaceAll('.', ',')}';

/// Tela de um dos 4 pedidos de valor, em dois passos: 1) escolher os colaboradores; 2) informar
/// o valor (e a conta razão) de cada um. Devolve `true` ao enviar.
class PedidoValorScreen extends StatefulWidget {
  final TipoPedidoValor pedido;
  final ColaboradorModel gestor;
  final List<ColaboradorModel> equipe;
  const PedidoValorScreen({super.key, required this.pedido, required this.gestor, required this.equipe});

  @override
  State<PedidoValorScreen> createState() => _PedidoValorScreenState();
}

class _PedidoValorScreenState extends State<PedidoValorScreen> {
  final _api = ApiService();
  final _linhas = <_Linha>[];
  final _selecionados = <int>{};
  final _buscaCtrl = TextEditingController();
  final _descricaoCtrl = TextEditingController();
  bool _etapaValores = false;
  bool _enviando = false;
  String? _erro;
  Map<String, String> _contaPorCc = {};

  @override
  void initState() {
    super.initState();
    _api.mapaContaRazaoPorCc().then((m) {
      if (mounted) setState(() => _contaPorCc = m);
    }).catchError((_) {});
  }

  TipoPedidoValor get _p => widget.pedido;

  @override
  void dispose() {
    for (final l in _linhas) {
      l.dispose();
    }
    _buscaCtrl.dispose();
    _descricaoCtrl.dispose();
    super.dispose();
  }

  // KPI e Apontamento: colaboradores e valores entram por planilha.
  List<String> get _colunasPlanilha => _p == TipoPedidoValor.kpi ? ['KPI'] : _camposApontamento;
  bool get _temPlanilha => _p == TipoPedidoValor.kpi || _p == TipoPedidoValor.apontamento;

  Future<void> _baixarModelo() async {
    final ok = await salvarModeloPedidoValor(
      colunasValor: _colunasPlanilha,
      nomeArquivo: _p == TipoPedidoValor.kpi ? 'modelo_kpi.xlsx' : 'modelo_apontamento_beneficios.xlsx',
    );
    if (ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Planilha modelo salva.')));
    }
  }

  Future<void> _subirPlanilha() async {
    final r = await FilePicker.platform
        .pickFiles(withData: true, type: FileType.custom, allowedExtensions: ['xlsx']);
    if (!mounted || r == null || r.files.isEmpty || r.files.first.bytes == null) return;
    final lido = lerPedidoValor(r.files.first.bytes!, _colunasPlanilha);
    if (lido.erro != null) {
      setState(() => _erro = lido.erro);
      return;
    }
    final porMat = {for (final c in widget.equipe) chaveMatricula(c.matricula): c};
    final fora = lido.linhas.keys.where((m) => !porMat.containsKey(m)).length;
    setState(() {
      _erro = null;
      for (final l in _linhas) {
        l.dispose();
      }
      _linhas.clear();
      _selecionados.clear();
      for (final e in lido.linhas.entries) {
        final c = porMat[e.key];
        if (c == null) continue;
        final l = _Linha(c);
        if (_p == TipoPedidoValor.kpi) {
          l.valor.text = _fmtReais(e.value['KPI']);
        } else {
          for (final k in _camposApontamento) {
            l.apontamento[k]!.text = _fmtReais(e.value[k]);
          }
        }
        _linhas.add(l);
        _selecionados.add(c.id);
      }
      if (_linhas.isEmpty) {
        _erro = 'Nenhuma matrícula da planilha é da sua equipe.';
      } else {
        _etapaValores = true;
      }
    });
    if (fora > 0 && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$fora matrícula(s) da planilha não são da sua equipe e foram ignoradas.')));
    }
  }

  /// KPI e Apontamento: não escolhe colaborador na tela, tudo vem da planilha.
  Widget _etapaPlanilha() {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SecaoFormulario(
          titulo: '1. Envie a planilha',
          descricao: 'Baixe o modelo, preencha e suba. Os colaboradores e valores entram sozinhos.'),
      Wrap(spacing: 8, runSpacing: 6, children: [
        OutlinedButton.icon(
            onPressed: _baixarModelo,
            icon: const Icon(Icons.download_outlined, size: 16),
            label: const Text('Baixar planilha modelo')),
        FilledButton.icon(
            onPressed: _subirPlanilha,
            icon: const Icon(Icons.upload_file_outlined, size: 16),
            label: const Text('Subir planilha preenchida')),
      ]),
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text('Colunas: MATRÍCULA e ${_colunasPlanilha.map((c) => c.toUpperCase()).join(', ')}.',
            style: GoogleFonts.poppins(fontSize: 11, color: AppColors.cinzaTexto)),
      ),
    ]);
  }

  void _continuar() {
    if (_selecionados.isEmpty) {
      setState(() => _erro = _temPlanilha
          ? 'Baixe o modelo, preencha e suba a planilha para continuar.'
          : 'Marque ao menos um colaborador.');
      return;
    }
    setState(() {
      _erro = null;
      _linhas.removeWhere((l) {
        final sai = !_selecionados.contains(l.colab.id);
        if (sai) l.dispose();
        return sai;
      });
      for (final c in widget.equipe) {
        if (_selecionados.contains(c.id) && !_linhas.any((l) => l.colab.id == c.id)) _linhas.add(_Linha(c));
      }
      _etapaValores = true;
    });
  }

  double _valorDe(_Linha l) {
    if (_p == TipoPedidoValor.apontamento) {
      return l.apontamento.values.fold(0.0, (s, c) => s + (_numero(c.text) ?? 0));
    }
    return _numero(l.valor.text) ?? 0;
  }

  Future<void> _anexar(_Linha l, String doc) async {
    final r = await FilePicker.platform.pickFiles(
        withData: true, type: FileType.custom, allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png']);
    if (!mounted || r == null || r.files.isEmpty) return;
    setState(() => l.docs[doc] = r.files.first);
  }

  String? _validar() {
    if (_linhas.isEmpty) return 'Escolha ao menos um colaborador.';
    if (_p == TipoPedidoValor.valorExtra && _descricaoCtrl.text.trim().isEmpty) {
      return 'Descreva o serviço para o qual o valor é necessário.';
    }
    for (final l in _linhas) {
      final nome = l.colab.nome;
      if (_p == TipoPedidoValor.beneficioFixo && l.tipo == null) return 'Escolha o tipo do benefício de $nome.';
      if (_valorDe(l) <= 0) return 'Informe o valor de $nome.';
      final cc = l.colab.codCentro ?? '';
      if (!_contaPorCc.containsKey(cc)) {
        return 'O centro de custo ${cc.isEmpty ? 'de $nome' : cc} ainda não tem conta razão cadastrada. Peça ao DP para associar.';
      }
      if (_p == TipoPedidoValor.beneficioFixo && l.tipo == 'Combustível') {
        final falta = _docsCombustivel.where((d) => !l.docs.containsKey(d)).toList();
        if (falta.isNotEmpty) return 'Anexe ${falta.join(', ')} de $nome (combustível).';
      }
    }
    return null;
  }

  Future<void> _enviar() async {
    final erro = _validar();
    if (erro != null) {
      setState(() => _erro = erro);
      return;
    }
    setState(() {
      _enviando = true;
      _erro = null;
    });
    try {
      final itens = <Map<String, dynamic>>[];
      final anexos = <String, String>{};
      for (final l in _linhas) {
        final c = l.colab;
        itens.add({
          'Nome': c.nome,
          'CPF': c.cpf ?? '',
          'Matrícula': c.matricula,
          'Setor': c.setor ?? '',
          'Centro de custo': c.codCentro ?? '',
          'Tipo': switch (_p) {
            TipoPedidoValor.kpi => 'KPI',
            TipoPedidoValor.beneficioFixo => l.tipo ?? '',
            TipoPedidoValor.valorExtra => l.tipo ?? 'Valor Extra',
            TipoPedidoValor.apontamento => 'Apontamento Mensal',
          },
          'Valor': double.parse(_valorDe(l).toStringAsFixed(2)),
          'Conta razão': _contaPorCc[c.codCentro ?? ''] ?? '',
          if (_p == TipoPedidoValor.apontamento)
            for (final k in _camposApontamento)
              k: double.parse((_numero(l.apontamento[k]!.text) ?? 0).toStringAsFixed(2)),
        });
        for (final e in l.docs.entries) {
          anexos['${e.key} · ${c.nome}'] =
              await _api.uploadAnexoSolicitacao(Uint8List.fromList(e.value.bytes!), e.value.name);
        }
      }
      final total = _linhas.fold(0.0, (s, l) => s + _valorDe(l));
      final g = widget.gestor;
      await _api.criarSolicitacao(
        tipo: _p.tipoDb,
        payload: {
          'Colaboradores': '${_linhas.length}',
          'Valor total': _brl(total),
          if (_p == TipoPedidoValor.valorExtra) 'Serviço / motivo': _descricaoCtrl.text.trim(),
          ...anexos,
          '_itens': itens,
        },
        abertoPorId: g.id,
        abertoPorNome: g.nome,
        abertoPorPapel: 'gestor',
        setor: g.setor,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _enviando = false;
        _erro = 'Erro ao enviar: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBarGradiente(titulo: _p.titulo),
      body: Column(children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            children: [
              Text(_p.subtitulo, style: GoogleFonts.poppins(fontSize: 12.5, color: AppColors.cinzaTexto)),
              const SizedBox(height: 12),
              CartaoSolicitante(
                nome: widget.gestor.nome,
                detalhes: ['Matrícula ${widget.gestor.matricula}', widget.gestor.cargo ?? '', widget.gestor.setor ?? ''],
              ),
              if (!_etapaValores) _etapaEscolha() else _etapaInformar(),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (_erro != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(_erro!, style: GoogleFonts.poppins(fontSize: 12, color: AppColors.erro)),
                ),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _enviando ? null : (_etapaValores ? _enviar : _continuar),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.laranja,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _enviando
                      ? const SizedBox(
                          width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : Text(_etapaValores ? 'Enviar pedido' : 'Continuar (${_selecionados.length})'),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }

  // ── Passo 1 ──────────────────────────────────────────────────────────────
  Widget _etapaEscolha() {
    if (_temPlanilha) return _etapaPlanilha();
    final q = _buscaCtrl.text.trim().toLowerCase();
    final lista = widget.equipe
        .where((c) => q.isEmpty || c.nome.toLowerCase().contains(q) || c.matricula.contains(q))
        .toList();
    final todosMarcados = lista.isNotEmpty && lista.every((c) => _selecionados.contains(c.id));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SecaoFormulario(
          titulo: '1. Escolha os colaboradores',
          descricao: 'Marque quem entra no pedido. Os valores vêm no próximo passo.'),
      TextField(
        controller: _buscaCtrl,
        decoration: decoracaoCampo(hint: 'Buscar por nome ou matrícula').copyWith(
          prefixIcon: const Icon(Icons.search, size: 18),
        ),
        onChanged: (_) => setState(() {}),
      ),
      Row(children: [
        TextButton.icon(
          onPressed: lista.isEmpty
              ? null
              : () => setState(() {
                    for (final c in lista) {
                      todosMarcados ? _selecionados.remove(c.id) : _selecionados.add(c.id);
                    }
                  }),
          icon: Icon(todosMarcados ? Icons.deselect : Icons.select_all, size: 18),
          label: Text(todosMarcados ? 'Desmarcar todos' : 'Marcar todos${q.isEmpty ? '' : ' da busca'}'),
        ),
        const Spacer(),
        Text('${_selecionados.length} marcado(s)',
            style: GoogleFonts.poppins(fontSize: 12, color: AppColors.cinzaTexto)),
      ]),
      // Material (e não Container com cor): o CheckboxListTile pinta o fundo
      // e o splash no Material mais próximo.
      Material(
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          side: const BorderSide(color: Color(0xFFE2E8F0)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: lista.isEmpty
            ? Padding(
                padding: const EdgeInsets.all(16),
                child: Text('Nenhum colaborador encontrado.',
                    style: GoogleFonts.poppins(fontSize: 12, color: AppColors.cinzaTexto)),
              )
            : Column(children: [
                for (final c in lista)
                  CheckboxListTile(
                    dense: true,
                    activeColor: AppColors.laranja,
                    value: _selecionados.contains(c.id),
                    title: Text(c.nome, style: GoogleFonts.poppins(fontSize: 13)),
                    subtitle: Text('Mat. ${c.matricula} · ${c.setor ?? ''}',
                        style: GoogleFonts.poppins(fontSize: 11, color: AppColors.cinzaTexto)),
                    onChanged: (v) => setState(() => v == true ? _selecionados.add(c.id) : _selecionados.remove(c.id)),
                  ),
              ]),
      ),
    ]);
  }

  // ── Passo 2 ──────────────────────────────────────────────────────────────
  Widget _etapaInformar() {
    final total = _linhas.fold(0.0, (s, l) => s + _valorDe(l));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const Expanded(
            child: SecaoFormulario(
                titulo: '2. Informe os valores',
                descricao: 'Só o valor de cada colaborador. A conta razão vem do centro de custo.')),
        TextButton.icon(
          onPressed: () => setState(() => _etapaValores = false),
          icon: const Icon(Icons.arrow_back, size: 16),
          label: Text(_temPlanilha ? 'Subir outra planilha' : 'Alterar colaboradores'),
        ),
      ]),
      if (_p == TipoPedidoValor.beneficioFixo || _p == TipoPedidoValor.apontamento)
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF1F2),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFFECDD3)),
          ),
          child: Text(
            'Prazo de envio: até o dia 20 de cada mês. O crédito fica disponível no dia 01 do mês seguinte.',
            style: GoogleFonts.poppins(fontSize: 12, color: AppColors.dark, height: 1.4),
          ),
        ),
      if (_p == TipoPedidoValor.valorExtra) ...[
        CampoRotulado(
          label: 'Serviço / motivo do valor',
          obrigatorio: true,
          ajuda: 'O que será feito para a empresa e por que precisa do valor.',
          child: TextField(controller: _descricaoCtrl, maxLines: 3, decoration: decoracaoCampo()),
        ),
      ],
      for (final l in _linhas) _linhaWidget(l),
      Align(
        alignment: Alignment.centerRight,
        child: Text('Total: ${_brl(total)}',
            style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.dark)),
      ),
    ]);
  }

  Widget _linhaWidget(_Linha l) {
    final c = l.colab;
    final combustivel = (_p == TipoPedidoValor.beneficioFixo || _p == TipoPedidoValor.valorExtra) && l.tipo == 'Combustível';
    final docsOpcionais = _p == TipoPedidoValor.valorExtra;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.nome, style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.dark)),
              Text(
                  [
                    'Mat. ${c.matricula}',
                    if ((c.cpf ?? '').isNotEmpty) 'CPF ${c.cpf}',
                    if ((c.setor ?? '').isNotEmpty) c.setor!,
                    if ((c.codCentro ?? '').isNotEmpty) 'CC ${c.codCentro}',
                  ].join(' · '),
                  style: GoogleFonts.poppins(fontSize: 11, color: AppColors.cinzaTexto)),
            ]),
          ),
          IconButton(
            tooltip: 'Remover',
            icon: const Icon(Icons.close, size: 18),
            onPressed: () => setState(() {
              _linhas.remove(l);
              _selecionados.remove(c.id);
              l.dispose();
              if (_linhas.isEmpty) _etapaValores = false;
            }),
          ),
        ]),
        const SizedBox(height: 10),
        if (_p == TipoPedidoValor.beneficioFixo || _p == TipoPedidoValor.valorExtra) ...[
          DropdownButtonFormField<String>(
            value: l.tipo,
            isExpanded: true,
            decoration: decoracaoCampo(hint: _p == TipoPedidoValor.valorExtra ? 'Tipo (opcional)' : 'Tipo de benefício *'),
            items: [for (final t in _tiposFixo) DropdownMenuItem(value: t, child: Text(t))],
            onChanged: (v) => setState(() => l.tipo = v),
          ),
          const SizedBox(height: 10),
        ],
        if (_p == TipoPedidoValor.apontamento)
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final k in _camposApontamento)
              SizedBox(
                width: 150,
                child: TextField(
                  controller: l.apontamento[k],
                  keyboardType: TextInputType.number,
                  inputFormatters: const [MascaraReal()],
                  decoration: decoracaoCampo(hint: '$k (R\$)'),
                  onChanged: (_) => setState(() {}),
                ),
              ),
          ])
        else
          TextField(
            controller: l.valor,
            keyboardType: TextInputType.number,
            inputFormatters: const [MascaraReal()],
            decoration: decoracaoCampo(hint: 'Valor (R\$) *'),
            onChanged: (_) => setState(() {}),
          ),
        if (combustivel) ...[
          const SizedBox(height: 12),
          Text(docsOpcionais ? 'Documentos do combustível (opcionais)' : 'Documentos do combustível (obrigatórios)',
              style: GoogleFonts.poppins(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.dark)),
          const SizedBox(height: 6),
          for (final d in _docsCombustivel)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: OutlinedButton.icon(
                onPressed: () => _anexar(l, d),
                icon: Icon(l.docs.containsKey(d) ? Icons.check_circle_outline : Icons.upload_file_outlined, size: 16),
                label: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(l.docs[d]?.name ?? d, overflow: TextOverflow.ellipsis, style: GoogleFonts.poppins(fontSize: 12)),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: l.docs.containsKey(d) ? AppColors.sucesso : AppColors.laranja,
                  minimumSize: const Size(double.infinity, 42),
                ),
              ),
            ),
        ],
      ]),
    );
  }
}
