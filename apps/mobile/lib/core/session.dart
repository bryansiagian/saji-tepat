import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'api.dart';
import 'models.dart';

class SessionState {
  final bool ready;
  final User? user;
  final Store? store;
  final List<Menu> menus;
  const SessionState({this.ready = false, this.user, this.store, this.menus = const []});
  bool get loggedIn => user != null;
  List<Menu> get activeMenus => menus.where((m) => m.active).toList();
  SessionState copyWith({bool? ready, User? user, Store? store, List<Menu>? menus, bool clear = false}) => SessionState(
        ready: ready ?? this.ready,
        user: clear ? null : (user ?? this.user),
        store: clear ? null : (store ?? this.store),
        menus: clear ? const [] : (menus ?? this.menus),
      );
}

class Session extends StateNotifier<SessionState> {
  Session() : super(const SessionState()) {
    Api.I.onUnauthorized = () {
      Api.I.setToken(null);
      state = state.copyWith(clear: true, ready: true);
    };
  }

  Future<void> bootstrap() async {
    await Api.I.init();
    if (Api.I.hasToken) {
      try {
        final me = await Api.I.get('/api/v1/me');
        state = state.copyWith(user: User.fromJson(me['user']), store: Store.fromJson(me['store']));
        await loadMenus();
      } catch (_) {
        await Api.I.setToken(null);
        state = state.copyWith(clear: true);
      }
    }
    state = state.copyWith(ready: true);
  }

  Future<void> _apply(Map<String, dynamic> r) async {
    await Api.I.setToken(r['token']);
    state = state.copyWith(user: User.fromJson(r['user']), store: Store.fromJson(r['store']), ready: true);
    await loadMenus();
  }

  Future<void> login(String email, String password) async =>
      _apply(await Api.I.post('/api/v1/auth/login', {'email': email, 'password': password}));

  Future<void> register(String name, String email, String password, String storeName) async => _apply(await Api.I.post(
      '/api/v1/auth/register', {'name': name, 'email': email, 'password': password, 'store_name': storeName, 'timezone': 'Asia/Jakarta'}));

  Future<void> loadMenus() async {
    final r = await Api.I.get('/api/v1/menus');
    state = state.copyWith(menus: (r['menus'] as List).map((e) => Menu.fromJson(e)).toList());
  }

  Future<void> updateStore(Map<String, dynamic> patch) async {
    final r = await Api.I.patch('/api/v1/store', patch);
    state = state.copyWith(store: Store.fromJson(r));
  }

  Future<void> logout() async {
    try {
      await Api.I.post('/api/v1/auth/logout');
    } catch (_) {}
    await Api.I.setToken(null);
    state = state.copyWith(clear: true, ready: true);
  }
}

final sessionProvider = StateNotifierProvider<Session, SessionState>((ref) => Session());
