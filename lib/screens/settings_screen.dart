import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/user_profile.dart';
import '../services/auth_service.dart';
import '../services/user_profile_store.dart';
import 'legal_document_screen.dart';
import 'profile_screen.dart';

Future<void> _launchFeedbackEmail(BuildContext context) async {
  final uri = Uri(
    scheme: 'mailto',
    path: 'usailfasttech+feedback@gmail.com',
    queryParameters: {
      'subject': 'Race Mate Feedback',
      'body': 'Hi,\n\nHere is my feedback about Race Mate:\n\n',
    },
  );
  if (!await launchUrl(uri)) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not open email app. Send feedback to usailfasttech+feedback@gmail.com',
          ),
        ),
      );
    }
  }
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    this.onStartTour,
    this.auth,
    this.authService,
    this.profileStore,
    this.onOpenRecordings,
  });

  /// Replays the overlay help tour when the "App Tour" tile is tapped.
  /// The tile is hidden when null.
  final VoidCallback? onStartTour;
  final FirebaseAuth? auth;
  final AuthService? authService;
  final UserProfileStore? profileStore;
  final VoidCallback? onOpenRecordings;

  static const _effectiveDate = 'Effective November 28, 2026';

  AuthService? get _effectiveAuthService =>
      authService ?? (auth != null ? FirebaseAuthService(auth!) : null);

  @override
  Widget build(BuildContext context) {
    final resolvedAuth = _effectiveAuthService;
    final resolvedProfileStore = profileStore ?? UserProfileStore();

    void openProfile() {
      if (resolvedAuth == null) return;
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ProfileScreen(
            authService: resolvedAuth,
            profileStore: resolvedProfileStore,
            onOpenRecordings: onOpenRecordings,
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          if (resolvedAuth != null)
            _ProfileSummaryCard(
              authService: resolvedAuth,
              profileStore: resolvedProfileStore,
              onOpenProfile: openProfile,
            )
          else
            const _HeroCard(
              title: 'General App Settings',
              message:
                  'Privacy, terms, feedback, and future app preferences will live here.',
            ),
          const SizedBox(height: 16),
          const _AppVersionCard(),
          const SizedBox(height: 16),
          if (resolvedAuth != null) ...[
            _SettingsSection(
              title: 'Account & Profile',
              items: [
                _SettingsItem(
                  icon: Icons.person_outline,
                  title: 'Sailor Profile & Boat',
                  subtitle:
                      'Membership level, registered boat, recorded activities, and sign-in.',
                  destination: (_) => ProfileScreen(
                    authService: resolvedAuth,
                    profileStore: resolvedProfileStore,
                    onOpenRecordings: onOpenRecordings,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
          ],
          const _SettingsSection(
            title: 'General',
            items: [
              _SettingsItem(
                icon: Icons.tune,
                title: 'App Preferences',
                subtitle: 'Units, alerts, and other race-day defaults.',
              ),
              _SettingsItem(
                icon: Icons.notifications_none,
                title: 'Notifications',
                subtitle: 'Control reminders and race-related alerts.',
              ),
            ],
          ),
          const SizedBox(height: 16),
          _SettingsSection(
            title: 'Support',
            items: [
              _SettingsItem(
                icon: Icons.feedback_outlined,
                title: 'Feedback',
                subtitle: 'Tell us what is working and what needs improvement.',
                action: _launchFeedbackEmail,
              ),
              if (onStartTour != null)
                _SettingsItem(
                  icon: Icons.tour_outlined,
                  title: 'App Tour',
                  subtitle: 'Replay the quick walkthrough of the main tabs.',
                  action: (_) async => onStartTour!(),
                ),
              const _SettingsItem(
                icon: Icons.help_outline,
                title: 'Help',
                subtitle: 'Tips and support resources for using the app.',
              ),
            ],
          ),
          const SizedBox(height: 16),
          const _SettingsSection(
            title: 'Legal',
            items: [
              _SettingsItem(
                icon: Icons.privacy_tip_outlined,
                title: 'Privacy',
                subtitle: 'How your data and location information are handled.',
                destination: _privacyPolicyScreen,
              ),
              _SettingsItem(
                icon: Icons.description_outlined,
                title: 'Terms of Use',
                subtitle: 'The terms that apply when using Race Mate.',
                destination: _termsOfUseScreen,
              ),
            ],
          ),
        ],
      ),
    );
  }

  static Widget _privacyPolicyScreen(BuildContext context) {
    return const LegalDocumentScreen(
      title: 'Privacy Policy',
      effectiveDate: _effectiveDate,
      intro:
          'Race Mate is built to help sailors set courses, track races with GPS, and export race files when they choose. This policy explains what information the app uses, how it is handled, and what control you have over it.',
      sections: [
        LegalDocumentSection(
          heading: 'Information the app uses',
          paragraphs: [
            'Race Mate uses your device location to power live race metrics, map position, countdown and elapsed race timing, and saved race tracks. If you allow background location on your device, the app may continue receiving location updates while a race is active in the background.',
            'The app also stores course details, race session data, and GPX track exports that you create in the app. This can include course names, buoy positions, timestamps, route history, speed, heading, and related race data.',
            'If you create an optional Race Mate account using email/password or Google Sign-In, Firebase Authentication stores your email address, display name, profile photo URL (if provided by Google), and account ID. Cloud Firestore stores your sailor profile, membership tier, registered boat details, and lightweight summaries of your recorded race activities.',
          ],
        ),
        LegalDocumentSection(
          heading: 'How your information is used',
          paragraphs: [
            'Your information is used to operate the core features of the app: creating courses, tracking races, showing race metrics, saving finished sessions, maintaining your sailor and boat profile, and preparing course or GPX files for sharing when you request it.',
            'If Firebase Analytics is configured for a build of Race Mate, the app may also send limited usage events such as screen and tab visits, course saves, and race start or finish actions so the product can be improved. Race Mate should avoid sending raw course names, GPX contents, or full track payloads as analytics event parameters.',
            'Race Mate does not use your location or saved race data for advertising. The app also does not require an account to use its core GPS racing features.',
          ],
        ),
        LegalDocumentSection(
          heading: 'Where data is stored',
          paragraphs: [
            'Race Mate stores your saved courses, full GPX tracks, and a cached copy of your sailor profile locally on your device so core features work offline on the water.',
            'If analytics is enabled for the app build you are using, limited usage telemetry may also be sent to Firebase and Google Analytics infrastructure as part of the app analytics service.',
            'Account credentials are managed by Firebase Authentication (supporting Email/Password and Google Sign-In), and your optional sailor profile, registered boat, and race activity summaries are stored in Cloud Firestore.',
            'When you choose to share a course or GPX file, the data is handed off to the sharing destination you select, such as email, messaging, cloud storage, or another app. Those services handle shared data under their own privacy terms.',
          ],
        ),
        LegalDocumentSection(
          heading: 'What the app does not do',
          paragraphs: [
            'Race Mate does not include in-app advertising or sell your personal information.',
          ],
        ),
        LegalDocumentSection(
          heading: 'Your choices',
          paragraphs: [
            'You can control location access in your device settings. If you deny location permission, the app will not be able to provide live race tracking or map position features.',
            'You can delete saved race and course items from the app library. You can also remove the app from your device to remove locally stored app data, subject to how your operating system manages backups.',
            'You can edit or remove your registered boat and delete your Race Mate account and cloud profile from Settings > Sailor Profile & Boat. On-device course and GPX files can be managed separately in the app.',
          ],
        ),
        LegalDocumentSection(
          heading: 'Changes and contact',
          paragraphs: [
            'This policy may be updated as Race Mate evolves. When material changes are made, the effective date should be updated and the latest version should be made available in the app.',
            'Questions about privacy can be sent to usailfasttech+feedback@gmail.com.',
          ],
        ),
      ],
    );
  }

  static Widget _termsOfUseScreen(BuildContext context) {
    return const LegalDocumentScreen(
      title: 'Terms of Use',
      effectiveDate: _effectiveDate,
      intro:
          'These Terms of Use govern your use of Race Mate. By using the app, you agree to use it responsibly and only in ways that are lawful and appropriate for real-world sailing conditions.',
      sections: [
        LegalDocumentSection(
          heading: 'Use of the app',
          paragraphs: [
            'Race Mate is a sailing race companion tool. It is intended to help with course setup, GPS-based race tracking, timing, and export of race data.',
            'You are responsible for how you use the app on the water. The app is not a substitute for seamanship, navigation judgment, safety procedures, official race instructions, or compliance with local law and racing rules.',
          ],
        ),
        LegalDocumentSection(
          heading: 'Safety and accuracy',
          paragraphs: [
            'Location, speed, heading, and timing features depend on your device hardware, operating system behavior, permissions, signal conditions, and environmental factors. Those readings may be delayed, interrupted, inaccurate, or unavailable.',
            'You should not rely on Race Mate as your only source of navigation, collision avoidance, weather awareness, or emergency decision-making.',
          ],
        ),
        LegalDocumentSection(
          heading: 'Your content and exports',
          paragraphs: [
            'You keep ownership of the course information, race sessions, and export files you create in the app.',
            'You are responsible for the content you share from Race Mate and for making sure you have the right to share it with your crew, club, race committee, or any third-party service.',
          ],
        ),
        LegalDocumentSection(
          heading: 'Acceptable use',
          paragraphs: [
            'You agree not to misuse the app, interfere with its normal operation, or use it in a way that could harm others, violate applicable law, or break race rules or event requirements.',
            'If Race Mate is distributed through an app store, you must also comply with the terms that apply through that store and your device platform.',
          ],
        ),
        LegalDocumentSection(
          heading: 'Availability and updates',
          paragraphs: [
            'Race Mate may change over time. Features may be added, removed, improved, or discontinued without prior notice.',
            'The app may also require updates to remain compatible with your device or operating system.',
          ],
        ),
        LegalDocumentSection(
          heading: 'Disclaimer and limits',
          paragraphs: [
            'Race Mate is provided as-is and as-available, without any promise that it will always be uninterrupted, error-free, or fit for every racing or navigation situation.',
            'To the fullest extent allowed by applicable law, the publisher of Race Mate is not responsible for losses, damages, or incidents arising from use of the app, including race decisions, missed timing, incorrect readings, lost data, or on-water safety outcomes.',
          ],
        ),
        LegalDocumentSection(
          heading: 'Changes and contact',
          paragraphs: [
            'These terms may be updated as the app evolves. When they are updated, the effective date should be revised and the latest version should be made available in the app.',
            'Questions about these terms can be sent to usailfasttech+feedback@gmail.com.',
          ],
        ),
      ],
    );
  }
}

class _ProfileSummaryCard extends StatelessWidget {
  const _ProfileSummaryCard({
    required this.authService,
    required this.profileStore,
    required this.onOpenProfile,
  });

  final AuthService authService;
  final UserProfileStore profileStore;
  final VoidCallback onOpenProfile;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return StreamBuilder<AuthUser?>(
      stream: authService.authStateChanges,
      initialData: authService.currentUser,
      builder: (context, snapshot) {
        final user = snapshot.data;
        return ListenableBuilder(
          listenable: profileStore,
          builder: (context, _) {
            final cached = profileStore.cachedProfile;
            final profile =
                (user != null && cached != null && cached.uid == user.uid)
                ? cached
                : null;

            return Material(
              key: const Key('settings-profile-card'),
              borderRadius: BorderRadius.circular(24),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onOpenProfile,
                child: Ink(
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
                  ),
                  child: user == null
                      ? _SignedOutHero(onOpenProfile: onOpenProfile)
                      : _SignedInHero(user: user, profile: profile),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _SignedOutHero extends StatelessWidget {
  const _SignedOutHero({required this.onOpenProfile});

  final VoidCallback onOpenProfile;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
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
                'Sailor Profile',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Sign in with Google or Email to view your Free membership, '
          'register the boat you sail on, and see your recorded activities.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          key: const Key('settings-sign-in-cta'),
          onPressed: onOpenProfile,
          icon: const Icon(Icons.login),
          label: const Text('Sign in or create account'),
        ),
      ],
    );
  }
}

class _SignedInHero extends StatelessWidget {
  const _SignedInHero({required this.user, required this.profile});

  final AuthUser user;
  final UserProfile? profile;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final name = profile?.effectiveName ?? user.effectiveName;
    final email = (profile?.email.isNotEmpty == true)
        ? profile!.email
        : (user.email ?? '');
    final initials = profile?.initials ?? user.initials;
    final photoUrl = profile?.photoUrl ?? user.photoUrl;
    final hasPhoto = photoUrl != null && photoUrl.isNotEmpty;
    final tier = profile?.membershipTier ?? MembershipTier.free;
    final boat = profile?.boat;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        CircleAvatar(
          radius: 26,
          backgroundColor: colors.primary,
          foregroundColor: colors.onPrimary,
          foregroundImage: hasPhoto ? NetworkImage(photoUrl) : null,
          onForegroundImageError: hasPhoto ? (_, _) {} : null,
          child: Text(
            initials,
            style: const TextStyle(fontWeight: FontWeight.w700),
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
                      name,
                      style: Theme.of(context).textTheme.titleLarge,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surface.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      tier.label,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              if (email.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  email,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(Icons.sailing_outlined, size: 15, color: colors.primary),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      boat != null
                          ? 'Sailing on ${boat.summary}'
                          : 'Tap to register your boat',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const Icon(Icons.chevron_right),
      ],
    );
  }
}

class _AppVersionCard extends StatelessWidget {
  const _AppVersionCard();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_AppVersionInfo>(
      future: _AppVersionInfo.load(),
      builder: (context, snapshot) {
        final version = snapshot.data;
        final subtitle = version == null
            ? 'Could not read bundled version metadata for this build.'
            : 'Version ${version.marketing}';
        return Card(
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: Theme.of(
                context,
              ).colorScheme.surfaceContainerHighest,
              child: const Icon(Icons.info_outline),
            ),
            title: const Text('App Version'),
            subtitle: Text(subtitle),
          ),
        );
      },
    );
  }
}

class _AppVersionInfo {
  const _AppVersionInfo({required this.marketing});

  final String marketing;

  static Future<_AppVersionInfo> load() async {
    final raw = await rootBundle.loadString('app_version.json');
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException(
        'app_version.json must contain a JSON object.',
      );
    }
    final marketing = decoded['marketing'];
    final androidBuild = decoded['android_build'];
    final iosBuild = decoded['ios_build'];
    if (marketing is! String ||
        androidBuild is! int ||
        iosBuild is! int ||
        !RegExp(r'^\d+\.\d+\.\d+$').hasMatch(marketing)) {
      throw const FormatException('app_version.json has invalid version data.');
    }
    return _AppVersionInfo(marketing: marketing);
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [colors.primaryContainer, colors.surfaceContainerHighest],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(message, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
    );
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({required this.title, required this.items});

  final String title;
  final List<_SettingsItem> items;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            title,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (int i = 0; i < items.length; i++) ...[
                _SettingsTile(item: items[i]),
                if (i != items.length - 1) const Divider(height: 1),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({required this.item});

  final _SettingsItem item;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Icon(item.icon),
      ),
      title: Text(item.title),
      subtitle: Text(item.subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: () {
        final destination = item.destination;
        if (destination != null) {
          Navigator.of(context).push(MaterialPageRoute(builder: destination));
          return;
        }
        final action = item.action;
        if (action != null) {
          unawaited(action(context));
          return;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${item.title} is coming soon.')),
        );
      },
    );
  }
}

class _SettingsItem {
  const _SettingsItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.destination,
    this.action,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final WidgetBuilder? destination;
  final Future<void> Function(BuildContext context)? action;
}
