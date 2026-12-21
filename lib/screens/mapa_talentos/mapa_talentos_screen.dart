import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'mapa_talentos_colab.dart';

/// DNA da Gente no app: "Você" (o próprio mapa e o Match) ou, para o gestor, a equipe.
class MapaTalentosScreen extends StatelessWidget {
  final bool soEquipe;
  const MapaTalentosScreen({super.key, this.soEquipe = false});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FC),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F766E),
        foregroundColor: Colors.white,
        title: Text('DNA da Gente',
            style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.w700, color: Colors.white)),
        centerTitle: false,
      ),
      body: MapaTalentosColabScreen(soEquipe: soEquipe),
    );
  }
}
