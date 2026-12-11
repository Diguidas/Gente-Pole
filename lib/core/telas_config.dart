import 'package:flutter/foundation.dart';
import '../services/api_service.dart';

/// Áreas/telas desligadas pelo admin no painel (Plataforma > Telas e módulos, tabela `tela_config`).
/// As chaves são os ids das telas do painel web (ex.: 'lojinha_colab', 'atestado_colab', área 'gestor').
class TelasConfig extends ChangeNotifier {
  TelasConfig._();
  static final TelasConfig instance = TelasConfig._();

  Set<String> _off = {};
  // Telas bloqueadas só para a pessoa logada (usuarios_admin.telas_bloqueadas).
  Set<String> _pessoa = {};
  bool carregado = false;

  Future<void> carregar() async {
    try {
      final l = await ApiService().telasConfigListar();
      _off = {for (final r in l) '${r['chave']}'};
    } catch (_) {
      // sem a tabela / sem rede: nada é escondido por erro
    }
    try {
      _pessoa = await ApiService().telasBloqueadasDaPessoa();
    } catch (_) {
      // sem coluna / sem rede: nada é escondido por erro
    }
    carregado = true;
    notifyListeners();
  }

  /// Desligada para todos ou bloqueada para esta pessoa.
  bool desligada(String chave) => _off.contains(chave) || _pessoa.contains(chave);
}

/// Título do botão em Serviços -> chave da tela/área no painel.
const chaveTelaPorTitulo = <String, String>{
  'Gestão de Equipe': 'gestor',
  'Lojinha': 'lojinha_colab',
  'Bazar Sustentável': 'bazar_sustentavel_colab',
  'Comercial': 'comercial_colab',
  'Locomoção': 'meus_veiculos_colab',
  'Visitantes': 'visitantes_colab',
  'Parabéns': 'aniversariantes_colab',
  'Polecoin': 'polens_colab',
  'Pesquisas': 'pesquisas_colab',
  'Elogiar': 'elogiar_colab',
  'Cardápio do Refeitório': 'cardapio_colab',
  'Reserva de Salas': 'reserva_salas_colab',
  'Eu Crio Oportunidades': 'eu_crio_oportunidades_colab',
  'Fale com a Gente': 'ouvidoria_colab',
  'Performance': 'performance_colab',
  'Treinamento & Desenvolvimento': 'treinamento_colab',
  'Solicitações': 'solicitacoes_colab',
  'Chamados de TI': 'abrir_chamado_ti_colab',
  'Contracheque': 'contracheque_colab',
  'Atestado': 'atestado_colab',
  'Atualização cadastral': 'atualizacao_cadastral_colab',
  'Documentos Institucionais': 'documentos_institucionais_colab',
  'Manual de Uso': 'manual_uso_colab',
  'Acesso Rápido': 'acesso_rapido_colab',
};
