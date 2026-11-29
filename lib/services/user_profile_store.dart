import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/user_profile.dart';
import 'auth_service.dart';
import 'race_session_store.dart';

/// Remote persistence contract for [UserProfileStore] so unit/widget tests can
/// inject an in-memory backend without requiring live Firestore channels.
abstract class UserProfileBackend {
  Future<UserProfile?> fetchProfile(String uid);
  Future<void> createProfile(UserProfile profile);
  Future<void> updateProfile(UserProfile profile);
  Future<void> saveActivitySummary(String uid, RecordedActivitySummary summary);
  Future<List<RecordedActivitySummary>> listActivitySummaries(String uid);
  Future<void> deleteUserData(String uid);
}

/// Cloud Firestore implementation storing users under `users/{uid}` and
/// lightweight activity summaries under `users/{uid}/activities/{activityId}`.
class FirestoreUserProfileBackend implements UserProfileBackend {
  FirestoreUserProfileBackend(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _users =>
      _firestore.collection('users');

  DocumentReference<Map<String, dynamic>> _userDoc(String uid) =>
      _users.doc(uid);

  CollectionReference<Map<String, dynamic>> _activities(String uid) =>
      _userDoc(uid).collection('activities');

  @override
  Future<UserProfile?> fetchProfile(String uid) async {
    final snapshot = await _userDoc(uid).get();
    final data = snapshot.data();
    if (!snapshot.exists || data == null) return null;
    return UserProfile.fromJson(_normalizeFirestoreMap(data, fallbackUid: uid));
  }

  @override
  Future<void> createProfile(UserProfile profile) async {
    await _userDoc(profile.uid).set({
      'uid': profile.uid,
      'email': profile.email,
      'displayName': profile.displayName,
      'photoUrl': profile.photoUrl,
      'providerIds': profile.providerIds,
      'membershipTier': MembershipTier.free.id,
      'boat': profile.boat?.toJson(),
      'recordedActivityCount': profile.recordedActivityCount,
      'createdAt': Timestamp.fromDate(profile.createdAt.toUtc()),
      'updatedAt': Timestamp.fromDate(profile.updatedAt.toUtc()),
      'lastSignInAt': Timestamp.fromDate(profile.lastSignInAt.toUtc()),
    });
  }

  @override
  Future<void> updateProfile(UserProfile profile) async {
    // Intentionally omit `membershipTier` and `createdAt` on updates so
    // Firestore Security Rules can enforce them as immutable by clients.
    await _userDoc(profile.uid).update({
      'email': profile.email,
      'displayName': profile.displayName,
      'photoUrl': profile.photoUrl,
      'providerIds': profile.providerIds,
      'boat': profile.boat?.toJson(),
      'recordedActivityCount': profile.recordedActivityCount,
      'updatedAt': Timestamp.fromDate(profile.updatedAt.toUtc()),
      'lastSignInAt': Timestamp.fromDate(profile.lastSignInAt.toUtc()),
    });
  }

  @override
  Future<void> saveActivitySummary(
    String uid,
    RecordedActivitySummary summary,
  ) async {
    final docId = _firestoreSafeId(summary.id);
    await _activities(uid).doc(docId).set({
      'id': summary.id,
      'courseName': summary.courseName,
      'startedAt': Timestamp.fromDate(summary.startedAt.toUtc()),
      'finishedAt': Timestamp.fromDate(summary.finishedAt.toUtc()),
      'totalMarks': summary.totalMarks,
      'finalMarkIndex': summary.finalMarkIndex,
      'completedCourse': summary.completedCourse,
      'pointCount': summary.pointCount,
      'distanceNm': double.parse(summary.distanceNm.toStringAsFixed(3)),
      if (summary.boatName != null) 'boatName': summary.boatName,
    });
  }

  @override
  Future<List<RecordedActivitySummary>> listActivitySummaries(
    String uid,
  ) async {
    final query = await _activities(uid).get();
    final items = query.docs
        .map(
          (doc) => RecordedActivitySummary.fromJson(
            _normalizeFirestoreMap(doc.data(), fallbackId: doc.id),
          ),
        )
        .toList();
    items.sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return items;
  }

  @override
  Future<void> deleteUserData(String uid) async {
    final activities = await _activities(uid).get();
    for (final doc in activities.docs) {
      await doc.reference.delete();
    }
    await _userDoc(uid).delete();
  }

  static String _firestoreSafeId(String raw) =>
      raw.replaceAll('/', '_').replaceAll('..', '_');

  static Map<String, dynamic> _normalizeFirestoreMap(
    Map<String, dynamic> raw, {
    String? fallbackUid,
    String? fallbackId,
  }) {
    final normalized = <String, dynamic>{};
    for (final entry in raw.entries) {
      final value = entry.value;
      if (value is Timestamp) {
        normalized[entry.key] = value.toDate().toUtc().toIso8601String();
      } else {
        normalized[entry.key] = value;
      }
    }
    if (fallbackUid != null && (normalized['uid'] as String? ?? '').isEmpty) {
      normalized['uid'] = fallbackUid;
    }
    if (fallbackId != null && (normalized['id'] as String? ?? '').isEmpty) {
      normalized['id'] = fallbackId;
    }
    return normalized;
  }
}

/// Offline-first store for [UserProfile] and synced activity summaries.
///
/// Always caches locally in [SharedPreferences] so profile and registered boat
/// details remain available offshore without cell service, and synchronizes to
/// Cloud Firestore whenever [backend] is configured and reachable.
class UserProfileStore extends ChangeNotifier {
  UserProfileStore({UserProfileBackend? backend, DateTime Function()? now})
    : _backend = backend,
      _now = now ?? (() => DateTime.now().toUtc());

