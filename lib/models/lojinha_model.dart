// ─── Produto ──────────────────────────────────────────────────────────────────

/// Intervalo de horário ('HH:mm:ss') de uma regra de disponibilidade.
class LojinhaHoraIntervalo {
  final String inicio;
  final String fim;
  const LojinhaHoraIntervalo(this.inicio, this.fim);
}

class LojinhaProdutoModel {
  final int id;
  final String material;
  final String descricao;
  final String unidadeVenda;
  final String? unidadeVisual;
  final double preco;
  final double estoque;
  final String? marca;
  final String? categoria;
  final String? linha;
  final String? grupo;
  final String? fotoUrl;
  final String? centro;
  final String? deposito;
  final List<int>? diasSemana;
  /// Regras de disponibilidade dos EXCLUSIVOS (`lojinha_regras`, tipo
  /// exclusivo): filiais, horário global e horário por dia da semana.
  final List<String>? filiais;
  final String? horaInicio; // 'HH:mm:ss', null = sem restrição
  final String? horaFim;
  /// Horário específico por dia da semana (1=Seg..7=Dom), usado quando a
  /// regra tem dias específicos selecionados. Dia ausente do mapa = dia todo.
  final Map<int, LojinhaHoraIntervalo>? horariosDia;
  final int? limiteQtd;
  final String? periodoLimite;
  final bool isExclusivo;

  LojinhaProdutoModel({
    required this.id,
    required this.material,
    required this.descricao,
    required this.unidadeVenda,
    this.unidadeVisual,
    required this.preco,
    required this.estoque,
    this.marca,
    this.categoria,
    this.linha,
    this.grupo,
    this.fotoUrl,
    this.centro,
    this.deposito,
    this.diasSemana,
    this.filiais,
    this.horaInicio,
    this.horaFim,
    this.horariosDia,
    this.limiteQtd,
    this.periodoLimite,
    this.isExclusivo = false,
  });

  /// [regra] é a linha de `lojinha_regras` (tipo exclusivo) que cobre o
  /// material, quando existir.
  factory LojinhaProdutoModel.fromExclusivo(
    Map<String, dynamic> j, {
    Map<String, dynamic>? regra,
  }) =>
      LojinhaProdutoModel(
        id:           (j['id'].hashCode).abs(),
        material:     j['material'] as String,
        descricao:    j['nome'] as String,
        unidadeVenda: 'UN',
        preco:        (j['preco'] as num).toDouble(),
        estoque:      (j['estoque'] as num).toDouble(),
        fotoUrl:      j['foto_url'] as String?,
        diasSemana:   (regra?['dias_semana'] as List?)?.cast<int>(),
        filiais:      (regra?['filiais'] as List?)?.cast<String>(),
        horaInicio:   regra?['hora_inicio'] as String?,
        horaFim:      regra?['hora_fim'] as String?,
        horariosDia:  _parseHorariosDia(regra?['horarios_dia']),
        isExclusivo:  true,
      );

  static Map<int, LojinhaHoraIntervalo>? _parseHorariosDia(dynamic raw) {
    if (raw is! Map) return null;
    final mapa = <int, LojinhaHoraIntervalo>{};
    raw.forEach((k, v) {
      final dia = int.tryParse(k.toString());
      if (dia == null || v is! Map) return;
      final inicio = v['inicio'] as String?;
      final fim = v['fim'] as String?;
      if (inicio != null && fim != null) {
        mapa[dia] = LojinhaHoraIntervalo(inicio, fim);
      }
    });
    return mapa.isEmpty ? null : mapa;
  }

  factory LojinhaProdutoModel.fromJson(Map<String, dynamic> j) =>
      LojinhaProdutoModel(
        id:            j['id'] as int,
        material:      j['material'] as String,
        descricao:     j['descricao'] as String,
        unidadeVenda:  j['unidade_venda'] as String,
        unidadeVisual: j['unidade_visual'] as String?,
        preco:         (j['preco'] as num).toDouble(),
        estoque:       (j['estoque'] as num).toDouble(),
        marca:         j['marca'] as String?,
        categoria:     j['categoria'] as String?,
        linha:         j['linha'] as String?,
        grupo:         j['grupo'] as String?,
        fotoUrl:       j['foto_url'] as String?,
        centro:        j['centro'] as String?,
        deposito:      j['deposito'] as String?,
        diasSemana:    (j['dias_semana'] as List?)?.cast<int>(),
        limiteQtd:     j['limite_qtd'] as int?,
        periodoLimite: j['periodo_limite'] as String?,
      );

