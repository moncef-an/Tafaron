import 'package:flutter/foundation.dart';

/// Seat indices and canonical English labels used by the Tafaron backend.
abstract final class TafaronSeat {
  static const int north = 0;
  static const int east = 1;
  static const int south = 2;
  static const int west = 3;

  static const List<String> names = <String>['North', 'East', 'South', 'West'];

  static bool isValid(int position) => position >= north && position <= west;

  /// Returns the canonical backend seat name for [position] (`0=North`..`3=West`).
  static String nameOf(int position) {
    if (isValid(position)) {
      return names[position];
    }
    return 'Seat($position)';
  }

  /// Parses a seat name (case-insensitive) to `0..3`, or `null` if unknown.
  static int? fromName(String name) {
    final normalized = name.trim().toLowerCase();
    for (var i = 0; i < names.length; i++) {
      if (names[i].toLowerCase() == normalized) {
        return i;
      }
    }
    return null;
  }

  /// Counter-clockwise next seat: North(0) -> East(1) -> South(2) -> West(3).
  static int next(int position) => (position + 1) % 4;

  /// Returns the seat order starting at [humanPosition] moving counter-clockwise.
  static List<int> relativeOrder(int humanPosition) {
    final base = isValid(humanPosition) ? humanPosition : north;
    return List<int>.unmodifiable(<int>[
      base,
      (base + 1) % 4,
      (base + 2) % 4,
      (base + 3) % 4,
    ]);
  }

  /// Infers the human seat (`0..3`) from `opponent_card_counts`.
  ///
  /// The backend omits only the human player's seat from `opponent_card_counts`
  /// while a deal is active (`opponent_card_counts.length == 3`).
  /// Returns `null` when `opponent_card_counts` does not contain exactly 3
  /// distinct canonical seats (e.g. `match_finished`).
  static int? inferHumanPosition(Map<String, int> opponentCardCounts) {
    if (opponentCardCounts.length != 3) {
      return null;
    }
    final presentSeats = <int>{};
    for (final key in opponentCardCounts.keys) {
      final pos = fromName(key);
      if (pos == null) {
        return null;
      }
      presentSeats.add(pos);
    }
    if (presentSeats.length != 3) {
      return null;
    }
    for (var pos = 0; pos < 4; pos++) {
      if (!presentSeats.contains(pos)) {
        return pos;
      }
    }
    return null;
  }
}

/// Canonical suit helpers matching the Go engine (`Trèfle`, `Cœur`, `Carreau`, `Pique`).
abstract final class TafaronSuit {
  static const String trefle = 'Trèfle';
  static const String coeur = 'Cœur';
  static const String carreau = 'Carreau';
  static const String pique = 'Pique';

  static const List<String> orderedSuits = <String>[
    trefle,
    coeur,
    carreau,
    pique,
  ];

  static String canonical(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'trefle':
      case 'trèfle':
      case 'clubs':
      case '♣':
      case '0':
        return trefle;
      case 'coeur':
      case 'cœur':
      case 'hearts':
      case '♥':
      case '1':
        return coeur;
      case 'carreau':
      case 'diamonds':
      case '♦':
      case '2':
        return carreau;
      case 'pique':
      case 'spades':
      case '♠':
      case '3':
        return pique;
      default:
        return raw.trim();
    }
  }

  static String symbolOf(String suit) {
    switch (canonical(suit)) {
      case trefle:
        return '♣';
      case coeur:
        return '♥';
      case carreau:
        return '♦';
      case pique:
        return '♠';
      default:
        return '?';
    }
  }

  static bool isRed(String suit) {
    final c = canonical(suit);
    return c == coeur || c == carreau;
  }
}

/// Canonical rank helpers (`1=Sept` .. `8=As`).
abstract final class TafaronRank {
  static const int sept = 1;
  static const int huit = 2;
  static const int neuf = 3;
  static const int dix = 4;
  static const int valet = 5;
  static const int dame = 6;
  static const int roi = 7;
  static const int asRank = 8;

  static String nameOf(int rank) {
    switch (rank) {
      case sept:
        return 'Sept';
      case huit:
        return 'Huit';
      case neuf:
        return 'Neuf';
      case dix:
        return 'Dix';
      case valet:
        return 'Valet';
      case dame:
        return 'Dame';
      case roi:
        return 'Roi';
      case asRank:
        return 'As';
      default:
        return 'Rank($rank)';
    }
  }

  static String shortOf(int rank) {
    switch (rank) {
      case sept:
        return '7';
      case huit:
        return '8';
      case neuf:
        return '9';
      case dix:
        return '10';
      case valet:
        return 'V';
      case dame:
        return 'D';
      case roi:
        return 'R';
      case asRank:
        return 'A';
      default:
        return '$rank';
    }
  }
}

/// Enumeration of all 6 Tafaron contracts with canonical IDs, slugs, and display names.
enum TafaronContract {
  roiDeCoeur(
    id: 1,
    slug: 'roi_de_coeur',
    displayName: 'Roi de cœur',
    rulesName: 'Roi de cœur',
    totalPoints: -40,
  ),
  lesPlis(
    id: 2,
    slug: 'les_plis',
    displayName: 'Les plis',
    rulesName: 'Les plis',
    totalPoints: -40,
  ),
  lesDames(
    id: 3,
    slug: 'les_dames',
    displayName: 'Les dames',
    rulesName: 'Les dames',
    totalPoints: -40,
  ),
  lesCoeurs(
    id: 4,
    slug: 'les_coeurs',
    displayName: 'Les cœurs',
    rulesName: 'Les cœurs',
    totalPoints: -40,
  ),
  reussite(
    id: 5,
    slug: 'reussite',
    displayName: 'Réussite',
    rulesName: 'Réussite (Domino)',
    totalPoints: 320,
  ),
  salade(
    id: 6,
    slug: 'salade',
    displayName: 'Salade',
    rulesName: 'Salade',
    totalPoints: -160,
  );

  const TafaronContract({
    required this.id,
    required this.slug,
    required this.displayName,
    required this.rulesName,
    required this.totalPoints,
  });

  final int id;
  final String slug;
  final String displayName;
  final String rulesName;
  final int totalPoints;

  bool get isTrickContract => this != reussite;
}

