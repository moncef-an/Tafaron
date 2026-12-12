import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../models/tafaron_models.dart';
import '../services/api_client.dart';
import '../services/match_ws_client.dart';

enum _PendingWsKind { state, actionResult }

class _PendingWsWaiter {
  _PendingWsWaiter(this.kind);

  final _PendingWsKind kind;
  final Completer<_WsOutcome> completer = Completer<_WsOutcome>();

  void complete(_WsOutcome outcome) {
    if (!completer.isCompleted) {
      completer.complete(outcome);
    }
  }
}

class _WsOutcome {
  const _WsOutcome({
    this.succeeded = false,
    this.serverError,
    this.shouldFallbackToRest = false,
  });

  final bool succeeded;
  final String? serverError;
  final bool shouldFallbackToRest;
}

/// Manages active match state, WebSocket streaming with automatic REST fallback,
/// deal score delta calculation, completed trick reconstruction, and metadata loading.
class MatchController extends ChangeNotifier {
  static const Duration _maxWsReconnectDelay = Duration(seconds: 16);

  factory MatchController({
    TafaronApiClient? apiClient,
    MatchWsClient? wsClient,
    String defaultPlayerId = TafaronApiClient.defaultPlayerId,
    Duration actionTimeout = const Duration(seconds: 10),
    Duration wsReconnectBaseDelay = const Duration(seconds: 1),
    int maxWsReconnectAttempts = 5,
    Duration roomPollInterval = const Duration(seconds: 2),
  }) {
    final effectiveApi = apiClient ?? TafaronApiClient();
    final effectiveWs =
        wsClient ?? MatchWsClient(baseUrl: effectiveApi.baseUrl);
    return MatchController._(
      effectiveApi,
      apiClient == null,
      effectiveWs,
      wsClient == null,
      defaultPlayerId,
      actionTimeout,
      wsReconnectBaseDelay,
      maxWsReconnectAttempts,
      roomPollInterval,
    );
  }

  MatchController._(
    this._apiClient,
    this._ownsApiClient,
    this._wsClient,
    this._ownsWsClient,
    this.defaultPlayerId,
    this._actionTimeout,
    this._wsReconnectBaseDelay,
    this._maxWsReconnectAttempts,
    this._roomPollInterval,
  ) {
    _wsSubscription = _wsClient.events.listen(_onWsEvent);
    _wsConnected = _wsClient.isConnected;
  }

  final TafaronApiClient _apiClient;
  final bool _ownsApiClient;
  final MatchWsClient _wsClient;
  final bool _ownsWsClient;
  final Duration _actionTimeout;
  final Duration _wsReconnectBaseDelay;
  final int _maxWsReconnectAttempts;
  final Duration _roomPollInterval;
  final String defaultPlayerId;

  StreamSubscription<WsInboundEvent>? _wsSubscription;
  _PendingWsWaiter? _pendingWsWaiter;
  Timer? _wsReconnectTimer;
  int _wsReconnectAttempts = 0;
  bool _wsReconnectInFlight = false;
  bool _intentionalWsDisconnect = false;
  bool _autoReconnectEligible = false;

  String? _onlinePlayerId;
  WebSocketChannel? _roomWsChannel;
  StreamSubscription<dynamic>? _roomWsSubscription;
  Timer? _roomPollTimer;
  bool _roomWsConnected = false;
  bool _roomPollInFlight = false;
  int _roomSessionGeneration = 0;

  MatchStateModel? _matchState;
  RulesModel? _rules;
  List<PlayerStatsModel> _playerStats = const <PlayerStatsModel>[];
  List<MatchSummaryModel> _matchHistory = const <MatchSummaryModel>[];
  MatchDetailModel? _selectedMatchDetail;
  RoomModel? _currentRoom;
  List<RoomModel> _publicRooms = const <RoomModel>[];

  List<BotEventModel> _recentBotEvents = const <BotEventModel>[];
  List<TrickCardModel> _lastCompletedTrick = const <TrickCardModel>[];
  int? _lastCompletedTrickWinner;

  int? _humanPosition;
  int? _trackedDealNumber;
  Map<String, int> _dealStartScores = const <String, int>{};
  Map<String, int>? _lastKnownCumulativeScores;

  int _busyOperations = 0;
  int _matchSessionGeneration = 0;
  bool _actionInFlight = false;
  String? _errorMessage;
  String? _rulesError;
  String? _statsError;
  String? _historyError;
  String? _matchDetailError;
  String? _roomsError;
  bool _wsConnected = false;
  bool _disposed = false;

  MatchStateModel? get matchState => _matchState;
  RulesModel? get rules => _rules;
  List<PlayerStatsModel> get playerStats => _playerStats;
  List<MatchSummaryModel> get matchHistory => _matchHistory;
  MatchDetailModel? get selectedMatchDetail => _selectedMatchDetail;
  RoomModel? get currentRoom => _currentRoom;
  List<RoomModel> get publicRooms => _publicRooms;

  List<BotEventModel> get recentBotEvents => _recentBotEvents;
  List<TrickCardModel> get lastCompletedTrick => _lastCompletedTrick;

  /// Winner seat (`0..3`) of the latest trick, reconstructed when backend omits `last_trick_winner`.
  int? get lastCompletedTrickWinner =>
      _matchState?.lastTrickWinner ?? _lastCompletedTrickWinner;

  bool get isBusy => _busyOperations > 0;
  String? get errorMessage => _errorMessage;
  String? get rulesError => _rulesError;
  String? get statsError => _statsError;
  String? get historyError => _historyError;
  String? get matchDetailError => _matchDetailError;
  String? get roomsError => _roomsError;
  bool get wsConnected => _wsConnected;
  bool get isDisposed => _disposed;

  /// Human seat (`0=North`..`3=West`), inferred from `opponent_card_counts`
  /// or remembered across `match_finished`.
  int? get humanPosition =>
      _matchState?.inferredHumanPosition ?? _humanPosition;

  String get humanSeatName => TafaronSeat.nameOf(humanPosition ?? 0);

