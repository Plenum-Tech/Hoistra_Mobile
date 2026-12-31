import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';

import 'env.dart';
import 'keys.dart';
import 'models.dart';

/// No answer came: no signal, a server that is down, or a fault on its side. The work stays here and is sent again.
class NoSignal implements Exception {
  const NoSignal([this.say = 'No signal. Your work is saved on this phone.', this.status = 0]);
  final String say;

  /// What the server answered when it was there and could not do it (500, 503). 0: nobody answered.
  final int status;
}

/// The sign-in has ended. The work stays on the phone; the person types the password again.
class Ended implements Exception {
  const Ended(this.say, {this.removed = false});
  final String say;

  /// The company took this phone off the account: the app empties itself.
  final bool removed;
}

/// The server said no, with a reason a person can read.
class Refusal implements Exception {
  const Refusal(this.status, this.say, [this.body = const {}]);
  final int status;
  final String say;
  final Rec body;
}

/// Calls to the server. Renews the sign-in by itself, once at a time.
class Api {
  Api({required this.base, required this.device, this.tokens, this.onTokens, HttpClientAdapter? adapter}) {
    if (!Env.allowed(base)) throw const Refusal(0, 'This address is not safe. It must start with https.');
    _dio = Dio(BaseOptions(baseUrl: '$base/api/phone/v1', connectTimeout: const Duration(seconds: 8), receiveTimeout: const Duration(seconds: 40), sendTimeout: const Duration(seconds: 40), validateStatus: (_) => true, headers: {'X-Device': device, 'X-App': Env.version}));
    if (adapter != null) _dio.httpClientAdapter = adapter;
  }

  final String base, device;
  Tokens? tokens;
  final Future<void> Function(Tokens?)? onTokens;
  late final Dio _dio;

  Future<Rec> get(String path, [Map<String, Object?>? q]) => _json('GET', path, q: q);
  Future<Rec> post(String path, Object? body) => _json('POST', path, body: body);
  Future<Rec> delete(String path) => _json('DELETE', path);

  /// Is anybody there, and may this version still be used?
  Future<Rec> hello() => _json('GET', '/hello', open: true);

  Future<Rec> login(String email, String password) => _json('POST', '/auth/login', body: {'email': email, 'password': password}, open: true);

  static Tokens tokensOf(Rec r) => Tokens(str(r['access']), str(r['refresh']), DateTime.now().add(Duration(seconds: int_(r['expires']))));

  Future<Rec> _json(String method, String path, {Object? body, Map<String, Object?>? q, bool open = false}) async {
    List<int>? packed;
    if (body != null) {
      packed = utf8.encode(jsonEncode(body));
      if (packed.length > 2000) packed = gzip.encode(packed);
    }
    final zip = packed != null && packed.length > 1 && packed[0] == 0x1f && packed[1] == 0x8b;
    final r = await _call(() => _dio.request<String>(path, data: packed == null ? null : Stream.fromIterable([packed]), queryParameters: q, options: _opts(method, open, {
      if (packed != null) 'content-type': 'application/json',
      if (packed != null) 'content-length': packed.length,
      if (zip) 'content-encoding': 'gzip',
    })), open);
    return _ours(r.data);
  }

  /// The app's own answers are always records. Anything else with a 200 is somebody else talking: the sign-in page of a hotel's Wi-Fi, a proxy.
  Rec _ours(String? s) {
    try {
      return (jsonDecode(s ?? '') as Map).cast<String, dynamic>();
    } catch (_) {
      throw const NoSignal('Something other than Hoistra answers on this connection. Your work is saved on this phone.');
    }
  }

  Rec _read(String? s) {
    try {
      final v = jsonDecode(s ?? '');
      return v is Map ? v.cast<String, dynamic>() : {'list': v};
    } catch (_) {
      return {};
    }
  }

  Options _opts(String method, bool open, Map<String, Object?> h) => Options(method: method, responseType: ResponseType.plain, headers: {...h, if (!open && tokens != null) 'authorization': 'Bearer ${tokens!.access}'});

  /// Sends one file as raw bytes.
  Future<Rec> putFile(String id, String name, File f, {void Function(double)? on}) async {
    final n = await f.length();
    final r = await _call(() => _dio.request<String>('/files/$id', data: f.openRead(), queryParameters: {'name': name}, onSendProgress: (a, b) => on?.call(n == 0 ? 1 : a / n), options: _opts('PUT', false, {'content-type': _type(name), 'content-length': n}).copyWith(sendTimeout: const Duration(minutes: 5))), false);
    final got = _ours(r.data);
    if (str(got['id']) != id) throw const NoSignal();
    return got;
  }

