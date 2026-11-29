import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../services/race_session_store.dart';
import '../services/user_profile_store.dart';
import 'profile_screen.dart';

/// Backwards-compatible entry point to [ProfileScreen].
class AccountScreen extends StatelessWidget {
  const AccountScreen({
    super.key,
    this.auth,
    this.authService,
    this.profileStore,
    this.sessionStore,
    this.onOpenRecordings,
  }) : assert(
         auth != null || authService != null,
         'Provide either auth or authService.',
       );

  final FirebaseAuth? auth;
  final AuthService? authService;
  final UserProfileStore? profileStore;
  final RaceSessionStore? sessionStore;
  final VoidCallback? onOpenRecordings;

  @override
  Widget build(BuildContext context) {
    return ProfileScreen(
      authService: authService ?? FirebaseAuthService(auth!),
      profileStore: profileStore ?? UserProfileStore(),
      sessionStore: sessionStore,
      onOpenRecordings: onOpenRecordings,
    );
  }
}