  bool get isWaitingContract => _matchState?.isWaitingContract ?? false;
  bool get isPlayingDeal => _matchState?.isPlayingDeal ?? false;
  bool get isDealFinished => _matchState?.isDealFinished ?? false;
  bool get isMatchFinished => _matchState?.isMatchFinished ?? false;

  bool get isHumanAnnouncer =>
      _matchState != null &&
      humanPosition != null &&
      _matchState!.announcer == humanPosition;

  bool get canHumanSelectContract => isWaitingContract && isHumanAnnouncer;

  bool get isReussite =>
      _matchState?.activeContract?.slug == TafaronContract.reussite.slug;

  /// Snapshot of `cumulative_scores` captured at the start of the active deal.
  Map<String, int> get dealStartScores => _dealStartScores;

  /// Client-computed score delta for the finished deal (`cumulative_scores - dealStartScores`).
  ///
  /// Fixes backend quirk #2 where `last_deal_scores` is omitted on deal 1 and
  /// off-by-one on subsequent deals. Returns `null` unless `status == 'deal_finished'`.
  Map<String, int>? get currentDealScoreDelta {
    final state = _matchState;
    if (state == null || !state.isDealFinished) {
      return null;
    }
    final delta = <String, int>{};
    for (final seat in TafaronSeat.names) {
      final endScore = state.cumulativeScores[seat] ?? 0;
      final startScore = _dealStartScores[seat] ?? 0;
      delta[seat] = endScore - startScore;
    }
    return Map<String, int>.unmodifiable(delta);
  }

  /// Clears any displayed [errorMessage] and scoped feature errors.
  void clearError() {
    if (_disposed ||
        (_errorMessage == null &&
            _rulesError == null &&
            _statsError == null &&
            _historyError == null &&
            _matchDetailError == null &&
            _roomsError == null)) {
      return;
    }
    _errorMessage = null;
    _rulesError = null;
    _statsError = null;
    _historyError = null;
    _matchDetailError = null;
    _roomsError = null;
    _notifySafely();
  }

  /// Clears scoped feature errors without clearing active match [errorMessage].
  void clearFeatureErrors() {
    if (_disposed ||
        (_rulesError == null &&
            _statsError == null &&
            _historyError == null &&
            _matchDetailError == null &&
            _roomsError == null)) {
      return;
    }
    _rulesError = null;
    _statsError = null;
    _historyError = null;
    _matchDetailError = null;
    _roomsError = null;
    _notifySafely();
  }

  /// Clears [statsError].
  void clearStatsError() {
    if (_disposed || _statsError == null) {
      return;
    }
    _statsError = null;
    _notifySafely();
  }

  /// Clears [historyError].
  void clearHistoryError() {
    if (_disposed || _historyError == null) {
      return;
    }
    _historyError = null;
    _notifySafely();
  }

  /// Creates a new match via REST and connects the live WebSocket stream.
  Future<bool> createMatch({
    String mode = 'standard_24',
    String? category,
    String? playerName,
    int? playerPosition,
    String? botDifficulty,
  }) async {
    if (_disposed || _actionInFlight) {
      return false;
    }
    _stopRoomSync();
    _onlinePlayerId = null;
    _actionInFlight = true;
    final generation = ++_matchSessionGeneration;
    _beginBusy();
    _errorMessage = null;
    _notifySafely();

    try {
      _cancelWsReconnectTimer();
      _wsReconnectAttempts = 0;
      _autoReconnectEligible = false;
      _intentionalWsDisconnect = true;
      try {
        await _wsClient.disconnect(emitDisconnected: false);
      } finally {
        _intentionalWsDisconnect = false;
      }
      if (_disposed || generation != _matchSessionGeneration) {
        return false;
      }

      _resetMatchTracking(initialHumanPosition: playerPosition);
      final state = await _apiClient.createMatch(
        mode: mode,
        category: category,
        playerName: playerName,
        playerPosition: playerPosition,
        botDifficulty: botDifficulty,
      );
      if (_disposed || generation != _matchSessionGeneration) {
        return false;
      }

      _applyMatchState(state);
      _notifySafely();

      await _connectWsBestEffort(state.matchId);
      return !_disposed && generation == _matchSessionGeneration;
    } on ApiException catch (e) {
      if (!_disposed && generation == _matchSessionGeneration) {
        _errorMessage = e.displayMessage;
      }
      return false;
    } catch (e) {
      if (!_disposed && generation == _matchSessionGeneration) {
        _errorMessage = e.toString();
      }
      return false;
    } finally {
      _actionInFlight = false;
      _endBusy();
      _notifySafely();
    }
  }

  /// Attaches the controller to an existing [matchId] via REST + WebSocket.
  Future<bool> attachToMatch(String matchId) async {
    if (_disposed || _actionInFlight) {
      return false;
    }
    _stopRoomSync();
    _onlinePlayerId = null;
    _actionInFlight = true;
    _beginBusy();
    _errorMessage = null;
    _notifySafely();

    try {
      return await _attachToMatchInternal(matchId);
    } on ApiException catch (e) {
      if (!_disposed) {
        _errorMessage = e.displayMessage;
      }
      return false;
    } catch (e) {
      if (!_disposed) {
        _errorMessage = e.toString();
      }
      return false;
    } finally {
      _actionInFlight = false;
      _endBusy();
      _notifySafely();
    }
  }

  Future<bool> _attachToMatchInternal(
    String matchId, {
    String? onlinePlayerId,
  }) async {
    _stopRoomSync();
    final generation = ++_matchSessionGeneration;
    _cancelWsReconnectTimer();
    _wsReconnectAttempts = 0;
    _autoReconnectEligible = false;
    _intentionalWsDisconnect = true;
    try {
      await _wsClient.disconnect(emitDisconnected: false);
    } finally {
      _intentionalWsDisconnect = false;
    }
    if (_disposed || generation != _matchSessionGeneration) {
      return false;
    }

    _onlinePlayerId = onlinePlayerId;
    _resetMatchTracking();
    final state = await _apiClient.getMatchState(
      matchId,
      playerId: onlinePlayerId,
    );
    if (_disposed || generation != _matchSessionGeneration) {
      return false;
    }

    _applyMatchState(state);
    _notifySafely();

    await _connectWsBestEffort(matchId);
    return !_disposed && generation == _matchSessionGeneration;
  }