  bool get disponivelHoje {
    if (!isExclusivo) {
      // Regulares (SAP): comportamento atual do app (só dias da semana).
      if (diasSemana == null || diasSemana!.isEmpty) return true;
      return diasSemana!.contains(DateTime.now().weekday);
    }

    // Exclusivos: dia da semana + horário (global ou por dia), igual ao web.
    final agora = DateTime.now();
    final diaAtivo = diasSemana == null || diasSemana!.isEmpty;
    if (!diaAtivo && !diasSemana!.contains(agora.weekday)) return false;

    final horaAgora =
        '${agora.hour.toString().padLeft(2, '0')}:${agora.minute.toString().padLeft(2, '0')}:00';

    // Dias específicos selecionados: cada dia pode ter seu próprio horário
    // (ou "dia todo", se não estiver no mapa).
    if (!diaAtivo && horariosDia != null) {
      final intervalo = horariosDia![agora.weekday];
      if (intervalo != null) {
        return horaAgora.compareTo(intervalo.inicio) >= 0 &&
            horaAgora.compareTo(intervalo.fim) <= 0;
      }
      return true;
    }

    // "Todos os dias": horário global, se houver.
    if (horaInicio != null && horaFim != null) {
      return horaAgora.compareTo(horaInicio!) >= 0 &&
          horaAgora.compareTo(horaFim!) <= 0;
    }
    return true;
  }

  /// Disponibilidade por filial da regra — [branch] é a filial do
  /// colaborador logado (`ColaboradorModel.branch`).
  bool disponivelParaFilial(String? branch) {
    if (filiais == null || filiais!.isEmpty) return true;
    if (branch == null) return false;
    return filiais!.contains(branch);
  }

  int limiteEfetivo(int estoqueVisivel) =>
      limiteQtd != null ? limiteQtd!.clamp(0, estoqueVisivel) : estoqueVisivel;
}

// ─── Resultado de pedido por centro ──────────────────────────────────────────

class LojinhaPedidoCentroResult {
  final String centro;
  final bool ok;
  final String retorno;
  final String? numeroPedido;
  final String? remessa;

  LojinhaPedidoCentroResult({
    required this.centro,
    required this.ok,
    required this.retorno,
    this.numeroPedido,
    this.remessa,
  });

  factory LojinhaPedidoCentroResult.fromJson(Map<String, dynamic> j) =>
      LojinhaPedidoCentroResult(
        centro:       j['centro'] as String,
        ok:           j['ok'] as bool,
        retorno:      j['retorno'] as String,
        numeroPedido: j['numeroPedido'] as String?,
        remessa:      j['remessa'] as String?,
      );
}

// ─── Carrinho ─────────────────────────────────────────────────────────────────

class CarrinhoItem {
  final LojinhaProdutoModel produto;
  int quantidade;

  CarrinhoItem({required this.produto, this.quantidade = 1});

  double get subtotal => produto.preco * quantidade;

  Map<String, dynamic> toSapItem() => {
        'produto':    produto.material.replaceAll(RegExp(r'^0+'), ''),
        // nome só para a mensagem de estoque insuficiente (o SAP não recebe)
        'descricao':  produto.descricao,
        'unidvenda':  produto.unidadeVenda,
        'quantidade': quantidade.toString(),
        'preco':      produto.preco.toStringAsFixed(2),
        // centro e deposito usados pela Edge Function para agrupar pedidos por centro;
        // são removidos antes do envio ao SAP
        'centro':     produto.centro ?? '',
        'deposito':   produto.deposito ?? '',
      };
}

// ─── Dados do Funcionário (SAP) ───────────────────────────────────────────────

class LojinhaFuncionarioModel {
  final double limiteTotal;
  final double limiteDisp;
  /// Limite antes dos descontos (LIMITEBRUTO). [limiteTotal] já vem descontado.
  final double limiteBruto;
  final double pensao;
  final double emprestimos;
  final double planoSaude;
  /// Bonificação em aberto (OPEN_SPECIALS): soma ao limite disponível.
  final double bonificacao;
  final String bloqueio;
  final String centro;
  final List<LojinhaPedidoResumoModel> pedidos;
  final String mensagem;

  double get totalDescontos => pensao + emprestimos + planoSaude;

  LojinhaFuncionarioModel({
    required this.limiteTotal,
    required this.limiteDisp,
    this.limiteBruto = 0,
    this.pensao = 0,
    this.emprestimos = 0,
    this.planoSaude = 0,
    this.bonificacao = 0,
    required this.bloqueio,
    required this.centro,
    required this.pedidos,
    required this.mensagem,
  });