  static const _profileKeyPrefix = 'sail_race_user_profile_v1_';

  final UserProfileBackend? _backend;
  final DateTime Function() _now;

  UserProfile? _cachedProfile;

  UserProfile? get cachedProfile => _cachedProfile;

  /// Loads cached profile for [user] and reconciles with Firestore (creating
  /// the `users/{uid}` document on first sign-in so the user list is captured).
  Future<UserProfile> syncOnSignIn(
    AuthUser user, {
    int? localActivityCount,
  }) async {
    final now = _now();
    final local = await loadCached(user.uid);
    final baseProfile = _mergeAuthIntoProfile(
      user: user,
      existing: local,
      now: now,
      localActivityCount: localActivityCount,
    );

    await _saveCached(baseProfile);
    _setCurrent(baseProfile);

    final backend = _backend;
    if (backend == null) {
      return baseProfile;
    }

    try {
      final remote = await backend.fetchProfile(user.uid);
      if (remote == null) {
        await backend.createProfile(baseProfile);
        return baseProfile;
      }

      final merged = _mergeAuthIntoProfile(
        user: user,
        existing: remote.copyWith(
          boat: remote.boat ?? local?.boat,
          recordedActivityCount: _maxInt(
            remote.recordedActivityCount,
            _maxInt(local?.recordedActivityCount ?? 0, localActivityCount ?? 0),
          ),
        ),
        now: now,
        localActivityCount: localActivityCount,
      );
      await backend.updateProfile(merged);
      await _saveCached(merged);
      _setCurrent(merged);
      return merged;
    } catch (error) {
      debugPrint(
        'Firestore profile sync skipped (offline or unavailable): $error',
      );
      return baseProfile;
    }
  }

  /// Loads the locally cached profile for [uid], or `null` if none exists yet.
  Future<UserProfile?> loadCached(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_profileKeyPrefix$uid');
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final profile = UserProfile.fromJson(decoded);
      if (_cachedProfile?.uid != profile.uid) {
        _setCurrent(profile);
      }
      return profile;
    } catch (_) {
      return null;
    }
  }

  /// Registers, updates, or clears the boat on [current] and syncs to Firestore.
  ///
  /// Returns `(profile, syncedToCloud)`. Local persistence always succeeds even
  /// if the device is offline.
  Future<({UserProfile profile, bool syncedToCloud})> saveBoat(
    UserProfile current,
    BoatProfile? boat,
  ) async {
    final now = _now();
    final updated = boat == null || !boat.isValid
        ? current.copyWith(clearBoat: true, updatedAt: now)
        : current.copyWith(boat: boat, updatedAt: now);

    await _saveCached(updated);
    _setCurrent(updated);

    final synced = await _pushProfile(updated);
    return (profile: updated, syncedToCloud: synced);
  }

