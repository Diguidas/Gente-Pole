import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../core/app_theme.dart';
import '../screens/massoterapia/massoterapia_screen.dart';
import '../screens/nutricionista/nutricionista_screen.dart';
import '../services/api_service.dart';

/// Card do feed: lembra que um atendimento (massoterapia/nutrição) foi
/// registrado pela profissional e espera a assinatura do colaborador. Ao tocar,
/// abre a tela do serviço já na aba "Meus agendamentos". Some sozinho quando
/// não há nada para assinar.
class AssinaturaPendenteCard extends StatefulWidget {
  const AssinaturaPendenteCard({super.key});

  @override
  State<AssinaturaPendenteCard> createState() => _AssinaturaPendenteCardState();
}

class _AssinaturaPendenteCardState extends State<AssinaturaPendenteCard> {
  final _api = ApiService();
  List<Map<String, dynamic>> _pendentes = [];

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    final p = await _api.listarAssinaturasPendentes();
    if (mounted) setState(() => _pendentes = p);
  }

  @override
  Widget build(BuildContext context) {
    if (_pendentes.isEmpty) return const SizedBox.shrink();
    const cor = Color(0xFFF59E0B);
    return Column(
      children: [
        for (final a in _pendentes)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => a['tipo'] == 'nutricao'
                        ? const NutricionistaScreen()
                        : const MassoterapiaScreen(),
                  ),
                );
                _carregar();
              },
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cor.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: cor.withOpacity(0.45)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: cor.withOpacity(0.18),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.draw_outlined, color: cor),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            a['tipo'] == 'nutricao'
                                ? 'Assine sua consulta com a nutricionista'
                                : 'Assine seu atendimento de massoterapia',
                            style: GoogleFonts.poppins(
                                fontSize: 13.5, fontWeight: FontWeight.w700),
                          ),
                          Text(
                            'Foi registrado às ${(a['horario'] as String).substring(0, 5)}. Toque para assinar e concluir.',
                            style: GoogleFonts.poppins(
                                fontSize: 12, color: AppColors.cinzaTexto),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.arrow_forward_ios_rounded,
                        size: 14, color: AppColors.cinzaTexto),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
