import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/app_theme.dart';
import '../../services/api_service.dart';

const int limiteAnexoNotaBytes = 10 * 1024 * 1024;

/// Arquivo escolhido para uma anotação, ainda não enviado.
class AnexoNotaPendente {
  final String nome;
  final Uint8List bytes;
  const AnexoNotaPendente(this.nome, this.bytes);
  bool get ehImagem {
    final n = nome.toLowerCase();
    return n.endsWith('.png') || n.endsWith('.jpg') || n.endsWith('.jpeg') || n.endsWith('.webp') || n.endsWith('.gif');
  }
}

/// Abre o seletor; devolve null se cancelou. Avisa por SnackBar se passar de 10 MB.
Future<AnexoNotaPendente?> escolherAnexoNota(BuildContext context) async {
  final r = await FilePicker.platform.pickFiles(withData: true);
  if (r == null || r.files.isEmpty) return null;
  final f = r.files.first;
  final bytes = f.bytes;
  if (bytes == null) return null;
  if (bytes.length > limiteAnexoNotaBytes) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Arquivo acima de 10 MB.')));
    }
    return null;
  }
  return AnexoNotaPendente(f.name, bytes);
}

/// Faz o upload dos pendentes e devolve a lista no formato da coluna `anexos`.
Future<List<Map<String, String>>> enviarAnexosNota(
    ApiService api, List<AnexoNotaPendente> pendentes) async {
  final out = <Map<String, String>>[];
  for (final a in pendentes) {
    final url = await api.uploadAnexoSolicitacao(a.bytes, a.nome);
    out.add({'nome': a.nome, 'url': url});
  }
  return out;
}

/// Anexos escolhidos, com miniatura/nome e botão de remover.
class AnexosNotaPendentesView extends StatelessWidget {
  final List<AnexoNotaPendente> anexos;
  final void Function(AnexoNotaPendente) aoRemover;
  const AnexosNotaPendentesView({super.key, required this.anexos, required this.aoRemover});

  @override
  Widget build(BuildContext context) {
    if (anexos.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Wrap(spacing: 6, runSpacing: 6, children: [
        for (final a in anexos)
          Container(
            constraints: const BoxConstraints(maxWidth: 240),
            padding: const EdgeInsets.fromLTRB(6, 4, 2, 4),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (a.ehImagem)
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: Image.memory(a.bytes, width: 28, height: 28, fit: BoxFit.cover),
                )
              else
                const Icon(Icons.insert_drive_file_outlined, size: 20, color: AppColors.cinzaTexto),
              const SizedBox(width: 6),
              Flexible(
                child: Text(a.nome,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(fontSize: 11.5, color: AppColors.dark)),
              ),
              InkWell(
                onTap: () => aoRemover(a),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.close_rounded, size: 16, color: AppColors.cinzaTexto),
                ),
              ),
            ]),
          ),
      ]),
    );
  }
}

/// Lê `anexos` (jsonb) de uma nota.
List<Map<String, String>> anexosDaNota(Map<String, dynamic> nota) {
  final raw = nota['anexos'];
  if (raw is! List) return const [];
  return [
    for (final a in raw)
      if (a is Map && (a['url'] ?? '').toString().isNotEmpty)
        {'nome': (a['nome'] ?? 'Anexo').toString(), 'url': a['url'].toString()}
  ];
}

/// Botões "Ver anexo" de uma nota.
class AnexosDaNotaView extends StatelessWidget {
  final Map<String, dynamic> nota;
  const AnexosDaNotaView({super.key, required this.nota});

  @override
  Widget build(BuildContext context) {
    final lista = anexosDaNota(nota);
    if (lista.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(spacing: 6, runSpacing: 2, children: [
        for (final a in lista)
          TextButton.icon(
            onPressed: () => launchUrl(Uri.parse(a['url']!), mode: LaunchMode.externalApplication),
            icon: const Icon(Icons.attach_file_rounded, size: 16),
            label: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 200),
              child: Text('Ver anexo · ${a['nome']}', overflow: TextOverflow.ellipsis),
            ),
            style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                minimumSize: const Size(0, 30),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: GoogleFonts.poppins(fontSize: 11.5, fontWeight: FontWeight.w600)),
          ),
      ]),
    );
  }
}
