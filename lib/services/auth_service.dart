import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Immutable snapshot of the currently authenticated user.
class AuthUser {
  const AuthUser({
    required this.uid,
    this.email,
    this.displayName,
    this.photoUrl,
    this.providerIds = const [],
  });

  factory AuthUser.fromFirebaseUser(User user) {
    final providers = user.providerData
        .map((info) => info.providerId)
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList(growable: false);
    return AuthUser(
      uid: user.uid,
      email: user.email,
      displayName: user.displayName,
      photoUrl: user.photoURL,
      providerIds: providers,
    );
  }

  final String uid;
  final String? email;
  final String? displayName;
  final String? photoUrl;
  final List<String> providerIds;

  bool get hasPasswordProvider => providerIds.contains('password');
  bool get hasGoogleProvider => providerIds.contains('google.com');

  String get effectiveName {
    final trimmed = (displayName ?? '').trim();
    if (trimmed.isNotEmpty) return trimmed;
    final mail = (email ?? '').trim();
    final at = mail.indexOf('@');
    if (at > 0) return mail.substring(0, at);
    return 'Sailor';
  }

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
}

/// User-facing authentication error.
class AuthFailure implements Exception {
  const AuthFailure(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() => message;
}

/// Abstraction over authentication operations so screens can be tested cleanly
/// without requiring live Firebase platform channels.
abstract class AuthService {
  Stream<AuthUser?> get authStateChanges;
  AuthUser? get currentUser;

  Future<AuthUser> signInWithEmail({
    required String email,
    required String password,
  });

  Future<AuthUser> createAccountWithEmail({
    required String email,
    required String password,
    String? displayName,
  });

  /// Starts Google Sign-In. Returns `null` if the user cancels the flow.
  Future<AuthUser?> signInWithGoogle();

  Future<void> sendPasswordResetEmail({required String email});

  Future<AuthUser?> updateDisplayName(String displayName);

  Future<void> signOut();

  /// Reauthenticates (with [password] for email accounts or Google Sign-In for
  /// Google accounts), invokes [onBeforeDelete] while auth credentials are
  /// still valid so profile documents can be cleaned up, and deletes the user.
  Future<void> deleteAccount({
    String? password,
    Future<void> Function(String uid)? onBeforeDelete,
  });
}

/// Production [AuthService] backed by Firebase Authentication and
/// `google_sign_in` 7.x.
class FirebaseAuthService implements AuthService {
  FirebaseAuthService(this._auth);

  final FirebaseAuth _auth;
  Future<void>? _googleInitFuture;

  Future<void> _ensureGoogleInitialized() {
    if (kIsWeb) return Future<void>.value();
    return _googleInitFuture ??= GoogleSignIn.instance.initialize();
  }

  @override
  Stream<AuthUser?> get authStateChanges => _auth.userChanges().map(
    (user) => user == null ? null : AuthUser.fromFirebaseUser(user),
  );

  @override
  AuthUser? get currentUser {
    final user = _auth.currentUser;
    return user == null ? null : AuthUser.fromFirebaseUser(user);
  }

