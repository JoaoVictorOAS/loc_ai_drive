import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:loc_ai_drive/models/app_settings.dart';
import 'package:loc_ai_drive/models/location_entry.dart';
import 'package:loc_ai_drive/services/ai_formatter.dart';

void main() {
  final sampleEntries = <LocationEntry>[
    LocationEntry(
      id: 'entry_1',
      timestampUtc: DateTime.utc(2026, 12, 29, 15, 0),
      timezoneOffsetMinutes: -180,
      latitude: -23.55052,
      longitude: -46.633308,
      accuracyMeters: 12.4,
      street: 'Praça da Sé',
      neighborhood: 'Sé',
      city: 'São Paulo',
      state: 'SP',
      country: 'Brasil',
      address: 'Praça da Sé, Sé, São Paulo - SP, Brasil',
      note: 'Almoço',
      source: 'background',
      syncedToDrive: true,
    ),
    LocationEntry(
      id: 'entry_2',
      timestampUtc: DateTime.utc(2026, 12, 30, 12, 30),
      timezoneOffsetMinutes: -180,
      latitude: -23.561414,
      longitude: -46.655881,
      accuracyMeters: 8.2,
      street: 'Avenida Paulista, 1578',
      neighborhood: 'Bela Vista',
      city: 'São Paulo',
      state: 'SP',
      country: 'Brasil',
      address: 'Av. Paulista, 1578, Bela Vista, São Paulo - SP, Brasil',
      note: 'Escritório',
      source: 'manual',
      syncedToDrive: false,
    ),
    LocationEntry(
      id: 'entry_3',
      timestampUtc: DateTime.utc(2026, 12, 30, 14, 0),
      timezoneOffsetMinutes: -180,
      latitude: -23.587416,
      longitude: -46.657634,
      accuracyMeters: 15.0,
      neighborhood: 'Vila Mariana',
      city: 'São Paulo',
      state: 'SP',
      country: 'Brasil',
      address: 'Parque Ibirapuera, Vila Mariana, São Paulo - SP, Brasil',
      source: 'background',
      syncedToDrive: false,
    ),
  ];

  test('buildCurrentLocationJson produces valid AI-ready JSON snapshot', () {
    const settings = AppSettings(
      intervalMinutes: 60,
      deviceLabel: 'Pixel Pessoal',
    );
    final raw = AiContextFormatter.buildCurrentLocationJson(
      sampleEntries.last,
      settings: settings,
      totalEntries: sampleEntries.length,
    );
    final decoded = jsonDecode(raw) as Map<String, dynamic>;

    expect(decoded['schema_version'], '1.0');
    expect(decoded['updated_at_utc'], '2026-12-30T14:00:00.000Z');
    expect(decoded['local_time'], '2026-12-30T11:00:00-03:00');
    expect(decoded['device_label'], 'Pixel Pessoal');
    expect(decoded['sync_interval_minutes'], 60);
    expect(decoded['total_recorded_points'], 3);
    expect(decoded['ai_context_hint'], isNotEmpty);

    final coords = decoded['coordinates'] as Map<String, dynamic>;
    expect(coords['latitude'], -23.587416);
    expect(coords['longitude'], -46.657634);
    expect(coords['accuracy_meters'], 15.0);
    expect(decoded['google_maps_url'], contains('-23.587416,-46.657634'));
  });

  test('buildHistoryJsonl orders entries chronologically with one JSON per line', () {
    final shuffled = <LocationEntry>[
      sampleEntries[2],
      sampleEntries[0],
      sampleEntries[1],
    ];
    final jsonl = AiContextFormatter.buildHistoryJsonl(shuffled);
    final lines = jsonl
        .split('\n')
        .where((line) => line.trim().isNotEmpty)
        .toList();

    expect(lines.length, 3);
    final first = jsonDecode(lines[0]) as Map<String, dynamic>;
    final second = jsonDecode(lines[1]) as Map<String, dynamic>;
    final third = jsonDecode(lines[2]) as Map<String, dynamic>;

    expect(first['id'], 'entry_1');
    expect(second['id'], 'entry_2');
    expect(third['id'], 'entry_3');
    expect(first.containsKey('syncError'), isFalse);
    expect(first.containsKey('syncedToDrive'), isFalse);
  });

  test('buildSummaryMarkdown includes YAML frontmatter, day groups, and max limit', () {
    final manyEntries = List<LocationEntry>.generate(15, (index) {
      return LocationEntry(
        id: 'e_$index',
        timestampUtc: DateTime.utc(2026, 12, 20 + (index ~/ 3), 12 + (index % 3)),
        timezoneOffsetMinutes: -180,
        latitude: -23.55 - (index * 0.001),
        longitude: -46.63 - (index * 0.001),
        city: 'São Paulo',
        address: 'Ponto $index',
      );
    });

    const settings = AppSettings(
      intervalMinutes: 30,
      summaryMaxEntries: 10,
      deviceLabel: 'Meu Celular',
    );
    final markdown = AiContextFormatter.buildSummaryMarkdown(
      manyEntries,
      settings: settings,
    );

    expect(markdown, startsWith('---\n'));
    expect(markdown, contains('total_records: 15'));
    expect(markdown, contains('interval_minutes: 30'));
    expect(markdown, contains('device_label: "Meu Celular"'));
    expect(markdown, contains('# Localização Atual'));
    expect(markdown, contains('# Histórico Recente'));
    expect(markdown, contains('Exibindo os 10 registros mais recentes de 15 no total.'));
    expect(markdown, contains('## 2026-12-24'));
    expect(markdown, contains('Ponto 14'));
    expect(markdown, isNot(contains('Ponto 0 ')));
  });

  test('buildAiSystemPrompt includes folder, interval, memory instruction, and only enabled files', () {
    const settings = AppSettings(
      driveFolderName: 'Minha_Loc_IA',
      intervalMinutes: 120,
      deviceLabel: 'Galaxy S25',
      exportSummaryMarkdown: true,
      exportCurrentJson: true,
      exportHistoryJsonl: false,
    );

    final prompt = AiContextFormatter.buildAiSystemPrompt(settings);

    expect(prompt, contains('memória'));
    expect(prompt, contains('Minha_Loc_IA'));
    expect(prompt, contains('2 horas'));
    expect(prompt, contains('Galaxy S25'));
    expect(prompt, contains('location_summary.md'));
    expect(prompt, contains('current_location.json'));
    expect(prompt, isNot(contains('location_history.jsonl')));
  });
}