  /// Attempts to (re)connect the WebSocket for the active match and syncs state.
  Future<bool> reconnectWebSocket() async {
    final matchId = _matchState?.matchId;
    if (_disposed || matchId == null || matchId.isEmpty) {
      return false;
    }
    _cancelWsReconnectTimer();
    final generation = _matchSessionGeneration;
    await _reconnectAndSyncState(matchId: matchId, generation: generation);
    _notifySafely();
    return !_disposed && generation == _matchSessionGeneration && _wsConnected;
  }

  /// Disconnects from the active match and clears match state.
  Future<void> leaveMatch() async {
    if (_disposed) {
      return;
    }
    _stopRoomSync();
    _onlinePlayerId = null;
    final generation = ++_matchSessionGeneration;
    _cancelWsReconnectTimer();
    _wsReconnectAttempts = 0;
    _autoReconnectEligible = false;
    _intentionalWsDisconnect = true;
    _cancelPendingWaiterWithFallback(shouldFallbackToRest: false);
    try {
      await _wsClient.disconnect(emitDisconnected: false);
    } finally {
      _intentionalWsDisconnect = false;
    }
    if (_disposed || generation != _matchSessionGeneration) {
      return;
    }
    _wsConnected = false;
    _matchState = null;
    _currentRoom = null;
    _resetMatchTracking();
    _errorMessage = null;
    _notifySafely();
  }

  /// Creates an online multiplayer room (`visibility`: `'public'` or `'private'`).
  Future<RoomModel?> createOnlineRoom({
    required String visibility,
    String? playerId,
    required String playerName,
    String mode = 'standard_24',
  }) async {
    if (_disposed || _actionInFlight) {
      return null;
    }
    _stopRoomSync();
    final activePlayerId = playerId ?? defaultPlayerId;
    _actionInFlight = true;
    _beginBusy();
    _errorMessage = null;
    _notifySafely();

    try {
      final room = await _apiClient.createRoom(
        visibility: visibility,
        playerId: activePlayerId,
        playerName: playerName,
        mode: mode,
      );
      if (_disposed) {
        return null;
      }
      _onlinePlayerId = activePlayerId;
      _currentRoom = room;
      if (room.hasMatchStarted) {
        await _attachToMatchInternal(
          room.matchId!,
          onlinePlayerId: activePlayerId,
        );
      } else {
        _startRoomSync(room.roomId, activePlayerId);
      }
      return room;
    } on ApiException catch (e) {
      if (!_disposed) {
        _errorMessage = e.displayMessage;
      }
      return null;
    } catch (e) {
      if (!_disposed) {
        _errorMessage = e.toString();
      }
      return null;
    } finally {
      _actionInFlight = false;
      _endBusy();
      _notifySafely();
    }
  }

  /// Searches for or creates an open public room via matchmaking.
  Future<RoomModel?> matchmakePublic({
    String? playerId,
    required String playerName,
    String mode = 'standard_24',
  }) async {
    if (_disposed || _actionInFlight) {
      return null;
    }
    _stopRoomSync();
    final activePlayerId = playerId ?? defaultPlayerId;
    _actionInFlight = true;
    _beginBusy();
    _errorMessage = null;
    _notifySafely();

    try {
      final room = await _apiClient.matchmakePublicRoom(
        playerId: activePlayerId,
        playerName: playerName,
        mode: mode,
      );
      if (_disposed) {
        return null;
      }
      _onlinePlayerId = activePlayerId;
      _currentRoom = room;
      if (room.hasMatchStarted) {
        await _attachToMatchInternal(
          room.matchId!,
          onlinePlayerId: activePlayerId,
        );
      } else {
        _startRoomSync(room.roomId, activePlayerId);
      }
      return room;
    } on ApiException catch (e) {
      if (!_disposed) {
        _errorMessage = e.displayMessage;
      }
      return null;
    } catch (e) {
      if (!_disposed) {
        _errorMessage = e.toString();
      }
      return null;
    } finally {
      _actionInFlight = false;
      _endBusy();
      _notifySafely();
    }
  }

  /// Refreshes the list of open public rooms.
  Future<List<RoomModel>> refreshPublicRooms() async {
    if (_disposed) {
      return const <RoomModel>[];
    }
    _beginBusy();
    _roomsError = null;
    _notifySafely();

    try {
      final rooms = List<RoomModel>.unmodifiable(
        await _apiClient.listPublicRooms(),
      );
      if (_disposed) {
        return const <RoomModel>[];
      }
      _publicRooms = rooms;
      return rooms;
    } on ApiException catch (e) {
      if (!_disposed) {
        _roomsError = e.displayMessage;
      }
      return const <RoomModel>[];
    } catch (e) {
      if (!_disposed) {
        _roomsError = e.toString();
      }
      return const <RoomModel>[];
    } finally {
      _endBusy();
      _notifySafely();
    }
  }

