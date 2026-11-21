import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:gentepole/core/app_theme.dart';
import 'package:gentepole/services/api_service.dart';
import 'package:gentepole/widgets/assinatura_pad.dart';

/// Seletor "Agendar | Meus agendamentos" das telas de Massoterapia e Nutrição.
class AbasAgendamento extends StatelessWidget {
  final int aba; // 0 = agendar, 1 = meus agendamentos
  final ValueChanged<int> onChanged;
  final int pendentes; // atendimentos esperando minha assinatura
  const AbasAgendamento(
      {super.key,
      required this.aba,
      required this.onChanged,
      this.pendentes = 0});

  Widget _aba(int i, String rotulo, {int selo = 0}) {
    final sel = aba == i;
    return Expanded(
      child: GestureDetector(
        onTap: () => onChanged(i),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: sel ? AppColors.magenta : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(rotulo,
                  style: GoogleFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: sel ? Colors.white : AppColors.cinzaTexto)),
              if (selo > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: sel ? Colors.white : AppColors.erro,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text('$selo',
                      style: GoogleFonts.poppins(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: sel ? AppColors.magenta : Colors.white)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: const Color(0xFFEFF1F6),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(children: [
          _aba(0, 'Agendar'),
          _aba(1, 'Meus agendamentos', selo: pendentes),
        ]),
      ),
    );
  }
}

/// Lista dos meus atendimentos (próximos e passados) com a opção de assinar
/// os que a profissional pediu para eu assinar no app.
class MeusAgendamentosView extends StatefulWidget {
  final String tipo; // 'massoterapia' | 'nutricao'
  final VoidCallback? onMudou;
  const MeusAgendamentosView({super.key, required this.tipo, this.onMudou});

  @override
  State<MeusAgendamentosView> createState() => _MeusAgendamentosViewState();
}

class _MeusAgendamentosViewState extends State<MeusAgendamentosView> {
  final _api = ApiService();
  List<Map<String, dynamic>> _itens = [];
  bool _carregando = true;
  int? _assinandoId;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final r = await _api.listarMeusAtendimentos(widget.tipo);
      if (!mounted) return;
      setState(() {
        _itens = r;
        _carregando = false;
      });
    } catch (_) {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _assinar(Map<String, dynamic> a) async {
    final bytes = await coletarAssinatura(
      context,
      titulo: 'Assinar atendimento',
      subtitulo:
          '${widget.tipo == 'nutricao' ? 'Consulta' : 'Massoterapia'} · ${_dataBr(a['data'] as String)} às ${(a['horario'] as String).substring(0, 5)}',
    );
    if (bytes == null || !mounted) return;
    setState(() => _assinandoId = a['id'] as int);
    try {
      await _api.assinarAtendimento(
          tipo: widget.tipo, id: a['id'] as int, bytes: bytes);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Assinatura registrada. Atendimento concluído!')));
      widget.onMudou?.call();
      await _carregar();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', ''))));
    } finally {
      if (mounted) setState(() => _assinandoId = null);
    }
  }

  String _dataBr(String iso) {
    final p = iso.substring(0, 10).split('-');
    return '${p[2]}/${p[1]}/${p[0]}';
  }

  ({String rotulo, Color cor}) _status(Map<String, dynamic> a) {
    if (a['aguardando_assinatura'] == true) {
      return (rotulo: 'Aguardando sua assinatura', cor: const Color(0xFFF59E0B));
    }
    switch (a['status']) {
      case 'VEIO':
        return (rotulo: 'Concluído', cor: AppColors.sucesso);
      case 'ALTERADO':
        return (rotulo: 'Concluído (substituição)', cor: AppColors.sucesso);
      case 'NAO_VEIO':
        return (rotulo: 'Faltou', cor: AppColors.erro);
      case 'CANCELADO':
        return (rotulo: 'Cancelado', cor: AppColors.cinzaTexto);
      default:
        return (rotulo: 'Agendado', cor: AppColors.magenta);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_carregando) {
      return const Center(
          child: CircularProgressIndicator(color: AppColors.magenta));
    }
    if (_itens.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text('Você ainda não tem atendimentos.',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                  fontSize: 14, color: AppColors.cinzaTexto)),
        ),
      );
    }
    // Pendentes de assinatura primeiro.
    final lista = [..._itens]..sort((a, b) {
        final pa = a['aguardando_assinatura'] == true ? 0 : 1;
        final pb = b['aguardando_assinatura'] == true ? 0 : 1;
        return pa.compareTo(pb);
      });
    return RefreshIndicator(
      onRefresh: _carregar,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        itemCount: lista.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) {
          final a = lista[i];
          final st = _status(a);
          final pendente = a['aguardando_assinatura'] == true;
          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                  color: pendente
                      ? st.cor.withOpacity(.6)
                      : const Color(0xFFE9ECF3),
                  width: pendente ? 1.5 : 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                          '${_dataBr(a['data'] as String)} · ${(a['horario'] as String).substring(0, 5)}',
                          style: GoogleFonts.poppins(
                              fontSize: 14, fontWeight: FontWeight.w700)),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: st.cor.withOpacity(.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(st.rotulo,
                          style: GoogleFonts.poppins(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: st.cor)),
                    ),
                  ],
                ),
                if (pendente) ...[
                  const SizedBox(height: 8),
                  Text(
                      'O atendimento foi registrado. Assine para concluir.',
                      style: GoogleFonts.poppins(
                          fontSize: 12, color: AppColors.cinzaTexto)),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed:
                          _assinandoId == null ? () => _assinar(a) : null,
                      icon: _assinandoId == a['id']
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.draw_outlined, size: 18),
                      label: const Text('Assinar agora'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.magenta,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                ] else if ((a['assinatura_url'] as String?)?.isNotEmpty ==
                    true) ...[
                  const SizedBox(height: 8),
                  Row(children: [
                    const Icon(Icons.verified_outlined,
                        size: 16, color: AppColors.sucesso),
                    const SizedBox(width: 6),
                    Text('Assinatura registrada',
                        style: GoogleFonts.poppins(
                            fontSize: 12, color: AppColors.cinzaTexto)),
                  ]),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}