/// Bidirectional mapper between contract slugs (`roi_de_coeur`..`salade`),
/// numeric IDs (`1..6`), and backend display names (`Roi de cœur`, `Réussite (Domino)`, etc.).
///
/// Addresses backend quirk #1 where `unplayed_contracts` emits display strings
/// that `parseContract` rejects when sent back verbatim.
abstract final class ContractMapper {
  static final Map<String, TafaronContract> _lookup = <String, TafaronContract>{
    // 1. Roi de cœur
    '1': TafaronContract.roiDeCoeur,
    'roi_de_coeur': TafaronContract.roiDeCoeur,
    'roi de cœur': TafaronContract.roiDeCoeur,
    'roi de coeur': TafaronContract.roiDeCoeur,
    'roidécoeur': TafaronContract.roiDeCoeur,
    'roidecoeur': TafaronContract.roiDeCoeur,
    'king_of_hearts': TafaronContract.roiDeCoeur,
    'king of hearts': TafaronContract.roiDeCoeur,
    // 2. Les plis
    '2': TafaronContract.lesPlis,
    'les_plis': TafaronContract.lesPlis,
    'les plis': TafaronContract.lesPlis,
    'plis': TafaronContract.lesPlis,
    'tricks': TafaronContract.lesPlis,
    // 3. Les dames
    '3': TafaronContract.lesDames,
    'les_dames': TafaronContract.lesDames,
    'les dames': TafaronContract.lesDames,
    'dames': TafaronContract.lesDames,
    'queens': TafaronContract.lesDames,
    // 4. Les cœurs
    '4': TafaronContract.lesCoeurs,
    'les_coeurs': TafaronContract.lesCoeurs,
    'les cœurs': TafaronContract.lesCoeurs,
    'les coeurs': TafaronContract.lesCoeurs,
    'coeurs': TafaronContract.lesCoeurs,
    'cœurs': TafaronContract.lesCoeurs,
    'hearts': TafaronContract.lesCoeurs,
    // 5. Réussite
    '5': TafaronContract.reussite,
    'reussite': TafaronContract.reussite,
    'réussite': TafaronContract.reussite,
    'réussite (domino)': TafaronContract.reussite,
    'reussite (domino)': TafaronContract.reussite,
    'domino': TafaronContract.reussite,
    // 6. Salade
    '6': TafaronContract.salade,
    'salade': TafaronContract.salade,
    'salad': TafaronContract.salade,
  };

  /// Attempts to resolve any contract slug, numeric ID, or display name.
  static TafaronContract? tryParse(String raw) {
    final normalized = _normalizeKey(raw);
    return _lookup[normalized];
  }

  /// Resolves a numeric contract ID (`1..6`), or `null` if invalid.
  static TafaronContract? fromId(int id) {
    for (final c in TafaronContract.values) {
      if (c.id == id) {
        return c;
      }
    }
    return null;
  }

  /// Converts a display name, ID, or alias to its canonical backend slug,
  /// returning `null` if unknown.
  static String? tryToSlug(String input) => tryParse(input)?.slug;

  /// Converts a display name, ID, or alias to its canonical backend slug,
  /// falling back to trimmed [input] if unknown.
  static String toSlug(String input) => tryParse(input)?.slug ?? input.trim();

  /// Converts a slug, ID, or alias to its canonical display name,
  /// returning `null` if unknown.
  static String? tryToDisplayName(String input) => tryParse(input)?.displayName;

  /// Converts a slug, ID, or alias to its canonical display name,
  /// falling back to trimmed [input] if unknown.
  static String toDisplayName(String input) =>
      tryParse(input)?.displayName ?? input.trim();

  /// Converts a contract identifier to its numeric ID (`1..6`), or `null`.
  static int? toId(String input) => tryParse(input)?.id;

  static String _normalizeKey(String raw) =>
      raw.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
}

/// Optional request payload for `POST /api/v1/matches`.
@immutable
class CreateMatchRequest {
  const CreateMatchRequest({
    this.mode = 'standard_24',
    this.category,
    this.playerName,
    this.playerPosition,
    this.botDifficulty,
  });

  final String mode;
  final String? category;
  final String? playerName;
  final int? playerPosition;
  final String? botDifficulty;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'mode': mode,
      if (category != null && category!.isNotEmpty) 'category': category,
      if (playerName != null && playerName!.isNotEmpty)
        'player_name': playerName,
      if (playerPosition != null) 'player_position': playerPosition,
      if (botDifficulty != null && botDifficulty!.isNotEmpty)
        'bot_difficulty': botDifficulty,
    };
  }
}

/// Response from `GET /api/v1/health`.
@immutable
class HealthStatusModel {
  const HealthStatusModel({required this.status, required this.version});

  factory HealthStatusModel.fromJson(Map<String, dynamic> json) {
    return HealthStatusModel(
      status: _asString(json['status']),
      version: _asString(json['version']),
    );
  }

  final String status;
  final String version;

  bool get isOk => status.toLowerCase() == 'ok';

  Map<String, dynamic> toJson() => <String, dynamic>{
    'status': status,
    'version': version,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HealthStatusModel &&
          status == other.status &&
          version == other.version;

  @override
  int get hashCode => Object.hash(status, version);
}

/// Card representation matching backend `dto.CardDTO`.
@immutable
class CardModel {
  const CardModel({
    required this.suit,
    required this.rank,
    this.rankName = '',
    this.short = '',
  });

  factory CardModel.fromJson(Map<String, dynamic> json) {
    final suit = _asString(json['suit']);
    final rank = _asInt(json['rank']);
    final rawRankName = _asString(json['rank_name']);
    final rawShort = _asString(json['short']);
    return CardModel(
      suit: suit,
      rank: rank,
      rankName: rawRankName.isNotEmpty
          ? rawRankName
          : (rank > 0 ? TafaronRank.nameOf(rank) : ''),
      short: rawShort.isNotEmpty
          ? rawShort
          : (rank > 0 && suit.isNotEmpty
                ? '${TafaronRank.shortOf(rank)}${TafaronSuit.symbolOf(suit)}'
                : ''),
    );
  }

  final String suit;
  final int rank;
  final String rankName;
  final String short;

  String get suitSymbol => TafaronSuit.symbolOf(suit);
  bool get isRed => TafaronSuit.isRed(suit);
  String get shortRank => TafaronRank.shortOf(rank);
  String get effectiveRankName =>
      rankName.isNotEmpty ? rankName : TafaronRank.nameOf(rank);
  String get effectiveShort =>
      short.isNotEmpty ? short : '$shortRank$suitSymbol';