  /// Joins a room by shareable [code] with explicit client & server full-room checks.
  Future<RoomModel?> joinPrivateRoom({
    required String code,
    String? playerId,
    required String playerName,
  }) async {
    if (_disposed || _actionInFlight) {
      return null;
    }
    final trimmedCode = code.trim();
    if (trimmedCode.isEmpty) {
      _errorMessage = 'Please enter a room code to join.';
      _notifySafely();
      return null;
    }

    for (final known in _publicRooms) {
      if (known.code.toUpperCase() == trimmedCode.toUpperCase() &&
          known.playerCount >= 4) {
        _errorMessage =
            'Room is full (${known.playerCount}/4 players). Cannot join.';
        _notifySafely();
        return null;
      }
    }

    _stopRoomSync();
    final activePlayerId = playerId ?? defaultPlayerId;
    _actionInFlight = true;
    _beginBusy();
    _errorMessage = null;
    _notifySafely();

    try {
      final room = await _apiClient.joinRoomByCode(
        code: trimmedCode,
        playerId: activePlayerId,
        playerName: playerName,
      );
      if (_disposed) {
        return null;
      }
      if (room.playerCount > 4) {
        _errorMessage =
            'Room is full (${room.playerCount}/4 players). Maximum is 4.';
        return null;
      }
      _onlinePlayerId = activePlayerId;
      _currentRoom = room;
      if (room.hasMatchStarted) {
        await _attachToMatchInternal(
          room.matchId!,
          onlinePlayerId: activePlayerId,
        );
      } else {
        _startRoomSync(room.roomId, activePlayerId);
      }
      return room;
    } on ApiException catch (e) {
      if (!_disposed) {
        _errorMessage = e.displayMessage;
      }
      return null;
    } catch (e) {
      if (!_disposed) {
        _errorMessage = e.toString();
      }
      return null;
    } finally {
      _actionInFlight = false;
      _endBusy();
      _notifySafely();
    }
  }

  /// Polls the current room state and attaches to the match once `matchId` is set.
  Future<RoomModel?> refreshCurrentRoom() async {
    final room = _currentRoom;
    if (_disposed || _actionInFlight || room == null) {
      return null;
    }
    _actionInFlight = true;
    _beginBusy();
    _errorMessage = null;
    _notifySafely();

    try {
      final fresh = await _apiClient.getRoom(room.roomId);
      if (_disposed) {
        return null;
      }
      _currentRoom = fresh;
      if (fresh.hasMatchStarted) {
        await _attachToMatchInternal(
          fresh.matchId!,
          onlinePlayerId: _onlinePlayerId ?? defaultPlayerId,
        );
      }
      return fresh;
    } on ApiException catch (e) {
      if (!_disposed) {
        _errorMessage = e.displayMessage;
      }
      return null;
    } catch (e) {
      if (!_disposed) {
        _errorMessage = e.toString();
      }
      return null;
    } finally {
      _actionInFlight = false;
      _endBusy();
      _notifySafely();
    }
  }

  /// Starts the current room if and only if exactly 4 players are seated.
  Future<bool> startCurrentRoom({String? playerId}) async {
    final room = _currentRoom;
    if (_disposed || _actionInFlight || room == null) {
      return false;
    }
    if (room.playerCount < 4) {
      _errorMessage =
          'Cannot start without 4 players (${room.playerCount}/4 seated).';
      _notifySafely();
      return false;
    }
    if (room.playerCount > 4) {
      _errorMessage =
          'Room has too many players (${room.playerCount}/4). Maximum is 4.';
      _notifySafely();
      return false;
    }

    _actionInFlight = true;
    _beginBusy();
    _errorMessage = null;
    _notifySafely();

    try {
      final activePlayerId = playerId ?? _onlinePlayerId ?? defaultPlayerId;
      final started = await _apiClient.startRoom(
        roomId: room.roomId,
        playerId: activePlayerId,
      );
      if (_disposed) {
        return false;
      }
      _currentRoom = started;
      if (started.hasMatchStarted) {
        await _attachToMatchInternal(
          started.matchId!,
          onlinePlayerId: activePlayerId,
        );
      }
      return true;
    } on ApiException catch (e) {
      if (!_disposed) {
        _errorMessage = e.displayMessage;
      }
      return false;
    } catch (e) {
      if (!_disposed) {
        _errorMessage = e.toString();
      }
      return false;
    } finally {
      _actionInFlight = false;
      _endBusy();
      _notifySafely();
    }
  }

  /// Leaves the current online room and clears room state.
  Future<void> leaveCurrentRoom({String? playerId}) async {
    final room = _currentRoom;
    if (_disposed || room == null) {
      return;
    }
    _stopRoomSync();
    _beginBusy();
    _errorMessage = null;
    _notifySafely();

    try {
      await _apiClient.leaveRoom(
        roomId: room.roomId,
        playerId: playerId ?? _onlinePlayerId ?? defaultPlayerId,
      );
      if (!_disposed) {
        _currentRoom = null;
        _onlinePlayerId = null;
      }
    } on ApiException catch (e) {
      if (!_disposed) {
        _errorMessage = e.displayMessage;
      }
    } catch (e) {
      if (!_disposed) {
        _errorMessage = e.toString();
      }
    } finally {
      _endBusy();
      _notifySafely();
    }
  }

  /// Selects a contract (`slug`, ID, or display name from `unplayed_contracts`).
  Future<bool> selectContract(String contract) async {
    final state = _matchState;
    if (_disposed || _actionInFlight || state == null) {
      return false;
    }
    final generation = _matchSessionGeneration;
    final normalizedSlug = ContractMapper.toSlug(contract);
    return _runMatchAction(
      wsKind: _PendingWsKind.actionResult,
      wsSend: () => _wsClient.sendSelectContract(normalizedSlug),
      restFallback: () async {
        final resp = await _apiClient.selectContract(
          state.matchId,
          normalizedSlug,
          playerId: _onlinePlayerId,
        );
        if (_disposed || generation != _matchSessionGeneration) {
          return;
        }
        _applyActionResult(resp.botEvents, resp.matchState);
      },
    );
  }

  /// Plays [card] on the human player's turn.
  Future<bool> playCard(CardModel card) async {
    final state = _matchState;
    if (_disposed || _actionInFlight || state == null) {
      return false;
    }
    final generation = _matchSessionGeneration;
    return _runMatchAction(
      wsKind: _PendingWsKind.actionResult,
      wsSend: () => _wsClient.sendPlayCard(card),
      restFallback: () async {
        final resp = await _apiClient.playCard(
          state.matchId,
          card,
          playerId: _onlinePlayerId,
        );
        if (_disposed || generation != _matchSessionGeneration) {
          return;
        }
        _applyActionResult(
          resp.botEvents,
          resp.matchState,
          humanPlayedCard: card,
        );
      },
      humanPlayedCard: card,
    );
  }

