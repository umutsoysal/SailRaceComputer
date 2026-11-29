import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sail_race_computer/models/user_profile.dart';
import 'package:sail_race_computer/services/auth_service.dart';
import 'package:sail_race_computer/services/race_session_store.dart';
import 'package:sail_race_computer/services/user_profile_store.dart';

class _InMemoryProfileBackend implements UserProfileBackend {
  final Map<String, UserProfile> profiles = {};
  final Map<String, Map<String, RecordedActivitySummary>> activities = {};
  bool shouldFail = false;

  @override
  Future<UserProfile?> fetchProfile(String uid) async {
    if (shouldFail) throw StateError('offline');
    return profiles[uid];
  }

  @override
  Future<void> createProfile(UserProfile profile) async {
    if (shouldFail) throw StateError('offline');
    profiles[profile.uid] = profile;
  }

  @override
  Future<void> updateProfile(UserProfile profile) async {
    if (shouldFail) throw StateError('offline');
    profiles[profile.uid] = profile;
  }

  @override
  Future<void> saveActivitySummary(
    String uid,
    RecordedActivitySummary summary,
  ) async {
    if (shouldFail) throw StateError('offline');
    activities.putIfAbsent(uid, () => {})[summary.id] = summary;
  }

  @override
  Future<List<RecordedActivitySummary>> listActivitySummaries(
    String uid,
  ) async {
    if (shouldFail) throw StateError('offline');
    final list =
        (activities[uid]?.values.toList() ?? <RecordedActivitySummary>[])
          ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return list;
  }

  @override
  Future<void> deleteUserData(String uid) async {
    if (shouldFail) throw StateError('offline');
    profiles.remove(uid);
    activities.remove(uid);
  }
}