  Future<void> getFile(String id, File to) async {
    final part = File('${to.path}.part');
    await part.parent.create(recursive: true);
    final r = await _call(() async {
      final res = await _dio.request<ResponseBody>('/files/$id', options: _opts('GET', false, {}).copyWith(responseType: ResponseType.stream, receiveTimeout: const Duration(minutes: 3)));
      if ((res.statusCode ?? 500) >= 400) return Response<String>(requestOptions: res.requestOptions, statusCode: res.statusCode, data: await utf8.decodeStream(res.data!.stream), headers: res.headers);
      final sink = part.openWrite();
      await res.data!.stream.cast<List<int>>().pipe(sink);
      return Response<String>(requestOptions: res.requestOptions, statusCode: res.statusCode, data: '');
    }, false);
    if (r.statusCode == 200) await part.rename(to.path);
  }

  /// An answer that comes in pieces (server-sent events), one record at a time.
  Stream<Rec> lines(String path, Object body) async* {
    ResponseBody? live;
    final r = await _call(() async {
      final res = await _dio.request<ResponseBody>(path, data: utf8.encode(jsonEncode(body)), options: _opts('POST', false, {'content-type': 'application/json'}).copyWith(responseType: ResponseType.stream, receiveTimeout: const Duration(minutes: 6)));
      if ((res.statusCode ?? 500) >= 400) return Response<String>(requestOptions: res.requestOptions, statusCode: res.statusCode, data: await utf8.decodeStream(res.data!.stream), headers: res.headers);
      live = res.data;
      return Response<String>(requestOptions: res.requestOptions, statusCode: res.statusCode, data: '');
    }, false);
    if (r.statusCode != 200 || live == null) return;
    try {
      await for (final l in live!.stream.cast<List<int>>().transform(utf8.decoder).transform(const LineSplitter())) {
        if (l.startsWith('data:')) yield _read(l.substring(5).trim());
      }
    } on DioException {
      throw const NoSignal();
    } on SocketException {
      throw const NoSignal();
    } on HttpException {
      throw const NoSignal();
    }
  }

  Future<Response<String>> _call(Future<Response<String>> Function() send, bool open) async {
    if (!open && tokens != null && tokens!.until.isBefore(DateTime.now().add(const Duration(seconds: 30)))) await renew();
    var r = await _try(send);
    if (r.statusCode == 401 && !open) {
      final say = str(_read(r.data)['message']);
      if (say.contains('taken off')) throw Ended(say, removed: true);
      await renew();
      r = await _try(send);
      if (r.statusCode == 401) throw Ended(say.isEmpty ? 'Your sign-in has ended.' : say);
    }
    final code = r.statusCode ?? 0;
    if (code >= 500 || code == 0) throw NoSignal(str(_read(r.data)['message']).isEmpty ? 'The server does not answer just now. Your work is saved on this phone.' : str(_read(r.data)['message']), code);
    if (code >= 400) {
      final b = _read(r.data);
      final say = str(b['message']).isNotEmpty ? str(b['message']) : rec(b['errors']).values.map(str).join(' ');
      throw Refusal(code, say.isEmpty ? 'That did not work. Try again.' : say, b);
    }
    return r;
  }

  Future<Response<String>> _try(Future<Response<String>> Function() send) async {
    try {
      return await send();
    } on DioException {
      throw const NoSignal();
    } on SocketException {
      throw const NoSignal();
    } on HttpException {
      throw const NoSignal();
    }
  }

  Future<void>? _renewing;

  /// A new pair of keys. Hoistra gives a new refresh key each time, so two renewals must never run together.
  Future<void> renew() => _renewing ??= _renew().whenComplete(() => _renewing = null);

  Future<void> _renew() async {
    final old = tokens;
    if (old == null) throw const Ended('Sign in to go on.');
    final r = await _try(() => _dio.request<String>('/auth/refresh', data: utf8.encode(jsonEncode({'refresh': old.refresh})), options: _opts('POST', true, {'content-type': 'application/json'})));
    final code = r.statusCode ?? 0;
    final b = _read(r.data);
    // Only a clear no ends the sign-in. Any other answer (the phone part is switched off for a while, another page answers) is no answer.
    if (code != 400 && code != 401 && code != 403 && str(b['access']).isEmpty) throw const NoSignal('The server does not answer just now. Your work is saved on this phone.');
    if (code >= 400) throw Ended(str(b['message']).isEmpty ? 'Your sign-in has ended.' : str(b['message']));
    tokens = tokensOf(b);
    await onTokens?.call(tokens);
  }

  static String _type(String name) => switch (name.split('.').last.toLowerCase()) {
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    'webp' => 'image/webp',
    'heic' => 'image/heic',
    'pdf' => 'application/pdf',
    'm4a' => 'audio/mp4',
    'aac' => 'audio/aac',
    'mp4' => 'video/mp4',
    'mov' => 'video/quicktime',
    'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'xlsx' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    _ => 'application/octet-stream',
  };

  void close() => _dio.close(force: true);
}
