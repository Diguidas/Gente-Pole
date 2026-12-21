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

  Future<void>? _carregando;

  /// Garante a carga (uma só vez; reaproveita a que estiver em andamento). Use antes de decidir o que mostrar
  /// em telas que não passam por Serviços (Bem na Pole, atalhos, Gestão, deep links).
  Future<void> garantirCarregado() {
    if (carregado) return Future.value();
    return _carregando ??= carregar().whenComplete(() => _carregando = null);
  }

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

/// Id do atalho (atalhos_registry) -> chave da tela no painel.
const chaveTelaPorAtalho = <String, String>{
  'lojinha': 'lojinha_colab',
  'pesquisas': 'pesquisas_colab',
  'cardapio': 'cardapio_colab',
  'reserva_salas': 'reserva_salas_colab',
  'massoterapia': 'massoterapia_colab',
  'nutricionista': 'nutricionista_colab',
  'fisioterapia': 'fisioterapia_colab',
  'plantao_psicologico': 'plantao_psicologico_colab',
  'conexoes_do_bem': 'conexoes_do_bem_colab',
  'eu_crio_oportunidades': 'eu_crio_oportunidades_colab',
  'ouvidoria': 'ouvidoria_colab',
  'chamado_ti': 'abrir_chamado_ti_colab',
  'contracheque': 'contracheque_colab',
  'meus_veiculos': 'meus_veiculos_colab',
  'visitantes': 'visitantes_colab',
  'solicitacoes': 'solicitacoes_colab',
  'atualizacao_cadastral': 'atualizacao_cadastral_colab',
};

/// Destino do banner / rota de push -> chave da tela no painel.
const chaveTelaPorDestino = <String, String>{
  'contracheque': 'contracheque_colab',
  'lojinha': 'lojinha_colab',
  'pesquisas': 'pesquisas_colab',
  'cardapio': 'cardapio_colab',
  'reserva_salas': 'reserva_salas_colab',
  'ouvidoria': 'ouvidoria_colab',
  'atestado': 'atestado_colab',
  'solicitacoes': 'solicitacoes_colab',
  'performance': 'performance_colab',
  'documentos': 'documentos_institucionais_colab',
  'bazar': 'bazar_sustentavel_colab',
  'locomocao': 'meus_veiculos_colab',
  'visitantes': 'visitantes_colab',
  'massoterapia': 'massoterapia_colab',
  'nutricionista': 'nutricionista_colab',
  'fisioterapia': 'fisioterapia_colab',
  'mapa_talentos': 'mapa_talentos_colab',
};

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
