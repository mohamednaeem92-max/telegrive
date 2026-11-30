import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:handy_tdlib/api.dart' as td;

import '../../../infrastructure/telegram/telegram_client.dart';
import '../../../infrastructure/telegram/telegram_exception.dart';
import '../data/auth_controller.dart';
import 'auth_layout.dart';

/// The code Telegram sent to the account's email address.
class EmailCodeScreen extends ConsumerStatefulWidget {
  const EmailCodeScreen({super.key});

  @override
  ConsumerState<EmailCodeScreen> createState() => _EmailCodeScreenState();
}

class _EmailCodeScreenState extends ConsumerState<EmailCodeScreen> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;
  Timer? _ticker;
  int _resendIn = 0;

  @override
  void dispose() {
    _ticker?.cancel();
    _code.dispose();
    super.dispose();
  }

  void _startCountdown() {
    _ticker?.cancel();
    setState(() => _resendIn = 30);
    _ticker = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return timer.cancel();
      setState(() => _resendIn--);
      if (_resendIn <= 0) timer.cancel();
    });
  }

  Future<void> _submit() async {
    final code = _code.text.trim();
    if (code.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).submitEmailCode(code);
    } on TelegramException catch (e) {
      if (mounted) {
        setState(() => _error = e.friendlyMessage);
        _code.clear();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    try {
      await ref.read(authControllerProvider.notifier).resendEmailCode();
      _startCountdown();
    } on TelegramException catch (e) {
      if (mounted) setState(() => _error = e.friendlyMessage);
    }
  }

  Future<void> _changeEmail() async {
    try {
      await ref.read(authControllerProvider.notifier).resetEmailAddress();
    } on TelegramException catch (e) {
      if (mounted) setState(() => _error = e.friendlyMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = ref.watch(authStateProvider).value;
    final info = state is td.AuthorizationStateWaitEmailCode
        ? state.codeInfo
        : null;
    final length = info?.length ?? 0;
    final canReset =
        state is td.AuthorizationStateWaitEmailCode &&
        state.emailAddressResetState is td.EmailAddressResetStateAvailable;

    return AuthLayout(
      title: 'Enter the email code',
      subtitle: Text(
        info == null
            ? ''
            : 'We sent a code to ${info.emailAddressPattern}. Check that inbox, '
                  'and the spam folder if it isn\'t there.',
      ),
      primary: BusyButton(label: 'Continue', busy: _busy, onPressed: _submit),
      secondary: canReset
          ? TextButton(
              onPressed: _changeEmail,
              child: const Text('Use a different email'),
            )
          : null,
      children: [
        TextField(
          controller: _code,
          autofocus: true,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          autofillHints: const [AutofillHints.oneTimeCode],
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            if (length > 0) LengthLimitingTextInputFormatter(length),
          ],
          style: theme.textTheme.headlineMedium?.copyWith(
            letterSpacing: 10,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
          decoration: InputDecoration(
            hintText: length > 0 ? '•' * length : 'Code',
            hintStyle: theme.textTheme.headlineMedium?.copyWith(
              letterSpacing: 10,
              color: theme.colorScheme.outlineVariant,
            ),
          ),
          onChanged: (value) {
            if (length > 0 && value.length == length) _submit();
          },
          onSubmitted: (_) => _submit(),
        ),
        FormError(_error),
        const SizedBox(height: 12),
        Center(
          child: TextButton(
            onPressed: _resendIn > 0 ? null : _resend,
            child: Text(
              _resendIn > 0
                  ? 'Send another code in 0:${_resendIn.toString().padLeft(2, '0')}'
                  : 'Didn\'t get it? Send another code',
            ),
          ),
        ),
      ],
    );
  }
}
