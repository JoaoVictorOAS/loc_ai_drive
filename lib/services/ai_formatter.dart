import 'dart:convert';

import '../models/app_settings.dart';
import '../models/location_entry.dart';

class AiContextFormatter {
  const AiContextFormatter._();

  static const String currentJsonFileName = 'current_location.json';
  static const String historyJsonlFileName = 'location_history.jsonl';
  static const String summaryMarkdownFileName = 'location_summary.md';

  static String buildCurrentLocationJson(
    LocationEntry latest, {
    AppSettings? settings,
    int? totalEntries,
  }) {
    final encoder = const JsonEncoder.withIndent('  ');
    final deviceLabel = settings?.deviceLabel.trim() ?? '';

    final payload = <String, dynamic>{
      'schema_version': '1.0',
      'updated_at_utc': latest.timestampUtc.toUtc().toIso8601String(),
      'local_time': latest.localTimestampIso,
      'coordinates': <String, dynamic>{
        'latitude': double.parse(latest.latitude.toStringAsFixed(6)),
        'longitude': double.parse(latest.longitude.toStringAsFixed(6)),
        if (latest.accuracyMeters != null)
          'accuracy_meters': double.parse(
            latest.accuracyMeters!.toStringAsFixed(1),
          ),
        if (latest.altitudeMeters != null)
          'altitude_meters': double.parse(
            latest.altitudeMeters!.toStringAsFixed(1),
          ),
        if (latest.speedMps != null)
          'speed_mps': double.parse(latest.speedMps!.toStringAsFixed(2)),
        if (latest.headingDegrees != null)
          'heading_degrees': double.parse(
            latest.headingDegrees!.toStringAsFixed(1),
          ),
      },
      'address_components': <String, dynamic>{
        'street': latest.street,
        'neighborhood': latest.neighborhood,
        'city': latest.city,
        'state': latest.state,
        'country': latest.country,
        'postal_code': latest.postalCode,
      }..removeWhere((_, value) => value == null || value.toString().trim().isEmpty),
      'formatted_address': latest.displayAddress,
      'google_maps_url': latest.googleMapsUrl,
      if (latest.note != null && latest.note!.trim().isNotEmpty)
        'note': latest.note!.trim(),
      'source': latest.source,
      if (deviceLabel.isNotEmpty) 'device_label': deviceLabel,
      if (settings != null) 'sync_interval_minutes': settings.intervalMinutes,
      'total_recorded_points': ?totalEntries,
      'ai_context_hint':
          'Este arquivo representa a última localização conhecida do usuário. '
          'Use coordinates e formatted_address para perguntas sobre onde o usuário está, '
          'clima local, fuso horário, rotas ou recomendações próximas. '
          'Verifique updated_at_utc antes de assumir que o usuário ainda está no local.',
    };

    return '${encoder.convert(payload)}\n';
  }

  static String buildHistoryJsonl(List<LocationEntry> entries) {
    if (entries.isEmpty) return '';
    final sorted = List<LocationEntry>.from(entries)
      ..sort((a, b) => a.timestampUtc.compareTo(b.timestampUtc));
    final buffer = StringBuffer();
    for (final entry in sorted) {
      buffer.writeln(jsonEncode(entry.toAiJson()));
    }
    return buffer.toString();
  }

