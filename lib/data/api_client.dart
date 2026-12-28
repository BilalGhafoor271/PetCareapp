import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The Petlee API on our own server (server/api): logins, the app's tables, database functions,
/// photos, live chat and Ask Petlee. Only what the app uses, with the same shapes the code used
/// with Supabase (`from(..).select().eq(..)`, `rpc(..)`, `storage.from(..)`), so callers read the same.
///
/// The sign-in is kept on the phone (shared preferences) and refreshed by itself: the access token
/// lasts an hour and is renewed a minute before it ends, or when the server says it ended.
class PetleeApi {
  PetleeApi._(this.base, this._prefs) : _session = ApiSession.read(_prefs.getString(_key));

  /// e.g. https://api.example.com
  final Uri base;
  final SharedPreferences _prefs;
  ApiSession? _session;
  static const _key = 'pp:api-session';

  final HttpClient _http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 15)
    ..idleTimeout = const Duration(seconds: 30);

  static Future<PetleeApi> open(String baseUrl) async {
    final uri = Uri.parse(baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl);
    if (!uri.hasScheme || uri.host.isEmpty) throw ArgumentError('API_URL is not set');
    return PetleeApi._(uri, await SharedPreferences.getInstance());
  }

  ApiUser? get currentUser => _session?.user;
  ApiSession? get session => _session;

  final _events = StreamController<AuthEvent>.broadcast();

  /// Signed in, signed out (by the person, or because the server ended the login), token renewed.
  Stream<AuthEvent> get authEvents => _events.stream;

  // ---------------------------------------------------------------- logins

  Future<void> signUp({required String email, required String password, String? name}) async =>
      _signedIn(await _post('/auth/signup', {'email': email, 'password': password, 'name': ?name}, auth: false));

  Future<void> signIn({required String email, required String password}) async =>
      _signedIn(await _post('/auth/login', {'email': email, 'password': password}, auth: false));

  /// Ends the login on the server too, unless [local] (only forget it on this phone).
  Future<void> signOut({bool local = false}) async {
    final s = _session;
    if (s != null && !local) {
      try {
        await _post('/auth/logout', {'refresh_token': s.refreshToken}, auth: false).timeout(const Duration(seconds: 10));
      } catch (e) {
        debugPrint('Api: sign out on the server failed: $e'); // forgotten on the phone anyway
      }
    }
    await _setSession(null);
    _events.add(const AuthEvent(AuthEventType.signedOut, byUser: true));
  }

  Future<void> updatePassword(String password) => _post('/auth/password', {'password': password});

  /// Forgot password: the server emails a link to a page where a new password is chosen. The
  /// answer is the same whether or not the email has an account.
  Future<void> sendResetLink(String email) => _post('/auth/recover', {'email': email}, auth: false);

  /// Renews the access token now (null: the login has ended).
  Future<String?> refreshSession() => _refresh();

  Future<Map<String, dynamic>> _signedIn(Object? json) async {
    final j = (json as Map).cast<String, dynamic>();
    await _setSession(ApiSession.fromJson(j));
    _events.add(const AuthEvent(AuthEventType.signedIn));
    return j;
  }

  Future<void> _setSession(ApiSession? s) async {
    _session = s;
    if (s == null) {
      await _prefs.remove(_key);
    } else {
      await _prefs.setString(_key, jsonEncode(s.toJson()));
    }
  }

  Future<String?>? _refreshing;
  Future<String?> _refresh() => _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);

  Future<String?> _doRefresh() async {
    final s = _session;
    if (s == null) return null;
    final r = await _request('POST', '/auth/refresh', json: {'refresh_token': s.refreshToken});
    if (r.status == 200) {
      await _setSession(ApiSession.fromJson((r.json as Map).cast<String, dynamic>()));
      _events.add(const AuthEvent(AuthEventType.tokenRefreshed));
      return _session!.accessToken;
    }
    if (r.status == 401 || r.status == 403) {
      // the server ended this login (expired, used elsewhere, account blocked or deleted)
      await _setSession(null);
      _events.add(const AuthEvent(AuthEventType.signedOut, byUser: false));
      return null;
    }
    throw HttpException('Could not renew the login (${r.status})');
  }

  /// A valid access token, renewed if it ends within a minute; null when signed out.
  Future<String?> _token() async {
    final s = _session;
    if (s == null) return null;
    if (s.expiresAt - 60 > DateTime.now().millisecondsSinceEpoch ~/ 1000) return s.accessToken;
    return _refresh();
  }

  // ---------------------------------------------------------------- data

  /// One of the app's tables (Row Level Security on the server decides the rows).
  DbTable from(String table) => DbTable._(this, table);

  /// A database function; returns its JSON result (a list for functions that return rows).
  Future<dynamic> rpc(String fn, {Map<String, dynamic>? params}) => _post('/rpc/$fn', params ?? const {});

  ApiStorage get storage => ApiStorage._(this);

  /// Ask Petlee's answer, streamed: one JSON object per line. Throws [ApiError] with the HTTP status.
  Future<Stream<List<int>>> askPetlee(Map<String, dynamic> body) async {
    final res = await _open('POST', '/ai/ask-petlee', json: body, token: await _needToken());
    if (res.statusCode != 200) {
      final r = await _ApiResponse.read(res);
      throw r.error(auth: false);
    }
    return res;
  }

  /// Live changes to chat messages the person can see (see [LiveFeed]).
  LiveFeed liveMessages(void Function(String event, Map<String, dynamic> record) onChange) => LiveFeed._(this, onChange)..start();

  // ---------------------------------------------------------------- HTTP

  Future<String> _needToken() async {
    final t = await _token();
    if (t == null) throw const ApiError(401, 'signin', 'Please log in again.');
    return t;
  }

  Future<Object?> _post(String path, Object? body, {bool auth = true}) async {
    var token = auth ? await _token() : null;
    if (auth && token == null && _requiresLogin(path)) throw const ApiError(401, 'signin', 'Please log in again.');
    var r = await _request('POST', path, json: body, token: token);
    if (r.status == 401 && token != null && (r.code == 'jwt_expired' || r.code == 'bad_jwt')) {
      token = await _refresh();
      if (token == null) throw const ApiError(401, 'signin', 'Please log in again.');
      r = await _request('POST', path, json: body, token: token);
    }
    if (r.status >= 400) throw r.error(auth: path.startsWith('/auth/'));
    return r.json;
  }

  // functions anyone may call (signing in, checking a username) work signed out too
  static bool _requiresLogin(String path) => path == '/auth/password';

  Uri _url(String path, [String? query]) => base.replace(path: '${base.path}$path', query: query);

  Future<HttpClientResponse> _open(String method, String path, {Object? json, List<int>? bytes, String? contentType, String? token}) async {
    final req = await _http.openUrl(method, _url(path));
    req.headers.set(HttpHeaders.acceptHeader, 'application/json');
    if (token != null) req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    if (json != null) {
      final data = utf8.encode(jsonEncode(json, toEncodable: _enc));
      req.headers.contentType = ContentType.json;
      req.contentLength = data.length;
      req.add(data);
    } else if (bytes != null) {
      req.headers.set(HttpHeaders.contentTypeHeader, contentType ?? 'application/octet-stream');
      req.contentLength = bytes.length;
      req.add(bytes);
    }
    return req.close();
  }

  Future<_ApiResponse> _request(String method, String path, {Object? json, List<int>? bytes, String? contentType, String? token}) async =>
      _ApiResponse.read(await _open(method, path, json: json, bytes: bytes, contentType: contentType, token: token));

  static Object? _enc(Object? v) => v is DateTime ? v.toUtc().toIso8601String() : v.toString();

  void close() {
    _http.close(force: true);
    _events.close();
  }
}

