import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/tokens.dart';
import '../../../infrastructure/storage/preferences.dart';
import '../../../infrastructure/telegram/telegram_exception.dart';
import '../../network/presentation/connection_notice.dart';
import '../data/auth_controller.dart';
import 'auth_layout.dart';

/// Telegram asked for the email address on this account instead of, or
/// before, its phone number.
class EmailScreen extends ConsumerStatefulWidget {
  const EmailScreen({super.key});

  @override
  ConsumerState<EmailScreen> createState() => _EmailScreenState();
}

class _EmailScreenState extends ConsumerState<EmailScreen> {
  late final TextEditingController _email;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _email = TextEditingController(
      text: ref.read(preferencesProvider).telegramLoginEmail ?? '',
    );
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  bool get _valid {
    final address = _email.text.trim();
    return address.contains('@') && address.contains('.');
  }

  Future<void> _submit() async {
    if (!_valid) {
      setState(
        () => _error = 'Enter the email address on your Telegram account.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(authControllerProvider.notifier)
          .submitEmailAddress(_email.text);
    } on TelegramException catch (e) {
      if (mounted) setState(() => _error = e.friendlyMessage);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AuthLayout(
      title: 'Sign in with your email',
      subtitle: const Text(
        'Telegram wants the email address on this account. It sends a code '
        'there, the same way it sends one to a phone.',
      ),
      primary: BusyButton(label: 'Send code', busy: _busy, onPressed: _submit),
      children: [
        TextField(
          controller: _email,
          autofocus: true,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.done,
          autocorrect: false,
          autofillHints: const [AutofillHints.email],
          style: theme.textTheme.bodyLarge?.copyWith(fontSize: 18),
          onSubmitted: (_) => _submit(),
          decoration: const InputDecoration(hintText: 'you@example.com'),
        ),
        FormError(_error),
        const SizedBox(height: Space.l),
        const ConnectionNotice(),
      ],
    );
  }
}
