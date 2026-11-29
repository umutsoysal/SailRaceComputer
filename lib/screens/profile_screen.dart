import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../models/user_profile.dart';
import '../services/app_analytics.dart';
import '../services/auth_service.dart';
import '../services/race_session_store.dart';
import '../services/user_profile_store.dart';

/// User Profile & Authentication screen.
///
/// When signed out, offers Google Sign-In and Email/Password sign-in, sign-up,
/// and password recovery. When signed in, displays the sailor's profile,
/// membership level, registered boat, and recorded sailing activities.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.authService,
    required this.profileStore,
    this.sessionStore,
    this.onOpenRecordings,
  });

  final AuthService authService;
  final UserProfileStore profileStore;
  final RaceSessionStore? sessionStore;
  final VoidCallback? onOpenRecordings;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final Stream<AuthUser?> _authState = widget.authService.authStateChanges;
  late final RaceSessionStore _sessionStore =
      widget.sessionStore ?? RaceSessionStore();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sailor Profile')),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: StreamBuilder<AuthUser?>(
            stream: _authState,
            initialData: widget.authService.currentUser,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Could not load your profile. Close and reopen Profile.',
                  ),
                );
              }
              final user = snapshot.data;
              if (user == null) {
                return _AuthEntryView(
                  authService: widget.authService,
                  profileStore: widget.profileStore,
                  sessionStore: _sessionStore,
                );
              }
              return _SignedInProfileView(
                key: ValueKey(user.uid),
                authService: widget.authService,
                profileStore: widget.profileStore,
                sessionStore: _sessionStore,
                user: user,
                onOpenRecordings: widget.onOpenRecordings,
              );
            },
          ),
        ),
      ),
    );
  }
}

enum _AuthMode {
  signIn('Sign in'),
  create('Create account'),
  reset('Send reset email');

  const _AuthMode(this.label);

  final String label;
}

class _AuthEntryView extends StatefulWidget {
  const _AuthEntryView({
    required this.authService,
    required this.profileStore,
    required this.sessionStore,
  });

  final AuthService authService;
  final UserProfileStore profileStore;
  final RaceSessionStore sessionStore;

  @override
  State<_AuthEntryView> createState() => _AuthEntryViewState();
}