  /// Passes the human player's turn in Réussite when `mustPass` is true.
  Future<bool> passReussite() async {
    final state = _matchState;
    if (_disposed || _actionInFlight || state == null) {
      return false;
    }
    final generation = _matchSessionGeneration;
    return _runMatchAction(
      wsKind: _PendingWsKind.actionResult,
      wsSend: _wsClient.sendPass,
      restFallback: () async {
        final resp = await _apiClient.passReussite(
          state.matchId,
          playerId: _onlinePlayerId,
        );
        if (_disposed || generation != _matchSessionGeneration) {
          return;
        }
        _applyActionResult(resp.botEvents, resp.matchState);
      },
    );
  }

  /// Advances from `deal_finished` to the next deal (or `match_finished`).
  Future<bool> nextDeal() async {
    final state = _matchState;
    if (_disposed || _actionInFlight || state == null) {
      return false;
    }
    final generation = _matchSessionGeneration;
    return _runMatchAction(
      wsKind: _PendingWsKind.state,
      wsSend: _wsClient.sendNextDeal,
      restFallback: () async {
        final nextState = await _apiClient.nextDeal(
          state.matchId,
          playerId: _onlinePlayerId,
        );
        if (_disposed || generation != _matchSessionGeneration) {
          return;
        }
        _applyMatchState(nextState);
      },
    );
  }

  /// Refreshes the active match state via WS (`get_state`) with REST fallback.
  Future<bool> refreshState() async {
    final state = _matchState;
    if (_disposed || _actionInFlight || state == null) {
      return false;
    }
    final generation = _matchSessionGeneration;
    return _runMatchAction(
      wsKind: _PendingWsKind.state,
      wsSend: _wsClient.sendGetState,
      restFallback: () async {
        final fresh = await _apiClient.getMatchState(
          state.matchId,
          playerId: _onlinePlayerId,
        );
        if (_disposed || generation != _matchSessionGeneration) {
          return;
        }
        _applyMatchState(fresh);
      },
    );
  }

  /// Loads game rules from `GET /api/v1/rules`.
  Future<RulesModel?> loadRules() async {
    if (_disposed) {
      return null;
    }
    _beginBusy();
    _rulesError = null;
    _notifySafely();
    try {
      final loaded = await _apiClient.getRules();
      if (_disposed) {
        return null;
      }
      _rules = loaded;
      return loaded;
    } on ApiException catch (e) {
      if (!_disposed) {
        _rulesError = e.displayMessage;
      }
      return null;
    } catch (e) {
      if (!_disposed) {
        _rulesError = e.toString();
      }
      return null;
    } finally {
      _endBusy();
      _notifySafely();
    }
  }

  /// Loads player statistics (`playerId` defaults to `'human-1'`).
  Future<List<PlayerStatsModel>> loadStats({
    String? playerId,
    String? category,
  }) async {
    if (_disposed) {
      return const <PlayerStatsModel>[];
    }
    final targetPlayer = playerId ?? defaultPlayerId;
    _beginBusy();
    _statsError = null;
    _notifySafely();
    try {
      final List<PlayerStatsModel> loaded;
      if (category != null && category.isNotEmpty) {
        final single = await _apiClient.getPlayerStats(
          playerId: targetPlayer,
          category: category,
        );
        loaded = List<PlayerStatsModel>.unmodifiable(<PlayerStatsModel>[
          single,
        ]);
      } else {
        loaded = List<PlayerStatsModel>.unmodifiable(
          await _apiClient.getAllPlayerStats(playerId: targetPlayer),
        );
      }
      if (_disposed) {
        return const <PlayerStatsModel>[];
      }
      _playerStats = loaded;
      return loaded;
    } on ApiException catch (e) {
      if (!_disposed) {
        _statsError = e.displayMessage;
      }
      return const <PlayerStatsModel>[];
    } catch (e) {
      if (!_disposed) {
        _statsError = e.toString();
      }
      return const <PlayerStatsModel>[];
    } finally {
      _endBusy();
      _notifySafely();
    }
  }

  /// Loads recent historical matches (`playerId` defaults to `'human-1'`).
  Future<List<MatchSummaryModel>> loadHistory({
    String? playerId,
    int limit = 20,
    int offset = 0,
  }) async {
    if (_disposed) {
      return const <MatchSummaryModel>[];
    }
    final targetPlayer = playerId ?? defaultPlayerId;
    _beginBusy();
    _historyError = null;
    _notifySafely();
    try {
      final loaded = List<MatchSummaryModel>.unmodifiable(
        await _apiClient.getPlayerMatchHistory(
          playerId: targetPlayer,
          limit: limit,
          offset: offset,
        ),
      );
      if (_disposed) {
        return const <MatchSummaryModel>[];
      }
      _matchHistory = loaded;
      return loaded;
    } on ApiException catch (e) {
      if (!_disposed) {
        _historyError = e.displayMessage;
      }
      return const <MatchSummaryModel>[];
    } catch (e) {
      if (!_disposed) {
        _historyError = e.toString();
      }
      return const <MatchSummaryModel>[];
    } finally {
      _endBusy();
      _notifySafely();
    }
  }

  /// Loads deal-by-deal history for a specific completed match.
  Future<MatchDetailModel?> loadMatchDetail(String matchId) async {
    if (_disposed) {
      return null;
    }
    _beginBusy();
    _matchDetailError = null;
    _notifySafely();
    try {
      final detail = await _apiClient.getMatchHistory(matchId);
      if (_disposed) {
        return null;
      }
      _selectedMatchDetail = detail;
      return detail;
    } on ApiException catch (e) {
      if (!_disposed) {
        _matchDetailError = e.displayMessage;
      }
      return null;
    } catch (e) {
      if (!_disposed) {
        _matchDetailError = e.toString();
      }
      return null;
    } finally {
      _endBusy();
      _notifySafely();
    }
  }