class _ApiResponse {
  _ApiResponse(this.status, this.bytes);
  final int status;
  final Uint8List bytes;

  static Future<_ApiResponse> read(HttpClientResponse res) async {
    final b = BytesBuilder(copy: false);
    await for (final part in res.timeout(const Duration(seconds: 45))) {
      b.add(part);
    }
    return _ApiResponse(res.statusCode, b.takeBytes());
  }

  Object? get json => bytes.isEmpty ? null : jsonDecode(utf8.decode(bytes));

  Map<String, dynamic>? get _err {
    try {
      final j = json;
      return j is Map && j['error'] is Map ? (j['error'] as Map).cast<String, dynamic>() : null;
    } catch (_) {
      return null;
    }
  }

  String get code => _err?['code'] as String? ?? 'http_$status';
  String get message => _err?['message'] as String? ?? 'Something went wrong. Please try again.';

  ApiError error({required bool auth}) => auth ? AuthError(status, code, message) : DbException(status, code, message);
}

/// An error from the server: HTTP status, a code, and a message written for people.
class ApiError implements Exception {
  const ApiError(this.status, this.code, this.message);
  final int status;
  final String code;
  final String message;
  @override
  String toString() => 'ApiError($status, $code): $message';
}

/// A login error (codes like invalid_credentials, user_already_exists, weak_password, otp_expired).
class AuthError extends ApiError {
  const AuthError(super.status, super.code, super.message);
}

