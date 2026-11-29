import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../services/user_profile_store.dart';

/// Compact AppBar action that shows the signed-in sailor's avatar/initials (or
/// a sign-in outline icon when signed out) and opens the Profile screen.
class ProfileAvatarButton extends StatelessWidget {
  const ProfileAvatarButton({
    super.key,
    required this.authService,
    required this.onPressed,
    this.profileStore,
  });

  final AuthService? authService;
  final UserProfileStore? profileStore;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final auth = authService;
    if (auth == null) return const SizedBox.shrink();

    return StreamBuilder<AuthUser?>(
      stream: auth.authStateChanges,
      initialData: auth.currentUser,
      builder: (context, snapshot) {
        final user = snapshot.data;
        if (user == null) {
          return IconButton(
            key: const Key('profile-avatar-button'),
            tooltip: 'Profile & Sign in',
            onPressed: onPressed,
            icon: const Icon(Icons.account_circle_outlined),
          );
        }

        final store = profileStore;
        if (store == null) {
          return _SignedInAvatarButton(
            initials: user.initials,
            photoUrl: user.photoUrl,
            tooltip: '${user.effectiveName} · Profile',
            onPressed: onPressed,
          );
        }

        return ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final cached = store.cachedProfile;
            final matchesUser = cached != null && cached.uid == user.uid;
            final initials = matchesUser ? cached.initials : user.initials;
            final name = matchesUser
                ? cached.effectiveName
                : user.effectiveName;
            final photoUrl = matchesUser
                ? (cached.photoUrl ?? user.photoUrl)
                : user.photoUrl;
            return _SignedInAvatarButton(
              initials: initials,
              photoUrl: photoUrl,
              tooltip: '$name · Profile',
              onPressed: onPressed,
            );
          },
        );
      },
    );
  }
}

class _SignedInAvatarButton extends StatelessWidget {
  const _SignedInAvatarButton({
    required this.initials,
    required this.photoUrl,
    required this.tooltip,
    required this.onPressed,
  });

  final String initials;
  final String? photoUrl;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final hasPhoto = photoUrl != null && photoUrl!.isNotEmpty;
    return IconButton(
      key: const Key('profile-avatar-button'),
      tooltip: tooltip,
      onPressed: onPressed,
      icon: CircleAvatar(
        radius: 15,
        backgroundColor: colors.primaryContainer,
        foregroundColor: colors.onPrimaryContainer,
        foregroundImage: hasPhoto ? NetworkImage(photoUrl!) : null,
        onForegroundImageError: hasPhoto ? (_, _) {} : null,
        child: Text(
          initials,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}