  static String buildSummaryMarkdown(
    List<LocationEntry> entries, {
    AppSettings? settings,
  }) {
    final effectiveSettings = settings ?? const AppSettings();
    final sortedDesc = List<LocationEntry>.from(entries)
      ..sort((a, b) => b.timestampUtc.compareTo(a.timestampUtc));

    if (sortedDesc.isEmpty) {
      final nowUtc = DateTime.now().toUtc().toIso8601String();
      return '''---
updated_at_utc: "$nowUtc"
total_records: 0
interval_minutes: ${effectiveSettings.intervalMinutes}
current_location: ""
---

# Contexto de Localização para IA

Nenhum registro de localização salvo até o momento.
''';
    }

    final latest = sortedDesc.first;
    final maxEntries = effectiveSettings.summaryMaxEntries;
    final recent = sortedDesc.take(maxEntries).toList();
    final deviceLabel = effectiveSettings.deviceLabel.trim();

    final buffer = StringBuffer()
      ..writeln('---')
      ..writeln('updated_at_utc: "${latest.timestampUtc.toUtc().toIso8601String()}"')
      ..writeln('total_records: ${sortedDesc.length}')
      ..writeln('interval_minutes: ${effectiveSettings.intervalMinutes}')
      ..writeln('current_location: "${_escapeYaml(latest.displayAddress)}"')
      ..writeln(
        'current_coordinates: "${latest.latitude.toStringAsFixed(6)}, ${latest.longitude.toStringAsFixed(6)}"',
      )
      ..writeln('google_maps_url: "${latest.googleMapsUrl}"');
    if (deviceLabel.isNotEmpty) {
      buffer.writeln('device_label: "${_escapeYaml(deviceLabel)}"');
    }
    buffer
      ..writeln('---')
      ..writeln()
      ..writeln('# Localização Atual')
      ..writeln()
      ..writeln('- **Endereço:** ${latest.displayAddress}')
      ..writeln(
        '- **Coordenadas:** `${latest.latitude.toStringAsFixed(6)}, ${latest.longitude.toStringAsFixed(6)}`',
      )
      ..writeln('- **Data/Hora local:** ${latest.localTimestampIso}')
      ..writeln('- **Data/Hora UTC:** ${latest.timestampUtc.toUtc().toIso8601String()}');
    if (latest.accuracyMeters != null) {
      buffer.writeln(
        '- **Precisão:** ±${latest.accuracyMeters!.toStringAsFixed(0)} m',
      );
    }
    buffer
      ..writeln('- **Mapa:** ${latest.googleMapsUrl}')
      ..writeln('- **Origem:** ${latest.sourceLabel}');
    if (latest.note != null && latest.note!.trim().isNotEmpty) {
      buffer.writeln('- **Nota:** ${latest.note!.trim()}');
    }
    if (deviceLabel.isNotEmpty) {
      buffer.writeln('- **Dispositivo:** $deviceLabel');
    }

    buffer
      ..writeln()
      ..writeln('# Histórico Recente')
      ..writeln();

    if (sortedDesc.length > maxEntries) {
      buffer
        ..writeln(
          '_Exibindo os $maxEntries registros mais recentes de ${sortedDesc.length} no total._',
        )
        ..writeln();
    }

    final groupedByDay = <String, List<LocationEntry>>{};
    for (final entry in recent) {
      groupedByDay.putIfAbsent(entry.localDateKey, () => []).add(entry);
    }

    for (final dayEntry in groupedByDay.entries) {
      buffer
        ..writeln('## ${dayEntry.key}')
        ..writeln();
      for (final item in dayEntry.value) {
        final local = item.localTimestamp;
        final hh = local.hour.toString().padLeft(2, '0');
        final mm = local.minute.toString().padLeft(2, '0');
        final coords =
            '${item.latitude.toStringAsFixed(5)}, ${item.longitude.toStringAsFixed(5)}';
        final noteSuffix = (item.note != null && item.note!.trim().isNotEmpty)
            ? ' — _Nota: ${item.note!.trim()}_'
            : '';
        final accuracySuffix = item.accuracyMeters != null
            ? ' (±${item.accuracyMeters!.toStringAsFixed(0)}m)'
            : '';
        buffer.writeln(
          '- **$hh:$mm** — ${item.displayAddress} (`$coords`)$accuracySuffix$noteSuffix',
        );
      }
      buffer.writeln();
    }

    return buffer.toString();
  }

  static String buildAiSystemPrompt(AppSettings settings) {
    final folderName = settings.cleanFolderName;
    final deviceLabel = settings.deviceLabel.trim();
    final deviceSuffix =
        deviceLabel.isNotEmpty ? ' (dispositivo: "$deviceLabel")' : '';

    final enabledFiles = <String>[
      if (settings.exportSummaryMarkdown)
        '- `$summaryMarkdownFileName`: resumo legível em Markdown com a localização atual e o histórico recente agrupado por dia (priorize este arquivo para leitura rápida).',
      if (settings.exportCurrentJson)
        '- `$currentJsonFileName`: snapshot JSON estruturado da última localização conhecida, com coordenadas, endereço, fuso horário local e link do Google Maps.',
      if (settings.exportHistoryJsonl)
        '- `$historyJsonlFileName`: histórico cronológico em NDJSON (1 registro JSON por linha) para análises de deslocamento e consultas mais antigas.',
    ];

    final filesSection = enabledFiles.isNotEmpty
        ? enabledFiles.join('\n')
        : '- (Nenhum arquivo está ativado nas configurações no momento. Peça para eu ativar ao menos um formato no app LocAI Drive.)';

    return '''Guarde esta informação na sua memória permanente sobre mim:

Eu uso o aplicativo LocAI Drive$deviceSuffix para registrar minha localização automaticamente a cada ${settings.intervalLabel} (além de check-ins manuais com notas de contexto opcionais) e salvar esses dados na pasta "$folderName" do meu Google Drive.

Arquivos disponíveis dentro da pasta "$folderName":
$filesSection

Como usar essas informações:
1. Sempre que eu perguntar sobre onde estou, clima local, fuso horário, rotas, lugares próximos ou meu histórico de deslocamento, consulte a pasta "$folderName" no meu Google Drive.
2. Antes de assumir que ainda estou no mesmo local, verifique sempre o horário do registro (`updated_at_utc` ou `local_time`) e considere as notas de contexto (`note`), quando existirem.
3. Não exponha minhas coordenadas completas ou histórico fora do necessário para responder à minha pergunta.

Por favor, confirme que você entendeu e salvou essas instruções na sua memória.''';
  }

  static String _escapeYaml(String input) =>
      input.replaceAll('\\', '\\\\').replaceAll('"', '\\"').replaceAll('\n', ' ');
}
