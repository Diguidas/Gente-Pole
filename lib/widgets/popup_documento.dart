import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/app_theme.dart';
import '../services/api_service.dart';
import '../services/api_service_documentos.dart';
import 'assinatura_pad.dart';

/// Pop-up de documento institucional (aceite / assinatura), mostrado ao abrir o
/// app para quem ainda não respondeu. Se o documento for obrigatório, o app só
/// libera depois que a pessoa assina/aceita OU informa que não concorda (o RH é
/// avisado no painel). Também é usado pela tela de Documentos para responder.
class PopupDocumento {
  PopupDocumento._();

  static bool _aberto = false;

  /// Abre, um por vez, os documentos pendentes que pedem pop-up.
  static Future<void> verificar(BuildContext context) async {
    if (_aberto) return;
    List<Map<String, dynamic>> pendentes;
    try {
      pendentes = await ApiService().documentosPopupPendentes();
    } catch (_) {
      return; // sem internet não pode trancar o app
    }
    // Obrigatórios primeiro.
    pendentes.sort((a, b) =>
        (b['bloqueia_app'] == true ? 1 : 0) - (a['bloqueia_app'] == true ? 1 : 0));
    _aberto = true;
    try {
      for (final d in pendentes) {
        if (!context.mounted) return;
        await responder(context, d);
      }
    } finally {
      _aberto = false;
    }
  }

  /// Abre o fluxo de resposta de um documento. Devolve true se a pessoa respondeu.
  static Future<bool> responder(
      BuildContext context, Map<String, dynamic> doc) async {
    final r = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DocumentoDialog(doc: doc),
    );
    return r == true;
  }
}

class _DocumentoDialog extends StatefulWidget {
  final Map<String, dynamic> doc;
  const _DocumentoDialog({required this.doc});

  @override
  State<_DocumentoDialog> createState() => _DocumentoDialogState();
}

class _DocumentoDialogState extends State<_DocumentoDialog> {
  bool _leu = false;
  bool _concordo = false;
  bool _enviando = false;

  Map<String, dynamic> get d => widget.doc;
  bool get _bloqueia => d['bloqueia_app'] == true;
  bool get _assinatura => d['exige_assinatura'] == true;
  bool get _aceite => d['exige_aceite'] == true || _assinatura;
  bool get _soCiencia => !_aceite;

