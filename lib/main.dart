import 'dart:convert';
import 'dart:developer';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_appauth/flutter_appauth.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const KeycloakDemoApp());
}

class KeycloakDemoApp extends StatelessWidget {
  const KeycloakDemoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Keycloak Flutter',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0E7C7B)),
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(),
        ),
      ),
      home: const LoginPage(),
    );
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  static const _appAuth = FlutterAppAuth();
  static const _storage = FlutterSecureStorage();
  static const _redirectUrl =
      'dev.badungkab.integration-keycloak:/oauthredirect';
  static const _scopes = <String>['openid', 'profile', 'email'];
  static const _accessTokenKey = 'access_token';
  static const _refreshTokenKey = 'refresh_token';
  static const _idTokenKey = 'id_token';
  static const _tokenTypeKey = 'token_type';
  static const _expiresAtKey = 'expires_at';
  static const _keycloakUrlKey = 'keycloak_url';
  static const _realmKey = 'realm';
  static const _clientIdKey = 'client_id';

  final TextEditingController _keycloakUrlController = TextEditingController(
    text: 'https://iam.badungkab.dev',
  );
  final _realmController = TextEditingController(text: 'badung-apps');
  final _clientIdController = TextEditingController(text: 'flutter-app');

  TokenResponse? _token;
  String? _message;
  Map<String, dynamic>? _userInfo;
  bool _loading = false;

  bool get _isLoggedIn => _token?.accessToken != null;

  String get _keycloakUrl =>
      _keycloakUrlController.text.trim().replaceFirst(RegExp(r'/$'), '');

  String get _realm => _realmController.text.trim();

  String get _clientId => _clientIdController.text.trim();

  String get _discoveryUrl =>
      '$_keycloakUrl/realms/$_realm/.well-known/openid-configuration';

  String get _userInfoUrl =>
      '$_keycloakUrl/realms/$_realm/protocol/openid-connect/userinfo';

  bool get _allowInsecureConnections =>
      Uri.parse(_keycloakUrl).scheme == 'http';

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  @override
  void dispose() {
    _keycloakUrlController.dispose();
    _realmController.dispose();
    _clientIdController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_keycloakUrl.isEmpty || _realm.isEmpty || _clientId.isEmpty) {
      setState(() => _message = 'Isi Keycloak URL, realm, dan client ID dulu.');
      return;
    }

    setState(() {
      _loading = true;
      _message = null;
    });

    try {
      final result = await _appAuth.authorizeAndExchangeCode(
        AuthorizationTokenRequest(
          _clientId,
          _redirectUrl,
          discoveryUrl: _discoveryUrl,
          scopes: _scopes,
          allowInsecureConnections: _allowInsecureConnections,
        ),
      );

      log(result.accessToken ?? 'Tidak ada access token');
      final storageReady = await _saveSession(result);
      final userInfo = await _fetchUserInfo(result.accessToken);

      setState(() {
        _token = result;
        _userInfo = userInfo;
        _message = storageReady
            ? _sessionMessage('Login berhasil.', userInfo)
            : 'Login berhasil, tapi secure storage belum siap. Stop app lalu flutter run ulang.';
      });
    } catch (error) {
      setState(() => _message = 'Login gagal: $error');
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _logout() async {
    setState(() {
      _loading = true;
      _message = null;
    });

    try {
      final idToken = _token?.idToken;
      if (idToken != null) {
        await _appAuth.endSession(
          EndSessionRequest(
            idTokenHint: idToken,
            postLogoutRedirectUrl: _redirectUrl,
            discoveryUrl: _discoveryUrl,
            allowInsecureConnections: _allowInsecureConnections,
          ),
        );
      }

      await _clearSession();

      setState(() {
        _token = null;
        _userInfo = null;
        _message = 'Logout berhasil.';
      });
    } catch (error) {
      await _clearSession();

      setState(() {
        _token = null;
        _userInfo = null;
        _message = 'Token lokal dihapus, tapi logout browser gagal: $error';
      });
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _restoreSession() async {
    setState(() {
      _loading = true;
      _message = 'Mengecek session tersimpan...';
    });

    try {
      final savedKeycloakUrl = await _storage.read(key: _keycloakUrlKey);
      final savedRealm = await _storage.read(key: _realmKey);
      final savedClientId = await _storage.read(key: _clientIdKey);
      final savedAccessToken = await _storage.read(key: _accessTokenKey);
      final savedRefreshToken = await _storage.read(key: _refreshTokenKey);
      final savedIdToken = await _storage.read(key: _idTokenKey);
      final savedTokenType = await _storage.read(key: _tokenTypeKey);
      final savedExpiresAt = await _storage.read(key: _expiresAtKey);

      if (savedKeycloakUrl != null && savedKeycloakUrl.isNotEmpty) {
        _keycloakUrlController.text = savedKeycloakUrl;
      }
      if (savedRealm != null && savedRealm.isNotEmpty) {
        _realmController.text = savedRealm;
      }
      if (savedClientId != null && savedClientId.isNotEmpty) {
        _clientIdController.text = savedClientId;
      }

      if (savedAccessToken == null || savedAccessToken.isEmpty) {
        setState(() {
          _message = null;
          _loading = false;
        });
        return;
      }

      final expiresAt = savedExpiresAt == null
          ? null
          : DateTime.tryParse(savedExpiresAt);

      var restoredToken = TokenResponse(
        savedAccessToken,
        savedRefreshToken,
        expiresAt,
        savedIdToken,
        savedTokenType,
        _scopes,
        null,
      );

      final shouldRefresh =
          expiresAt == null ||
          DateTime.now().isAfter(
            expiresAt.subtract(const Duration(minutes: 1)),
          );

      if (shouldRefresh && savedRefreshToken != null) {
        restoredToken = await _refreshSession(savedRefreshToken);
        await _saveSession(restoredToken);
      } else if (shouldRefresh) {
        await _clearSession();
        setState(() {
          _token = null;
          _message = 'Session tersimpan sudah expired. Silakan login lagi.';
          _loading = false;
        });
        return;
      }

      final userInfo = await _fetchUserInfo(restoredToken.accessToken);

      setState(() {
        _token = restoredToken;
        _userInfo = userInfo;
        _message = _sessionMessage(
          shouldRefresh
              ? 'Session tersimpan berhasil direfresh.'
              : 'Session tersimpan masih valid.',
          userInfo,
        );
        _loading = false;
      });
    } catch (error) {
      await _clearSession();
      if (!mounted) {
        return;
      }

      setState(() {
        _token = null;
        _userInfo = null;
        _message = _isMissingStoragePlugin(error)
            ? 'Secure storage belum siap. Stop app lalu jalankan flutter run ulang.'
            : 'Session tersimpan tidak valid. Silakan login lagi.';
        _loading = false;
      });
    }
  }

  Future<TokenResponse> _refreshSession(String refreshToken) {
    return _appAuth.token(
      TokenRequest(
        _clientId,
        _redirectUrl,
        discoveryUrl: _discoveryUrl,
        scopes: _scopes,
        refreshToken: refreshToken,
        allowInsecureConnections: _allowInsecureConnections,
      ),
    );
  }

  Future<Map<String, dynamic>?> _fetchUserInfo(String? accessToken) async {
    if (accessToken == null || accessToken.isEmpty) {
      return null;
    }

    final client = HttpClient();
    try {
      final request = await client.getUrl(Uri.parse(_userInfoUrl));
      request.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer $accessToken',
      );
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');

      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException(
          'UserInfo gagal (${response.statusCode}): $body',
          uri: Uri.parse(_userInfoUrl),
        );
      }

      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }

      return null;
    } catch (error) {
      return {'error': error.toString()};
    } finally {
      client.close();
    }
  }

  String _sessionMessage(String prefix, Map<String, dynamic>? userInfo) {
    if (userInfo == null) {
      return '$prefix UserInfo kosong.';
    }
    if (userInfo.containsKey('error')) {
      return '$prefix Tapi UserInfo gagal diambil.';
    }
    return '$prefix UserInfo berhasil diambil.';
  }

  Future<bool> _saveSession(TokenResponse token) async {
    try {
      await Future.wait([
        _storage.write(key: _keycloakUrlKey, value: _keycloakUrl),
        _storage.write(key: _realmKey, value: _realm),
        _storage.write(key: _clientIdKey, value: _clientId),
        _storage.write(key: _accessTokenKey, value: token.accessToken),
        _storage.write(key: _refreshTokenKey, value: token.refreshToken),
        _storage.write(key: _idTokenKey, value: token.idToken),
        _storage.write(key: _tokenTypeKey, value: token.tokenType),
        _storage.write(
          key: _expiresAtKey,
          value: token.accessTokenExpirationDateTime?.toIso8601String(),
        ),
      ]);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _clearSession() async {
    try {
      await Future.wait([
        _storage.delete(key: _accessTokenKey),
        _storage.delete(key: _refreshTokenKey),
        _storage.delete(key: _idTokenKey),
        _storage.delete(key: _tokenTypeKey),
        _storage.delete(key: _expiresAtKey),
      ]);
    } catch (_) {}
  }

  bool _isMissingStoragePlugin(Object error) {
    return error.toString().contains('MissingPluginException') &&
        error.toString().contains('flutter_secure_storage');
  }

  String _shortToken(String? value) {
    if (value == null || value.isEmpty) {
      return '-';
    }

    return value.length <= 28
        ? value
        : '${value.substring(0, 14)}...${value.substring(value.length - 10)}';
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Keycloak Login'),
        backgroundColor: colorScheme.inversePrimary,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              controller: _keycloakUrlController,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(labelText: 'Keycloak URL'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _realmController,
              decoration: const InputDecoration(labelText: 'Realm'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _clientIdController,
              decoration: const InputDecoration(labelText: 'Client ID'),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _loading ? null : (_isLoggedIn ? _logout : _login),
              icon: Icon(_isLoggedIn ? Icons.logout : Icons.login),
              label: Text(_isLoggedIn ? 'Logout' : 'Login'),
            ),
            const SizedBox(height: 16),
            SelectableText('Redirect URI: $_redirectUrl'),
            const SizedBox(height: 8),
            SelectableText('Discovery URL: $_discoveryUrl'),
            const SizedBox(height: 8),
            SelectableText('UserInfo URL: $_userInfoUrl'),
            if (_loading) ...[
              const SizedBox(height: 16),
              const LinearProgressIndicator(),
            ],
            if (_message != null) ...[
              const SizedBox(height: 16),
              Text(
                _message!,
                style: TextStyle(
                  color: _message!.contains('gagal')
                      ? Colors.red
                      : Colors.green,
                ),
              ),
            ],
            const SizedBox(height: 24),
            Text('Session', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            _TokenRow(
              label: 'Status',
              value: _isLoggedIn ? 'Logged in' : 'Guest',
            ),
            _TokenRow(
              label: 'Access token',
              value: _shortToken(_token?.accessToken),
            ),
            _TokenRow(label: 'ID token', value: _shortToken(_token?.idToken)),
            _TokenRow(
              label: 'Expires',
              value:
                  _token?.accessTokenExpirationDateTime?.toLocal().toString() ??
                  '-',
            ),
            const SizedBox(height: 24),
            Text('UserInfo', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            if (_userInfo == null)
              const Text('-')
            else
              SelectableText(
                const JsonEncoder.withIndent('  ').convert(_userInfo),
              ),
          ],
        ),
      ),
    );
  }
}

class _TokenRow extends StatelessWidget {
  const _TokenRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(child: SelectableText(value)),
        ],
      ),
    );
  }
}