  // O SAP às vezes devolve a string "false" para "sem bloqueio".
  bool get bloqueado =>
      bloqueio.trim().isNotEmpty && bloqueio.trim().toLowerCase() != 'false';
  double get limiteUsado => (limiteTotal - limiteDisp).clamp(0.0, double.infinity);
  double get percentualUsado =>
      limiteTotal > 0 ? (limiteUsado / limiteTotal).clamp(0.0, 1.0) : 0.0;

  /// Centros cujos produtos este funcionário pode ver.
  List<String> get centrosVisiveis {
    switch (centro) {
      case '2100': return ['2100', '2014'];
      case '2002': return ['2002', '2015'];
      default:     return [centro];
    }
  }

  factory LojinhaFuncionarioModel.fromJson(Map<String, dynamic> j) {
    final pedidosJson = (j['PEDIDOS'] as List? ?? []);
    return LojinhaFuncionarioModel(
      limiteTotal: _parseDouble(j['LIMITETOTAL']),
      limiteDisp:  _parseDouble(j['LIMITEDISP']),
      limiteBruto: _parseDouble(j['LIMITEBRUTO']),
      pensao:      _parseDouble(j['PENSAO']),
      emprestimos: _parseDouble(j['EMPRESTIMOS']),
      planoSaude:  _parseDouble(j['PLANOSSAUDE']),
      bonificacao: _parseDouble(j['BONIFICACAO']).abs(),
      bloqueio:   (j['BLOQUEIO'] as String? ?? '').trim(),
      centro:      (j['CENTRO']   as String? ?? '').trim(),
      mensagem:    (j['MENSAGEM'] as String? ?? '').trim(),
      pedidos:     pedidosJson
          .map((e) => LojinhaPedidoResumoModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  static double _parseDouble(dynamic v) {
    if (v == null) return 0.0;
    // O SAP manda negativo com o sinal no final ("250.74-"): sem tratar isso
    // o número virava 0 e o limite negativo passava como se fosse zero.
    var s = v.toString().trim();
    var neg = false;
    if (s.endsWith('-')) {
      neg = true;
      s = s.substring(0, s.length - 1).trim();
    }
    final n = double.tryParse(s) ?? 0.0;
    return neg ? -n : n;
  }
}

// ─── Resumo de Pedido (lista) ─────────────────────────────────────────────────

class LojinhaPedidoResumoModel {
  final String ordem;
  final String criacao; // yyyyMMdd
  final double valorTotal;
  final String situacao; // VIGENTE | FUTURO | ...
  final String status;   // "Liberado para faturamento" etc.
  final String docnum;
  final String refaturado; // vazio = não refaturado; senão, número da nova ordem
  final bool isExclusivo;
  final String? descricaoExclusivo;
  final int? quantidadeExclusivo;
  /// true quando o pedido exclusivo junta mais de um produto do mesmo
  /// carrinho ([descricaoExclusivo] já traz "A × 2 · B × 1").
  final bool agrupado;
  /// Timestamp exato da compra (só preenchido para exclusivos, via
  /// `criado_em`). Usado para ordenar corretamente compras do mesmo dia.
  final DateTime? criadoEm;

  LojinhaPedidoResumoModel({
    required this.ordem,
    required this.criacao,
    required this.valorTotal,
    required this.situacao,
    required this.status,
    this.docnum = '',
    this.refaturado = '',
    this.isExclusivo = false,
    this.descricaoExclusivo,
    this.quantidadeExclusivo,
    this.agrupado = false,
    this.criadoEm,
  });

  /// Compra de produto exclusivo (não passa pelo SAP, então não tem
  /// ORDEM/DOCNUM/SITUACAO reais). A situação é inferida pela mesma regra de
  /// entrega (chega na sexta a contar da data da compra): enquanto a entrega
  /// não passou é "vigente", depois vira "histórico".
  factory LojinhaPedidoResumoModel.exclusivo({
    required String data, // yyyy-MM-dd
    required String descricao,
    required int quantidade,
    required double preco,
    String? criadoEm,
  }) {
    final criacao = data.replaceAll('-', '');
    return LojinhaPedidoResumoModel(
      ordem: '',
      criacao: criacao,
      valorTotal: preco * quantidade,
      situacao: _situacaoExclusivo(data),
      status: '',
      isExclusivo: true,
      descricaoExclusivo: descricao,
      quantidadeExclusivo: quantidade,
      criadoEm: criadoEm != null ? DateTime.tryParse(criadoEm) : null,
    );
  }

  /// Vários produtos exclusivos do mesmo carrinho (mesmo `pedido_id`) viram UM
  /// pedido na lista, como no web: descrição "A × 2 · B × 1", quantidade e
  /// valor somados.
  factory LojinhaPedidoResumoModel.exclusivoAgrupado({
    required String data, // yyyy-MM-dd
    required List<({String descricao, int quantidade, double preco})> itens,
    String? criadoEm,
  }) {
    if (itens.length == 1) {
      final i = itens.first;
      return LojinhaPedidoResumoModel.exclusivo(
          data: data,
          descricao: i.descricao,
          quantidade: i.quantidade,
          preco: i.preco,
          criadoEm: criadoEm);
    }
    final total = itens.fold<int>(0, (s, i) => s + i.quantidade);
    final valor = itens.fold<double>(0, (s, i) => s + i.preco * i.quantidade);
    return LojinhaPedidoResumoModel(
      ordem: '',
      criacao: data.replaceAll('-', ''),
      valorTotal: valor,
      situacao: _situacaoExclusivo(data),
      status: '',
      isExclusivo: true,
      descricaoExclusivo:
          itens.map((i) => '${i.descricao} × ${i.quantidade}').join(' · '),
      quantidadeExclusivo: total,
      agrupado: true,
      criadoEm: criadoEm != null ? DateTime.tryParse(criadoEm) : null,
    );
  }

  /// Texto da linha do pedido exclusivo na lista ("Produto × 2").
  String get rotuloExclusivo => agrupado
      ? (descricaoExclusivo ?? '')
      : '${descricaoExclusivo ?? ''} × ${quantidadeExclusivo ?? 0}';

  static String _situacaoExclusivo(String data) {
    try {
      final partes = data.split('-');
      final d = DateTime(
          int.parse(partes[0]), int.parse(partes[1]), int.parse(partes[2]));
      const diasMap = {1: 4, 2: 3, 3: 2, 4: 8, 5: 7, 6: 6, 7: 5};
      final entrega = d.add(Duration(days: diasMap[d.weekday]!));
      final hoje = DateTime.now();
      final hojeDate = DateTime(hoje.year, hoje.month, hoje.day);
      return hojeDate.isAfter(entrega) ? 'PASSADO' : 'VIGENTE';
    } catch (_) {
      return 'PASSADO';
    }
  }

  bool get isRefaturado => refaturado.isNotEmpty;

  /// SAP devolve STATUS = 'Recusado'; no app aparece como "Cancelado". É o
  /// único status que recebe sinalização, os demais não aparecem.
  bool get isRecusado => status.toLowerCase() == 'recusado';

  /// Formata data yyyyMMdd → dd/MM/yyyy
  String get criacaoFormatada {
    if (criacao.length != 8) return criacao;
    return '${criacao.substring(6)}/${criacao.substring(4, 6)}/${criacao.substring(0, 4)}';
  }

  bool get isVigente => situacao.toUpperCase() == 'VIGENTE';
  bool get isFuturo  => situacao.toUpperCase() == 'FUTURO';

  /// Chave de ordenação (mais recente primeiro). Usa o timestamp exato
  /// quando disponível (exclusivos); senão cai para a data de criação.
  DateTime get dataOrdenacao {
    if (criadoEm != null) return criadoEm!;
    if (criacao.length == 8) {
      final ano = int.tryParse(criacao.substring(0, 4));
      final mes = int.tryParse(criacao.substring(4, 6));
      final dia = int.tryParse(criacao.substring(6, 8));
      if (ano != null && mes != null && dia != null) {
        return DateTime(ano, mes, dia);
      }
    }
    return DateTime(1970);
  }

  /// Sexta-feira de entrega com base na data de criação.
  /// Ciclo: seg/ter/qua → sexta desta semana | qui/sex/sáb/dom → sexta da próxima semana.
  DateTime get dataEntrega {
    if (criacao.length != 8) return DateTime.now();
    final d = DateTime(
      int.parse(criacao.substring(0, 4)),
      int.parse(criacao.substring(4, 6)),
      int.parse(criacao.substring(6, 8)),
    );
    // weekday: Mon=1 … Sun=7
    // Produtos ovos (exclusivos): feito numa semana, chega na sexta da
    // semana seguinte (seg/ter/qua = +7 dias em relação ao SAP).
    const diasSap = {1: 4, 2: 3, 3: 2, 4: 8, 5: 7, 6: 6, 7: 5};
    const diasOvos = {1: 11, 2: 10, 3: 9, 4: 8, 5: 7, 6: 6, 7: 5};
    final mapa = isExclusivo ? diasOvos : diasSap;
    return d.add(Duration(days: mapa[d.weekday]!));
  }

  /// Tag de entrega. Produtos Pole: só pra pedidos feitos na semana vigente
  /// (chegam nessa sexta). Produtos ovos: mostra a sexta de entrega (semana
  /// seguinte) até ela passar. Pedido já entregue fica sem tag.
  String? get labelEntrega {
    final entrega = DateTime(dataEntrega.year, dataEntrega.month, dataEntrega.day);
    final hoje = DateTime.now();
    final hojeDate = DateTime(hoje.year, hoje.month, hoje.day);
    if (isExclusivo) {
      if (entrega.isBefore(hojeDate)) return null;
      final dd = entrega.day.toString().padLeft(2, '0');
      final mm = entrega.month.toString().padLeft(2, '0');
      return 'Chega na sexta, $dd/$mm';
    }
    const diasMap = {1: 4, 2: 3, 3: 2, 4: 8, 5: 7, 6: 6, 7: 5};
    final proximaSexta = hojeDate.add(Duration(days: diasMap[hojeDate.weekday]!));
    if (entrega == proximaSexta) return 'Chega nessa sexta';
    return null;
  }

  factory LojinhaPedidoResumoModel.fromJson(Map<String, dynamic> j) =>
      LojinhaPedidoResumoModel(
        ordem:      (j['ORDEM'] as String).trim(),
        criacao:    (j['CRIACAO'] as String).trim(),
        valorTotal: double.tryParse((j['VALORTOTAL'] as String).trim()) ?? 0.0,
        situacao:   (j['SITUACAO'] as String? ?? '').trim(),
        status:     (j['STATUS'] as String? ?? '').trim(),
        docnum:     (j['DOCNUM'] as String? ?? '').trim(),
        refaturado: (j['REFATURADO'] as String? ?? '').trim(),
      );
}

// ─── Detalhe de Pedido ────────────────────────────────────────────────────────

class LojinhaPedidoDetalheModel {
  final String ordem;
  final String pedidoExterno;
  final String plataforma;
  final String dtFaturamento; // yyyyMMdd
  final List<LojinhaPedidoItemModel> itens;

  LojinhaPedidoDetalheModel({
    required this.ordem,
    required this.pedidoExterno,
    required this.plataforma,
    required this.dtFaturamento,
    required this.itens,
  });

  String get dtFaturamentoFormatada {
    if (dtFaturamento.length != 8) return dtFaturamento;
    return '${dtFaturamento.substring(6)}/${dtFaturamento.substring(4, 6)}/${dtFaturamento.substring(0, 4)}';
  }

  factory LojinhaPedidoDetalheModel.fromJson(Map<String, dynamic> j) {
    final itensJson = (j['ITENS'] as List? ?? []);
    return LojinhaPedidoDetalheModel(
      ordem:          (j['ORDEM'] as String).trim(),
      pedidoExterno:  (j['PEDIDO_EXTERNO'] as String? ?? '').trim(),
      plataforma:     (j['PLATAFORMA'] as String? ?? '').trim(),
      dtFaturamento:  (j['DT_FATURAMENTO'] as String? ?? '').trim(),
      itens:          itensJson
          .map((e) => LojinhaPedidoItemModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class LojinhaPedidoItemModel {
  final String item;
  final String material;
  final String denominacao;
  final double quantidade;
  final String unidadeVenda;
  final double valorUnitario;
  final String recusa;
  final String notificacoes;
  final String status;

  LojinhaPedidoItemModel({
    required this.item,
    required this.material,
    required this.denominacao,
    required this.quantidade,
    required this.unidadeVenda,
    required this.valorUnitario,
    required this.recusa,
    required this.notificacoes,
    this.status = '',
  });

  double get valorTotal => quantidade * valorUnitario;

  /// Item cortado: STATUS "Recusado" ou motivo preenchido em RECUSA.
  bool get isRecusado =>
      status.toLowerCase() == 'recusado' || recusa.isNotEmpty;

  factory LojinhaPedidoItemModel.fromJson(Map<String, dynamic> j) =>
      LojinhaPedidoItemModel(
        item:          (j['ITEM'] as String).trim(),
        material:      (j['MATERIAL'] as String).trim(),
        denominacao:   (j['DENOMINACAO'] as String).trim(),
        quantidade:    double.tryParse((j['QUANTIDADE'] as String).trim()) ?? 0,
        unidadeVenda:  (j['UNIDADE_VENDA'] as String).trim(),
        valorUnitario: double.tryParse((j['VALOR_UNITARIO'] as String).trim()) ?? 0,
        recusa:        (j['RECUSA'] as String? ?? '').trim(),
        notificacoes:  (j['NOTIFICACOES'] as String? ?? '').trim(),
        status:        (j['STATUS'] as String? ?? '').trim(),
      );
}