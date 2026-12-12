import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../models/tafaron_models.dart';
import 'api_client.dart';

/// Factory signature allowing unit tests to inject a fake [WebSocketChannel].
typedef WebSocketChannelFactory = WebSocketChannel Function(Uri uri);

/// Connection lifecycle state of [MatchWsClient].
enum WsConnectionStatus { disconnected, connecting, connected, error }

/// Base type for events emitted on [MatchWsClient.events].
@immutable
sealed class WsInboundEvent {
  const WsInboundEvent();

  /// Parses a raw server JSON payload (`state`, `action_result`, `error`).
  factory WsInboundEvent.fromJson(Map<String, dynamic> json) {
    final type = (json['type'] as String? ?? '').trim().toLowerCase();
    switch (type) {
      case 'state':
        final rawState = json['match_state'];
        if (rawState is Map<String, dynamic>) {
          return WsStateEvent(MatchStateModel.fromJson(rawState));
        }
        if (rawState is Map) {
          return WsStateEvent(
            MatchStateModel.fromJson(
              rawState.map((k, v) => MapEntry(k.toString(), v)),
            ),
          );
        }
        return const WsErrorEvent(
          message: 'Missing match_state in WebSocket state message',
        );

      case 'action_result':
        final rawState = json['match_state'];
        if (rawState is! Map) {
          return const WsErrorEvent(
            message: 'Missing match_state in WebSocket action_result message',
          );
        }
        final rawEvents = json['bot_events'];
        final botEvents = <BotEventModel>[];
        if (rawEvents is List) {
          for (final item in rawEvents) {
            if (item is Map<String, dynamic>) {
              botEvents.add(BotEventModel.fromJson(item));
            } else if (item is Map) {
              botEvents.add(
                BotEventModel.fromJson(
                  item.map((k, v) => MapEntry(k.toString(), v)),
                ),
              );
            }
          }
        }
        return WsActionResultEvent(
          action: (json['action'] as String?) ?? '',
          botEvents: List<BotEventModel>.unmodifiable(botEvents),
          matchState: MatchStateModel.fromJson(
            rawState is Map<String, dynamic>
                ? rawState
                : rawState.map((k, v) => MapEntry(k.toString(), v)),
          ),
        );

      case 'error':
        return WsErrorEvent(
          message: (json['error'] as String?) ?? 'Unknown WebSocket error',
        );

      default:
        return WsErrorEvent(message: 'Unknown WebSocket message type: $type');
    }
  }
}

/// Inbound `"state"` message carrying full [matchState].
@immutable
final class WsStateEvent extends WsInboundEvent {
  const WsStateEvent(this.matchState);

  final MatchStateModel matchState;
}

/// Inbound `"action_result"` message carrying [action], [botEvents], and [matchState].
@immutable
final class WsActionResultEvent extends WsInboundEvent {
  const WsActionResultEvent({
    required this.action,
    required this.matchState,
    this.botEvents = const <BotEventModel>[],
  });

  final String action;
  final List<BotEventModel> botEvents;
  final MatchStateModel matchState;
}

/// Inbound `"error"` payload from the backend or a stream transport failure.
@immutable
final class WsErrorEvent extends WsInboundEvent {
  const WsErrorEvent({
    required this.message,
    this.isTransportError = false,
    this.cause,
  });

  final String message;
  final bool isTransportError;
  final Object? cause;
}

/// Synthetic event emitted whenever the WebSocket connection status changes.
@immutable
final class WsConnectionStatusEvent extends WsInboundEvent {
  const WsConnectionStatusEvent(this.status, {this.reason});

  final WsConnectionStatus status;
  final String? reason;
}

/// WebSocket client for `/api/v1/matches/{match_id}/ws`.
class MatchWsClient {
  MatchWsClient({String? baseUrl, WebSocketChannelFactory? channelFactory})
    : baseUrl = TafaronApiClient.normalizeBaseUrl(
        baseUrl ?? TafaronApiClient.resolveDefaultBaseUrl(),
      ),
      _channelFactory = channelFactory ?? WebSocketChannel.connect;

  final String baseUrl;
  final WebSocketChannelFactory _channelFactory;

  final StreamController<WsInboundEvent> _eventsController =
      StreamController<WsInboundEvent>.broadcast();

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  WsConnectionStatus _status = WsConnectionStatus.disconnected;
  String? _currentMatchId;
  String? _currentPlayerId;
  bool _disposed = false;
  bool _manualDisconnect = false;

  /// Broadcast stream of server frames (`state`, `action_result`, `error`)
  /// and [WsConnectionStatusEvent] updates.
  Stream<WsInboundEvent> get events => _eventsController.stream;

  WsConnectionStatus get status => _status;
  bool get isConnected => _status == WsConnectionStatus.connected;
  String? get currentMatchId => _currentMatchId;
  WebSocketChannelFactory get channelFactory => _channelFactory;

