import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tafaron_app/main.dart';
import 'package:tafaron_app/models/tafaron_models.dart';
import 'package:tafaron_app/screens/rules_screen.dart';
import 'package:tafaron_app/screens/stats_history_screen.dart';
import 'package:tafaron_app/services/api_client.dart';
import 'package:tafaron_app/services/match_ws_client.dart';
import 'package:tafaron_app/state/match_controller.dart';
import 'package:tafaron_app/theme/tafaron_theme.dart';
import 'package:tafaron_app/widgets/playing_card.dart';
import 'package:tafaron_app/widgets/reussite_board_view.dart';
import 'package:tafaron_app/widgets/seat_badge.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class _FakeWebSocketSink extends Fake implements WebSocketSink {
  _FakeWebSocketSink(this._onAdd);

  final void Function(Map<String, dynamic> decoded) _onAdd;
  final Completer<void> _doneCompleter = Completer<void>();

  @override
  void add(dynamic data) {
    if (data is String) {
      _onAdd(jsonDecode(data) as Map<String, dynamic>);
    }
  }

  @override
  Future<void> get done => _doneCompleter.future;

  @override
  Future<void> close([int? closeCode, String? closeReason]) async {
    if (!_doneCompleter.isCompleted) {
      _doneCompleter.complete();
    }
  }
}

class _FakeWebSocketChannel extends Fake implements WebSocketChannel {
  _FakeWebSocketChannel({
    required void Function(
      Map<String, dynamic> message,
      _FakeWebSocketChannel channel,
    )
    onClientMessage,
  }) {
    _sink = _FakeWebSocketSink((msg) => onClientMessage(msg, this));
  }

  final StreamController<dynamic> _inbound =
      StreamController<dynamic>.broadcast();
  late final _FakeWebSocketSink _sink;

  void pushJson(Map<String, dynamic> payload) {
    if (!_inbound.isClosed) {
      _inbound.add(jsonEncode(payload));
    }
  }

  @override
  String? get protocol => null;

  @override
  int? get closeCode => null;

  @override
  String? get closeReason => null;

  @override
  Future<void> get ready => Future<void>.value();