  /// Updates the sailor's display name locally and in Firestore.
  Future<({UserProfile profile, bool syncedToCloud})> saveDisplayName(
    UserProfile current,
    String displayName,
  ) async {
    final now = _now();
    final updated = current.copyWith(
      displayName: displayName.trim(),
      updatedAt: now,
    );
    await _saveCached(updated);
    _setCurrent(updated);

    final synced = await _pushProfile(updated);
    return (profile: updated, syncedToCloud: synced);
  }

  /// Best-effort sync of a newly recorded race session summary to Firestore.
  Future<bool> syncRecordedActivity({
    required AuthUser user,
    required RaceSessionEntry entry,
    int? totalLocalCount,
  }) async {
    final existing = await loadCached(user.uid);
    final boatName = existing?.boat?.name;
    final summary = RecordedActivitySummary.fromSessionEntry(
      entry,
      boatName: boatName,
    );

    if (existing != null) {
      final nextCount = _maxInt(
        existing.recordedActivityCount + 1,
        totalLocalCount ?? 0,
      );
      final updated = existing.copyWith(
        recordedActivityCount: nextCount,
        updatedAt: _now(),
      );
      await _saveCached(updated);
      _setCurrent(updated);
    }

    final backend = _backend;
    if (backend == null) return false;
    try {
      await backend.saveActivitySummary(user.uid, summary);
      final current = _cachedProfile;
      if (current != null && current.uid == user.uid) {
        await _pushProfile(current);
      }
      return true;
    } catch (error) {
      debugPrint('Could not sync recorded activity to Firestore: $error');
      return false;
    }
  }

  /// Fetches cloud-synced activity summaries for [uid] (returns empty offline).
  Future<List<RecordedActivitySummary>> listSyncedActivities(String uid) async {
    final backend = _backend;
    if (backend == null) return const [];
    try {
      return await backend.listActivitySummaries(uid);
    } catch (error) {
      debugPrint('Could not fetch synced activities: $error');
      return const [];
    }
  }

  /// Deletes the user's cloud profile & synced activity summaries and clears
  /// the local profile cache.
  Future<void> deleteUserData(String uid) async {
    final backend = _backend;
    if (backend != null) {
      try {
        await backend.deleteUserData(uid);
      } catch (error) {
        debugPrint('Could not delete remote user profile: $error');
      }
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('$_profileKeyPrefix$uid');
    if (_cachedProfile?.uid == uid) {
      _setCurrent(null);
    }
  }

  /// Clears in-memory cached state when signing out (keeps device-local cache
  /// keyed by uid in case the same user signs back in offline).
  void clearActiveSession() {
    _setCurrent(null);
  }

  Future<bool> _pushProfile(UserProfile profile) async {
    final backend = _backend;
    if (backend == null) return false;
    try {
      final remote = await backend.fetchProfile(profile.uid);
      if (remote == null) {
        await backend.createProfile(profile);
      } else {
        await backend.updateProfile(profile);
      }
      return true;
    } catch (error) {
      debugPrint('Could not sync profile to Firestore: $error');
      return false;
    }
  }

  Future<void> _saveCached(UserProfile profile) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      '$_profileKeyPrefix${profile.uid}',
      jsonEncode(profile.toJson()),
    );
  }

  UserProfile _mergeAuthIntoProfile({
    required AuthUser user,
    required UserProfile? existing,
    required DateTime now,
    int? localActivityCount,
  }) {
    final mergedName = (existing?.displayName.trim().isNotEmpty == true)
        ? existing!.displayName.trim()
        : (user.displayName ?? '').trim();
    final mergedPhoto = (user.photoUrl ?? '').trim().isNotEmpty
        ? user.photoUrl!.trim()
        : existing?.photoUrl;
    final mergedProviders = {
      ...?existing?.providerIds,
      ...user.providerIds,
    }.toList(growable: false);

    return UserProfile(
      uid: user.uid,
      email: (user.email ?? existing?.email ?? '').trim(),
      displayName: mergedName,
      photoUrl: mergedPhoto,
      providerIds: mergedProviders,
      membershipTier: existing?.membershipTier ?? MembershipTier.free,
      boat: existing?.boat,
      recordedActivityCount: _maxInt(
        existing?.recordedActivityCount ?? 0,
        localActivityCount ?? 0,
      ),
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
      lastSignInAt: now,
    );
  }

  void _setCurrent(UserProfile? profile) {
    _cachedProfile = profile;
    notifyListeners();
  }

  static int _maxInt(int a, int b) => a > b ? a : b;
}
