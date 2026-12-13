import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mappa_prezzi_benzina/core/services/service_locator.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/auth_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/user_profile_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/pages/legal_page.dart';
import 'package:mappa_prezzi_benzina/presentation/pages/main_screen.dart'
    show vehiclesTabIndex;
import 'package:mappa_prezzi_benzina/presentation/theme/app_theme.dart';
import 'package:mappa_prezzi_benzina/presentation/widgets/ui/app_ui.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final authState = context.watch<AuthBloc>().state;

    final isAnonymous =
        authState is Authenticated ? authState.isAnonymous : true;

    final profile = context.watch<UserProfileBloc>().state.profile;
    final displayName = profile?.displayName?.isNotEmpty == true
        ? profile!.displayName!
        : null;
    final email = profile?.email?.isNotEmpty == true ? profile!.email! : null;

    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Indietro',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Profilo'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
            AppSpace.page, AppSpace.xs, AppSpace.page, AppSpace.xxl),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Intestazione: avatar, nome, email ──────────────────────
                _ProfileHeader(
                  isAnonymous: isAnonymous,
                  displayName: isAnonymous ? null : displayName,
                  email: isAnonymous ? null : email,
                ),
                const SizedBox(height: AppSpace.lg),

                // ── Ospite: invito a registrarsi o accedere ────────────────
                if (isAnonymous) ...[
                  _GuestInviteCard(
                    onSignIn: () {
                      Navigator.of(context).popUntil((r) => r.isFirst);
                      context.read<AuthBloc>().add(const SignOutEvent());
                    },
                    onSignUp: () {
                      Navigator.of(context).popUntil((r) => r.isFirst);
                      context.read<AuthBloc>().add(
                            const SignOutEvent(signUpMode: true),
                          );
                    },
                  ),
                  const SizedBox(height: AppSpace.xl),
                ],

                // ── Area personale (solo utenti registrati) ────────────────
                if (!isAnonymous) ...[
                  const _GroupLabel('Il tuo account'),
                  _SettingsGroup(
                    children: [
                      _SettingsTile(
                        icon: Icons.bar_chart_rounded,
                        color: AppTheme.primaryColor,
                        title: 'La tua dashboard',
                        subtitle: 'Spese, risparmi e prezzi medi',
                        onTap: () => Navigator.pushNamed(context, '/dashboard'),
                      ),
                      _SettingsTile(
                        icon: Icons.directions_car_rounded,
                        color: AppTheme.secondaryColor,
                        title: 'Le tue auto',
                        subtitle: 'Veicoli e consumi',
                        onTap: () {
                          getIt<ValueNotifier<int>>(instanceName: 'mainTabIndex')
                              .value = vehiclesTabIndex;
                          Navigator.of(context).popUntil((r) => r.isFirst);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.xl),
                ],

                // ── Informazioni ───────────────────────────────────────────
                const _GroupLabel('Informazioni'),
                _SettingsGroup(
                  children: [
                    _SettingsTile(
                      icon: Icons.privacy_tip_rounded,
                      color: AppTheme.textSecondaryColor,
                      title: 'Informativa sulla Privacy',
                      subtitle: 'Come trattiamo i tuoi dati',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const LegalPage()),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.xl),

                // ── Uscita ed eliminazione account ─────────────────────────
                _SettingsGroup(
                  children: [
                    _SettingsTile(
                      icon: Icons.logout_rounded,
                      color: AppTheme.textSecondaryColor,
                      title: 'Esci',
                      showChevron: false,
                      onTap: () => _confirmSignOut(context),
                    ),
                    if (!isAnonymous)
                      _SettingsTile(
                        icon: Icons.delete_forever_rounded,
                        color: AppTheme.errorColor,
                        title: 'Elimina account',
                        subtitle: 'Cancella definitivamente i tuoi dati',
                        destructive: true,
                        showChevron: false,
                        onTap: () => _confirmDeleteAccount(context),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _confirmSignOut(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Esci'),
        content: const Text('Sei sicuro di voler uscire?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annulla'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.errorColor,
              minimumSize: const Size(88, 44),
            ),
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pop(context);
              context.read<AuthBloc>().add(const SignOutEvent());
            },
            child: const Text('Esci'),
          ),
        ],
      ),
    );
  }

  void _confirmDeleteAccount(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.warning_amber_rounded,
            color: AppTheme.errorColor, size: 32),
        title: const Text('Elimina account'),
        content: const Text(
          'Questa azione è irreversibile. Tutti i tuoi dati (preferiti, veicoli, rifornimenti) '
          'saranno eliminati definitivamente.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annulla'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.errorColor,
              minimumSize: const Size(88, 44),
            ),
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pop(context);
              context.read<AuthBloc>().add(const DeleteAccountEvent());
            },
            child: const Text('Elimina'),
          ),
        ],
      ),
    );
  }
}

