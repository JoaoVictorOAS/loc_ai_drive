class LocationEntry {
  const LocationEntry({
    required this.id,
    required this.timestampUtc,
    required this.timezoneOffsetMinutes,
    required this.latitude,
    required this.longitude,
    this.accuracyMeters,
    this.altitudeMeters,
    this.speedMps,
    this.headingDegrees,
    this.address,
    this.street,
    this.neighborhood,
    this.city,
    this.state,
    this.country,
    this.postalCode,
    this.note,
    this.source = 'manual',
    this.syncedToDrive = false,
    this.lastSyncAttemptUtc,
    this.syncError,
  });

  final String id;
  final DateTime timestampUtc;
  final int timezoneOffsetMinutes;
  final double latitude;
  final double longitude;
  final double? accuracyMeters;
  final double? altitudeMeters;
  final double? speedMps;
  final double? headingDegrees;
  final String? address;
  final String? street;
  final String? neighborhood;
  final String? city;
  final String? state;
  final String? country;
  final String? postalCode;
  final String? note;
  final String source;
  final bool syncedToDrive;
  final DateTime? lastSyncAttemptUtc;
  final String? syncError;

  DateTime get localTimestamp {
    final utc = timestampUtc.toUtc();
    return utc.add(Duration(minutes: timezoneOffsetMinutes));
  }

  String get localTimestampIso {
    final local = localTimestamp;
    final sign = timezoneOffsetMinutes >= 0 ? '+' : '-';
    final absMinutes = timezoneOffsetMinutes.abs();
    final offsetHours = (absMinutes ~/ 60).toString().padLeft(2, '0');
    final offsetMins = (absMinutes % 60).toString().padLeft(2, '0');

    final year = local.year.toString().padLeft(4, '0');
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    final second = local.second.toString().padLeft(2, '0');

    return '$year-$month-${day}T$hour:$minute:$second$sign$offsetHours:$offsetMins';
  }

  String get localDateKey {
    final local = localTimestamp;
    final year = local.year.toString().padLeft(4, '0');
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  String get googleMapsUrl =>
      'https://www.google.com/maps?q=${latitude.toStringAsFixed(6)},${longitude.toStringAsFixed(6)}';

  String get coordinatesLabel =>
      '${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)}';

  String get shortLabel {
    final parts = <String>[
      if (neighborhood != null && neighborhood!.trim().isNotEmpty)
        neighborhood!.trim(),
      if (city != null && city!.trim().isNotEmpty) city!.trim(),
    ];
    if (parts.isNotEmpty) return parts.join(', ');
    if (address != null && address!.trim().isNotEmpty) return address!.trim();
    return coordinatesLabel;
  }

  String get displayAddress {
    if (address != null && address!.trim().isNotEmpty) return address!.trim();
    return shortLabel;
  }

  String get sourceLabel {
    switch (source) {
      case 'background':
        return 'Automático';
      case 'foreground':
        return 'Ao vivo';
      case 'manual':
      default:
        return 'Manual';
    }
  }

  LocationEntry copyWith({
    String? id,
    DateTime? timestampUtc,
    int? timezoneOffsetMinutes,
    double? latitude,
    double? longitude,
    double? accuracyMeters,
    double? altitudeMeters,
    double? speedMps,
    double? headingDegrees,
    String? address,
    String? street,
    String? neighborhood,
    String? city,
    String? state,
    String? country,
    String? postalCode,
    String? note,
    bool clearNote = false,
    String? source,
    bool? syncedToDrive,
    DateTime? lastSyncAttemptUtc,
    bool clearLastSyncAttemptUtc = false,
    String? syncError,
    bool clearSyncError = false,
  }) {
    return LocationEntry(
      id: id ?? this.id,
      timestampUtc: timestampUtc ?? this.timestampUtc,
      timezoneOffsetMinutes:
          timezoneOffsetMinutes ?? this.timezoneOffsetMinutes,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      accuracyMeters: accuracyMeters ?? this.accuracyMeters,
      altitudeMeters: altitudeMeters ?? this.altitudeMeters,
      speedMps: speedMps ?? this.speedMps,
      headingDegrees: headingDegrees ?? this.headingDegrees,
      address: address ?? this.address,
      street: street ?? this.street,
      neighborhood: neighborhood ?? this.neighborhood,
      city: city ?? this.city,
      state: state ?? this.state,
      country: country ?? this.country,
      postalCode: postalCode ?? this.postalCode,
      note: clearNote ? null : (note ?? this.note),
      source: source ?? this.source,
      syncedToDrive: syncedToDrive ?? this.syncedToDrive,
      lastSyncAttemptUtc: clearLastSyncAttemptUtc
          ? null
          : (lastSyncAttemptUtc ?? this.lastSyncAttemptUtc),
      syncError: clearSyncError ? null : (syncError ?? this.syncError),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'timestampUtc': timestampUtc.toUtc().toIso8601String(),
      'timezoneOffsetMinutes': timezoneOffsetMinutes,
      'latitude': latitude,
      'longitude': longitude,
      'accuracyMeters': accuracyMeters,
      'altitudeMeters': altitudeMeters,
      'speedMps': speedMps,
      'headingDegrees': headingDegrees,
      'address': address,
      'street': street,
      'neighborhood': neighborhood,
      'city': city,
      'state': state,
      'country': country,
      'postalCode': postalCode,
      'note': note,
      'source': source,
      'syncedToDrive': syncedToDrive,
      'lastSyncAttemptUtc': lastSyncAttemptUtc?.toUtc().toIso8601String(),
      'syncError': syncError,
    };
  }

  /// Clean AI-ready representation without internal synchronization metadata.
  Map<String, dynamic> toAiJson() {
    final map = <String, dynamic>{
      'id': id,
      'timestamp_utc': timestampUtc.toUtc().toIso8601String(),
      'local_time': localTimestampIso,
      'latitude': _round6(latitude),
      'longitude': _round6(longitude),
      if (accuracyMeters != null) 'accuracy_meters': _round1(accuracyMeters!),
      if (altitudeMeters != null) 'altitude_meters': _round1(altitudeMeters!),
      if (speedMps != null) 'speed_mps': _round2(speedMps!),
      if (headingDegrees != null) 'heading_degrees': _round1(headingDegrees!),
      if (_nonEmpty(address)) 'formatted_address': address!.trim(),
      'address': <String, dynamic>{
        if (_nonEmpty(street)) 'street': street!.trim(),
        if (_nonEmpty(neighborhood)) 'neighborhood': neighborhood!.trim(),
        if (_nonEmpty(city)) 'city': city!.trim(),
        if (_nonEmpty(state)) 'state': state!.trim(),
        if (_nonEmpty(country)) 'country': country!.trim(),
        if (_nonEmpty(postalCode)) 'postal_code': postalCode!.trim(),
      },
      'google_maps_url': googleMapsUrl,
      if (_nonEmpty(note)) 'note': note!.trim(),
      'source': source,
    };
    final addr = map['address'] as Map<String, dynamic>;
    if (addr.isEmpty) {
      map.remove('address');
    }
    return map;
  }

  factory LocationEntry.fromJson(Map<String, dynamic> json) {
    return LocationEntry(
      id: (json['id'] ?? '').toString(),
      timestampUtc: DateTime.parse(
        (json['timestampUtc'] ?? json['timestamp_utc'] ?? DateTime.now().toUtc().toIso8601String())
            .toString(),
      ).toUtc(),
      timezoneOffsetMinutes:
          (json['timezoneOffsetMinutes'] as num?)?.toInt() ??
          DateTime.now().timeZoneOffset.inMinutes,
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      accuracyMeters: (json['accuracyMeters'] as num?)?.toDouble(),
      altitudeMeters: (json['altitudeMeters'] as num?)?.toDouble(),
      speedMps: (json['speedMps'] as num?)?.toDouble(),
      headingDegrees: (json['headingDegrees'] as num?)?.toDouble(),
      address: json['address'] as String?,
      street: json['street'] as String?,
      neighborhood: json['neighborhood'] as String?,
      city: json['city'] as String?,
      state: json['state'] as String?,
      country: json['country'] as String?,
      postalCode: json['postalCode'] as String?,
      note: json['note'] as String?,
      source: (json['source'] ?? 'manual').toString(),
      syncedToDrive: json['syncedToDrive'] == true,
      lastSyncAttemptUtc: json['lastSyncAttemptUtc'] != null
          ? DateTime.tryParse(json['lastSyncAttemptUtc'].toString())?.toUtc()
          : null,
      syncError: json['syncError'] as String?,
    );
  }

  static bool _nonEmpty(String? value) =>
      value != null && value.trim().isNotEmpty;

  static double _round6(double v) => double.parse(v.toStringAsFixed(6));
  static double _round2(double v) => double.parse(v.toStringAsFixed(2));
  static double _round1(double v) => double.parse(v.toStringAsFixed(1));
}