  @override
  Stream<dynamic> get stream => _inbound.stream;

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

Map<String, dynamic> _contractRuleJson(
  TafaronContract contract, {
  String? description,
  String? leadRestrictions,
  List<String>? forbiddenOpeningRanks,
}) {
  return <String, dynamic>{
    'id': contract.id,
    'slug': contract.slug,
    'name': contract.displayName,
    'description': description ?? 'Rules for ${contract.displayName}',
    'deal_points_formula': 'Formula for ${contract.displayName}',
    'total_deal_points': contract.totalPoints,
    'lead_restrictions': ?leadRestrictions,
    'forbidden_opening_ranks': ?forbiddenOpeningRanks,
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
  testWidgets(
    'Lobby -> roi_de_coeur contract -> play trick card -> Deal Finished -40 -> Match Finished podium',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1024, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final waitingState = <String, dynamic>{
        'match_id': 'match-ui-1',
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
          _cardJson('Trèfle', 1),
        ],
        'legal_plays': null,
        'opponent_card_counts': <String, int>{'North': 8, 'East': 8, 'West': 8},
        'current_trick': null,
        'cumulative_scores': <String, int>{
          'North': 0,
          'East': 0,
          'South': 0,
          'West': 0,
        },
        'last_deal_scores': null,
      };

      final playingState = <String, dynamic>{
        ...waitingState,
        'status': 'playing_deal',
        'active_contract': _contractRuleJson(TafaronContract.roiDeCoeur),
        'unplayed_contracts': <String>[
          'Les plis',
          'Les dames',
          'Les cœurs',
          'Réussite',
          'Salade',
        ],
        'current_turn': 2,
        'is_human_turn': true,
        'legal_plays': <Map<String, dynamic>>[_cardJson('Trèfle', 1)],
        'current_trick': <Map<String, dynamic>>[
          <String, dynamic>{
            'position': 1,
            'player': 'East',
            'card': _cardJson('Trèfle', 4),
          },
        ],
      };

      final dealFinishedState = <String, dynamic>{
        ...playingState,
        'status': 'deal_finished',
        'is_human_turn': false,
        'human_hand': const <Map<String, dynamic>>[],
        'legal_plays': null,
        'opponent_card_counts': <String, int>{'North': 0, 'East': 0, 'West': 0},
        'current_trick': null,
        'cumulative_scores': <String, int>{
          'North': 0,
          'East': 0,
          'South': -40,
          'West': 0,
        },
        // Intentionally null per backend quirk #2.
        'last_deal_scores': null,
      };

      final matchFinishedState = <String, dynamic>{
        'match_id': 'match-ui-1',
        'mode': 'Quick (6 Deals)',
        'category': 'offline_player',
        'status': 'match_finished',
        'total_deals': 6,
        'current_deal': 6,
        'current_series': 1,
        'shuffler': 0,
        'announcer': 2,
        'active_contract': _contractRuleJson(TafaronContract.salade),
        'unplayed_contracts': null,
        'current_turn': 0,
        'is_human_turn': false,
        'must_pass': false,
        'human_hand': null,
        'legal_plays': null,
        'opponent_card_counts': const <String, int>{},
        'cumulative_scores': <String, int>{
          'North': -20,
          'East': 80,
          'South': -40,
          'West': -20,
        },
        'rankings': <Map<String, dynamic>>[
          <String, dynamic>{
            'rank': 1,
            'position': 1,
            'player_name': 'Bot East',
            'score': 80,
            'is_winner': true,
          },
          <String, dynamic>{
            'rank': 2,
            'position': 0,
            'player_name': 'Bot North',
            'score': -20,
            'is_winner': false,
          },
          <String, dynamic>{
            'rank': 3,
            'position': 3,
            'player_name': 'Bot West',
            'score': -20,
            'is_winner': false,
          },
          <String, dynamic>{
            'rank': 4,
            'position': 2,
            'player_name': 'Player',
            'score': -40,
            'is_winner': false,
          },
        ],
        'winner': <String, dynamic>{
          'rank': 1,
          'position': 1,
          'player_name': 'Bot East',
          'score': 80,
          'is_winner': true,
        },
      };

      String? selectedContractSent;
      final httpClient = MockClient((request) async {
        if (request.method == 'POST' && request.url.path == '/api/v1/matches') {
          return _jsonResponse(waitingState, 201);
        }
        return _jsonResponse(<String, dynamic>{'error': 'unexpected'}, 404);
      });

      final apiClient = TafaronApiClient(
        baseUrl: 'http://localhost:8080',
        httpClient: httpClient,
      );
      final wsClient = MatchWsClient(
        baseUrl: 'http://localhost:8080',
        channelFactory: (_) => _FakeWebSocketChannel(
          onClientMessage: (msg, channel) {
            switch (msg['type']) {
              case 'select_contract':
                selectedContractSent = msg['contract'] as String?;
                channel.pushJson(<String, dynamic>{
                  'type': 'action_result',
                  'action': 'select_contract',
                  'bot_events': <Map<String, dynamic>>[
                    <String, dynamic>{
                      'position': 1,
                      'player_name': 'Bot East',
                      'action': 'card_played',
                      'card': _cardJson('Trèfle', 4),
                    },
                  ],
                  'match_state': playingState,
                });
              case 'play_action':
                channel.pushJson(<String, dynamic>{
                  'type': 'action_result',
                  'action': 'play_card',
                  'bot_events': <Map<String, dynamic>>[
                    <String, dynamic>{
                      'position': 3,
                      'player_name': 'Bot West',
                      'action': 'card_played',
                      'card': _cardJson('Cœur', 7),
                    },
                  ],
                  'match_state': dealFinishedState,
                });
              case 'next_deal':
                channel.pushJson(<String, dynamic>{
                  'type': 'state',
                  'match_state': matchFinishedState,
                });
            }
          },
        ),
      );

      final controller = MatchController(
        apiClient: apiClient,
        wsClient: wsClient,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        TafaronApp(
          controller: controller,
          onCheckHealth: (_) async =>
              const HealthStatusModel(status: 'ok', version: '1.2.0'),
        ),
      );

      expect(find.text('TAFARON'), findsOneWidget);
      expect(find.byKey(const Key('start_match_button')), findsOneWidget);

      // Expand server config & test live health ping.
      await tester.ensureVisible(
        find.byKey(const Key('server_settings_toggle')),
      );
      await tester.tap(find.byKey(const Key('server_settings_toggle')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('ping_health_button')));
      await tester.tap(find.byKey(const Key('ping_health_button')));
      await tester.pumpAndSettle();
      expect(find.text('ok v1.2.0'), findsOneWidget);

      // Start match -> enters GameTableScreen with Contract Picker open.
      await tester.ensureVisible(find.byKey(const Key('start_match_button')));
      await tester.tap(find.byKey(const Key('start_match_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('contract_option_roi_de_coeur')),
        findsOneWidget,
      );
      expect(find.text('Roi de cœur'), findsOneWidget);

      // Select Roi de cœur.
      await tester.tap(find.byKey(const Key('contract_option_roi_de_coeur')));
      await tester.pumpAndSettle();

      expect(selectedContractSent, 'roi_de_coeur');
      expect(find.byKey(const Key('hand_card_7♣')), findsOneWidget);
      expect(find.byKey(const Key('hand_card_R♥')), findsOneWidget);
      expect(find.text('Bot East: 10♣'), findsOneWidget);

      // Tap legal card 7♣ -> Deal Finished overlay displays -40 client delta.
      await tester.tap(find.byKey(const Key('hand_card_7♣')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('deal_finished_overlay')), findsOneWidget);
      expect(find.text('-40'), findsWidgets);

      // Advance to Match Finished podium.
      await tester.tap(find.byKey(const Key('next_deal_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('match_finished_overlay')), findsOneWidget);
      expect(find.text('Bot East Wins!'), findsOneWidget);
      expect(find.text('+80'), findsWidgets);
    },
  );

  testWidgets('Réussite board and Pass Turn flow', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final reussitePassState = <String, dynamic>{
      'match_id': 'match-reussite-1',
      'mode': 'Quick (6 Deals)',
      'category': 'offline_player',
      'status': 'playing_deal',
      'total_deals': 6,
      'current_deal': 2,
      'current_series': 1,
      'shuffler': 0,
      'announcer': 2,
      'active_contract': _contractRuleJson(TafaronContract.reussite),
      'unplayed_contracts': <String>['Salade'],
      'current_turn': 2,
      'is_human_turn': true,
      'must_pass': true,
      'human_hand': <Map<String, dynamic>>[_cardJson('Pique', 1)],
      'legal_plays': null,
      'opponent_card_counts': <String, int>{'North': 4, 'East': 3, 'West': 5},
      'reussite_board': <String, dynamic>{
        'is_opened': true,
        'base_rank': 5,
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
          <String, dynamic>{
            'suit': 'Carreau',
            'is_open': false,
            'low_rank': 0,
            'high_rank': 0,
          },
          <String, dynamic>{
            'suit': 'Pique',
            'is_open': false,
            'low_rank': 0,
            'high_rank': 0,
          },
        ],
        'finishers': const <int>[],
      },
      'cumulative_scores': <String, int>{
        'North': 0,
        'East': 0,
        'South': 0,
        'West': 0,
      },
    };

    final afterPassState = <String, dynamic>{
      ...reussitePassState,
      'current_turn': 3,
      'is_human_turn': false,
      'must_pass': false,
    };

    var passedCalled = false;
    final httpClient = MockClient((request) async {
      if (request.method == 'POST' && request.url.path == '/api/v1/matches') {
        return _jsonResponse(reussitePassState, 201);
      }
      if (request.method == 'POST' &&
          request.url.path == '/api/v1/matches/match-reussite-1/play') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (body['action'] == 'pass') {
          passedCalled = true;
        }
        return _jsonResponse(<String, dynamic>{
          'success': true,
          'action': 'pass',
          'bot_events': const <Map<String, dynamic>>[],
          'match_state': afterPassState,
        });
      }
      return _jsonResponse(<String, dynamic>{'error': 'unexpected'}, 404);
    });

    final apiClient = TafaronApiClient(
      baseUrl: 'http://localhost:8080',
      httpClient: httpClient,
    );
    final wsClient = MatchWsClient(
      baseUrl: 'http://localhost:8080',
      channelFactory: (_) => throw StateError('Force REST fallback'),
    );
    final controller = MatchController(
      apiClient: apiClient,
      wsClient: wsClient,
    );
    addTearDown(controller.dispose);

    await controller.createMatch(playerPosition: TafaronSeat.south);

    await tester.pumpWidget(TafaronApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.byType(ReussiteBoardView), findsOneWidget);
    expect(find.text('Base: Valet (V)'), findsOneWidget);
    expect(find.byKey(const Key('reussite_pass_button')), findsOneWidget);

    await tester.tap(find.byKey(const Key('reussite_pass_button')));
    await tester.pumpAndSettle();

    expect(passedCalled, isTrue);
    expect(find.byKey(const Key('reussite_pass_button')), findsNothing);
    expect(find.text('Waiting for West...'), findsOneWidget);
  });

  testWidgets('Rules screen and Stats & History screen navigation', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1024, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final httpClient = MockClient((request) async {
      if (request.url.path == '/api/v1/rules') {
        return _jsonResponse(<String, dynamic>{
          'game_title': 'Tafaron (Barbu)',
          'players_count': 4,
          'deck_size': 32,
          'cards_per_player': 8,
          'ranks': <String>['Sept (1)', 'As (8)'],
          'suits': <String>['Trèfle (♣)', 'Cœur (♥)'],
          'turn_direction': 'Counter-clockwise',
          'trumps': 'None',
          'match_progression': '4 series × 6 contracts = 24 deals',
          'announcer_rotation': 'All 6 contracts consecutively',
          'shuffler_determination': 'Holder of R♥',
          'contracts': <Map<String, dynamic>>[
            _contractRuleJson(
              TafaronContract.roiDeCoeur,
              leadRestrictions: 'None (may open any suit)',
            ),
            _contractRuleJson(
              TafaronContract.reussite,
              forbiddenOpeningRanks: <String>['Sept (1)', 'As (8)'],
            ),
          ],
          'zero_sum_invariants': <String>['Series total across 4 players = 0'],
        });
      }
      if (request.url.path == '/api/v1/stats/human-1') {
        return _jsonResponse(<Map<String, dynamic>>[
          <String, dynamic>{
            'player_id': 'human-1',
            'category': 'offline_player',
            'category_label': 'Offline · Player Bots',
            'matches_played': 4,
            'matches_won': 3,
            'win_rate': 75.0,
            'deals_played': 24,
            'total_points': 180,
            'best_score': 120,
            'avg_points_per_deal': 7.5,
            'avg_points_per_match': 45.0,
          },
        ]);
      }
      if (request.url.path == '/api/v1/history/players/human-1') {
        return _jsonResponse(<Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'hist-1',
            'mode': 'Quick (6 Deals)',
            'category': 'offline_player',
            'total_deals': 6,
            'winner_id': 'human-1',
            'participants': <Map<String, dynamic>>[
              <String, dynamic>{
                'player_id': 'human-1',
                'player_name': 'Player',
                'position': 2,
                'final_score': 120,
                'rank': 1,
                'is_winner': true,
              },
            ],
          },
        ]);
      }
      if (request.url.path == '/api/v1/history/matches/hist-1') {
        return _jsonResponse(<String, dynamic>{
          'id': 'hist-1',
          'mode': 'Quick (6 Deals)',
          'category': 'offline_player',
          'total_deals': 6,
          'winner_id': 'human-1',
          'participants': <Map<String, dynamic>>[
            <String, dynamic>{
              'player_id': 'human-1',
              'player_name': 'Player',
              'position': 2,
              'final_score': 120,
              'rank': 1,
              'is_winner': true,
            },
          ],
          'deals': <Map<String, dynamic>>[
            <String, dynamic>{
              'deal_number': 1,
              'series_number': 1,
              'announcer': 2,
              'contract_id': 5,
              'contract': 'Réussite',
              'scores': <int>[0, 120, 200, 0],
            },
          ],
        });
      }
      return _jsonResponse(<String, dynamic>{'error': 'not_found'}, 404);
    });

    final apiClient = TafaronApiClient(
      baseUrl: 'http://localhost:8080',
      httpClient: httpClient,
    );
    final controller = MatchController(apiClient: apiClient);
    addTearDown(controller.dispose);

    await tester.pumpWidget(TafaronApp(controller: controller));

    // Navigate to RulesScreen.
    await tester.ensureVisible(find.byKey(const Key('open_rules_button')));
    await tester.tap(find.byKey(const Key('open_rules_button')));
    await tester.pumpAndSettle();
    expect(find.text('Tafaron (Barbu)'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Series total across 4 players = 0'),
      250,
    );
    expect(find.text('Series total across 4 players = 0'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    // Navigate to StatsHistoryScreen.
    await tester.ensureVisible(find.byKey(const Key('open_stats_button')));
    await tester.tap(find.byKey(const Key('open_stats_button')));
    await tester.pumpAndSettle();
    expect(find.text('Offline · Player Bots'), findsOneWidget);
    expect(find.text('75% Win Rate'), findsOneWidget);

    await tester.tap(find.text('Match History'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('history_match_hist-1')), findsOneWidget);

    await tester.tap(find.byKey(const Key('history_match_hist-1')));
    await tester.pumpAndSettle();
    expect(find.text('Deal-by-Deal Breakdown'), findsOneWidget);
    expect(find.text('Réussite'), findsOneWidget);
  });

  testWidgets(
    'Editing backend URL and tapping Start Match once uses updated controller',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1024, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final createdUrls = <String>[];
      final controllers = <String, MatchController>{};
      var oldUrlCalled = false;
      var newUrlCalled = false;

      MatchController buildControllerForUrl(String baseUrl) {
        createdUrls.add(baseUrl);
        final httpClient = MockClient((request) async {
          if (request.method == 'POST' &&
              request.url.path == '/api/v1/matches') {
            if (baseUrl == 'http://localhost:8080') {
              oldUrlCalled = true;
            } else if (baseUrl == 'http://127.0.0.1:18089') {
              newUrlCalled = true;
            }
            return _jsonResponse(<String, dynamic>{
              'match_id': 'match-url-1',
              'mode': 'Standard (24 Deals)',
              'category': 'offline_player',
              'status': 'waiting_contract',
              'total_deals': 24,
              'current_deal': 1,
              'current_series': 1,
              'shuffler': 0,
              'announcer': 2,
              'active_contract': null,
              'unplayed_contracts': <String>['Roi de cœur'],
              'current_turn': 2,
              'is_human_turn': false,
              'must_pass': false,
              'human_hand': <Map<String, dynamic>>[_cardJson('Cœur', 7)],
              'legal_plays': null,
              'opponent_card_counts': <String, int>{
                'North': 8,
                'East': 8,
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
          return _jsonResponse(<String, dynamic>{'error': 'unexpected'}, 404);
        });

        final controller = MatchController(
          apiClient: TafaronApiClient(baseUrl: baseUrl, httpClient: httpClient),
          wsClient: MatchWsClient(
            baseUrl: baseUrl,
            channelFactory: (_) => throw StateError('REST fallback in test'),
          ),
        );
        controllers[baseUrl] = controller;
        return controller;
      }

      await tester.pumpWidget(
        TafaronApp(
          initialBaseUrl: 'http://localhost:8080',
          controllerBuilder: buildControllerForUrl,
        ),
      );

      await tester.ensureVisible(
        find.byKey(const Key('server_settings_toggle')),
      );
      await tester.tap(find.byKey(const Key('server_settings_toggle')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('backend_url_field')),
        'http://127.0.0.1:18089',
      );
      await tester.ensureVisible(find.byKey(const Key('start_match_button')));
      await tester.tap(find.byKey(const Key('start_match_button')));
      await tester.pumpAndSettle();

      expect(createdUrls, <String>[
        'http://localhost:8080',
        'http://127.0.0.1:18089',
      ]);
      expect(controllers['http://localhost:8080']?.isDisposed, isTrue);
      expect(oldUrlCalled, isFalse);
      expect(newUrlCalled, isTrue);
      expect(
        find.byKey(const Key('contract_option_roi_de_coeur')),
        findsOneWidget,
      );
    },
  );

  testWidgets('Editing backend URL and tapping Rules uses updated controller', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1024, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    var oldRulesCalled = false;
    var newRulesCalled = false;

    MatchController buildControllerForUrl(String baseUrl) {
      final httpClient = MockClient((request) async {
        if (request.url.path == '/api/v1/rules') {
          if (baseUrl == 'http://localhost:8080') {
            oldRulesCalled = true;
          } else if (baseUrl == 'http://127.0.0.1:18089') {
            newRulesCalled = true;
          }
          return _jsonResponse(<String, dynamic>{
            'game_title': 'Tafaron (Updated URL)',
            'players_count': 4,
            'deck_size': 32,
            'cards_per_player': 8,
            'turn_direction': 'CCW',
            'trumps': 'None',
            'match_progression': '24 deals',
            'announcer_rotation': 'CCW',
            'shuffler_determination': 'R♥',
            'ranks': <String>['Sept'],
            'suits': <String>['Cœur'],
            'contracts': const <Map<String, dynamic>>[],
            'zero_sum_invariants': <String>['Total = 0'],
          });
        }
        return _jsonResponse(<String, dynamic>{'error': 'unexpected'}, 404);
      });

      return MatchController(
        apiClient: TafaronApiClient(baseUrl: baseUrl, httpClient: httpClient),
        wsClient: MatchWsClient(
          baseUrl: baseUrl,
          channelFactory: (_) => throw StateError('unused'),
        ),
      );
    }

    await tester.pumpWidget(
      TafaronApp(
        initialBaseUrl: 'http://localhost:8080',
        controllerBuilder: buildControllerForUrl,
      ),
    );

    await tester.ensureVisible(find.byKey(const Key('server_settings_toggle')));
    await tester.tap(find.byKey(const Key('server_settings_toggle')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('backend_url_field')),
      'http://127.0.0.1:18089',
    );
    await tester.ensureVisible(find.byKey(const Key('open_rules_button')));
    await tester.tap(find.byKey(const Key('open_rules_button')));
    await tester.pumpAndSettle();

    expect(oldRulesCalled, isFalse);
    expect(newRulesCalled, isTrue);
    expect(find.text('Tafaron (Updated URL)'), findsOneWidget);
  });

  testWidgets(
    'Lobby renders cleanly without overflow on 360x740 mobile viewport',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 740));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final apiClient = TafaronApiClient(
        baseUrl: 'http://localhost:8080',
        httpClient: MockClient(
          (_) async => _jsonResponse(<String, dynamic>{'error': 'unused'}, 404),
        ),
      );
      final controller = MatchController(apiClient: apiClient);
      addTearDown(controller.dispose);

      await tester.pumpWidget(TafaronApp(controller: controller));
      await tester.pumpAndSettle();

      expect(find.text('TAFARON'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(
        find.byKey(const Key('server_settings_toggle')),
      );
      await tester.tap(find.byKey(const Key('server_settings_toggle')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('backend_url_field')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Error banner renders above Deal and Match Finished overlays and is dismissible',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1024, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final dealFinishedState = <String, dynamic>{
        'match_id': 'match-err-1',
        'mode': 'Quick (6 Deals)',
        'category': 'offline_player',
        'status': 'deal_finished',
        'total_deals': 6,
        'current_deal': 1,
        'current_series': 1,
        'shuffler': 0,
        'announcer': 2,
        'active_contract': _contractRuleJson(TafaronContract.roiDeCoeur),
        'unplayed_contracts': <String>['Les plis'],
        'current_turn': 2,
        'is_human_turn': false,
        'must_pass': false,
        'human_hand': const <Map<String, dynamic>>[],
        'legal_plays': null,
        'opponent_card_counts': <String, int>{'North': 0, 'East': 0, 'West': 0},
        'cumulative_scores': <String, int>{
          'North': 0,
          'East': 0,
          'South': -40,
          'West': 0,
        },
      };

      final matchFinishedState = <String, dynamic>{
        ...dealFinishedState,
        'status': 'match_finished',
        'current_deal': 6,
        'opponent_card_counts': const <String, int>{},
        'rankings': <Map<String, dynamic>>[
          <String, dynamic>{
            'rank': 1,
            'position': 0,
            'player_name': 'North',
            'score': 40,
            'is_winner': true,
          },
          <String, dynamic>{
            'rank': 2,
            'position': 2,
            'player_name': 'Player',
            'score': -40,
            'is_winner': false,
          },
        ],
        'winner': <String, dynamic>{
          'rank': 1,
          'position': 0,
          'player_name': 'North',
          'score': 40,
          'is_winner': true,
        },
      };

      var createCount = 0;
      var nextDealCalls = 0;
      final httpClient = MockClient((request) async {
        if (request.method == 'POST' && request.url.path == '/api/v1/matches') {
          createCount++;
          if (createCount == 1) {
            return _jsonResponse(dealFinishedState, 201);
          }
          return _jsonResponse(<String, dynamic>{
            'error': 'rematch_failed',
            'message': 'Play Again failed on server',
          }, 500);
        }
        if (request.method == 'POST' &&
            request.url.path == '/api/v1/matches/match-err-1/next-deal') {
          nextDealCalls++;
          if (nextDealCalls == 1) {
            return _jsonResponse(<String, dynamic>{
              'error': 'next_deal_failed',
              'message': 'Next deal server error',
            }, 500);
          }
          return _jsonResponse(matchFinishedState, 200);
        }
        return _jsonResponse(<String, dynamic>{'error': 'unexpected'}, 404);
      });

      final apiClient = TafaronApiClient(
        baseUrl: 'http://localhost:8080',
        httpClient: httpClient,
      );
      final wsClient = MatchWsClient(
        baseUrl: 'http://localhost:8080',
        channelFactory: (_) => throw StateError('Force REST fallback'),
      );
      final controller = MatchController(
        apiClient: apiClient,
        wsClient: wsClient,
      );
      addTearDown(controller.dispose);

      await controller.createMatch(playerPosition: TafaronSeat.south);
      await tester.pumpWidget(TafaronApp(controller: controller));
      await tester.pumpAndSettle();

      // Fail Next Deal while Deal Finished overlay is open.
      expect(find.byKey(const Key('deal_finished_overlay')), findsOneWidget);
      await tester.tap(find.byKey(const Key('next_deal_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('table_error_banner')), findsOneWidget);
      expect(find.text('Next deal server error'), findsOneWidget);

      // Dismiss button must be clickable above the Deal Finished overlay scrim.
      await tester.tap(find.byKey(const Key('dismiss_error_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('table_error_banner')), findsNothing);

      // Succeed Next Deal -> Match Finished overlay -> fail Play Again.
      await tester.tap(find.byKey(const Key('next_deal_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('match_finished_overlay')), findsOneWidget);

      await tester.tap(find.byKey(const Key('play_again_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('table_error_banner')), findsOneWidget);
      expect(find.text('Play Again failed on server'), findsOneWidget);

      await tester.tap(find.byKey(const Key('dismiss_error_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('table_error_banner')), findsNothing);
    },
  );

  testWidgets(
    'Online Room UI: create private room, enforce < 4 start error, and join full room error',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1024, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final httpClient = MockClient((request) async {
        if (request.method == 'POST' && request.url.path == '/api/v1/rooms') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          return _jsonResponse(<String, dynamic>{
            'room_id': 'room-ui-1',
            'code': 'TAF777',
            'visibility': body['visibility'] ?? 'private',
            'status': 'waiting',
            'mode': body['mode'] ?? 'standard_24',
            'host_player_id': 'human-1',
            'max_players': 4,
            'players': <Map<String, dynamic>>[
              <String, dynamic>{
                'player_id': 'human-1',
                'player_name': 'Player',
                'position': 0,
                'is_host': true,
              },
            ],
          }, 201);
        }
        if (request.method == 'POST' &&
            request.url.path == '/api/v1/rooms/room-ui-1/leave') {
          return _jsonResponse(<String, dynamic>{'ok': true});
        }
        if (request.method == 'POST' &&
            request.url.path == '/api/v1/rooms/join') {
          return _jsonResponse(<String, dynamic>{
            'error': 'room_full',
            'message': 'Room is full (4/4 players)',
          }, 409);
        }
        return _jsonResponse(<String, dynamic>{'error': 'unexpected'}, 404);
      });

      final controller = MatchController(
        apiClient: TafaronApiClient(
          baseUrl: 'http://localhost:8080',
          httpClient: httpClient,
        ),
        wsClient: MatchWsClient(
          baseUrl: 'http://localhost:8080',
          channelFactory: (_) => throw StateError('unused'),
        ),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(TafaronApp(controller: controller));

      expect(find.byKey(const Key('online_room_card')), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('create_room_button')));
      await tester.tap(find.byKey(const Key('create_room_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('waiting_room_card')), findsOneWidget);
      expect(find.byKey(const Key('room_code_display')), findsOneWidget);
      expect(find.text('TAF777'), findsOneWidget);
      expect(find.text('1/4 Players'), findsOneWidget);

      // Tapping Start Match with 1/4 players surfaces < 4 validation error.
      await tester.ensureVisible(find.byKey(const Key('start_room_button')));
      await tester.tap(find.byKey(const Key('start_room_button')));
      await tester.pumpAndSettle();
      expect(
        find.text('Cannot start without 4 players (1/4 seated).'),
        findsOneWidget,
      );

      // Leave room -> back to online room setup, test joining full room.
      await tester.ensureVisible(find.byKey(const Key('leave_room_button')));
      await tester.tap(find.byKey(const Key('leave_room_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('online_room_card')), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('join_room_code_field')));
      await tester.enterText(
        find.byKey(const Key('join_room_code_field')),
        'FULL99',
      );
      await tester.tap(find.byKey(const Key('join_room_button')));
      await tester.pumpAndSettle();
      expect(find.text('Room is full (4/4 players)'), findsOneWidget);
    },
  );

  testWidgets(
    'ReussiteBoardView renders lanes, highlights playable slots, and triggers onSlotTap',
    (WidgetTester tester) async {
      String? tappedSuit;
      int? tappedRank;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: ReussiteBoardView(
                isOpened: true,
                baseRank: 5,
                suits: const <ReussiteSuitLaneData>[
                  ReussiteSuitLaneData(
                    suit: 'Trèfle',
                    isOpen: true,
                    lowRank: 4,
                    highRank: 6,
                  ),
                  ReussiteSuitLaneData(
                    suit: 'Cœur',
                    isOpen: false,
                    lowRank: 0,
                    highRank: 0,
                  ),
                ],
                finisherLabels: const <String>['North'],
                playableShortCards: const <String>{'9♣', 'V♥'},
                onSlotTap: (suit, rank) {
                  tappedSuit = suit;
                  tappedRank = rank;
                },
              ),
            ),
          ),
        ),
      );

      expect(find.text('Réussite Board'), findsOneWidget);
      expect(find.text('Base: Valet (V)'), findsOneWidget);
      expect(find.text('1. North'), findsOneWidget);
      expect(
        find.text('Highlighted slots match playable cards in your hand'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey<String>('empty_Trèfle_3')));
      await tester.pump();
      expect(tappedSuit, 'Trèfle');
      expect(tappedRank, 3);
    },
  );

  testWidgets(
    'Contract announcement banner, first-card flight, Dames capture badge, and Dames last-card auto-play',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1024, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final waitingState = <String, dynamic>{
        'match_id': 'match-dames-1',
        'mode': 'Quick (6 Deals)',
        'category': 'offline_player',
        'status': 'waiting_contract',
        'total_deals': 6,
        'current_deal': 1,
        'current_series': 1,
        'shuffler': 0,
        'announcer': 2,
        'active_contract': null,
        'unplayed_contracts': <String>['Les dames', 'Réussite'],
        'current_turn': 2,
        'is_human_turn': false,
        'must_pass': false,
        'human_hand': <Map<String, dynamic>>[
          _cardJson('Pique', 6), // D♠
          _cardJson('Trèfle', 1), // 7♣
        ],
        'legal_plays': null,
        'opponent_card_counts': <String, int>{'North': 2, 'East': 2, 'West': 2},
        'current_trick': null,
        'cumulative_scores': <String, int>{
          'North': 0,
          'East': 0,
          'South': 0,
          'West': 0,
        },
      };

      final firstTrickBotLeadState = <String, dynamic>{
        ...waitingState,
        'status': 'playing_deal',
        'active_contract': _contractRuleJson(TafaronContract.lesDames),
        'current_turn': 2,
        'is_human_turn': true,
        'legal_plays': <Map<String, dynamic>>[_cardJson('Pique', 6)],
        'current_trick': <Map<String, dynamic>>[
          <String, dynamic>{
            'position': 1,
            'player': 'Bot East',
            'card': _cardJson('Pique', 8), // A♠ wins
          },
        ],
      };

      final afterFirstPlayLastCardState = <String, dynamic>{
        ...firstTrickBotLeadState,
        'human_hand': <Map<String, dynamic>>[_cardJson('Trèfle', 1)],
        'legal_plays': <Map<String, dynamic>>[_cardJson('Trèfle', 1)],
        'opponent_card_counts': <String, int>{'North': 1, 'East': 1, 'West': 1},
        'current_trick': const <Map<String, dynamic>>[],
        'last_trick_winner': 1,
        'cumulative_scores': <String, int>{
          'North': 0,
          'East': -10,
          'South': 0,
          'West': 0,
        },
      };

      final dealFinishedState = <String, dynamic>{
        ...afterFirstPlayLastCardState,
        'status': 'deal_finished',
        'is_human_turn': false,
        'human_hand': const <Map<String, dynamic>>[],
        'legal_plays': null,
        'opponent_card_counts': <String, int>{'North': 0, 'East': 0, 'West': 0},
      };

      var playCalls = 0;
      final httpClient = MockClient(
        (_) async =>
            _jsonResponse(<String, dynamic>{'error': 'unexpected'}, 404),
      );
      final apiClient = TafaronApiClient(
        baseUrl: 'http://localhost:8080',
        httpClient: httpClient,
      );
      final wsClient = MatchWsClient(
        baseUrl: 'http://localhost:8080',
        channelFactory: (_) => _FakeWebSocketChannel(
          onClientMessage: (msg, channel) {
            if (msg['type'] == 'select_contract') {
              channel.pushJson(<String, dynamic>{
                'type': 'action_result',
                'action': 'select_contract',
                'bot_events': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'position': 1,
                    'player_name': 'Bot East',
                    'action': 'card_played',
                    'card': _cardJson('Pique', 8),
                  },
                ],
                'match_state': firstTrickBotLeadState,
              });
            } else if (msg['type'] == 'play_action') {
              playCalls++;
              if (playCalls == 1) {
                channel.pushJson(<String, dynamic>{
                  'type': 'action_result',
                  'action': 'play_card',
                  'bot_events': <Map<String, dynamic>>[
                    <String, dynamic>{
                      'position': 3,
                      'player_name': 'Bot West',
                      'action': 'card_played',
                      'card': _cardJson('Pique', 1),
                    },
                    <String, dynamic>{
                      'position': 0,
                      'player_name': 'Bot North',
                      'action': 'card_played',
                      'card': _cardJson('Pique', 2),
                    },
                  ],
                  'match_state': afterFirstPlayLastCardState,
                });
              } else {
                channel.pushJson(<String, dynamic>{
                  'type': 'action_result',
                  'action': 'play_card',
                  'bot_events': <Map<String, dynamic>>[
                    <String, dynamic>{
                      'position': 3,
                      'player_name': 'Bot West',
                      'action': 'card_played',
                      'card': _cardJson('Trèfle', 2),
                    },
                    <String, dynamic>{
                      'position': 0,
                      'player_name': 'Bot North',
                      'action': 'card_played',
                      'card': _cardJson('Trèfle', 3),
                    },
                    <String, dynamic>{
                      'position': 1,
                      'player_name': 'Bot East',
                      'action': 'card_played',
                      'card': _cardJson('Trèfle', 4),
                    },
                  ],
                  'match_state': dealFinishedState,
                });
              }
            }
          },
        ),
      );

      final controller = MatchController(
        apiClient: apiClient,
        wsClient: wsClient,
      );
      addTearDown(controller.dispose);

      // Start directly in waiting_contract via WS state push after REST create.
      final bootApi = TafaronApiClient(
        baseUrl: 'http://localhost:8080',
        httpClient: MockClient((_) async => _jsonResponse(waitingState, 201)),
      );
      final liveController = MatchController(
        apiClient: bootApi,
        wsClient: wsClient,
      );
      addTearDown(liveController.dispose);

      await liveController.createMatch(playerPosition: TafaronSeat.south);
      await tester.pumpWidget(TafaronApp(controller: liveController));
      await tester.pumpAndSettle();

      // Select Les dames -> announcement banner appears first in center.
      await tester.tap(find.byKey(const Key('contract_option_les_dames')));
      await tester.pump(const Duration(milliseconds: 80));
      expect(
        find.byKey(const Key('contract_announcement_banner')),
        findsOneWidget,
      );
      expect(find.text('Les dames'), findsWidgets);

      // Advance past announcement window into first-card flight, then settle.
      await tester.pump(const Duration(milliseconds: 950));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('contract_announcement_banner')),
        findsNothing,
      );

      // Play D♠ -> Bot East wins D♠ (captured badge appears on East) and
      // remaining last card 7♣ in Dames auto-plays without a second tap.
      await tester.tap(find.byKey(const Key('hand_card_D♠')));
      await tester.pumpAndSettle();

      expect(playCalls, 2);
      expect(find.byKey(const Key('deal_finished_overlay')), findsOneWidget);
      expect(find.text('D♠'), findsWidgets);
    },
  );

  testWidgets(
    'Réussite contract shows announcement banner and animates bot card plays sequentially',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1024, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final waitingState = <String, dynamic>{
        'match_id': 'match-reussite-anim',
        'mode': 'Quick (6 Deals)',
        'category': 'offline_player',
        'status': 'waiting_contract',
        'total_deals': 6,
        'current_deal': 1,
        'current_series': 1,
        'shuffler': 0,
        'announcer': 2,
        'active_contract': null,
        'unplayed_contracts': <String>['Réussite'],
        'current_turn': 2,
        'is_human_turn': false,
        'must_pass': false,
        'human_hand': <Map<String, dynamic>>[_cardJson('Trèfle', 4)],
        'legal_plays': null,
        'opponent_card_counts': <String, int>{'North': 4, 'East': 4, 'West': 4},
        'cumulative_scores': <String, int>{
          'North': 0,
          'East': 0,
          'South': 0,
          'West': 0,
        },
      };

      final reussitePlaying = <String, dynamic>{
        ...waitingState,
        'status': 'playing_deal',
        'active_contract': _contractRuleJson(TafaronContract.reussite),
        'current_turn': 2,
        'is_human_turn': true,
        'legal_plays': <Map<String, dynamic>>[_cardJson('Trèfle', 4)],
        'reussite_board': <String, dynamic>{
          'is_opened': true,
          'base_rank': 5,
          'suits': <Map<String, dynamic>>[
            <String, dynamic>{
              'suit': 'Trèfle',
              'is_open': true,
              'low_rank': 5,
              'high_rank': 5,
            },
          ],
          'finishers': const <int>[],
        },
      };

      final controller = MatchController(
        apiClient: TafaronApiClient(
          baseUrl: 'http://localhost:8080',
          httpClient: MockClient((_) async => _jsonResponse(waitingState, 201)),
        ),
        wsClient: MatchWsClient(
          baseUrl: 'http://localhost:8080',
          channelFactory: (_) => _FakeWebSocketChannel(
            onClientMessage: (msg, channel) {
              if (msg['type'] == 'select_contract') {
                channel.pushJson(<String, dynamic>{
                  'type': 'action_result',
                  'action': 'select_contract',
                  'bot_events': <Map<String, dynamic>>[
                    <String, dynamic>{
                      'position': 1,
                      'player_name': 'Bot East',
                      'action': 'card_played',
                      'card': _cardJson('Trèfle', 5),
                    },
                  ],
                  'match_state': reussitePlaying,
                });
              }
            },
          ),
        ),
      );
      addTearDown(controller.dispose);

      await controller.createMatch(playerPosition: TafaronSeat.south);
      await tester.pumpWidget(TafaronApp(controller: controller));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('contract_option_reussite')));
      await tester.pump(const Duration(milliseconds: 80));
      expect(
        find.byKey(const Key('contract_announcement_banner')),
        findsOneWidget,
      );

      await tester.pumpAndSettle();
      expect(find.byType(ReussiteBoardView), findsOneWidget);
      expect(find.text('Base: Valet (V)'), findsOneWidget);
    },
  );

  testWidgets(
    'Legal hand cards do not highlight before trick resolution completes and Roi de coeur early deal_finished transitions cleanly',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1024, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final initialState = <String, dynamic>{
        'match_id': 'match-highlight-1',
        'mode': 'Quick (6 Deals)',
        'category': 'offline_player',
        'status': 'playing_deal',
        'total_deals': 6,
        'current_deal': 1,
        'current_series': 1,
        'shuffler': 0,
        'announcer': 2,
        'active_contract': _contractRuleJson(TafaronContract.roiDeCoeur),
        'unplayed_contracts': <String>['Les plis'],
        'current_turn': 2,
        'is_human_turn': true,
        'must_pass': false,
        'human_hand': <Map<String, dynamic>>[
          _cardJson('Trèfle', 1), // 7♣
          _cardJson('Pique', 2), // 8♠
          _cardJson('Cœur', 3), // 9♥
        ],
        'legal_plays': <Map<String, dynamic>>[
          _cardJson('Trèfle', 1),
          _cardJson('Pique', 2),
        ],
        'opponent_card_counts': <String, int>{'North': 3, 'East': 3, 'West': 3},
        'current_trick': <Map<String, dynamic>>[
          <String, dynamic>{
            'position': 1,
            'player': 'Bot East',
            'card': _cardJson('Trèfle', 4),
          },
        ],
        'cumulative_scores': <String, int>{
          'North': 0,
          'East': 0,
          'South': 0,
          'West': 0,
        },
      };

      final nextTrickHumanTurnState = <String, dynamic>{
        ...initialState,
        'human_hand': <Map<String, dynamic>>[
          _cardJson('Pique', 2),
          _cardJson('Cœur', 3),
        ],
        'legal_plays': <Map<String, dynamic>>[
          _cardJson('Pique', 2),
          _cardJson('Cœur', 3),
        ],
        'opponent_card_counts': <String, int>{'North': 2, 'East': 2, 'West': 2},
        'current_trick': const <Map<String, dynamic>>[],
      };

      final earlyRoiDealFinished = <String, dynamic>{
        ...nextTrickHumanTurnState,
        'status': 'deal_finished',
        'is_human_turn': false,
        'human_hand': <Map<String, dynamic>>[_cardJson('Cœur', 3)],
        'legal_plays': null,
        'opponent_card_counts': <String, int>{'North': 1, 'East': 1, 'West': 1},
        'cumulative_scores': <String, int>{
          'North': -40,
          'East': 0,
          'South': 0,
          'West': 0,
        },
      };

      var playStep = 0;
      final controller = MatchController(
        apiClient: TafaronApiClient(
          baseUrl: 'http://localhost:8080',
          httpClient: MockClient((_) async => _jsonResponse(initialState, 201)),
        ),
        wsClient: MatchWsClient(
          baseUrl: 'http://localhost:8080',
          channelFactory: (_) => _FakeWebSocketChannel(
            onClientMessage: (msg, channel) {
              if (msg['type'] == 'play_action') {
                playStep++;
                if (playStep == 1) {
                  channel.pushJson(<String, dynamic>{
                    'type': 'action_result',
                    'action': 'play_card',
                    'bot_events': <Map<String, dynamic>>[
                      <String, dynamic>{
                        'position': 3,
                        'player_name': 'Bot West',
                        'action': 'card_played',
                        'card': _cardJson('Trèfle', 2),
                      },
                      <String, dynamic>{
                        'position': 0,
                        'player_name': 'Bot North',
                        'action': 'card_played',
                        'card': _cardJson('Trèfle', 3),
                      },
                    ],
                    'match_state': nextTrickHumanTurnState,
                  });
                } else {
                  channel.pushJson(<String, dynamic>{
                    'type': 'action_result',
                    'action': 'play_card',
                    'bot_events': <Map<String, dynamic>>[
                      <String, dynamic>{
                        'position': 3,
                        'player_name': 'Bot West',
                        'action': 'card_played',
                        'card': _cardJson('Cœur', 7), // R♥ discarded
                      },
                      <String, dynamic>{
                        'position': 0,
                        'player_name': 'Bot North',
                        'action': 'card_played',
                        'card': _cardJson('Pique', 8), // North takes R♥
                      },
                      <String, dynamic>{
                        'position': 1,
                        'player_name': 'Bot East',
                        'action': 'card_played',
                        'card': _cardJson('Pique', 1),
                      },
                    ],
                    'match_state': earlyRoiDealFinished,
                  });
                }
              }
            },
          ),
        ),
      );
      addTearDown(controller.dispose);

      await controller.createMatch(playerPosition: TafaronSeat.south);
      await tester.pumpWidget(TafaronApp(controller: controller));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('hand_card_7♣')));
      // Advance partially through trick resolution (human + bot cards still resolving).
      await tester.pump(const Duration(milliseconds: 350));

      final midTrickCard = tester.widget<PlayingCardWidget>(
        find.byKey(const Key('hand_card_8♠')),
      );
      expect(midTrickCard.isPlayable, isFalse);
      expect(find.text('Your turn — tap a highlighted card'), findsNothing);

      // Once trick animation & collection finish, legal cards highlight.
      await tester.pumpAndSettle();
      final readyCard = tester.widget<PlayingCardWidget>(
        find.byKey(const Key('hand_card_8♠')),
      );
      expect(readyCard.isPlayable, isTrue);
      expect(find.text('Your turn — tap a highlighted card'), findsOneWidget);

      // Play 8♠ -> North takes R♥ -> deal finishes immediately despite cards left in hand.
      await tester.tap(find.byKey(const Key('hand_card_8♠')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('deal_finished_overlay')), findsOneWidget);
      expect(find.text('-40'), findsWidgets);
    },
  );

  testWidgets(
    '8-card hand fits on narrow mobile viewports (393x852 and 360x740) without horizontal clipping or overflow',
    (WidgetTester tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final eightCards = <Map<String, dynamic>>[
        _cardJson('Trèfle', 1), // 7♣
        _cardJson('Trèfle', 2), // 8♣
        _cardJson('Cœur', 3), // 9♥
        _cardJson('Cœur', 4), // 10♥
        _cardJson('Carreau', 5), // V♦
        _cardJson('Carreau', 6), // D♦
        _cardJson('Pique', 7), // R♠
        _cardJson('Pique', 8), // A♠
      ];

      for (final size in const <Size>[Size(393, 852), Size(360, 740)]) {
        await tester.binding.setSurfaceSize(size);

        final initialState = <String, dynamic>{
          'match_id': 'match-mobile-${size.width.toInt()}',
          'mode': 'Quick (6 Deals)',
          'category': 'offline_player',
          'status': 'playing_deal',
          'total_deals': 6,
          'current_deal': 1,
          'current_series': 1,
          'shuffler': 0,
          'announcer': 2,
          'active_contract': _contractRuleJson(TafaronContract.lesPlis),
          'unplayed_contracts': <String>['Les dames'],
          'current_turn': 2,
          'is_human_turn': true,
          'must_pass': false,
          'human_hand': eightCards,
          'legal_plays': <Map<String, dynamic>>[
            _cardJson('Trèfle', 1),
            _cardJson('Pique', 8),
          ],
          'opponent_card_counts': <String, int>{
            'North': 8,
            'East': 8,
            'West': 8,
          },
          'current_trick': const <Map<String, dynamic>>[],
          'cumulative_scores': <String, int>{
            'North': 0,
            'East': 0,
            'South': 0,
            'West': 0,
          },
        };

        final afterPlayState = <String, dynamic>{
          ...initialState,
          'is_human_turn': false,
          'current_turn': 3,
          'human_hand': eightCards.sublist(1),
          'legal_plays': null,
          'current_trick': <Map<String, dynamic>>[
            <String, dynamic>{
              'position': 2,
              'player': 'You',
              'card': _cardJson('Trèfle', 1),
            },
          ],
        };

        Map<String, dynamic>? playedCardMsg;
        final controller = MatchController(
          apiClient: TafaronApiClient(
            baseUrl: 'http://localhost:8080',
            httpClient: MockClient(
              (_) async => _jsonResponse(initialState, 201),
            ),
          ),
          wsClient: MatchWsClient(
            baseUrl: 'http://localhost:8080',
            channelFactory: (_) => _FakeWebSocketChannel(
              onClientMessage: (msg, channel) {
                if (msg['type'] == 'play_action') {
                  playedCardMsg = msg;
                  channel.pushJson(<String, dynamic>{
                    'type': 'action_result',
                    'action': 'play_action',
                    'bot_events': const <Map<String, dynamic>>[],
                    'match_state': afterPlayState,
                  });
                }
              },
            ),
          ),
        );
        addTearDown(controller.dispose);

        await controller.createMatch(playerPosition: TafaronSeat.south);
        await tester.pumpWidget(TafaronApp(controller: controller));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);

        final handTrayFinder = find.byWidgetPredicate(
          (w) => w.runtimeType.toString() == '_HumanHandTray',
        );
        expect(handTrayFinder, findsOneWidget);
        expect(
          find.descendant(
            of: handTrayFinder,
            matching: find.byType(SingleChildScrollView),
          ),
          findsNothing,
        );

        for (final cardJson in eightCards) {
          final short = cardJson['short'] as String;
          final cardFinder = find.byKey(Key('hand_card_$short'));
          expect(cardFinder, findsOneWidget);
          final rect = tester.getRect(cardFinder);
          expect(
            rect.left,
            greaterThanOrEqualTo(0.0),
            reason: 'Card $short clipped on left at $size',
          );
          expect(
            rect.right,
            lessThanOrEqualTo(size.width),
            reason: 'Card $short clipped on right at $size',
          );
        }

        // Tap leftmost card (7♣) to verify unobstructed hit-testing despite overlap.
        await tester.tap(find.byKey(const Key('hand_card_7♣')));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(playedCardMsg, isNotNull);
        expect(
          (playedCardMsg!['card'] as Map<String, dynamic>)['rank'],
          equals(1),
        );
      }
    },
  );

  testWidgets(
    'Compact SeatBadgeWidget stress test at 112px width renders without overflow',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: TafaronTheme.darkTheme,
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 112,
                child: const SeatBadgeWidget(
                  playerName: 'AlexandrineDeLaTour1',
                  seatLabel: 'North',
                  cardCount: 8,
                  isAnnouncer: true,
                  isCurrentTurn: true,
                  score: -1200,
                  isCompact: true,
                  statusText: 'Chose Roi de cœur',
                  lastDelta: -160,
                  capturedBadges: <String>['R♥', 'D♠', 'D♥', 'D♦', 'D♣'],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(SeatBadgeWidget), findsOneWidget);
      expect(find.text('AlexandrineDeLaTour1'), findsOneWidget);
      expect(find.text('-1200'), findsOneWidget);
      expect(find.text('-160'), findsOneWidget);
    },
  );

  testWidgets(
    'Opponent SeatBadgeWidgets fit on narrow mobile viewports (393x852 and 360x740) without horizontal SingleChildScrollView clipping',
    (WidgetTester tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));

      for (final size in const <Size>[Size(393, 852), Size(360, 740)]) {
        await tester.binding.setSurfaceSize(size);

        final initialState = <String, dynamic>{
          'match_id': 'match-badges-${size.width.toInt()}',
          'mode': 'Quick (6 Deals)',
          'category': 'offline_player',
          'status': 'playing_deal',
          'total_deals': 6,
          'current_deal': 1,
          'current_series': 1,
          'shuffler': 0,
          'announcer': 1,
          'active_contract': _contractRuleJson(TafaronContract.salade),
          'unplayed_contracts': <String>['Réussite'],
          'current_turn': 0,
          'is_human_turn': false,
          'must_pass': false,
          'human_hand': <Map<String, dynamic>>[
            _cardJson('Trèfle', 1),
            _cardJson('Pique', 8),
          ],
          'legal_plays': null,
          'opponent_card_counts': <String, int>{
            'North': 8,
            'East': 8,
            'West': 8,
          },
          'current_trick': const <Map<String, dynamic>>[],
          'cumulative_scores': <String, int>{
            'North': -160,
            'East': 200,
            'South': 0,
            'West': -40,
          },
        };

        final controller = MatchController(
          apiClient: TafaronApiClient(
            baseUrl: 'http://localhost:8080',
            httpClient: MockClient(
              (_) async => _jsonResponse(initialState, 201),
            ),
          ),
          wsClient: MatchWsClient(
            baseUrl: 'http://localhost:8080',
            channelFactory: (_) =>
                _FakeWebSocketChannel(onClientMessage: (_, _) {}),
          ),
        );
        addTearDown(controller.dispose);

        await controller.createMatch(playerPosition: TafaronSeat.south);
        await tester.pumpWidget(TafaronApp(controller: controller));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);

        // No horizontal SingleChildScrollView should wrap the opponent badges.
        final horizontalScrollViews = find.byWidgetPredicate(
          (w) =>
              w is SingleChildScrollView &&
              w.scrollDirection == Axis.horizontal &&
              find
                  .descendant(
                    of: find.byWidget(w),
                    matching: find.byType(SeatBadgeWidget),
                  )
                  .evaluate()
                  .isNotEmpty,
        );
        expect(horizontalScrollViews, findsNothing);

        // Human is South (2); opponents are West (3), North (0), East (1).
        for (final seat in const <int>[3, 0, 1]) {
          final badgeFinder = find.byKey(Key('seat_badge_$seat'));
          expect(badgeFinder, findsOneWidget);
          final rect = tester.getRect(badgeFinder);
          expect(
            rect.left,
            greaterThanOrEqualTo(0.0),
            reason: 'Seat badge $seat clipped on left at $size',
          );
          expect(
            rect.right,
            lessThanOrEqualTo(size.width),
            reason: 'Seat badge $seat clipped on right at $size',
          );
        }
      }
    },
  );

  testWidgets(
    'ReussiteBoardView renders playable 10 slot on narrow mobile viewports without overflow',
    (WidgetTester tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));

      for (final size in const <Size>[Size(393, 852), Size(360, 740)]) {
        await tester.binding.setSurfaceSize(size);

        await tester.pumpWidget(
          MaterialApp(
            theme: TafaronTheme.darkTheme,
            home: Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: ReussiteBoardView(
                    isOpened: true,
                    baseRank: 4,
                    isCompact: true,
                    suits: const <ReussiteSuitLaneData>[
                      ReussiteSuitLaneData(
                        suit: 'Trèfle',
                        isOpen: true,
                        lowRank: 5,
                        highRank: 5,
                      ),
                      ReussiteSuitLaneData(
                        suit: 'Cœur',
                        isOpen: false,
                        lowRank: 0,
                        highRank: 0,
                      ),
                      ReussiteSuitLaneData(
                        suit: 'Carreau',
                        isOpen: false,
                        lowRank: 0,
                        highRank: 0,
                      ),
                      ReussiteSuitLaneData(
                        suit: 'Pique',
                        isOpen: false,
                        lowRank: 0,
                        highRank: 0,
                      ),
                    ],
                    playableShortCards: const <String>{'10♣', '10♥'},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(ReussiteBoardView), findsOneWidget);
        expect(find.text('10'), findsWidgets);
        expect(
          find.byKey(const ValueKey<String>('empty_Trèfle_4')),
          findsOneWidget,
        );
      }
    },
  );

  testWidgets(
    'Contract announcement banner fits short landscape mobile viewport (640x360) without overflow',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(640, 360));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final choosingState = <String, dynamic>{
        'match_id': 'match-banner-landscape',
        'mode': 'Quick (6 Deals)',
        'category': 'offline_player',
        'status': 'waiting_contract',
        'total_deals': 6,
        'current_deal': 1,
        'current_series': 1,
        'shuffler': 0,
        'announcer': 2,
        'active_contract': null,
        'unplayed_contracts': <String>['Les dames'],
        'current_turn': 2,
        'is_human_turn': true,
        'must_pass': false,
        'human_hand': const <Map<String, dynamic>>[],
        'legal_plays': null,
        'opponent_card_counts': <String, int>{'North': 2, 'East': 2, 'West': 2},
        'current_trick': const <Map<String, dynamic>>[],
        'cumulative_scores': <String, int>{
          'North': 0,
          'East': 0,
          'South': 0,
          'West': 0,
        },
      };

      final playingState = <String, dynamic>{
        ...choosingState,
        'status': 'playing_deal',
        'active_contract': _contractRuleJson(
          TafaronContract.lesDames,
          description: 'Avoid capturing any Queen during the deal. Each Queen costs 10 points.',
        ),
        'is_human_turn': true,
        'legal_plays': <Map<String, dynamic>>[_cardJson('Pique', 6)],
      };

      final controller = MatchController(
        apiClient: TafaronApiClient(
          baseUrl: 'http://localhost:8080',
          httpClient: MockClient((request) async {
            if (request.url.path == '/api/v1/matches' &&
                request.method == 'POST') {
              return _jsonResponse(choosingState, 201);
            }
            if (request.url.path.endsWith('/contracts') &&
                request.method == 'POST') {
              return _jsonResponse(playingState, 200);
            }
            return _jsonResponse(playingState, 200);
          }),
        ),
        wsClient: MatchWsClient(
          baseUrl: 'http://localhost:8080',
          channelFactory: (_) => _FakeWebSocketChannel(
            onClientMessage: (msg, channel) {
              if (msg['type'] == 'select_contract') {
                channel.pushJson(<String, dynamic>{
                  'type': 'action_result',
                  'action': 'select_contract',
                  'bot_events': const <Map<String, dynamic>>[],
                  'match_state': playingState,
                });
              }
            },
          ),
        ),
      );
      addTearDown(controller.dispose);

      await controller.createMatch(playerPosition: TafaronSeat.south);
      await tester.pumpWidget(TafaronApp(controller: controller));
      await tester.pumpAndSettle();

      await controller.selectContract(TafaronContract.lesDames.displayName);
      await tester.pump(const Duration(milliseconds: 80));

      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const Key('contract_announcement_banner')),
        findsOneWidget,
      );

      // Dismiss timer cleanly before test ends.
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'MatchFinishedOverlay renders long player names and buttons without overflow on mobile (360x740 and 393x852)',
    (WidgetTester tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));

