import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../services/api_service.dart';
import '../../services/api_service_ponto.dart';
import '../../core/app_theme.dart';

/// Um dia do espelho de ponto, já com o tempo trabalhado e o diagnóstico das batidas.
class _DiaPonto {
  final String data; // yyyy-MM-dd
  final List<Map<String, dynamic>> batidas;
  int trabalhado = 0; // minutos dos pares entrada→saída completos
  String? problema; // null = batidas completas
  bool emAndamento = false; // hoje, com a última entrada ainda aberta (normal)
  _DiaPonto(this.data, this.batidas);

  DateTime? get dt => DateTime.tryParse(data);
  bool get fimDeSemana => (dt?.weekday ?? 1) >= 6;
  bool get incompleto => problema != null && !emAndamento;
}

/// Batidas de ponto de uma pessoa, mês a mês (dados do RM), com o saldo estimado do mês
/// (hora extra / hora faltando) e destaque nos dias com batida faltando. A consulta é por
/// pessoa e por mês, então é rápida; cada troca de mês busca de novo.
class PontoBatidasDialog extends StatefulWidget {
  final int colaboradorId;
  final String nome;
  const PontoBatidasDialog({super.key, required this.colaboradorId, required this.nome});

  @override
  State<PontoBatidasDialog> createState() => _PontoBatidasDialogState();
}

class _PontoBatidasDialogState extends State<PontoBatidasDialog> {
  late DateTime _mes; // sempre dia 1
  bool _carregando = true;
  String? _erro;
  List<_DiaPonto> _dias = [];
  int _total = 0;
  int _pedido = 0; // descarta resposta de um mês que já foi trocado
  int? _cargaMensalMin; // MONTHLYWORKSHIFT do RM (13200 = 220 h)

  static const _meses = [
    'Janeiro', 'Fevereiro', 'Março', 'Abril', 'Maio', 'Junho',
    'Julho', 'Agosto', 'Setembro', 'Outubro', 'Novembro', 'Dezembro',
  ];
  static const _semana = ['seg', 'ter', 'qua', 'qui', 'sex', 'sáb', 'dom'];
  static const _amarelo = Color(0xFFF59E0B);
  static const _vermelho = Color(0xFFDC2626);

  @override
  void initState() {
    super.initState();
    final h = DateTime.now();
    _mes = DateTime(h.year, h.month);
    ApiService().cargaHorariaMensalMin(widget.colaboradorId).then((v) {
      if (mounted) setState(() => _cargaMensalMin = v);
    });
    _buscar();
  }

  bool get _ehMesAtual {
    final h = DateTime.now();
    return _mes.year == h.year && _mes.month == h.month;
  }

  Future<void> _buscar() async {
    final meu = ++_pedido;
    setState(() {
      _carregando = true;
      _erro = null;
    });
    final r = await ApiService()
        .buscarPontoBatidas(colaboradorId: widget.colaboradorId, ano: _mes.year, mes: _mes.month);
    if (!mounted || meu != _pedido) return;
    setState(() {
      _carregando = false;
      if (r['ok'] == true) {
        final brutos = List<Map<String, dynamic>>.from((r['dias'] as List?) ?? []);
        _dias = [
          for (final d in brutos)
            _analisar(_DiaPonto('${d['data']}',
                List<Map<String, dynamic>>.from((d['batidas'] as List?) ?? [])))
        ];
        _total = (r['total'] as num?)?.toInt() ?? 0;
      } else {
        _dias = [];
        _erro = '${r['mensagem'] ?? 'Erro ao buscar o ponto.'}';
      }
    });
  }

  static int? _minutos(dynamic hora) {
    final p = '$hora'.split(':');
    if (p.length < 2) return null;
    final h = int.tryParse(p[0]);
    final m = int.tryParse(p[1]);
    return (h == null || m == null) ? null : h * 60 + m;
  }

  /// Pareia entrada (natureza 0) com saída (1), na ordem, somando o tempo trabalhado. Qualquer
  /// quebra na sequência marca o dia como "falta corrigir".
  _DiaPonto _analisar(_DiaPonto d) {
    int? aberta;
    for (final b in d.batidas) {
      final nat = (b['natureza'] as num?)?.toInt();
      final min = _minutos(b['hora']);
      if (min == null) continue;
      if (nat == 0) {
        if (aberta != null) d.problema ??= 'Falta uma saída';
        aberta = min;
      } else if (nat == 1) {
        if (aberta == null) {
          d.problema ??= 'Falta a entrada';
        } else {
          var dif = min - aberta;
          if (dif < 0) dif += 1440; // virou a meia-noite
          d.trabalhado += dif;
          aberta = null;
        }
      }
    }
    if (aberta != null) {
      d.problema ??= d.batidas.length == 1 ? 'Só 1 batida' : 'Falta a saída';
      final h = DateTime.now();
      final hoje =
          '${h.year}-${h.month.toString().padLeft(2, '0')}-${h.day.toString().padLeft(2, '0')}';
      if (d.data == hoje) d.emAndamento = true; // ainda está no expediente
    }
    return d;
  }

