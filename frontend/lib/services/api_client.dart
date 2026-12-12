import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/tafaron_models.dart';

/// Typed exception representing an HTTP error or transport failure from the Tafaron REST API.
class ApiException implements Exception {
  const ApiException({
    required this.statusCode,
    required this.error,
    this.message,
    this.uri,
  });

  final int statusCode;
  final String error;
  final String? message;
  final Uri? uri;

  bool get isNetworkError => statusCode == 0;
  bool get isNotFound => statusCode == 404;
  bool get isBadRequest => statusCode == 400;

  String get displayMessage {
    final msg = message?.trim();
    if (msg != null && msg.isNotEmpty) {
      return msg;
    }
    return error;
  }

  @override
  String toString() =>
      'ApiException(statusCode: $statusCode, error: $error, message: $message)';
}

/// REST API client for the Tafaron Go backend (`/api/v1`).
class TafaronApiClient {
  TafaronApiClient({
    String? baseUrl,
    http.Client? httpClient,
    this.requestTimeout = const Duration(seconds: 15),
  }) : baseUrl = normalizeBaseUrl(baseUrl ?? resolveDefaultBaseUrl()),
       _httpClient = httpClient ?? http.Client(),
       _ownsHttpClient = httpClient == null;

  static const String localhostBaseUrl = 'http://localhost:8080';
  static const String androidEmulatorBaseUrl = 'http://10.0.2.2:8080';
  static const String defaultPlayerId = 'human-1';

  static const String _envBaseUrl = String.fromEnvironment(
    'TAFARON_API_BASE_URL',
  );

  final String baseUrl;
  final http.Client _httpClient;
  final bool _ownsHttpClient;
  final Duration requestTimeout;

  /// Resolves the platform-appropriate default API base URL.
  ///
  /// Uses `TAFARON_API_BASE_URL` when defined via `--dart-define`; otherwise:
  /// - Web (`kIsWeb`): derives origin from [webBaseUri] / `Uri.base` if `http`/`https`
  /// - Android (`TargetPlatform.android`): [androidEmulatorBaseUrl] (`http://10.0.2.2:8080`)
  /// - Other platforms (Linux/macOS/Windows/iOS/VM tests): [localhostBaseUrl] (`http://localhost:8080`)
  static String resolveDefaultBaseUrl({
    bool? isWeb,
    TargetPlatform? platform,
    Uri? webBaseUri,
  }) {
    if (_envBaseUrl.trim().isNotEmpty) {
      return normalizeBaseUrl(_envBaseUrl);
    }
    final runningOnWeb = isWeb ?? kIsWeb;
    if (runningOnWeb) {
      return webOriginBaseUrl(webBaseUri ?? Uri.base);
    }
    final target = platform ?? defaultTargetPlatform;
    if (target == TargetPlatform.android) {
      return androidEmulatorBaseUrl;
    }
    return localhostBaseUrl;
  }

