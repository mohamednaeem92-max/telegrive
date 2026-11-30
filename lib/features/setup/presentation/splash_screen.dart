import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/app_phase.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/config/app_config.dart';
import '../../../core/widgets/brand_mark.dart';
import '../../../infrastructure/storage/preferences.dart';
import '../../../infrastructure/telegram/api_credentials_store.dart';
import '../../../infrastructure/telegram/telegram_client.dart';
import '../../auth/presentation/auth_layout.dart';

class SplashScreen extends ConsumerWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final error = ref.watch(fatalErrorProvider);

    if (ref.watch(apiCredentialsProvider) == null) {
      return const _ApiCredentialsScreen();
    }

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const BrandMark(size: 56),
                const SizedBox(height: 32),
                if (error == null)
                  const SizedBox(
                    width: 120,
                    child: LinearProgressIndicator(minHeight: 4),
                  )
                else ...[
                  Text(
                    error,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                  const SizedBox(height: 20),
                  FilledButton.tonal(
                    onPressed: () {
                      final client = ref.read(telegramClientProvider);
                      client.fatalError.value = null;
                      client.start();
                    },
                    child: const Text('Try again'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The first thing a build without kept credentials shows: the API id and
/// hash from https://my.telegram.org, which belong to the app rather than
/// the account, and an email to start the email step of signing in with.
class _ApiCredentialsScreen extends ConsumerStatefulWidget {
  const _ApiCredentialsScreen();

  @override
  ConsumerState<_ApiCredentialsScreen> createState() =>
      _ApiCredentialsScreenState();
}

class _ApiCredentialsScreenState extends ConsumerState<_ApiCredentialsScreen> {
  late final TextEditingController _apiId;
  late final TextEditingController _apiHash;
  late final TextEditingController _email;
  bool _busy = false;
  String? _error;

  static final Uri _telegramApi = Uri.parse('https://my.telegram.org');

  @override
  void initState() {
    super.initState();
    final prefs = ref.read(preferencesProvider);
    _apiId = TextEditingController(
      text: (prefs.telegramApiId ?? AppConfig.telegramApiId) > 0
          ? '${prefs.telegramApiId ?? AppConfig.telegramApiId}'
          : '',
    );
    _apiHash = TextEditingController(
      text: prefs.telegramApiHash ?? AppConfig.telegramApiHash,
    );
    _email = TextEditingController(text: prefs.telegramLoginEmail ?? '');
  }

  @override
  void dispose() {
    _apiId.dispose();
    _apiHash.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final apiId = int.tryParse(_apiId.text.trim());
    final apiHash = _apiHash.text.trim();
    final email = _email.text.trim();
    if (apiId == null || apiId <= 0) {
      setState(() => _error = 'Enter the numeric API ID from my.telegram.org.');
      return;
    }
    if (apiHash.isEmpty) {
      setState(() => _error = 'Enter the API hash beside the API ID.');
      return;
    }
    if (email.isNotEmpty && (!email.contains('@') || !email.contains('.'))) {
      setState(() => _error = 'That email address doesn\'t look right.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(apiCredentialsProvider.notifier)
          .save(apiId: apiId, apiHash: apiHash, email: email);
      await ref.read(telegramClientProvider).start();
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not start Telegram: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Space.xxl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const BrandMark(size: 56),
                  const SizedBox(height: Space.xxl),
                  Text(
                    'Connect your Telegram API',
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: Space.s),
                  Text(
                    'Telegrive uses Telegram\'s API under your own app. Create '
                    'one at my.telegram.org (API development tools), then put '
                    'its API ID and API hash here. They stay on this device.',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: Space.l),
                  TextButton.icon(
                    onPressed: () => launchUrl(
                      _telegramApi,
                      mode: LaunchMode.externalApplication,
                    ),
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    label: const Text('Open my.telegram.org'),
                  ),
                  const SizedBox(height: Space.l),
                  TextField(
                    controller: _apiId,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.next,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'API ID',
                      hintText: '12345678',
                    ),
                  ),
                  const SizedBox(height: Space.l),
                  TextField(
                    controller: _apiHash,
                    textInputAction: TextInputAction.next,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: const InputDecoration(
                      labelText: 'API hash',
                      hintText: '0123456789abcdef0123456789abcdef',
                    ),
                  ),
                  const SizedBox(height: Space.l),
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.done,
                    autocorrect: false,
                    autofillHints: const [AutofillHints.email],
                    decoration: const InputDecoration(
                      labelText: 'Email (optional)',
                      hintText: 'you@example.com',
                      helperText: 'Used for Telegram\'s email sign-in step.',
                    ),
                    onSubmitted: (_) => _submit(),
                  ),
                  FormError(_error),
                  const SizedBox(height: Space.xxl),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _busy ? null : _submit,
                      child: _busy
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Continue'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