RaceSessionEntry _sampleEntry({
  String id = 'race:1',
  String courseName = 'Wednesday Beer Can',
}) {
  final startedAt = DateTime.utc(2026, 7, 1, 18, 0, 0);
  final finishedAt = DateTime.utc(2026, 7, 1, 18, 45, 30);
  final record = RaceSessionRecord(
    courseName: courseName,
    startedAt: startedAt,
    finishedAt: finishedAt,
    totalMarks: 3,
    finalMarkIndex: 2,
    completedCourse: true,
    track: [
      RaceTrackPoint(
        recordedAt: startedAt,
        latitude: 41.8800,
        longitude: -87.6200,
        accuracyM: 5,
        speedMs: 3.0,
        headingDeg: 90,
        altitudeM: 0,
      ),
      RaceTrackPoint(
        recordedAt: finishedAt,
        latitude: 41.8800,
        longitude: -87.6000,
        accuracyM: 5,
        speedMs: 3.0,
        headingDeg: 90,
        altitudeM: 0,
      ),
    ],
  );
  return RaceSessionEntry(
    id: id,
    fileName: 'wednesday-beer-can.gpx',
    record: record,
    gpx: record.toGpx(),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('UserProfile & BoatProfile models', () {
    test('serializes and deserializes profile, boat, and activity summary', () {
      const boat = BoatProfile(
        name: 'Wind Dancer',
        boatClass: 'J/70',
        sailNumber: 'USA 412',
        homeClub: 'Columbia YC',
        rating: 'PHRF 114',
      );
      expect(boat.isValid, isTrue);
      expect(boat.summary, 'Wind Dancer · J/70 · #USA 412');
      expect(BoatProfile.fromJson(boat.toJson()), boat);
      expect(boat.copyWith(rating: 'PHRF 111').rating, 'PHRF 111');

      final now = DateTime.utc(2026, 11, 28, 12, 0);
      final profile = UserProfile(
        uid: 'u1',
        email: 'skipper@example.com',
        displayName: 'Alex Morgan',
        photoUrl: 'https://example.com/a.png',
        providerIds: const ['google.com'],
        boat: boat,
        recordedActivityCount: 2,
        createdAt: now,
        updatedAt: now,
        lastSignInAt: now,
      );

      final roundTripped = UserProfile.fromJson(profile.toJson());
      expect(roundTripped.uid, 'u1');
      expect(roundTripped.effectiveName, 'Alex Morgan');
      expect(roundTripped.initials, 'AM');
      expect(roundTripped.membershipTier, MembershipTier.free);
      expect(roundTripped.hasGoogleProvider, isTrue);
      expect(roundTripped.hasPasswordProvider, isFalse);
      expect(roundTripped.boat, boat);

      final noName = profile.copyWith(displayName: '', clearBoat: true);
      expect(noName.effectiveName, 'skipper');
      expect(noName.initials, 'S');
      expect(noName.boat, isNull);

      final summary = RecordedActivitySummary.fromSessionEntry(
        _sampleEntry(),
        boatName: 'Wind Dancer',
      );
      expect(summary.distanceNm, greaterThan(0.5));
      expect(summary.formattedDuration, '45m 30s');
      final roundTripSummary = RecordedActivitySummary.fromJson(
        summary.toJson(),
      );
      expect(roundTripSummary.courseName, 'Wednesday Beer Can');
      expect(roundTripSummary.boatName, 'Wind Dancer');
    });
  });

  group('UserProfileStore', () {
    test(
      'creates user profile in backend on first sign-in and caches locally',
      () async {
        final backend = _InMemoryProfileBackend();
        final store = UserProfileStore(
          backend: backend,
          now: () => DateTime.utc(2026, 11, 28, 15, 0),
        );
        const user = AuthUser(
          uid: 'uid-1',
          email: 'sailor@example.com',
          displayName: 'Jamie Sailor',
          providerIds: ['password'],
        );

        final profile = await store.syncOnSignIn(user, localActivityCount: 3);

        expect(profile.uid, 'uid-1');
        expect(profile.membershipTier, MembershipTier.free);
        expect(profile.recordedActivityCount, 3);
        expect(backend.profiles['uid-1']?.email, 'sailor@example.com');

        final cached = await store.loadCached('uid-1');
        expect(cached?.displayName, 'Jamie Sailor');
        expect(cached?.recordedActivityCount, 3);
      },
    );

    test(
      'saves boat, updates display name, syncs activity, and deletes data',
      () async {
        final backend = _InMemoryProfileBackend();
        final store = UserProfileStore(
          backend: backend,
          now: () => DateTime.utc(2026, 11, 28, 15, 0),
        );
        const user = AuthUser(
          uid: 'uid-2',
          email: 'helm@example.com',
          displayName: 'Sam',
          providerIds: ['google.com'],
        );

        final initial = await store.syncOnSignIn(user);
        const boat = BoatProfile(
          name: 'Lake Runner',
          boatClass: 'Tartan 10',
          sailNumber: '312',
        );

        final savedBoat = await store.saveBoat(initial, boat);
        expect(savedBoat.syncedToCloud, isTrue);
        expect(savedBoat.profile.boat, boat);
        expect(backend.profiles['uid-2']?.boat, boat);

        final renamed = await store.saveDisplayName(
          savedBoat.profile,
          'Sam Captain',
        );
        expect(renamed.syncedToCloud, isTrue);
        expect(renamed.profile.displayName, 'Sam Captain');

        final entry = _sampleEntry();
        final synced = await store.syncRecordedActivity(
          user: user,
          entry: entry,
        );
        expect(synced, isTrue);

        final cloudActivities = await store.listSyncedActivities('uid-2');
        expect(cloudActivities, hasLength(1));
        expect(cloudActivities.first.boatName, 'Lake Runner');

        await store.deleteUserData('uid-2');
        expect(backend.profiles.containsKey('uid-2'), isFalse);
        expect(await store.loadCached('uid-2'), isNull);
      },
    );

    test('falls back cleanly to local cache when offline', () async {
      final backend = _InMemoryProfileBackend()..shouldFail = true;
      final store = UserProfileStore(backend: backend);
      const user = AuthUser(
        uid: 'uid-offline',
        email: 'offshore@example.com',
        providerIds: ['password'],
      );

      final profile = await store.syncOnSignIn(user);
      expect(profile.email, 'offshore@example.com');

      final boatRes = await store.saveBoat(
        profile,
        const BoatProfile(name: 'Solo Star'),
      );
      expect(boatRes.syncedToCloud, isFalse);
      expect(boatRes.profile.boat?.name, 'Solo Star');
      expect((await store.loadCached('uid-offline'))?.boat?.name, 'Solo Star');

      expect(await store.listSyncedActivities('uid-offline'), isEmpty);
      store.clearActiveSession();
      expect(store.cachedProfile, isNull);
    });
  });

  group('authErrorMessage', () {
    test('maps Firebase, Google Sign-In, and custom errors cleanly', () {
      expect(authErrorMessage(const AuthFailure('Custom')), 'Custom');
      expect(
        authErrorMessage(FirebaseAuthException(code: 'email-already-in-use')),
        contains('already uses that email'),
      );
      expect(
        authErrorMessage(
          FirebaseAuthException(
            code: 'account-exists-with-different-credential',
          ),
        ),
        contains('different sign-in method'),
      );
      expect(
        authErrorMessage(FirebaseAuthException(code: 'unauthorized-domain')),
        contains('not authorized'),
      );
      expect(
        authErrorMessage(FirebaseAuthException(code: 'network-request-failed')),
        contains('internet connection'),
      );
      expect(
        authErrorMessage(
          const GoogleSignInException(code: GoogleSignInExceptionCode.canceled),
        ),
        contains('cancelled'),
      );
      expect(
        authErrorMessage(
          const GoogleSignInException(
            code: GoogleSignInExceptionCode.clientConfigurationError,
          ),
        ),
        contains('not configured'),
      );
      expect(authErrorMessage(Exception('other')), contains('Try again'));
    });
  });
}
