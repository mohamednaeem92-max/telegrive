import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/api_credentials.dart';
import '../storage/preferences.dart';

/// The API credentials this device saved, or null until they are entered.
///
/// A build's own credentials (`TELEGRAM_API_ID` and `TELEGRAM_API_HASH`, or
/// the git-ignored telegram_api.dart) are not used until the person confirms
/// them on the first screen, so every build lets them put in their own.
class ApiCredentialsController extends Notifier<ApiCredentials?> {
  @override
  ApiCredentials? build() {
    final prefs = ref.watch(preferencesProvider);
    final credentials = ApiCredentials(
      apiId: prefs.telegramApiId ?? 0,
      apiHash: prefs.telegramApiHash ?? '',
    );
    return credentials.isValid ? credentials : null;
  }

  /// Keeps [apiId] and [apiHash] for the next start, and [email] for the
  /// email step of signing in when it has one.
  Future<void> save({
    required int apiId,
    required String apiHash,
    String? email,
  }) async {
    final credentials = ApiCredentials(apiId: apiId, apiHash: apiHash.trim());
    if (!credentials.isValid) {
      throw ArgumentError('The API id and hash are both needed.');
    }
    final prefs = ref.read(preferencesProvider);
    await prefs.setTelegramApi(credentials.apiId, credentials.apiHash);
    final address = email?.trim() ?? '';
    if (address.isNotEmpty) await prefs.setTelegramLoginEmail(address);
    state = credentials;
  }
}

final apiCredentialsProvider =
    NotifierProvider<ApiCredentialsController, ApiCredentials?>(
      ApiCredentialsController.new,
    );
