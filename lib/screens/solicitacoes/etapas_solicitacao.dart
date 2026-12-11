import 'package:flutter/material.dart';

/// Cache dos passos configurados no painel para cada tipo de solicitação (nome e cor).
/// Carregue uma vez com [carregar]; sem cache, vale o nome padrão do passo.
class EtapasSolicitacao {
  EtapasSolicitacao._();
  static final EtapasSolicitacao instance = EtapasSolicitacao._();

  final Map<String, Map<String, dynamic>> _porTipoChave = {};
  final Map<String, Map<String, dynamic>> _porChave = {};

  Future<void> carregar(Future<List<Map<String, dynamic>>> Function() listar) async {
    try {
      final todas = await listar();
      _porTipoChave.clear();
      _porChave.clear();
      for (final e in todas) {
        _porTipoChave['${e['tipo']}|${e['chave']}'] = e;
        _porChave.putIfAbsent('${e['chave']}', () => e);
      }
    } catch (_) {}
  }

  Map<String, dynamic>? buscar(String chave, [String? tipo]) =>
      (tipo == null ? null : _porTipoChave['$tipo|$chave']) ?? _porChave[chave];

  static Color cor(String? hex) {
    final h = (hex ?? '').replaceAll('#', '').trim();
    final v = int.tryParse(h.length == 6 ? 'FF$h' : h, radix: 16);
    return Color(v ?? 0xFF2563EB);
  }

  /// Tag da validação do solicitante (null = sem tag).
  static (String, Color)? tagValidacao(String? validacao) => switch (validacao) {
        'aguardando' => ('Aguardando a sua validação', const Color(0xFF7C3AED)),
        'validado' => ('Validado', const Color(0xFF16A34A)),
        'nao_validado' => ('Não validado', const Color(0xFFDC2626)),
        _ => null,
      };
}

/// Rótulos dos tipos de solicitação (para os cards e avisos).
const Map<String, String> rotulosTiposSolicitacao = {
  'adesao_beneficio': 'Adesão de Benefício',
  'kpi': 'KPI',
  'beneficio_fixo': 'Adesão de Benefício (Fixo Mensal)',
  'valor_extra': 'Valor Extra',
  'apontamento_beneficios': 'Apontamento de Benefícios Mensal',
  'comunicado_interno': 'Comunicação Interna',
  'incentivo_educacional': 'Incentivo Educacional',
  'cracha': 'Crachá',
  'reembolso_sesmt': 'Reembolso SESMT',
  'moveis_administrativos': 'Móveis Administrativos',
  'manutencao_predial': 'Manutenção Predial',
  'rota': 'Rota',
  'swile': 'Swile',
  'treinamento': 'Treinamento',
  'uber': 'Uber',
  'uber_fixo': 'Uber Fixo',
  'adiantamento_13': 'Adiantamento de 13º',
};