  /// Compares card identity by canonical suit and numeric rank.
  bool sameCard(CardModel other) =>
      TafaronSuit.canonical(suit) == TafaronSuit.canonical(other.suit) &&
      rank == other.rank;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'suit': suit,
      'rank': rank,
      if (rankName.isNotEmpty) 'rank_name': rankName,
      if (short.isNotEmpty) 'short': short,
    };
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CardModel &&
          suit == other.suit &&
          rank == other.rank &&
          rankName == other.rankName &&
          short == other.short;

  @override
  int get hashCode => Object.hash(suit, rank, rankName, short);

  @override
  String toString() => 'CardModel($effectiveShort)';
}

/// Contract rule specification matching backend `dto.ContractRuleDTO`.
@immutable
class ContractRuleModel {
  const ContractRuleModel({
    required this.id,
    required this.slug,
    required this.name,
    required this.description,
    required this.dealPointsFormula,
    required this.totalDealPoints,
    this.leadRestrictions,
    this.forbiddenOpeningRanks = const <String>[],
  });

  factory ContractRuleModel.fromJson(Map<String, dynamic> json) {
    final lead = json['lead_restrictions'] as String?;
    return ContractRuleModel(
      id: _asInt(json['id']),
      slug: _asString(json['slug']),
      name: _asString(json['name']),
      description: _asString(json['description']),
      dealPointsFormula: _asString(json['deal_points_formula']),
      totalDealPoints: _asInt(json['total_deal_points']),
      leadRestrictions: (lead != null && lead.isNotEmpty) ? lead : null,
      forbiddenOpeningRanks: _asStringList(json['forbidden_opening_ranks']),
    );
  }

  final int id;
  final String slug;
  final String name;
  final String description;
  final String dealPointsFormula;
  final int totalDealPoints;
  final String? leadRestrictions;
  final List<String> forbiddenOpeningRanks;

  TafaronContract? get contractType =>
      ContractMapper.fromId(id) ?? ContractMapper.tryParse(slug);

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'slug': slug,
      'name': name,
      'description': description,
      'deal_points_formula': dealPointsFormula,
      'total_deal_points': totalDealPoints,
      if (leadRestrictions != null) 'lead_restrictions': leadRestrictions,
      if (forbiddenOpeningRanks.isNotEmpty)
        'forbidden_opening_ranks': forbiddenOpeningRanks,
    };
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ContractRuleModel &&
          id == other.id &&
          slug == other.slug &&
          name == other.name &&
          description == other.description &&
          dealPointsFormula == other.dealPointsFormula &&
          totalDealPoints == other.totalDealPoints &&
          leadRestrictions == other.leadRestrictions &&
          listEquals(forbiddenOpeningRanks, other.forbiddenOpeningRanks);

  @override
  int get hashCode => Object.hash(
    id,
    slug,
    name,
    description,
    dealPointsFormula,
    totalDealPoints,
    leadRestrictions,
    Object.hashAll(forbiddenOpeningRanks),
  );
}

/// Card played in the active trick (`dto.TrickCardDTO`).
@immutable
class TrickCardModel {
  const TrickCardModel({
    required this.position,
    required this.player,
    required this.card,
  });

  factory TrickCardModel.fromJson(Map<String, dynamic> json) {
    return TrickCardModel(
      position: _asInt(json['position']),
      player: _asString(json['player']),
      card: CardModel.fromJson(_asMap(json['card'])),
    );
  }

  final int position;
  final String player;
  final CardModel card;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'position': position,
    'player': player,
    'card': card.toJson(),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TrickCardModel &&
          position == other.position &&
          player == other.player &&
          card == other.card;

  @override
  int get hashCode => Object.hash(position, player, card);
}

/// Single suit sequence on the Réussite domino table (`dto.ReussiteSequenceDTO`).
@immutable
class ReussiteSequenceModel {
  const ReussiteSequenceModel({
    required this.suit,
    required this.isOpen,
    required this.lowRank,
    required this.highRank,
  });

  factory ReussiteSequenceModel.fromJson(Map<String, dynamic> json) {
    return ReussiteSequenceModel(
      suit: _asString(json['suit']),
      isOpen: _asBool(json['is_open']),
      lowRank: _asInt(json['low_rank']),
      highRank: _asInt(json['high_rank']),
    );
  }

  final String suit;
  final bool isOpen;
  final int lowRank;
  final int highRank;

  String get suitSymbol => TafaronSuit.symbolOf(suit);

  Map<String, dynamic> toJson() => <String, dynamic>{
    'suit': suit,
    'is_open': isOpen,
    'low_rank': lowRank,
    'high_rank': highRank,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReussiteSequenceModel &&
          suit == other.suit &&
          isOpen == other.isOpen &&
          lowRank == other.lowRank &&
          highRank == other.highRank;

  @override
  int get hashCode => Object.hash(suit, isOpen, lowRank, highRank);
}

/// Full Réussite domino board (`dto.ReussiteBoardDTO`).
@immutable
class ReussiteBoardModel {
  const ReussiteBoardModel({
    required this.isOpened,
    required this.baseRank,
    this.suits = const <ReussiteSequenceModel>[],
    this.finishers = const <int>[],
  });

  factory ReussiteBoardModel.fromJson(Map<String, dynamic> json) {
    return ReussiteBoardModel(
      isOpened: _asBool(json['is_opened']),
      baseRank: _asInt(json['base_rank']),
      suits: _asModelList(json['suits'], ReussiteSequenceModel.fromJson),
      finishers: _asIntList(json['finishers']),
    );
  }

  final bool isOpened;
  final int baseRank;
  final List<ReussiteSequenceModel> suits;
  final List<int> finishers;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'is_opened': isOpened,
    'base_rank': baseRank,
    'suits': suits.map((s) => s.toJson()).toList(growable: false),
    'finishers': finishers,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReussiteBoardModel &&
          isOpened == other.isOpened &&
          baseRank == other.baseRank &&
          listEquals(suits, other.suits) &&
          listEquals(finishers, other.finishers);