// ─── Intestazione profilo ─────────────────────────────────────────────────────

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({
    required this.isAnonymous,
    required this.displayName,
    required this.email,
  });

  final bool isAnonymous;
  final String? displayName;
  final String? email;

  /// Iniziali da mostrare nell'avatar: prime lettere di nome e cognome,
  /// altrimenti la prima lettera dell'email; null → icona generica.
  String? get _initials {
    final name = displayName?.trim();
    if (name != null && name.isNotEmpty) {
      final parts =
          name.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
      final letters = parts.take(2).map((p) => p.characters.first).join();
      if (letters.isNotEmpty) return letters.toUpperCase();
    }
    final mail = email?.trim();
    if (mail != null && mail.isNotEmpty) {
      return mail.characters.first.toUpperCase();
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final String title;
    final String? subtitle;
    if (isAnonymous) {
      title = 'Il tuo profilo';
      subtitle = 'Stai usando l\'app senza account';
    } else if (displayName != null) {
      title = displayName!;
      subtitle = email;
    } else if (email != null) {
      title = email!;
      subtitle = null;
    } else {
      title = 'Account registrato';
      subtitle = null;
    }

    final initials = isAnonymous ? null : _initials;

    return AppCard(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Row(
        children: [
          // Avatar
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isAnonymous ? AppTheme.surfaceMuted : null,
              gradient: isAnonymous
                  ? null
                  : const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [AppTheme.primaryColor, AppTheme.primaryDark],
                    ),
            ),
            alignment: Alignment.center,
            child: initials != null
                ? Text(
                    initials,
                    style: AppText.title.copyWith(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  )
                : Icon(
                    isAnonymous
                        ? Icons.person_outline_rounded
                        : Icons.person_rounded,
                    size: 32,
                    color: isAnonymous
                        ? AppTheme.textSecondaryColor
                        : Colors.white,
                  ),
          ),
          const SizedBox(width: AppSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.title,
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.caption,
                  ),
                ],
                const SizedBox(height: AppSpace.xs),
                isAnonymous
                    ? const AppTag(
                        label: 'Ospite',
                        icon: Icons.person_outline_rounded,
                        tone: Tone.warning,
                      )
                    : const AppTag(
                        label: 'Account registrato',
                        icon: Icons.verified_rounded,
                        tone: Tone.success,
                      ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Invito per l'ospite ──────────────────────────────────────────────────────

class _GuestInviteCard extends StatelessWidget {
  const _GuestInviteCard({required this.onSignIn, required this.onSignUp});

  final VoidCallback onSignIn;
  final VoidCallback onSignUp;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpace.lg),
      decoration: BoxDecoration(
        color: AppTheme.primarySoft,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppTheme.surfaceColor,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: const Icon(Icons.person_add_alt_1_rounded,
                    size: 20, color: AppTheme.primaryColor),
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Text(
                  'Account ospite',
                  style: AppText.titleSmall
                      .copyWith(color: AppTheme.primaryDark),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          Text(
            'Registrati per salvare le stazioni preferite e accedere alla tua area personale.',
            style: AppText.body.copyWith(color: AppTheme.textSecondaryColor),
          ),
          const SizedBox(height: AppSpace.md),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onSignIn,
                  child: const Text('Accedi'),
                ),
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: FilledButton(
                  onPressed: onSignUp,
                  child: const Text('Registrati'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Gruppi di impostazioni ───────────────────────────────────────────────────

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: AppSpace.xs),
      child: Semantics(
        header: true,
        child: Text(
          text.toUpperCase(),
          style: AppText.labelSmall.copyWith(letterSpacing: 0.8),
        ),
      ),
    );
  }
}

/// Card bianca che raggruppa più voci, separate da un divisore sottile.
class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        items.add(const Padding(
          padding: EdgeInsets.only(left: 72),
          child: Divider(),
        ));
      }
      items.add(children[i]);
    }
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(mainAxisSize: MainAxisSize.min, children: items),
    );
  }
}

/// Voce di impostazioni: icona in riquadro tinto, titolo, sottotitolo e
/// chevron.
class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.destructive = false,
    this.showChevron = true,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final bool destructive;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      shape: const RoundedRectangleBorder(),
      contentPadding:
          const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: 2),
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        child: Icon(icon, size: 21, color: color),
      ),
      title: Text(
        title,
        style: destructive
            ? AppText.bodyStrong.copyWith(color: AppTheme.errorColor)
            : null,
      ),
      // Stile esplicito: listTileTheme.textColor colorerebbe anche il
      // sottotitolo come il titolo.
      subtitle: subtitle != null
          ? Text(subtitle!, style: AppText.caption)
          : null,
      trailing: showChevron
          ? const Icon(Icons.chevron_right_rounded,
              color: AppTheme.textTertiaryColor)
          : null,
    );
  }
}
