import '../services/race_session_store.dart';
import '../utils/geo.dart';

/// Membership tier for a Race Mate account.
///
/// Only [MembershipTier.free] is active today; keeping this typed makes it
/// straightforward to introduce paid tiers later without breaking saved data.
enum MembershipTier {
  free('free', 'Free');

  const MembershipTier(this.id, this.label);

  final String id;
  final String label;

  String get description =>
      'Core GPS race computer, course builder, map, and GPX exports.';

  static MembershipTier fromId(String? id) {
    for (final tier in MembershipTier.values) {
      if (tier.id == id) return tier;
    }
    return MembershipTier.free;
  }
}

/// Details about the boat a sailor is currently sailing on.
class BoatProfile {
  const BoatProfile({
    required this.name,
    this.boatClass = '',
    this.sailNumber = '',
    this.homeClub = '',
    this.rating = '',
  });

  factory BoatProfile.fromJson(Map<String, dynamic> json) {
    return BoatProfile(
      name: (json['name'] as String? ?? '').trim(),
      boatClass: (json['boatClass'] as String? ?? '').trim(),
      sailNumber: (json['sailNumber'] as String? ?? '').trim(),
      homeClub: (json['homeClub'] as String? ?? '').trim(),
      rating: (json['rating'] as String? ?? '').trim(),
    );
  }

  final String name;
  final String boatClass;
  final String sailNumber;
  final String homeClub;
  final String rating;

  bool get isValid => name.trim().isNotEmpty;

  /// Compact one-line summary for headers and cards.
  String get summary {
    final parts = <String>[
      name.trim(),
      if (boatClass.trim().isNotEmpty) boatClass.trim(),
      if (sailNumber.trim().isNotEmpty) '#${sailNumber.trim()}',
    ];
    return parts.join(' · ');
  }

  BoatProfile copyWith({
    String? name,
    String? boatClass,
    String? sailNumber,
    String? homeClub,
    String? rating,
  }) {
    return BoatProfile(
      name: name ?? this.name,
      boatClass: boatClass ?? this.boatClass,
      sailNumber: sailNumber ?? this.sailNumber,
      homeClub: homeClub ?? this.homeClub,
      rating: rating ?? this.rating,
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name.trim(),
    'boatClass': boatClass.trim(),
    'sailNumber': sailNumber.trim(),
    'homeClub': homeClub.trim(),
    'rating': rating.trim(),
  };

  @override
  bool operator ==(Object other) {
    return other is BoatProfile &&
        other.name == name &&
        other.boatClass == boatClass &&
        other.sailNumber == sailNumber &&
        other.homeClub == homeClub &&
        other.rating == rating;
  }

  @override
  int get hashCode =>
      Object.hash(name, boatClass, sailNumber, homeClub, rating);
}

/// Lightweight summary of a recorded sailing activity, suitable for both the
/// Profile screen and syncing to Firestore without uploading full GPX payloads.
class RecordedActivitySummary {
  const RecordedActivitySummary({
    required this.id,
    required this.courseName,
    required this.startedAt,
    required this.finishedAt,
    required this.totalMarks,
    required this.finalMarkIndex,
    required this.completedCourse,
    required this.pointCount,
    required this.distanceNm,
    this.boatName,
  });

  factory RecordedActivitySummary.fromSessionEntry(
    RaceSessionEntry entry, {
    String? boatName,
  }) {
    final record = entry.record;
    return RecordedActivitySummary(
      id: entry.id,
      courseName: record.courseName,
      startedAt: record.startedAt.toUtc(),
      finishedAt: record.finishedAt.toUtc(),
      totalMarks: record.totalMarks,
      finalMarkIndex: record.finalMarkIndex,
      completedCourse: record.completedCourse,
      pointCount: record.pointCount,
      distanceNm: computeTrackDistanceNm(record.track),
      boatName: boatName?.trim().isEmpty == true ? null : boatName?.trim(),
    );
  }

  factory RecordedActivitySummary.fromJson(Map<String, dynamic> json) {
    return RecordedActivitySummary(
      id: json['id'] as String,
      courseName: json['courseName'] as String? ?? 'Race',
      startedAt: _parseDateTime(json['startedAt']),
      finishedAt: _parseDateTime(json['finishedAt']),
      totalMarks: (json['totalMarks'] as num?)?.toInt() ?? 0,
      finalMarkIndex: (json['finalMarkIndex'] as num?)?.toInt() ?? 0,
      completedCourse: json['completedCourse'] as bool? ?? false,
      pointCount: (json['pointCount'] as num?)?.toInt() ?? 0,
      distanceNm: (json['distanceNm'] as num?)?.toDouble() ?? 0.0,
      boatName: (json['boatName'] as String?)?.trim().isEmpty == true
          ? null
          : (json['boatName'] as String?)?.trim(),
    );
  }

  final String id;
  final String courseName;
  final DateTime startedAt;
  final DateTime finishedAt;
  final int totalMarks;
  final int finalMarkIndex;
  final bool completedCourse;
  final int pointCount;
  final double distanceNm;
  final String? boatName;

  Duration get duration {
    final diff = finishedAt.difference(startedAt);
    return diff.isNegative ? Duration.zero : diff;
  }

  String get formattedDate {
    final local = startedAt.toLocal();
    return '${_two(local.month)}/${_two(local.day)}/${local.year}';
  }

