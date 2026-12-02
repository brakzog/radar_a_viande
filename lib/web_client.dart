import 'dart:convert';
import 'dart:io';

/// Client HTTP minimal avec jar de cookies par hôte et redirections gérées à la main
/// (HttpClient perd les cookies posés pendant une redirection automatique).
/// Les cookies servent à Système U, qui mémorise le magasin choisi en session.
class WebClient {
  WebClient() {
    _client
      ..connectionTimeout = const Duration(seconds: 15)
      ..userAgent = 'RadarAViande/1.0 (usage personnel)';
  }

  final HttpClient _client = HttpClient();
  final Map<String, Map<String, String>> _jar = {};

  Future<String> get(String url, {String accept = '*/*'}) async {
    var uri = Uri.parse(url);
    for (var hop = 0; hop < 6; hop++) {
      final req = await _client.getUrl(uri);
      req.followRedirects = false;
      req.headers.set(HttpHeaders.acceptHeader, accept);
      req.headers.set(HttpHeaders.acceptLanguageHeader, 'fr-FR,fr;q=0.9');
      final cookies = _jar[uri.host];
      if (cookies != null && cookies.isNotEmpty) {
        req.headers.set(
          HttpHeaders.cookieHeader,
          cookies.entries.map((e) => '${e.key}=${e.value}').join('; '),
        );
      }
      final res = await req.close().timeout(const Duration(seconds: 25));
      try {
        for (final c in res.cookies) {
          (_jar[uri.host] ??= {})[c.name] = c.value;
        }
      } catch (_) {
        // cookie mal formé : on l'ignore
      }
      if (res.isRedirect) {
        final location = res.headers.value(HttpHeaders.locationHeader);
        await res.drain<void>();
        if (location == null) throw HttpException('Redirection sans destination', uri: uri);
        uri = uri.resolve(location);
        continue;
      }
      final body = await res.transform(const Utf8Decoder(allowMalformed: true)).join();
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw HttpException('HTTP ${res.statusCode} sur ${uri.host}', uri: uri);
      }
      return body;
    }
    throw HttpException('Trop de redirections', uri: uri);
  }

  void close() => _client.close(force: true);
}
