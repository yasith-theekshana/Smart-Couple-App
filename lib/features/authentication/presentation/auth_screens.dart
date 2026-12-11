import '../../administration/published_legal.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/services/locale_provider.dart';
import '../../../l10n/app_localizations.dart';
import '../application/auth_controllers.dart';
import '../application/auth_repository.dart';
import '../application/registration_legal.dart';
import '../application/supabase_auth_repository.dart';
import 'legal_document_sheet.dart';
import '../../../core/widgets/brand.dart';
import '../../../core/widgets/design_system.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({
    this.errorMessage,
    this.onRetry,
    this.retryLabel,
    super.key,
  });
  final String? errorMessage;
  final VoidCallback? onRetry;
  final String? retryLabel;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BrandMark(),
            const SizedBox(height: 32),
            if (errorMessage == null && onRetry == null)
              const AppLoadingIndicator()
            else ...[
              Text(
                errorMessage ?? context.strings.authStartupError,
                textAlign: TextAlign.center,
              ),
              if (onRetry != null)
                AppButton(
                  retryLabel ?? context.strings.authRetry,
                  onPressed: onRetry,
                ),
            ],
          ],
        ),
      ),
    ),
  );
}

/// Welcome page, photo hero layout: the couple photo fills the top of the
/// screen edge to edge and fades into the page; the unchanged brand lock-up
/// (logo, SMARTCOUPLE, gold bar, tagline) sits on the fade, and the two
/// actions are anchored at the bottom. Language is a pill over the photo.
/// Fills the screen on tall phones and scrolls on short ones.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final background = Theme.of(context).scaffoldBackgroundColor;
    final padding = MediaQuery.paddingOf(context);
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final photoHeight = (constraints.maxHeight * 0.55).clamp(
            220.0,
            520.0,
          );
          return Stack(
            children: [
              SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: IntrinsicHeight(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          height: photoHeight,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.asset(
                                'assets/images/couple.jpg',
                                fit: BoxFit.cover,
                                alignment: const Alignment(0, -0.2),
                              ),
                              // Soft fade from the photo into the page.
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    stops: const [0, 0.55, 1],
                                    colors: [
                                      background.withValues(alpha: 0),
                                      background.withValues(alpha: 0.15),
                                      background,
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        // The lock-up overlaps the end of the fade.
                        Transform.translate(
                          offset: const Offset(0, -56),
                          child: const BrandMark(animate: true),
                        ),
                        const Spacer(),
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            24,
                            0,
                            24,
                            24 + padding.bottom,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              AppButton(
                                s.login,
                                onPressed: () => context.push('/login'),
                              ),
                              const SizedBox(height: 12),
                              AppButton(
                                s.register,
                                outlined: true,
                                onPressed: () => context.push('/register'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                top: padding.top + 12,
                right: 16,
                child: _LanguagePill(
                  label: s.language,
                  onTap: () => context.push('/language'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Small white pill that opens the language picker.
class _LanguagePill extends StatelessWidget {
  const _LanguagePill({required this.label, required this.onTap});
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    semanticLabel: label,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.paper.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.goldA(0.4)),
        boxShadow: AppShadows.soft,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.language, size: 14, color: AppColors.navy),
          const SizedBox(width: 6),
          Text(
            label,
            style: AppTypography.body(11, AppColors.navy, FontWeight.w700),
          ),
        ],
      ),
    ),
  );
}

enum AuthMode { login, register, reset, newPassword }

class AuthFormScreen extends ConsumerStatefulWidget {
  const AuthFormScreen(this.mode, {super.key, this.initialEmail});
  final AuthMode mode;
  final String? initialEmail;

  @override
  ConsumerState<AuthFormScreen> createState() => _AuthFormScreenState();
}

class _AuthFormScreenState extends ConsumerState<AuthFormScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  late final _email = TextEditingController(text: widget.initialEmail);
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _busy = false;
  bool _showPassword = false;
  bool _showConfirmation = false;
  Object? _error;
  LegalConsent? _agreement;
  String? _legalNotice;

  bool get _isRegistration => widget.mode == AuthMode.register;

  Future<void> _openLanguagePicker() async {
    final previousLanguage = context.languageCode;
    await context.push('/language');
    if (!mounted || !_isRegistration) return;
    final language = ref.read(localeProvider)?.languageCode ?? previousLanguage;
    if (language == previousLanguage) return;
    setState(() {
      _agreement = null;
      _legalNotice = null;
    });
  }

  bool get _validRegistrationFields =>
      requiredText(context, _name.text) == null &&
      emailError(context, _email.text) == null &&
      _password.text.length >= 8 &&
      _password.text == _confirmation.text;

  @override
  void dispose() {
    for (final controller in [_name, _email, _password, _confirmation]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final email = _email.text.trim();
    final language = Localizations.localeOf(context).languageCode;
    final requiresAgreement =
        _isRegistration &&
        ref.read(registrationLegalProvider).asData?.value.required != false;
    final agreed = _agreement;
    if (requiresAgreement &&
        (agreed == null ||
            agreed !=
                ref
                    .read(registrationLegalProvider)
                    .asData
                    ?.value
                    .consent(language))) {
      setState(() => _legalNotice = context.strings.legalAgreementRequired);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      switch (widget.mode) {
        case AuthMode.register:
          if (requiresAgreement &&
              !await _verifyLegalVersions(agreed!, language)) {
            return;
          }
          if (!mounted) return;
          await ref
              .read(registrationControllerProvider.notifier)
              .submit(
                _name.text.trim(),
                email,
                _password.text,
                language,
                agreement: agreed,
              );
        case AuthMode.login:
          await ref.read(loginControllerProvider).submit(email, _password.text);
        case AuthMode.reset:
          await ref
              .read(passwordResetControllerProvider)
              .submit(email, language);
        case AuthMode.newPassword:
          await ref
              .read(activeSupabaseAuthProvider)!
              .updateRecoveredPassword(_password.text);
      }
    } catch (error) {
      if (mounted &&
          requiresAgreement &&
          agreed != null &&
          error is AuthException &&
          !await _verifyLegalVersions(agreed, language)) {
        return;
      }
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _verifyLegalVersions(
    LegalConsent agreed,
    String language,
  ) async {
    final s = context.strings;
    try {
      final current = await ref.refresh(registrationLegalProvider.future);
      if (!mounted) return false;
      if (current.consent(language) == agreed) return true;
      setState(() {
        _agreement = null;
        _legalNotice = current.consent(language) == null
            ? null
            : s.legalDocumentsUpdated;
      });
      return false;
    } catch (_) {
      // The provider exposes a retry state and the draft remains in this form.
      return false;
    }
  }

  Widget _visibility(bool visible, VoidCallback toggle) => IconButton(
    tooltip: visible
        ? context.strings.authHidePassword
        : context.strings.authShowPassword,
    onPressed: _busy ? null : toggle,
    icon: Icon(
      visible ? Icons.visibility_off_outlined : Icons.visibility_outlined,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final recovering = widget.mode == AuthMode.newPassword;
    final showLanguage = widget.mode == AuthMode.login;
    final needsConfirmation = widget.mode == AuthMode.register || recovering;
    final minimum = SupabaseAuthRepository.recoveryPasswordMinLength;
    final legal = _isRegistration ? ref.watch(registrationLegalProvider) : null;
    final requiresAgreement =
        legal != null && legal.asData?.value.required != false;
    final consent = legal?.asData?.value.consent(context.languageCode);
    final checked = consent != null && _agreement == consent;
    final title = switch (widget.mode) {
      AuthMode.login => s.login,
      AuthMode.register => s.register,
      AuthMode.reset => s.forgotPassword,
      AuthMode.newPassword => s.authNewPassword,
    };
    final subtitle = switch (widget.mode) {
      AuthMode.login => s.authLoginSubtitle,
      AuthMode.register => s.authRegisterSubtitle,
      AuthMode.reset => s.recoveryRequestHelp,
      AuthMode.newPassword => null,
    };
    // Same family as the welcome page: a short photo header that fades into
    // the page, the logo and the title, then the form directly on the page.
    return Scaffold(
      body: SingleChildScrollView(
        padding: EdgeInsets.only(
          bottom: 24 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _AuthHero(
              title: title,
              subtitle: subtitle,
              languageSelector: showLanguage
                  ? _LanguagePill(
                      label: s.language,
                      onTap: _busy ? null : _openLanguagePicker,
                    )
                  : null,
              onBack: recovering
                  ? null
                  : () => context.go(
                      widget.mode == AuthMode.reset ? '/login' : '/welcome',
                    ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Form(
                key: _form,
                onChanged: requiresAgreement ? () => setState(() {}) : null,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_isRegistration)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.language),
                        title: Text(s.language),
                        subtitle: Text(
                          context.languageCode == 'fr'
                              ? 'Fran\u00e7ais (FR)'
                              : 'English (EN)',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: _busy ? null : _openLanguagePicker,
                      ),
                    if (widget.mode == AuthMode.register) ...[
                      AppTextField(
                        label: s.username,
                        controller: _name,
                        enabled: !_busy,
                        validator: (value) => requiredText(context, value),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (!recovering)
                      AppTextField(
                        label: s.email,
                        controller: _email,
                        enabled: !_busy,
                        keyboard: TextInputType.emailAddress,
                        validator: (value) => emailError(context, value),
                      ),
                    if (widget.mode != AuthMode.reset) ...[
                      const SizedBox(height: 12),
                      AppTextField(
                        label: recovering ? s.authNewPassword : s.password,
                        controller: _password,
                        enabled: !_busy,
                        obscure: !_showPassword,
                        suffixIcon: _visibility(
                          _showPassword,
                          () => setState(() => _showPassword = !_showPassword),
                        ),
                        validator: (value) => (value?.isEmpty ?? true)
                            ? requiredText(context, null)
                            : needsConfirmation &&
                                  value!.length < (recovering ? minimum : 8)
                            ? (recovering
                                  ? s.recoveryPasswordMinimum(minimum)
                                  : s.shortPassword)
                            : null,
                      ),
                    ],
                    if (needsConfirmation) ...[
                      const SizedBox(height: 12),
                      AppTextField(
                        label: s.confirmPassword,
                        controller: _confirmation,
                        enabled: !_busy,
                        obscure: !_showConfirmation,
                        suffixIcon: _visibility(
                          _showConfirmation,
                          () => setState(
                            () => _showConfirmation = !_showConfirmation,
                          ),
                        ),
                        validator: (value) =>
                            requiredText(context, value) ??
                            (value != _password.text
                                ? s.passwordMismatch
                                : null),
                      ),
                    ],
                    if (recovering)
                      _AuthMessage(s.recoveryPasswordMinimum(minimum)),
                    const SizedBox(height: 16),
                    if (_isRegistration && !requiresAgreement)
                      Wrap(
                        children: [
                          TextButton(
                            onPressed: () =>
                                showPublishedLegal(context, 'privacy'),
                            child: Text(s.accountPrivacy),
                          ),
                          TextButton(
                            onPressed: () =>
                                showPublishedLegal(context, 'terms'),
                            child: Text(s.accountTerms),
                          ),
                        ],
                      ),
                    if (requiresAgreement) ...[
                      LegalAgreementRow(
                        checked: checked,
                        onChanged: _busy || consent == null
                            ? null
                            : (value) {
                                setState(() {
                                  _agreement = value ? consent : null;
                                  _legalNotice = null;
                                });
                              },
                      ),
                      if (legal.isLoading)
                        const AppLoadingIndicator()
                      else if (consent == null) ...[
                        _AuthMessage(
                          s.legalDocumentsUnavailable,
                          isError: true,
                        ),
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () => ref.invalidate(registrationLegalProvider),
                          child: Text(s.authRetry),
                        ),
                      ],
                      if (_legalNotice case final notice?)
                        _AuthMessage(notice, isError: true),
                    ],
                    AppButton(
                      switch (widget.mode) {
                        AuthMode.reset => s.recoverySendCode,
                        AuthMode.newPassword => s.resetPassword,
                        _ => title,
                      },
                      onPressed:
                          _busy ||
                              (requiresAgreement &&
                                  (!checked || !_validRegistrationFields))
                          ? null
                          : _submit,
                    ),
                    if (_busy) const AppLoadingIndicator(),
                    if (_error != null)
                      _AuthMessage(_authError(s, _error!), isError: true),
                    if (recovering)
                      TextButton(
                        onPressed: _busy ? null : _cancelRecovery,
                        child: Text(s.cancel),
                      ),
                    if (widget.mode == AuthMode.reset)
                      TextButton(
                        onPressed: _busy ? null : () => context.go('/login'),
                        child: Text(s.login),
                      ),
                    if (widget.mode == AuthMode.login)
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => context.push('/forgot-password'),
                        child: Text(s.forgotPassword),
                      ),
                    // Switch between Log in and Create account.
                    if (widget.mode == AuthMode.login ||
                        widget.mode == AuthMode.register) ...[
                      const SizedBox(height: 16),
                      _SwitchLink(
                        question: widget.mode == AuthMode.login
                            ? s.authNoAccount
                            : s.authHaveAccount,
                        action: widget.mode == AuthMode.login
                            ? s.register
                            : s.login,
                        onTap: _busy
                            ? null
                            : () => context.go(
                                widget.mode == AuthMode.login
                                    ? '/register'
                                    : '/login',
                              ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _cancelRecovery() async {
    setState(() => _busy = true);
    try {
      await ref.read(loginControllerProvider).signOut();
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

class RecoveryCodeScreen extends ConsumerStatefulWidget {
  const RecoveryCodeScreen({super.key});

  @override
  ConsumerState<RecoveryCodeScreen> createState() => _RecoveryCodeScreenState();
}

class _RecoveryCodeScreenState extends ConsumerState<RecoveryCodeScreen> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  late final Timer _timer;
  bool _busy = false;
  String Function(AppLocalizations)? _error;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    _code.dispose();
    super.dispose();
  }

  String _maskedEmail(String email) {
    final at = email.lastIndexOf('@');
    return at > 0
        ? '${email.characters.first}***${email.substring(at)}'
        : '***';
  }

  Future<void> _perform(
    Future<void> Function() action, {
    bool verify = false,
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = (s) =>
              verify &&
                  error is AuthException &&
                  (error.code == 'otp_expired' ||
                      error.code == 'otp_disabled' ||
                      error.code == 'invalid_credentials')
              ? s.recoveryCodeRejected
              : _authError(s, error);
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final address = ref.watch(supabaseAuthFlowProvider).pendingEmail;
    final repository = ref.watch(activeSupabaseAuthProvider);
    if (address == null || repository == null) return const SplashScreen();
    final seconds = repository.recoveryResendSeconds;

    void changeEmail() {
      repository.abandonRecoveryCode();
      context.go('/forgot-password');
    }

    void verify() {
      if (_busy || !_form.currentState!.validate()) return;
      FocusScope.of(context).unfocus();
      unawaited(
        _perform(() => repository.verifyRecoveryCode(_code.text), verify: true),
      );
    }

    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SingleChildScrollView(
          padding: EdgeInsets.only(
            bottom: 24 + MediaQuery.paddingOf(context).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _AuthHero(title: s.recoveryVerifyHeading),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _AuthMessage(s.recoveryCodeSent(_maskedEmail(address))),
                      const SizedBox(height: 16),
                      _RecoveryDigits(
                        controller: _code,
                        enabled: !_busy,
                        onVerify: verify,
                      ),
                      const SizedBox(height: 16),
                      AppButton(
                        s.recoveryVerifyCode,
                        onPressed: _busy ? null : verify,
                      ),
                      TextButton(
                        onPressed: _busy || seconds > 0
                            ? null
                            : () => _perform(() async {
                                await repository.resetPassword(
                                  address,
                                  context.languageCode,
                                );
                                if (mounted) _code.clear();
                              }),
                        child: Text(
                          seconds > 0
                              ? s.authResendWait(seconds)
                              : s.recoveryResendCode,
                        ),
                      ),
                      TextButton(
                        onPressed: _busy ? null : changeEmail,
                        child: Text(s.recoveryChangeEmail),
                      ),
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () {
                                repository.abandonRecoveryCode();
                                context.go('/login');
                              },
                        child: Text(s.cancel),
                      ),
                      if (_busy) const AppLoadingIndicator(),
                      if (_error case final error?)
                        _AuthMessage(error(s), isError: true),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecoveryDigits extends StatefulWidget {
  const _RecoveryDigits({
    required this.controller,
    required this.enabled,
    required this.onVerify,
  });

  final TextEditingController controller;
  final bool enabled;
  final VoidCallback onVerify;

  @override
  State<_RecoveryDigits> createState() => _RecoveryDigitsState();
}

class _RecoveryDigitsState extends State<_RecoveryDigits> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    const digitCount = 8;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(s.recoveryCodeLabel, style: AppTypography.body(14)),
        const SizedBox(height: 8),
        Stack(
          children: [
            // The boxes share one native editing buffer so Android backspace,
            // cursor movement, autofill and the paste menu work across digits.
            IgnorePointer(
              child: ExcludeSemantics(
                child: ListenableBuilder(
                  listenable: Listenable.merge([widget.controller, _focus]),
                  builder: (_, _) {
                    final code = widget.controller.text;
                    final caret = widget.controller.selection.extentOffset
                        .clamp(0, digitCount - 1);
                    return Row(
                      children: [
                        for (var index = 0; index < digitCount; index++) ...[
                          if (index > 0) const SizedBox(width: 6),
                          Expanded(
                            child: Container(
                              key: ValueKey('recovery-digit-$index'),
                              height: 52,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: AppColors.paper,
                                border: Border.all(
                                  color: _focus.hasFocus && caret == index
                                      ? AppColors.navy
                                      : AppColors.gold,
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                index < code.length ? code[index] : '',
                                style: AppTypography.heading(23),
                              ),
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ),
            ),
            TextFormField(
              controller: widget.controller,
              focusNode: _focus,
              enabled: widget.enabled,
              autofocus: true,
              autofillHints: const [AutofillHints.oneTimeCode],
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              textAlign: TextAlign.center,
              showCursor: false,
              style: const TextStyle(color: Colors.transparent, fontSize: 23),
              decoration: const InputDecoration(
                constraints: BoxConstraints(minHeight: 52),
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                focusedErrorBorder: InputBorder.none,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(digitCount),
              ],
              validator: (value) =>
                  value?.length == digitCount ? null : s.recoveryCodeLength,
              errorBuilder: (_, error) =>
                  Text(error, overflow: TextOverflow.visible),
              onFieldSubmitted: (_) => widget.onVerify(),
            ),
          ],
        ),
      ],
    );
  }
}

class RecoverySuccessScreen extends ConsumerWidget {
  const RecoverySuccessScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.strings;
    void signIn() {
      ref.read(activeSupabaseAuthProvider)?.dismissRecoverySuccess();
      context.go('/login');
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) signIn();
      },
      child: Scaffold(
        body: AppPage(
          children: [
            _AuthHero(title: s.recoverySuccessTitle),
            const Icon(
              Icons.check_circle_outline,
              color: AppColors.success,
              size: 56,
            ),
            const SizedBox(height: 16),
            _AuthMessage(s.authPasswordUpdated),
            const SizedBox(height: 24),
            AppButton(s.recoveryBackToSignIn, onPressed: signIn),
          ],
        ),
      ),
    );
  }
}

/// Header of the auth forms: a back button, the SmartCouple logo, the title
/// with the gold bar and an optional subtitle. No photo.
class _AuthHero extends StatelessWidget {
  const _AuthHero({
    required this.title,
    this.subtitle,
    this.onBack,
    this.languageSelector,
  });
  final String title;
  final String? subtitle;
  final VoidCallback? onBack;
  final Widget? languageSelector;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final back = MaterialLocalizations.of(context).backButtonTooltip;
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(16, top + 12, 16, 0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              SizedBox(
                height: 40,
                child: onBack == null
                    ? null
                    : Tooltip(
                        message: back,
                        child: Pressable(
                          onTap: onBack,
                          semanticLabel: back,
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: AppColors.paper,
                              shape: BoxShape.circle,
                              border: Border.all(color: AppColors.goldA(0.4)),
                              boxShadow: AppShadows.soft,
                            ),
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.chevron_left,
                              color: AppColors.navy,
                            ),
                          ),
                        ),
                      ),
              ),
              ?languageSelector,
            ],
          ),
        ),
        const SizedBox(height: 24),
        Padding(
          padding: const EdgeInsets.only(bottom: 32),
          child: Column(
            children: [
              const DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x1a000000),
                      blurRadius: 8,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: AppLogo(size: 56),
              ),
              const SizedBox(height: 12),
              Text(
                title,
                textAlign: TextAlign.center,
                style: AppTypography.heading(28),
              ),
              const SizedBox(height: 8),
              Container(
                width: 40,
                height: 3,
                decoration: BoxDecoration(
                  color: AppColors.gold,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Text(
                    subtitle!,
                    textAlign: TextAlign.center,
                    style: AppTypography.body(12, AppColors.gray400),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// "No account yet? CREATE ACCOUNT" / "Already have an account? LOG IN".
class _SwitchLink extends StatelessWidget {
  const _SwitchLink({
    required this.question,
    required this.action,
    required this.onTap,
  });
  final String question;
  final String action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text(question, style: AppTypography.body(12, AppColors.gray400)),
      TextButton(
        onPressed: onTap,
        child: Text(
          action,
          style: AppTypography.body(12, AppColors.gold, FontWeight.w700),
        ),
      ),
    ],
  );
}

class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key});

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  late final AppLifecycleListener _lifecycle;
  Timer? _timer;
  bool _busy = false;
  String Function(AppLocalizations)? _message;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () => _check(automatic: true));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _perform(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await action();
    } catch (error) {
      _message = (s) => _authError(s, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _check({bool automatic = false}) => _perform(() async {
    final verified = await ref.read(verificationControllerProvider).check();
    if (!verified && !automatic) _message = (s) => s.authStillUnverified;
  });

  Future<void> _continueToLogin(String email) => _perform(() async {
    await ref.read(loginControllerProvider).signOut();
    if (mounted) context.go('/login', extra: email);
  });

  Future<void> _resend(String email) => _perform(() async {
    final language = Localizations.localeOf(context).languageCode;
    await ref.read(verificationControllerProvider).resend(email, language);
    _message = (s) => s.authVerificationSent;
  });

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final user = ref.watch(authSessionProvider).asData?.value;
    final pendingEmail = ref.watch(supabaseAuthFlowProvider).pendingEmail;
    final email = user?.email ?? pendingEmail ?? '';
    final controller = ref.watch(verificationControllerProvider);
    final seconds = controller.secondsRemaining(email);
    if (seconds > 0 && _timer == null) {
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (controller.secondsRemaining(email) == 0) {
          timer.cancel();
          _timer = null;
        }
        if (mounted) setState(() {});
      });
    }
    return Scaffold(
      body: AppPage(
        children: [
          AppHeader(title: s.verifyEmail, back: false),
          AppCard(
            border: AppColors.gold,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(
                  Icons.mark_email_unread_outlined,
                  size: 36,
                  color: AppColors.gold,
                ),
                const SizedBox(height: 14),
                Text(
                  email,
                  textAlign: TextAlign.center,
                  style: AppTypography.heading(20),
                ),
                const SizedBox(height: 12),
                Text(
                  user == null && pendingEmail != null
                      ? s.authBrowserConfirmationHelp
                      : s.verifyHelp,
                  textAlign: TextAlign.center,
                ),
                if (pendingEmail != null)
                  _AuthMessage(s.authConfirmationInstructions),
                const SizedBox(height: 15),
                AppButton(
                  user == null
                      ? s.authContinueToLogin
                      : s.authCheckVerification,
                  onPressed: _busy
                      ? null
                      : user == null
                      ? () => _continueToLogin(email)
                      : () => _check(),
                ),
                TextButton(
                  onPressed: _busy || seconds > 0 ? null : () => _resend(email),
                  child: Text(
                    seconds > 0 ? s.authResendWait(seconds) : s.verifyAgain,
                  ),
                ),
                if (user != null)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _perform(
                            ref.read(loginControllerProvider).signOut,
                          ),
                    child: Text(s.signOut),
                  ),
                if (_busy) const AppLoadingIndicator(),
                if (_message != null) _AuthMessage(_message!(s)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class AuthLinkErrorScreen extends ConsumerWidget {
  const AuthLinkErrorScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => SplashScreen(
    errorMessage: context.strings.authInvalidLink,
    onRetry: () => ref.read(activeSupabaseAuthProvider)?.dismissLinkError(),
    retryLabel: context.strings.authContinue,
  );
}

class AuthErrorScreen extends ConsumerWidget {
  const AuthErrorScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      SplashScreen(onRetry: () => ref.invalidate(authSessionProvider));
}

class _AuthMessage extends StatelessWidget {
  const _AuthMessage(this.message, {this.isError = false});
  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Semantics(
      liveRegion: true,
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: isError
            ? TextStyle(color: Theme.of(context).colorScheme.error)
            : null,
      ),
    ),
  );
}

String _authError(AppLocalizations s, Object error) {
  if (error is AuthRetryableFetchException) return s.authNetwork;
  if (error is AuthException && error.statusCode == '429') {
    return s.authRateLimit;
  }
  final code = switch (error) {
    AuthException(:final code) => code,
    _ => null,
  };
  return switch (code) {
    'email-already-in-use' => s.authDuplicate,
    'invalid-email' => s.authInvalidEmail,
    'weak-password' => s.shortPassword,
    'weak_password' => s.authPasswordPolicy,
    'same_password' => s.authSamePassword,
    'email_address_invalid' => s.authInvalidEmail,
    'email_address_not_authorized' => s.authEmailDeliveryUnavailable,
    'over_email_send_rate_limit' ||
    'over_request_rate_limit' => s.authRateLimit,
    'session_not_found' ||
    'otp_expired' ||
    'session_expired' => s.authInvalidLink,
    'confirmation_required' || 'signup_disabled' => s.authUnavailable,
    'invalid_credentials' ||
    'invalid-credential' ||
    'invalid-login-credentials' ||
    'wrong-password' ||
    'user-not-found' ||
    'user-disabled' => s.authInvalidCredentials,
    'network-request-failed' => s.authNetwork,
    'too-many-requests' => s.authRateLimit,
    'operation-not-allowed' => s.authUnavailable,
    _ => s.authFailure,
  };
}
