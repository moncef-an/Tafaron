import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tafaron_app/models/tafaron_models.dart';
import 'package:tafaron_app/services/api_client.dart';
import 'package:tafaron_app/services/match_ws_client.dart';
import 'package:tafaron_app/state/match_controller.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class _FakeWebSocketSink extends Fake implements WebSocketSink {
  _FakeWebSocketSink(this._outboundController, this.sentMessages, {this.onAdd});

  final StreamController<dynamic> _outboundController;
  final List<Map<String, dynamic>> sentMessages;
  final void Function(Map<String, dynamic> decoded)? onAdd;

  int? lastCloseCode;
  String? lastCloseReason;
  bool throwOnSend = false;

  @override
  void add(dynamic data) {
    if (throwOnSend) {
      throw StateError('Simulated sink write error');
    }
    if (data is String) {
      final decoded = jsonDecode(data) as Map<String, dynamic>;
      sentMessages.add(decoded);
      onAdd?.call(decoded);
    } else {
      _outboundController.add(data);
    }
  }

  @override
  void addError(Object error, [StackTrace? stackTrace]) {
    _outboundController.addError(error, stackTrace);
  }

  @override
  Future<void> addStream(Stream<dynamic> stream) =>
      _outboundController.addStream(stream);

  @override
  Future<void> get done => _outboundController.done;

  @override
  Future<void> close([int? closeCode, String? closeReason]) async {
    lastCloseCode = closeCode;
    lastCloseReason = closeReason;
    await _outboundController.close();
  }
}

class _FakeWebSocketChannel extends Fake implements WebSocketChannel {
  _FakeWebSocketChannel({
    Future<void>? readyFuture,
    void Function(Map<String, dynamic> message, _FakeWebSocketChannel channel)?
    onClientMessage,
  }) : _readyFuture = readyFuture ?? Future<void>.value() {
    _sink = _FakeWebSocketSink(
      _outboundToServer,
      sentMessages,
      onAdd: (msg) => onClientMessage?.call(msg, this),
    );
  }

  final StreamController<dynamic> _serverToClient =
      StreamController<dynamic>.broadcast();
  final StreamController<dynamic> _outboundToServer =
      StreamController<dynamic>.broadcast();
  final Future<void> _readyFuture;

  final List<Map<String, dynamic>> sentMessages = <Map<String, dynamic>>[];
  late final _FakeWebSocketSink _sink;

  bool closed = false;

  void pushJson(Map<String, dynamic> payload) {
    if (!_serverToClient.isClosed) {
      _serverToClient.add(jsonEncode(payload));
    }
  }

  void pushTransportError(Object error) {
    if (!_serverToClient.isClosed) {
      _serverToClient.addError(error);
    }
  }

  Future<void> closeFromServer([int? code, String? reason]) async {
    closed = true;
    await _serverToClient.close();
  }

  void failNextSend() {
    _sink.throwOnSend = true;
  }

  @override
  String? get protocol => null;

  @override
  int? get closeCode => _sink.lastCloseCode;

  @override
  String? get closeReason => _sink.lastCloseReason;

  @override
  Future<void> get ready => _readyFuture;

  @override
  Stream<dynamic> get stream => _serverToClient.stream;

  @override
  WebSocketSink get sink => _sink;
}

Map<String, dynamic> _cardJson(String suit, int rank) {
  return <String, dynamic>{
    'suit': suit,
    'rank': rank,
    'rank_name': TafaronRank.nameOf(rank),
    'short': '${TafaronRank.shortOf(rank)}${TafaronSuit.symbolOf(suit)}',
  };
}

Map<String, dynamic> _contractJson(TafaronContract contract) {
  return <String, dynamic>{
    'id': contract.id,
    'slug': contract.slug,
    'name': contract.displayName,
    'description': 'Description for ${contract.displayName}',
    'deal_points_formula': 'Formula',
    'total_deal_points': contract.totalPoints,
  };
}

http.Response _jsonResponse(Object body, [int statusCode = 200]) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    statusCode,
    headers: const <String, String>{
      'content-type': 'application/json; charset=utf-8',
    },
  );
}

