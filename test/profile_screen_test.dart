import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sail_race_computer/screens/profile_screen.dart';
import 'package:sail_race_computer/services/auth_service.dart';
import 'package:sail_race_computer/services/race_session_store.dart';
import 'package:sail_race_computer/services/user_profile_store.dart';

class FakeAuthService implements AuthService {
  FakeAuthService({AuthUser? initialUser}) : _current = initialUser;

  final _controller = StreamController<AuthUser?>.broadcast();
  AuthUser? _current;

  bool cancelGoogleNext = false;
  Object? nextError;
  int googleSignInCalls = 0;
  int resetCalls = 0;
  String? lastDeletePassword;

  @override
  Stream<AuthUser?> get authStateChanges => _controller.stream;

  @override
  AuthUser? get currentUser => _current;

  void _emit(AuthUser? user) {
    _current = user;
    if (!_controller.isClosed) _controller.add(user);
  }

  @override
  Future<AuthUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    if (nextError != null) {
      final err = nextError!;
      nextError = null;
      throw err;
    }
    final user = AuthUser(
      uid: 'email-uid',
      email: email,
      displayName: 'Email Sailor',
      providerIds: const ['password'],
    );
    _emit(user);
    return user;
  }

  @override
  Future<AuthUser> createAccountWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) async {
    if (nextError != null) {
      final err = nextError!;
      nextError = null;
      throw err;
    }
    final user = AuthUser(
      uid: 'created-uid',
      email: email,
      displayName: displayName,
      providerIds: const ['password'],
    );
    _emit(user);
    return user;
  }

  @override
  Future<AuthUser?> signInWithGoogle() async {
    googleSignInCalls++;
    if (nextError != null) {
      final err = nextError!;
      nextError = null;
      throw err;
    }
    if (cancelGoogleNext) {
      cancelGoogleNext = false;
      return null;
    }
    const user = AuthUser(
      uid: 'google-uid',
      email: 'g.sailor@gmail.com',
      displayName: 'Grace Hopper',
      providerIds: ['google.com'],
    );
    _emit(user);
    return user;
  }

  @override
  Future<void> sendPasswordResetEmail({required String email}) async {
    resetCalls++;
  }

  @override
  Future<AuthUser?> updateDisplayName(String displayName) async {
    final current = _current;
    if (current == null) return null;
    final updated = AuthUser(
      uid: current.uid,
      email: current.email,
      displayName: displayName,
      photoUrl: current.photoUrl,
      providerIds: current.providerIds,
    );
    _emit(updated);
    return updated;
  }

  @override
  Future<void> signOut() async {
    _emit(null);
  }

  @override
  Future<void> deleteAccount({
    String? password,
    Future<void> Function(String uid)? onBeforeDelete,
  }) async {
    lastDeletePassword = password;
    final current = _current;
    if (current != null && onBeforeDelete != null) {
      await onBeforeDelete(current.uid);
    }
    _emit(null);
  }

  Future<void> dispose() => _controller.close();
}

Future<void> _seedOneLocalRace() async {
  final store = RaceSessionStore();
  final start = DateTime.utc(2026, 7, 4, 15, 0, 0);
  final end = DateTime.utc(2026, 7, 4, 15, 32, 0);
  await store.saveCompleted(
    RaceSessionRecord(
      courseName: 'Columbia YC Beer Can',
      startedAt: start,
      finishedAt: end,
      totalMarks: 3,
      finalMarkIndex: 2,
      completedCourse: true,
      track: [
        RaceTrackPoint(
          recordedAt: start,
          latitude: 41.88,
          longitude: -87.62,
          accuracyM: 4,
          speedMs: 3.1,
          headingDeg: 45,
          altitudeM: 0,
        ),
        RaceTrackPoint(
          recordedAt: end,
          latitude: 41.89,
          longitude: -87.60,
          accuracyM: 4,
          speedMs: 3.1,
          headingDeg: 45,
          altitudeM: 0,
        ),
      ],
    ),
  );
}

