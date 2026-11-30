import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:telegrive/infrastructure/storage/preferences.dart';
import 'package:telegrive/infrastructure/telegram/api_credentials_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'credentials are asked for until they are saved, then survive a restart',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      ProviderContainer container() => ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      );

      final first = container();
      addTearDown(first.dispose);
      expect(first.read(apiCredentialsProvider), isNull);

      await first
          .read(apiCredentialsProvider.notifier)
          .save(
            apiId: 123456,
            apiHash: '  abcdef  ',
            email: ' me@example.com ',
          );
      expect(first.read(apiCredentialsProvider)?.apiId, 123456);
      expect(first.read(apiCredentialsProvider)?.apiHash, 'abcdef');

      final next = container();
      addTearDown(next.dispose);
      final restored = next.read(apiCredentialsProvider);
      expect(restored?.apiId, 123456);
      expect(restored?.apiHash, 'abcdef');
      expect(
        next.read(preferencesProvider).telegramLoginEmail,
        'me@example.com',
      );
    },
  );

  test('a build without saved credentials has none to start with', () async {
    SharedPreferences.setMockInitialValues({
      'telegram_api_id': 0,
      'telegram_api_hash': '',
    });
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);
    expect(container.read(apiCredentialsProvider), isNull);
  });
}
