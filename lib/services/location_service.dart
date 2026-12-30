import 'package:flutter/foundation.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

import '../models/location_entry.dart';

class LocationServiceStatus {
  const LocationServiceStatus({
    required this.serviceEnabled,
    required this.permission,
  });

  final bool serviceEnabled;
  final LocationPermission permission;

  bool get hasForegroundPermission =>
      permission == LocationPermission.whileInUse ||
      permission == LocationPermission.always;

  bool get hasAlwaysPermission => permission == LocationPermission.always;

  bool get isReady => serviceEnabled && hasForegroundPermission;

  String get summaryLabel {
    if (!serviceEnabled) {
      return 'GPS desativado';
    }
    switch (permission) {
      case LocationPermission.always:
        return 'Sempre permitido';
      case LocationPermission.whileInUse:
        return 'Permitido durante o uso';
      case LocationPermission.denied:
        return 'Permissão negada';
      case LocationPermission.deniedForever:
        return 'Permissão bloqueada nas configurações';
      case LocationPermission.unableToDetermine:
        return 'Indeterminado';
    }
  }
}

class LocationException implements Exception {
  const LocationException(this.message);
  final String message;

  @override
  String toString() => message;
}

class LocationService {
  LocationService({this._geocoding});

  final Geocoding? _geocoding;

  Future<LocationServiceStatus> checkStatus() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    final permission = await Geolocator.checkPermission();
    return LocationServiceStatus(
      serviceEnabled: serviceEnabled,
      permission: permission,
    );
  }

  Future<LocationServiceStatus> requestForegroundPermission() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return const LocationServiceStatus(
        serviceEnabled: false,
        permission: LocationPermission.denied,
      );
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    return LocationServiceStatus(
      serviceEnabled: serviceEnabled,
      permission: permission,
    );
  }

  Future<LocationServiceStatus> requestAlwaysPermission() async {
    final status = await requestForegroundPermission();
    if (!status.isReady) {
      return status;
    }
    if (status.hasAlwaysPermission) {
      return status;
    }
    // On Android 11+ and iOS, upgrading from whileInUse to always opens
    // the system settings or permission prompt depending on OS version.
    await Geolocator.openAppSettings();
    final updatedPermission = await Geolocator.checkPermission();
    return LocationServiceStatus(
      serviceEnabled: status.serviceEnabled,
      permission: updatedPermission,
    );
  }

  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();

  Future<bool> openAppSettings() => Geolocator.openAppSettings();

  double distanceBetween(
    double startLatitude,
    double startLongitude,
    double endLatitude,
    double endLongitude,
  ) {
    return Geolocator.distanceBetween(
      startLatitude,
      startLongitude,
      endLatitude,
      endLongitude,
    );
  }

  Future<LocationEntry> captureCurrentLocation({
    String source = 'manual',
    String? note,
    bool ensurePermission = true,
  }) async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw const LocationException(
        'O serviço de localização (GPS) está desativado no dispositivo.',
      );
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied && ensurePermission) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw const LocationException(
        'Permissão de localização não concedida. Libere o acesso nas configurações do aparelho.',
      );
    }

    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 25),
      ),
    );

    final nowUtc = position.timestamp.toUtc();
    final localOffsetMinutes = DateTime.now().timeZoneOffset.inMinutes;

    String? street;
    String? neighborhood;
    String? city;
    String? state;
    String? country;
    String? postalCode;
    String? formattedAddress;

    if (!kIsWeb) {
      try {
        final geocoder = _geocoding ?? Geocoding();
        final placemarks = await geocoder.placemarkFromCoordinates(
          position.latitude,
          position.longitude,
        );
        if (placemarks.isNotEmpty) {
          final p = placemarks.first;
          street = _joinNonEmpty(<String?>[p.thoroughfare, p.subThoroughfare]);
          neighborhood = _clean(p.subLocality);
          city = _clean(p.locality) ?? _clean(p.subAdministrativeArea);
          state = _clean(p.administrativeArea);
          country = _clean(p.country);
          postalCode = _clean(p.postalCode);

          final addressParts = <String?>[
            street,
            neighborhood,
            _joinNonEmpty(<String?>[city, state], separator: ' - '),
            postalCode,
            country,
          ];
          formattedAddress = _joinNonEmpty(addressParts, separator: ', ');
        }
      } catch (_) {
        // Offline or unsupported platform: keep valid GPS coordinates.
      }
    }

    final id = '${nowUtc.microsecondsSinceEpoch}_$source';

    return LocationEntry(
      id: id,
      timestampUtc: nowUtc,
      timezoneOffsetMinutes: localOffsetMinutes,
      latitude: position.latitude,
      longitude: position.longitude,
      accuracyMeters: position.accuracy.isFinite ? position.accuracy : null,
      altitudeMeters: position.altitude.isFinite ? position.altitude : null,
      speedMps: (position.speed.isFinite && position.speed >= 0)
          ? position.speed
          : null,
      headingDegrees: (position.heading.isFinite && position.heading >= 0)
          ? position.heading
          : null,
      address: formattedAddress,
      street: street,
      neighborhood: neighborhood,
      city: city,
      state: state,
      country: country,
      postalCode: postalCode,
      note: _clean(note),
      source: source,
      syncedToDrive: false,
    );
  }

  static String? _clean(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String? _joinNonEmpty(
    List<String?> parts, {
    String separator = ', ',
  }) {
    final cleaned = parts
        .map(_clean)
        .whereType<String>()
        .toList();
    if (cleaned.isEmpty) return null;
    return cleaned.join(separator);
  }
}