Future<void> _scrollTo(
  WidgetTester tester,
  Finder finder, {
  double delta = 200,
}) async {
  await tester.scrollUntilVisible(
    finder,
    delta,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'supports Google sign-in, displays Free membership, boat registration, and recorded activities',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await _seedOneLocalRace();
      final auth = FakeAuthService();
      final profileStore = UserProfileStore();

      await tester.pumpWidget(
        MaterialApp(
          home: ProfileScreen(authService: auth, profileStore: profileStore),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Join Race Mate'), findsOneWidget);
      expect(find.text('1 recorded activity on this device'), findsOneWidget);

      // Cancelled Google sign-in stays on auth screen without error.
      auth.cancelGoogleNext = true;
      await tester.tap(find.byKey(const Key('google-sign-in-button')));
      await tester.pumpAndSettle();
      expect(find.text('Join Race Mate'), findsOneWidget);

      // Successful Google sign-in transitions to Sailor Profile.
      await tester.tap(find.byKey(const Key('google-sign-in-button')));
      await tester.pumpAndSettle();

      expect(find.text('Grace Hopper'), findsOneWidget);
      expect(find.text('g.sailor@gmail.com'), findsOneWidget);
      expect(find.text('Google Account'), findsOneWidget);
      expect(find.byKey(const Key('membership-tier-badge')), findsOneWidget);
      expect(find.text('Free'), findsOneWidget);

      // Edit display name.
      await tester.tap(find.byKey(const Key('profile-edit-name-button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'Capt. Grace',
      );
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(FilledButton, 'Save'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Capt. Grace'), findsOneWidget);

      // Register a boat on the profile.
      await tester.tap(find.byKey(const Key('register-boat-button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('boat-name-field')),
        'Wind Dancer',
      );
      await tester.enterText(find.byKey(const Key('boat-class-field')), 'J/70');
      await tester.enterText(
        find.byKey(const Key('boat-sail-number-field')),
        'USA 412',
      );
      await tester.enterText(
        find.byKey(const Key('boat-club-field')),
        'Columbia YC',
      );
      await tester.enterText(
        find.byKey(const Key('boat-rating-field')),
        'PHRF 114',
      );
      await tester.tap(find.byKey(const Key('boat-save-button')));
      await tester.pumpAndSettle();

      expect(find.text('Wind Dancer'), findsOneWidget);
      expect(find.text('Class: J/70'), findsOneWidget);
      expect(find.text('Sail #: USA 412'), findsOneWidget);
      expect(find.text('Club: Columbia YC'), findsOneWidget);
      expect(find.text('Rating: PHRF 114'), findsOneWidget);

      // Verify recorded activities section displays seeded local race.
      await _scrollTo(tester, find.text('Columbia YC Beer Can'));
      expect(find.text('Recorded Activities'), findsOneWidget);
      expect(find.text('Columbia YC Beer Can'), findsOneWidget);

      await tester.tap(find.text('Columbia YC Beer Can'));
      await tester.pumpAndSettle();
      expect(find.text('Share GPX'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      // Remove the boat.
      await _scrollTo(
        tester,
        find.byKey(const Key('remove-boat-button')),
        delta: -200,
      );
      await tester.tap(find.byKey(const Key('remove-boat-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('register-boat-button')), findsOneWidget);

      // Sign out returns to auth entry view.
      await _scrollTo(
        tester,
        find.byKey(const Key('profile-sign-out-button')),
        delta: 300,
      );
      await tester.tap(find.byKey(const Key('profile-sign-out-button')));
      await tester.pumpAndSettle();
      expect(find.text('Join Race Mate'), findsOneWidget);

      await auth.dispose();
    },
  );

  testWidgets(
    'supports email account creation, password reset, and account deletion',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final auth = FakeAuthService();
      final profileStore = UserProfileStore();

      await tester.pumpWidget(
        MaterialApp(
          home: ProfileScreen(authService: auth, profileStore: profileStore),
        ),
      );
      await tester.pumpAndSettle();

      // Forgot password flow.
      await tester.tap(find.text('Forgot password?'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('auth-email-field')),
        'crew@example.com',
      );
      await tester.tap(find.byKey(const Key('auth-submit-button')));
      await tester.pumpAndSettle();
      expect(auth.resetCalls, 1);
      expect(find.textContaining('reset link is on its way'), findsOneWidget);

      // Switch to Create account and submit.
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('auth-display-name-field')),
        'Taylor Crew',
      );
      await tester.enterText(
        find.byKey(const Key('auth-email-field')),
        'crew@example.com',
      );
      await tester.enterText(
        find.byKey(const ValueKey('auth-password-create')),
        'sailing123',
      );
      await tester.tap(find.byKey(const Key('auth-submit-button')));
      await tester.pumpAndSettle();

      expect(find.text('Taylor Crew'), findsOneWidget);
      expect(find.text('Email Account'), findsOneWidget);

      // Wait for the password-reset SnackBar to dismiss before tapping at the bottom.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // Delete account prompts for password on password accounts.
      await _scrollTo(
        tester,
        find.byKey(const Key('profile-delete-account-button')),
        delta: 300,
      );
      await tester.tap(find.byKey(const Key('profile-delete-account-button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'sailing123',
      );
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(FilledButton, 'Delete account'),
        ),
      );
      await tester.pumpAndSettle();

      expect(auth.lastDeletePassword, 'sailing123');
      expect(find.text('Join Race Mate'), findsOneWidget);

      await auth.dispose();
    },
  );
}