void main() {
  group('Models & Null-Safe JSON Parsing', () {
    test('parses waiting_contract state with nullable fields', () {
      final state = MatchStateModel.fromJson(<String, dynamic>{
        'match_id': 'm-1',
        'mode': 'Quick (6 Deals)',
        'category': 'offline_player',
        'status': 'waiting_contract',
        'total_deals': 6,
        'current_deal': 1,
        'current_series': 1,
        'shuffler': 0,
        'announcer': 2,
        'active_contract': null,
        'unplayed_contracts': <String>[
          'Roi de cœur',
          'Les plis',
          'Les dames',
          'Les cœurs',
          'Réussite',
          'Salade',
        ],
        'current_turn': 2,
        'is_human_turn': false,
        'must_pass': false,
        'human_hand': <Map<String, dynamic>>[
          _cardJson('Cœur', 7),
          _cardJson('Pique', 8),
        ],
        'legal_plays': null,
        'opponent_card_counts': <String, int>{'North': 8, 'East': 8, 'West': 8},
        'current_trick': null,
        'last_trick_winner': null,
        'reussite_board': null,
        'cumulative_scores': <String, int>{
          'North': 0,
          'East': 0,
          'South': 0,
          'West': 0,
        },
        'last_deal_scores': null,
        'rankings': null,
        'winner': null,
      });

      expect(state.matchId, 'm-1');
      expect(state.isWaitingContract, isTrue);
      expect(state.activeContract, isNull);
      expect(state.legalPlays, isEmpty);
      expect(state.currentTrick, isEmpty);
      expect(state.rankings, isEmpty);
      expect(state.lastDealScores, isNull);
      expect(state.inferredHumanPosition, TafaronSeat.south);
      expect(state.unplayedContractTypes, hasLength(6));
      expect(state.humanHand.first.effectiveShort, 'R♥');
    });

    test('parses playing_deal state and infers all 4 human seats', () {
      for (var seat = 0; seat < 4; seat++) {
        final opponents = <String, int>{};
        for (var i = 0; i < 4; i++) {
          if (i != seat) {
            opponents[TafaronSeat.nameOf(i)] = 7;
          }
        }
        final state = MatchStateModel.fromJson(<String, dynamic>{
          'match_id': 'm-seat-$seat',
          'mode': 'Standard (24 Deals)',
          'category': 'offline_expert',
          'status': 'playing_deal',
          'total_deals': 24,
          'current_deal': 3,
          'current_series': 1,
          'shuffler': 0,
          'announcer': 1,
          'active_contract': _contractJson(TafaronContract.salade),
          'unplayed_contracts': <String>['Réussite'],
          'current_turn': seat,
          'is_human_turn': true,
          'must_pass': false,
          'human_hand': <Map<String, dynamic>>[_cardJson('Trèfle', 1)],
          'legal_plays': <Map<String, dynamic>>[_cardJson('Trèfle', 1)],
          'opponent_card_counts': opponents,
          'current_trick': <Map<String, dynamic>>[
            <String, dynamic>{
              'position': (seat + 3) % 4,
              'player': TafaronSeat.nameOf((seat + 3) % 4),
              'card': _cardJson('Trèfle', 4),
            },
          ],
          'cumulative_scores': <String, int>{
            'North': -5,
            'East': -10,
            'South': 0,
            'West': -25,
          },
        });

        expect(state.inferredHumanPosition, seat);
        expect(state.isPlayingDeal, isTrue);
        expect(
          state.isCardLegal(const CardModel(suit: 'Trèfle', rank: 1)),
          isTrue,
        );
        expect(
          state.isCardLegal(const CardModel(suit: 'Pique', rank: 1)),
          isFalse,
        );
      }
    });

    test(
      'parses deal_finished and match_finished states safely with null lists',
      () {
        final dealFinished = MatchStateModel.fromJson(<String, dynamic>{
          'match_id': 'm-df',
          'mode': 'Quick (6 Deals)',
          'category': 'offline_player',
          'status': 'deal_finished',
          'total_deals': 6,
          'current_deal': 1,
          'current_series': 1,
          'announcer': 0,
          'active_contract': _contractJson(TafaronContract.roiDeCoeur),
          'unplayed_contracts': <String>['Les plis'],
          'current_turn': 1,
          'is_human_turn': false,
          'must_pass': false,
          'human_hand': const <Map<String, dynamic>>[],
          'legal_plays': null,
          'opponent_card_counts': <String, int>{
            'East': 0,
            'South': 0,
            'West': 0,
          },
          'cumulative_scores': <String, int>{
            'North': 0,
            'East': -40,
            'South': 0,
            'West': 0,
          },
        });
        expect(dealFinished.isDealFinished, isTrue);
        expect(dealFinished.inferredHumanPosition, TafaronSeat.north);
        expect(dealFinished.humanHand, isEmpty);
        expect(dealFinished.lastDealScores, isNull);

        final matchFinished = MatchStateModel.fromJson(<String, dynamic>{
          'match_id': 'm-mf',
          'mode': 'Quick (6 Deals)',
          'category': 'offline_player',
          'status': 'match_finished',
          'total_deals': 6,
          'current_deal': 6,
          'current_series': 1,
          'announcer': 0,
          'unplayed_contracts': null,
          'human_hand': null,
          'legal_plays': null,
          'opponent_card_counts': <String, int>{},
          'cumulative_scores': <String, int>{
            'North': 120,
            'East': -80,
            'South': 40,
            'West': -80,
          },
          'rankings': <Map<String, dynamic>>[
            <String, dynamic>{
              'rank': 1,
              'position': 0,
              'player_name': 'Tester',
              'score': 120,
              'is_winner': true,
            },
          ],
          'winner': <String, dynamic>{
            'rank': 1,
            'position': 0,
            'player_name': 'Tester',
            'score': 120,
            'is_winner': true,
          },
        });
        expect(matchFinished.isMatchFinished, isTrue);
        expect(matchFinished.unplayedContracts, isEmpty);
        expect(matchFinished.humanHand, isEmpty);
        expect(matchFinished.legalPlays, isEmpty);
        expect(matchFinished.inferredHumanPosition, isNull);
        expect(matchFinished.winner?.playerName, 'Tester');
        expect(matchFinished.rankings.single.isWinner, isTrue);
      },
    );

    test(
      'parses reussite_board including nullable finishers and must_pass',
      () {
        final state = MatchStateModel.fromJson(<String, dynamic>{
          'match_id': 'm-reussite',
          'mode': 'Quick (6 Deals)',
          'category': 'offline_player',
          'status': 'playing_deal',
          'total_deals': 6,
          'current_deal': 2,
          'current_series': 1,
          'announcer': 0,
          'active_contract': _contractJson(TafaronContract.reussite),
          'unplayed_contracts': null,
          'current_turn': 0,
          'is_human_turn': true,
          'must_pass': true,
          'human_hand': <Map<String, dynamic>>[_cardJson('Pique', 1)],
          'legal_plays': null,
          'opponent_card_counts': <String, int>{
            'East': 4,
            'South': 5,
            'West': 6,
          },
          'reussite_board': <String, dynamic>{
            'is_opened': true,
            'base_rank': 5,
            'finishers': null,
            'suits': <Map<String, dynamic>>[
              <String, dynamic>{
                'suit': 'Trèfle',
                'is_open': true,
                'low_rank': 4,
                'high_rank': 6,
              },
              <String, dynamic>{
                'suit': 'Cœur',
                'is_open': false,
                'low_rank': 0,
                'high_rank': 0,
              },
            ],
          },
          'cumulative_scores': <String, int>{
            'North': 0,
            'East': 0,
            'South': 0,
            'West': 0,
          },
        });

        expect(state.mustPass, isTrue);
        expect(state.legalPlays, isEmpty);
        expect(state.reussiteBoard, isNotNull);
        expect(state.reussiteBoard!.isOpened, isTrue);
        expect(state.reussiteBoard!.baseRank, 5);
        expect(state.reussiteBoard!.finishers, isEmpty);
        expect(state.reussiteBoard!.suits, hasLength(2));
        expect(state.reussiteBoard!.suits.first.suitSymbol, '♣');
        expect(state.reussiteBoard!.suits[1].isOpen, isFalse);
      },
    );

    test('parses RulesModel, PlayerStatsModel, MatchSummaryModel, MatchDetailModel', () {
      final rules = RulesModel.fromJson(<String, dynamic>{
        'game_title': 'Tafaron',
        'players_count': 4,
        'deck_size': 32,
        'cards_per_player': 8,
        'ranks': <String>['Sept (1)', 'As (8)'],
        'suits': <String>['Trèfle (♣)'],
        'turn_direction': 'Counter-clockwise',
        'trumps': 'None (Aucun)',
        'match_progression': '24 deals',
        'announcer_rotation': '1st -> 4th',
        'shuffler_determination': 'King of Hearts',
        'contracts': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 5,
            'slug': 'reussite',
            'name': 'Réussite (Domino)',
            'description': 'Shed cards',
            'deal_points_formula': '+200/+120',
            'total_deal_points': 320,
            'forbidden_opening_ranks': <String>['Sept (1)', 'As (8)'],
          },
        ],
        'zero_sum_invariants': <String>['Series = 0'],
      });
      expect(rules.contracts.single.contractType, TafaronContract.reussite);
      expect(rules.contracts.single.forbiddenOpeningRanks, <String>[
        'Sept (1)',
        'As (8)',
      ]);

      final stats = PlayerStatsModel.fromJson(<String, dynamic>{
        'player_id': 'human-1',
        'category': 'offline_player',
        'category_label': 'Offline Player',
        'matches_played': 4,
        'matches_won': 2,
        'win_rate': 50.0,
        'deals_played': 24,
        'total_points': 320,
        'best_score': 160,
        'avg_points_per_deal': 13.33,
        'avg_points_per_match': 80,
        'updated_at': '2026-11-27T12:00:00Z',
      });
      expect(stats.avgPointsPerMatch, 80.0);
      expect(stats.updatedAt?.isUtc, isTrue);

      final summary = MatchSummaryModel.fromJson(<String, dynamic>{
        'id': 'hist-1',
        'mode': 'Quick (6 Deals)',
        'category': 'offline_player',
        'total_deals': 6,
        'winner_id': 'human-1',
        'started_at': '2026-11-27T11:00:00Z',
        'finished_at': '2026-11-27T11:15:00Z',
        'participants': null, // e.g. sqlc query omitting participants
      });
      expect(summary.participants, isEmpty);

      final detail = MatchDetailModel.fromJson(<String, dynamic>{
        'id': 'hist-1',
        'mode': 'Quick (6 Deals)',
        'category': 'offline_player',
        'total_deals': 6,
        'winner_id': 'human-1',
        'participants': <Map<String, dynamic>>[
          <String, dynamic>{
            'player_id': 'human-1',
            'player_name': 'Tester',
            'position': 0,
            'final_score': 160,
            'rank': 1,
            'is_winner': true,
          },
        ],
        'deals': <Map<String, dynamic>>[
          <String, dynamic>{
            'deal_number': 1,
            'series_number': 1,
            'announcer': 0,
            'contract': 'Roi de cœur',
            'contract_id': 1,
            'scores': <int>[0, -40, 0, 0],
          },
        ],
      });
      expect(detail.participants.single.seatName, 'North');
      expect(detail.deals.single.scoreForSeat(1), -40);
    });
  });

  group('ContractMapper bidirectional mapping', () {
    test('maps all 6 display names, rules names, IDs, and slugs cleanly', () {
      const expected = <String, String>{
        'Roi de cœur': 'roi_de_coeur',
        'Les plis': 'les_plis',
        'Les dames': 'les_dames',
        'Les cœurs': 'les_coeurs',
        'Réussite': 'reussite',
        'Réussite (Domino)': 'reussite',
        'Salade': 'salade',
      };

      for (final entry in expected.entries) {
        expect(ContractMapper.toSlug(entry.key), entry.value);
        expect(ContractMapper.tryToSlug(entry.key), entry.value);
      }

      for (final contract in TafaronContract.values) {
        expect(ContractMapper.toSlug(contract.displayName), contract.slug);
        expect(ContractMapper.toSlug('${contract.id}'), contract.slug);
        expect(
          ContractMapper.toDisplayName(contract.slug),
          contract.displayName,
        );
        expect(
          ContractMapper.toDisplayName('${contract.id}'),
          contract.displayName,
        );
        expect(ContractMapper.fromId(contract.id), contract);
      }

      expect(ContractMapper.toSlug('  king_of_hearts '), 'roi_de_coeur');
      expect(ContractMapper.tryToSlug('not_a_contract'), isNull);
      expect(ContractMapper.toSlug('not_a_contract'), 'not_a_contract');
    });
  });

  group('TafaronApiClient', () {
    test(
      'normalizes baseUrl across localhost, Android emulator, and web Uri.base',
      () {
        expect(
          TafaronApiClient.normalizeBaseUrl('http://localhost:8080/'),
          'http://localhost:8080',
        );
        expect(
          TafaronApiClient.normalizeBaseUrl('10.0.2.2:8080'),
          'http://10.0.2.2:8080',
        );
        expect(
          TafaronApiClient.normalizeBaseUrl('http://localhost:8080/api/v1/'),
          'http://localhost:8080',
        );
        expect(
          TafaronApiClient.resolveDefaultBaseUrl(
            isWeb: false,
            platform: TargetPlatform.android,
          ),
          'http://10.0.2.2:8080',
        );
        expect(
          TafaronApiClient.resolveDefaultBaseUrl(
            isWeb: false,
            platform: TargetPlatform.linux,
          ),
          'http://localhost:8080',
        );
        expect(
          TafaronApiClient.resolveDefaultBaseUrl(
            isWeb: true,
            webBaseUri: Uri.parse('http://localhost:41995/#/'),
          ),
          'http://localhost:8080',
        );
        expect(
          TafaronApiClient.resolveDefaultBaseUrl(
            isWeb: true,
            webBaseUri: Uri.parse('http://127.0.0.1:51234/'),
          ),
          'http://127.0.0.1:8080',
        );
        expect(
          TafaronApiClient.resolveDefaultBaseUrl(
            isWeb: true,
            webBaseUri: Uri.parse('https://play.tafaron.example:8443/lobby'),
          ),
          'https://play.tafaron.example:8443',
        );
        expect(
          TafaronApiClient.buildWebSocketUri(
            'https://play.tafaron.example',
            'm42',
          ),
          Uri.parse('wss://play.tafaron.example/api/v1/matches/m42/ws'),
        );
      },
    );

    test(
      'calls all REST endpoints and normalizes contract display names',
      () async {
        final requests = <http.Request>[];
        final mockHttp = MockClient((request) async {
          requests.add(request);
          final path = request.url.path;
          if (path == '/api/v1/health') {
            return _jsonResponse(<String, dynamic>{
              'status': 'ok',
              'version': '1.0.0',
            });
          }
          if (path == '/api/v1/rules') {
            return _jsonResponse(<String, dynamic>{
              'game_title': 'Tafaron',
              'players_count': 4,
              'deck_size': 32,
              'cards_per_player': 8,
              'turn_direction': 'CCW',
              'trumps': 'None',
              'match_progression': '24 deals',
              'announcer_rotation': 'CCW',
              'shuffler_determination': 'King of Hearts',
              'contracts': const <Map<String, dynamic>>[],
            });
          }
          if (path == '/api/v1/matches' && request.method == 'POST') {
            return _jsonResponse(<String, dynamic>{
              'match_id': 'm-rest',
              'mode': 'Quick (6 Deals)',
              'category': 'offline_player',
              'status': 'waiting_contract',
              'total_deals': 6,
              'current_deal': 1,
              'current_series': 1,
              'announcer': 0,
              'current_turn': 0,
              'is_human_turn': false,
              'must_pass': false,
              'opponent_card_counts': <String, int>{
                'East': 8,
                'South': 8,
                'West': 8,
              },
              'cumulative_scores': <String, int>{
                'North': 0,
                'East': 0,
                'South': 0,
                'West': 0,
              },
            }, 201);
          }
          if (path == '/api/v1/matches/m-rest/contract') {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            expect(body['contract'], 'roi_de_coeur');
            return _jsonResponse(<String, dynamic>{
              'success': true,
              'action': 'Contract Roi de cœur selected',
              'match_state': <String, dynamic>{
                'match_id': 'm-rest',
                'mode': 'Quick (6 Deals)',
                'category': 'offline_player',
                'status': 'playing_deal',
                'total_deals': 6,
                'current_deal': 1,
                'current_series': 1,
                'announcer': 0,
                'active_contract': _contractJson(TafaronContract.roiDeCoeur),
                'current_turn': 0,
                'is_human_turn': true,
                'must_pass': false,
                'opponent_card_counts': <String, int>{
                  'East': 8,
                  'South': 8,
                  'West': 8,
                },
                'cumulative_scores': <String, int>{
                  'North': 0,
                  'East': 0,
                  'South': 0,
                  'West': 0,
                },
              },
            });
          }
          if (path == '/api/v1/matches/m-rest/play') {
            return _jsonResponse(<String, dynamic>{
              'success': true,
              'action': 'Passed',
              'match_state': <String, dynamic>{
                'match_id': 'm-rest',
                'mode': 'Quick (6 Deals)',
                'category': 'offline_player',
                'status': 'playing_deal',
                'total_deals': 6,
                'current_deal': 1,
                'current_series': 1,
                'announcer': 0,
                'current_turn': 1,
                'is_human_turn': false,
                'must_pass': false,
              },
            });
          }
          if (path == '/api/v1/stats/human-1') {
            if (request.url.queryParameters['category'] == 'offline_player') {
              return _jsonResponse(<String, dynamic>{
                'player_id': 'human-1',
                'category': 'offline_player',
                'category_label': 'Offline Player',
                'matches_played': 1,
                'matches_won': 1,
                'win_rate': 100.0,
                'deals_played': 6,
                'total_points': 80,
                'best_score': 80,
                'avg_points_per_deal': 13.3,
                'avg_points_per_match': 80.0,
              });
            }
            return _jsonResponse(const <dynamic>[]);
          }
          if (path == '/api/v1/history/players/human-1') {
            expect(request.url.queryParameters['limit'], '10');
            expect(request.url.queryParameters['offset'], '0');
            return _jsonResponse(const <dynamic>[]);
          }
          if (path == '/api/v1/history/matches/m-rest') {
            return _jsonResponse(<String, dynamic>{
              'id': 'm-rest',
              'mode': 'Quick (6 Deals)',
              'category': 'offline_player',
              'total_deals': 6,
              'winner_id': 'human-1',
              'deals': const <Map<String, dynamic>>[],
            });
          }
          return _jsonResponse(<String, dynamic>{'error': 'Not Found'}, 404);
        });

        final client = TafaronApiClient(
          baseUrl: '10.0.2.2:8080',
          httpClient: mockHttp,
        );

        final health = await client.checkHealth();
        expect(health.isOk, isTrue);

        final rules = await client.getRules();
        expect(rules.gameTitle, 'Tafaron');

        final created = await client.createMatch(
          mode: 'quick_6',
          playerName: 'Tester',
          playerPosition: 0,
        );
        expect(created.matchId, 'm-rest');

        final selected = await client.selectContract('m-rest', 'Roi de cœur');
        expect(selected.success, isTrue);
        expect(selected.matchState.activeContract?.slug, 'roi_de_coeur');

        final passed = await client.passReussite('m-rest');
        expect(passed.action, 'Passed');

        expect(await client.getAllPlayerStats(), isEmpty);
        final singleStat = await client.getPlayerStats(
          category: 'offline_player',
        );
        expect(singleStat.matchesWon, 1);

        expect(await client.getPlayerMatchHistory(limit: 10), isEmpty);
        final detail = await client.getMatchHistory('m-rest');
        expect(detail.winnerId, 'human-1');

        client.close();
      },
    );

    test('parses HTTP 4xx and 5xx responses into typed ApiException', () async {
      final mockHttp = MockClient((request) async {
        if (request.url.path.endsWith('/missing')) {
          return _jsonResponse(<String, dynamic>{
            'error': 'Not Found',
            'message': 'match not found',
          }, 404);
        }
        if (request.url.path.contains('/bad/')) {
          return _jsonResponse(<String, dynamic>{
            'error': 'Bad Request',
            'message': 'must follow the led suit if able',
          }, 400);
        }
        return http.Response('upstream gateway timeout', 502);
      });

      final client = TafaronApiClient(
        baseUrl: 'http://localhost:8080',
        httpClient: mockHttp,
      );

      await expectLater(
        client.getMatchState('missing'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 404)
              .having((e) => e.isNotFound, 'isNotFound', isTrue)
              .having(
                (e) => e.displayMessage,
                'displayMessage',
                'match not found',
              ),
        ),
      );

      await expectLater(
        client.selectContract('bad', 'roi_de_coeur'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 400)
              .having((e) => e.isBadRequest, 'isBadRequest', isTrue)
              .having(
                (e) => e.displayMessage,
                'displayMessage',
                'must follow the led suit if able',
              ),
        ),
      );

      await expectLater(
        client.getRules(),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 502)
              .having(
                (e) => e.displayMessage,
                'displayMessage',
                'upstream gateway timeout',
              ),
        ),
      );
    });

    test(
      'surfaces clear ApiException when server returns HTML instead of JSON',
      () async {
        final mockHttp = MockClient(
          (_) async => http.Response('<!DOCTYPE html><html></html>', 200),
        );
        final client = TafaronApiClient(
          baseUrl: 'http://localhost:41995',
          httpClient: mockHttp,
        );
        await expectLater(
          client.getRules(),
          throwsA(
            isA<ApiException>()
                .having((e) => e.error, 'error', 'unexpected_html')
                .having(
                  (e) => e.displayMessage,
                  'displayMessage',
                  contains('returned HTML instead of JSON'),
                ),
          ),
        );
      },
    );
  });

  group('MatchWsClient & MatchController Lifecycle', () {
    test('full roi_de_coeur lifecycle over WebSocket with -40 deal delta and trick reconstruction', () async {
      final card1 = const CardModel(
        suit: 'Trèfle',
        rank: 4,
        rankName: 'Dix',
        short: '10♣',
      );
      final card2 = const CardModel(
        suit: 'Cœur',
        rank: 6,
        rankName: 'Dame',
        short: 'D♥',
      );
      final botEastCard1 = _cardJson(
        'Trèfle',
        8,
      ); // As de Trèfle -> East wins trick 1
      final botSouthCard1 = _cardJson('Trèfle', 2);
      final botWestCard1 = _cardJson('Trèfle', 3);
      final botEastLead2 = _cardJson('Cœur', 2); // East leads trick 2
      final botSouthCard2 = _cardJson('Cœur', 7); // South plays King of Hearts!
      final botWestCard2 = _cardJson('Cœur', 3);

      late _FakeWebSocketChannel activeChannel;
      var wsActionStep = 0;

      final mockHttp = MockClient((request) async {
        if (request.url.path == '/api/v1/matches' && request.method == 'POST') {
          return _jsonResponse(<String, dynamic>{
            'match_id': 'm-ws-1',
            'mode': 'Quick (6 Deals)',
            'category': 'offline_player',
            'status': 'waiting_contract',
            'total_deals': 6,
            'current_deal': 1,
            'current_series': 1,
            'shuffler': 0,
            'announcer': 0,
            'unplayed_contracts': <String>[
              'Roi de cœur',
              'Les plis',
              'Les dames',
              'Les cœurs',
              'Réussite',
              'Salade',
            ],
            'current_turn': 0,
            'is_human_turn': false,
            'must_pass': false,
            'human_hand': <Map<String, dynamic>>[
              card1.toJson(),
              card2.toJson(),
            ],
            'legal_plays': null,
            'opponent_card_counts': <String, int>{
              'East': 8,
              'South': 8,
              'West': 8,
            },
            'cumulative_scores': <String, int>{
              'North': 0,
              'East': 0,
              'South': 0,
              'West': 0,
            },
          }, 201);
        }
        return _jsonResponse(<String, dynamic>{
          'error': 'unexpected REST call',
        }, 500);
      });

      final wsClient = MatchWsClient(
        baseUrl: 'http://localhost:8080',
        channelFactory: (uri) {
          expect(
            uri.toString(),
            'ws://localhost:8080/api/v1/matches/m-ws-1/ws',
          );
          activeChannel = _FakeWebSocketChannel(
            onClientMessage: (msg, ch) {
              final type = msg['type'] as String;
              if (type == 'select_contract') {
                expect(msg['contract'], 'roi_de_coeur');
                ch.pushJson(<String, dynamic>{
                  'type': 'action_result',
                  'action': 'Contract Roi de cœur selected',
                  'bot_events': null,
                  'match_state': <String, dynamic>{
                    'match_id': 'm-ws-1',
                    'mode': 'Quick (6 Deals)',
                    'category': 'offline_player',
                    'status': 'playing_deal',
                    'total_deals': 6,
                    'current_deal': 1,
                    'current_series': 1,
                    'announcer': 0,
                    'active_contract': _contractJson(
                      TafaronContract.roiDeCoeur,
                    ),
                    'unplayed_contracts': <String>['Les plis'],
                    'current_turn': 0,
                    'is_human_turn': true,
                    'must_pass': false,
                    'human_hand': <Map<String, dynamic>>[
                      card1.toJson(),
                      card2.toJson(),
                    ],
                    'legal_plays': <Map<String, dynamic>>[card1.toJson()],
                    'opponent_card_counts': <String, int>{
                      'East': 8,
                      'South': 8,
                      'West': 8,
                    },
                    'current_trick': null,
                    'cumulative_scores': <String, int>{
                      'North': 0,
                      'East': 0,
                      'South': 0,
                      'West': 0,
                    },
                  },
                });
                return;
              }
              if (type == 'play_action') {
                wsActionStep++;
                if (wsActionStep == 1) {
                  // Human led 10♣; East(A♣), South(8♣), West(9♣) finish trick 1,
                  // East leads trick 2 (8♥), South(R♥), West(9♥). Backend clears trick 1!
                  ch.pushJson(<String, dynamic>{
                    'type': 'action_result',
                    'action': 'Played 10♣',
                    'bot_events': <Map<String, dynamic>>[
                      <String, dynamic>{
                        'position': 1,
                        'player_name': 'East (Bot)',
                        'action': 'card_played',
                        'card': botEastCard1,
                        'commentary': 'East (Bot) played A♣',
                      },
                      <String, dynamic>{
                        'position': 2,
                        'player_name': 'South (Bot)',
                        'action': 'card_played',
                        'card': botSouthCard1,
                      },
                      <String, dynamic>{
                        'position': 3,
                        'player_name': 'West (Bot)',
                        'action': 'card_played',
                        'card': botWestCard1,
                      },
                      <String, dynamic>{
                        'position': 1,
                        'player_name': 'East (Bot)',
                        'action': 'card_played',
                        'card': botEastLead2,
                      },
                      <String, dynamic>{
                        'position': 2,
                        'player_name': 'South (Bot)',
                        'action': 'card_played',
                        'card': botSouthCard2,
                      },
                      <String, dynamic>{
                        'position': 3,
                        'player_name': 'West (Bot)',
                        'action': 'card_played',
                        'card': botWestCard2,
                      },
                    ],
                    'match_state': <String, dynamic>{
                      'match_id': 'm-ws-1',
                      'mode': 'Quick (6 Deals)',
                      'category': 'offline_player',
                      'status': 'playing_deal',
                      'total_deals': 6,
                      'current_deal': 1,
                      'current_series': 1,
                      'announcer': 0,
                      'active_contract': _contractJson(
                        TafaronContract.roiDeCoeur,
                      ),
                      'unplayed_contracts': <String>['Les plis'],
                      'current_turn': 0,
                      'is_human_turn': true,
                      'must_pass': false,
                      'human_hand': <Map<String, dynamic>>[card2.toJson()],
                      'legal_plays': <Map<String, dynamic>>[card2.toJson()],
                      'opponent_card_counts': <String, int>{
                        'East': 6,
                        'South': 6,
                        'West': 6,
                      },
                      'current_trick': <Map<String, dynamic>>[
                        <String, dynamic>{
                          'position': 1,
                          'player': 'East',
                          'card': botEastLead2,
                        },
                        <String, dynamic>{
                          'position': 2,
                          'player': 'South',
                          'card': botSouthCard2,
                        },
                        <String, dynamic>{
                          'position': 3,
                          'player': 'West',
                          'card': botWestCard2,
                        },
                      ],
                      'cumulative_scores': <String, int>{
                        'North': 0,
                        'East': 0,
                        'South': 0,
                        'West': 0,
                      },
                    },
                  });
                } else {
                  // Human plays final card D♥ (4th card of trick 2); South wins trick with R♥ (-40)!
                  // Backend omits last_deal_scores on deal 1 (quirk #2).
                  ch.pushJson(<String, dynamic>{
                    'type': 'action_result',
                    'action': 'Played D♥',
                    'bot_events': const <Map<String, dynamic>>[],
                    'match_state': <String, dynamic>{
                      'match_id': 'm-ws-1',
                      'mode': 'Quick (6 Deals)',
                      'category': 'offline_player',
                      'status': 'deal_finished',
                      'total_deals': 6,
                      'current_deal': 1,
                      'current_series': 1,
                      'announcer': 0,
                      'active_contract': _contractJson(
                        TafaronContract.roiDeCoeur,
                      ),
                      'unplayed_contracts': <String>['Les plis'],
                      'current_turn': 2,
                      'is_human_turn': false,
                      'must_pass': false,
                      'human_hand': const <Map<String, dynamic>>[],
                      'legal_plays': null,
                      'opponent_card_counts': <String, int>{
                        'East': 0,
                        'South': 0,
                        'West': 0,
                      },
                      'current_trick': null,
                      'cumulative_scores': <String, int>{
                        'North': 0,
                        'East': 0,
                        'South': -40,
                        'West': 0,
                      },
                    },
                  });
                }
                return;
              }
              if (type == 'next_deal') {
                ch.pushJson(<String, dynamic>{
                  'type': 'state',
                  'match_state': <String, dynamic>{
                    'match_id': 'm-ws-1',
                    'mode': 'Quick (6 Deals)',
                    'category': 'offline_player',
                    'status': 'waiting_contract',
                    'total_deals': 6,
                    'current_deal': 2,
                    'current_series': 1,
                    'announcer': 0,
                    'unplayed_contracts': <String>[
                      'Les plis',
                      'Les dames',
                      'Les cœurs',
                      'Réussite',
                      'Salade',
                    ],
                    'current_turn': 0,
                    'is_human_turn': false,
                    'must_pass': false,
                    'human_hand': <Map<String, dynamic>>[card1.toJson()],
                    'legal_plays': null,
                    'opponent_card_counts': <String, int>{
                      'East': 8,
                      'South': 8,
                      'West': 8,
                    },
                    'cumulative_scores': <String, int>{
                      'North': 0,
                      'East': 0,
                      'South': -40,
                      'West': 0,
                    },
                  },
                });
              }
            },
          );
          return activeChannel;
        },
      );

      final apiClient = TafaronApiClient(
        baseUrl: 'http://localhost:8080',
        httpClient: mockHttp,
      );
      final controller = MatchController(
        apiClient: apiClient,
        wsClient: wsClient,
      );

      expect(
        await controller.createMatch(mode: 'quick_6', playerPosition: 0),
        isTrue,
      );
      expect(controller.wsConnected, isTrue);
      expect(controller.humanPosition, 0);
      expect(controller.dealStartScores['South'], 0);

      // Push initial server state message on WS connect (matching Go ServeMatchWS)
      activeChannel.pushJson(<String, dynamic>{
        'type': 'state',
        'match_state': <String, dynamic>{
          'match_id': 'm-ws-1',
          'mode': 'Quick (6 Deals)',
          'category': 'offline_player',
          'status': 'waiting_contract',
          'total_deals': 6,
          'current_deal': 1,
          'current_series': 1,
          'announcer': 0,
          'unplayed_contracts': <String>['Roi de cœur', 'Les plis'],
          'current_turn': 0,
          'is_human_turn': false,
          'must_pass': false,
          'human_hand': <Map<String, dynamic>>[card1.toJson(), card2.toJson()],
          'opponent_card_counts': <String, int>{
            'East': 8,
            'South': 8,
            'West': 8,
          },
          'cumulative_scores': <String, int>{
            'North': 0,
            'East': 0,
            'South': 0,
            'West': 0,
          },
        },
      });
      await pumpEventQueue();
      expect(controller.isWaitingContract, isTrue);

      // Select contract using display name -> mapped to roi_de_coeur
      expect(await controller.selectContract('Roi de cœur'), isTrue);
      expect(controller.isPlayingDeal, isTrue);
      expect(controller.matchState?.activeContract?.slug, 'roi_de_coeur');

      // Play trick 1 -> trick 1 completes inside bot_events while trick 2 starts!
      expect(await controller.playCard(card1), isTrue);
      expect(controller.recentBotEvents, hasLength(6));
      expect(controller.lastCompletedTrick, hasLength(4));
      expect(controller.lastCompletedTrick.first.card, card1);
      expect(controller.lastCompletedTrick[1].card.rank, 8); // A♣
      expect(controller.lastCompletedTrickWinner, TafaronSeat.east);

      // Play final card of deal 1 -> deal_finished with client-computed -40 delta
      expect(await controller.playCard(card2), isTrue);
      expect(controller.isDealFinished, isTrue);
      expect(controller.lastCompletedTrick, hasLength(4));
      expect(controller.lastCompletedTrickWinner, TafaronSeat.south);
      final delta1 = controller.currentDealScoreDelta;
      expect(delta1, isNotNull);
      expect(delta1, <String, int>{
        'North': 0,
        'East': 0,
        'South': -40,
        'West': 0,
      });
      expect(delta1!.values.reduce((a, b) => a + b), -40);

      // Advance to deal 2 -> dealStartScores snapshots -40 for South
      expect(await controller.nextDeal(), isTrue);
      expect(controller.matchState?.currentDeal, 2);
      expect(controller.dealStartScores['South'], -40);
      expect(controller.currentDealScoreDelta, isNull);
      expect(controller.lastCompletedTrick, isEmpty);

      // Verify deal 2 delta ignores stale backend last_deal_scores (quirk #2)
      activeChannel.pushJson(<String, dynamic>{
        'type': 'action_result',
        'action': 'Deal 2 finished',
        'bot_events': const <Map<String, dynamic>>[],
        'match_state': <String, dynamic>{
          'match_id': 'm-ws-1',
          'mode': 'Quick (6 Deals)',
          'category': 'offline_player',
          'status': 'deal_finished',
          'total_deals': 6,
          'current_deal': 2,
          'current_series': 1,
          'announcer': 0,
          'active_contract': _contractJson(TafaronContract.lesPlis),
          'current_turn': 0,
          'is_human_turn': false,
          'must_pass': false,
          'opponent_card_counts': <String, int>{
            'East': 0,
            'South': 0,
            'West': 0,
          },
          'cumulative_scores': <String, int>{
            'North': -15,
            'East': -10,
            'South': -55,
            'West': 0,
          },
          // Stale deal 1 scores from backend bug:
          'last_deal_scores': <String, int>{
            'North': 0,
            'East': 0,
            'South': -40,
            'West': 0,
          },
        },
      });
      await pumpEventQueue();
      expect(controller.currentDealScoreDelta, <String, int>{
        'North': -15,
        'East': -10,
        'South': -15,
        'West': 0,
      });

      controller.dispose();
    });

    test('handles WS server errors without REST fallback and falls back to REST when WS drops', () async {
      late _FakeWebSocketChannel activeChannel;
      var restPlayCalls = 0;

      final mockHttp = MockClient((request) async {
        if (request.url.path == '/api/v1/matches' && request.method == 'POST') {
          return _jsonResponse(<String, dynamic>{
            'match_id': 'm-fallback',
            'mode': 'Quick (6 Deals)',
            'category': 'offline_player',
            'status': 'playing_deal',
            'total_deals': 6,
            'current_deal': 1,
            'current_series': 1,
            'announcer': 1,
            'active_contract': _contractJson(TafaronContract.reussite),
            'current_turn': 0,
            'is_human_turn': true,
            'must_pass': true,
            'opponent_card_counts': <String, int>{
              'East': 5,
              'South': 5,
              'West': 5,
            },
            'cumulative_scores': <String, int>{
              'North': 0,
              'East': 0,
              'South': 0,
              'West': 0,
            },
          }, 201);
        }
        if (request.url.path == '/api/v1/matches/m-fallback/play') {
          restPlayCalls++;
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['action'], 'pass');
          return _jsonResponse(<String, dynamic>{
            'success': true,
            'action': 'Passed',
            'bot_events': const <Map<String, dynamic>>[],
            'match_state': <String, dynamic>{
              'match_id': 'm-fallback',
              'mode': 'Quick (6 Deals)',
              'category': 'offline_player',
              'status': 'playing_deal',
              'total_deals': 6,
              'current_deal': 1,
              'current_series': 1,
              'announcer': 1,
              'active_contract': _contractJson(TafaronContract.reussite),
              'current_turn': 1,
              'is_human_turn': false,
              'must_pass': false,
              'opponent_card_counts': <String, int>{
                'East': 5,
                'South': 5,
                'West': 5,
              },
              'cumulative_scores': <String, int>{
                'North': 0,
                'East': 0,
                'South': 0,
                'West': 0,
              },
            },
          });
        }
        return _jsonResponse(<String, dynamic>{'error': 'Not Found'}, 404);
      });

      final wsClient = MatchWsClient(
        baseUrl: 'http://localhost:8080',
        channelFactory: (_) {
          activeChannel = _FakeWebSocketChannel(
            onClientMessage: (msg, ch) {
              if (msg['type'] == 'play_action' && msg['action'] == 'play') {
                ch.pushJson(<String, dynamic>{
                  'type': 'error',
                  'error': 'must pass when no legal play exists',
                });
              }
            },
          );
          return activeChannel;
        },
      );

      final controller = MatchController(
        apiClient: TafaronApiClient(
          baseUrl: 'http://localhost:8080',
          httpClient: mockHttp,
        ),
        wsClient: wsClient,
      );

      expect(await controller.createMatch(mode: 'quick_6'), isTrue);

      // 1. Server WS error payload -> surfaces errorMessage, does NOT fall back to REST
      final rejected = await controller.playCard(
        const CardModel(suit: 'Pique', rank: 1),
      );
      expect(rejected, isFalse);
      expect(controller.errorMessage, 'must pass when no legal play exists');
      expect(restPlayCalls, 0);

      // 2. Simulate WS drop on send -> automatically falls back to REST passReussite
      activeChannel.failNextSend();
      final passed = await controller.passReussite();
      expect(passed, isTrue);
      expect(restPlayCalls, 1);
      expect(controller.wsConnected, isFalse);
      expect(controller.errorMessage, isNull);
      expect(controller.matchState?.currentTurn, 1);

      controller.dispose();
    });

    test('leaveMatch() while _runMatchAction is awaiting WS does not trigger REST fallback or restore matchState', () async {
      var restPlayCalls = 0;
      final wsPlaySent = Completer<void>();

      final mockHttp = MockClient((request) async {
        if (request.method == 'POST' && request.url.path == '/api/v1/matches') {
          return _jsonResponse(<String, dynamic>{
            'match_id': 'm-leave-race',
            'mode': 'Quick (6 Deals)',
            'category': 'offline_player',
            'status': 'playing_deal',
            'total_deals': 6,
            'current_deal': 1,
            'current_series': 1,
            'announcer': 0,
            'active_contract': _contractJson(TafaronContract.lesPlis),
            'current_turn': 0,
            'is_human_turn': true,
            'must_pass': false,
            'human_hand': <Map<String, dynamic>>[_cardJson('Pique', 1)],
            'legal_plays': <Map<String, dynamic>>[_cardJson('Pique', 1)],
            'opponent_card_counts': <String, int>{
              'East': 8,
              'South': 8,
              'West': 8,
            },
            'cumulative_scores': <String, int>{
              'North': 0,
              'East': 0,
              'South': 0,
              'West': 0,
            },
          }, 201);
        }
        if (request.method == 'POST' &&
            request.url.path == '/api/v1/matches/m-leave-race/play') {
          restPlayCalls++;
          return _jsonResponse(<String, dynamic>{
            'bot_events': const <dynamic>[],
            'match_state': <String, dynamic>{
              'match_id': 'm-leave-race',
              'mode': 'Quick (6 Deals)',
              'category': 'offline_player',
              'status': 'playing_deal',
              'total_deals': 6,
              'current_deal': 1,
              'current_series': 1,
              'announcer': 0,
              'active_contract': _contractJson(TafaronContract.lesPlis),
              'current_turn': 1,
              'is_human_turn': false,
              'must_pass': false,
              'opponent_card_counts': <String, int>{
                'East': 8,
                'South': 8,
                'West': 8,
              },
              'cumulative_scores': <String, int>{
                'North': 0,
                'East': 0,
                'South': 0,
                'West': 0,
              },
            },
          });
        }
        return _jsonResponse(<String, dynamic>{'error': 'Not Found'}, 404);
      });

      final wsClient = MatchWsClient(
        baseUrl: 'http://localhost:8080',
        channelFactory: (_) => _FakeWebSocketChannel(
          onClientMessage: (msg, _) {
            if (msg['type'] == 'play_action' && !wsPlaySent.isCompleted) {
              // Intentionally do not push a server response so _runMatchAction
              // stays suspended awaiting the WS waiter.
              wsPlaySent.complete();
            }
          },
        ),
      );

      final controller = MatchController(
        apiClient: TafaronApiClient(
          baseUrl: 'http://localhost:8080',
          httpClient: mockHttp,
        ),
        wsClient: wsClient,
      );
      addTearDown(controller.dispose);

      expect(await controller.createMatch(mode: 'quick_6'), isTrue);
      expect(controller.matchState?.matchId, 'm-leave-race');
      expect(controller.wsConnected, isTrue);

      // Start a WS-backed match action and wait until the WS frame is sent.
      final playFuture = controller.playCard(
        const CardModel(suit: 'Pique', rank: 1),
      );
      await wsPlaySent.future;
      expect(controller.isBusy, isTrue);

      // Leave the match before any WS response arrives.
      await controller.leaveMatch();
      final playResult = await playFuture;

      expect(playResult, isFalse);
      expect(controller.matchState, isNull);
      expect(restPlayCalls, 0);
      expect(controller.errorMessage, isNull);
      expect(controller.isBusy, isFalse);
      expect(controller.wsConnected, isFalse);
    });

    test(
      'loads rules/stats/history with default human-1 and guards dispose()',
      () async {
        final requestedPaths = <String>[];
        final mockHttp = MockClient((request) async {
          requestedPaths.add(request.url.path);
          if (request.url.path == '/api/v1/stats/human-1') {
            return _jsonResponse(<Map<String, dynamic>>[
              <String, dynamic>{
                'player_id': 'human-1',
                'category': 'offline_player',
                'category_label': 'Offline Player',
                'matches_played': 2,
                'matches_won': 1,
                'win_rate': 50.0,
                'deals_played': 12,
                'total_points': 40,
                'best_score': 80,
                'avg_points_per_deal': 3.33,
                'avg_points_per_match': 20.0,
              },
            ]);
          }
          if (request.url.path == '/api/v1/history/players/human-1') {
            return _jsonResponse(const <dynamic>[]);
          }
          if (request.url.path == '/api/v1/rules') {
            return _jsonResponse(<String, dynamic>{
              'error': 'Service Unavailable',
              'message': 'maintenance',
            }, 503);
          }
          return _jsonResponse(<String, dynamic>{});
        });

        late _FakeWebSocketChannel fakeChannel;
        final wsClient = MatchWsClient(
          baseUrl: 'http://localhost:8080',
          channelFactory: (_) => fakeChannel = _FakeWebSocketChannel(),
        );

        final controller = MatchController(
          apiClient: TafaronApiClient(
            baseUrl: 'http://localhost:8080',
            httpClient: mockHttp,
          ),
          wsClient: wsClient,
        );

        final stats = await controller.loadStats();
        expect(stats, hasLength(1));
        expect(controller.playerStats, hasLength(1));

        final history = await controller.loadHistory();
        expect(history, isEmpty);

        final failedRules = await controller.loadRules();
        expect(failedRules, isNull);
        expect(controller.rulesError, 'maintenance');
        expect(controller.errorMessage, isNull);
        expect(controller.isBusy, isFalse);
        controller.clearError();
        expect(controller.rulesError, isNull);
        expect(controller.errorMessage, isNull);

        expect(requestedPaths, contains('/api/v1/stats/human-1'));
        expect(requestedPaths, contains('/api/v1/history/players/human-1'));

        // Connect WS directly and verify dispose prevents notifications on late events
        await wsClient.connect('m-late');
        var notifications = 0;
        controller.addListener(() => notifications++);
        controller.dispose();
        expect(controller.isDisposed, isTrue);

        fakeChannel.pushJson(<String, dynamic>{
          'type': 'error',
          'error': 'late error after dispose',
        });
        await pumpEventQueue();
        expect(notifications, 0);
      },
    );

    test('MatchWsClient emits WsErrorEvent on handshake failure and throws StateError when sending disconnected', () async {
      final wsClient = MatchWsClient(
        baseUrl: 'http://localhost:8080',
        channelFactory: (_) => _FakeWebSocketChannel(
          readyFuture: Future<void>.error(Exception('404 Not Found')),
        ),
      );

      expect(wsClient.sendGetState, throwsStateError);

      final emitted = <WsInboundEvent>[];
      final sub = wsClient.events.listen(emitted.add);

      await expectLater(wsClient.connect('unknown'), throwsException);
      await pumpEventQueue();

      expect(wsClient.status, WsConnectionStatus.error);
      expect(emitted.whereType<WsErrorEvent>().single.isTransportError, isTrue);

      await sub.cancel();
      await wsClient.dispose();
    });

    test('unexpected WS disconnect triggers bounded exponential-backoff auto-reconnect and state sync', () async {
      var restGetStateCalls = 0;
      var wsConnectAttempts = 0;
      var wsGetStateCalls = 0;
      late _FakeWebSocketChannel firstChannel;
      late _FakeWebSocketChannel thirdChannel;

      Map<String, dynamic> matchStateJson({
        required int currentDeal,
        String status = 'playing_deal',
      }) {
        return <String, dynamic>{
          'match_id': 'm-reconnect',
          'mode': 'Quick (6 Deals)',
          'category': 'offline_player',
          'status': status,
          'total_deals': 6,
          'current_deal': currentDeal,
          'current_series': 1,
          'announcer': 0,
          'active_contract': _contractJson(TafaronContract.lesPlis),
          'current_turn': 0,
          'is_human_turn': true,
          'must_pass': false,
          'human_hand': <Map<String, dynamic>>[_cardJson('Pique', 1)],
          'legal_plays': <Map<String, dynamic>>[_cardJson('Pique', 1)],
          'opponent_card_counts': <String, int>{
            'East': 8,
            'South': 8,
            'West': 8,
          },
          'cumulative_scores': <String, int>{
            'North': 0,
            'East': 0,
            'South': 0,
            'West': 0,
          },
        };
      }

      final mockHttp = MockClient((request) async {
        if (request.method == 'POST' && request.url.path == '/api/v1/matches') {
          return _jsonResponse(matchStateJson(currentDeal: 1), 201);
        }
        if (request.method == 'GET' &&
            request.url.path == '/api/v1/matches/m-reconnect') {
          restGetStateCalls++;
          return _jsonResponse(matchStateJson(currentDeal: 2));
        }
        return _jsonResponse(<String, dynamic>{'error': 'Not Found'}, 404);
      });

      final wsClient = MatchWsClient(
        baseUrl: 'http://localhost:8080',
        channelFactory: (_) {
          wsConnectAttempts++;
          if (wsConnectAttempts == 1) {
            firstChannel = _FakeWebSocketChannel();
            return firstChannel;
          }
          if (wsConnectAttempts == 2) {
            // First auto-reconnect attempt fails handshake -> REST fallback.
            return _FakeWebSocketChannel(
              readyFuture: Future<void>.error(Exception('transient failure')),
            );
          }
          thirdChannel = _FakeWebSocketChannel(
            onClientMessage: (msg, ch) {
              if (msg['type'] == 'get_state') {
                wsGetStateCalls++;
                ch.pushJson(<String, dynamic>{
                  'type': 'state',
                  'match_state': matchStateJson(currentDeal: 3),
                });
              }
            },
          );
          return thirdChannel;
        },
      );

      final controller = MatchController(
        apiClient: TafaronApiClient(
          baseUrl: 'http://localhost:8080',
          httpClient: mockHttp,
        ),
        wsClient: wsClient,
        wsReconnectBaseDelay: const Duration(milliseconds: 10),
        maxWsReconnectAttempts: 3,
      );
      addTearDown(controller.dispose);

      expect(await controller.createMatch(mode: 'quick_6'), isTrue);
      expect(controller.wsConnected, isTrue);
      expect(controller.matchState?.currentDeal, 1);
      expect(wsConnectAttempts, 1);

      // Simulate unexpected server-side WS disconnect.
      await firstChannel.closeFromServer();
      await pumpEventQueue();
      expect(controller.wsConnected, isFalse);

      // Wait for attempt 1 (10ms, fails -> REST fallback) and attempt 2 (20ms, succeeds -> WS get_state).
      await Future<void>.delayed(const Duration(milliseconds: 80));
      await pumpEventQueue();

      expect(wsConnectAttempts, 3);
      expect(restGetStateCalls, 1);
      expect(wsGetStateCalls, 1);
      expect(controller.wsConnected, isTrue);
      expect(controller.matchState?.currentDeal, 3);

      // Verify bounded maxWsReconnectAttempts when subsequent reconnects all fail.
      var failedAttempts = 0;
      final boundedWsClient = MatchWsClient(
        baseUrl: 'http://localhost:8080',
        channelFactory: (_) {
          failedAttempts++;
          if (failedAttempts == 1) {
            return firstChannel = _FakeWebSocketChannel();
          }
          return _FakeWebSocketChannel(
            readyFuture: Future<void>.error(Exception('down')),
          );
        },
      );
      final boundedController = MatchController(
        apiClient: TafaronApiClient(
          baseUrl: 'http://localhost:8080',
          httpClient: mockHttp,
        ),
        wsClient: boundedWsClient,
        wsReconnectBaseDelay: const Duration(milliseconds: 5),
        maxWsReconnectAttempts: 2,
      );
      addTearDown(boundedController.dispose);

      expect(await boundedController.createMatch(mode: 'quick_6'), isTrue);
      await firstChannel.closeFromServer();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      await pumpEventQueue();

      // 1 initial connect + 2 bounded reconnect attempts = 3 total.
      expect(failedAttempts, 3);
      expect(boundedController.wsConnected, isFalse);
    });

    test(
      'manual reconnectWebSocket() reconnects and requests fresh state',
      () async {
        var wsConnectAttempts = 0;
        var wsGetStateCalls = 0;
        var restGetStateCalls = 0;
        late _FakeWebSocketChannel firstChannel;

        Map<String, dynamic> matchStateJson({required int currentDeal}) {
          return <String, dynamic>{
            'match_id': 'm-manual-reconn',
            'mode': 'Quick (6 Deals)',
            'category': 'offline_player',
            'status': 'playing_deal',
            'total_deals': 6,
            'current_deal': currentDeal,
            'current_series': 1,
            'announcer': 0,
            'active_contract': _contractJson(TafaronContract.lesPlis),
            'current_turn': 0,
            'is_human_turn': true,
            'must_pass': false,
            'human_hand': <Map<String, dynamic>>[_cardJson('Pique', 1)],
            'legal_plays': <Map<String, dynamic>>[_cardJson('Pique', 1)],
            'opponent_card_counts': <String, int>{
              'East': 8,
              'South': 8,
              'West': 8,
            },
            'cumulative_scores': <String, int>{
              'North': 0,
              'East': 0,
              'South': 0,
              'West': 0,
            },
          };
        }

        final mockHttp = MockClient((request) async {
          if (request.method == 'POST' &&
              request.url.path == '/api/v1/matches') {
            return _jsonResponse(matchStateJson(currentDeal: 1), 201);
          }
          if (request.method == 'GET' &&
              request.url.path == '/api/v1/matches/m-manual-reconn') {
            restGetStateCalls++;
            return _jsonResponse(matchStateJson(currentDeal: 2));
          }
          return _jsonResponse(<String, dynamic>{'error': 'Not Found'}, 404);
        });

        final wsClient = MatchWsClient(
          baseUrl: 'http://localhost:8080',
          channelFactory: (_) {
            wsConnectAttempts++;
            if (wsConnectAttempts == 1) {
              firstChannel = _FakeWebSocketChannel();
              return firstChannel;
            }
            if (wsConnectAttempts == 2) {
              // First manual reconnect fails -> falls back to REST refreshState().
              return _FakeWebSocketChannel(
                readyFuture: Future<void>.error(Exception('still offline')),
              );
            }
            return _FakeWebSocketChannel(
              onClientMessage: (msg, ch) {
                if (msg['type'] == 'get_state') {
                  wsGetStateCalls++;
                  ch.pushJson(<String, dynamic>{
                    'type': 'state',
                    'match_state': matchStateJson(currentDeal: 4),
                  });
                }
              },
            );
          },
        );

        final controller = MatchController(
          apiClient: TafaronApiClient(
            baseUrl: 'http://localhost:8080',
            httpClient: mockHttp,
          ),
          wsClient: wsClient,
          wsReconnectBaseDelay: const Duration(seconds: 30),
        );
        addTearDown(controller.dispose);

        expect(await controller.createMatch(mode: 'quick_6'), isTrue);
        await firstChannel.closeFromServer();
        await pumpEventQueue();
        expect(controller.wsConnected, isFalse);

        // Failed manual reconnect falls back to REST refreshState().
        expect(await controller.reconnectWebSocket(), isFalse);
        expect(restGetStateCalls, 1);
        expect(controller.matchState?.currentDeal, 2);

        // Successful manual reconnect sends get_state and applies fresh state.
        expect(await controller.reconnectWebSocket(), isTrue);
        await pumpEventQueue();
        expect(controller.wsConnected, isTrue);
        expect(wsGetStateCalls, 1);
        expect(controller.matchState?.currentDeal, 4);
      },
    );

    test('leaveMatch() cancels pending auto-reconnect timers and does not reconnect', () async {
      var wsConnectAttempts = 0;
      var restGetStateCalls = 0;
      late _FakeWebSocketChannel firstChannel;

      final mockHttp = MockClient((request) async {
        if (request.method == 'POST' && request.url.path == '/api/v1/matches') {
          return _jsonResponse(<String, dynamic>{
            'match_id': 'm-leave-cancel',
            'mode': 'Quick (6 Deals)',
            'category': 'offline_player',
            'status': 'playing_deal',
            'total_deals': 6,
            'current_deal': 1,
            'current_series': 1,
            'announcer': 0,
            'active_contract': _contractJson(TafaronContract.lesPlis),
            'current_turn': 0,
            'is_human_turn': true,
            'must_pass': false,
            'human_hand': <Map<String, dynamic>>[_cardJson('Pique', 1)],
            'legal_plays': <Map<String, dynamic>>[_cardJson('Pique', 1)],
            'opponent_card_counts': <String, int>{
              'East': 8,
              'South': 8,
              'West': 8,
            },
            'cumulative_scores': <String, int>{
              'North': 0,
              'East': 0,
              'South': 0,
              'West': 0,
            },
          }, 201);
        }
        if (request.method == 'GET' &&
            request.url.path == '/api/v1/matches/m-leave-cancel') {
          restGetStateCalls++;
        }
        return _jsonResponse(<String, dynamic>{'error': 'Not Found'}, 404);
      });

      final wsClient = MatchWsClient(
        baseUrl: 'http://localhost:8080',
        channelFactory: (_) {
          wsConnectAttempts++;
          firstChannel = _FakeWebSocketChannel();
          return firstChannel;
        },
      );

      final controller = MatchController(
        apiClient: TafaronApiClient(
          baseUrl: 'http://localhost:8080',
          httpClient: mockHttp,
        ),
        wsClient: wsClient,
        wsReconnectBaseDelay: const Duration(milliseconds: 25),
        maxWsReconnectAttempts: 3,
      );
      addTearDown(controller.dispose);

      expect(await controller.createMatch(mode: 'quick_6'), isTrue);
      expect(wsConnectAttempts, 1);

      // Trigger unexpected disconnect to schedule a reconnect timer.
      await firstChannel.closeFromServer();
      await pumpEventQueue();
      expect(controller.wsConnected, isFalse);

      // Leave match before the 25ms timer fires.
      await controller.leaveMatch();
      expect(controller.matchState, isNull);

      // Wait past the scheduled reconnect delay and verify no reconnect happened.
      await Future<void>.delayed(const Duration(milliseconds: 60));
      await pumpEventQueue();

      expect(wsConnectAttempts, 1);
      expect(restGetStateCalls, 0);
      expect(controller.wsConnected, isFalse);
      expect(controller.matchState, isNull);
    });
  });

  group('Online Rooms (Models, API Client, Controller Validation)', () {
    Map<String, dynamic> roomJson({
      String roomId = 'room-1',
      String code = 'TAF123',
      String visibility = 'private',
      String status = 'waiting',
      String mode = 'standard_24',
      String hostPlayerId = 'human-1',
      int maxPlayers = 4,
      int playerCount = 1,
      String? matchId,
    }) {
      return <String, dynamic>{
        'room_id': roomId,
        'code': code,
        'visibility': visibility,
        'status': status,
        'mode': mode,
        'host_player_id': hostPlayerId,
        'max_players': maxPlayers,
        'players': <Map<String, dynamic>>[
          for (var i = 0; i < playerCount; i++)
            <String, dynamic>{
              'player_id': i == 0 ? 'human-1' : 'p-$i',
              'player_name': i == 0 ? 'Host' : 'Player $i',
              'position': i % 4,
              'is_host': i == 0,
            },
        ],
        'match_id': ?matchId,
      };
    }

    test('parses RoomModel and RoomPlayerModel safely', () {
      final room = RoomModel.fromJson(
        roomJson(visibility: 'public', playerCount: 3, matchId: null),
      );
      expect(room.roomId, 'room-1');
      expect(room.code, 'TAF123');
      expect(room.isPublic, isTrue);
      expect(room.isPrivate, isFalse);
      expect(room.playerCount, 3);
      expect(room.canStart, isFalse);
      expect(room.hasMatchStarted, isFalse);
      expect(room.players.first.isHost, isTrue);
      expect(room.players.first.seatName, 'North');

      final emptyRoom = RoomModel.fromJson(const <String, dynamic>{});
      expect(emptyRoom.maxPlayers, 4);
      expect(emptyRoom.players, isEmpty);
      expect(emptyRoom.matchId, isNull);
    });

    test(
      'calls all Room REST endpoints and enforces < 4 and > 4 validation',
      () async {
        var startCalled = false;
        final mockHttp = MockClient((request) async {
          final path = request.url.path;
          if (request.method == 'POST' && path == '/api/v1/rooms') {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            return _jsonResponse(
              roomJson(
                visibility: body['visibility'] as String? ?? 'private',
                playerCount: 1,
              ),
              201,
            );
          }
          if (request.method == 'POST' && path == '/api/v1/rooms/matchmake') {
            return _jsonResponse(
              roomJson(visibility: 'public', playerCount: 2),
            );
          }
          if (request.method == 'GET' && path == '/api/v1/rooms/public') {
            return _jsonResponse(<Map<String, dynamic>>[
              roomJson(
                roomId: 'pub-full',
                code: 'FULL04',
                visibility: 'public',
                playerCount: 4,
              ),
            ]);
          }
          if (request.method == 'POST' && path == '/api/v1/rooms/join') {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            if (body['code'] == 'OVER4') {
              return _jsonResponse(<String, dynamic>{
                'error': 'room_full',
                'message': 'room is full (4/4)',
              }, 409);
            }
            return _jsonResponse(
              roomJson(code: body['code'] as String, playerCount: 4),
            );
          }
          if (request.method == 'GET' && path == '/api/v1/rooms/room-1') {
            return _jsonResponse(
              roomJson(playerCount: 4, matchId: 'match-online-1'),
            );
          }
          if (request.method == 'POST' &&
              path == '/api/v1/rooms/room-1/start') {
            startCalled = true;
            return _jsonResponse(
              roomJson(playerCount: 4, matchId: 'match-online-1'),
            );
          }
          if (request.method == 'POST' &&
              path == '/api/v1/rooms/room-1/leave') {
            return _jsonResponse(<String, dynamic>{'ok': true});
          }
          if (request.method == 'GET' &&
              path == '/api/v1/matches/match-online-1') {
            return _jsonResponse(<String, dynamic>{
              'match_id': 'match-online-1',
              'mode': 'standard_24',
              'category': 'online',
              'status': 'waiting_contract',
              'total_deals': 24,
              'current_deal': 1,
              'current_series': 1,
              'shuffler': 0,
              'announcer': 1,
              'current_turn': 1,
              'is_human_turn': false,
              'must_pass': false,
              'opponent_card_counts': <String, int>{
                'East': 8,
                'South': 8,
                'West': 8,
              },
              'cumulative_scores': <String, int>{
                'North': 0,
                'East': 0,
                'South': 0,
                'West': 0,
              },
            });
          }
          return _jsonResponse(<String, dynamic>{'error': 'not_found'}, 404);
        });

        final apiClient = TafaronApiClient(
          baseUrl: 'http://localhost:8080',
          httpClient: mockHttp,
        );
        final wsClient = MatchWsClient(
          baseUrl: 'http://localhost:8080',
          channelFactory: (_) => throw StateError('REST fallback in test'),
        );
        final controller = MatchController(
          apiClient: apiClient,
          wsClient: wsClient,
        );
        addTearDown(controller.dispose);

        // Create private room with 1/4 players -> startCurrentRoom must reject (< 4).
        final created = await controller.createOnlineRoom(
          visibility: 'private',
          playerName: 'Host',
        );
        expect(created, isNotNull);
        expect(controller.currentRoom?.playerCount, 1);

        final startedEarly = await controller.startCurrentRoom();
        expect(startedEarly, isFalse);
        expect(startCalled, isFalse);
        expect(controller.errorMessage, contains('4 players'));

        // Leave room
        await controller.leaveCurrentRoom();
        expect(controller.currentRoom, isNull);

        // Refresh public rooms (4/4 full) -> client-side > 4 guard blocks join.
        final publicList = await controller.refreshPublicRooms();
        expect(publicList, hasLength(1));
        final joinedFull = await controller.joinPrivateRoom(
          code: 'FULL04',
          playerName: 'Guest',
        );
        expect(joinedFull, isNull);
        expect(controller.errorMessage, contains('full'));

        // Server-side 409 full room error surfaces cleanly.
        final serverFull = await controller.joinPrivateRoom(
          code: 'OVER4',
          playerName: 'Guest',
        );
        expect(serverFull, isNull);
        expect(controller.errorMessage, 'room is full (4/4)');

        // Matchmake public & refreshCurrentRoom transitions to match when matchId is set.
        final matched = await controller.matchmakePublic(playerName: 'Host');
        expect(matched?.isPublic, isTrue);
        final refreshed = await controller.refreshCurrentRoom();
        expect(refreshed?.matchId, 'match-online-1');
        expect(controller.matchState?.matchId, 'match-online-1');
      },
    );

    test('scoped feature errors: loadHistory succeeding does not clear statsError and vice versa', () async {
      var failStats = true;
      var failHistory = false;

      final mockHttp = MockClient((request) async {
        if (request.url.path == '/api/v1/stats/human-1') {
          if (failStats) {
            return _jsonResponse(<String, dynamic>{
              'error': 'stats service down',
            }, 500);
          }
          return http.Response(
            jsonEncode(<Map<String, dynamic>>[
              <String, dynamic>{
                'player_id': 'human-1',
                'category': 'offline_player',
                'matches_played': 2,
                'matches_won': 1,
                'deals_played': 12,
                'total_points': 40,
                'best_score': 80,
                'avg_points_per_deal': 3.3,
                'avg_points_per_match': 20.0,
                'win_rate': 50.0,
              },
            ]),
            200,
          );
        }
        if (request.url.path == '/api/v1/history/players/human-1') {
          if (failHistory) {
            return _jsonResponse(<String, dynamic>{
              'error': 'history service down',
            }, 500);
          }
          return http.Response(jsonEncode(<Map<String, dynamic>>[]), 200);
        }
        return _jsonResponse(<String, dynamic>{'error': 'not_found'}, 404);
      });

      final controller = MatchController(
        apiClient: TafaronApiClient(
          baseUrl: 'http://localhost:8080',
          httpClient: mockHttp,
        ),
        wsClient: MatchWsClient(
          baseUrl: 'http://localhost:8080',
          channelFactory: (_) => throw StateError('unused'),
        ),
      );
      addTearDown(controller.dispose);

      await controller.loadStats();
      expect(controller.statsError, 'stats service down');
      expect(controller.historyError, isNull);

      // loadHistory() succeeding must not overwrite or clear statsError.
      await controller.loadHistory();
      expect(controller.historyError, isNull);
      expect(controller.statsError, 'stats service down');

      // Vice versa: loadStats() succeeding must not clear historyError.
      failStats = false;
      failHistory = true;
      await controller.loadHistory();
      expect(controller.historyError, 'history service down');

      await controller.loadStats();
      expect(controller.statsError, isNull);
      expect(controller.historyError, 'history service down');

      controller.clearFeatureErrors();
      expect(controller.statsError, isNull);
      expect(controller.historyError, isNull);
    });
  });

  group('Heart Lead Allowed & Local Trick Validation', () {
    MatchStateModel buildTrickState({
      required TafaronContract? contract,
      required List<CardModel> humanHand,
      List<CardModel> legalPlays = const <CardModel>[],
      List<TrickCardModel> currentTrick = const <TrickCardModel>[],
      String status = 'playing_deal',
      bool isHumanTurn = true,
      bool mustPass = false,
    }) {
      return MatchStateModel(
        matchId: 'm-heart-lead',
        mode: 'Quick (6 Deals)',
        category: 'offline_player',
        status: status,
        totalDeals: 6,
        currentDeal: 1,
        currentSeries: 1,
        shuffler: 3,
        announcer: 0,
        activeContract: contract == null
            ? null
            : ContractRuleModel.fromJson(_contractJson(contract)),
        currentTurn: 0,
        isHumanTurn: isHumanTurn,
        mustPass: mustPass,
        humanHand: humanHand,
        legalPlays: legalPlays,
        opponentCardCounts: const <String, int>{
          'East': 8,
          'South': 8,
          'West': 8,
        },
        currentTrick: currentTrick,
        cumulativeScores: const <String, int>{
          'North': 0,
          'East': 0,
          'South': 0,
          'West': 0,
        },
      );
    }

    test('isTrickCardLocallyPlayable and computeLocalTrickLegalPlays allow mixed-hand Heart leads on Trick 1 across all trick contracts', () {
      const heart9 = CardModel(suit: 'Cœur', rank: 3, short: '9♥');
      const heartKing = CardModel(suit: 'Cœur', rank: 7, short: 'R♥');
      const club7 = CardModel(suit: 'Trèfle', rank: 1, short: '7♣');
      const spadeAce = CardModel(suit: 'Pique', rank: 8, short: 'A♠');
      const mixedHand = <CardModel>[heart9, heartKing, club7, spadeAce];

      for (final contract in const <TafaronContract>[
        TafaronContract.roiDeCoeur,
        TafaronContract.lesPlis,
        TafaronContract.lesDames,
        TafaronContract.lesCoeurs,
        TafaronContract.salade,
      ]) {
        final state = buildTrickState(
          contract: contract,
          humanHand: mixedHand,
          legalPlays: mixedHand,
        );

        expect(state.isCardLegal(heart9), isTrue);
        expect(state.isCardLegal(heartKing), isTrue);
        expect(state.isTrickCardLocallyPlayable(heart9), isTrue);
        expect(state.isTrickCardLocallyPlayable(heartKing), isTrue);
        expect(state.isTrickCardLocallyPlayable(club7), isTrue);
        expect(state.isTrickCardLocallyPlayable(spadeAce), isTrue);
        expect(state.computeLocalTrickLegalPlays(), mixedHand);
      }
    });

    test('isTrickCardLocallyPlayable returns false when activeContract is null, currentTrick has >= 4 cards, reussite, or card not in hand', () {
      const heart9 = CardModel(suit: 'Cœur', rank: 3, short: '9♥');
      const club7 = CardModel(suit: 'Trèfle', rank: 1, short: '7♣');
      const outsideCard = CardModel(suit: 'Carreau', rank: 5, short: 'V♦');

      final nullContractState = buildTrickState(
        contract: null,
        humanHand: const <CardModel>[heart9, club7],
      );
      expect(nullContractState.isTrickCardLocallyPlayable(heart9), isFalse);
      expect(nullContractState.computeLocalTrickLegalPlays(), isEmpty);

      final fullTrickState = buildTrickState(
        contract: TafaronContract.salade,
        humanHand: const <CardModel>[heart9, club7],
        currentTrick: const <TrickCardModel>[
          TrickCardModel(
            position: 1,
            player: 'East',
            card: CardModel(suit: 'Trèfle', rank: 2),
          ),
          TrickCardModel(
            position: 2,
            player: 'South',
            card: CardModel(suit: 'Trèfle', rank: 3),
          ),
          TrickCardModel(
            position: 3,
            player: 'West',
            card: CardModel(suit: 'Trèfle', rank: 4),
          ),
          TrickCardModel(
            position: 0,
            player: 'North',
            card: CardModel(suit: 'Trèfle', rank: 5),
          ),
        ],
      );
      expect(fullTrickState.isTrickCardLocallyPlayable(club7), isFalse);
      expect(fullTrickState.computeLocalTrickLegalPlays(), isEmpty);

      final reussiteState = buildTrickState(
        contract: TafaronContract.reussite,
        humanHand: const <CardModel>[heart9, club7],
      );
      expect(reussiteState.isTrickCardLocallyPlayable(heart9), isFalse);

      final validLeadState = buildTrickState(
        contract: TafaronContract.lesCoeurs,
        humanHand: const <CardModel>[heart9, club7],
      );
      expect(validLeadState.isTrickCardLocallyPlayable(outsideCard), isFalse);
    });

    test('isTrickCardLocallyPlayable enforces must-follow-suit and allows sloughing when void', () {
      const heart9 = CardModel(suit: 'Cœur', rank: 3, short: '9♥');
      const heartKing = CardModel(suit: 'Cœur', rank: 7, short: 'R♥');
      const spadeAce = CardModel(suit: 'Pique', rank: 8, short: 'A♠');

      // Following a Heart lead while holding Hearts: must play a Heart.
      final followHeartState = buildTrickState(
        contract: TafaronContract.roiDeCoeur,
        humanHand: const <CardModel>[heart9, heartKing, spadeAce],
        currentTrick: const <TrickCardModel>[
          TrickCardModel(
            position: 1,
            player: 'East',
            card: CardModel(suit: 'Cœur', rank: 1),
          ),
        ],
      );
      expect(followHeartState.isTrickCardLocallyPlayable(heart9), isTrue);
      expect(followHeartState.isTrickCardLocallyPlayable(heartKing), isTrue);
      expect(followHeartState.isTrickCardLocallyPlayable(spadeAce), isFalse);
      expect(followHeartState.computeLocalTrickLegalPlays(), const <CardModel>[
        heart9,
        heartKing,
      ]);

      // Following a Spade lead while holding a Spade: cannot play a Heart.
      final followSpadeState = buildTrickState(
        contract: TafaronContract.lesCoeurs,
        humanHand: const <CardModel>[heart9, spadeAce],
        currentTrick: const <TrickCardModel>[
          TrickCardModel(
            position: 1,
            player: 'East',
            card: CardModel(suit: 'Pique', rank: 2),
          ),
        ],
      );
      expect(followSpadeState.isTrickCardLocallyPlayable(spadeAce), isTrue);
      expect(followSpadeState.isTrickCardLocallyPlayable(heart9), isFalse);

      // Void in led suit (Carreau): sloughing any card including R♥ is allowed.
      final voidState = buildTrickState(
        contract: TafaronContract.salade,
        humanHand: const <CardModel>[heartKing, spadeAce],
        currentTrick: const <TrickCardModel>[
          TrickCardModel(
            position: 1,
            player: 'East',
            card: CardModel(suit: 'Carreau', rank: 8),
          ),
        ],
      );
      expect(voidState.isTrickCardLocallyPlayable(heartKing), isTrue);
      expect(voidState.isTrickCardLocallyPlayable(spadeAce), isTrue);
      expect(voidState.computeLocalTrickLegalPlays(), const <CardModel>[
        heartKing,
        spadeAce,
      ]);
    });

    test('RulesModel.fromJson parses "None (may open any suit)" and omitted lead_restrictions cleanly', () {
      final rules = RulesModel.fromJson(<String, dynamic>{
        'game_title': 'Tafaron',
        'players_count': 4,
        'deck_size': 32,
        'cards_per_player': 8,
        'ranks': <String>['Sept (1)', 'As (8)'],
        'suits': <String>['Trèfle (♣)', 'Cœur (♥)'],
        'turn_direction': 'Counter-clockwise',
        'trumps': 'None (Aucun)',
        'match_progression': '24 deals',
        'announcer_rotation': 'CCW',
        'shuffler_determination': 'King of Hearts',
        'contracts': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 1,
            'slug': 'roi_de_coeur',
            'name': 'Roi de cœur',
            'description': 'Avoid R♥',
            'deal_points_formula': '-40',
            'total_deal_points': -40,
            'lead_restrictions': 'None (may open any suit)',
          },
          <String, dynamic>{
            'id': 4,
            'slug': 'les_coeurs',
            'name': 'Les cœurs',
            'description': 'Avoid Hearts',
            'deal_points_formula': '-5 per Heart',
            'total_deal_points': -40,
          },
          <String, dynamic>{
            'id': 6,
            'slug': 'salade',
            'name': 'Salade',
            'description': 'Combined',
            'deal_points_formula': '-160',
            'total_deal_points': -160,
            'lead_restrictions': '',
          },
        ],
        'zero_sum_invariants': <String>['Series = 0'],
      });

      expect(rules.contracts[0].leadRestrictions, 'None (may open any suit)');
      expect(rules.contracts[1].leadRestrictions, isNull);
      expect(rules.contracts[2].leadRestrictions, isNull);
    });

    test('MatchController executes Trick 1 Heart lead with mixed hand across roi_de_coeur, les_coeurs, and salade over WS & REST and resolves Heart-led trick winner', () async {
      const leadHeart = CardModel(
        suit: 'Cœur',
        rank: 6,
        rankName: 'Dame',
        short: 'D♥',
      );
      const nonHeartInHand = CardModel(
        suit: 'Trèfle',
        rank: 1,
        rankName: 'Sept',
        short: '7♣',
      );

      for (final contract in const <TafaronContract>[
        TafaronContract.roiDeCoeur,
        TafaronContract.lesCoeurs,
        TafaronContract.salade,
      ]) {
        // 1. WebSocket Heart lead on Trick 1
        final wsSentPlayCards = <Map<String, dynamic>>[];
        final mockHttpWs = MockClient((request) async {
          if (request.method == 'POST' &&
              request.url.path == '/api/v1/matches') {
            return _jsonResponse(<String, dynamic>{
              'match_id': 'm-hl-${contract.slug}',
              'mode': 'Quick (6 Deals)',
              'category': 'offline_player',
              'status': 'playing_deal',
              'total_deals': 6,
              'current_deal': 1,
              'current_series': 1,
              'shuffler': 3,
              'announcer': 0,
              'active_contract': _contractJson(contract),
              'current_turn': 0,
              'is_human_turn': true,
              'must_pass': false,
              'human_hand': <Map<String, dynamic>>[
                leadHeart.toJson(),
                nonHeartInHand.toJson(),
              ],
              'legal_plays': <Map<String, dynamic>>[
                leadHeart.toJson(),
                nonHeartInHand.toJson(),
              ],
              'opponent_card_counts': <String, int>{
                'East': 8,
                'South': 8,
                'West': 8,
              },
              'current_trick': const <Map<String, dynamic>>[],
              'cumulative_scores': <String, int>{
                'North': 0,
                'East': 0,
                'South': 0,
                'West': 0,
              },
            }, 201);
          }
          return _jsonResponse(<String, dynamic>{
            'error': 'unexpected REST call',
          }, 500);
        });

        final wsClient = MatchWsClient(
          baseUrl: 'http://localhost:8080',
          channelFactory: (_) => _FakeWebSocketChannel(
            onClientMessage: (msg, ch) {
              if (msg['type'] == 'play_action') {
                wsSentPlayCards.add(msg);
                ch.pushJson(<String, dynamic>{
                  'type': 'action_result',
                  'action': 'Played D♥',
                  'bot_events': <Map<String, dynamic>>[
                    <String, dynamic>{
                      'position': 1,
                      'player_name': 'East (Bot)',
                      'action': 'card_played',
                      // East follows with 8♥ (lower than D♥)
                      'card': _cardJson('Cœur', 2),
                    },
                    <String, dynamic>{
                      'position': 2,
                      'player_name': 'South (Bot)',
                      'action': 'card_played',
                      // South is void in Hearts and sloughs A♠ (must NOT beat D♥)
                      'card': _cardJson('Pique', 8),
                    },
                    <String, dynamic>{
                      'position': 3,
                      'player_name': 'West (Bot)',
                      'action': 'card_played',
                      // West follows with R♥ (rank 7 > D♥ rank 6 -> West wins)
                      'card': _cardJson('Cœur', 7),
                    },
                  ],
                  'match_state': <String, dynamic>{
                    'match_id': 'm-hl-${contract.slug}',
                    'mode': 'Quick (6 Deals)',
                    'category': 'offline_player',
                    'status': 'playing_deal',
                    'total_deals': 6,
                    'current_deal': 1,
                    'current_series': 1,
                    'shuffler': 3,
                    'announcer': 0,
                    'active_contract': _contractJson(contract),
                    'current_turn': 3,
                    'is_human_turn': false,
                    'must_pass': false,
                    'human_hand': <Map<String, dynamic>>[
                      nonHeartInHand.toJson(),
                    ],
                    'legal_plays': const <Map<String, dynamic>>[],
                    'opponent_card_counts': <String, int>{
                      'East': 7,
                      'South': 7,
                      'West': 7,
                    },
                    'current_trick': const <Map<String, dynamic>>[],
                    'cumulative_scores': <String, int>{
                      'North': 0,
                      'East': 0,
                      'South': 0,
                      'West': 0,
                    },
                  },
                });
              }
            },
          ),
        );

        final wsController = MatchController(
          apiClient: TafaronApiClient(
            baseUrl: 'http://localhost:8080',
            httpClient: mockHttpWs,
          ),
          wsClient: wsClient,
        );

        expect(
          await wsController.createMatch(mode: 'quick_6', playerPosition: 0),
          isTrue,
        );
        expect(
          wsController.matchState!.isTrickCardLocallyPlayable(leadHeart),
          isTrue,
        );
        expect(await wsController.playCard(leadHeart), isTrue);
        expect(wsSentPlayCards, hasLength(1));
        expect(wsSentPlayCards.single['card'], leadHeart.toJson());
        expect(wsController.errorMessage, isNull);
        expect(wsController.lastCompletedTrick, hasLength(4));
        expect(wsController.lastCompletedTrick.first.card, leadHeart);
        expect(wsController.lastCompletedTrickWinner, TafaronSeat.west);
        wsController.dispose();

        // 2. REST fallback Heart lead on Trick 1
        var restPlayCalls = 0;
        final mockHttpRest = MockClient((request) async {
          if (request.method == 'POST' &&
              request.url.path == '/api/v1/matches') {
            return _jsonResponse(<String, dynamic>{
              'match_id': 'm-hl-rest-${contract.slug}',
              'mode': 'Quick (6 Deals)',
              'category': 'offline_player',
              'status': 'playing_deal',
              'total_deals': 6,
              'current_deal': 1,
              'current_series': 1,
              'shuffler': 3,
              'announcer': 0,
              'active_contract': _contractJson(contract),
              'current_turn': 0,
              'is_human_turn': true,
              'must_pass': false,
              'human_hand': <Map<String, dynamic>>[
                leadHeart.toJson(),
                nonHeartInHand.toJson(),
              ],
              'legal_plays': <Map<String, dynamic>>[
                leadHeart.toJson(),
                nonHeartInHand.toJson(),
              ],
              'opponent_card_counts': <String, int>{
                'East': 8,
                'South': 8,
                'West': 8,
              },
              'current_trick': const <Map<String, dynamic>>[],
              'cumulative_scores': <String, int>{
                'North': 0,
                'East': 0,
                'South': 0,
                'West': 0,
              },
            }, 201);
          }
          if (request.method == 'POST' &&
              request.url.path ==
                  '/api/v1/matches/m-hl-rest-${contract.slug}/play') {
            restPlayCalls++;
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            expect(body['action'], 'play');
            expect((body['card'] as Map<String, dynamic>)['suit'], 'Cœur');
            return _jsonResponse(<String, dynamic>{
              'success': true,
              'action': 'Played D♥',
              'bot_events': <Map<String, dynamic>>[
                <String, dynamic>{
                  'position': 1,
                  'player_name': 'East (Bot)',
                  'action': 'card_played',
                  'card': _cardJson('Cœur', 1),
                },
                <String, dynamic>{
                  'position': 2,
                  'player_name': 'South (Bot)',
                  'action': 'card_played',
                  // South is void and sloughs A♠ -> North's D♥ still wins!
                  'card': _cardJson('Pique', 8),
                },
                <String, dynamic>{
                  'position': 3,
                  'player_name': 'West (Bot)',
                  'action': 'card_played',
                  'card': _cardJson('Cœur', 4),
                },
              ],
              'match_state': <String, dynamic>{
                'match_id': 'm-hl-rest-${contract.slug}',
                'mode': 'Quick (6 Deals)',
                'category': 'offline_player',
                'status': 'playing_deal',
                'total_deals': 6,
                'current_deal': 1,
                'current_series': 1,
                'shuffler': 3,
                'announcer': 0,
                'active_contract': _contractJson(contract),
                'current_turn': 0,
                'is_human_turn': true,
                'must_pass': false,
                'human_hand': <Map<String, dynamic>>[nonHeartInHand.toJson()],
                'legal_plays': <Map<String, dynamic>>[nonHeartInHand.toJson()],
                'opponent_card_counts': <String, int>{
                  'East': 7,
                  'South': 7,
                  'West': 7,
                },
                'current_trick': const <Map<String, dynamic>>[],
                'cumulative_scores': <String, int>{
                  'North': 0,
                  'East': 0,
                  'South': 0,
                  'West': 0,
                },
              },
            });
          }
          return _jsonResponse(<String, dynamic>{'error': 'Not Found'}, 404);
        });

        final restWsClient = MatchWsClient(
          baseUrl: 'http://localhost:8080',
          channelFactory: (_) => throw StateError('REST fallback in test'),
        );
        final restController = MatchController(
          apiClient: TafaronApiClient(
            baseUrl: 'http://localhost:8080',
            httpClient: mockHttpRest,
          ),
          wsClient: restWsClient,
        );

        expect(
          await restController.createMatch(mode: 'quick_6', playerPosition: 0),
          isTrue,
        );
        expect(await restController.playCard(leadHeart), isTrue);
        expect(restPlayCalls, 1);
        expect(restController.errorMessage, isNull);
        expect(restController.lastCompletedTrick, hasLength(4));
        // D♥ (North) beats 7♣/7♥/10♥ and sloughed A♠ (South).
        expect(restController.lastCompletedTrickWinner, TafaronSeat.north);
        restController.dispose();
      }
    });

    test('waiting room WebSocket room_started auto-attaches to 4-player match with player_id', () async {
      expect(
        TafaronApiClient.buildWebSocketUri(
          'https://play.tafaron.example',
          'm42',
          playerId: 'p-south',
        ),
        Uri.parse(
          'wss://play.tafaron.example/api/v1/matches/m42/ws?player_id=p-south',
        ),
      );
      expect(
        TafaronApiClient.buildRoomWebSocketUri(
          'https://play.tafaron.example',
          'room-99',
        ),
        Uri.parse('wss://play.tafaron.example/api/v1/rooms/room-99/ws'),
      );

      final connectedUris = <Uri>[];
      late _FakeWebSocketChannel roomChannel;
      late _FakeWebSocketChannel matchChannel;
      final requestedMatchUrls = <Uri>[];

      final mockHttp = MockClient((request) async {
        if (request.method == 'POST' &&
            request.url.path == '/api/v1/rooms/join') {
          return _jsonResponse(<String, dynamic>{
            'room_id': 'room-99',
            'code': 'TAF999',
            'visibility': 'private',
            'status': 'waiting',
            'mode': 'quick_6',
            'host_player_id': 'p-host',
            'max_players': 4,
            'players': <Map<String, dynamic>>[
              <String, dynamic>{
                'player_id': 'p-host',
                'player_name': 'Alice',
                'position': 0,
                'is_host': true,
              },
              <String, dynamic>{
                'player_id': 'p-south',
                'player_name': 'Bob',
                'position': 1,
                'is_host': false,
              },
            ],
          });
        }
        if (request.method == 'GET' &&
            request.url.path == '/api/v1/matches/match-online-99') {
          requestedMatchUrls.add(request.url);
          return _jsonResponse(<String, dynamic>{
            'match_id': 'match-online-99',
            'mode': 'quick_6',
            'category': 'online',
            'status': 'waiting_contract',
            'total_deals': 6,
            'current_deal': 1,
            'current_series': 1,
            'shuffler': 0,
            'announcer': 1,
            'human_position': 1,
            'player_names': <String, String>{
              'North': 'Alice',
              'East': 'Bob',
              'South': 'Claire',
              'West': 'David',
            },
            'current_turn': 1,
            'is_human_turn': false,
            'must_pass': false,
            'opponent_card_counts': <String, int>{
              'North': 8,
              'South': 8,
              'West': 8,
            },
            'cumulative_scores': <String, int>{
              'North': 0,
              'East': 0,
              'South': 0,
              'West': 0,
            },
          });
        }
        return _jsonResponse(<String, dynamic>{'error': 'not_found'}, 404);
      });

      final wsClient = MatchWsClient(
        baseUrl: 'http://localhost:8080',
        channelFactory: (uri) {
          connectedUris.add(uri);
          if (uri.path.contains('/rooms/')) {
            roomChannel = _FakeWebSocketChannel();
            return roomChannel;
          }
          matchChannel = _FakeWebSocketChannel();
          return matchChannel;
        },
      );

      final controller = MatchController(
        apiClient: TafaronApiClient(
          baseUrl: 'http://localhost:8080',
          httpClient: mockHttp,
        ),
        wsClient: wsClient,
        roomPollInterval: const Duration(seconds: 30),
      );
      addTearDown(controller.dispose);

      final joined = await controller.joinPrivateRoom(
        code: 'TAF999',
        playerId: 'p-south',
        playerName: 'Bob',
      );
      expect(joined, isNotNull);
      expect(connectedUris.last.path, '/api/v1/rooms/room-99/ws');

      // Host starts the room -> RoomHub pushes room_started over Room WS.
      roomChannel.pushJson(<String, dynamic>{
        'type': 'room_started',
        'match_id': 'match-online-99',
        'room': <String, dynamic>{
          'room_id': 'room-99',
          'code': 'TAF999',
          'visibility': 'private',
          'status': 'started',
          'mode': 'quick_6',
          'host_player_id': 'p-host',
          'max_players': 4,
          'match_id': 'match-online-99',
          'players': const <Map<String, dynamic>>[],
        },
      });

      // Allow async _attachToMatchInternal to complete.
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(controller.matchState?.matchId, 'match-online-99');
      expect(controller.humanPosition, 1);
      expect(controller.matchState?.playerNames['North'], 'Alice');
      expect(requestedMatchUrls.single.queryParameters['player_id'], 'p-south');
      expect(connectedUris.last.path, '/api/v1/matches/match-online-99/ws');
      expect(connectedUris.last.queryParameters['player_id'], 'p-south');
    });
  });
}