  @override
  int get hashCode => Object.hash(
    isOpened,
    baseRank,
    Object.hashAll(suits),
    Object.hashAll(finishers),
  );
}

/// Final player placement in a match (`dto.PlayerRankDTO`).
@immutable
class PlayerRankModel {
  const PlayerRankModel({
    required this.rank,
    required this.position,
    required this.playerName,
    required this.score,
    required this.isWinner,
  });

  factory PlayerRankModel.fromJson(Map<String, dynamic> json) {
    return PlayerRankModel(
      rank: _asInt(json['rank']),
      position: _asInt(json['position']),
      playerName: _asString(json['player_name']),
      score: _asInt(json['score']),
      isWinner: _asBool(json['is_winner']),
    );
  }

  final int rank;
  final int position;
  final String playerName;
  final int score;
  final bool isWinner;

  String get seatName => TafaronSeat.nameOf(position);

  Map<String, dynamic> toJson() => <String, dynamic>{
    'rank': rank,
    'position': position,
    'player_name': playerName,
    'score': score,
    'is_winner': isWinner,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlayerRankModel &&
          rank == other.rank &&
          position == other.position &&
          playerName == other.playerName &&
          score == other.score &&
          isWinner == other.isWinner;

  @override
  int get hashCode => Object.hash(rank, position, playerName, score, isWinner);
}

/// Bot turn event emitted in `PlayActionResponse` / `action_result` (`dto.BotEventDTO`).
@immutable
class BotEventModel {
  const BotEventModel({
    required this.position,
    required this.playerName,
    required this.action,
    this.contract,
    this.card,
    this.commentary,
  });

  factory BotEventModel.fromJson(Map<String, dynamic> json) {
    final contract = json['contract'] as String?;
    final commentary = json['commentary'] as String?;
    final rawCard = json['card'];
    return BotEventModel(
      position: _asInt(json['position']),
      playerName: _asString(json['player_name']),
      action: _asString(json['action']),
      contract: (contract != null && contract.isNotEmpty) ? contract : null,
      card: rawCard is Map<String, dynamic>
          ? CardModel.fromJson(rawCard)
          : null,
      commentary: (commentary != null && commentary.isNotEmpty)
          ? commentary
          : null,
    );
  }

  final int position;
  final String playerName;
  final String action;
  final String? contract;
  final CardModel? card;
  final String? commentary;

  bool get isCardPlayed => action == 'card_played';
  bool get isPass => action == 'pass';
  String get seatName => TafaronSeat.nameOf(position);

  Map<String, dynamic> toJson() => <String, dynamic>{
    'position': position,
    'player_name': playerName,
    'action': action,
    if (contract != null) 'contract': contract,
    if (card != null) 'card': card!.toJson(),
    if (commentary != null) 'commentary': commentary,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BotEventModel &&
          position == other.position &&
          playerName == other.playerName &&
          action == other.action &&
          contract == other.contract &&
          card == other.card &&
          commentary == other.commentary;

  @override
  int get hashCode =>
      Object.hash(position, playerName, action, contract, card, commentary);
}

/// Complete observable match state matching backend `dto.MatchStateResponse`.
@immutable
class MatchStateModel {
  const MatchStateModel({
    required this.matchId,
    required this.mode,
    required this.category,
    required this.status,
    required this.totalDeals,
    required this.currentDeal,
    required this.currentSeries,
    required this.shuffler,
    required this.announcer,
    required this.currentTurn,
    required this.isHumanTurn,
    required this.mustPass,
    this.activeContract,
    this.unplayedContracts = const <String>[],
    this.humanPosition,
    this.playerNames = const <String, String>{},
    this.humanHand = const <CardModel>[],
    this.legalPlays = const <CardModel>[],
    this.opponentCardCounts = const <String, int>{},
    this.currentTrick = const <TrickCardModel>[],
    this.lastTrickWinner,
    this.reussiteBoard,
    this.cumulativeScores = const <String, int>{},
    this.lastDealScores,
    this.rankings = const <PlayerRankModel>[],
    this.winner,
  });

  factory MatchStateModel.fromJson(Map<String, dynamic> json) {
    final rawActiveContract = json['active_contract'];
    final rawReussiteBoard = json['reussite_board'];
    final rawLastDealScores = json['last_deal_scores'];
    final rawWinner = json['winner'];

    return MatchStateModel(
      matchId: _asString(json['match_id']),
      mode: _asString(json['mode']),
      category: _asString(json['category']),
      status: _asString(json['status']),
      totalDeals: _asInt(json['total_deals']),
      currentDeal: _asInt(json['current_deal']),
      currentSeries: _asInt(json['current_series']),
      shuffler: _asInt(json['shuffler']),
      announcer: _asInt(json['announcer']),
      humanPosition: _asNullableInt(json['human_position']),
      playerNames: _asStringMap(json['player_names']),
      activeContract: rawActiveContract is Map<String, dynamic>
          ? ContractRuleModel.fromJson(rawActiveContract)
          : null,
      unplayedContracts: _asStringList(json['unplayed_contracts']),
      currentTurn: _asInt(json['current_turn']),
      isHumanTurn: _asBool(json['is_human_turn']),
      mustPass: _asBool(json['must_pass']),
      humanHand: _asModelList(json['human_hand'], CardModel.fromJson),
      legalPlays: _asModelList(json['legal_plays'], CardModel.fromJson),
      opponentCardCounts: _asIntMap(json['opponent_card_counts']),
      currentTrick: _asModelList(
        json['current_trick'],
        TrickCardModel.fromJson,
      ),
      lastTrickWinner: _asNullableInt(json['last_trick_winner']),
      reussiteBoard: rawReussiteBoard is Map<String, dynamic>
          ? ReussiteBoardModel.fromJson(rawReussiteBoard)
          : null,
      cumulativeScores: _asIntMap(json['cumulative_scores']),
      lastDealScores: rawLastDealScores is Map
          ? _asIntMap(rawLastDealScores)
          : null,
      rankings: _asModelList(json['rankings'], PlayerRankModel.fromJson),
      winner: rawWinner is Map<String, dynamic>
          ? PlayerRankModel.fromJson(rawWinner)
          : null,
    );
  }