  void _mudarMes(int delta) {
    setState(() => _mes = DateTime(_mes.year, _mes.month + delta));
    _buscar();
  }

  Future<void> _escolherMes() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _mes,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      helpText: 'Escolha qualquer dia do mês',
    );
    if (d == null) return;
    setState(() => _mes = DateTime(d.year, d.month));
    _buscar();
  }

  String _diaTxt(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';

  static String _hm(int min, {bool sinal = false}) {
    final neg = min < 0;
    final a = min.abs();
    final t = '${a ~/ 60}h${(a % 60).toString().padLeft(2, '0')}';
    return sinal ? '${neg ? '−' : '+'}$t' : (neg ? '−$t' : t);
  }

  // ── Cálculo do saldo (estimativa) ──────────────────────────────────────────
  // Jornada diária = carga mensal / 25 (44 h semanais × 5 semanas = 220 h, a carga do RM
  // já inclui o descanso semanal remunerado). Só dias úteis (seg–sex) com batidas completas
  // entram no saldo; dias incompletos ficam de fora até serem corrigidos.
  int? get _jornadaDia => _cargaMensalMin == null ? null : (_cargaMensalMin! / 25).round();

  bool get _mesEncerrado {
    final h = DateTime.now();
    return _mes.isBefore(DateTime(h.year, h.month));
  }

  /// Dias úteis (seg–sex) do mês sem nenhuma batida: feriado, férias, atestado ou falta.
  List<DateTime> get _uteisSemBatida {
    final fim = DateTime(_mes.year, _mes.month + 1, 0).day;
    final hoje = DateTime.now();
    final comBatida = {for (final d in _dias) d.data};
    final r = <DateTime>[];
    for (var n = 1; n <= fim; n++) {
      final dt = DateTime(_mes.year, _mes.month, n);
      if (dt.weekday > 5 || dt.isAfter(hoje)) continue;
      final iso = '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${n.toString().padLeft(2, '0')}';
      if (!comBatida.contains(iso)) r.add(dt);
    }
    return r;
  }

  int get _diasUteisDoMes {
    final fim = DateTime(_mes.year, _mes.month + 1, 0).day;
    var n = 0;
    for (var d = 1; d <= fim; d++) {
      if (DateTime(_mes.year, _mes.month, d).weekday <= 5) n++;
    }
    return n;
  }

  List<_DiaPonto> get _completos => [for (final d in _dias) if (d.problema == null) d];
  List<_DiaPonto> get _pendentes => [for (final d in _dias) if (d.incompleto) d];

  int get _trabalhadoMin => _completos.fold(0, (s, d) => s + d.trabalhado);

  int? get _saldoMin {
    final j = _jornadaDia;
    if (j == null) return null;
    var s = 0;
    for (final d in _completos) {
      s += d.trabalhado - (d.fimDeSemana ? 0 : j);
    }
    return s;
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 760),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                    color: AppColors.laranja.withOpacity(.12), borderRadius: BorderRadius.circular(10)),
                child: const Icon(Icons.access_time_rounded, color: AppColors.laranja),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Ponto', style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w700)),
                  Text(widget.nome, style: GoogleFonts.poppins(fontSize: 12, color: AppColors.cinzaTexto)),
                ]),
              ),
              IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close, size: 20)),
            ]),
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton(
                tooltip: 'Mês anterior',
                onPressed: _carregando ? null : () => _mudarMes(-1),
                icon: const Icon(Icons.chevron_left),
              ),
              TextButton(
                onPressed: _carregando ? null : _escolherMes,
                child: Text('${_meses[_mes.month - 1]} de ${_mes.year}',
                    style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w600)),
              ),
              IconButton(
                tooltip: 'Próximo mês',
                onPressed: _carregando || _ehMesAtual ? null : () => _mudarMes(1),
                icon: const Icon(Icons.chevron_right),
              ),
            ]),
            if (!_carregando && _erro == null && _dias.isNotEmpty) _resumo(),
            const SizedBox(height: 6),
            Flexible(child: _corpo()),
            if (!_carregando && _erro == null && _dias.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                    '${_dias.length} dia(s) com batida · $_total registro(s)'
                    '${_jornadaDia == null ? '' : ' · jornada estimada de ${_hm(_jornadaDia!)} por dia útil'}',
                    style: GoogleFonts.poppins(fontSize: 11, color: AppColors.cinzaTexto)),
              ),
          ]),
        ),
      ),
    );
  }

  // ── Resumo do mês: trabalhado, saldo e alertas ─────────────────────────────
  Widget _resumo() {
    final saldo = _saldoMin;
    final pend = _pendentes;
    // Mês encerrado: previsto só dos dias que a pessoa trabalhou (mesma base do saldo); dia útil
    // sem batida (feriado, férias, atestado) não vira "falta" nesta conta.
    final previstoMes = _jornadaDia == null
        ? null
        : (_mesEncerrado && saldo != null
            ? _trabalhadoMin - saldo
            : _jornadaDia! * _diasUteisDoMes);
    final trab = _trabalhadoMin;
    final prog = previstoMes == null || previstoMes == 0 ? null : trab / previstoMes;

    // Alerta principal (saldo): hora extra / hora faltando / em dia.
    Color corAlerta = AppColors.sucesso;
    IconData iconeAlerta = Icons.check_circle_rounded;
    String textoAlerta = 'Em dia com a jornada';
    if (saldo != null) {
      if (saldo >= 60) {
        corAlerta = AppColors.laranja;
        iconeAlerta = Icons.trending_up_rounded;
        textoAlerta = 'Hora extra: ${_hm(saldo)} acima da jornada';
      } else if (saldo <= -60) {
        corAlerta = _vermelho;
        iconeAlerta = Icons.trending_down_rounded;
        textoAlerta = 'Hora faltando: ${_hm(saldo.abs())} abaixo da jornada';
      }
    }
    // Alerta secundário (fechamento do mês).
    String? textoMes;
    if (_mesEncerrado && saldo != null) {
      textoMes = saldo >= 60
          ? 'Mês encerrado: fechou com ${_hm(saldo)} de hora extra'
          : (saldo <= -60
              ? 'Mês encerrado: fechou com ${_hm(saldo.abs())} de hora faltando'
              : 'Mês encerrado: fechou em dia (${_hm(saldo, sinal: true)})');
    } else if (previstoMes != null && prog != null) {
      final falta = previstoMes - trab;
      if (prog >= 1) {
        textoMes = 'Carga do mês completa (+${_hm(trab - previstoMes)})';
      } else if (prog >= .9) {
        textoMes = 'Perto de fechar a carga do mês: faltam ${_hm(falta)}';
      }
    }

    Widget tile(String rotulo, String valor, {Color? cor}) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(rotulo, style: GoogleFonts.poppins(fontSize: 10.5, color: AppColors.cinzaTexto)),
              const SizedBox(height: 2),
              Text(valor,
                  style: GoogleFonts.poppins(
                      fontSize: 16, fontWeight: FontWeight.w700, color: cor ?? AppColors.dark)),
            ]),
          ),
        );

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        tile('Trabalhado', _hm(trab)),
        const SizedBox(width: 8),
        tile('Previsto no mês', previstoMes == null ? '—' : _hm(previstoMes)),
        const SizedBox(width: 8),
        tile('Saldo', saldo == null ? '—' : _hm(saldo, sinal: true),
            cor: saldo == null ? null : (saldo >= 60 ? AppColors.laranja : (saldo <= -60 ? _vermelho : AppColors.sucesso))),
      ]),
      if (prog != null) ...[
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: prog.clamp(0, 1).toDouble(),
            minHeight: 8,
            backgroundColor: const Color(0xFFE2E8F0),
            valueColor: AlwaysStoppedAnimation(prog >= 1 ? AppColors.laranja : AppColors.sucesso),
          ),
        ),
      ],
      const SizedBox(height: 10),
      if (saldo != null)
        _faixa(iconeAlerta, textoAlerta, corAlerta),
      if (textoMes != null) ...[
        const SizedBox(height: 6),
        _faixa(Icons.flag_rounded, textoMes, const Color(0xFF6366F1)),
      ],
      if (_mesEncerrado && _uteisSemBatida.isNotEmpty) ...[
        const SizedBox(height: 6),
        _faixa(
            Icons.event_busy_rounded,
            '${_uteisSemBatida.length} dia(s) útil(eis) sem batida (${_uteisSemBatida.map(_diaTxt).join(', ')}): '
            'feriado, férias, atestado ou falta. Não entram na conta.',
            AppColors.cinzaTexto),
      ],
      if (pend.isNotEmpty) ...[
        const SizedBox(height: 6),
        _faixa(
            Icons.edit_calendar_rounded,
            '${pend.length} dia(s) com batida faltando (${pend.map((d) => _diaTxt(d.dt!)).join(', ')}): '
            'corrija com o RH. Esses dias não entram no saldo.',
            _amarelo),
      ],
      if (_cargaMensalMin == null) ...[
        const SizedBox(height: 6),
        Text('Carga horária ainda não sincronizada do RM: o saldo aparece depois da próxima sincronização.',
            style: GoogleFonts.poppins(fontSize: 11, color: AppColors.cinzaTexto)),
      ],
    ]);
  }

  Widget _faixa(IconData icone, String texto, Color cor) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: cor.withOpacity(.10),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: cor.withOpacity(.35)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icone, size: 17, color: cor),
          const SizedBox(width: 8),
          Expanded(
            child: Text(texto,
                style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.dark)),
          ),
        ]),
      );

  Widget _corpo() {
    if (_carregando) {
      return const SizedBox(height: 160, child: Center(child: CircularProgressIndicator(color: AppColors.laranja)));
    }
    if (_erro != null) {
      return SizedBox(
        height: 160,
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_erro!, textAlign: TextAlign.center, style: GoogleFonts.poppins(fontSize: 13, color: AppColors.erro)),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: _buscar, child: const Text('Tentar de novo')),
          ]),
        ),
      );
    }
    if (_dias.isEmpty) {
      return SizedBox(
        height: 120,
        child: Center(
          child: Text('Nenhuma batida neste mês.', style: GoogleFonts.poppins(fontSize: 13, color: AppColors.cinzaTexto)),
        ),
      );
    }
    return ListView.separated(
      shrinkWrap: true,
      itemCount: _dias.length,
      separatorBuilder: (_, __) => const SizedBox(height: 6),
      itemBuilder: (_, i) => _linhaDia(_dias[i]),
    );
  }

  Widget _linhaDia(_DiaPonto d) {
    final dt = d.dt;
    final pendente = d.incompleto;
    final cor = pendente ? _amarelo : const Color(0xFFE2E8F0);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: pendente ? _amarelo.withOpacity(.10) : (d.fimDeSemana ? const Color(0xFFF8FAFC) : Colors.white),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: pendente ? _amarelo : cor, width: pendente ? 1.5 : 1),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        SizedBox(
          width: 58,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(dt == null ? d.data : _diaTxt(dt),
                style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w700)),
            Text(dt == null ? '' : _semana[dt.weekday - 1],
                style: GoogleFonts.poppins(fontSize: 11, color: AppColors.cinzaTexto)),
          ]),
        ),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final b in d.batidas) _chip(b, d.data),
            ]),
            if (pendente) ...[
              const SizedBox(height: 6),
              Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.warning_amber_rounded, size: 15, color: _amarelo),
                const SizedBox(width: 4),
                Text('${d.problema}: falta corrigir',
                    style: GoogleFonts.poppins(fontSize: 11.5, fontWeight: FontWeight.w700, color: const Color(0xFFB45309))),
              ]),
            ] else if (d.emAndamento) ...[
              const SizedBox(height: 6),
              Text('Em andamento',
                  style: GoogleFonts.poppins(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.cinzaTexto)),
            ],
          ]),
        ),
        const SizedBox(width: 8),
        if (d.problema == null)
          _totalDia(d)
        else
          const SizedBox(width: 4),
      ]),
    );
  }

  /// Total do dia, com cor conforme a jornada: extra (laranja), faltando (vermelho) ou ok.
  Widget _totalDia(_DiaPonto d) {
    final j = _jornadaDia;
    Color cor = AppColors.dark;
    if (j != null && !d.fimDeSemana) {
      final dif = d.trabalhado - j;
      if (dif >= 15) {
        cor = AppColors.laranja;
      } else if (dif <= -15) {
        cor = _vermelho;
      } else {
        cor = AppColors.sucesso;
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Text(_hm(d.trabalhado), style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w700, color: cor)),
      if (j != null && !d.fimDeSemana && (d.trabalhado - j).abs() >= 15)
        Text(_hm(d.trabalhado - j, sinal: true),
            style: GoogleFonts.poppins(fontSize: 10.5, color: cor)),
    ]);
  }

  Widget _chip(Map<String, dynamic> b, String dia) {
    final nat = (b['natureza'] as num?)?.toInt();
    final cor = nat == 0 ? AppColors.sucesso : (nat == 1 ? AppColors.laranja : AppColors.cinzaTexto);
    final ref = '${b['referencia'] ?? ''}';
    final outroDia = ref.isNotEmpty && ref != dia; // turno da noite: pertence a outro dia
    return Tooltip(
      message: [
        nat == 0 ? 'Entrada' : (nat == 1 ? 'Saída' : 'Batida'),
        if (outroDia) 'referente a $ref',
        if ((b['status'] ?? '').toString().isNotEmpty) 'status ${b['status']}',
      ].join(' · '),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: cor.withOpacity(0.1),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: cor.withOpacity(0.35)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(nat == 0 ? Icons.login_rounded : (nat == 1 ? Icons.logout_rounded : Icons.circle), size: 13, color: cor),
          const SizedBox(width: 5),
          Text('${b['hora']}', style: GoogleFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w600, color: cor)),
          if (outroDia) ...[
            const SizedBox(width: 4),
            Icon(Icons.nightlight_round, size: 11, color: cor),
          ],
        ]),
      ),
    );
  }
}