  /// Extracts a normalized `scheme://host[:port]` base URL from a browser [Uri].
  ///
  /// When running on a local loopback dev-server port (for example
  /// `flutter run -d chrome` at `http://localhost:41995`), defaults to port
  /// `8080` where the Go backend listens unless already on port `8080`.
  static String webOriginBaseUrl([Uri? browserUri]) {
    final uri = browserUri ?? Uri.base;
    if ((uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty) {
      final isLoopback =
          uri.host == 'localhost' ||
          uri.host == '127.0.0.1' ||
          uri.host == '::1';
      if (isLoopback && uri.port != 8080) {
        return normalizeBaseUrl(
          Uri(scheme: 'http', host: uri.host, port: 8080).toString(),
        );
      }
      final origin = Uri(
        scheme: uri.scheme,
        host: uri.host,
        port: uri.hasPort ? uri.port : null,
      );
      return normalizeBaseUrl(origin.toString());
    }
    return localhostBaseUrl;
  }

  /// Normalizes a user- or config-supplied base URL (supports bare `host:port`,
  /// e.g. `10.0.2.2:8080`, strips trailing `/` and trailing `/api/v1`).
  static String normalizeBaseUrl(String rawUrl) {
    var trimmed = rawUrl.trim();
    if (trimmed.isEmpty) {
      return localhostBaseUrl;
    }
    if (!trimmed.contains('://')) {
      trimmed = 'http://$trimmed';
    }
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    if (trimmed.endsWith('/api/v1')) {
      trimmed = trimmed.substring(0, trimmed.length - '/api/v1'.length);
    }
    final parsed = Uri.tryParse(trimmed);
    if (parsed == null || parsed.host.isEmpty) {
      throw ArgumentError.value(rawUrl, 'baseUrl', 'Invalid Tafaron API URL');
    }
    return parsed.toString();
  }

  /// Builds the WebSocket URI (`ws(s)://<host>/api/v1/matches/{matchId}/ws`)
  /// from an HTTP/HTTPS or WS/WSS [baseUrl].
  static Uri buildWebSocketUri(
    String baseUrl,
    String matchId, {
    String? playerId,
  }) {
    final normalized = normalizeBaseUrl(baseUrl);
    final httpUri = Uri.parse(normalized);
    final wsScheme = switch (httpUri.scheme) {
      'https' || 'wss' => 'wss',
      _ => 'ws',
    };
    final basePath = httpUri.path.endsWith('/')
        ? httpUri.path.substring(0, httpUri.path.length - 1)
        : httpUri.path;
    final trimmedPlayer = playerId?.trim();
    return httpUri.replace(
      scheme: wsScheme,
      path: '$basePath/api/v1/matches/${Uri.encodeComponent(matchId)}/ws',
      queryParameters: (trimmedPlayer != null && trimmedPlayer.isNotEmpty)
          ? <String, String>{'player_id': trimmedPlayer}
          : null,
      fragment: null,
    );
  }

  /// Builds the WebSocket URI (`ws(s)://<host>/api/v1/rooms/{roomId}/ws`)
  /// for real-time waiting-room updates.
  static Uri buildRoomWebSocketUri(String baseUrl, String roomId) {
    final normalized = normalizeBaseUrl(baseUrl);
    final httpUri = Uri.parse(normalized);
    final wsScheme = switch (httpUri.scheme) {
      'https' || 'wss' => 'wss',
      _ => 'ws',
    };
    final basePath = httpUri.path.endsWith('/')
        ? httpUri.path.substring(0, httpUri.path.length - 1)
        : httpUri.path;
    return httpUri.replace(
      scheme: wsScheme,
      path: '$basePath/api/v1/rooms/${Uri.encodeComponent(roomId)}/ws',
      query: null,
      fragment: null,
    );
  }

  Uri _endpoint(String path, [Map<String, String>? queryParameters]) {
    final base = Uri.parse(baseUrl);
    final basePath = base.path.endsWith('/')
        ? base.path.substring(0, base.path.length - 1)
        : base.path;
    final cleanPath = path.startsWith('/') ? path : '/$path';
    return base.replace(
      path: '$basePath/api/v1$cleanPath',
      queryParameters: (queryParameters == null || queryParameters.isEmpty)
          ? null
          : queryParameters,
    );
  }

  /// `GET /api/v1/health`
  Future<HealthStatusModel> checkHealth() async {
    final json = await _getJsonMap(_endpoint('/health'));
    return HealthStatusModel.fromJson(json);
  }

  /// `GET /api/v1/rules`
  Future<RulesModel> getRules() async {
    final json = await _getJsonMap(_endpoint('/rules'));
    return RulesModel.fromJson(json);
  }

  /// `POST /api/v1/matches`
  Future<MatchStateModel> createMatch({
    String mode = 'standard_24',
    String? category,
    String? playerName,
    int? playerPosition,
    String? botDifficulty,
  }) async {
    final request = CreateMatchRequest(
      mode: mode,
      category: category,
      playerName: playerName,
      playerPosition: playerPosition,
      botDifficulty: botDifficulty,
    );
    final json = await _postJsonMap(
      _endpoint('/matches'),
      body: request.toJson(),
    );
    return MatchStateModel.fromJson(json);
  }

  /// `GET /api/v1/matches/{match_id}`
  Future<MatchStateModel> getMatchState(
    String matchId, {
    String? playerId,
  }) async {
    final trimmedPlayer = playerId?.trim();
    final json = await _getJsonMap(
      _endpoint(
        '/matches/${Uri.encodeComponent(matchId)}',
        (trimmedPlayer != null && trimmedPlayer.isNotEmpty)
            ? <String, String>{'player_id': trimmedPlayer}
            : null,
      ),
    );
    return MatchStateModel.fromJson(json);
  }

  /// `POST /api/v1/matches/{match_id}/contract`
  ///
  /// Automatically normalizes contract display names (e.g. `"Roi de cœur"`)
  /// into backend-accepted slugs (`"roi_de_coeur"`).
  Future<PlayActionResponseModel> selectContract(
    String matchId,
    String contract, {
    String? playerId,
  }) async {
    final slug = ContractMapper.toSlug(contract);
    final trimmedPlayer = playerId?.trim();
    final json = await _postJsonMap(
      _endpoint('/matches/${Uri.encodeComponent(matchId)}/contract'),
      body: <String, dynamic>{
        'contract': slug,
        if (trimmedPlayer != null && trimmedPlayer.isNotEmpty)
          'player_id': trimmedPlayer,
      },
    );
    return PlayActionResponseModel.fromJson(json);
  }

  /// `POST /api/v1/matches/{match_id}/play`
  Future<PlayActionResponseModel> playAction(
    String matchId, {
    required String action,
    CardModel? card,
    String? playerId,
  }) async {
    final trimmedPlayer = playerId?.trim();
    final json = await _postJsonMap(
      _endpoint('/matches/${Uri.encodeComponent(matchId)}/play'),
      body: <String, dynamic>{
        'action': action,
        if (card != null) 'card': card.toJson(),
        if (trimmedPlayer != null && trimmedPlayer.isNotEmpty)
          'player_id': trimmedPlayer,
      },
    );
    return PlayActionResponseModel.fromJson(json);
  }

  /// Convenience wrapper for playing [card] via REST.
  Future<PlayActionResponseModel> playCard(
    String matchId,
    CardModel card, {
    String? playerId,
  }) {
    return playAction(matchId, action: 'play', card: card, playerId: playerId);
  }

  /// Convenience wrapper for passing in Réussite via REST.
  Future<PlayActionResponseModel> passReussite(
    String matchId, {
    String? playerId,
  }) {
    return playAction(matchId, action: 'pass', playerId: playerId);
  }

  /// `POST /api/v1/matches/{match_id}/next-deal`
  Future<MatchStateModel> nextDeal(String matchId, {String? playerId}) async {
    final trimmedPlayer = playerId?.trim();
    final json = await _postJsonMap(
      _endpoint(
        '/matches/${Uri.encodeComponent(matchId)}/next-deal',
        (trimmedPlayer != null && trimmedPlayer.isNotEmpty)
            ? <String, String>{'player_id': trimmedPlayer}
            : null,
      ),
    );
    return MatchStateModel.fromJson(json);
  }

  /// `GET /api/v1/stats/{player_id}` (all categories).
  Future<List<PlayerStatsModel>> getAllPlayerStats({
    String playerId = defaultPlayerId,
  }) async {
    final list = await _getJsonList(
      _endpoint('/stats/${Uri.encodeComponent(playerId)}'),
    );
    return list
        .whereType<Map<String, dynamic>>()
        .map(PlayerStatsModel.fromJson)
        .toList(growable: false);
  }

  /// `GET /api/v1/stats/{player_id}?category=<category>` (single category).
  Future<PlayerStatsModel> getPlayerStats({
    String playerId = defaultPlayerId,
    required String category,
  }) async {
    final json = await _getJsonMap(
      _endpoint('/stats/${Uri.encodeComponent(playerId)}', <String, String>{
        'category': category,
      }),
    );
    return PlayerStatsModel.fromJson(json);
  }

  /// `GET /api/v1/history/matches/{match_id}`
  Future<MatchDetailModel> getMatchHistory(String matchId) async {
    final json = await _getJsonMap(
      _endpoint('/history/matches/${Uri.encodeComponent(matchId)}'),
    );
    return MatchDetailModel.fromJson(json);
  }

  /// `GET /api/v1/history/players/{player_id}?limit=<limit>&offset=<offset>`
  Future<List<MatchSummaryModel>> getPlayerMatchHistory({
    String playerId = defaultPlayerId,
    int limit = 20,
    int offset = 0,
  }) async {
    final list = await _getJsonList(
      _endpoint(
        '/history/players/${Uri.encodeComponent(playerId)}',
        <String, String>{'limit': '$limit', 'offset': '$offset'},
      ),
    );
    return list
        .whereType<Map<String, dynamic>>()
        .map(MatchSummaryModel.fromJson)
        .toList(growable: false);
  }

  /// `POST /api/v1/rooms`
  Future<RoomModel> createRoom({
    required String visibility,
    required String playerId,
    required String playerName,
    required String mode,
  }) async {
    final json = await _postJsonMap(
      _endpoint('/rooms'),
      body: <String, dynamic>{
        'visibility': visibility,
        'player_id': playerId,
        'player_name': playerName,
        'mode': mode,
      },
    );
    return RoomModel.fromJson(json);
  }

  /// `POST /api/v1/rooms/matchmake`
  Future<RoomModel> matchmakePublicRoom({
    required String playerId,
    required String playerName,
    required String mode,
  }) async {
    final json = await _postJsonMap(
      _endpoint('/rooms/matchmake'),
      body: <String, dynamic>{
        'player_id': playerId,
        'player_name': playerName,
        'mode': mode,
      },
    );
    return RoomModel.fromJson(json);
  }

  /// `GET /api/v1/rooms/public`
  Future<List<RoomModel>> listPublicRooms() async {
    final uri = _endpoint('/rooms/public');
    final decoded = await _sendAndDecode(
      uri,
      () => _httpClient.get(uri, headers: _defaultHeaders),
    );
    final List<dynamic> list;
    if (decoded is List<dynamic>) {
      list = decoded;
    } else if (decoded is Map<String, dynamic> &&
        decoded['rooms'] is List<dynamic>) {
      list = decoded['rooms'] as List<dynamic>;
    } else if (decoded == null) {
      list = const <dynamic>[];
    } else {
      throw ApiException(
        statusCode: 0,
        error: 'invalid_response',
        message: 'Expected JSON array or {rooms: [...]} from ${uri.path}',
        uri: uri,
      );
    }
    return list
        .whereType<Map<String, dynamic>>()
        .map(RoomModel.fromJson)
        .toList(growable: false);
  }

  /// `POST /api/v1/rooms/join`
  Future<RoomModel> joinRoomByCode({
    required String code,
    required String playerId,
    required String playerName,
  }) async {
    final json = await _postJsonMap(
      _endpoint('/rooms/join'),
      body: <String, dynamic>{
        'code': code.trim(),
        'player_id': playerId,
        'player_name': playerName,
      },
    );
    return RoomModel.fromJson(json);
  }

  /// `GET /api/v1/rooms/{room_id}`
  Future<RoomModel> getRoom(String roomId) async {
    final json = await _getJsonMap(
      _endpoint('/rooms/${Uri.encodeComponent(roomId)}'),
    );
    return RoomModel.fromJson(json);
  }

  /// `POST /api/v1/rooms/{room_id}/start`
  Future<RoomModel> startRoom({
    required String roomId,
    required String playerId,
  }) async {
    final json = await _postJsonMap(
      _endpoint('/rooms/${Uri.encodeComponent(roomId)}/start'),
      body: <String, dynamic>{'player_id': playerId},
    );
    return RoomModel.fromJson(json);
  }

  /// `POST /api/v1/rooms/{room_id}/leave`
  Future<void> leaveRoom({
    required String roomId,
    required String playerId,
  }) async {
    final uri = _endpoint('/rooms/${Uri.encodeComponent(roomId)}/leave');
    await _sendAndDecode(
      uri,
      () => _httpClient.post(
        uri,
        headers: _jsonPostHeaders,
        body: jsonEncode(<String, dynamic>{'player_id': playerId}),
      ),
    );
  }

  Future<Map<String, dynamic>> _getJsonMap(Uri uri) async {
    final decoded = await _sendAndDecode(
      uri,
      () => _httpClient.get(uri, headers: _defaultHeaders),
    );
    if (decoded is Map<String, dynamic>) {
      return decoded;
    }
    throw ApiException(
      statusCode: 0,
      error: 'invalid_response',
      message: 'Expected JSON object from ${uri.path}',
      uri: uri,
    );
  }

  Future<List<dynamic>> _getJsonList(Uri uri) async {
    final decoded = await _sendAndDecode(
      uri,
      () => _httpClient.get(uri, headers: _defaultHeaders),
    );
    if (decoded is List<dynamic>) {
      return decoded;
    }
    if (decoded == null) {
      return const <dynamic>[];
    }
    throw ApiException(
      statusCode: 0,
      error: 'invalid_response',
      message: 'Expected JSON array from ${uri.path}',
      uri: uri,
    );
  }

  Future<Map<String, dynamic>> _postJsonMap(
    Uri uri, {
    Map<String, dynamic>? body,
  }) async {
    final decoded = await _sendAndDecode(
      uri,
      () => _httpClient.post(
        uri,
        headers: _jsonPostHeaders,
        body: body == null ? null : jsonEncode(body),
      ),
    );
    if (decoded is Map<String, dynamic>) {
      return decoded;
    }
    throw ApiException(
      statusCode: 0,
      error: 'invalid_response',
      message: 'Expected JSON object from ${uri.path}',
      uri: uri,
    );
  }

  Future<dynamic> _sendAndDecode(
    Uri uri,
    Future<http.Response> Function() requestFn,
  ) async {
    final http.Response response;
    try {
      response = await requestFn().timeout(requestTimeout);
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException(
        statusCode: 0,
        error: 'network_error',
        message:
            'Cannot reach Tafaron backend at $baseUrl ($e). Ensure the Go server is running (e.g. make run or make dev).',
        uri: uri,
      );
    }

    if (response.statusCode >= 400) {
      throw _parseErrorResponse(response, uri);
    }

    final rawBody = _decodeBody(response);
    final trimmedBody = rawBody.trim();
    if (trimmedBody.isEmpty) {
      return null;
    }
    if (trimmedBody.startsWith('<')) {
      throw ApiException(
        statusCode: response.statusCode,
        error: 'unexpected_html',
        message:
            'Server at $baseUrl returned HTML instead of JSON. Check that Backend Server points to the Go API (e.g. http://localhost:8080).',
        uri: uri,
      );
    }

    try {
      return jsonDecode(rawBody);
    } catch (e) {
      throw ApiException(
        statusCode: response.statusCode,
        error: 'invalid_json',
        message: 'Failed to parse JSON response: $e',
        uri: uri,
      );
    }
  }

  String _decodeBody(http.Response response) {
    if (response.bodyBytes.isNotEmpty) {
      return utf8.decode(response.bodyBytes, allowMalformed: true);
    }
    return response.body;
  }

  ApiException _parseErrorResponse(http.Response response, Uri uri) {
    final body = _decodeBody(response).trim();
    if (body.isNotEmpty) {
      try {
        final decoded = jsonDecode(body);
        if (decoded is Map<String, dynamic>) {
          final error = decoded['error'] as String?;
          final message = decoded['message'] as String?;
          return ApiException(
            statusCode: response.statusCode,
            error: (error != null && error.isNotEmpty)
                ? error
                : (response.reasonPhrase ?? 'HTTP ${response.statusCode}'),
            message: message,
            uri: uri,
          );
        }
      } catch (_) {
        // Fall through to raw body message when response is not JSON.
      }
    }
    return ApiException(
      statusCode: response.statusCode,
      error: response.reasonPhrase ?? 'HTTP ${response.statusCode}',
      message: body.isNotEmpty ? body : null,
      uri: uri,
    );
  }

  static const Map<String, String> _defaultHeaders = <String, String>{
    'Accept': 'application/json',
  };

  static const Map<String, String> _jsonPostHeaders = <String, String>{
    'Accept': 'application/json',
    'Content-Type': 'application/json',
  };

  /// Closes the underlying `http.Client` if owned by this instance.
  void close() {
    if (_ownsHttpClient) {
      _httpClient.close();
    }
  }
}