  /// Opens a WebSocket connection for [matchId] and awaits handshake readiness.
  Future<void> connect(String matchId, {String? playerId}) async {
    if (_disposed) {
      throw StateError('MatchWsClient has been disposed');
    }

    await disconnect(emitDisconnected: false);
    if (_disposed) {
      return;
    }

    _manualDisconnect = false;
    _currentMatchId = matchId;
    _currentPlayerId = playerId?.trim();
    _setStatus(WsConnectionStatus.connecting);

    final wsUri = TafaronApiClient.buildWebSocketUri(
      baseUrl,
      matchId,
      playerId: _currentPlayerId,
    );
    final WebSocketChannel channel;
    try {
      channel = _channelFactory(wsUri);
    } catch (e) {
      _setStatus(WsConnectionStatus.error, reason: e.toString());
      _emit(
        WsErrorEvent(
          message: 'WebSocket connection failed: $e',
          isTransportError: true,
          cause: e,
        ),
      );
      rethrow;
    }

    _channel = channel;
    _subscription = channel.stream.listen(
      (raw) => _handleInboundRaw(channel, raw),
      onError: (Object error, StackTrace stackTrace) {
        if (!identical(_channel, channel) || _disposed) {
          return;
        }
        _setStatus(WsConnectionStatus.error, reason: error.toString());
        _emit(
          WsErrorEvent(
            message: error.toString(),
            isTransportError: true,
            cause: error,
          ),
        );
      },
      onDone: () {
        if (!identical(_channel, channel) || _disposed) {
          return;
        }
        _channel = null;
        _subscription = null;
        if (!_manualDisconnect && _status != WsConnectionStatus.error) {
          _setStatus(
            WsConnectionStatus.disconnected,
            reason: channel.closeReason ?? 'closed',
          );
        }
      },
    );

    try {
      await channel.ready;
    } catch (e) {
      if (identical(_channel, channel)) {
        await _subscription?.cancel();
        _subscription = null;
        _channel = null;
      }
      if (!_disposed) {
        _setStatus(WsConnectionStatus.error, reason: e.toString());
        _emit(
          WsErrorEvent(
            message: 'WebSocket handshake failed: $e',
            isTransportError: true,
            cause: e,
          ),
        );
      }
      rethrow;
    }

    if (_disposed || !identical(_channel, channel)) {
      await _subscription?.cancel();
      await channel.sink.close();
      return;
    }

    _setStatus(WsConnectionStatus.connected);
  }

  /// Requests the latest match state (`{"type": "get_state"}`).
  void sendGetState() {
    _sendJson(<String, dynamic>{'type': 'get_state'});
  }

  /// Selects a contract (`{"type": "select_contract", "contract": ...}`).
  ///
  /// Normalizes display names to canonical slugs before sending.
  void sendSelectContract(String contract) {
    _sendJson(<String, dynamic>{
      'type': 'select_contract',
      'contract': ContractMapper.toSlug(contract),
    });
  }

  /// Plays [card] (`{"type": "play_action", "action": "play", "card": ...}`).
  void sendPlayCard(CardModel card) {
    sendPlayAction(action: 'play', card: card);
  }

  /// Passes the turn in Réussite (`{"type": "play_action", "action": "pass"}`).
  void sendPass() {
    sendPlayAction(action: 'pass');
  }

  /// Sends a generic `play_action` (`"play"` or `"pass"`).
  void sendPlayAction({required String action, CardModel? card}) {
    _sendJson(<String, dynamic>{
      'type': 'play_action',
      'action': action,
      if (card != null) 'card': card.toJson(),
    });
  }

  /// Advances to the next deal (`{"type": "next_deal"}`).
  void sendNextDeal() {
    _sendJson(<String, dynamic>{'type': 'next_deal'});
  }

  /// Closes the current WebSocket connection cleanly.
  Future<void> disconnect({bool emitDisconnected = true}) async {
    _manualDisconnect = true;
    final sub = _subscription;
    final ch = _channel;
    _subscription = null;
    _channel = null;
    _currentMatchId = null;
    _currentPlayerId = null;

    if (sub != null) {
      await sub.cancel();
    }
    if (ch != null) {
      try {
        await ch.sink.close();
      } catch (_) {
        // Ignore close errors on already-terminated sockets.
      }
    }
    if (emitDisconnected &&
        !_disposed &&
        _status != WsConnectionStatus.disconnected) {
      _setStatus(WsConnectionStatus.disconnected);
    } else if (!_disposed) {
      _status = WsConnectionStatus.disconnected;
    }
  }

  /// Releases all resources and closes the broadcast event stream.
  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    await disconnect(emitDisconnected: false);
    await _eventsController.close();
  }

  void _sendJson(Map<String, dynamic> payload) {
    if (_disposed) {
      throw StateError('MatchWsClient has been disposed');
    }
    final ch = _channel;
    if (ch == null || _status != WsConnectionStatus.connected) {
      throw StateError('WebSocket is not connected');
    }
    final pid = _currentPlayerId;
    final outbound = (pid != null && pid.isNotEmpty)
        ? <String, dynamic>{...payload, 'player_id': pid}
        : payload;
    ch.sink.add(jsonEncode(outbound));
  }

  void _handleInboundRaw(WebSocketChannel source, Object? raw) {
    if (_disposed || !identical(_channel, source)) {
      return;
    }
    try {
      final dynamic decoded;
      if (raw is String) {
        decoded = jsonDecode(raw);
      } else if (raw is List<int>) {
        decoded = jsonDecode(utf8.decode(raw));
      } else if (raw is Map<String, dynamic>) {
        decoded = raw;
      } else {
        _emit(const WsErrorEvent(message: 'Unsupported WebSocket frame type'));
        return;
      }

      if (decoded is Map<String, dynamic>) {
        _emit(WsInboundEvent.fromJson(decoded));
      } else if (decoded is Map) {
        _emit(
          WsInboundEvent.fromJson(
            decoded.map((k, v) => MapEntry(k.toString(), v)),
          ),
        );
      } else {
        _emit(const WsErrorEvent(message: 'Expected JSON object frame'));
      }
    } catch (e) {
      _emit(
        WsErrorEvent(
          message: 'Failed to decode WebSocket message: $e',
          cause: e,
        ),
      );
    }
  }

  void _setStatus(WsConnectionStatus status, {String? reason}) {
    _status = status;
    _emit(WsConnectionStatusEvent(status, reason: reason));
  }

  void _emit(WsInboundEvent event) {
    if (!_disposed && !_eventsController.isClosed) {
      _eventsController.add(event);
    }
  }
}