  String get formattedDuration {
    final d = duration;
    if (d.inHours > 0) {
      return '${d.inHours}h ${d.inMinutes.remainder(60)}m';
    }
    if (d.inMinutes > 0) {
      return '${d.inMinutes}m ${d.inSeconds.remainder(60)}s';
    }
    return '${d.inSeconds}s';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'courseName': courseName,
    'startedAt': startedAt.toUtc().toIso8601String(),
    'finishedAt': finishedAt.toUtc().toIso8601String(),
    'totalMarks': totalMarks,
    'finalMarkIndex': finalMarkIndex,
    'completedCourse': completedCourse,
    'pointCount': pointCount,
    'distanceNm': double.parse(distanceNm.toStringAsFixed(3)),
    if (boatName != null && boatName!.isNotEmpty) 'boatName': boatName,
  };
}

/// Computes cumulative track distance in nautical miles from recorded GPS points.
double computeTrackDistanceNm(List<RaceTrackPoint> track) {
  if (track.length < 2) return 0.0;
  var meters = 0.0;
  for (var i = 1; i < track.length; i++) {
    meters += distanceMeters(
      LatLng(track[i - 1].latitude, track[i - 1].longitude),
      LatLng(track[i].latitude, track[i].longitude),
    );
  }
  return metersToNm(meters);
}

/// Sailor profile persisted in Firestore (`users/{uid}`) and cached on-device.
class UserProfile {
  const UserProfile({
    required this.uid,
    required this.email,
    required this.displayName,
    this.photoUrl,
    this.providerIds = const [],
    this.membershipTier = MembershipTier.free,
    this.boat,
    this.recordedActivityCount = 0,
    required this.createdAt,
    required this.updatedAt,
    required this.lastSignInAt,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    final rawBoat = json['boat'];
    BoatProfile? boat;
    if (rawBoat is Map) {
      final parsed = BoatProfile.fromJson(Map<String, dynamic>.from(rawBoat));
      if (parsed.isValid) boat = parsed;
    }
    final rawProviders = json['providerIds'];
    final providers = rawProviders is List
        ? rawProviders.whereType<String>().toList(growable: false)
        : const <String>[];
    final now = DateTime.now().toUtc();
    return UserProfile(
      uid: json['uid'] as String? ?? '',
      email: (json['email'] as String? ?? '').trim(),
      displayName: (json['displayName'] as String? ?? '').trim(),
      photoUrl: (json['photoUrl'] as String?)?.trim().isEmpty == true
          ? null
          : (json['photoUrl'] as String?)?.trim(),
      providerIds: providers,
      membershipTier: MembershipTier.fromId(json['membershipTier'] as String?),
      boat: boat,
      recordedActivityCount:
          (json['recordedActivityCount'] as num?)?.toInt() ?? 0,
      createdAt: _parseDateTime(json['createdAt'], fallback: now),
      updatedAt: _parseDateTime(json['updatedAt'], fallback: now),
      lastSignInAt: _parseDateTime(json['lastSignInAt'], fallback: now),
    );
  }

  final String uid;
  final String email;
  final String displayName;
  final String? photoUrl;
  final List<String> providerIds;
  final MembershipTier membershipTier;
  final BoatProfile? boat;
  final int recordedActivityCount;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime lastSignInAt;

  /// Friendly name for UI headers, falling back to the email local part.
  String get effectiveName {
    final trimmed = displayName.trim();
    if (trimmed.isNotEmpty) return trimmed;
    final at = email.indexOf('@');
    if (at > 0) return email.substring(0, at);
    return 'Sailor';
  }

  /// Up to two uppercase initials for avatar placeholders.
  String get initials {
    final parts = effectiveName
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'S';
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  bool get hasGoogleProvider => providerIds.contains('google.com');
  bool get hasPasswordProvider => providerIds.contains('password');

  UserProfile copyWith({
    String? email,
    String? displayName,
    String? photoUrl,
    bool clearPhotoUrl = false,
    List<String>? providerIds,
    MembershipTier? membershipTier,
    BoatProfile? boat,
    bool clearBoat = false,
    int? recordedActivityCount,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? lastSignInAt,
  }) {
    return UserProfile(
      uid: uid,
      email: email ?? this.email,
      displayName: displayName ?? this.displayName,
      photoUrl: clearPhotoUrl ? null : (photoUrl ?? this.photoUrl),
      providerIds: providerIds ?? this.providerIds,
      membershipTier: membershipTier ?? this.membershipTier,
      boat: clearBoat ? null : (boat ?? this.boat),
      recordedActivityCount:
          recordedActivityCount ?? this.recordedActivityCount,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      lastSignInAt: lastSignInAt ?? this.lastSignInAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'uid': uid,
    'email': email,
    'displayName': displayName,
    'photoUrl': photoUrl,
    'providerIds': providerIds,
    'membershipTier': membershipTier.id,
    'boat': boat?.toJson(),
    'recordedActivityCount': recordedActivityCount,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'lastSignInAt': lastSignInAt.toUtc().toIso8601String(),
  };
}

DateTime _parseDateTime(Object? value, {DateTime? fallback}) {
  if (value is DateTime) return value.toUtc();
  if (value is String && value.isNotEmpty) {
    final parsed = DateTime.tryParse(value);
    if (parsed != null) return parsed.toUtc();
  }
  return (fallback ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true))
      .toUtc();
}

String _two(int value) => value.toString().padLeft(2, '0');