  CardModel? _pendingHumanPlayedCard;

  Future<bool> _runMatchAction({
    required _PendingWsKind wsKind,
    required VoidCallback wsSend,
    required Future<void> Function() restFallback,
    CardModel? humanPlayedCard,
  }) async {
    final generation = _matchSessionGeneration;
    _actionInFlight = true;
    _beginBusy();
    _errorMessage = null;
    _notifySafely();

    try {
      if (_wsConnected && _wsClient.isConnected) {
        final waiter = _PendingWsWaiter(wsKind);
        _pendingWsWaiter = waiter;
        _pendingHumanPlayedCard = humanPlayedCard;

        var sendFailed = false;
        try {
          wsSend();
        } catch (_) {
          sendFailed = true;
        }

        if (!sendFailed) {
          final outcome = await waiter.completer.future.timeout(
            _actionTimeout,
            onTimeout: () => const _WsOutcome(shouldFallbackToRest: true),
          );
          if (identical(_pendingWsWaiter, waiter)) {
            _pendingWsWaiter = null;
            _pendingHumanPlayedCard = null;
          }
          if (_disposed || generation != _matchSessionGeneration) {
            return false;
          }
          if (outcome.succeeded) {
            return true;
          }
          if (outcome.serverError != null) {
            _errorMessage = outcome.serverError;
            return false;
          }
          if (!outcome.shouldFallbackToRest) {
            return false;
          }
          // Transport error / disconnect / timeout: drop WS and fall back to REST.
          _wsConnected = false;
        } else {
          if (identical(_pendingWsWaiter, waiter)) {
            _pendingWsWaiter = null;
            _pendingHumanPlayedCard = null;
          }
          if (_disposed || generation != _matchSessionGeneration) {
            return false;
          }
          _wsConnected = false;
        }
      }

      if (_disposed || generation != _matchSessionGeneration) {
        return false;
      }

      await restFallback();
      return !_disposed && generation == _matchSessionGeneration;
    } on ApiException catch (e) {
      if (!_disposed && generation == _matchSessionGeneration) {
        _errorMessage = e.displayMessage;
      }
      return false;
    } catch (e) {
      if (!_disposed && generation == _matchSessionGeneration) {
        _errorMessage = e.toString();
      }
      return false;
    } finally {
      _pendingHumanPlayedCard = null;
      _actionInFlight = false;
      _endBusy();
      _notifySafely();
    }
  }

  Future<void> _connectWsBestEffort(String matchId) async {
    try {
      await _wsClient.connect(matchId, playerId: _onlinePlayerId);
      if (!_disposed) {
        _wsConnected = _wsClient.isConnected;
      }
    } catch (_) {
      if (!_disposed) {
        _wsConnected = false;
      }
    }
  }

  void _startRoomSync(String roomId, String activePlayerId) {
    _stopRoomSync();
    final roomGen = _roomSessionGeneration;
    _connectRoomWsBestEffort(roomId, roomGen, activePlayerId);
    _roomPollTimer = Timer.periodic(_roomPollInterval, (_) {
      unawaited(_pollWaitingRoom(roomId, roomGen, activePlayerId));
    });
  }

  void _stopRoomSync() {
    _roomSessionGeneration++;
    _roomPollTimer?.cancel();
    _roomPollTimer = null;
    _roomWsConnected = false;
    _roomPollInFlight = false;
    unawaited(_roomWsSubscription?.cancel());
    _roomWsSubscription = null;
    final ch = _roomWsChannel;
    _roomWsChannel = null;
    if (ch != null) {
      unawaited(ch.sink.close().catchError((_) {}));
    }
  }

  void _connectRoomWsBestEffort(
    String roomId,
    int roomGen,
    String activePlayerId,
  ) {
    try {
      final uri = TafaronApiClient.buildRoomWebSocketUri(
        _apiClient.baseUrl,
        roomId,
      );
      final channel = _wsClient.channelFactory(uri);
      _roomWsChannel = channel;
      _roomWsSubscription = channel.stream.listen(
        (raw) {
          if (_disposed || roomGen != _roomSessionGeneration) {
            return;
          }
          _handleRoomWsMessage(raw, roomGen, activePlayerId);
        },
        onError: (_) {
          if (roomGen == _roomSessionGeneration) {
            _roomWsConnected = false;
          }
        },
        onDone: () {
          if (roomGen == _roomSessionGeneration) {
            _roomWsConnected = false;
          }
        },
      );
      unawaited(
        channel.ready
            .then((_) {
              if (!_disposed && roomGen == _roomSessionGeneration) {
                _roomWsConnected = true;
              }
            })
            .catchError((_) {
              if (roomGen == _roomSessionGeneration) {
                _roomWsConnected = false;
              }
            }),
      );
    } catch (_) {
      _roomWsConnected = false;
    }
  }

  void _handleRoomWsMessage(Object? raw, int roomGen, String activePlayerId) {
    if (_disposed || roomGen != _roomSessionGeneration) {
      return;
    }
    try {
      final dynamic decoded = raw is String
          ? jsonDecode(raw)
          : (raw is List<int> ? jsonDecode(utf8.decode(raw)) : raw);
      if (decoded is! Map) {
        return;
      }
      final map = decoded is Map<String, dynamic>
          ? decoded
          : decoded.map((k, v) => MapEntry(k.toString(), v));
      final event = RoomWsEventModel.fromJson(map);
      if (event.room != null) {
        _currentRoom = event.room;
      }
      final matchId = event.matchId ?? event.room?.matchId;
      if ((event.type == 'room_started' ||
              (event.room?.hasMatchStarted ?? false)) &&
          matchId != null &&
          matchId.isNotEmpty) {
        unawaited(
          _attachToMatchInternal(matchId, onlinePlayerId: activePlayerId),
        );
        return;
      }
      _notifySafely();
    } catch (_) {
      // Ignore malformed room frames; polling fallback continues cleanly.
    }
  }