  final String matchId;
  final String mode;
  final String category;
  final String status;
  final int totalDeals;
  final int currentDeal;
  final int currentSeries;
  final int shuffler;
  final int announcer;
  final int? humanPosition;
  final Map<String, String> playerNames;
  final ContractRuleModel? activeContract;
  final List<String> unplayedContracts;
  final int currentTurn;
  final bool isHumanTurn;
  final bool mustPass;
  final List<CardModel> humanHand;
  final List<CardModel> legalPlays;
  final Map<String, int> opponentCardCounts;
  final List<TrickCardModel> currentTrick;
  final int? lastTrickWinner;
  final ReussiteBoardModel? reussiteBoard;
  final Map<String, int> cumulativeScores;
  final Map<String, int>? lastDealScores;
  final List<PlayerRankModel> rankings;
  final PlayerRankModel? winner;

  bool get isWaitingContract => status == 'waiting_contract';
  bool get isPlayingDeal => status == 'playing_deal';
  bool get isDealFinished => status == 'deal_finished';
  bool get isMatchFinished => status == 'match_finished';

  /// Seat position (`0..3`) reported by backend or inferred from `opponent_card_counts`.
  int? get inferredHumanPosition =>
      humanPosition ?? TafaronSeat.inferHumanPosition(opponentCardCounts);

  /// Parsed contract enums corresponding to [unplayedContracts].
  List<TafaronContract> get unplayedContractTypes => unplayedContracts
      .map(ContractMapper.tryParse)
      .whereType<TafaronContract>()
      .toList(growable: false);

  /// Whether [card] is currently among server-authoritative [legalPlays].
  bool isCardLegal(CardModel card) => legalPlays.any((c) => c.sameCard(card));

  /// Client-side trick-contract legality check for [card] in [humanHand].
  ///
  /// Leading with any suit (including Hearts / `Cœur`) is allowed across all
  /// trick contracts, while following suit remains required when
  /// [currentTrick] is non-empty and [humanHand] holds the led suit.
  bool isTrickCardLocallyPlayable(CardModel card) {
    if (!isPlayingDeal ||
        !isHumanTurn ||
        mustPass ||
        activeContract?.contractType?.isTrickContract != true ||
        currentTrick.length >= 4) {
      return false;
    }
    if (!humanHand.any((c) => c.sameCard(card))) {
      return false;
    }
    if (currentTrick.isEmpty) {
      return true;
    }
    final leadSuit = TafaronSuit.canonical(currentTrick.first.card.suit);
    final hasLeadSuit = humanHand.any(
      (c) => TafaronSuit.canonical(c.suit) == leadSuit,
    );
    if (!hasLeadSuit) {
      return true;
    }
    return TafaronSuit.canonical(card.suit) == leadSuit;
  }

  /// Computes locally legal trick plays from [humanHand] using
  /// [isTrickCardLocallyPlayable].
  List<CardModel> computeLocalTrickLegalPlays() {
    return List<CardModel>.unmodifiable(
      humanHand.where(isTrickCardLocallyPlayable),
    );
  }

  /// Cumulative score for seat index `0..3`.
  int scoreForSeat(int position) =>
      cumulativeScores[TafaronSeat.nameOf(position)] ?? 0;

  /// Opponent card count for seat index `0..3`, or `null` if not an opponent.
  int? opponentCardCountForSeat(int position) =>
      opponentCardCounts[TafaronSeat.nameOf(position)];

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MatchStateModel &&
          matchId == other.matchId &&
          mode == other.mode &&
          category == other.category &&
          status == other.status &&
          totalDeals == other.totalDeals &&
          currentDeal == other.currentDeal &&
          currentSeries == other.currentSeries &&
          shuffler == other.shuffler &&
          announcer == other.announcer &&
          activeContract == other.activeContract &&
          listEquals(unplayedContracts, other.unplayedContracts) &&
          currentTurn == other.currentTurn &&
          isHumanTurn == other.isHumanTurn &&
          mustPass == other.mustPass &&
          listEquals(humanHand, other.humanHand) &&
          listEquals(legalPlays, other.legalPlays) &&
          mapEquals(opponentCardCounts, other.opponentCardCounts) &&
          listEquals(currentTrick, other.currentTrick) &&
          lastTrickWinner == other.lastTrickWinner &&
          reussiteBoard == other.reussiteBoard &&
          mapEquals(cumulativeScores, other.cumulativeScores) &&
          mapEquals(lastDealScores, other.lastDealScores) &&
          listEquals(rankings, other.rankings) &&
          winner == other.winner;

  @override
  int get hashCode => Object.hashAll(<Object?>[
    matchId,
    mode,
    category,
    status,
    totalDeals,
    currentDeal,
    currentSeries,
    shuffler,
    announcer,
    activeContract,
    Object.hashAll(unplayedContracts),
    currentTurn,
    isHumanTurn,
    mustPass,
    Object.hashAll(humanHand),
    Object.hashAll(legalPlays),
    Object.hashAll(
      opponentCardCounts.entries.map((e) => Object.hash(e.key, e.value)),
    ),
    Object.hashAll(currentTrick),
    lastTrickWinner,
    reussiteBoard,
    Object.hashAll(
      cumulativeScores.entries.map((e) => Object.hash(e.key, e.value)),
    ),
    lastDealScores == null
        ? null
        : Object.hashAll(
            lastDealScores!.entries.map((e) => Object.hash(e.key, e.value)),
          ),
    Object.hashAll(rankings),
    winner,
  ]);
}

/// Outcome returned by contract selection or play action (`dto.PlayActionResponse`).
@immutable
class PlayActionResponseModel {
  const PlayActionResponseModel({
    required this.success,
    required this.action,
    required this.matchState,
    this.botEvents = const <BotEventModel>[],
  });

  factory PlayActionResponseModel.fromJson(Map<String, dynamic> json) {
    return PlayActionResponseModel(
      success: _asBool(json['success']),
      action: _asString(json['action']),
      botEvents: _asModelList(json['bot_events'], BotEventModel.fromJson),
      matchState: MatchStateModel.fromJson(_asMap(json['match_state'])),
    );
  }

  final bool success;
  final String action;
  final List<BotEventModel> botEvents;
  final MatchStateModel matchState;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlayActionResponseModel &&
          success == other.success &&
          action == other.action &&
          listEquals(botEvents, other.botEvents) &&
          matchState == other.matchState;