  @override
  Future<AuthUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = credential.user ?? _auth.currentUser;
      if (user == null) {
        throw const AuthFailure('Could not sign in. Try again.');
      }
      return AuthUser.fromFirebaseUser(user);
    } catch (error) {
      throw AuthFailure(
        authErrorMessage(error),
        code: error is FirebaseAuthException ? error.code : null,
      );
    }
  }

  @override
  Future<AuthUser> createAccountWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) async {
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = credential.user ?? _auth.currentUser;
      if (user == null) {
        throw const AuthFailure('Could not create your account. Try again.');
      }
      final trimmedName = (displayName ?? '').trim();
      if (trimmedName.isNotEmpty) {
        await user.updateDisplayName(trimmedName);
        await user.reload();
      }
      return AuthUser.fromFirebaseUser(_auth.currentUser ?? user);
    } catch (error) {
      if (error is AuthFailure) rethrow;
      throw AuthFailure(
        authErrorMessage(error),
        code: error is FirebaseAuthException ? error.code : null,
      );
    }
  }

  @override
  Future<AuthUser?> signInWithGoogle() async {
    try {
      if (kIsWeb) {
        final provider = GoogleAuthProvider()..addScope('email');
        final credential = await _auth.signInWithPopup(provider);
        final user = credential.user ?? _auth.currentUser;
        return user == null ? null : AuthUser.fromFirebaseUser(user);
      }

      await _ensureGoogleInitialized();
      final googleUser = await GoogleSignIn.instance.authenticate();
      final idToken = googleUser.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw const AuthFailure(
          'Google Sign-In did not return an identity token. '
          'Verify Google Sign-In is enabled in Firebase.',
        );
      }
      final credential = GoogleAuthProvider.credential(idToken: idToken);
      final result = await _auth.signInWithCredential(credential);
      final user = result.user ?? _auth.currentUser;
      return user == null ? null : AuthUser.fromFirebaseUser(user);
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled ||
          error.code == GoogleSignInExceptionCode.interrupted) {
        return null;
      }
      throw AuthFailure(authErrorMessage(error));
    } on FirebaseAuthException catch (error) {
      if (error.code == 'popup-closed-by-user' ||
          error.code == 'cancelled-popup-request') {
        return null;
      }
      throw AuthFailure(authErrorMessage(error), code: error.code);
    } catch (error) {
      if (error is AuthFailure) rethrow;
      throw AuthFailure(authErrorMessage(error));
    }
  }

  @override
  Future<void> sendPasswordResetEmail({required String email}) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (error) {
      if (error.code == 'user-not-found') return;
      throw AuthFailure(authErrorMessage(error), code: error.code);
    } catch (error) {
      throw AuthFailure(authErrorMessage(error));
    }
  }

  @override
  Future<AuthUser?> updateDisplayName(String displayName) async {
    final user = _auth.currentUser;
    if (user == null) return null;
    try {
      await user.updateDisplayName(displayName.trim());
      await user.reload();
      final refreshed = _auth.currentUser;
      return refreshed == null ? null : AuthUser.fromFirebaseUser(refreshed);
    } catch (error) {
      throw AuthFailure(authErrorMessage(error));
    }
  }

  @override
  Future<void> signOut() async {
    try {
      if (!kIsWeb) {
        try {
          await _ensureGoogleInitialized();
          await GoogleSignIn.instance.signOut();
        } catch (error) {
          debugPrint('Google sign-out skipped: $error');
        }
      }
      await _auth.signOut();
    } catch (error) {
      throw AuthFailure(authErrorMessage(error));
    }
  }

  @override
  Future<void> deleteAccount({
    String? password,
    Future<void> Function(String uid)? onBeforeDelete,
  }) async {
    final user = _auth.currentUser;
    if (user == null) return;
    final authUser = AuthUser.fromFirebaseUser(user);
    try {
      if (authUser.hasPasswordProvider) {
        final email = user.email;
        if (email == null || password == null || password.isEmpty) {
          throw const AuthFailure('Enter your password to confirm deletion.');
        }
        await user.reauthenticateWithCredential(
          EmailAuthProvider.credential(email: email, password: password),
        );
      } else if (authUser.hasGoogleProvider) {
        if (kIsWeb) {
          await user.reauthenticateWithPopup(GoogleAuthProvider());
        } else {
          await _ensureGoogleInitialized();
          final googleUser = await GoogleSignIn.instance.authenticate();
          final idToken = googleUser.authentication.idToken;
          if (idToken == null || idToken.isEmpty) {
            throw const AuthFailure(
              'Could not verify your Google account. Try again.',
            );
          }
          await user.reauthenticateWithCredential(
            GoogleAuthProvider.credential(idToken: idToken),
          );
        }
      }

      if (onBeforeDelete != null) {
        await onBeforeDelete(user.uid);
      }

      await user.delete();
      if (!kIsWeb) {
        try {
          await GoogleSignIn.instance.signOut();
        } catch (_) {}
      }
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled ||
          error.code == GoogleSignInExceptionCode.interrupted) {
        throw const AuthFailure('Account deletion cancelled.');
      }
      throw AuthFailure(authErrorMessage(error));
    } catch (error) {
      if (error is AuthFailure) rethrow;
      throw AuthFailure(
        authErrorMessage(error),
        code: error is FirebaseAuthException ? error.code : null,
      );
    }
  }
}

/// Translates Firebase Auth and Google Sign-In exceptions into concise,
/// actionable copy suitable for inline form errors.
String authErrorMessage(Object error) {
  if (error is AuthFailure) return error.message;
  if (error is GoogleSignInException) {
    return switch (error.code) {
      GoogleSignInExceptionCode.canceled ||
      GoogleSignInExceptionCode.interrupted => 'Google sign-in was cancelled.',
      GoogleSignInExceptionCode.clientConfigurationError ||
      GoogleSignInExceptionCode.providerConfigurationError =>
        'Google Sign-In is not configured for this build yet.',
      _ => 'Google sign-in failed. Please try again.',
    };
  }
  if (error is FirebaseAuthException) {
    return switch (error.code) {
      'invalid-email' => 'Enter a valid email address.',
      'invalid-credential' ||
      'wrong-password' ||
      'user-not-found' ||
      'user-disabled' => 'Check your email and password and try again.',
      'email-already-in-use' =>
        'An account already uses that email. Try signing in.',
      'account-exists-with-different-credential' =>
        'An account already exists with this email using a different sign-in method.',
      'weak-password' || 'password-does-not-meet-requirements' =>
        'Choose a stronger password and try again.',
      'network-request-failed' =>
        'Check your internet connection and try again.',
      'too-many-requests' => 'Too many attempts. Wait a moment and try again.',
      'requires-recent-login' =>
        'Please sign out and sign in again before deleting your account.',
      'unauthorized-domain' =>
        'This domain is not authorized for Google Sign-In in Firebase.',
      'operation-not-allowed' =>
        'This sign-in method is not enabled in Firebase yet.',
      _ => 'Could not complete the request. Try again.',
    };
  }
  return 'Could not complete the request. Try again.';
}
