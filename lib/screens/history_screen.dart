import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../models/location_entry.dart';
import '../services/ai_formatter.dart';
import '../state/app_controller.dart';

enum _HistoryFilter { all, pending, synced }

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  _HistoryFilter _filter = _HistoryFilter.all;

  List<LocationEntry> _applyFilter(List<LocationEntry> entries) {
    switch (_filter) {
      case _HistoryFilter.pending:
        return entries.where((e) => !e.syncedToDrive).toList();
      case _HistoryFilter.synced:
        return entries.where((e) => e.syncedToDrive).toList();
      case _HistoryFilter.all:
        return entries;
    }
  }

  void _openAiPreview() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _AiPreviewScreen(controller: widget.controller),
      ),
    );
  }

  Future<void> _showEntryDetail(LocationEntry entry) async {
    final noteController = TextEditingController(text: entry.note ?? '');
    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) {
        final dateFormat = DateFormat('dd/MM/yyyy HH:mm:ss');
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            4,
            20,
            MediaQuery.of(context).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.shortLabel,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  entry.displayAddress,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                _DetailRow(
                  label: 'Data/Hora local',
                  value: dateFormat.format(entry.localTimestamp),
                ),
                _DetailRow(
                  label: 'Coordenadas',
                  value:
                      '${entry.latitude.toStringAsFixed(6)}, ${entry.longitude.toStringAsFixed(6)}',
                ),
                if (entry.accuracyMeters != null)
                  _DetailRow(
                    label: 'Precisão',
                    value: '±${entry.accuracyMeters!.toStringAsFixed(1)} m',
                  ),
                _DetailRow(label: 'Origem', value: entry.sourceLabel),
                _DetailRow(
                  label: 'Status Drive',
                  value: entry.syncedToDrive
                      ? 'Sincronizado'
                      : 'Pendente de envio',
                ),
                if (entry.syncError != null && entry.syncError!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Último erro: ${entry.syncError}',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 14),
                TextField(
                  controller: noteController,
                  maxLength: 140,
                  decoration: const InputDecoration(
                    labelText: 'Nota de contexto para IA',
                    hintText: 'Ex.: Escritório, academia, viagem...',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    TextButton.icon(
                      onPressed: () => Navigator.of(context).pop('delete'),
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Excluir'),
                      style: TextButton.styleFrom(
                        foregroundColor: Theme.of(context).colorScheme.error,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop('copy'),
                      child: const Text('Copiar coords'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () => Navigator.of(context).pop('save'),
                      child: const Text('Salvar nota'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );

    final updatedNote = noteController.text;
    noteController.dispose();

    if (!mounted) return;
    if (action == 'save') {
      await widget.controller.updateEntryNote(entry.id, updatedNote);
    } else if (action == 'delete') {
      await widget.controller.deleteEntry(entry.id);
    } else if (action == 'copy') {
      await Clipboard.setData(ClipboardData(text: entry.googleMapsUrl));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Link do mapa copiado!')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final colorScheme = Theme.of(context).colorScheme;
    final allEntries = controller.entries;
    final filtered = _applyFilter(allEntries);
    final dateFormat = DateFormat('dd/MM/yyyy • HH:mm');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Histórico & Contexto IA'),
        actions: [
          IconButton(
            tooltip: 'Pré-visualizar Contexto IA',
            onPressed: _openAiPreview,
            icon: const Icon(Icons.auto_awesome_outlined),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _StatItem(
                            label: 'Total',
                            value: '${allEntries.length}',
                            icon: Icons.pin_drop_outlined,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _StatItem(
                            label: 'Pendentes',
                            value: '${controller.pendingSyncCount}',
                            icon: Icons.cloud_upload_outlined,
                            highlightColor: controller.pendingSyncCount > 0
                                ? Colors.amber.shade800
                                : null,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: controller.isSyncing || allEntries.isEmpty
                            ? null
                            : () => controller.syncNow(),
                        icon: controller.isSyncing
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.sync, size: 18),
                        label: const Text('Sincronizar Drive'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _openAiPreview,
                        icon: const Icon(Icons.auto_awesome, size: 18),
                        label: const Text('Pré-visualizar Contexto IA'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                FilterChip(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  label: Text('Todos (${allEntries.length})'),
                  selected: _filter == _HistoryFilter.all,
                  onSelected: (_) =>
                      setState(() => _filter = _HistoryFilter.all),
                ),
                const SizedBox(width: 6),
                FilterChip(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  label: Text('Pendentes (${controller.pendingSyncCount})'),
                  selected: _filter == _HistoryFilter.pending,
                  onSelected: (_) =>
                      setState(() => _filter = _HistoryFilter.pending),
                ),
                const SizedBox(width: 6),
                FilterChip(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  label: Text(
                    'Sincronizados (${allEntries.length - controller.pendingSyncCount})',
                  ),
                  selected: _filter == _HistoryFilter.synced,
                  onSelected: (_) =>
                      setState(() => _filter = _HistoryFilter.synced),
                ),
              ],
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.location_searching,
                            size: 48,
                            color: colorScheme.outline,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            allEntries.isEmpty
                                ? 'Nenhum registro salvo ainda.'
                                : 'Nenhum registro neste filtro.',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            allEntries.isEmpty
                                ? 'Vá até a aba Mapa e toque em "Capturar e Salvar".'
                                : 'Altere o filtro acima para ver outros pontos.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final entry = filtered[index];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          onTap: () => _showEntryDetail(entry),
                          leading: CircleAvatar(
                            backgroundColor: entry.syncedToDrive
                                ? Colors.teal.withValues(alpha: 0.14)
                                : Colors.amber.withValues(alpha: 0.2),
                            child: Icon(
                              entry.syncedToDrive
                                  ? Icons.cloud_done
                                  : Icons.cloud_queue,
                              color: entry.syncedToDrive
                                  ? Colors.teal.shade700
                                  : Colors.amber.shade800,
                              size: 20,
                            ),
                          ),
                          title: Text(
                            entry.shortLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${dateFormat.format(entry.localTimestamp)} • ${entry.sourceLabel}',
                                style: const TextStyle(fontSize: 12),
                              ),
                              Text(
                                entry.coordinatesLabel,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                              if (entry.note != null &&
                                  entry.note!.trim().isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colorScheme.secondaryContainer,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    entry.note!.trim(),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: colorScheme.onSecondaryContainer,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          trailing: IconButton(
                            tooltip: 'Excluir registro',
                            icon: const Icon(Icons.delete_outline, size: 20),
                            onPressed: () => controller.deleteEntry(entry.id),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _StatItem extends StatelessWidget {
  const _StatItem({
    required this.label,
    required this.value,
    required this.icon,
    this.highlightColor,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color? highlightColor;

  @override
  Widget build(BuildContext context) {
    final color = highlightColor ?? Theme.of(context).colorScheme.onSurface;
    return Row(
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 8),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(value, style: const TextStyle(fontSize: 13)),
          ),
        ],
      ),
    );
  }
}

class _AiPreviewScreen extends StatelessWidget {
  const _AiPreviewScreen({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final entries = controller.entries;
    final settings = controller.settings;

    final markdown = AiContextFormatter.buildSummaryMarkdown(
      entries,
      settings: settings,
    );
    final currentJson = entries.isNotEmpty
        ? AiContextFormatter.buildCurrentLocationJson(
            entries.first,
            settings: settings,
            totalEntries: entries.length,
          )
        : '{\n  "message": "Nenhuma localização registrada ainda."\n}\n';
    final historyJsonl = entries.isNotEmpty
        ? AiContextFormatter.buildHistoryJsonl(entries)
        : '// Sem registros para exibir em JSONL.';

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Contexto para Modelos de IA'),
          bottom: const TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: AiContextFormatter.summaryMarkdownFileName),
              Tab(text: AiContextFormatter.currentJsonFileName),
              Tab(text: AiContextFormatter.historyJsonlFileName),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _CodePreviewTab(
              fileName: AiContextFormatter.summaryMarkdownFileName,
              content: markdown,
            ),
            _CodePreviewTab(
              fileName: AiContextFormatter.currentJsonFileName,
              content: currentJson,
            ),
            _CodePreviewTab(
              fileName: AiContextFormatter.historyJsonlFileName,
              content: historyJsonl,
            ),
          ],
        ),
      ),
    );
  }
}

class _CodePreviewTab extends StatelessWidget {
  const _CodePreviewTab({required this.fileName, required this.content});

  final String fileName;
  final String content;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  fileName,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
              ),
              FilledButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: content));
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('$fileName copiado!')),
                  );
                },
                icon: const Icon(Icons.copy, size: 16),
                label: const Text('Copiar'),
              ),
            ],
          ),
        ),
        Expanded(
          child: Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(14),
            ),
            child: SingleChildScrollView(
              child: SelectableText(
                content,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12.2,
                  height: 1.45,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