  @override
  int get hashCode =>
      Object.hash(success, action, Object.hashAll(botEvents), matchState);
}

/// Complete game rules specification (`dto.RulesResponse`).
@immutable
class RulesModel {
  const RulesModel({
    required this.gameTitle,
    required this.playersCount,
    required this.deckSize,
    required this.cardsPerPlayer,
    required this.turnDirection,
    required this.trumps,
    required this.matchProgression,
    required this.announcerRotation,
    required this.shufflerDetermination,
    this.ranks = const <String>[],
    this.suits = const <String>[],
    this.contracts = const <ContractRuleModel>[],
    this.zeroSumInvariants = const <String>[],
  });

  factory RulesModel.fromJson(Map<String, dynamic> json) {
    return RulesModel(
      gameTitle: _asString(json['game_title']),
      playersCount: _asInt(json['players_count']),
      deckSize: _asInt(json['deck_size']),
      cardsPerPlayer: _asInt(json['cards_per_player']),
      ranks: _asStringList(json['ranks']),
      suits: _asStringList(json['suits']),
      turnDirection: _asString(json['turn_direction']),
      trumps: _asString(json['trumps']),
      matchProgression: _asString(json['match_progression']),
      announcerRotation: _asString(json['announcer_rotation']),
      shufflerDetermination: _asString(json['shuffler_determination']),
      contracts: _asModelList(json['contracts'], ContractRuleModel.fromJson),
      zeroSumInvariants: _asStringList(json['zero_sum_invariants']),
    );
  }

  final String gameTitle;
  final int playersCount;
  final int deckSize;
  final int cardsPerPlayer;
  final List<String> ranks;
  final List<String> suits;
  final String turnDirection;
  final String trumps;
  final String matchProgression;
  final String announcerRotation;
  final String shufflerDetermination;
  final List<ContractRuleModel> contracts;
  final List<String> zeroSumInvariants;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RulesModel &&
          gameTitle == other.gameTitle &&
          playersCount == other.playersCount &&
          deckSize == other.deckSize &&
          cardsPerPlayer == other.cardsPerPlayer &&
          listEquals(ranks, other.ranks) &&
          listEquals(suits, other.suits) &&
          turnDirection == other.turnDirection &&
          trumps == other.trumps &&
          matchProgression == other.matchProgression &&
          announcerRotation == other.announcerRotation &&
          shufflerDetermination == other.shufflerDetermination &&
          listEquals(contracts, other.contracts) &&
          listEquals(zeroSumInvariants, other.zeroSumInvariants);

  @override
  int get hashCode => Object.hash(
    gameTitle,
    playersCount,
    deckSize,
    cardsPerPlayer,
    Object.hashAll(ranks),
    Object.hashAll(suits),
    turnDirection,
    trumps,
    matchProgression,
    announcerRotation,
    shufflerDetermination,
    Object.hashAll(contracts),
    Object.hashAll(zeroSumInvariants),
  );
}

/// Aggregated player performance metrics (`dto.PlayerStatsDTO`).
@immutable
class PlayerStatsModel {
  const PlayerStatsModel({
    required this.playerId,
    required this.category,
    required this.categoryLabel,
    required this.matchesPlayed,
    required this.matchesWon,
    required this.winRate,
    required this.dealsPlayed,
    required this.totalPoints,
    required this.bestScore,
    required this.avgPointsPerDeal,
    required this.avgPointsPerMatch,
    this.updatedAt,
  });

  factory PlayerStatsModel.fromJson(Map<String, dynamic> json) {
    return PlayerStatsModel(
      playerId: _asString(json['player_id']),
      category: _asString(json['category']),
      categoryLabel: _asString(json['category_label']),
      matchesPlayed: _asInt(json['matches_played']),
      matchesWon: _asInt(json['matches_won']),
      winRate: _asDouble(json['win_rate']),
      dealsPlayed: _asInt(json['deals_played']),
      totalPoints: _asInt(json['total_points']),
      bestScore: _asInt(json['best_score']),
      avgPointsPerDeal: _asDouble(json['avg_points_per_deal']),
      avgPointsPerMatch: _asDouble(json['avg_points_per_match']),
      updatedAt: _asDateTime(json['updated_at']),
    );
  }

  final String playerId;
  final String category;
  final String categoryLabel;
  final int matchesPlayed;
  final int matchesWon;
  final double winRate;
  final int dealsPlayed;
  final int totalPoints;
  final int bestScore;
  final double avgPointsPerDeal;
  final double avgPointsPerMatch;
  final DateTime? updatedAt;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlayerStatsModel &&
          playerId == other.playerId &&
          category == other.category &&
          categoryLabel == other.categoryLabel &&
          matchesPlayed == other.matchesPlayed &&
          matchesWon == other.matchesWon &&
          winRate == other.winRate &&
          dealsPlayed == other.dealsPlayed &&
          totalPoints == other.totalPoints &&
          bestScore == other.bestScore &&
          avgPointsPerDeal == other.avgPointsPerDeal &&
          avgPointsPerMatch == other.avgPointsPerMatch &&
          updatedAt == other.updatedAt;

  @override
  int get hashCode => Object.hash(
    playerId,
    category,
    categoryLabel,
    matchesPlayed,
    matchesWon,
    winRate,
    dealsPlayed,
    totalPoints,
    bestScore,
    avgPointsPerDeal,
    avgPointsPerMatch,
    updatedAt,
  );
}

/// Saved match participant record (`dto.ParticipantDTO`).
@immutable
class ParticipantModel {
  const ParticipantModel({
    required this.playerId,
    required this.playerName,
    required this.position,
    required this.finalScore,
    required this.rank,
    required this.isWinner,
  });

  factory ParticipantModel.fromJson(Map<String, dynamic> json) {
    return ParticipantModel(
      playerId: _asString(json['player_id']),
      playerName: _asString(json['player_name']),
      position: _asInt(json['position']),
      finalScore: _asInt(json['final_score']),
      rank: _asInt(json['rank']),
      isWinner: _asBool(json['is_winner']),
    );
  }

  final String playerId;
  final String playerName;
  final int position;
  final int finalScore;
  final int rank;
  final bool isWinner;

  String get seatName => TafaronSeat.nameOf(position);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ParticipantModel &&
          playerId == other.playerId &&
          playerName == other.playerName &&
          position == other.position &&
          finalScore == other.finalScore &&
          rank == other.rank &&
          isWinner == other.isWinner;

