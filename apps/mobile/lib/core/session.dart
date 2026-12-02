import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'api.dart';
import 'models.dart';

class SessionState {
  final bool ready;
  final User? user;
  final Store? store;
  final List<Menu> menus;
  final List<MenuCategory> categories;
  const SessionState({this.ready = false, this.user, this.store, this.menus = const [], this.categories = const []});
  bool get loggedIn => user != null;
  List<Menu> get activeMenus => menus.where((m) => m.active).toList();
  String? menuPhoto(String menuId) {
    for (final m in menus) {
      if (m.id == menuId) return m.photoUrl;
    }
    return null;
  }
  SessionState copyWith({bool? ready, User? user, Store? store, List<Menu>? menus, List<MenuCategory>? categories, bool clear = false}) => SessionState(
        ready: ready ?? this.ready,
        user: clear ? null : (user ?? this.user),
        store: clear ? null : (store ?? this.store),
        menus: clear ? const [] : (menus ?? this.menus),
        categories: clear ? const [] : (categories ?? this.categories),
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

  /// Minta kode OTP pendaftaran ke email. Mengembalikan jeda (detik) sebelum boleh kirim ulang.
  Future<int> requestRegisterOtp(String email) async {
    final r = await Api.I.post('/api/v1/auth/register/otp', {'email': email});
    return (r['resend_after_seconds'] as num?)?.toInt() ?? 60;
  }

  Future<void> register(String name, String email, String password, String storeName, String otp) async => _apply(await Api.I.post(
      '/api/v1/auth/register', {'name': name, 'email': email, 'password': password, 'store_name': storeName, 'otp': otp, 'timezone': 'Asia/Jakarta'}));

  /// Lupa kata sandi: kirim kode OTP ke email terdaftar. Mengembalikan jeda (detik) sebelum boleh kirim ulang.
  Future<int> requestResetOtp(String email) async {
    final r = await Api.I.post('/api/v1/auth/password/forgot', {'email': email});
    return (r['resend_after_seconds'] as num?)?.toInt() ?? 60;
  }

  /// Cek kode OTP reset (tanpa memakainya) sebelum pengguna mengisi kata sandi baru.
  Future<void> verifyResetOtp(String email, String otp) async =>
      Api.I.post('/api/v1/auth/password/forgot/verify', {'email': email, 'otp': otp});

  /// Ganti kata sandi memakai kode OTP. Tidak langsung masuk: pengguna masuk ulang di halaman Masuk.
  Future<void> resetPassword(String email, String otp, String newPassword) async =>
      Api.I.post('/api/v1/auth/password/reset', {'email': email, 'otp': otp, 'new_password': newPassword});

  Future<void> loginWithGoogle(String idToken, {String storeName = ''}) async => _apply(await Api.I.post(
      '/api/v1/auth/google', {'id_token': idToken, 'store_name': storeName, 'timezone': 'Asia/Jakarta'}));

  Future<void> linkGoogle(String idToken) async {
    final r = await Api.I.post('/api/v1/auth/google/link', {'id_token': idToken});
    state = state.copyWith(user: User.fromJson(r));
  }

  Future<void> refreshMe() async {
    final me = await Api.I.get('/api/v1/me');
    state = state.copyWith(user: User.fromJson(me['user']), store: Store.fromJson(me['store']));
  }

  Future<void> loadMenus() async {
    final res = await Future.wait([Api.I.get('/api/v1/menus'), Api.I.get('/api/v1/menu-categories')]);
    state = state.copyWith(
      menus: (res[0]['menus'] as List).map((e) => Menu.fromJson(e)).toList(),
      categories: (res[1]['categories'] as List).map((e) => MenuCategory.fromJson(e)).toList(),
    );
  }

  /// Perbarui data toko di sesi (mis. setelah foto profil diganti).
  void setStore(Store s) => state = state.copyWith(store: s);

  Future<void> updateMe(Map<String, dynamic> patch) async {
    final r = await Api.I.patch('/api/v1/me', patch);
    state = state.copyWith(user: User.fromJson(r));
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