  Future<void> _pollWaitingRoom(
    String roomId,
    int roomGen,
    String activePlayerId,
  ) async {
    if (_disposed ||
        roomGen != _roomSessionGeneration ||
        _roomWsConnected ||
        _roomPollInFlight ||
        _actionInFlight) {
      return;
    }
    final current = _currentRoom;
    if (current == null || current.roomId != roomId || !current.isWaiting) {
      return;
    }

    _roomPollInFlight = true;
    try {
      final fresh = await _apiClient.getRoom(roomId);
      if (_disposed || roomGen != _roomSessionGeneration) {
        return;
      }
      _currentRoom = fresh;
      if (fresh.hasMatchStarted) {
        await _attachToMatchInternal(
          fresh.matchId!,
          onlinePlayerId: activePlayerId,
        );
        return;
      }
      _notifySafely();
    } catch (_) {
      // Background polling errors do not overwrite user-visible errors.
    } finally {
      _roomPollInFlight = false;
    }
  }

  void _onWsEvent(WsInboundEvent event) {
    if (_disposed) {
      return;
    }
    switch (event) {
      case WsConnectionStatusEvent(:final status):
        final connected = status == WsConnectionStatus.connected;
        final changed = _wsConnected != connected;
        _wsConnected = connected;
        if (connected) {
          _autoReconnectEligible = true;
          _wsReconnectAttempts = 0;
          _cancelWsReconnectTimer();
        } else {
          _cancelPendingWaiterWithFallback();
          if (status == WsConnectionStatus.disconnected ||
              status == WsConnectionStatus.error) {
            _scheduleWsReconnectIfNeeded();
          }
        }
        if (changed) {
          _notifySafely();
        }

      case WsStateEvent(:final matchState):
        _applyMatchState(matchState);
        final waiter = _pendingWsWaiter;
        if (waiter != null && waiter.kind == _PendingWsKind.state) {
          _pendingWsWaiter = null;
          _pendingHumanPlayedCard = null;
          waiter.complete(const _WsOutcome(succeeded: true));
        }
        _notifySafely();

      case WsActionResultEvent(:final botEvents, :final matchState):
        _applyActionResult(
          botEvents,
          matchState,
          humanPlayedCard: _pendingHumanPlayedCard,
        );
        final waiter = _pendingWsWaiter;
        if (waiter != null && waiter.kind == _PendingWsKind.actionResult) {
          _pendingWsWaiter = null;
          _pendingHumanPlayedCard = null;
          waiter.complete(const _WsOutcome(succeeded: true));
        }
        _notifySafely();

      case WsErrorEvent(:final message, :final isTransportError):
        if (isTransportError) {
          _wsConnected = false;
          _cancelPendingWaiterWithFallback();
          _scheduleWsReconnectIfNeeded();
          _notifySafely();
          return;
        }
        _errorMessage = message;
        final waiter = _pendingWsWaiter;
        if (waiter != null) {
          _pendingWsWaiter = null;
          _pendingHumanPlayedCard = null;
          waiter.complete(_WsOutcome(serverError: message));
        }
        _notifySafely();
    }
  }

  void _applyActionResult(
    List<BotEventModel> botEvents,
    MatchStateModel nextState, {
    CardModel? humanPlayedCard,
  }) {
    final prevState = _matchState;
    _recentBotEvents = List<BotEventModel>.unmodifiable(botEvents);
    _reconstructCompletedTrick(
      prevState: prevState,
      nextState: nextState,
      botEvents: botEvents,
      explicitHumanCard: humanPlayedCard,
    );
    _applyMatchState(nextState, preserveBotContext: true);
  }

  void _applyMatchState(
    MatchStateModel nextState, {
    bool preserveBotContext = false,
  }) {
    final inferred = nextState.inferredHumanPosition;
    if (inferred != null) {
      _humanPosition = inferred;
    }

    final dealChanged =
        !nextState.isMatchFinished &&
        nextState.currentDeal > 0 &&
        _trackedDealNumber != nextState.currentDeal;

    if (dealChanged) {
      _trackedDealNumber = nextState.currentDeal;
      if (nextState.isDealFinished) {
        _dealStartScores = _lastKnownCumulativeScores ?? const <String, int>{};
      } else {
        _dealStartScores = Map<String, int>.unmodifiable(
          nextState.cumulativeScores,
        );
      }
      if (!preserveBotContext) {
        _recentBotEvents = const <BotEventModel>[];
      }
      _lastCompletedTrick = const <TrickCardModel>[];
      _lastCompletedTrickWinner = null;
    } else if (nextState.isMatchFinished) {
      _trackedDealNumber = null;
    }

    if (nextState.cumulativeScores.isNotEmpty) {
      _lastKnownCumulativeScores = Map<String, int>.unmodifiable(
        nextState.cumulativeScores,
      );
    }

    _matchState = nextState;
  }

  void _reconstructCompletedTrick({
    required MatchStateModel? prevState,
    required MatchStateModel nextState,
    required List<BotEventModel> botEvents,
    CardModel? explicitHumanCard,
  }) {
    final contractSlug =
        nextState.activeContract?.slug ?? prevState?.activeContract?.slug;
    if (contractSlug == TafaronContract.reussite.slug) {
      _lastCompletedTrick = const <TrickCardModel>[];
      _lastCompletedTrickWinner = null;
      return;
    }

    final workingTrick = List<TrickCardModel>.from(
      prevState?.currentTrick ?? const <TrickCardModel>[],
    );

    final humanPos =
        prevState?.inferredHumanPosition ??
        nextState.inferredHumanPosition ??
        _humanPosition;

    final playedHumanCard =
        explicitHumanCard ?? _inferHumanCardPlayed(prevState, nextState);

    if (playedHumanCard != null && humanPos != null) {
      workingTrick.add(
        TrickCardModel(
          position: humanPos,
          player: TafaronSeat.nameOf(humanPos),
          card: playedHumanCard,
        ),
      );
      if (workingTrick.length == 4) {
        _recordCompletedTrick(workingTrick);
        workingTrick.clear();
      }
    }

    for (final evt in botEvents) {
      if (!evt.isCardPlayed || evt.card == null) {
        continue;
      }
      workingTrick.add(
        TrickCardModel(
          position: evt.position,
          player: evt.playerName.isNotEmpty
              ? evt.playerName
              : TafaronSeat.nameOf(evt.position),
          card: evt.card!,
        ),
      );
      if (workingTrick.length == 4) {
        _recordCompletedTrick(workingTrick);
        workingTrick.clear();
      }
    }
  }