class _AuthEntryViewState extends State<_AuthEntryView> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  _AuthMode _mode = _AuthMode.signIn;
  var _busy = false;
  var _googleBusy = false;
  var _obscurePassword = true;
  String? _error;
  int _localActivityCount = 0;

  bool get _anyBusy => _busy || _googleBusy;

  @override
  void initState() {
    super.initState();
    unawaited(_loadLocalCount());
  }

  Future<void> _loadLocalCount() async {
    final entries = await widget.sessionStore.listSaved();
    if (!mounted) return;
    setState(() => _localActivityCount = entries.length);
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _selectMode(_AuthMode mode) {
    _password.clear();
    setState(() {
      _mode = mode;
      _error = null;
    });
  }

  Future<void> _signInWithGoogle() async {
    if (_anyBusy) return;
    setState(() {
      _googleBusy = true;
      _error = null;
    });
    try {
      final user = await widget.authService.signInWithGoogle();
      if (user != null) {
        await widget.profileStore.syncOnSignIn(
          user,
          localActivityCount: _localActivityCount,
        );
        AppAnalytics.instance.logSignIn(method: 'google');
      }
    } catch (error) {
      if (mounted) setState(() => _error = authErrorMessage(error));
    } finally {
      if (mounted) setState(() => _googleBusy = false);
    }
  }

  Future<void> _submitEmail() async {
    if (_anyBusy || !_form.currentState!.validate()) return;
    final email = _email.text.trim();
    final password = _password.text;
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      switch (_mode) {
        case _AuthMode.signIn:
          final user = await widget.authService.signInWithEmail(
            email: email,
            password: password,
          );
          await widget.profileStore.syncOnSignIn(
            user,
            localActivityCount: _localActivityCount,
          );
          AppAnalytics.instance.logSignIn(method: 'email');
        case _AuthMode.create:
          final user = await widget.authService.createAccountWithEmail(
            email: email,
            password: password,
            displayName: _name.text.trim(),
          );
          await widget.profileStore.syncOnSignIn(
            user,
            localActivityCount: _localActivityCount,
          );
          AppAnalytics.instance.logSignUp(method: 'email');
        case _AuthMode.reset:
          await widget.authService.sendPasswordResetEmail(email: email);
          if (!mounted) return;
          _selectMode(_AuthMode.signIn);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'If an account uses that email, a reset link is on its way.',
              ),
            ),
          );
      }
    } catch (error) {
      if (mounted) setState(() => _error = authErrorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCreating = _mode == _AuthMode.create;
    final isResetting = _mode == _AuthMode.reset;
    final colors = Theme.of(context).colorScheme;

    return Form(
      key: _form,
      child: AutofillGroup(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    colors.primaryContainer,
                    colors.surfaceContainerHighest,
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: colors.primary,
                        foregroundColor: colors.onPrimary,
                        child: const Icon(Icons.sailing),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Join Race Mate',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Create a free sailor profile to register the boat you '
                    'sail on and keep track of your recorded race activities.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: const [
                      _FeaturePill(
                        icon: Icons.workspace_premium_outlined,
                        label: 'Free membership',
                      ),
                      _FeaturePill(
                        icon: Icons.directions_boat_outlined,
                        label: 'Boat profile',
                      ),
                      _FeaturePill(icon: Icons.history, label: 'Activity log'),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              key: const Key('google-sign-in-button'),
              onPressed: _anyBusy ? null : _signInWithGoogle,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  vertical: 14,
                  horizontal: 16,
                ),
              ),
              icon: _googleBusy
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const _GoogleBadge(),
              label: Text(
                _googleBusy
                    ? 'Connecting with Google…'
                    : 'Continue with Google',
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                const Expanded(child: Divider()),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'or continue with email',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
                const Expanded(child: Divider()),
              ],
            ),
            const SizedBox(height: 16),
            if (isCreating) ...[
              TextFormField(
                key: const Key('auth-display-name-field'),
                controller: _name,
                decoration: const InputDecoration(
                  labelText: 'Your name (optional)',
                  hintText: 'Skipper or crew name',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.person_outline),
                ),
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.name],
                readOnly: _anyBusy,
              ),
              const SizedBox(height: 12),
            ],
            TextFormField(
              key: const Key('auth-email-field'),
              controller: _email,
              decoration: const InputDecoration(
                labelText: 'Email address',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.email_outlined),
              ),
              keyboardType: TextInputType.emailAddress,
              textInputAction: isResetting
                  ? TextInputAction.done
                  : TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              readOnly: _anyBusy,
              validator: (value) {
                final trimmed = (value ?? '').trim();
                if (trimmed.isEmpty) return 'Enter your email address.';
                if (!trimmed.contains('@') || !trimmed.contains('.')) {
                  return 'Enter a valid email address.';
                }
                return null;
              },
              onFieldSubmitted: isResetting ? (_) => _submitEmail() : null,
            ),
            if (!isResetting) ...[
              const SizedBox(height: 12),
              TextFormField(
                key: ValueKey('auth-password-${_mode.name}'),
                controller: _password,
                decoration: InputDecoration(
                  labelText: 'Password',
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    tooltip: _obscurePassword
                        ? 'Show password'
                        : 'Hide password',
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
                obscureText: _obscurePassword,
                autocorrect: false,
                enableSuggestions: false,
                readOnly: _anyBusy,
                textInputAction: TextInputAction.done,
                autofillHints: [
                  isCreating
                      ? AutofillHints.newPassword
                      : AutofillHints.password,
                ],
                validator: (value) {
                  if ((value ?? '').isEmpty) return 'Enter your password.';
                  if (isCreating && value!.length < 6) {
                    return 'Use at least 6 characters.';
                  }
                  return null;
                },
                onFieldSubmitted: (_) => _submitEmail(),
              ),
            ],
            if (_error case final error?) ...[
              const SizedBox(height: 12),
              _InlineError(error),
            ],
            const SizedBox(height: 18),
            FilledButton(
              key: const Key('auth-submit-button'),
              onPressed: _anyBusy ? null : _submitEmail,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: Text(_busy ? 'Please wait…' : _mode.label),
            ),
            const SizedBox(height: 8),
            if (_mode == _AuthMode.signIn) ...[
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: _anyBusy
                        ? null
                        : () => _selectMode(_AuthMode.create),
                    child: const Text('Create account'),
                  ),
                  TextButton(
                    onPressed: _anyBusy
                        ? null
                        : () => _selectMode(_AuthMode.reset),
                    child: const Text('Forgot password?'),
                  ),
                ],
              ),
            ] else
              TextButton(
                onPressed: _anyBusy
                    ? null
                    : () => _selectMode(_AuthMode.signIn),
                child: const Text('Back to sign in'),
              ),
            if (_localActivityCount > 0) ...[
              const SizedBox(height: 16),
              Card(
                child: ListTile(
                  leading: Icon(Icons.history, color: colors.primary),
                  title: Text(
                    '$_localActivityCount recorded '
                    '${_localActivityCount == 1 ? 'activity' : 'activities'} '
                    'on this device',
                  ),
                  subtitle: const Text(
                    'Sign in anytime to view them alongside your sailor profile.',
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SignedInProfileView extends StatefulWidget {
  const _SignedInProfileView({
    super.key,
    required this.authService,
    required this.profileStore,
    required this.sessionStore,
    required this.user,
    this.onOpenRecordings,
  });

  final AuthService authService;
  final UserProfileStore profileStore;
  final RaceSessionStore sessionStore;
  final AuthUser user;
  final VoidCallback? onOpenRecordings;

  @override
  State<_SignedInProfileView> createState() => _SignedInProfileViewState();
}

class _SignedInProfileViewState extends State<_SignedInProfileView> {
  UserProfile? _profile;
  List<RaceSessionEntry> _localSessions = const [];
  List<RecordedActivitySummary> _activities = const [];
  var _loading = true;
  var _signingOut = false;
  var _showAllActivities = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_loadAll());
  }

  Future<void> _loadAll() async {
    final localSessions = await widget.sessionStore.listSaved();
    final profile = await widget.profileStore.syncOnSignIn(
      widget.user,
      localActivityCount: localSessions.length,
    );
    final syncedSummaries = await widget.profileStore.listSyncedActivities(
      widget.user.uid,
    );
    final merged = _mergeActivities(
      localSessions: localSessions,
      syncedSummaries: syncedSummaries,
      boatName: profile.boat?.name,
    );

    if (!mounted) return;
    setState(() {
      _profile = profile;
      _localSessions = localSessions;
      _activities = merged;
      _loading = false;
    });
  }

  List<RecordedActivitySummary> _mergeActivities({
    required List<RaceSessionEntry> localSessions,
    required List<RecordedActivitySummary> syncedSummaries,
    String? boatName,
  }) {
    final byId = <String, RecordedActivitySummary>{};
    for (final summary in syncedSummaries) {
      byId[summary.id] = summary;
    }
    for (final entry in localSessions) {
      final existingBoat = byId[entry.id]?.boatName;
      byId[entry.id] = RecordedActivitySummary.fromSessionEntry(
        entry,
        boatName: existingBoat ?? boatName,
      );
    }
    final combined = byId.values.toList()
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return combined;
  }

  RaceSessionEntry? _findLocalSession(String id) {
    for (final entry in _localSessions) {
      if (entry.id == id) return entry;
    }
    return null;
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _editDisplayName() async {
    final profile = _profile;
    if (profile == null) return;
    final nextName = await showDialog<String>(
      context: context,
      builder: (_) => _EditDisplayNameDialog(initialName: profile.displayName),
    );
    if (nextName == null || nextName == profile.displayName) return;

    try {
      await widget.authService.updateDisplayName(nextName);
    } catch (_) {
      // Keep going so local/Firestore profile still updates offline.
    }
    final result = await widget.profileStore.saveDisplayName(profile, nextName);
    if (!mounted) return;
    setState(() => _profile = result.profile);
    _snack(
      result.syncedToCloud
          ? 'Profile name updated.'
          : 'Profile name saved locally.',
    );
  }

  Future<void> _editBoat() async {
    final profile = _profile;
    if (profile == null) return;
    final edited = await showDialog<BoatProfile>(
      context: context,
      builder: (_) => _BoatEditorDialog(initial: profile.boat),
    );
    if (edited == null) return;

    final result = await widget.profileStore.saveBoat(profile, edited);
    if (!mounted) return;
    setState(() => _profile = result.profile);
    AppAnalytics.instance.logBoatRegistered(
      hasClass: edited.boatClass.isNotEmpty,
      hasSailNumber: edited.sailNumber.isNotEmpty,
    );
    _snack(
      result.syncedToCloud
          ? 'Registered "${edited.name}" to your profile.'
          : 'Saved "${edited.name}" locally (will sync when online).',
    );
  }

  Future<void> _removeBoat() async {
    final profile = _profile;
    if (profile == null || profile.boat == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove boat?'),
        content: Text(
          'Remove "${profile.boat!.name}" from your sailor profile? '
          'Your recorded races will stay in your history.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final result = await widget.profileStore.saveBoat(profile, null);
    if (!mounted) return;
    setState(() => _profile = result.profile);
    _snack('Boat removed from profile.');
  }

  Future<void> _openActivity(RecordedActivitySummary summary) async {
    final local = _findLocalSession(summary.id);
    if (local == null) {
      _snack(
        'This synced race summary does not have a GPX file on this device.',
      );
      return;
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(local.title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(local.subtitle),
            if (summary.boatName != null) ...[
              const SizedBox(height: 6),
              Text('Boat: ${summary.boatName}'),
            ],
            if (summary.distanceNm > 0) ...[
              const SizedBox(height: 6),
              Text('Distance: ${summary.distanceNm.toStringAsFixed(2)} NM'),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          FilledButton.icon(
            icon: const Icon(Icons.ios_share),
            label: const Text('Share GPX'),
            onPressed: () {
              Navigator.pop(ctx);
              unawaited(_shareRaceGpx(local));
            },
          ),
        ],
      ),
    );
  }

  Future<void> _shareRaceGpx(RaceSessionEntry entry) async {
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              Uint8List.fromList(utf8.encode(entry.gpx)),
              mimeType: 'application/gpx+xml',
              name: entry.fileName,
            ),
          ],
          fileNameOverrides: [entry.fileName],
          subject: entry.title,
          text: 'GPX track exported from Race Mate.',
          downloadFallbackEnabled: true,
        ),
      );
    } catch (error) {
      _snack('Share failed: $error');
    }
  }

  Future<void> _signOut() async {
    setState(() {
      _signingOut = true;
      _error = null;
    });
    try {
      await widget.authService.signOut();
      widget.profileStore.clearActiveSession();
    } catch (error) {
      if (mounted) setState(() => _error = authErrorMessage(error));
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  Future<void> _confirmDeleteAccount() async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DeleteAccountDialog(
        authService: widget.authService,
        profileStore: widget.profileStore,
        user: widget.user,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _profile == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final profile =
        _profile ??
        UserProfile(
          uid: widget.user.uid,
          email: widget.user.email ?? '',
          displayName: widget.user.displayName ?? '',
          photoUrl: widget.user.photoUrl,
          providerIds: widget.user.providerIds,
          createdAt: DateTime.now().toUtc(),
          updatedAt: DateTime.now().toUtc(),
          lastSignInAt: DateTime.now().toUtc(),
        );

    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          _SailorHeaderCard(profile: profile, onEditName: _editDisplayName),
          const SizedBox(height: 16),
          _MembershipCard(tier: profile.membershipTier),
          const SizedBox(height: 16),
          _BoatSectionCard(
            boat: profile.boat,
            onEditBoat: _editBoat,
            onRemoveBoat: _removeBoat,
          ),
          const SizedBox(height: 16),
          _RecordedActivitiesCard(
            activities: _activities,
            localIds: _localSessions.map((e) => e.id).toSet(),
            showAll: _showAllActivities,
            onToggleShowAll: () =>
                setState(() => _showAllActivities = !_showAllActivities),
            onTapActivity: _openActivity,
            onOpenRecordings: widget.onOpenRecordings == null
                ? null
                : () {
                    Navigator.of(context).pop();
                    widget.onOpenRecordings!();
                  },
          ),
          if (_error case final error?) ...[
            const SizedBox(height: 16),
            _InlineError(error),
          ],
          const SizedBox(height: 20),
          OutlinedButton.icon(
            key: const Key('profile-sign-out-button'),
            onPressed: _signingOut ? null : _signOut,
            icon: const Icon(Icons.logout),
            label: Text(_signingOut ? 'Signing out…' : 'Sign out'),
          ),
          const SizedBox(height: 6),
          TextButton(
            key: const Key('profile-delete-account-button'),
            onPressed: _signingOut ? null : _confirmDeleteAccount,
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Delete account'),
          ),
        ],
      ),
    );
  }
}

