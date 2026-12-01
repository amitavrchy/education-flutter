import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/env.dart';
import '../../core/network/api_client.dart';
import '../../core/network/network_providers.dart';

/// A signed-in device or browser of the account.
class ServerSession {
  const ServerSession({required this.id, required this.device, required this.ip, required this.lastUsed, required this.current, this.userAgent = ''});

  final String id;
  final String device;
  final String ip;
  final DateTime lastUsed;
  final bool current;
  final String userAgent;

  bool get isPhone => RegExp('android|iphone|dart|okhttp|shikkhaai', caseSensitive: false).hasMatch('$userAgent $device');
}

/// "Chrome · Windows" from a user-agent string.
String deviceLabel(String ua) {
  if (ua.isEmpty) return '—';
  if (RegExp('dart|okhttp|shikkhaai', caseSensitive: false).hasMatch(ua)) return 'ShikkhaAI অ্যাপ';
  String pick(List<(String, String)> rules, String fallback) {
    for (final (pattern, name) in rules) {
      if (RegExp(pattern, caseSensitive: false).hasMatch(ua)) return name;
    }
    return fallback;
  }

  final browser = pick([('edg/', 'Edge'), ('chrome/', 'Chrome'), ('firefox/', 'Firefox'), ('safari/', 'Safari'), ('curl', 'curl')], 'Browser');
  final os = pick([('windows', 'Windows'), ('android', 'Android'), ('iphone|ipad', 'iOS'), ('mac os', 'macOS'), ('linux', 'Linux')], '');
  return os.isEmpty ? browser : '$browser · $os';
}

/// The signed-in user's own account on the backend: password, two-step verification, sign-ins,
/// support tickets and feedback.
class RemoteAccount {
  RemoteAccount(this._api);

  final ApiClient _api;

  static Map<String, dynamic> _map(Object? d) => (d! as Map).cast<String, dynamic>();

  Future<bool> twoFactor() async => (await _api.get('/users/me', parse: _map)).data['twoFactor'] == true;

  Future<void> setTwoFactor(bool enabled) => _api.post('/auth/two-factor', body: {'enabled': enabled}, parse: (d) => d);

  Future<void> changePassword(String current, String next) => _api.sendNoContent('POST', '/auth/change-password', body: {'current': current, 'next': next});

  Future<List<ServerSession>> sessions() async {
    final res = await _api.get('/auth/sessions', parse: (d) => d);
    return [
      for (final s in res.data as List? ?? const [])
        ServerSession(
          id: (s as Map)['id'] as String,
          device: deviceLabel(s['userAgent'] as String? ?? ''),
          ip: s['ipAddress'] as String? ?? '',
          lastUsed: DateTime.tryParse(s['lastUsedAt'] as String? ?? '')?.toLocal() ?? DateTime.now(),
          current: s['current'] == true,
          userAgent: s['userAgent'] as String? ?? '',
        ),
    ];
  }

  Future<void> revokeSession(String id) => _api.sendNoContent('DELETE', '/auth/sessions/$id');

  /// Support ticket (help) or feedback (category `feedback`); the support team is notified.
  Future<void> openTicket(String category, String subject, String message) =>
      _api.post('/users/me/tickets', body: {'category': category, 'subject': subject, 'message': message}, parse: (d) => d);
}

/// Server account security in API mode; null with the mock.
final remoteAccountProvider = Provider<RemoteAccount?>((ref) => Env.useMockApi ? null : RemoteAccount(ref.watch(apiClientProvider)));

final serverSessionsProvider = FutureProvider<List<ServerSession>>((ref) async => await ref.watch(remoteAccountProvider)?.sessions() ?? const []);

final serverTwoFactorProvider = FutureProvider<bool>((ref) async => await ref.watch(remoteAccountProvider)?.twoFactor() ?? false);