  CardModel? _inferHumanCardPlayed(
    MatchStateModel? prevState,
    MatchStateModel nextState,
  ) {
    if (prevState == null) {
      return null;
    }
    if (prevState.humanHand.length != nextState.humanHand.length + 1) {
      return null;
    }
    for (final prevCard in prevState.humanHand) {
      final stillInHand = nextState.humanHand.any(
        (nextCard) => prevCard.sameCard(nextCard),
      );
      if (!stillInHand) {
        return prevCard;
      }
    }
    return null;
  }

  void _recordCompletedTrick(List<TrickCardModel> trick) {
    if (trick.length != 4) {
      return;
    }
    _lastCompletedTrick = List<TrickCardModel>.unmodifiable(trick);
    final leadSuit = TafaronSuit.canonical(trick.first.card.suit);
    var winner = trick.first.position;
    var bestRank = trick.first.card.rank;
    for (var i = 1; i < trick.length; i++) {
      final entry = trick[i];
      if (TafaronSuit.canonical(entry.card.suit) == leadSuit &&
          entry.card.rank > bestRank) {
        bestRank = entry.card.rank;
        winner = entry.position;
      }
    }
    _lastCompletedTrickWinner = winner;
  }

  void _resetMatchTracking({int? initialHumanPosition}) {
    _humanPosition =
        (initialHumanPosition != null &&
            TafaronSeat.isValid(initialHumanPosition))
        ? initialHumanPosition
        : null;
    _trackedDealNumber = null;
    _dealStartScores = const <String, int>{};
    _lastKnownCumulativeScores = null;
    _recentBotEvents = const <BotEventModel>[];
    _lastCompletedTrick = const <TrickCardModel>[];
    _lastCompletedTrickWinner = null;
  }

  void _cancelWsReconnectTimer() {
    _wsReconnectTimer?.cancel();
    _wsReconnectTimer = null;
  }

  void _scheduleWsReconnectIfNeeded() {
    if (_disposed ||
        _intentionalWsDisconnect ||
        !_autoReconnectEligible ||
        _wsReconnectInFlight) {
      return;
    }
    final state = _matchState;
    if (state == null || state.isMatchFinished) {
      return;
    }
    if (_wsReconnectTimer != null && _wsReconnectTimer!.isActive) {
      return;
    }
    if (_wsReconnectAttempts >= _maxWsReconnectAttempts) {
      return;
    }

    final attempt = _wsReconnectAttempts;
    _wsReconnectAttempts++;
    final shift = attempt.clamp(0, 30);
    final rawDelay = _wsReconnectBaseDelay * (1 << shift);
    final delay = rawDelay > _maxWsReconnectDelay
        ? _maxWsReconnectDelay
        : rawDelay;

    final generation = _matchSessionGeneration;
    final matchId = state.matchId;

    _wsReconnectTimer = Timer(delay, () {
      _wsReconnectTimer = null;
      unawaited(
        _performAutoReconnect(matchId: matchId, generation: generation),
      );
    });
  }

  Future<void> _performAutoReconnect({
    required String matchId,
    required int generation,
  }) async {
    if (_disposed ||
        _intentionalWsDisconnect ||
        generation != _matchSessionGeneration) {
      return;
    }
    final state = _matchState;
    if (state == null || state.matchId != matchId || state.isMatchFinished) {
      return;
    }

    await _reconnectAndSyncState(matchId: matchId, generation: generation);

    if (!_disposed &&
        !_intentionalWsDisconnect &&
        generation == _matchSessionGeneration &&
        !_wsConnected) {
      _scheduleWsReconnectIfNeeded();
    }
  }

  Future<void> _reconnectAndSyncState({
    required String matchId,
    required int generation,
  }) async {
    _wsReconnectInFlight = true;
    try {
      await _connectWsBestEffort(matchId);
      if (_disposed ||
          _intentionalWsDisconnect ||
          generation != _matchSessionGeneration) {
        return;
      }

      if (_wsConnected && _wsClient.isConnected) {
        _wsReconnectAttempts = 0;
        try {
          _wsClient.sendGetState();
        } catch (_) {
          _wsConnected = false;
          await refreshState();
        }
      } else {
        await refreshState();
      }
    } finally {
      _wsReconnectInFlight = false;
    }
  }

  void _cancelPendingWaiterWithFallback({bool shouldFallbackToRest = true}) {
    final waiter = _pendingWsWaiter;
    if (waiter != null) {
      _pendingWsWaiter = null;
      _pendingHumanPlayedCard = null;
      waiter.complete(_WsOutcome(shouldFallbackToRest: shouldFallbackToRest));
    }
  }

  void _beginBusy() {
    _busyOperations++;
  }

  void _endBusy() {
    if (_busyOperations > 0) {
      _busyOperations--;
    }
  }

  void _notifySafely() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    if (_disposed) {
      return;
    }
    _disposed = true;
    _intentionalWsDisconnect = true;
    _autoReconnectEligible = false;
    _stopRoomSync();
    _cancelWsReconnectTimer();
    _cancelPendingWaiterWithFallback(shouldFallbackToRest: false);
    unawaited(_wsSubscription?.cancel());
    _wsSubscription = null;
    if (_ownsWsClient) {
      unawaited(_wsClient.dispose());
    } else {
      unawaited(_wsClient.disconnect(emitDisconnected: false));
    }
    if (_ownsApiClient) {
      _apiClient.close();
    }
    super.dispose();
  }
}