class _SailorHeaderCard extends StatelessWidget {
  const _SailorHeaderCard({required this.profile, required this.onEditName});

  final UserProfile profile;
  final VoidCallback onEditName;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final hasPhoto = profile.photoUrl != null && profile.photoUrl!.isNotEmpty;
    final providerLabel =
        profile.hasGoogleProvider && profile.hasPasswordProvider
        ? 'Google & Email'
        : profile.hasGoogleProvider
        ? 'Google Account'
        : 'Email Account';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              radius: 30,
              backgroundColor: colors.primaryContainer,
              foregroundColor: colors.onPrimaryContainer,
              foregroundImage: hasPhoto
                  ? NetworkImage(profile.photoUrl!)
                  : null,
              onForegroundImageError: hasPhoto ? (_, _) {} : null,
              child: Text(
                profile.initials,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: colors.onPrimaryContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          profile.effectiveName,
                          style: Theme.of(context).textTheme.titleLarge,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        key: const Key('profile-edit-name-button'),
                        tooltip: 'Edit name',
                        visualDensity: VisualDensity.compact,
                        onPressed: onEditName,
                        icon: const Icon(Icons.edit_outlined, size: 18),
                      ),
                    ],
                  ),
                  if (profile.email.isNotEmpty)
                    SelectableText(
                      profile.email,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      providerLabel,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MembershipCard extends StatelessWidget {
  const _MembershipCard({required this.tier});

  final MembershipTier tier;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      key: const Key('profile-membership-card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              backgroundColor: colors.secondaryContainer,
              foregroundColor: colors.onSecondaryContainer,
              child: const Icon(Icons.workspace_premium_outlined),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Membership',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(width: 8),
                      Container(
                        key: const Key('membership-tier-badge'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: colors.primaryContainer,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          tier.label,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: colors.onPrimaryContainer,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    tier.description,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BoatSectionCard extends StatelessWidget {
  const _BoatSectionCard({
    required this.boat,
    required this.onEditBoat,
    required this.onRemoveBoat,
  });

  final BoatProfile? boat;
  final VoidCallback onEditBoat;
  final VoidCallback onRemoveBoat;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      key: const Key('profile-boat-card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.sailing_outlined, color: colors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'My Boat',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (boat != null) ...[
                  TextButton(
                    key: const Key('edit-boat-button'),
                    onPressed: onEditBoat,
                    child: const Text('Edit'),
                  ),
                  IconButton(
                    key: const Key('remove-boat-button'),
                    tooltip: 'Remove boat',
                    onPressed: onRemoveBoat,
                    icon: const Icon(Icons.delete_outline, size: 20),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            if (boat == null) ...[
              Text(
                'Register the boat you sail on to personalize your profile and '
                'tag recorded races.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                key: const Key('register-boat-button'),
                onPressed: onEditBoat,
                icon: const Icon(Icons.add),
                label: const Text('Register your boat'),
              ),
            ] else ...[
              Text(
                boat!.name,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (boat!.boatClass.isNotEmpty)
                    _BoatDetailChip(label: 'Class', value: boat!.boatClass),
                  if (boat!.sailNumber.isNotEmpty)
                    _BoatDetailChip(label: 'Sail #', value: boat!.sailNumber),
                  if (boat!.homeClub.isNotEmpty)
                    _BoatDetailChip(label: 'Club', value: boat!.homeClub),
                  if (boat!.rating.isNotEmpty)
                    _BoatDetailChip(label: 'Rating', value: boat!.rating),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BoatDetailChip extends StatelessWidget {
  const _BoatDetailChip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '$label: $value',
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _EditDisplayNameDialog extends StatefulWidget {
  const _EditDisplayNameDialog({required this.initialName});

  final String initialName;

  @override
  State<_EditDisplayNameDialog> createState() => _EditDisplayNameDialogState();
}

class _EditDisplayNameDialogState extends State<_EditDisplayNameDialog> {
  late final _controller = TextEditingController(text: widget.initialName);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit display name'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(
          labelText: 'Sailor name',
          border: OutlineInputBorder(),
        ),
        onSubmitted: (value) => Navigator.pop(context, value.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text.trim()),
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _BoatEditorDialog extends StatefulWidget {
  const _BoatEditorDialog({this.initial});

  final BoatProfile? initial;

  @override
  State<_BoatEditorDialog> createState() => _BoatEditorDialogState();
}

class _BoatEditorDialogState extends State<_BoatEditorDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late final _boatClass = TextEditingController(
    text: widget.initial?.boatClass ?? '',
  );
  late final _sailNumber = TextEditingController(
    text: widget.initial?.sailNumber ?? '',
  );
  late final _homeClub = TextEditingController(
    text: widget.initial?.homeClub ?? '',
  );
  late final _rating = TextEditingController(
    text: widget.initial?.rating ?? '',
  );

  @override
  void dispose() {
    _name.dispose();
    _boatClass.dispose();
    _sailNumber.dispose();
    _homeClub.dispose();
    _rating.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    Navigator.of(context).pop(
      BoatProfile(
        name: _name.text.trim(),
        boatClass: _boatClass.text.trim(),
        sailNumber: _sailNumber.text.trim(),
        homeClub: _homeClub.text.trim(),
        rating: _rating.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.initial != null;
    return AlertDialog(
      title: Text(isEditing ? 'Edit boat' : 'Register your boat'),
      scrollable: true,
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              key: const Key('boat-name-field'),
              controller: _name,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Boat name *',
                hintText: 'e.g. Wind Dancer',
                border: OutlineInputBorder(),
              ),
              validator: (value) =>
                  (value ?? '').trim().isEmpty ? 'Enter your boat name.' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('boat-class-field'),
              controller: _boatClass,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Class / Model',
                hintText: 'e.g. J/70, Tartan 10, Beneteau 36.7',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('boat-sail-number-field'),
              controller: _sailNumber,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Sail number',
                hintText: 'e.g. USA 412',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('boat-club-field'),
              controller: _homeClub,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Home club / Fleet',
                hintText: 'e.g. Columbia YC',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('boat-rating-field'),
              controller: _rating,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                labelText: 'Handicap / Rating',
                hintText: 'e.g. PHRF 114',
                border: OutlineInputBorder(),
              ),
              onFieldSubmitted: (_) => _save(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('boat-save-button'),
          onPressed: _save,
          child: Text(isEditing ? 'Save changes' : 'Register boat'),
        ),
      ],
    );
  }
}

class _RecordedActivitiesCard extends StatelessWidget {
  const _RecordedActivitiesCard({
    required this.activities,
    required this.localIds,
    required this.showAll,
    required this.onToggleShowAll,
    required this.onTapActivity,
    this.onOpenRecordings,
  });

  final List<RecordedActivitySummary> activities;
  final Set<String> localIds;
  final bool showAll;
  final VoidCallback onToggleShowAll;
  final ValueChanged<RecordedActivitySummary> onTapActivity;
  final VoidCallback? onOpenRecordings;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final totalDuration = activities.fold<Duration>(
      Duration.zero,
      (sum, item) => sum + item.duration,
    );
    final totalDistanceNm = activities.fold<double>(
      0.0,
      (sum, item) => sum + item.distanceNm,
    );
    final totalTimeLabel = totalDuration.inHours > 0
        ? '${totalDuration.inHours}h ${totalDuration.inMinutes.remainder(60)}m'
        : '${totalDuration.inMinutes}m';

    final visible = showAll ? activities : activities.take(5).toList();

    return Card(
      key: const Key('profile-activities-card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.history, color: colors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Recorded Activities',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (onOpenRecordings != null && activities.isNotEmpty)
                  TextButton(
                    onPressed: onOpenRecordings,
                    child: const Text('Open Recordings'),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _StatTile(
                    label: 'Races',
                    value: '${activities.length}',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _StatTile(label: 'Time', value: totalTimeLabel),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _StatTile(
                    label: 'Distance',
                    value: '${totalDistanceNm.toStringAsFixed(1)} NM',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (activities.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'No recorded activities yet. Start and finish a race on the '
                  'Race tab to log your first track.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              )
            else ...[
              for (int i = 0; i < visible.length; i++) ...[
                _ActivityRow(
                  summary: visible[i],
                  hasLocalGpx: localIds.contains(visible[i].id),
                  onTap: () => onTapActivity(visible[i]),
                ),
                if (i != visible.length - 1) const Divider(height: 1),
              ],
              if (activities.length > 5)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: onToggleShowAll,
                    child: Text(
                      showAll
                          ? 'Show fewer'
                          : 'Show all ${activities.length} activities',
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: colors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({
    required this.summary,
    required this.hasLocalGpx,
    required this.onTap,
  });

  final RecordedActivitySummary summary;
  final bool hasLocalGpx;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final subtitleParts = <String>[
      summary.formattedDate,
      summary.formattedDuration,
      if (summary.distanceNm > 0) '${summary.distanceNm.toStringAsFixed(2)} NM',
      if (summary.boatName != null) summary.boatName!,
    ];

    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: summary.completedCourse
            ? colors.primaryContainer
            : colors.surfaceContainerHighest,
        foregroundColor: summary.completedCourse
            ? colors.onPrimaryContainer
            : colors.onSurfaceVariant,
        child: Icon(
          summary.completedCourse ? Icons.flag : Icons.route_outlined,
          size: 20,
        ),
      ),
      title: Text(summary.courseName, overflow: TextOverflow.ellipsis),
      subtitle: Text(subtitleParts.join(' · ')),
      trailing: hasLocalGpx
          ? const Icon(Icons.chevron_right)
          : Tooltip(
              message: 'Synced summary',
              child: Icon(
                Icons.cloud_done_outlined,
                size: 18,
                color: colors.onSurfaceVariant,
              ),
            ),
    );
  }
}

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog({
    required this.authService,
    required this.profileStore,
    required this.user,
  });

  final AuthService authService;
  final UserProfileStore profileStore;
  final AuthUser user;

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  var _password = '';
  var _deleting = false;
  String? _error;

  bool get _needsPassword => widget.user.hasPasswordProvider;

  Future<void> _delete() async {
    if (_deleting) return;
    if (_needsPassword && _password.isEmpty) {
      setState(() => _error = 'Enter your password.');
      return;
    }
    setState(() {
      _deleting = true;
      _error = null;
    });
    try {
      await widget.authService.deleteAccount(
        password: _needsPassword ? _password : null,
        onBeforeDelete: widget.profileStore.deleteUserData,
      );
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = authErrorMessage(error);
          _deleting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_deleting,
      child: AlertDialog(
        title: const Text('Delete account?'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _needsPassword
                  ? 'Enter your password to permanently delete your Race Mate '
                        'account and cloud profile.'
                  : 'You will be asked to confirm with Google before '
                        'permanently deleting your Race Mate account and cloud '
                        'profile.',
            ),
            if (_needsPassword) ...[
              const SizedBox(height: 12),
              TextField(
                decoration: const InputDecoration(
                  labelText: 'Password',
                  border: OutlineInputBorder(),
                ),
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                readOnly: _deleting,
                onChanged: (value) => _password = value,
              ),
            ],
            if (_error case final error?) ...[
              const SizedBox(height: 12),
              _InlineError(error),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: _deleting ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _deleting ? null : _delete,
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            child: Text(_deleting ? 'Deleting…' : 'Delete account'),
          ),
        ],
      ),
    );
  }
}

class _FeaturePill extends StatelessWidget {
  const _FeaturePill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: colors.primary),
          const SizedBox(width: 5),
          Text(label, style: Theme.of(context).textTheme.labelSmall),
        ],
      ),
    );
  }
}

class _GoogleBadge extends StatelessWidget {
  const _GoogleBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 20,
      height: 20,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Theme.of(context).colorScheme.primaryContainer,
      ),
      child: Text(
        'G',
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w800,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Text(
        message,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    );
  }
}