/// A data error; [message] is the database's own text where it wrote one ("That username is taken").
class DbException extends ApiError {
  const DbException(super.status, super.code, super.message);
}

class ApiUser {
  const ApiUser(this.id, this.email);
  final String id;
  final String email;
}

class ApiSession {
  ApiSession(this.accessToken, this.refreshToken, this.expiresAt, this.user);
  final String accessToken, refreshToken;
  final int expiresAt; // seconds since 1970
  final ApiUser user;

  factory ApiSession.fromJson(Map<String, dynamic> j) {
    final u = (j['user'] as Map).cast<String, dynamic>();
    return ApiSession(j['access_token'] as String, j['refresh_token'] as String, (j['expires_at'] as num).toInt(), ApiUser(u['id'] as String, u['email'] as String));
  }

  Map<String, dynamic> toJson() => {
    'access_token': accessToken,
    'refresh_token': refreshToken,
    'expires_at': expiresAt,
    'user': {'id': user.id, 'email': user.email},
  };

  static ApiSession? read(String? s) {
    if (s == null) return null;
    try {
      return ApiSession.fromJson((jsonDecode(s) as Map).cast<String, dynamic>());
    } catch (_) {
      return null;
    }
  }
}

enum AuthEventType { signedIn, signedOut, tokenRefreshed }

class AuthEvent {
  const AuthEvent(this.type, {this.byUser = false});
  final AuthEventType type;

  /// For signedOut: the person chose to (otherwise the server ended the login).
  final bool byUser;
}

// ------------------------------------------------------------------ tables

typedef Row = Map<String, dynamic>;

/// `from(table)`: start a select, insert, upsert, update or delete.
class DbTable {
  DbTable._(this._api, this._table);
  final PetleeApi _api;
  final String _table;

  /// [columns] as with Supabase: '*', 'a, b', or '*, child_table(*)' to include related rows.
  DbQuery<List<Row>> select([String columns = '*']) {
    final cols = <String>[], embed = <String>[];
    for (final part in columns.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty)) {
      final m = RegExp(r'^([a-z_][a-z0-9_]*)\(\*\)$').firstMatch(part);
      if (m != null) {
        embed.add(m.group(1)!);
      } else if (part != '*') {
        cols.add(part);
      }
    }
    return DbQuery._(_api, '/db/select', {'table': _table, if (cols.isNotEmpty) 'columns': cols, if (embed.isNotEmpty) 'embed': embed}, _rows);
  }

  DbQuery<void> insert(Object rows) => DbQuery._(_api, '/db/insert', {'table': _table, 'rows': rows}, _none);

  /// Insert, or update the row with the same [onConflict] columns ('a,b'; default: the primary key).
  DbQuery<void> upsert(Object rows, {String? onConflict, bool ignoreDuplicates = false}) => DbQuery._(_api, '/db/insert', {
    'table': _table,
    'rows': rows,
    if (!ignoreDuplicates) 'upsert': true,
    if (ignoreDuplicates) 'ignoreDuplicates': true,
    if (onConflict != null) 'onConflict': onConflict.split(',').map((s) => s.trim()).toList(),
  }, _none);

  DbQuery<void> update(Map<String, dynamic> values) => DbQuery._(_api, '/db/update', {'table': _table, 'values': values}, _none);

  DbQuery<void> delete() => DbQuery._(_api, '/db/delete', {'table': _table}, _none);

  static List<Row> _rows(Object? j) => [for (final r in (j as List? ?? const [])) (r as Map).cast<String, dynamic>()];
  static void _none(Object? j) {}
}