  Future<void> _ler() async {
    final url = d['arquivo_url'] as String?;
    final uri = url == null ? null : Uri.tryParse(url);
    var ok = false;
    if (uri != null) {
      try {
        ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {}
    }
    if (!mounted) return;
    if (ok) {
      setState(() => _leu = true);
    } else {
      _msg('Não foi possível abrir o documento.');
    }
  }

  void _msg(String m) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(m)));

  Future<void> _enviar(Future<void> Function() acao) async {
    setState(() => _enviando = true);
    try {
      await acao();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _enviando = false);
      _msg('$e'.replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _assinar() async {
    final a = await coletarAssinaturaDocumento(
      context,
      titulo: 'Assinar documento',
      subtitulo: 'Assine como você assina seus documentos, com o dedo.',
    );
    if (a == null || !mounted) return;
    await _enviar(() => ApiService().decidirDocumento(
          documentoId: (d['id'] as num).toInt(),
          decisao: 'assinou',
          assinaturaPng: a.png,
          metricas: a.metricas,
        ));
  }

  Future<void> _aceitar() => _enviar(() => ApiService().decidirDocumento(
        documentoId: (d['id'] as num).toInt(),
        decisao: 'aceitou',
      ));

  Future<void> _ciente() => _enviar(() => ApiService().decidirDocumento(
        documentoId: (d['id'] as num).toInt(),
        decisao: 'ciente',
      ));

  Future<void> _naoConcordo() async {
    final ctrl = TextEditingController();
    final motivo = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Não concordo'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text(
              'O RH será avisado e vai falar com você. O app é liberado e a sua resposta fica registrada.'),
          const SizedBox(height: 12),
          TextField(
            controller: ctrl,
            maxLines: 3,
            maxLength: 300,
            decoration: const InputDecoration(
                labelText: 'Motivo (opcional)', border: OutlineInputBorder()),
          ),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Voltar')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade700,
                foregroundColor: Colors.white),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    if (motivo == null || !mounted) return;
    await _enviar(() => ApiService().decidirDocumento(
          documentoId: (d['id'] as num).toInt(),
          decisao: 'recusou',
          motivo: motivo,
        ));
  }

  @override
  Widget build(BuildContext context) {
    final refazer = (d['refazer_motivo'] as String?)?.trim() ?? '';
    final podeResponder = !_aceite || (_leu && _concordo);
    return PopScope(
      canPop: !_bloqueia,
      child: Dialog(
        insetPadding: const EdgeInsets.all(20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.85),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                        color: AppColors.laranja.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(12)),
                    child: Icon(
                        _assinatura
                            ? Icons.draw_outlined
                            : Icons.description_outlined,
                        color: AppColors.laranja),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text('${d['nome'] ?? 'Documento'}',
                        style: AppTextStyles.tituloMedio),
                  ),
                ]),
                const SizedBox(height: 14),
                if (refazer.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(10)),
                    child: Text('Recado do RH: $refazer',
                        style: AppTextStyles.corpoMenor),
                  ),
                Text(
                  _soCiencia
                      ? 'Há um documento da empresa para você.'
                      : _assinatura
                          ? 'Leia o documento, confirme que concorda e assine na tela.'
                          : 'Leia o documento e confirme que concorda.',
                  style: AppTextStyles.corpoNormal,
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: _enviando ? null : _ler,
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  label: Text(_leu ? 'Abrir de novo' : 'Ler o documento'),
                ),
                if (_aceite) ...[
                  const SizedBox(height: 8),
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: (!_leu || _enviando)
                        ? null
                        : () => setState(() => _concordo = !_concordo),
                    child: Row(children: [
                      Checkbox(
                        value: _concordo,
                        activeColor: AppColors.magenta,
                        onChanged: (!_leu || _enviando)
                            ? null
                            : (v) => setState(() => _concordo = v ?? false),
                      ),
                      Expanded(
                        child: Text(
                            _leu
                                ? 'Li e concordo com o documento'
                                : 'Abra o documento para poder aceitar',
                            style: AppTextStyles.corpoNormal),
                      ),
                    ]),
                  ),
                ],
                const SizedBox(height: 10),
                if (_enviando)
                  const Center(
                      child: Padding(
                          padding: EdgeInsets.all(8),
                          child: CircularProgressIndicator(
                              color: AppColors.magenta)))
                else ...[
                  if (_soCiencia)
                    ElevatedButton(
                      onPressed: _ciente,
                      style: _estiloPrimario(),
                      child: const Text('Entendi'),
                    )
                  else
                    ElevatedButton.icon(
                      onPressed: podeResponder
                          ? (_assinatura ? _assinar : _aceitar)
                          : null,
                      icon: Icon(_assinatura ? Icons.draw : Icons.check),
                      label: Text(_assinatura
                          ? 'Li e aceito — assinar'
                          : 'Li e aceito'),
                      style: _estiloPrimario(),
                    ),
                  if (_aceite)
                    TextButton(
                      onPressed: _naoConcordo,
                      child: Text('Não concordo, falar com o RH',
                          style: GoogleFonts.poppins(
                              color: Colors.red.shade700,
                              fontWeight: FontWeight.w600,
                              fontSize: 13)),
                    ),
                  if (!_bloqueia)
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: Text('Responder depois',
                          style: GoogleFonts.poppins(
                              color: AppColors.cinzaTexto, fontSize: 13)),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  ButtonStyle _estiloPrimario() => ElevatedButton.styleFrom(
        backgroundColor: AppColors.magenta,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      );
}
