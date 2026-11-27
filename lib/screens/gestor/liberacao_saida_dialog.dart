import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/app_theme.dart';
import '../../models/colaborador_model.dart';
import '../../services/api_service.dart';

/// "Aprovar liberação": o líder registra que um colaborador da equipe está liberado para sair.
/// A portaria vê a lista do dia e sabe que foi o gestor quem aprovou.
class DialogLiberacaoSaida extends StatefulWidget {
  final List<ColaboradorModel> equipe;
  final ApiService api;
  const DialogLiberacaoSaida({super.key, required this.equipe, required this.api});

  @override
  State<DialogLiberacaoSaida> createState() => _DialogLiberacaoSaidaState();
}

class _DialogLiberacaoSaidaState extends State<DialogLiberacaoSaida> {
  ColaboradorModel? _colab;
  DateTime _data = DateTime.now();
  TimeOfDay? _horario;
  final _motivo = TextEditingController();
  bool _enviando = false;
  String? _erro;

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  String _fmt(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  Future<void> _enviar() async {
    if (_colab == null) {
      setState(() => _erro = 'Escolha o colaborador.');
      return;
    }
    setState(() {
      _enviando = true;
      _erro = null;
    });
    try {
      await widget.api.liberacaoSaidaCriar(
        colaboradorId: _colab!.id,
        data: _data,
        horario: _horario,
        motivo: _motivo.text.trim(),
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      final t = '$e';
      // Mensagens amigáveis vêm do servidor (raise exception ...).
      final m = RegExp(r'message: ([^,}]+)').firstMatch(t)?.group(1) ?? t.replaceFirst('Exception: ', '');
      setState(() {
        _erro = m;
        _enviando = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Aprovar liberação de saída',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 16)),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(10)),
              child: Text(
                  'Use quando um colaborador da sua equipe precisar sair no meio do expediente. '
                  'Esta aprovação aparece na portaria, para ela ter certeza de que foi o gestor que liberou.',
                  style: GoogleFonts.poppins(fontSize: 12, color: AppColors.dark)),
            ),
            const SizedBox(height: 14),
            Autocomplete<ColaboradorModel>(
              displayStringForOption: (c) => c.nome,
              optionsBuilder: (v) {
                final q = v.text.trim().toLowerCase();
                final l = q.isEmpty
                    ? widget.equipe
                    : widget.equipe.where((c) => c.nome.toLowerCase().contains(q) || c.matricula.contains(q));
                return l.take(30);
              },
              onSelected: (c) => setState(() => _colab = c),
              fieldViewBuilder: (_, ctrl, focus, __) => TextField(
                controller: ctrl,
                focusNode: focus,
                onChanged: (_) => _colab = null,
                style: GoogleFonts.poppins(fontSize: 13),
                decoration: InputDecoration(
                  labelText: 'Colaborador *',
                  hintText: 'Busque pelo nome ou matrícula',
                  isDense: true,
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              optionsViewBuilder: (ctx, onSelected, options) => Align(
                alignment: Alignment.topLeft,
                child: Material(
                  elevation: 4,
                  borderRadius: BorderRadius.circular(10),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 240, maxWidth: 300),
                    child: ListView(
                      padding: EdgeInsets.zero,
                      shrinkWrap: true,
                      children: [
                        for (final c in options)
                          ListTile(
                            dense: true,
                            title: Text(c.nome, style: GoogleFonts.poppins(fontSize: 13)),
                            subtitle: Text('Matrícula ${c.matricula} · ${c.setor ?? ''}',
                                style: GoogleFonts.poppins(fontSize: 11, color: AppColors.cinzaTexto)),
                            onTap: () => onSelected(c),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () async {
                final hoje = DateTime.now();
                final d = await showDatePicker(
                  context: context,
                  initialDate: _data,
                  firstDate: hoje.subtract(const Duration(days: 1)),
                  lastDate: hoje.add(const Duration(days: 30)),
                  helpText: 'Dia da liberação',
                );
                if (d != null) setState(() => _data = d);
              },
              icon: const Icon(Icons.event_rounded, size: 18),
              label: Text('Dia: ${_fmt(_data)}', style: GoogleFonts.poppins(fontSize: 13)),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                final t = await showTimePicker(
                    context: context, initialTime: _horario ?? TimeOfDay.now(), helpText: 'Horário de saída');
                if (t != null) setState(() => _horario = t);
              },
              icon: const Icon(Icons.schedule_rounded, size: 18),
              label: Text(_horario == null ? 'Horário (opcional)' : _horario!.format(context),
                  style: GoogleFonts.poppins(fontSize: 13)),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _motivo,
              maxLines: 2,
              maxLength: 200,
              style: GoogleFonts.poppins(fontSize: 13),
              decoration: InputDecoration(
                labelText: 'Motivo (opcional)',
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
            if (_erro != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(_erro!, style: GoogleFonts.poppins(fontSize: 12, color: AppColors.erro)),
              ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: _enviando ? null : () => Navigator.pop(context, false), child: const Text('Cancelar')),
        ElevatedButton(
          onPressed: _enviando ? null : _enviar,
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.laranja, foregroundColor: Colors.white),
          child: _enviando
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Text('Aprovar liberação'),
        ),
      ],
    );
  }
}