/// One filter for [DbQuery.anyOf].
class DbFilter {
  const DbFilter(this.column, this.op, this.value);
  const DbFilter.eq(this.column, this.value) : op = 'eq';
  const DbFilter.gte(this.column, this.value) : op = 'gte';
  final String column, op;
  final Object? value;
  Map<String, dynamic> toJson() => {'column': column, 'op': op, 'value': value is DateTime ? (value as DateTime).toUtc().toIso8601String() : value};
}

/// A request being built; awaiting it sends it (like Supabase's builders).
class DbQuery<T> implements Future<T> {
  DbQuery._(this._api, this._path, this._body, this._convert);
  final PetleeApi _api;
  final String _path;
  final Map<String, dynamic> _body;
  final T Function(Object? json) _convert;

  Future<T>? _sent;
  Future<T> get _future => _sent ??= _api._post(_path, _body).then(_convert);

  DbQuery<T> _where(String column, String op, Object? value) {
    ((_body['where'] ??= <Map<String, dynamic>>[]) as List).add(DbFilter(column, op, value).toJson());
    return this;
  }

  DbQuery<T> eq(String column, Object value) => _where(column, 'eq', value);
  DbQuery<T> neq(String column, Object value) => _where(column, 'neq', value);
  DbQuery<T> lt(String column, Object value) => _where(column, 'lt', value);
  DbQuery<T> lte(String column, Object value) => _where(column, 'lte', value);
  DbQuery<T> gt(String column, Object value) => _where(column, 'gt', value);
  DbQuery<T> gte(String column, Object value) => _where(column, 'gte', value);
  DbQuery<T> inFilter(String column, List<Object?> values) => _where(column, 'in', values);
  DbQuery<T> notIn(String column, List<Object?> values) => _where(column, 'not_in', values);
  DbQuery<T> isFilter(String column, bool? value) => _where(column, 'is', value);

  /// Rows matching at least one of [filters].
  DbQuery<T> anyOf(List<DbFilter> filters) {
    _body['or'] = [for (final f in filters) f.toJson()];
    return this;
  }

  DbQuery<T> order(String column, {bool ascending = true}) {
    ((_body['order'] ??= <Map<String, dynamic>>[]) as List).add({'column': column, 'ascending': ascending});
    return this;
  }

  DbQuery<T> limit(int n) {
    _body['limit'] = n;
    return this;
  }

  /// After insert, upsert, update or delete: return the rows.
  DbQuery<List<Row>> select([String columns = '*']) => DbQuery._(_api, _path, {..._body, 'returning': true}, DbTable._rows);

  /// Exactly one row (an error otherwise).
  DbQuery<Row> single() => DbQuery._(_api, _path, {..._body, 'single': 'one', if (_path != '/db/select') 'returning': true}, (j) => (j as Map).cast<String, dynamic>());

  /// One row or null.
  DbQuery<Row?> maybeSingle() => DbQuery._(_api, _path, {..._body, 'single': 'maybe'}, (j) => j == null ? null : (j as Map).cast<String, dynamic>());

  @override
  Stream<T> asStream() => _future.asStream();
  @override
  Future<T> catchError(Function onError, {bool Function(Object error)? test}) => _future.catchError(onError, test: test);
  @override
  Future<R> then<R>(FutureOr<R> Function(T value) onValue, {Function? onError}) => _future.then(onValue, onError: onError);
  @override
  Future<T> timeout(Duration timeLimit, {FutureOr<T> Function()? onTimeout}) => _future.timeout(timeLimit, onTimeout: onTimeout);
  @override
  Future<T> whenComplete(FutureOr<void> Function() action) => _future.whenComplete(action);
}

// ------------------------------------------------------------------ files

class FileOptions {
  const FileOptions({this.contentType, this.upsert = false});
  final String? contentType;
  final bool upsert;
}

class ApiStorage {
  ApiStorage._(this._api);
  final PetleeApi _api;
  ApiBucket from(String bucket) => ApiBucket._(_api, bucket);
}

class ApiBucket {
  ApiBucket._(this._api, this.bucket);
  final PetleeApi _api;
  final String bucket;

  String _path(String name) => '/storage/$bucket/${name.split('/').map(Uri.encodeComponent).join('/')}';

