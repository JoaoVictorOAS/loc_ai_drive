import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';

import '../models/location_entry.dart';
import '../state/app_controller.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({
    super.key,
    required this.controller,
    this.mapPlaceholderBuilder,
    this.tileProvider,
  });

  final AppController controller;
  final WidgetBuilder? mapPlaceholderBuilder;
  final TileProvider? tileProvider;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final MapController _mapController = MapController();
  static const LatLng _defaultCenter = LatLng(-15.793889, -47.882778);
  String? _lastCenteredEntryId;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(covariant MapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _mapController.dispose();
    super.dispose();
  }

  void _centerOnEntry(LocationEntry entry, {double zoom = 15.5}) {
    if (widget.mapPlaceholderBuilder != null) return;
    try {
      _mapController.move(
        LatLng(entry.latitude, entry.longitude),
        zoom,
      );
      _lastCenteredEntryId = entry.id;
    } catch (_) {
      // MapController might not be attached yet; retry when onMapReady fires.
    }
  }

  void _onControllerChanged() {
    final current = widget.controller.currentPositionEntry;
    if (current != null &&
        current.id != _lastCenteredEntryId &&
        widget.mapPlaceholderBuilder == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _centerOnEntry(current);
      });
    }
  }

  void _recenterMap() {
    final current = widget.controller.currentPositionEntry;
    if (widget.mapPlaceholderBuilder != null) return;
    final target = current != null
        ? LatLng(current.latitude, current.longitude)
        : _defaultCenter;
    try {
      _mapController.move(target, current != null ? 16.0 : 4.0);
    } catch (_) {}
  }

  Future<void> _showCaptureWithNoteDialog() async {
    final noteController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Salvar com nota de contexto'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Adicione uma nota curta para ajudar modelos de IA (ex.: "Reunião no cliente", "Em casa", "Aeroporto").',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: noteController,
              maxLength: 140,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Nota opcional',
                hintText: 'Ex.: Café para trabalhar',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).pop(true),
            icon: const Icon(Icons.save_outlined),
            label: const Text('Capturar e Salvar'),
          ),
        ],
      ),
    );
    final note = noteController.text.trim();
    noteController.dispose();

    if (confirmed == true && mounted) {
      await widget.controller.captureAndSave(
        note: note.isEmpty ? null : note,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final colorScheme = Theme.of(context).colorScheme;
    final current = controller.currentPositionEntry;
    final entries = controller.entries;
    final permissionStatus = controller.permissionStatus;

    final trailPoints = entries.reversed
        .take(50)
        .map((e) => LatLng(e.latitude, e.longitude))
        .toList();

    final lastSyncedAt = controller.lastSyncedAtUtc;
    final lastSyncedLabel = lastSyncedAt != null
        ? DateFormat('dd/MM HH:mm').format(lastSyncedAt.toLocal())
        : 'Ainda não sincronizado';

    return Stack(
      children: [
        Positioned.fill(
          child: widget.mapPlaceholderBuilder != null
              ? widget.mapPlaceholderBuilder!(context)
              : FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: current != null
                        ? LatLng(current.latitude, current.longitude)
                        : _defaultCenter,
                    initialZoom: current != null ? 15.0 : 4.0,
                    onMapReady: () {
                      final entry = widget.controller.currentPositionEntry;
                      if (entry != null) {
                        _centerOnEntry(entry);
                      }
                    },
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.locaidrive.loc_ai_drive',
                      tileProvider: widget.tileProvider,
                    ),
                    if (trailPoints.length >= 2)
                      PolylineLayer(
                        polylines: [
                          Polyline(
                            points: trailPoints,
                            strokeWidth: 3.5,
                            color: colorScheme.primary.withValues(alpha: 0.65),
                          ),
                        ],
                      ),
                    if (current != null &&
                        current.accuracyMeters != null &&
                        current.accuracyMeters! > 0)
                      CircleLayer(
                        circles: [
                          CircleMarker(
                            point: LatLng(current.latitude, current.longitude),
                            radius: current.accuracyMeters!.clamp(8, 250),
                            useRadiusInMeter: true,
                            color: colorScheme.primary.withValues(alpha: 0.14),
                            borderColor: colorScheme.primary.withValues(
                              alpha: 0.5,
                            ),
                            borderStrokeWidth: 1.5,
                          ),
                        ],
                      ),
                    MarkerLayer(
                      markers: [
                        for (final item in entries.skip(1).take(40))
                          Marker(
                            point: LatLng(item.latitude, item.longitude),
                            width: 14,
                            height: 14,
                            child: Container(
                              decoration: BoxDecoration(
                                color: item.syncedToDrive
                                    ? Colors.teal
                                    : Colors.amber.shade700,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 2,
                                ),
                              ),
                            ),
                          ),
                        if (current != null)
                          Marker(
                            point: LatLng(current.latitude, current.longitude),
                            width: 44,
                            height: 44,
                            child: _CurrentLocationPin(
                              color: colorScheme.primary,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _TopStatusBar(controller: controller),
                if (!controller.isInitializing &&
                    permissionStatus != null &&
                    !permissionStatus.isReady) ...[
                  const SizedBox(height: 8),
                  _PermissionBanner(
                    serviceEnabled: permissionStatus.serviceEnabled,
                    onAction: !permissionStatus.serviceEnabled
                        ? controller.openLocationSettings
                        : controller.requestForegroundPermission,
                  ),
                ],
              ],
            ),
          ),
        ),
        Positioned(
          left: 12,
          right: 12,
          bottom: 12,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              FloatingActionButton.small(
                heroTag: 'recenter_map',
                tooltip: 'Centralizar no ponto atual',
                onPressed: _recenterMap,
                child: const Icon(Icons.my_location),
              ),
              const SizedBox(height: 10),
              _BottomLocationCard(
                entry: current,
                isInitializing: controller.isInitializing,
                isCapturing: controller.isCapturing,
                isSyncing: controller.isSyncing,
                lastSyncedLabel: lastSyncedLabel,
                totalEntries: entries.length,
                pendingCount: controller.pendingSyncCount,
                onCaptureAndSave: () => controller.captureAndSave(),
                onCaptureWithNote: _showCaptureWithNoteDialog,
                onRefreshGps: () => controller.refreshLocationOnly(),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CurrentLocationPin extends StatelessWidget {
  const _CurrentLocationPin({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.2),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.25),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopStatusBar extends StatelessWidget {
  const _TopStatusBar({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final tracking = controller.settings.trackingEnabled;
    final intervalLabel = controller.settings.intervalLabel;
    final driveConnected = controller.isDriveConnected;

    return Card(
      elevation: 2,
      color: colorScheme.surface.withValues(alpha: 0.94),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    tracking ? Icons.schedule : Icons.pause_circle_outline,
                    size: 18,
                    color: tracking
                        ? Colors.teal.shade600
                        : colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      tracking ? 'Ativo • a cada $intervalLabel' : 'Pausado',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: driveConnected
                    ? Colors.teal.withValues(alpha: 0.14)
                    : colorScheme.errorContainer.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    driveConnected ? Icons.cloud_done : Icons.cloud_off,
                    size: 15,
                    color: driveConnected
                        ? Colors.teal.shade700
                        : colorScheme.onErrorContainer,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    driveConnected ? 'Drive OK' : 'Drive off',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: driveConnected
                          ? Colors.teal.shade700
                          : colorScheme.onErrorContainer,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PermissionBanner extends StatelessWidget {
  const _PermissionBanner({
    required this.serviceEnabled,
    required this.onAction,
  });

  final bool serviceEnabled;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      color: colorScheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Icon(
              serviceEnabled ? Icons.location_off : Icons.gps_off,
              color: colorScheme.onErrorContainer,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                serviceEnabled
                    ? 'Permita acesso à localização para ver e salvar sua posição.'
                    : 'O GPS do aparelho está desativado.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: colorScheme.onErrorContainer,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            TextButton(
              onPressed: onAction,
              child: Text(serviceEnabled ? 'Permitir' : 'Ativar'),
            ),
          ],
        ),
      ),
    );
  }
}

class _BottomLocationCard extends StatelessWidget {
  const _BottomLocationCard({
    required this.entry,
    required this.isInitializing,
    required this.isCapturing,
    required this.isSyncing,
    required this.lastSyncedLabel,
    required this.totalEntries,
    required this.pendingCount,
    required this.onCaptureAndSave,
    required this.onCaptureWithNote,
    required this.onRefreshGps,
  });

  final LocationEntry? entry;
  final bool isInitializing;
  final bool isCapturing;
  final bool isSyncing;
  final String lastSyncedLabel;
  final int totalEntries;
  final int pendingCount;
  final VoidCallback onCaptureAndSave;
  final VoidCallback onCaptureWithNote;
  final VoidCallback onRefreshGps;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final busy = isInitializing || isCapturing;

    return Card(
      elevation: 4,
      color: colorScheme.surface.withValues(alpha: 0.96),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: colorScheme.primaryContainer,
                  child: Icon(
                    Icons.location_on,
                    color: colorScheme.onPrimaryContainer,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isInitializing && entry == null
                            ? 'Carregando localização...'
                            : (entry != null
                                  ? entry!.displayAddress
                                  : 'Nenhuma localização capturada ainda'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isInitializing && entry == null
                            ? 'Aguarde enquanto verificamos seus registros e o GPS.'
                            : (entry != null
                                  ? '${entry!.coordinatesLabel}${entry!.accuracyMeters != null ? ' • ±${entry!.accuracyMeters!.toStringAsFixed(0)} m' : ''}'
                                  : 'Toque em "Capturar e Salvar" para registrar seu ponto atual.'),
                        style: TextStyle(
                          fontSize: 12,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (isInitializing || isCapturing || isSyncing)
                  const Padding(
                    padding: EdgeInsets.only(left: 8, top: 4),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                Text(
                  'Último sync: $lastSyncedLabel',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  '$totalEntries salvo(s)${pendingCount > 0 ? ' • $pendingCount pendente(s)' : ''}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: pendingCount > 0
                        ? Colors.amber.shade800
                        : Colors.teal.shade700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: busy ? null : onCaptureAndSave,
                icon: const Icon(Icons.save_alt, size: 18),
                label: const Text(
                  'Capturar e Salvar',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: busy ? null : onRefreshGps,
                    icon: const Icon(Icons.gps_fixed, size: 16),
                    label: const Text(
                      'Atualizar GPS',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: busy ? null : onCaptureWithNote,
                    icon: const Icon(Icons.edit_note, size: 18),
                    label: const Text(
                      'Com nota',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
