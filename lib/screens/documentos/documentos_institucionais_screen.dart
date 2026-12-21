import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/app_theme.dart';
import '../../services/api_service.dart';
import '../../services/api_service_documentos.dart';
import '../../widgets/popup_documento.dart';

class DocumentosInstitucionaisScreen extends StatefulWidget {
  const DocumentosInstitucionaisScreen({super.key});

  @override
  State<DocumentosInstitucionaisScreen> createState() => _DocumentosInstitucionaisScreenState();
}

class _DocumentosInstitucionaisScreenState extends State<DocumentosInstitucionaisScreen> {
  final _api = ApiService();
  List<Map<String, dynamic>> _documentos = [];
  bool _carregando = true;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    setState(() => _carregando = true);
    try {
      final lista = await _api.documentosParaMim();
      if (!mounted) return;
      setState(() {
        _documentos = lista;
        _carregando = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _carregando = false);
    }
  }

  Future<void> _abrirUrl(String? url) async {
    final uri = url == null ? null : Uri.tryParse(url);
    var ok = false;
    if (uri != null) {
      try {
        ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {}
    }
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Não foi possível abrir o documento.')));
    }
  }

  /// Pendente que pede resposta: abre o fluxo de aceite/assinatura. Os demais abrem o arquivo.
  Future<void> _tocar(Map<String, dynamic> doc) async {
    if (doc['pendente'] == true) {
      final respondeu = await PopupDocumento.responder(context, doc);
      if (respondeu) _carregar();
      return;
    }
    // Já assinado: abre o PDF assinado (documento + página da assinatura), se já estiver pronto.
    final pdf = doc['pdf_final_path'] as String?;
    if (doc['decisao'] == 'assinou' && pdf != null && pdf.isNotEmpty) {
      final url = await _api.linkArquivoDocumento('documentos-assinados', pdf);
      if (url != null) return _abrirUrl(url);
    }
    await _abrirUrl(doc['arquivo_url'] as String?);
  }

  Future<void> _verAssinatura(Map<String, dynamic> doc) async {
    final path = doc['assinatura_path'] as String?;
    if (path == null || path.isEmpty) return;
    final url = await _api.linkArquivoDocumento('assinaturas-documentos', path);
    if (!mounted || url == null) return;
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Sua assinatura'),
        content: Container(
          color: Colors.white,
          child: Image.network(url, fit: BoxFit.contain),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fechar')),
        ],
      ),
    );
  }

  String _data(dynamic v) {
    final d = DateTime.tryParse('${v ?? ''}')?.toLocal();
    if (d == null) return '';
    String p(int n) => n.toString().padLeft(2, '0');
    return '${p(d.day)}/${p(d.month)}/${d.year} ${p(d.hour)}:${p(d.minute)}';
  }

  /// (texto, cor) da situação do documento para mim, ou null se é só consulta.
  (String, Color)? _situacao(Map<String, dynamic> doc) {
    if (doc['pendente'] == true) {
      return ('Aguardando você', const Color(0xFFF59E0B));
    }
    return switch ('${doc['decisao'] ?? ''}') {
      'assinou' => ('Assinado em ${_data(doc['decidido_em'])}', const Color(0xFF16A34A)),
      'aceitou' => ('Aceito em ${_data(doc['decidido_em'])}', const Color(0xFF16A34A)),
      'recusou' => ('Você informou que não concorda', const Color(0xFFDC2626)),
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.laranja,
        foregroundColor: Colors.white,
        title: Text('Documentos Institucionais',
            style: GoogleFonts.poppins(
                fontSize: 18, fontWeight: FontWeight.w700, color: Colors.white)),
        centerTitle: false,
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : _documentos.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.folder_outlined, size: 56, color: Color(0xFFCBD5E1)),
                      const SizedBox(height: 12),
                      Text('Nenhum documento disponível ainda.',
                          style: GoogleFonts.poppins(fontSize: 14, color: AppColors.cinzaTexto)),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _carregar,
                  child: ListView.separated(
                    padding: const EdgeInsets.all(20),
                    itemCount: _documentos.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (_, i) {
                      final doc = _documentos[i];
                      final sit = _situacao(doc);
                      return GestureDetector(
                        onTap: () => _tocar(doc),
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                  color: Colors.black.withOpacity(0.05),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2)),
                            ],
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: AppColors.laranja.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(
                                    doc['exige_assinatura'] == true
                                        ? Icons.draw_outlined
                                        : Icons.description_outlined,
                                    color: AppColors.laranja),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(doc['nome'] as String? ?? '',
                                        style: GoogleFonts.poppins(
                                            fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.dark)),
                                    if (sit != null)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 3),
                                        child: Text(sit.$1,
                                            style: GoogleFonts.poppins(
                                                fontSize: 12, fontWeight: FontWeight.w600, color: sit.$2)),
                                      ),
                                    if (doc['pendente'] == true &&
                                        ((doc['refazer_motivo'] as String?) ?? '').isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 2),
                                        child: Text('RH: ${doc['refazer_motivo']}',
                                            style: GoogleFonts.poppins(
                                                fontSize: 11, color: AppColors.cinzaTexto)),
                                      ),
                                  ],
                                ),
                              ),
                              if (doc['decisao'] == 'assinou' &&
                                  ((doc['assinatura_path'] as String?) ?? '').isNotEmpty)
                                IconButton(
                                  tooltip: 'Ver minha assinatura',
                                  onPressed: () => _verAssinatura(doc),
                                  icon: const Icon(Icons.draw_outlined, color: AppColors.cinzaTexto, size: 20),
                                ),
                              Icon(
                                  doc['pendente'] == true
                                      ? Icons.chevron_right_rounded
                                      : Icons.download_outlined,
                                  color: AppColors.cinzaTexto,
                                  size: 20),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}
