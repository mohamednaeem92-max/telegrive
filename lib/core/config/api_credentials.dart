import 'package:flutter/foundation.dart';

/// The Telegram API credentials a build or the person using it supplies.
///
/// They belong to the app, not the account: TDLib sends them with every
/// request, and Telegram shows the API's name in the account's Devices list.
@immutable
class ApiCredentials {
  const ApiCredentials({required this.apiId, required this.apiHash});

  /// `api_id` from https://my.telegram.org → API development tools.
  final int apiId;

  /// `api_hash` beside the id.
  final String apiHash;

  bool get isValid => apiId > 0 && apiHash.trim().isNotEmpty;
}