  @override
  int get hashCode =>
      Object.hash(playerId, playerName, position, finalScore, rank, isWinner);
}

/// Deal record inside match history (`dto.DealHistoryDTO`).
@immutable
class DealHistoryModel {
  const DealHistoryModel({
    required this.dealNumber,
    required this.seriesNumber,
    required this.announcer,
    required this.contract,
    required this.contractId,
    this.scores = const <int>[],
  });

  factory DealHistoryModel.fromJson(Map<String, dynamic> json) {
    return DealHistoryModel(
      dealNumber: _asInt(json['deal_number']),
      seriesNumber: _asInt(json['series_number']),
      announcer: _asInt(json['announcer']),
      contract: _asString(json['contract']),
      contractId: _asInt(json['contract_id']),
      scores: _asIntList(json['scores']),
    );
  }

  final int dealNumber;
  final int seriesNumber;
  final int announcer;
  final String contract;
  final int contractId;
  final List<int> scores;

  int scoreForSeat(int position) =>
      (position >= 0 && position < scores.length) ? scores[position] : 0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DealHistoryModel &&
          dealNumber == other.dealNumber &&
          seriesNumber == other.seriesNumber &&
          announcer == other.announcer &&
          contract == other.contract &&
          contractId == other.contractId &&
          listEquals(scores, other.scores);

  @override
  int get hashCode => Object.hash(
    dealNumber,
    seriesNumber,
    announcer,
    contract,
    contractId,
    Object.hashAll(scores),
  );
}

/// Historical match summary (`dto.MatchSummaryDTO`).
@immutable
class MatchSummaryModel {
  const MatchSummaryModel({
    required this.id,
    required this.mode,
    required this.category,
    required this.totalDeals,
    required this.winnerId,
    this.startedAt,
    this.finishedAt,
    this.participants = const <ParticipantModel>[],
  });

  factory MatchSummaryModel.fromJson(Map<String, dynamic> json) {
    return MatchSummaryModel(
      id: _asString(json['id']),
      mode: _asString(json['mode']),
      category: _asString(json['category']),
      totalDeals: _asInt(json['total_deals']),
      winnerId: _asString(json['winner_id']),
      startedAt: _asDateTime(json['started_at']),
      finishedAt: _asDateTime(json['finished_at']),
      participants: _asModelList(
        json['participants'],
        ParticipantModel.fromJson,
      ),
    );
  }

  final String id;
  final String mode;
  final String category;
  final int totalDeals;
  final String winnerId;
  final DateTime? startedAt;
  final DateTime? finishedAt;
  final List<ParticipantModel> participants;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MatchSummaryModel &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          mode == other.mode &&
          category == other.category &&
          totalDeals == other.totalDeals &&
          winnerId == other.winnerId &&
          startedAt == other.startedAt &&
          finishedAt == other.finishedAt &&
          listEquals(participants, other.participants);

  @override
  int get hashCode => Object.hash(
    id,
    mode,
    category,
    totalDeals,
    winnerId,
    startedAt,
    finishedAt,
    Object.hashAll(participants),
  );
}

/// Full historical match detail including deal breakdown (`dto.MatchDetailDTO`).
@immutable
class MatchDetailModel extends MatchSummaryModel {
  const MatchDetailModel({
    required super.id,
    required super.mode,
    required super.category,
    required super.totalDeals,
    required super.winnerId,
    super.startedAt,
    super.finishedAt,
    super.participants = const <ParticipantModel>[],
    this.deals = const <DealHistoryModel>[],
  });

  factory MatchDetailModel.fromJson(Map<String, dynamic> json) {
    return MatchDetailModel(
      id: _asString(json['id']),
      mode: _asString(json['mode']),
      category: _asString(json['category']),
      totalDeals: _asInt(json['total_deals']),
      winnerId: _asString(json['winner_id']),
      startedAt: _asDateTime(json['started_at']),
      finishedAt: _asDateTime(json['finished_at']),
      participants: _asModelList(
        json['participants'],
        ParticipantModel.fromJson,
      ),
      deals: _asModelList(json['deals'], DealHistoryModel.fromJson),
    );
  }

  final List<DealHistoryModel> deals;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MatchDetailModel &&
          id == other.id &&
          mode == other.mode &&
          category == other.category &&
          totalDeals == other.totalDeals &&
          winnerId == other.winnerId &&
          startedAt == other.startedAt &&
          finishedAt == other.finishedAt &&
          listEquals(participants, other.participants) &&
          listEquals(deals, other.deals);

  @override
  int get hashCode => Object.hash(
    id,
    mode,
    category,
    totalDeals,
    winnerId,
    startedAt,
    finishedAt,
    Object.hashAll(participants),
    Object.hashAll(deals),
  );
}

/// Player seated in an online waiting room.
@immutable
class RoomPlayerModel {
  const RoomPlayerModel({
    required this.playerId,
    required this.playerName,
    required this.position,
    this.isHost = false,
    this.isBot = false,
    this.joinedAt,
  });

  factory RoomPlayerModel.fromJson(Map<String, dynamic> json) {
    return RoomPlayerModel(
      playerId: _asString(json['player_id']),
      playerName: _asString(json['player_name']),
      position: _asInt(json['position']),
      isHost: _asBool(json['is_host']),
      isBot: _asBool(json['is_bot']),
      joinedAt: _asDateTime(json['joined_at']),
    );
  }

  final String playerId;
  final String playerName;
  final int position;
  final bool isHost;
  final bool isBot;
  final DateTime? joinedAt;

  String get seatName => TafaronSeat.nameOf(position);

  Map<String, dynamic> toJson() => <String, dynamic>{
    'player_id': playerId,
    'player_name': playerName,
    'position': position,
    'is_host': isHost,
    'is_bot': isBot,
    if (joinedAt != null) 'joined_at': joinedAt!.toIso8601String(),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RoomPlayerModel &&
          playerId == other.playerId &&
          playerName == other.playerName &&
          position == other.position &&
          isHost == other.isHost &&
          isBot == other.isBot &&
          joinedAt == other.joinedAt;

  @override
  int get hashCode =>
      Object.hash(playerId, playerName, position, isHost, isBot, joinedAt);
}

/// Online multiplayer room state (`POST /api/v1/rooms`, `GET /api/v1/rooms/{id}`).
@immutable
class RoomModel {
  const RoomModel({
    required this.roomId,
    required this.code,
    required this.visibility,
    required this.status,
    required this.mode,
    required this.hostPlayerId,
    this.maxPlayers = 4,
    this.players = const <RoomPlayerModel>[],
    this.matchId,
  });

