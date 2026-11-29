import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sail_race_computer/models/user_profile.dart';
import 'package:sail_race_computer/screens/settings_screen.dart';
import 'package:sail_race_computer/services/auth_service.dart';
import 'package:sail_race_computer/services/user_profile_store.dart';

class _StubAuthService implements AuthService {
  _StubAuthService(this._user);

  final AuthUser? _user;
  final _ctrl = StreamController<AuthUser?>.broadcast();

  @override
  Stream<AuthUser?> get authStateChanges => _ctrl.stream;

  @override
  AuthUser? get currentUser => _user;

  @override
  Future<AuthUser> createAccountWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) => throw UnimplementedError();

  @override
  Future<void> deleteAccount({
    String? password,
    Future<void> Function(String uid)? onBeforeDelete,
  }) => throw UnimplementedError();

  @override
  Future<void> sendPasswordResetEmail({required String email}) =>
      throw UnimplementedError();

  @override
  Future<AuthUser> signInWithEmail({
    required String email,
    required String password,
  }) => throw UnimplementedError();

  @override
  Future<AuthUser?> signInWithGoogle() => throw UnimplementedError();

  @override
  Future<void> signOut() => throw UnimplementedError();

  @override
  Future<AuthUser?> updateDisplayName(String displayName) =>
      throw UnimplementedError();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('shows the bundled app version on the settings screen', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: SettingsScreen()));
    await tester.pumpAndSettle();

    expect(find.text('App Version'), findsOneWidget);
    expect(find.text('Version 1.0.1'), findsOneWidget);
  });

  testWidgets('shows prominent sign-in profile card when signed out', (
    tester,
  ) async {
    final auth = _StubAuthService(null);
    await tester.pumpWidget(
      MaterialApp(home: SettingsScreen(authService: auth)),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('settings-profile-card')), findsOneWidget);
    expect(find.byKey(const Key('settings-sign-in-cta')), findsOneWidget);
    expect(find.text('Sailor Profile & Boat'), findsOneWidget);
  });

  testWidgets(
    'shows sailor name, Free badge, and registered boat when signed in',
    (tester) async {
      const user = AuthUser(
        uid: 'u-1',
        email: 'alex@example.com',
        displayName: 'Alex Sailor',
        providerIds: ['google.com'],
      );
      final auth = _StubAuthService(user);
      final store = UserProfileStore();
      final synced = await store.syncOnSignIn(user);
      await store.saveBoat(
        synced,
        const BoatProfile(name: 'Sea Breeze', boatClass: 'J/70'),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: SettingsScreen(authService: auth, profileStore: store),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Alex Sailor'), findsOneWidget);
      expect(find.text('Free'), findsOneWidget);
      expect(find.text('Sailing on Sea Breeze · J/70'), findsOneWidget);
    },
  );
}