      for (final size in const <Size>[Size(360, 740), Size(393, 852)]) {
        await tester.binding.setSurfaceSize(size);

        final finishedState = <String, dynamic>{
          'match_id': 'match-finished-${size.width.toInt()}',
          'mode': 'Quick (6 Deals)',
          'category': 'offline_player',
          'status': 'match_finished',
          'total_deals': 6,
          'current_deal': 6,
          'current_series': 1,
          'shuffler': 0,
          'announcer': 2,
          'active_contract': _contractRuleJson(TafaronContract.salade),
          'unplayed_contracts': const <String>[],
          'current_turn': 0,
          'is_human_turn': false,
          'must_pass': false,
          'human_hand': const <Map<String, dynamic>>[],
          'legal_plays': null,
          'opponent_card_counts': const <String, int>{
            'North': 0,
            'East': 0,
            'West': 0,
          },
          'current_trick': const <Map<String, dynamic>>[],
          'cumulative_scores': const <String, int>{
            'North': 120,
            'East': 80,
            'South': -40,
            'West': -160,
          },
          'rankings': const <Map<String, dynamic>>[
            <String, dynamic>{
              'rank': 1,
              'position': 0,
              'seat_name': 'North',
              'player_name': 'AlexandrineDeLaTourDuPin',
              'score': 120,
              'is_winner': true,
            },
            <String, dynamic>{
              'rank': 2,
              'position': 1,
              'seat_name': 'East',
              'player_name': 'BartholomewMontgomeryIII',
              'score': 80,
              'is_winner': false,
            },
            <String, dynamic>{
              'rank': 3,
              'position': 2,
              'seat_name': 'South',
              'player_name': 'MaximilienDeRobespierre',
              'score': -40,
              'is_winner': false,
            },
            <String, dynamic>{
              'rank': 4,
              'position': 3,
              'seat_name': 'West',
              'player_name': 'GaspardDeLaNuitEternelle',
              'score': -160,
              'is_winner': false,
            },
          ],
        };

        final controller = MatchController(
          apiClient: TafaronApiClient(
            baseUrl: 'http://localhost:8080',
            httpClient: MockClient(
              (_) async => _jsonResponse(finishedState, 201),
            ),
          ),
          wsClient: MatchWsClient(
            baseUrl: 'http://localhost:8080',
            channelFactory: (_) =>
                _FakeWebSocketChannel(onClientMessage: (_, _) {}),
          ),
        );
        addTearDown(controller.dispose);

        await controller.createMatch(playerPosition: TafaronSeat.south);
        await tester.pumpWidget(TafaronApp(controller: controller));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('match_finished_overlay')), findsOneWidget);
        expect(
          find.byKey(const Key('match_finished_stats_button')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('back_to_lobby_button')), findsOneWidget);

        final statsRect = tester.getRect(
          find.byKey(const Key('match_finished_stats_button')),
        );
        final backRect = tester.getRect(
          find.byKey(const Key('back_to_lobby_button')),
        );
        expect(statsRect.right, lessThanOrEqualTo(size.width));
        expect(backRect.right, lessThanOrEqualTo(size.width));
      }
    },
  );

  testWidgets(
    'LobbyScreen renders equal-height Match Length tiles, 4-segment seat picker, and single-line Stats & History button at 393x852',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final controller = MatchController(
        apiClient: TafaronApiClient(
          baseUrl: 'http://localhost:8080',
          httpClient: MockClient(
            (_) async => _jsonResponse(<String, dynamic>{'status': 'ok'}, 200),
          ),
        ),
        wsClient: MatchWsClient(
          baseUrl: 'http://localhost:8080',
          channelFactory: (_) =>
              _FakeWebSocketChannel(onClientMessage: (_, _) {}),
        ),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(TafaronApp(controller: controller));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);

      // Equal-height Match Length tiles.
      final standardTile = find.ancestor(
        of: find.text('Standard · 24 Deals'),
        matching: find.byType(InkWell),
      );
      final quickTile = find.ancestor(
        of: find.text('Quick · 6 Deals'),
        matching: find.byType(InkWell),
      );
      expect(standardTile, findsOneWidget);
      expect(quickTile, findsOneWidget);
      expect(
        tester.getSize(standardTile).height,
        equals(tester.getSize(quickTile).height),
      );

      // 4-segment seat picker renders all 4 seats without overflow.
      final seatSegmented = find.byType(SegmentedButton<int>);
      expect(seatSegmented, findsOneWidget);
      for (final seatName in TafaronSeat.names) {
        expect(
          find.descendant(of: seatSegmented, matching: find.text(seatName)),
          findsOneWidget,
        );
      }

      // Stats & History button renders on a single line.
      final statsButton = find.byKey(const Key('open_stats_button'));
      await tester.ensureVisible(statsButton);
      await tester.pumpAndSettle();
      expect(statsButton, findsOneWidget);
      final statsText = find.descendant(
        of: statsButton,
        matching: find.text('Stats & History'),
      );
      expect(statsText, findsOneWidget);
      final textWidget = tester.widget<Text>(statsText);
      expect(textWidget.maxLines, 1);
      expect(textWidget.softWrap, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'StatsHistoryScreen calls getPlayerStats once on refresh when stats fails and history succeeds',
    (WidgetTester tester) async {
      var statsCalls = 0;
      var historyCalls = 0;

      final controller = MatchController(
        apiClient: TafaronApiClient(
          baseUrl: 'http://localhost:8080',
          httpClient: MockClient((request) async {
            if (request.url.path == '/api/v1/stats/human-1') {
              statsCalls++;
              return _jsonResponse(<String, dynamic>{
                'error': 'stats backend failed',
              }, 500);
            }
            if (request.url.path == '/api/v1/history/players/human-1') {
              historyCalls++;
              return http.Response(jsonEncode(<Map<String, dynamic>>[]), 200);
            }
            return _jsonResponse(<String, dynamic>{'error': 'not_found'}, 404);
          }),
        ),
        wsClient: MatchWsClient(
          baseUrl: 'http://localhost:8080',
          channelFactory: (_) =>
              _FakeWebSocketChannel(onClientMessage: (_, _) {}),
        ),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(home: StatsHistoryScreen(controller: controller)),
      );
      await tester.pumpAndSettle();

      expect(statsCalls, 1);
      expect(historyCalls, 1);
      expect(find.text('stats backend failed'), findsOneWidget);

      await tester.tap(find.byKey(const Key('refresh_stats_history_button')));
      await tester.pumpAndSettle();

      expect(statsCalls, 2);
      expect(historyCalls, 2);
      expect(find.text('stats backend failed'), findsOneWidget);
    },
  );

  testWidgets(
    'LobbyScreen expands collapsed server settings and shows error when invalid backend URL blocks an action',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1024, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      MatchController buildControllerForUrl(String baseUrl) {
        return MatchController(
          apiClient: TafaronApiClient(
            baseUrl: baseUrl,
            httpClient: MockClient((_) async {
              return _jsonResponse(<String, dynamic>{'error': 'unused'}, 404);
            }),
          ),
          wsClient: MatchWsClient(
            baseUrl: baseUrl,
            channelFactory: (_) => throw StateError('REST fallback in test'),
          ),
        );
      }

      await tester.pumpWidget(
        TafaronApp(
          initialBaseUrl: 'http://localhost:8080',
          controllerBuilder: buildControllerForUrl,
        ),
      );
      await tester.pumpAndSettle();

      // Open server settings, enter an invalid URL, then collapse settings again.
      await tester.ensureVisible(
        find.byKey(const Key('server_settings_toggle')),
      );
      await tester.tap(find.byKey(const Key('server_settings_toggle')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('backend_url_field')),
        'http://',
      );
      await tester.tap(find.byKey(const Key('server_settings_toggle')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('backend_url_field')), findsNothing);

      // Tapping Start Match should expand server settings and surface the error.
      await tester.ensureVisible(find.byKey(const Key('start_match_button')));
      await tester.tap(find.byKey(const Key('start_match_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('backend_url_field')), findsOneWidget);
      expect(
        find.textContaining('Invalid server URL:'),
        findsAtLeastNWidgets(1),
      );
      expect(find.byType(SnackBar), findsOneWidget);
    },
  );

  testWidgets(
    'GameTableScreen leave confirmation dialog Stay and Leave flow at 393x852',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final matchState = <String, dynamic>{
        'match_id': 'match-leave-393',
        'mode': 'Quick (6 Deals)',
        'category': 'offline_player',
        'status': 'playing_deal',
        'total_deals': 6,
        'current_deal': 1,
        'current_series': 1,
        'shuffler': 0,
        'announcer': 2,
        'active_contract': _contractRuleJson(TafaronContract.lesPlis),
        'unplayed_contracts': <String>['Les dames'],
        'current_turn': 2,
        'is_human_turn': true,
        'must_pass': false,
        'human_hand': <Map<String, dynamic>>[
          _cardJson('Trèfle', 1),
          _cardJson('Cœur', 3),
        ],
        'legal_plays': <Map<String, dynamic>>[_cardJson('Trèfle', 1)],
        'opponent_card_counts': <String, int>{'North': 2, 'East': 2, 'West': 2},
        'current_trick': const <Map<String, dynamic>>[],
        'cumulative_scores': <String, int>{
          'North': 0,
          'East': 0,
          'South': 0,
          'West': 0,
        },
      };

      final controller = MatchController(
        apiClient: TafaronApiClient(
          baseUrl: 'http://localhost:8080',
          httpClient: MockClient((_) async => _jsonResponse(matchState, 201)),
        ),
        wsClient: MatchWsClient(
          baseUrl: 'http://localhost:8080',
          channelFactory: (_) =>
              _FakeWebSocketChannel(onClientMessage: (_, _) {}),
        ),
      );
      addTearDown(controller.dispose);

      await controller.createMatch(playerPosition: TafaronSeat.south);
      await tester.pumpWidget(TafaronApp(controller: controller));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('leave_match_button')), findsOneWidget);

      // Tap leave -> dialog appears -> tap Stay -> remains in match.
      await tester.tap(find.byKey(const Key('leave_match_button')));
      await tester.pumpAndSettle();

      expect(find.text('Leave Match?'), findsOneWidget);
      expect(find.text('Stay'), findsOneWidget);
      expect(find.text('Leave'), findsOneWidget);

      await tester.tap(find.text('Stay'));
      await tester.pumpAndSettle();

      expect(find.text('Leave Match?'), findsNothing);
      expect(controller.matchState, isNotNull);
      expect(find.byKey(const Key('leave_match_button')), findsOneWidget);

      // Tap leave again -> tap Leave -> returns to Lobby.
      await tester.tap(find.byKey(const Key('leave_match_button')));
      await tester.pumpAndSettle();
      expect(find.text('Leave Match?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Leave'));
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Leave Match?'), findsNothing);
      expect(tester.takeException(), isNull);
      expect(controller.matchState, isNull);
      expect(find.byKey(const Key('start_match_button')), findsOneWidget);
    },
  );

  testWidgets(
    'GameTableScreen shows ws_reconnect_button when disconnected and reconnects on tap at 393x852',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final matchState = <String, dynamic>{
        'match_id': 'match-ws-reconnect-393',
        'mode': 'Quick (6 Deals)',
        'category': 'offline_player',
        'status': 'playing_deal',
        'total_deals': 6,
        'current_deal': 1,
        'current_series': 1,
        'shuffler': 0,
        'announcer': 2,
        'active_contract': _contractRuleJson(TafaronContract.lesPlis),
        'unplayed_contracts': <String>['Les dames'],
        'current_turn': 2,
        'is_human_turn': true,
        'must_pass': false,
        'human_hand': <Map<String, dynamic>>[_cardJson('Trèfle', 1)],
        'legal_plays': <Map<String, dynamic>>[_cardJson('Trèfle', 1)],
        'opponent_card_counts': <String, int>{'North': 1, 'East': 1, 'West': 1},
        'current_trick': const <Map<String, dynamic>>[],
        'cumulative_scores': <String, int>{
          'North': 0,
          'East': 0,
          'South': 0,
          'West': 0,
        },
      };

      var wsAttempts = 0;
      var getStateSent = false;

      final controller = MatchController(
        apiClient: TafaronApiClient(
          baseUrl: 'http://localhost:8080',
          httpClient: MockClient((request) async {
            if (request.method == 'POST' &&
                request.url.path == '/api/v1/matches') {
              return _jsonResponse(matchState, 201);
            }
            return _jsonResponse(matchState, 200);
          }),
        ),
        wsClient: MatchWsClient(
          baseUrl: 'http://localhost:8080',
          channelFactory: (_) {
            wsAttempts++;
            if (wsAttempts == 1) {
              throw StateError('initial WS offline');
            }
            return _FakeWebSocketChannel(
              onClientMessage: (msg, channel) {
                if (msg['type'] == 'get_state') {
                  getStateSent = true;
                  channel.pushJson(<String, dynamic>{
                    'type': 'match_state',
                    'match_state': matchState,
                  });
                }
              },
            );
          },
        ),
      );
      addTearDown(controller.dispose);

      await controller.createMatch(playerPosition: TafaronSeat.south);
      await tester.pumpWidget(TafaronApp(controller: controller));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(controller.wsConnected, isFalse);
      expect(find.text('REST'), findsOneWidget);
      expect(find.byKey(const Key('ws_reconnect_button')), findsOneWidget);

      await tester.tap(find.byKey(const Key('ws_reconnect_button')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(wsAttempts, greaterThanOrEqualTo(2));
      expect(getStateSent, isTrue);
      expect(controller.wsConnected, isTrue);
      expect(find.text('Live'), findsOneWidget);
      expect(find.byKey(const Key('ws_reconnect_button')), findsNothing);
    },
  );

  testWidgets(
    'GameTableScreen _DealFinishedOverlay renders cleanly without overflow at 393x852',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final dealFinishedState = <String, dynamic>{
        'match_id': 'match-deal-finished-393',
        'mode': 'Quick (6 Deals)',
        'category': 'offline_player',
        'status': 'deal_finished',
        'total_deals': 6,
        'current_deal': 1,
        'current_series': 1,
        'shuffler': 0,
        'announcer': 2,
        'active_contract': _contractRuleJson(TafaronContract.roiDeCoeur),
        'unplayed_contracts': <String>['Les plis', 'Les dames'],
        'current_turn': 2,
        'is_human_turn': false,
        'must_pass': false,
        'human_hand': const <Map<String, dynamic>>[],
        'legal_plays': null,
        'opponent_card_counts': <String, int>{'North': 0, 'East': 0, 'West': 0},
        'current_trick': const <Map<String, dynamic>>[],
        'cumulative_scores': <String, int>{
          'North': 0,
          'East': -40,
          'South': 0,
          'West': 0,
        },
      };

      final controller = MatchController(
        apiClient: TafaronApiClient(
          baseUrl: 'http://localhost:8080',
          httpClient: MockClient(
            (_) async => _jsonResponse(dealFinishedState, 201),
          ),
        ),
        wsClient: MatchWsClient(
          baseUrl: 'http://localhost:8080',
          channelFactory: (_) =>
              _FakeWebSocketChannel(onClientMessage: (_, _) {}),
        ),
      );
      addTearDown(controller.dispose);

      await controller.createMatch(playerPosition: TafaronSeat.south);
      await tester.pumpWidget(TafaronApp(controller: controller));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('deal_finished_overlay')), findsOneWidget);
      expect(find.text('Deal 1 of 6 Complete'), findsOneWidget);
      expect(find.text('Roi de cœur'), findsWidgets);
      expect(find.byKey(const Key('next_deal_button')), findsOneWidget);
      expect(find.text('Next Deal'), findsOneWidget);
    },
  );

  testWidgets(
    'RulesScreen renders error with Retry and loaded state cleanly at 393x852',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      var rulesCalls = 0;
      final controller = MatchController(
        apiClient: TafaronApiClient(
          baseUrl: 'http://localhost:8080',
          httpClient: MockClient((request) async {
            if (request.url.path == '/api/v1/rules') {
              rulesCalls++;
              if (rulesCalls == 1) {
                return _jsonResponse(<String, dynamic>{
                  'error': 'rules_unavailable',
                  'message': 'rules backend unavailable',
                }, 500);
              }
              return _jsonResponse(<String, dynamic>{
                'game_title': 'Tafaron (Barbu)',
                'players_count': 4,
                'deck_size': 32,
                'cards_per_player': 8,
                'turn_direction': 'Counter-clockwise',
                'trumps': 'None',
                'match_progression': '4 announcers × 6 contracts = 24 deals',
                'announcer_rotation': 'CCW after 6 deals',
                'shuffler_determination': 'King of Hearts',
                'ranks': <String>[
                  'Sept',
                  'Huit',
                  'Neuf',
                  'Dix',
                  'Valet',
                  'Dame',
                  'Roi',
                  'As',
                ],
                'suits': <String>['Trèfle', 'Cœur', 'Carreau', 'Pique'],
                'contracts': <Map<String, dynamic>>[
                  _contractRuleJson(
                    TafaronContract.roiDeCoeur,
                    leadRestrictions: 'None (may open any suit)',
                  ),
                  _contractRuleJson(
                    TafaronContract.reussite,
                    forbiddenOpeningRanks: <String>['Sept', 'As'],
                  ),
                ],
                'zero_sum_invariants': <String>[
                  'Every 6-deal series sums to 0.',
                  'Full 24-deal match sums to 0.',
                ],
              });
            }
            return _jsonResponse(<String, dynamic>{'error': 'unexpected'}, 404);
          }),
        ),
        wsClient: MatchWsClient(
          baseUrl: 'http://localhost:8080',
          channelFactory: (_) => throw StateError('unused'),
        ),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: TafaronTheme.darkTheme,
          home: RulesScreen(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(rulesCalls, 1);
      expect(find.text('rules backend unavailable'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(rulesCalls, 2);
      expect(find.text('Tafaron (Barbu)'), findsOneWidget);
      expect(find.text('Deck & Suits'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('The 6 Contracts'), 200);
      expect(find.text('The 6 Contracts'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Roi de cœur'), 200);
      expect(find.text('Roi de cœur'), findsOneWidget);
      expect(find.text('Lead: None (may open any suit)'), findsOneWidget);
      expect(find.textContaining('Lead Restriction:'), findsNothing);
      expect(find.textContaining('No Heart'), findsNothing);
    },
  );

  testWidgets(
    'StatsHistoryScreen renders empty states for Player Stats and Match History at 393x852',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final controller = MatchController(
        apiClient: TafaronApiClient(
          baseUrl: 'http://localhost:8080',
          httpClient: MockClient((request) async {
            if (request.url.path == '/api/v1/stats/human-1') {
              return _jsonResponse(const <Map<String, dynamic>>[]);
            }
            if (request.url.path == '/api/v1/history/players/human-1') {
              return _jsonResponse(const <Map<String, dynamic>>[]);
            }
            return _jsonResponse(<String, dynamic>{'error': 'unexpected'}, 404);
          }),
        ),
        wsClient: MatchWsClient(
          baseUrl: 'http://localhost:8080',
          channelFactory: (_) => throw StateError('unused'),
        ),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: TafaronTheme.darkTheme,
          home: StatsHistoryScreen(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        find.text(
          'No player statistics recorded yet.\nFinish a match to view category metrics.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Match History'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('No completed matches in history yet.'), findsOneWidget);
    },
  );

  testWidgets(
    'StatsHistoryScreen renders error banners for Player Stats and Match History at 393x852',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final controller = MatchController(
        apiClient: TafaronApiClient(
          baseUrl: 'http://localhost:8080',
          httpClient: MockClient((request) async {
            if (request.url.path == '/api/v1/stats/human-1') {
              return _jsonResponse(<String, dynamic>{
                'error': 'stats service failed',
              }, 500);
            }
            if (request.url.path == '/api/v1/history/players/human-1') {
              return _jsonResponse(<String, dynamic>{
                'error': 'history service failed',
              }, 500);
            }
            return _jsonResponse(<String, dynamic>{'error': 'unexpected'}, 404);
          }),
        ),
        wsClient: MatchWsClient(
          baseUrl: 'http://localhost:8080',
          channelFactory: (_) => throw StateError('unused'),
        ),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: TafaronTheme.darkTheme,
          home: StatsHistoryScreen(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('stats service failed'), findsOneWidget);

      await tester.tap(find.text('Match History'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('history service failed'), findsOneWidget);
    },
  );

  testWidgets(
    'RulesScreen displays Lead: None neutrally without Heart-lead restriction across all trick contracts',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final controller = MatchController(
        apiClient: TafaronApiClient(
          baseUrl: 'http://localhost:8080',
          httpClient: MockClient((request) async {
            if (request.url.path == '/api/v1/rules') {
              return _jsonResponse(<String, dynamic>{
                'game_title': 'Tafaron (Barbu)',
                'players_count': 4,
                'deck_size': 32,
                'cards_per_player': 8,
                'turn_direction': 'Counter-clockwise',
                'trumps': 'None',
                'match_progression': '4 announcers × 6 contracts = 24 deals',
                'announcer_rotation': 'All 6 contracts in a row',
                'shuffler_determination': 'Holder of R♥',
                'ranks': <String>[
                  'Sept (1)',
                  'Huit (2)',
                  'Neuf (3)',
                  'Dix (4)',
                  'Valet (5)',
                  'Dame (6)',
                  'Roi (7)',
                  'As (8)',
                ],
                'suits': <String>[
                  'Trèfle (♣)',
                  'Cœur (♥)',
                  'Carreau (♦)',
                  'Pique (♠)',
                ],
                'contracts': <Map<String, dynamic>>[
                  _contractRuleJson(
                    TafaronContract.roiDeCoeur,
                    leadRestrictions: 'None (may open any suit)',
                  ),
                  _contractRuleJson(
                    TafaronContract.lesPlis,
                    leadRestrictions: 'None (may open any suit)',
                  ),
                  _contractRuleJson(
                    TafaronContract.lesDames,
                    leadRestrictions: 'None (may open any suit)',
                  ),
                  _contractRuleJson(
                    TafaronContract.lesCoeurs,
                    leadRestrictions: 'None (may open any suit)',
                  ),
                  _contractRuleJson(
                    TafaronContract.reussite,
                    forbiddenOpeningRanks: <String>['Sept (1)', 'As (8)'],
                  ),
                  _contractRuleJson(
                    TafaronContract.salade,
                    leadRestrictions: 'None (may open any suit)',
                  ),
                ],
                'zero_sum_invariants': <String>[
                  'Every 6-deal series sums to 0.',
                ],
              });
            }
            return _jsonResponse(<String, dynamic>{'error': 'unexpected'}, 404);
          }),
        ),
        wsClient: MatchWsClient(
          baseUrl: 'http://localhost:8080',
          channelFactory: (_) => throw StateError('unused'),
        ),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: TafaronTheme.darkTheme,
          home: RulesScreen(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.textContaining('Lead Restriction:'), findsNothing);
      expect(find.textContaining('must be broken'), findsNothing);
      expect(find.textContaining('No Heart'), findsNothing);

      await tester.scrollUntilVisible(find.text('Roi de cœur'), 200);
      final leadLabelFinder = find.text('Lead: None (may open any suit)');
      expect(leadLabelFinder, findsWidgets);

      final leadText = tester.widget<Text>(leadLabelFinder.first);
      expect(
        leadText.style?.color,
        TafaronTheme.darkTheme.colorScheme.onSurfaceVariant,
      );

      await tester.scrollUntilVisible(
        find.text('Forbidden Openings: Sept (1), As (8)'),
        200,
      );
      final forbiddenText = tester.widget<Text>(
        find.text('Forbidden Openings: Sept (1), As (8)'),
      );
      expect(forbiddenText.style?.color, TafaronColors.dark.brassBright);

      await tester.scrollUntilVisible(find.text('Salade'), 200);
      expect(find.text('Salade'), findsOneWidget);
      expect(find.textContaining('Lead Restriction:'), findsNothing);
      expect(find.textContaining('must be broken'), findsNothing);
    },
  );

  testWidgets(
    'ContractPickerPanel fallback descriptions do not state Hearts must be broken',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1024, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final waitingState = <String, dynamic>{
        'match_id': 'match-fallback-desc',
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
          _cardJson('Cœur', 3),
          _cardJson('Trèfle', 1),
        ],
        'legal_plays': null,
        'opponent_card_counts': <String, int>{'North': 8, 'East': 8, 'West': 8},
        'current_trick': null,
        'cumulative_scores': <String, int>{
          'North': 0,
          'East': 0,
          'South': 0,
          'West': 0,
        },
      };

      final controller = MatchController(
        apiClient: TafaronApiClient(
          baseUrl: 'http://localhost:8080',
          httpClient: MockClient((request) async {
            if (request.method == 'POST' &&
                request.url.path == '/api/v1/matches') {
              return _jsonResponse(waitingState, 201);
            }
            return _jsonResponse(<String, dynamic>{'error': 'unexpected'}, 404);
          }),
        ),
        wsClient: MatchWsClient(
          baseUrl: 'http://localhost:8080',
          channelFactory: (_) =>
              _FakeWebSocketChannel(onClientMessage: (_, _) {}),
        ),
      );
      addTearDown(controller.dispose);

      await controller.createMatch(playerPosition: TafaronSeat.south);
      expect(controller.rules, isNull);

      await tester.pumpWidget(TafaronApp(controller: controller));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('contract_option_roi_de_coeur')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('contract_option_les_coeurs')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('contract_option_salade')), findsOneWidget);

      expect(
        find.text(
          'Avoid the King of Hearts (-40). Deal ends immediately when R♥ is taken.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Avoid taking Hearts (-5 pts per Heart).'),
        findsOneWidget,
      );
      expect(
        find.text('All negative contracts combined (-160 total penalty).'),
        findsOneWidget,
      );
      expect(find.textContaining('broken'), findsNothing);
      expect(find.textContaining('forbid'), findsNothing);
    },
  );

  testWidgets(
    'GameTableScreen enables and plays Heart card on trick lead with mixed hand in roi_de_coeur, les_coeurs, and salade',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1024, 820));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      for (final contract in <TafaronContract>[
        TafaronContract.roiDeCoeur,
        TafaronContract.lesCoeurs,
        TafaronContract.salade,
      ]) {
        final leadState = <String, dynamic>{
          'match_id': 'match-heart-lead-${contract.slug}',
          'mode': 'Quick (6 Deals)',
          'category': 'offline_player',
          'status': 'playing_deal',
          'total_deals': 6,
          'current_deal': 1,
          'current_series': 1,
          'shuffler': 0,
          'announcer': 2,
          'active_contract': _contractRuleJson(contract),
          'unplayed_contracts': <String>['Les plis'],
          'current_turn': 2,
          'is_human_turn': true,
          'must_pass': false,
          'human_hand': <Map<String, dynamic>>[
            _cardJson('Cœur', 3), // 9♥
            _cardJson('Trèfle', 1), // 7♣
          ],
          'legal_plays': <Map<String, dynamic>>[
            _cardJson('Cœur', 3),
            _cardJson('Trèfle', 1),
          ],
          'opponent_card_counts': <String, int>{
            'North': 2,
            'East': 2,
            'West': 2,
          },
          'current_trick': const <Map<String, dynamic>>[],
          'cumulative_scores': <String, int>{
            'North': 0,
            'East': 0,
            'South': 0,
            'West': 0,
          },
        };

        final afterLeadState = <String, dynamic>{
          ...leadState,
          'current_turn': 3,
          'is_human_turn': false,
          'human_hand': <Map<String, dynamic>>[_cardJson('Trèfle', 1)],
          'legal_plays': null,
          'current_trick': <Map<String, dynamic>>[
            <String, dynamic>{
              'position': 2,
              'player': 'South',
              'card': _cardJson('Cœur', 3),
            },
          ],
        };

        String? playedSuit;
        int? playedRank;

        final controller = MatchController(
          apiClient: TafaronApiClient(
            baseUrl: 'http://localhost:8080',
            httpClient: MockClient((request) async {
              if (request.method == 'POST' &&
                  request.url.path == '/api/v1/matches') {
                return _jsonResponse(leadState, 201);
              }
              return _jsonResponse(<String, dynamic>{
                'error': 'unexpected',
              }, 404);
            }),
          ),
          wsClient: MatchWsClient(
            baseUrl: 'http://localhost:8080',
            channelFactory: (_) => _FakeWebSocketChannel(
              onClientMessage: (msg, channel) {
                if (msg['type'] == 'play_action') {
                  final card = msg['card'] as Map<String, dynamic>?;
                  playedSuit = card?['suit'] as String?;
                  playedRank = card?['rank'] as int?;
                  channel.pushJson(<String, dynamic>{
                    'type': 'action_result',
                    'action': 'play_card',
                    'bot_events': const <Map<String, dynamic>>[],
                    'match_state': afterLeadState,
                  });
                }
              },
            ),
          ),
        );
        addTearDown(controller.dispose);

        await controller.createMatch(playerPosition: TafaronSeat.south);
        await tester.pumpWidget(
          TafaronApp(key: ValueKey(contract.slug), controller: controller),
        );
        await tester.pumpAndSettle();

        final heartFinder = find.byKey(const Key('hand_card_9♥'));
        final clubFinder = find.byKey(const Key('hand_card_7♣'));
        expect(heartFinder, findsOneWidget);
        expect(clubFinder, findsOneWidget);

        final heartWidget = tester.widget<PlayingCardWidget>(heartFinder);
        expect(heartWidget.isPlayable, isTrue);
        expect(heartWidget.isDimmed, isFalse);
        expect(heartWidget.onTap, isNotNull);

        final clubWidget = tester.widget<PlayingCardWidget>(clubFinder);
        expect(clubWidget.isPlayable, isTrue);
        expect(clubWidget.isDimmed, isFalse);

        await tester.tap(heartFinder);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(playedSuit, TafaronSuit.coeur);
        expect(playedRank, 3);
      }
    },
  );

  testWidgets(
    'RulesScreen handles null, whitespace, and custom lead_restrictions safely',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final controller = MatchController(
        apiClient: TafaronApiClient(
          baseUrl: 'http://localhost:8080',
          httpClient: MockClient((request) async {
            if (request.url.path == '/api/v1/rules') {
              return _jsonResponse(<String, dynamic>{
                'game_title': 'Tafaron',
                'players_count': 4,
                'deck_size': 32,
                'cards_per_player': 8,
                'match_progression': '24 deals',
                'announcer_rotation': 'CCW',
                'shuffler_determination': 'Holder of R♥',
                'ranks': <String>['Sept (1)', 'As (8)'],
                'suits': <String>['Trèfle (♣)', 'Cœur (♥)'],
                'contracts': <Map<String, dynamic>>[
                  _contractRuleJson(
                    TafaronContract.roiDeCoeur,
                    leadRestrictions: null,
                  ),
                  _contractRuleJson(
                    TafaronContract.lesPlis,
                    leadRestrictions: '   ',
                  ),
                  _contractRuleJson(
                    TafaronContract.salade,
                    leadRestrictions: 'Custom lead note',
                  ),
                ],
                'zero_sum_invariants': <String>['Series = 0'],
              });
            }
            return _jsonResponse(<String, dynamic>{'error': 'unexpected'}, 404);
          }),
        ),
        wsClient: MatchWsClient(
          baseUrl: 'http://localhost:8080',
          channelFactory: (_) => throw StateError('unused'),
        ),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: TafaronTheme.darkTheme,
          home: RulesScreen(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Lead:'), findsNothing);
      expect(find.text('Lead:    '), findsNothing);

      await tester.scrollUntilVisible(find.text('Lead: Custom lead note'), 200);
      final customLead = tester.widget<Text>(
        find.text('Lead: Custom lead note'),
      );
      expect(customLead.style?.color, TafaronColors.dark.brassBright);
    },
  );
}
