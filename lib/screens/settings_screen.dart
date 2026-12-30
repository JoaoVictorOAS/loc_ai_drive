import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/ai_formatter.dart';
import '../state/app_controller.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const List<int> _presetIntervals = <int>[
    15,
    30,
    60,
    120,
    240,
    360,
    720,
    1440,
  ];

  static const List<int> _distanceOptions = <int>[0, 50, 100, 500];
  static const List<int> _summaryLimitOptions = <int>[50, 100, 200];

  late final TextEditingController _folderController;
  late final TextEditingController _deviceLabelController;

  @override
  void initState() {
    super.initState();
    _folderController = TextEditingController(
      text: widget.controller.settings.driveFolderName,
    );
    _deviceLabelController = TextEditingController(
      text: widget.controller.settings.deviceLabel,
    );
  }

  @override
  void dispose() {
    _folderController.dispose();
    _deviceLabelController.dispose();
    super.dispose();
  }

  String _formatInterval(int minutes) {
    if (minutes < 60) return '$minutes min';
    if (minutes % 60 == 0) {
      final h = minutes ~/ 60;
      return h == 1 ? '1 hora' : '$h horas';
    }
    return '${minutes ~/ 60}h ${minutes % 60}min';
  }

  Future<void> _showCustomIntervalDialog() async {
    final textController = TextEditingController(
      text: widget.controller.settings.intervalMinutes.toString(),
    );
    String? errorText;

    final selected = await showDialog<int>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Intervalo personalizado'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Digite o intervalo em minutos (mínimo de 15 min exigido pelo Android/iOS).',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: textController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Minutos',
                  hintText: '60',
                  errorText: errorText,
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                final parsed = int.tryParse(textController.text.trim());
                if (parsed == null || parsed < 15) {
                  setDialogState(() {
                    errorText = 'Informe um valor numérico >= 15.';
                  });
                  return;
                }
                Navigator.of(context).pop(parsed);
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );

    textController.dispose();
    if (selected != null && mounted) {
      await widget.controller.updateSettings(
        widget.controller.settings.copyWith(intervalMinutes: selected),
      );
    }
  }

  Future<void> _saveFolderName() async {
    final nextName = _folderController.text.trim();
    if (nextName.isEmpty) {
      _folderController.text = widget.controller.settings.cleanFolderName;
      return;
    }
    await widget.controller.updateSettings(
      widget.controller.settings.copyWith(driveFolderName: nextName),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Pasta do Drive definida como "$nextName".')),
    );
  }

  Future<void> _saveDeviceLabel() async {
    await widget.controller.updateSettings(
      widget.controller.settings.copyWith(
        deviceLabel: _deviceLabelController.text.trim(),
      ),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Nome do dispositivo salvo.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final settings = controller.settings;
    final colorScheme = Theme.of(context).colorScheme;
    final account = controller.driveAccount;
    final permissionStatus = controller.permissionStatus;

    return Scaffold(
      appBar: AppBar(title: const Text('Configurações')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          _SectionCard(
            title: 'Google Drive',
            icon: Icons.cloud_outlined,
            children: [
              if (account == null) ...[
                const Text(
                  'Conecte sua conta Google para enviar automaticamente seus arquivos de localização ao Drive.',
                  style: TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: controller.isSigningIn
                        ? null
                        : controller.signInGoogle,
                    icon: controller.isSigningIn
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.login),
                    label: const Text('Conectar Google Drive'),
                  ),
                ),
              ] else ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: colorScheme.primaryContainer,
                    child: Icon(
                      Icons.person,
                      color: colorScheme.onPrimaryContainer,
                    ),
                  ),
                  title: Text(account.displayName ?? 'Conta Google conectada'),
                  subtitle: Text(account.email),
                  trailing: TextButton(
                    onPressed: controller.signOutGoogle,
                    child: const Text('Sair'),
                  ),
                ),
              ],
              const Divider(height: 24),
              TextField(
                controller: _folderController,
                decoration: InputDecoration(
                  labelText: 'Nome da pasta no Drive',
                  helperText:
                      'Os arquivos serão criados/atualizados dentro desta pasta.',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    tooltip: 'Salvar nome da pasta',
                    icon: const Icon(Icons.check),
                    onPressed: _saveFolderName,
                  ),
                ),
                onSubmitted: (_) => _saveFolderName(),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed:
                      controller.isSyncing || controller.entries.isEmpty
                      ? null
                      : () => controller.syncNow(),
                  icon: const Icon(Icons.cloud_upload_outlined),
                  label: const Text('Testar sincronização agora'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _SectionCard(
            title: 'Agendamento Automático',
            icon: Icons.schedule,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Ativar captura em segundo plano'),
                subtitle: Text(
                  settings.trackingEnabled
                      ? 'Executando a cada ${settings.intervalLabel}'
                      : 'Desativado',
                ),
                value: settings.trackingEnabled,
                onChanged: controller.toggleTracking,
              ),
              const SizedBox(height: 8),
              const Text(
                'Intervalo de registro',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final minutes in _presetIntervals)
                    ChoiceChip(
                      label: Text(_formatInterval(minutes)),
                      selected: settings.intervalMinutes == minutes,
                      onSelected: (_) => controller.updateSettings(
                        settings.copyWith(intervalMinutes: minutes),
                      ),
                    ),
                  ActionChip(
                    avatar: const Icon(Icons.tune, size: 16),
                    label: Text(
                      _presetIntervals.contains(settings.intervalMinutes)
                          ? 'Personalizado'
                          : _formatInterval(settings.intervalMinutes),
                    ),
                    onPressed: _showCustomIntervalDialog,
                  ),
                ],
              ),
              const Divider(height: 24),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Enviar apenas via Wi-Fi'),
                subtitle: const Text(
                  'Economiza dados móveis ao sincronizar com o Drive.',
                ),
                value: settings.wifiOnly,
                onChanged: (value) => controller.updateSettings(
                  settings.copyWith(wifiOnly: value),
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Distância mínima para novo registro',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final meters in _distanceOptions)
                    ChoiceChip(
                      label: Text(meters == 0 ? 'Sempre (0m)' : '${meters}m'),
                      selected: settings.minDistanceMeters == meters,
                      onSelected: (_) => controller.updateSettings(
                        settings.copyWith(minDistanceMeters: meters),
                      ),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          _SectionCard(
            title: 'Arquivos para Modelos de IA',
            icon: Icons.auto_awesome_outlined,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('current_location.json'),
                subtitle: const Text(
                  'Snapshot da última localização (ideal para APIs/agentes).',
                ),
                value: settings.exportCurrentJson,
                onChanged: (value) => controller.updateSettings(
                  settings.copyWith(exportCurrentJson: value),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('location_history.jsonl'),
                subtitle: const Text(
                  'Histórico cronológico compacto (1 linha JSON por registro).',
                ),
                value: settings.exportHistoryJsonl,
                onChanged: (value) => controller.updateSettings(
                  settings.copyWith(exportHistoryJsonl: value),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('location_summary.md'),
                subtitle: const Text(
                  'Resumo legível em Markdown para Gemini, ChatGPT, Claude e NotebookLM.',
                ),
                value: settings.exportSummaryMarkdown,
                onChanged: (value) => controller.updateSettings(
                  settings.copyWith(exportSummaryMarkdown: value),
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Máximo de registros no resumo Markdown',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: [
                  for (final limit in _summaryLimitOptions)
                    ChoiceChip(
                      label: Text('$limit'),
                      selected: settings.summaryMaxEntries == limit,
                      onSelected: (_) => controller.updateSettings(
                        settings.copyWith(summaryMaxEntries: limit),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _deviceLabelController,
                decoration: InputDecoration(
                  labelText: 'Rótulo do dispositivo (opcional)',
                  hintText: 'Ex.: Celular pessoal',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    tooltip: 'Salvar rótulo',
                    icon: const Icon(Icons.check),
                    onPressed: _saveDeviceLabel,
                  ),
                ),
                onSubmitted: (_) => _saveDeviceLabel(),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _SectionCard(
            title: 'Prompt para sua IA',
            icon: Icons.psychology_outlined,
            children: [
              const Text(
                'Copie e cole este prompt no Gemini, ChatGPT ou Claude (com o Google Drive conectado) para ensinar a IA a usar sua pasta e salvar essa instrução na memória.',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 220),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      AiContextFormatter.buildAiSystemPrompt(settings),
                      style: const TextStyle(
                        fontSize: 12.2,
                        height: 1.45,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () async {
                    final prompt = AiContextFormatter.buildAiSystemPrompt(
                      settings,
                    );
                    await Clipboard.setData(ClipboardData(text: prompt));
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        const SnackBar(
                          behavior: SnackBarBehavior.floating,
                          content: Text(
                            'Prompt copiado! Cole no chat da sua IA.',
                          ),
                        ),
                      );
                  },
                  icon: const Icon(Icons.copy, size: 18),
                  label: const Text('Copiar prompt para sua IA'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _SectionCard(
            title: 'Permissões & Dicas de Background',
            icon: Icons.security_outlined,
            children: [
              Row(
                children: [
                  Icon(
                    (permissionStatus?.hasAlwaysPermission ?? false)
                        ? Icons.verified_user
                        : Icons.info_outline,
                    color: (permissionStatus?.hasAlwaysPermission ?? false)
                        ? Colors.teal.shade700
                        : Colors.amber.shade800,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Status GPS: ${permissionStatus?.summaryLabel ?? 'Verificando...'}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: controller.requestAlwaysPermission,
                  icon: const Icon(Icons.location_on_outlined),
                  label: const Text('Permitir localização em segundo plano'),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Dica Android: para evitar atrasos no envio de 1 em 1 hora, desative a otimização de bateria para o LocAI Drive em Configurações > Apps > LocAI Drive > Bateria > Sem restrições.',
                style: TextStyle(
                  fontSize: 12,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.icon,
    required this.children,
  });

  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: colorScheme.primary, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15.5,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }
}
