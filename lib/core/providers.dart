import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'models.dart';
import 'network/api_client.dart';
import 'settings.dart';

/// 单例 API 客户端：随服务器地址或登录态变化自动重建。
final apiProvider = Provider<ApiClient>((ref) {
  final s = ref.watch(settingsProvider);
  return ApiClient(
    serverUrl: s.serverUrl,
    token: s.token,
    onUnauthorized: () {
      ref.read(settingsProvider.notifier).clearToken();
    },
  );
});

class MeController extends AsyncNotifier<MeData> {
  @override
  Future<MeData> build() async {
    final token = ref.watch(settingsProvider.select((s) => s.token));
    if (token.isEmpty) {
      throw ApiException('登录已失效', status: 401);
    }
    final api = ref.watch(apiProvider);
    final res = await api.get('/api/auth/me');
    return MeData.fromJson(res);
  }

  Future<void> refresh() async {
    final token = ref.read(settingsProvider).token;
    if (token.isEmpty) return;
    state = await AsyncValue.guard(() async {
      final api = ref.read(apiProvider);
      final res = await api.get('/api/auth/me');
      return MeData.fromJson(res);
    });
  }
}

final meProvider = AsyncNotifierProvider<MeController, MeData>(MeController.new);

class WxAccountsController extends AsyncNotifier<WxAccountsData> {
  @override
  Future<WxAccountsData> build() async {
    final token = ref.watch(settingsProvider.select((s) => s.token));
    if (token.isEmpty) throw ApiException('登录已失效', status: 401);
    final api = ref.watch(apiProvider);
    final res = await api.get('/api/accounts');
    return WxAccountsData.fromJson(res);
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(() async {
      final res = await ref.read(apiProvider).get('/api/accounts');
      return WxAccountsData.fromJson(res);
    });
  }

  void removeLocal(int id) {
    final cur = state.value;
    if (cur == null) return;
    state = AsyncData(
      WxAccountsData(
        accounts: cur.accounts.where((a) => a.id != id).toList(),
        videos: cur.videos,
        today: cur.today,
        week: cur.week,
        month: cur.month,
        year: cur.year,
      ),
    );
  }

  void replaceAccount(WxAccount account) => updateLocal(account);

  void updateLocal(WxAccount account) {
    final cur = state.value;
    if (cur == null) return;
    state = AsyncData(
      WxAccountsData(
        accounts: cur.accounts.map((a) => a.id == account.id ? account : a).toList(),
        videos: cur.videos,
        today: cur.today,
        week: cur.week,
        month: cur.month,
        year: cur.year,
      ),
    );
  }
}

final wxAccountsProvider = AsyncNotifierProvider<WxAccountsController, WxAccountsData>(WxAccountsController.new);

class CloudsController extends AsyncNotifier<CloudsData> {
  @override
  Future<CloudsData> build() async {
    final token = ref.watch(settingsProvider.select((s) => s.token));
    if (token.isEmpty) throw ApiException('登录已失效', status: 401);
    final api = ref.watch(apiProvider);
    final res = await api.get('/api/clouds');
    return CloudsData.fromJson(res);
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(() async {
      final res = await ref.read(apiProvider).get('/api/clouds');
      return CloudsData.fromJson(res);
    });
  }

  void replaceAccount(CloudAccount account) {
    final cur = state.value;
    if (cur == null) return;
    state = AsyncData(CloudsData(
      accounts: cur.accounts.map((x) => x.id == account.id ? account : x).toList(),
      plugins: cur.plugins,
      quota: cur.quota,
      addEnabled: cur.addEnabled,
      drives: cur.drives,
      files: cur.files,
      expired: cur.expired,
      resolveToday: cur.resolveToday,
    ));
  }
}

final cloudsProvider = AsyncNotifierProvider<CloudsController, CloudsData>(CloudsController.new);

class SharesController extends AsyncNotifier<SharesData> {
  @override
  Future<SharesData> build() async {
    final token = ref.watch(settingsProvider.select((s) => s.token));
    if (token.isEmpty) throw ApiException('登录已失效', status: 401);
    final api = ref.watch(apiProvider);
    final res = await api.get('/api/shares');
    return SharesData.fromJson(res);
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(() async {
      final res = await ref.read(apiProvider).get('/api/shares');
      return SharesData.fromJson(res);
    });
  }
}

final sharesProvider = AsyncNotifierProvider<SharesController, SharesData>(SharesController.new);

/// 登录注册接口返回值。
Future<Map<String, dynamic>> authLogin(WidgetRef ref, String email, String password) async {
  final api = ref.read(apiProvider);
  return api.post('/api/auth/login', {'email': email.trim(), 'password': password});
}

Future<Map<String, dynamic>> authRegister(WidgetRef ref, {required String email, required String password, String nickname = ''}) async {
  final api = ref.read(apiProvider);
  return api.post('/api/auth/register', {'email': email.trim(), 'password': password, 'nickname': nickname.trim()});
}