  /// Saves a photo; [FileOptions.upsert] replaces one already there. Returns "bucket/name".
  Future<String> uploadBinary(String name, Uint8List bytes, {FileOptions fileOptions = const FileOptions()}) async {
    final token = await _api._needToken();
    final req = await _api._http.openUrl('POST', _api._url(_path(name), fileOptions.upsert ? 'upsert=true' : null));
    req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    req.headers.set(HttpHeaders.contentTypeHeader, fileOptions.contentType ?? 'application/octet-stream');
    req.contentLength = bytes.length;
    req.add(bytes);
    final r = await _ApiResponse.read(await req.close());
    if (r.status >= 400) throw r.error(auth: false);
    return (r.json as Map)['key'] as String;
  }

  Future<Uint8List> download(String name) async {
    final token = await _api._token();
    final r = await _api._request('GET', _path(name), token: token);
    if (r.status >= 400) throw r.error(auth: false);
    return r.bytes;
  }

  Future<List<String>> remove(List<String> names) async {
    final token = await _api._needToken();
    final r = await _api._request('DELETE', '/storage/$bucket', json: {'paths': names}, token: token);
    if (r.status >= 400) throw r.error(auth: false);
    return [for (final n in ((r.json as Map)['deleted'] as List)) n as String];
  }
}

// ------------------------------------------------------------------ live chat

/// A WebSocket to /live that reconnects by itself and keeps its login fresh. The server sends each
/// new or changed chat message only to the members of that chat.
class LiveFeed {
  LiveFeed._(this._api, this._onChange);
  final PetleeApi _api;
  final void Function(String event, Map<String, dynamic> record) _onChange;

  WebSocket? _ws;
  bool _closed = false;
  int _fails = 0;
  Timer? _retry, _renew;
  StreamSubscription<AuthEvent>? _auth;

  void start() {
    _auth = _api.authEvents.listen((e) {
      if (e.type == AuthEventType.tokenRefreshed) _sendAuth();
      if (e.type == AuthEventType.signedOut) close();
    });
    unawaited(_connect());
  }

  Future<void> _connect() async {
    if (_closed) return;
    try {
      final token = await _api._token();
      if (token == null || _closed) return;
      final url = _api._url('/live').replace(scheme: _api.base.scheme == 'https' ? 'wss' : 'ws');
      final ws = await WebSocket.connect(url.toString()).timeout(const Duration(seconds: 15));
      if (_closed) {
        await ws.close();
        return;
      }
      ws.pingInterval = const Duration(seconds: 25);
      _ws = ws;
      _fails = 0;
      _sendAuth(token);
      ws.listen(_message, onDone: _again, onError: (_) => _again(), cancelOnError: true);
    } catch (e) {
      debugPrint('Live: could not connect: $e');
      _again();
    }
  }

  void _sendAuth([String? token]) {
    final t = token ?? _api.session?.accessToken;
    final ws = _ws;
    if (t == null || ws == null) return;
    ws.add(jsonEncode({'type': 'auth', 'token': t}));
    // renew the login a little before it ends, so messages keep coming
    _renew?.cancel();
    final s = _api.session;
    if (s != null) {
      final wait = s.expiresAt - 90 - DateTime.now().millisecondsSinceEpoch ~/ 1000;
      _renew = Timer(Duration(seconds: math.max(5, wait)), () => unawaited(_api._refresh().then((_) {}, onError: (_) {})));
    }
  }

  void _message(dynamic data) {
    try {
      final m = jsonDecode(data as String);
      if (m is! Map) return;
      if (m['type'] == 'change' && m['record'] is Map) {
        _onChange(m['event'] as String? ?? 'INSERT', (m['record'] as Map).cast<String, dynamic>());
      } else if (m['type'] == 'error' && m['code'] == 'jwt_expired') {
        unawaited(_api._refresh().then((_) {}, onError: (_) {}));
      }
    } catch (e) {
      debugPrint('Live: bad message: $e');
    }
  }

  void _again() {
    _ws = null;
    _renew?.cancel();
    if (_closed) return;
    _retry?.cancel();
    _retry = Timer(Duration(seconds: math.min(30, 1 << math.min(_fails++, 5))), () => unawaited(_connect()));
  }

  void close() {
    _closed = true;
    _retry?.cancel();
    _renew?.cancel();
    unawaited(_auth?.cancel());
    unawaited(_ws?.close());
    _ws = null;
  }
}
