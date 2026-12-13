import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/auth_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/pages/legal_page.dart';
import 'package:mappa_prezzi_benzina/presentation/theme/app_theme.dart';
import 'package:mappa_prezzi_benzina/presentation/widgets/ui/app_ui.dart';

/// Quanto la card del form "sale" sopra il hero (px).
const double _kCardOverlap = 40;

/// Larghezza massima del form su schermi larghi.
const double _kFormMaxWidth = 440;

class AuthPage extends StatefulWidget {
  final bool initialSignUp;
  const AuthPage({Key? key, this.initialSignUp = false}) : super(key: key);

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage>
    with SingleTickerProviderStateMixin {
  late bool _isSignUp;
  late TabController _tabController;

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _privacyAccepted = false;

  @override
  void initState() {
    super.initState();
    _isSignUp = widget.initialSignUp;
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: _isSignUp ? 1 : 0,
    );
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        setState(() => _isSignUp = _tabController.index == 1);
      }
    });
  }

  @override
  void didUpdateWidget(AuthPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialSignUp != oldWidget.initialSignUp) {
      final newIdx = widget.initialSignUp ? 1 : 0;
      setState(() => _isSignUp = widget.initialSignUp);
      _tabController.animateTo(newIdx);
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _submit(BuildContext context) {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (_isSignUp && name.isEmpty) {
      _showSnackbar(context, 'Inserisci nome e cognome');
      return;
    }
    if (_isSignUp && !_privacyAccepted) {
      _showSnackbar(
          context, 'Devi accettare la Privacy Policy per registrarti');
      return;
    }
    if (email.isEmpty || !email.contains('@')) {
      _showSnackbar(context, 'Inserisci un\'email valida');
      return;
    }
    if (password.length < 6) {
      _showSnackbar(context, 'La password deve avere almeno 6 caratteri');
      return;
    }
    if (_isSignUp && password != _confirmPasswordController.text) {
      _showSnackbar(context, 'Le password non coincidono');
      return;
    }

    if (_isSignUp) {
      context.read<AuthBloc>().add(
            SignUpEvent(email: email, password: password, displayName: name),
          );
    } else {
      context.read<AuthBloc>().add(SignInEvent(email: email, password: password));
    }
  }

  void _forgotPassword(BuildContext context) {
    final email = _emailController.text.trim();
    final controller = TextEditingController(text: email);

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppTheme.primarySoft,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: const Icon(Icons.lock_reset_rounded,
                      color: AppTheme.primaryColor, size: 24),
                ),
                const SizedBox(height: AppSpace.md),
                Text('Reset password', style: AppText.title),
                const SizedBox(height: AppSpace.xs),
                Text(
                  'Inserisci la tua email per ricevere le istruzioni.',
                  style: AppText.caption,
                ),
                const SizedBox(height: AppSpace.lg),
                TextField(
                  controller: controller,
                  keyboardType: TextInputType.emailAddress,
                  style: AppText.body,
                  decoration: const InputDecoration(
                    hintText: 'Email',
                    prefixIcon: Icon(Icons.mail_outline_rounded),
                  ),
                ),
                const SizedBox(height: AppSpace.xl),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.textPrimaryColor,
                        ),
                        child: const Text('Annulla'),
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: FilledButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          final e = controller.text.trim();
                          if (e.isNotEmpty && e.contains('@')) {
                            context.read<AuthBloc>().add(ResetPasswordEvent(e));
                            _showSnackbar(context, 'Email di reset inviata ✓');
                          } else {
                            _showSnackbar(context, 'Inserisci un\'email valida');
                          }
                        },
                        child: const Text('Invia'),
                      ),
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

  /// Snackbar flottante: colori, forma e testo arrivano da snackBarTheme.
  void _showSnackbar(BuildContext context, String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.info_outline_rounded,
                color: Colors.white, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text(msg)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Hero scuro in alto → icone della status bar chiare.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppTheme.backgroundColor,
        resizeToAvoidBottomInset: true,
        body: BlocConsumer<AuthBloc, AuthState>(
          listener: (context, state) {
            if (state is AuthError) {
              _showSnackbar(context, state.message);
            }
          },
          builder: (context, state) {
            final isLoading = state is AuthLoading;
            final bottomInset = MediaQuery.paddingOf(context).bottom;

            return SingleChildScrollView(
              keyboardDismissBehavior:
                  ScrollViewKeyboardDismissBehavior.onDrag,
              child: Column(
                children: [
                  const _AuthHero(),

                  // ── Card del form che "sale" sul hero ─────────────────
                  Transform.translate(
                    offset: const Offset(0, -_kCardOverlap),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                            maxWidth: _kFormMaxWidth + AppSpace.md * 2),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: AppSpace.md),
                          child: _buildFormCard(context, isLoading),
                        ),
                      ),
                    ),
                  ),

                  // Il translate lascia uno spazio vuoto pari alla
                  // sovrapposizione: basta un piccolo margine in più.
                  SizedBox(height: bottomInset),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  // ─── Card del form ─────────────────────────────────────────────────────────

  Widget _buildFormCard(BuildContext context, bool isLoading) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
          AppSpace.lg, AppSpace.lg, AppSpace.lg, AppSpace.xl),
      decoration: BoxDecoration(
        color: AppTheme.surfaceColor,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: AppShadows.floating,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Selettore Accedi / Registrati ─────────────────────────────
          _buildSegmentedTabs(),

          const SizedBox(height: AppSpace.lg),

          // ── Campi del form ────────────────────────────────────────────
          AnimatedSize(
            duration: AppDurations.medium,
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Nome (solo signup)
                if (_isSignUp) ...[
                  _buildField(
                    controller: _nameController,
                    label: 'Nome e cognome',
                    icon: Icons.person_outline_rounded,
                    enabled: !isLoading,
                    keyboardType: TextInputType.name,
                    textCapitalization: TextCapitalization.words,
                  ),
                  const SizedBox(height: AppSpace.sm),
                ],

                // Email
                _buildField(
                  controller: _emailController,
                  label: 'Indirizzo email',
                  icon: Icons.mail_outline_rounded,
                  enabled: !isLoading,
                  keyboardType: TextInputType.emailAddress,
                ),
                const SizedBox(height: AppSpace.sm),

                // Password
                _buildField(
                  controller: _passwordController,
                  label: 'Password',
                  icon: Icons.lock_outline_rounded,
                  enabled: !isLoading,
                  obscure: _obscurePassword,
                  onToggleObscure: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                ),

                // Conferma password + privacy (solo signup)
                if (_isSignUp) ...[
                  const SizedBox(height: AppSpace.sm),
                  _buildField(
                    controller: _confirmPasswordController,
                    label: 'Conferma password',
                    icon: Icons.lock_outline_rounded,
                    enabled: !isLoading,
                    obscure: _obscureConfirmPassword,
                    onToggleObscure: () => setState(() =>
                        _obscureConfirmPassword = !_obscureConfirmPassword),
                  ),
                  const SizedBox(height: AppSpace.md),
                  _buildPrivacyRow(isLoading),
                  const SizedBox(height: AppSpace.lg),
                ] else ...[
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed:
                          isLoading ? null : () => _forgotPassword(context),
                      child: const Text('Password dimenticata?'),
                    ),
                  ),
                  const SizedBox(height: AppSpace.xs),
                ],
              ],
            ),
          ),

          // ── Pulsante principale (blu primario, con caricamento) ───────
          PrimaryButton(
            label: _isSignUp ? 'Crea account' : 'Accedi',
            loading: isLoading,
            onPressed: () => _submit(context),
          ),

          const SizedBox(height: AppSpace.lg),

          // ── Divisore "oppure" ─────────────────────────────────────────
          Row(
            children: [
              const Expanded(child: Divider()),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
                child: Text(
                  'oppure',
                  style: AppText.caption
                      .copyWith(color: AppTheme.textTertiaryColor),
                ),
              ),
              const Expanded(child: Divider()),
            ],
          ),

          const SizedBox(height: AppSpace.lg),

          // ── Ospite ────────────────────────────────────────────────────
          OutlinedButton.icon(
            onPressed: isLoading
                ? null
                : () => context
                    .read<AuthBloc>()
                    .add(const SignInAnonymouslyEvent()),
            icon: const Icon(Icons.person_outline_rounded, size: 20),
            label: const Text('Continua come ospite'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.textPrimaryColor,
              side: const BorderSide(color: AppTheme.borderColor, width: 1.2),
            ),
          ),

          const SizedBox(height: AppSpace.sm),

          Text(
            'Come ospite non potrai salvare preferiti o storico',
            textAlign: TextAlign.center,
            style: AppText.caption.copyWith(fontSize: 12.5),
          ),
        ],
      ),
    );
  }

  /// Controllo segmentato "Accedi / Registrati" (stesso TabController di
  /// prima: cambia solo l'aspetto).
  Widget _buildSegmentedTabs() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppTheme.surfaceMuted,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: TabBar(
        controller: _tabController,
        indicator: BoxDecoration(
          color: AppTheme.surfaceColor,
          borderRadius: BorderRadius.circular(AppRadius.sm - 2),
          boxShadow: [AppShadows.card.first],
        ),
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: Colors.transparent,
        labelColor: AppTheme.textPrimaryColor,
        unselectedLabelColor: AppTheme.textSecondaryColor,
        labelStyle: AppText.label.copyWith(
          fontSize: 14.5,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelStyle: AppText.label.copyWith(fontSize: 14.5),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        splashFactory: NoSplash.splashFactory,
        tabs: const [
          Tab(height: 44, text: 'Accedi'),
          Tab(height: 44, text: 'Registrati'),
        ],
      ),
    );
  }

  Widget _buildField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    bool enabled = true,
    bool? obscure,
    VoidCallback? onToggleObscure,
    TextInputType? keyboardType,
    TextCapitalization textCapitalization = TextCapitalization.none,
  }) {
    // Bordi, riempimento e colori arrivano da inputDecorationTheme.
    return TextField(
      controller: controller,
      enabled: enabled,
      obscureText: obscure ?? false,
      keyboardType: keyboardType,
      textCapitalization: textCapitalization,
      style: AppText.body,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 22),
        suffixIcon: onToggleObscure != null
            ? IconButton(
                tooltip: obscure! ? 'Mostra password' : 'Nascondi password',
                onPressed: onToggleObscure,
                icon: Icon(
                  obscure
                      ? Icons.visibility_off_rounded
                      : Icons.visibility_rounded,
                  size: 22,
                ),
              )
            : null,
      ),
    );
  }

  Widget _buildPrivacyRow(bool isLoading) {
    return GestureDetector(
      onTap: isLoading
          ? null
          : () => setState(() => _privacyAccepted = !_privacyAccepted),
      child: AnimatedContainer(
        duration: AppDurations.fast,
        padding: const EdgeInsets.fromLTRB(
            AppSpace.sm, AppSpace.sm, AppSpace.sm, AppSpace.sm),
        decoration: BoxDecoration(
          color: _privacyAccepted ? AppTheme.primarySoft : AppTheme.surfaceMuted,
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: Checkbox(
                value: _privacyAccepted,
                onChanged: isLoading
                    ? null
                    : (v) => setState(() => _privacyAccepted = v ?? false),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
            ),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: Text.rich(
                TextSpan(
                  style: AppText.caption
                      .copyWith(color: AppTheme.textPrimaryColor),
                  children: [
                    const TextSpan(text: 'Ho letto e accetto la '),
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: GestureDetector(
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const LegalPage()),
                        ),
                        child: Text(
                          'Privacy Policy',
                          style: AppText.caption.copyWith(
                            fontWeight: FontWeight.w700,
                            color: AppTheme.primaryColor,
                            decoration: TextDecoration.underline,
                            decorationColor: AppTheme.primaryColor,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Hero con gradiente, logo e titolo ────────────────────────────────────────

class _AuthHero extends StatelessWidget {
  const _AuthHero();

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppTheme.ink, AppTheme.primaryDark, AppTheme.primaryColor],
          stops: [0.0, 0.62, 1.0],
        ),
      ),
      child: Stack(
        children: [
          // Forme decorative morbide
          Positioned(
            top: -90,
            right: -70,
            child: _SoftCircle(size: 240, alpha: 0.07),
          ),
          Positioned(
            bottom: -20,
            left: -60,
            child: _SoftCircle(size: 150, alpha: 0.05),
          ),

          Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpace.xl,
              top + AppSpace.xl,
              AppSpace.xl,
              _kCardOverlap + AppSpace.xl,
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Logo dell'app in un riquadro arrotondato
                  Container(
                    width: 84,
                    height: 84,
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(AppRadius.xl),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.24),
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.lg + 2),
                      child: Image.asset(
                        'assets/icons/logo.png',
                        fit: BoxFit.contain,
                        excludeFromSemantics: true,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpace.md),
                  Semantics(
                    header: true,
                    child: Text(
                      'Prezzi Benzina',
                      textAlign: TextAlign.center,
                      style: AppText.display.copyWith(color: Colors.white),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Trova i prezzi migliori vicino a te',
                    textAlign: TextAlign.center,
                    style: AppText.body.copyWith(
                      color: Colors.white.withValues(alpha: 0.78),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SoftCircle extends StatelessWidget {
  const _SoftCircle({required this.size, required this.alpha});

  final double size;
  final double alpha;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withValues(alpha: alpha),
          ),
        ),
      );
}