  factory RoomModel.fromJson(Map<String, dynamic> json) {
    final rawMatchId = _asString(json['match_id']);
    final parsedMax = _asInt(json['max_players'], 4);
    return RoomModel(
      roomId: _asString(json['room_id']),
      code: _asString(json['code']),
      visibility: _asString(json['visibility'], 'private'),
      status: _asString(json['status'], 'waiting'),
      mode: _asString(json['mode'], 'standard_24'),
      hostPlayerId: _asString(json['host_player_id']),
      maxPlayers: parsedMax > 0 ? parsedMax : 4,
      players: _asModelList(json['players'], RoomPlayerModel.fromJson),
      matchId: rawMatchId.isNotEmpty ? rawMatchId : null,
    );
  }

  final String roomId;
  final String code;
  final String visibility;
  final String status;
  final String mode;
  final String hostPlayerId;
  final int maxPlayers;
  final List<RoomPlayerModel> players;
  final String? matchId;

  bool get isPublic => visibility.toLowerCase() == 'public';
  bool get isPrivate => visibility.toLowerCase() == 'private';
  int get playerCount => players.length;
  bool get isFull => playerCount >= maxPlayers;
  bool get canStart => playerCount == maxPlayers;
  bool get isWaiting => !hasMatchStarted && status.toLowerCase() == 'waiting';
  bool get hasMatchStarted => matchId != null && matchId!.isNotEmpty;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'room_id': roomId,
    'code': code,
    'visibility': visibility,
    'status': status,
    'mode': mode,
    'host_player_id': hostPlayerId,
    'max_players': maxPlayers,
    'players': players.map((p) => p.toJson()).toList(growable: false),
    if (matchId != null) 'match_id': matchId,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RoomModel &&
          roomId == other.roomId &&
          code == other.code &&
          visibility == other.visibility &&
          status == other.status &&
          mode == other.mode &&
          hostPlayerId == other.hostPlayerId &&
          maxPlayers == other.maxPlayers &&
          listEquals(players, other.players) &&
          matchId == other.matchId;

  @override
  int get hashCode => Object.hash(
    roomId,
    code,
    visibility,
    status,
    mode,
    hostPlayerId,
    maxPlayers,
    Object.hashAll(players),
    matchId,
  );
}

String _asString(Object? value, [String fallback = '']) {
  if (value is String) {
    return value;
  }
  return fallback;
}

int _asInt(Object? value, [int fallback = 0]) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  if (value is String) {
    return int.tryParse(value) ?? fallback;
  }
  return fallback;
}

int? _asNullableInt(Object? value) {
  if (value == null) {
    return null;
  }
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  if (value is String) {
    return int.tryParse(value);
  }
  return null;
}

double _asDouble(Object? value, [double fallback = 0.0]) {
  if (value is double) {
    return value;
  }
  if (value is num) {
    return value.toDouble();
  }
  if (value is String) {
    return double.tryParse(value) ?? fallback;
  }
  return fallback;
}

bool _asBool(Object? value, [bool fallback = false]) {
  if (value is bool) {
    return value;
  }
  return fallback;
}

DateTime? _asDateTime(Object? value) {
  if (value is String && value.isNotEmpty) {
    return DateTime.tryParse(value);
  }
  return null;
}

Map<String, dynamic> _asMap(Object? value) {
  if (value is Map<String, dynamic>) {
    return value;
  }
  if (value is Map) {
    return value.map((k, v) => MapEntry(k.toString(), v));
  }
  return const <String, dynamic>{};
}

List<String> _asStringList(Object? value) {
  if (value is! List) {
    return const <String>[];
  }
  return List<String>.unmodifiable(value.whereType<String>());
}

List<int> _asIntList(Object? value) {
  if (value is! List) {
    return const <int>[];
  }
  return List<int>.unmodifiable(value.map((e) => _asInt(e)));
}

Map<String, int> _asIntMap(Object? value) {
  if (value is! Map) {
    return const <String, int>{};
  }
  final result = <String, int>{};
  for (final entry in value.entries) {
    result[entry.key.toString()] = _asInt(entry.value);
  }
  return Map<String, int>.unmodifiable(result);
}

List<T> _asModelList<T>(
  Object? value,
  T Function(Map<String, dynamic> json) parser,
) {
  if (value is! List) {
    return List<T>.empty(growable: false);
  }
  final items = <T>[];
  for (final item in value) {
    if (item is Map<String, dynamic>) {
      items.add(parser(item));
    } else if (item is Map) {
      items.add(parser(item.map((k, v) => MapEntry(k.toString(), v))));
    }
  }
  return List<T>.unmodifiable(items);
}

Map<String, String> _asStringMap(Object? value) {
  if (value is! Map) {
    return const <String, String>{};
  }
  final result = <String, String>{};
  for (final entry in value.entries) {
    final val = _asString(entry.value);
    if (val.isNotEmpty) {
      result[entry.key.toString()] = val;
    }
  }
  return Map<String, String>.unmodifiable(result);
}

/// Real-time waiting-room WebSocket event matching backend `dto.RoomWSEvent`.
@immutable
class RoomWsEventModel {
  const RoomWsEventModel({
    required this.type,
    this.room,
    this.matchId,
    this.error,
  });

  factory RoomWsEventModel.fromJson(Map<String, dynamic> json) {
    final rawRoom = json['room'];
    final rawMatchId = _asString(json['match_id']).trim();
    final rawError = _asString(json['error']).trim();
    return RoomWsEventModel(
      type: _asString(json['type']).trim().toLowerCase(),
      room: rawRoom is Map<String, dynamic>
          ? RoomModel.fromJson(rawRoom)
          : (rawRoom is Map
                ? RoomModel.fromJson(
                    rawRoom.map((k, v) => MapEntry(k.toString(), v)),
                  )
                : null),
      matchId: rawMatchId.isEmpty ? null : rawMatchId,
      error: rawError.isEmpty ? null : rawError,
    );
  }

  final String type;
  final RoomModel? room;
  final String? matchId;
  final String? error;
}
