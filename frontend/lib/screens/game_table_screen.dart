import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import '../models/tafaron_models.dart';
import '../state/match_controller.dart';
import '../theme/tafaron_theme.dart';
import '../widgets/playing_card.dart';
import '../widgets/reussite_board_view.dart';
import '../widgets/seat_badge.dart';
import 'rules_screen.dart';
import 'stats_history_screen.dart';

class _FlyingCardItem {
  const _FlyingCardItem({
    required this.card,
    required this.start,
    required this.end,
  });

  final CardModel card;
  final Offset start;
  final Offset end;
}

class _ContractAnnouncementInfo {
  const _ContractAnnouncementInfo({
    required this.contract,
    required this.announcerSeat,
  });

  final ContractRuleModel contract;
  final int announcerSeat;
}

/// Main emerald-felt card table screen for active Tafaron gameplay.
class GameTableScreen extends StatefulWidget {
  const GameTableScreen({
    super.key,
    required this.controller,
    this.humanPlayerName = 'Player',
    this.onPlayAgain,
  });

  final MatchController controller;
  final String humanPlayerName;
  final Future<void> Function()? onPlayAgain;

  @override
  State<GameTableScreen> createState() => _GameTableScreenState();
}

class _GameTableScreenState extends State<GameTableScreen>
    with TickerProviderStateMixin {
  final GlobalKey _tableStackKey = GlobalKey();
  final Map<int, GlobalKey> _seatKeys = <int, GlobalKey>{
    0: GlobalKey(),
    1: GlobalKey(),
    2: GlobalKey(),
    3: GlobalKey(),
  };
  final Map<int, GlobalKey> _slotKeys = <int, GlobalKey>{
    0: GlobalKey(),
    1: GlobalKey(),
    2: GlobalKey(),
    3: GlobalKey(),
  };
  final Map<String, GlobalKey> _reussiteSlotKeys = <String, GlobalKey>{};
  final Map<String, GlobalKey> _handCardWrapKeys = <String, GlobalKey>{};

  late final AnimationController _flightController;
  late final AnimationController _paceController;
  late final AnimationController _announcementController;

  MatchStateModel? _prevObservedState;
  List<TrickCardModel> _displayedTrick = const <TrickCardModel>[];
  ReussiteBoardModel? _displayedReussiteBoard;
  String? _lastReussiteShortCard;
  String? _reussiteActionLabel;
  List<_FlyingCardItem> _flyingCards = const <_FlyingCardItem>[];
  bool _isGatherFlight = false;
  int? _collectingWinnerSeat;
  String? _collectingPenaltyBanner;
  _ContractAnnouncementInfo? _contractAnnouncement;
  bool _isChoreographing = false;
  int _choreographyEpoch = 0;

  final Map<int, List<String>> _capturedPenaltiesBySeat = <int, List<String>>{
    0: <String>[],
    1: <String>[],
    2: <String>[],
    3: <String>[],
  };
  String? _recordedFallbackTrickSig;

  CardModel? _lastTappedHumanCard;
  Offset? _lastTappedHumanCardCenter;

  String? _autoPlayedDealCardKey;

  @override
  void initState() {
    super.initState();
    _flightController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _paceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    );
    _announcementController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _prevObservedState = widget.controller.matchState;
    _displayedTrick = List<TrickCardModel>.of(
      _prevObservedState?.currentTrick ?? const <TrickCardModel>[],
    );
    _displayedReussiteBoard = _prevObservedState?.reussiteBoard;
    widget.controller.addListener(_onControllerChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _prevObservedState != null) {
        _scheduleDamesAutoPlayIfNeeded(_prevObservedState!);
      }
    });
  }

  @override
  void didUpdateWidget(covariant GameTableScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
      _resetDealTracking();
      _cancelChoreography(syncToState: widget.controller.matchState);
      _prevObservedState = widget.controller.matchState;
    }
  }

  @override
  void dispose() {
    _choreographyEpoch++;
    _flightController.dispose();
    _paceController.dispose();
    _announcementController.dispose();
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _resetDealTracking() {
    _paceController.stop();
    _autoPlayedDealCardKey = null;
    _recordedFallbackTrickSig = null;
    _lastReussiteShortCard = null;
    _reussiteActionLabel = null;
    for (final list in _capturedPenaltiesBySeat.values) {
      list.clear();
    }
  }

  void _dismissAnnouncementEarly() {
    if (_announcementController.isAnimating) {
      _announcementController.value = 1.0;
    }
  }

  void _cancelChoreography({MatchStateModel? syncToState}) {
    _choreographyEpoch++;
    _flightController.stop();
    _paceController.stop();
    _dismissAnnouncementEarly();
    _contractAnnouncement = null;
    _flyingCards = const <_FlyingCardItem>[];
    _isGatherFlight = false;
    _collectingWinnerSeat = null;
    _collectingPenaltyBanner = null;
    _isChoreographing = false;
    _lastReussiteShortCard = null;
    _reussiteActionLabel = null;
    _lastTappedHumanCard = null;
    _lastTappedHumanCardCenter = null;
    if (syncToState != null) {
      _displayedTrick = List<TrickCardModel>.of(syncToState.currentTrick);
      _displayedReussiteBoard = syncToState.reussiteBoard;
    }
  }

  Future<bool> _waitPaced(int epoch, Duration duration) async {
    if (epoch != _choreographyEpoch || !mounted) return false;
    _paceController.duration = duration;
    try {
      await _paceController.forward(from: 0.0);
    } catch (_) {
      return false;
    }
    return epoch == _choreographyEpoch && mounted;
  }

  Future<void> _waitForPostFrame() {
    final completer = Completer<void>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!completer.isCompleted) {
        completer.complete();
      }
    });
    WidgetsBinding.instance.scheduleFrame();
    return completer.future;
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final nextState = widget.controller.matchState;
    if (nextState == null) {
      setState(() {
        _resetDealTracking();
        _cancelChoreography();
        _displayedTrick = const <TrickCardModel>[];
        _displayedReussiteBoard = null;
        _prevObservedState = null;
      });
      return;
    }

    final prevState = _prevObservedState;
    if (identical(prevState, nextState)) {
      _scheduleDamesAutoPlayIfNeeded(nextState);
      return;
    }
    _prevObservedState = nextState;

    final dealOrMatchChanged =
        prevState == null ||
        prevState.matchId != nextState.matchId ||
        prevState.currentDeal != nextState.currentDeal;

    if (dealOrMatchChanged) {
      _resetDealTracking();
    }

    final contractJustStarted =
        nextState.activeContract != null &&
        nextState.isPlayingDeal &&
        (dealOrMatchChanged || prevState.activeContract == null);

    final sameDeal = !dealOrMatchChanged;
    final humanPlayed = sameDeal
        ? _resolveHumanPlayedCard(prevState, nextState)
        : null;
    final tappedCenter =
        (humanPlayed != null &&
            _lastTappedHumanCard != null &&
            _lastTappedHumanCard!.sameCard(humanPlayed))
        ? _lastTappedHumanCardCenter
        : null;
    _lastTappedHumanCard = null;
    _lastTappedHumanCardCenter = null;

    final botEvents = widget.controller.recentBotEvents
        .where((e) => (e.isCardPlayed && e.card != null) || e.isPass)
        .toList();

    final isReussite =
        nextState.activeContract?.slug == TafaronContract.reussite.slug;

    // Synthesize opening cards when a state jump populates currentTrick without botEvents.
    final synthesizedPlays =
        (!isReussite &&
            humanPlayed == null &&
            botEvents.isEmpty &&
            ((dealOrMatchChanged || prevState.currentTrick.isEmpty) &&
                nextState.currentTrick.isNotEmpty))
        ? List<TrickCardModel>.of(nextState.currentTrick)
        : const <TrickCardModel>[];

    if (!contractJustStarted &&
        humanPlayed == null &&
        botEvents.isEmpty &&
        synthesizedPlays.isEmpty) {
      setState(() {
        _cancelChoreography(syncToState: nextState);
        _syncFallbackLastTrickPenalties(nextState);
      });
      _scheduleDamesAutoPlayIfNeeded(nextState);
      return;
    }

    final humanPos =
        widget.controller.humanPosition ??
        nextState.inferredHumanPosition ??
        prevState?.inferredHumanPosition ??
        TafaronSeat.north;

    final epoch = ++_choreographyEpoch;
    _flightController.stop();
    _paceController.stop();

    unawaited(
      _runDealChoreography(
        epoch: epoch,
        prevState: sameDeal ? prevState : null,
        nextState: nextState,
        humanPos: humanPos,
        contractJustStarted: contractJustStarted,
        isReussite: isReussite,
        humanPlayed: humanPlayed,
        humanStartCenter: tappedCenter,
        botEvents: botEvents,
        synthesizedPlays: synthesizedPlays,
      ),
    );
  }

  CardModel? _resolveHumanPlayedCard(
    MatchStateModel prevState,
    MatchStateModel nextState,
  ) {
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

  List<String> _recordTrickPenalties(
    int winnerSeat,
    List<TrickCardModel> trick,
    ContractRuleModel? contract,
  ) {
    final slug = contract?.slug;
    final trackKingOfHearts =
        slug == TafaronContract.roiDeCoeur.slug ||
        slug == TafaronContract.salade.slug ||
        slug == null;
    final trackQueens =
        slug == TafaronContract.lesDames.slug ||
        slug == TafaronContract.salade.slug;

    final capturedHere = <String>[];
    final seatList = _capturedPenaltiesBySeat[winnerSeat]!;
    for (final entry in trick) {
      final card = entry.card;
      final isKingOfHearts =
          TafaronSuit.canonical(card.suit) == TafaronSuit.coeur &&
          card.rank == TafaronRank.roi;
      final isQueen = card.rank == TafaronRank.dame;

      if ((trackKingOfHearts && isKingOfHearts) || (trackQueens && isQueen)) {
        final label = card.effectiveShort;
        if (!seatList.contains(label)) {
          seatList.add(label);
        }
        if (!capturedHere.contains(label)) {
          capturedHere.add(label);
        }
      }
    }
    return capturedHere;
  }

  void _syncFallbackLastTrickPenalties(MatchStateModel state) {
    final lastTrick = widget.controller.lastCompletedTrick;
    final winner = widget.controller.lastCompletedTrickWinner;
    if (lastTrick.length != 4 || winner == null) {
      return;
    }
    final sig =
        '${state.currentDeal}_${winner}_${lastTrick.map((e) => e.card.effectiveShort).join(',')}';
    if (_recordedFallbackTrickSig == sig) {
      return;
    }
    _recordedFallbackTrickSig = sig;
    _recordTrickPenalties(winner, lastTrick, state.activeContract);
  }

  Future<void> _runDealChoreography({
    required int epoch,
    required MatchStateModel? prevState,
    required MatchStateModel nextState,
    required int humanPos,
    required bool contractJustStarted,
    required bool isReussite,
    required CardModel? humanPlayed,
    required Offset? humanStartCenter,
    required List<BotEventModel> botEvents,
    required List<TrickCardModel> synthesizedPlays,
  }) async {
    final hasAnyPlay =
        humanPlayed != null ||
        botEvents.isNotEmpty ||
        synthesizedPlays.isNotEmpty;

    final workingTrick = List<TrickCardModel>.from(
      prevState?.currentTrick ?? const <TrickCardModel>[],
    );
    var workingReussite =
        prevState?.reussiteBoard ??
        const ReussiteBoardModel(isOpened: false, baseRank: 0);

    setState(() {
      _isChoreographing = hasAnyPlay;
      _collectingWinnerSeat = null;
      _collectingPenaltyBanner = null;
      _flyingCards = const <_FlyingCardItem>[];
      _isGatherFlight = false;
      _displayedTrick = List<TrickCardModel>.of(workingTrick);
      _displayedReussiteBoard = workingReussite;
      _reussiteActionLabel = null;
      if (contractJustStarted && nextState.activeContract != null) {
        _contractAnnouncement = _ContractAnnouncementInfo(
          contract: nextState.activeContract!,
          announcerSeat: nextState.announcer,
        );
      } else {
        _contractAnnouncement = null;
      }
    });

    if (contractJustStarted && nextState.activeContract != null) {
      _announcementController.duration = const Duration(milliseconds: 900);
      try {
        await _announcementController.forward(from: 0.0);
      } catch (_) {}
      if (epoch != _choreographyEpoch || !mounted) return;
      setState(() {
        _contractAnnouncement = null;
      });
    }

    if (!hasAnyPlay) {
      await _waitForPostFrame();
      if (epoch == _choreographyEpoch && mounted) {
        setState(() {
          _displayedTrick = List<TrickCardModel>.of(nextState.currentTrick);
          _displayedReussiteBoard = nextState.reussiteBoard;
          _isChoreographing = false;
        });
        _scheduleDamesAutoPlayIfNeeded(nextState);
      }
      return;
    }

    // Ensure target arena and slot RenderBoxes are laid out before flying the first card.
    await _waitForPostFrame();
    if (epoch != _choreographyEpoch || !mounted) return;

    if (isReussite) {
      await _animateReussiteSequence(
        epoch: epoch,
        nextState: nextState,
        humanPos: humanPos,
        humanPlayed: humanPlayed,
        humanStartCenter: humanStartCenter,
        botEvents: botEvents,
        initialBoard: workingReussite,
      );
      return;
    }

    Future<bool> animateTrickCardPlay(
      TrickCardModel entry,
      Offset startCenter,
    ) async {
      if (epoch != _choreographyEpoch || !mounted) return false;
      final endCenter =
          _centerOfKey(_slotKeys[entry.position]!) ??
          _fallbackSlotCenter(entry.position, humanPos);

      setState(() {
        _isGatherFlight = false;
        _flyingCards = <_FlyingCardItem>[
          _FlyingCardItem(card: entry.card, start: startCenter, end: endCenter),
        ];
      });

      _flightController.duration = const Duration(milliseconds: 280);
      try {
        await _flightController.forward(from: 0.0);
      } catch (_) {
        return false;
      }
      if (epoch != _choreographyEpoch || !mounted) return false;

      workingTrick.add(entry);
      setState(() {
        _flyingCards = const <_FlyingCardItem>[];
        _displayedTrick = List<TrickCardModel>.of(workingTrick);
      });

      if (workingTrick.length == 4) {
        final winner = _computeTrickWinner(workingTrick);
        final captured = _recordTrickPenalties(
          winner,
          workingTrick,
          nextState.activeContract,
        );
        setState(() {
          _collectingWinnerSeat = winner;
          _collectingPenaltyBanner = captured.isNotEmpty
              ? '${_displayNameForSeat(winner, nextState, humanPos)} takes ${captured.join(', ')}!'
              : null;
        });

        final okPause = await _waitPaced(
          epoch,
          Duration(milliseconds: captured.isNotEmpty ? 640 : 480),
        );
        if (!okPause) return false;

        final winnerCenter =
            _centerOfKey(_seatKeys[winner]!) ??
            _fallbackSeatCenter(winner, humanPos);

        final gatherItems = <_FlyingCardItem>[
          for (final t in workingTrick)
            _FlyingCardItem(
              card: t.card,
              start:
                  _centerOfKey(_slotKeys[t.position]!) ??
                  _fallbackSlotCenter(t.position, humanPos),
              end: winnerCenter,
            ),
        ];

        workingTrick.clear();
        setState(() {
          _displayedTrick = const <TrickCardModel>[];
          _isGatherFlight = true;
          _flyingCards = gatherItems;
        });

        _flightController.duration = const Duration(milliseconds: 380);
        try {
          await _flightController.forward(from: 0.0);
        } catch (_) {
          return false;
        }
        if (epoch != _choreographyEpoch || !mounted) return false;

        setState(() {
          _flyingCards = const <_FlyingCardItem>[];
          _isGatherFlight = false;
          _collectingWinnerSeat = null;
          _collectingPenaltyBanner = null;
        });
      }

      return true;
    }

    if (humanPlayed != null) {
      final start =
          humanStartCenter ??
          _centerOfKey(_seatKeys[humanPos]!) ??
          _fallbackSeatCenter(humanPos, humanPos);
      final ok = await animateTrickCardPlay(
        TrickCardModel(
          position: humanPos,
          player: TafaronSeat.nameOf(humanPos),
          card: humanPlayed,
        ),
        start,
      );
      if (!ok) return;
    }

    final botCardEvents = botEvents
        .where((e) => e.isCardPlayed && e.card != null)
        .toList();

    for (var i = 0; i < botCardEvents.length; i++) {
      final evt = botCardEvents[i];
      if (humanPlayed != null || i > 0) {
        final okPace = await _waitPaced(
          epoch,
          const Duration(milliseconds: 220),
        );
        if (!okPace) return;
      }
      final start =
          _centerOfKey(_seatKeys[evt.position]!) ??
          _fallbackSeatCenter(evt.position, humanPos);
      final ok = await animateTrickCardPlay(
        TrickCardModel(
          position: evt.position,
          player: evt.playerName.isNotEmpty
              ? evt.playerName
              : TafaronSeat.nameOf(evt.position),
          card: evt.card!,
        ),
        start,
      );
      if (!ok) return;
    }

    for (var i = 0; i < synthesizedPlays.length; i++) {
      final entry = synthesizedPlays[i];
      if (i > 0) {
        final okPace = await _waitPaced(
          epoch,
          const Duration(milliseconds: 220),
        );
        if (!okPace) return;
      }
      final start =
          _centerOfKey(_seatKeys[entry.position]!) ??
          _fallbackSeatCenter(entry.position, humanPos);
      final ok = await animateTrickCardPlay(entry, start);
      if (!ok) return;
    }

    if (epoch == _choreographyEpoch && mounted) {
      setState(() {
        _displayedTrick = List<TrickCardModel>.of(nextState.currentTrick);
        _flyingCards = const <_FlyingCardItem>[];
        _isGatherFlight = false;
        _collectingWinnerSeat = null;
        _collectingPenaltyBanner = null;
        _isChoreographing = false;
        _syncFallbackLastTrickPenalties(nextState);
      });
      _scheduleDamesAutoPlayIfNeeded(nextState);
    }
  }

  Future<void> _animateReussiteSequence({
    required int epoch,
    required MatchStateModel nextState,
    required int humanPos,
    required CardModel? humanPlayed,
    required Offset? humanStartCenter,
    required List<BotEventModel> botEvents,
    required ReussiteBoardModel initialBoard,
  }) async {
    var board = initialBoard;

    Future<bool> animateReussiteCard(
      CardModel card,
      Offset startCenter,
      String actorLabel,
    ) async {
      if (epoch != _choreographyEpoch || !mounted) return false;
      final canonicalSuit = TafaronSuit.canonical(card.suit);
      final slotKey = _reussiteSlotKeys['${canonicalSuit}_${card.rank}'];
      final endCenter =
          (slotKey != null ? _centerOfKey(slotKey) : null) ??
          _fallbackSlotCenter(humanPos, humanPos);

      setState(() {
        _isGatherFlight = false;
        _reussiteActionLabel = actorLabel;
        _flyingCards = <_FlyingCardItem>[
          _FlyingCardItem(card: card, start: startCenter, end: endCenter),
        ];
      });

      _flightController.duration = const Duration(milliseconds: 360);
      try {
        await _flightController.forward(from: 0.0);
      } catch (_) {
        return false;
      }
      if (epoch != _choreographyEpoch || !mounted) return false;

      board = _applyCardToReussiteBoard(board, card);
      setState(() {
        _flyingCards = const <_FlyingCardItem>[];
        _displayedReussiteBoard = board;
        _lastReussiteShortCard = card.effectiveShort;
      });
      return true;
    }

    if (humanPlayed != null) {
      final start =
          humanStartCenter ??
          _centerOfKey(_seatKeys[humanPos]!) ??
          _fallbackSeatCenter(humanPos, humanPos);
      final ok = await animateReussiteCard(
        humanPlayed,
        start,
        'You played ${humanPlayed.effectiveShort}',
      );
      if (!ok) return;
    }

    for (var i = 0; i < botEvents.length; i++) {
      final evt = botEvents[i];
      if (humanPlayed != null || i > 0) {
        final okPace = await _waitPaced(
          epoch,
          const Duration(milliseconds: 380),
        );
        if (!okPace) return;
      }
      final who = evt.playerName.isNotEmpty
          ? evt.playerName
          : _displayNameForSeat(evt.position, nextState, humanPos);
      if (evt.isPass) {
        setState(() {
          _reussiteActionLabel = '$who passed';
        });
        final okPass = await _waitPaced(
          epoch,
          const Duration(milliseconds: 340),
        );
        if (!okPass) return;
        continue;
      }
      if (evt.isCardPlayed && evt.card != null) {
        final start =
            _centerOfKey(_seatKeys[evt.position]!) ??
            _fallbackSeatCenter(evt.position, humanPos);
        final ok = await animateReussiteCard(
          evt.card!,
          start,
          '$who played ${evt.card!.effectiveShort}',
        );
        if (!ok) return;
      }
    }

    if (epoch == _choreographyEpoch && mounted) {
      setState(() {
        _displayedReussiteBoard = nextState.reussiteBoard;
        _flyingCards = const <_FlyingCardItem>[];
        _isGatherFlight = false;
        _isChoreographing = false;
        _reussiteActionLabel = null;
      });
    }
  }

  ReussiteBoardModel _applyCardToReussiteBoard(
    ReussiteBoardModel board,
    CardModel card,
  ) {
    final canonicalSuit = TafaronSuit.canonical(card.suit);
    final nextOpened = board.isOpened || card.rank > 0;
    final nextBaseRank = board.isOpened ? board.baseRank : card.rank;

    final bySuit = <String, ReussiteSequenceModel>{};
    for (final seq in board.suits) {
      bySuit[TafaronSuit.canonical(seq.suit)] = seq;
    }

    final existing = bySuit[canonicalSuit];
    if (existing == null || !existing.isOpen) {
      bySuit[canonicalSuit] = ReussiteSequenceModel(
        suit: canonicalSuit,
        isOpen: true,
        lowRank: card.rank,
        highRank: card.rank,
      );
    } else {
      bySuit[canonicalSuit] = ReussiteSequenceModel(
        suit: canonicalSuit,
        isOpen: true,
        lowRank: math.min(existing.lowRank, card.rank),
        highRank: math.max(existing.highRank, card.rank),
      );
    }

    final orderedSuits = <ReussiteSequenceModel>[
      for (final suit in TafaronSuit.orderedSuits)
        bySuit.remove(suit) ??
            ReussiteSequenceModel(
              suit: suit,
              isOpen: false,
              lowRank: 0,
              highRank: 0,
            ),
      ...bySuit.values,
    ];

    return ReussiteBoardModel(
      isOpened: nextOpened,
      baseRank: nextBaseRank,
      suits: orderedSuits,
      finishers: board.finishers,
    );
  }

  void _scheduleDamesAutoPlayIfNeeded(MatchStateModel state) {
    if (!mounted || _isChoreographing || _contractAnnouncement != null) {
      return;
    }
    if (widget.controller.isBusy) return;
    if (!state.isPlayingDeal || !state.isHumanTurn || state.mustPass) return;
    if (state.activeContract?.slug != TafaronContract.lesDames.slug) return;
    if (state.humanHand.length != 1) return;

    final onlyCard = state.humanHand.single;
    if (!state.isCardLegal(onlyCard)) return;

    final playKey = '${state.currentDeal}_${onlyCard.effectiveShort}';
    if (_autoPlayedDealCardKey == playKey) return;
    _autoPlayedDealCardKey = playKey;

    final epoch = _choreographyEpoch;
    unawaited(
      _waitPaced(epoch, const Duration(milliseconds: 240)).then((ok) {
        if (!ok || !mounted) return;
        final current = widget.controller.matchState;
        if (current == null ||
            _isChoreographing ||
            widget.controller.isBusy ||
            !current.isPlayingDeal ||
            !current.isHumanTurn ||
            current.activeContract?.slug != TafaronContract.lesDames.slug ||
            current.humanHand.length != 1) {
          return;
        }
        _handleHumanCardTap(current.humanHand.single);
      }),
    );
  }

  int _computeTrickWinner(List<TrickCardModel> trick) {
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
    return winner;
  }

  Offset? _centerOfKey(GlobalKey key) {
    final stackBox =
        _tableStackKey.currentContext?.findRenderObject() as RenderBox?;
    final targetBox = key.currentContext?.findRenderObject() as RenderBox?;
    if (stackBox == null ||
        targetBox == null ||
        !stackBox.hasSize ||
        !targetBox.hasSize) {
      return null;
    }
    final globalCenter = targetBox.localToGlobal(
      targetBox.size.center(Offset.zero),
    );
    return stackBox.globalToLocal(globalCenter);
  }

  Offset _fallbackSeatCenter(int seat, int humanPos) {
    final stackBox =
        _tableStackKey.currentContext?.findRenderObject() as RenderBox?;
    final size = (stackBox != null && stackBox.hasSize)
        ? stackBox.size
        : const Size(800, 600);
    final rel = (seat - humanPos + 4) % 4;
    return switch (rel) {
      0 => Offset(size.width * 0.5, size.height * 0.84),
      1 => Offset(size.width * 0.84, size.height * 0.44),
      2 => Offset(size.width * 0.5, size.height * 0.16),
      _ => Offset(size.width * 0.16, size.height * 0.44),
    };
  }

  Offset _fallbackSlotCenter(int seat, int humanPos) {
    final stackBox =
        _tableStackKey.currentContext?.findRenderObject() as RenderBox?;
    final size = (stackBox != null && stackBox.hasSize)
        ? stackBox.size
        : const Size(800, 600);
    final rel = (seat - humanPos + 4) % 4;
    return switch (rel) {
      0 => Offset(size.width * 0.5, size.height * 0.54),
      1 => Offset(size.width * 0.62, size.height * 0.44),
      2 => Offset(size.width * 0.5, size.height * 0.34),
      _ => Offset(size.width * 0.38, size.height * 0.44),
    };
  }

  void _handleHumanCardTap(CardModel card) {
    if (_isChoreographing || widget.controller.isBusy) {
      return;
    }
    _paceController.stop();
    if (_contractAnnouncement != null) {
      setState(() {
        _contractAnnouncement = null;
      });
      _dismissAnnouncementEarly();
    }
    final wrapKey = _handCardWrapKeys[card.effectiveShort];
    _lastTappedHumanCard = card;
    _lastTappedHumanCardCenter = wrapKey != null ? _centerOfKey(wrapKey) : null;
    unawaited(widget.controller.playCard(card));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final controller = widget.controller;

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final state = controller.matchState;
        if (state == null) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final humanPos = controller.humanPosition ?? TafaronSeat.north;
        final order = TafaronSeat.relativeOrder(humanPos);
        final error = controller.errorMessage;
        final showDealFinished =
            controller.isDealFinished && !_isChoreographing;
        final showMatchFinished =
            controller.isMatchFinished && !_isChoreographing;
        final isTransitioning =
            _isChoreographing || _contractAnnouncement != null;

        return Scaffold(
          body: DecoratedBox(
            decoration: TafaronTheme.tableFeltDecoration(isDark: isDark),
            child: SafeArea(
              child: Stack(
                key: _tableStackKey,
                children: [
                  Column(
                    children: [
                      _TopHudBar(
                        controller: controller,
                        state: state,
                        onOpenRules: () => _openRules(context),
                        onRequestLeave: () => _confirmLeave(context, state),
                      ),
                      if (controller.recentBotEvents.isNotEmpty)
                        _BotEventsStrip(events: controller.recentBotEvents),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final isWide = constraints.maxWidth >= 720;
                            final isCompact = constraints.maxWidth < 540;
                            return _buildTableBody(
                              context: context,
                              state: state,
                              humanPos: humanPos,
                              order: order,
                              isWide: isWide,
                              isCompact: isCompact,
                            );
                          },
                        ),
                      ),
                      _HumanHandTray(
                        controller: controller,
                        state: state,
                        humanPos: humanPos,
                        humanName: _displayNameForSeat(
                          humanPos,
                          state,
                          humanPos,
                        ),
                        seatBadgeKey: _seatKeys[humanPos],
                        handCardWrapKeys: _handCardWrapKeys,
                        capturedBadges:
                            _capturedPenaltiesBySeat[humanPos] ??
                            const <String>[],
                        isInteractionLocked: isTransitioning,
                        onPlayCard: _handleHumanCardTap,
                      ),
                    ],
                  ),
                  Positioned.fill(
                    child: IgnorePointer(
                      ignoring: _contractAnnouncement == null,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        switchInCurve: Curves.easeOutBack,
                        switchOutCurve: Curves.easeInCubic,
                        child: _contractAnnouncement != null
                            ? _ContractAnnouncementBanner(
                                key: ValueKey<String>(
                                  'announcement_${_contractAnnouncement!.contract.slug}_${_contractAnnouncement!.announcerSeat}',
                                ),
                                info: _contractAnnouncement!,
                                announcerName: _displayNameForSeat(
                                  _contractAnnouncement!.announcerSeat,
                                  state,
                                  humanPos,
                                ),
                                isHumanAnnouncer:
                                    _contractAnnouncement!.announcerSeat ==
                                    humanPos,
                                onTap: () {
                                  setState(() {
                                    _contractAnnouncement = null;
                                  });
                                  _dismissAnnouncementEarly();
                                },
                              )
                            : const SizedBox.shrink(),
                      ),
                    ),
                  ),
                  if (_flyingCards.isNotEmpty)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: AnimatedBuilder(
                          animation: _flightController,
                          builder: (context, _) {
                            final curve = _isGatherFlight
                                ? Curves.easeInOutCubic
                                : Curves.easeOutCubic;
                            final t = curve.transform(_flightController.value);
                            final scale = _isGatherFlight
                                ? (lerpDouble(1.0, 0.36, t) ?? 1.0)
                                : 1.0;
                            final opacity = _isGatherFlight
                                ? (t > 0.72
                                      ? ((1.0 - t) / 0.28).clamp(0.0, 1.0)
                                      : 1.0)
                                : 1.0;
                            const cardW = 58.0;
                            const cardH = 84.0;
                            return Stack(
                              children: [
                                for (final item in _flyingCards)
                                  Positioned(
                                    left:
                                        (Offset.lerp(
                                              item.start,
                                              item.end,
                                              t,
                                            )?.dx ??
                                            item.end.dx) -
                                        cardW / 2,
                                    top:
                                        (Offset.lerp(
                                              item.start,
                                              item.end,
                                              t,
                                            )?.dy ??
                                            item.end.dy) -
                                        cardH / 2,
                                    child: Transform.scale(
                                      scale: scale,
                                      child: Opacity(
                                        opacity: opacity,
                                        child: PlayingCardWidget(
                                          suit: item.card.suit,
                                          rank: item.card.rank,
                                          rankName: item.card.effectiveRankName,
                                          shortLabel: item.card.effectiveShort,
                                          width: cardW,
                                          height: cardH,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                  Positioned.fill(
                    child: IgnorePointer(
                      ignoring: !showDealFinished,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        child: showDealFinished
                            ? _DealFinishedOverlay(
                                key: const ValueKey<String>('deal_overlay'),
                                controller: controller,
                                state: state,
                                humanPos: humanPos,
                                nameOfSeat: (pos) =>
                                    _displayNameForSeat(pos, state, humanPos),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: IgnorePointer(
                      ignoring: !showMatchFinished,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 240),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        child: showMatchFinished
                            ? _MatchFinishedOverlay(
                                key: const ValueKey<String>('match_overlay'),
                                controller: controller,
                                state: state,
                                humanPos: humanPos,
                                onPlayAgain: widget.onPlayAgain,
                                onOpenStats: () => _openStats(context),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ),
                  ),
                  if (error != null)
                    Positioned(
                      top: 8,
                      left: 12,
                      right: 12,
                      child: _TableErrorBanner(
                        message: error,
                        onDismiss: controller.clearError,
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTableBody({
    required BuildContext context,
    required MatchStateModel state,
    required int humanPos,
    required List<int> order,
    required bool isWide,
    required bool isCompact,
  }) {
    final rightSeat = order[1];
    final topSeat = order[2];
    final leftSeat = order[3];

    final isTransitioning = _isChoreographing || _contractAnnouncement != null;
    final dealDeltas = widget.controller.currentDealScoreDelta;
    Widget buildBadge(int seat, {bool compact = false}) {
      return KeyedSubtree(
        key: _seatKeys[seat],
        child: SeatBadgeWidget(
          key: Key('seat_badge_$seat'),
          playerName: _displayNameForSeat(seat, state, humanPos),
          seatLabel: TafaronSeat.nameOf(seat),
          cardCount: _cardCountForSeat(seat, state, humanPos),
          isAnnouncer: state.announcer == seat,
          isCurrentTurn:
              !isTransitioning &&
              (state.isPlayingDeal || state.isWaitingContract) &&
              state.currentTurn == seat,
          isHuman: seat == humanPos,
          score: state.scoreForSeat(seat),
          isCompact: compact,
          statusText: _statusTextForSeat(seat, state),
          lastDelta: dealDeltas?[TafaronSeat.nameOf(seat)],
          capturedBadges: _capturedPenaltiesBySeat[seat] ?? const <String>[],
        ),
      );
    }

    final centerArena = _CenterArena(
      controller: widget.controller,
      state: state,
      order: order,
      isCompact: isCompact,
      nameOfSeat: (pos) => _displayNameForSeat(pos, state, humanPos),
      displayedTrick: _isChoreographing ? _displayedTrick : null,
      collectingWinnerSeat: _collectingWinnerSeat,
      collectingPenaltyBanner: _collectingPenaltyBanner,
      slotKeys: _slotKeys,
      reussiteSlotKeys: _reussiteSlotKeys,
      displayedReussiteBoard: _isChoreographing
          ? _displayedReussiteBoard
          : null,
      highlightedReussiteCard: _lastReussiteShortCard,
      reussiteActionLabel: _reussiteActionLabel,
      isInteractionLocked: isTransitioning,
      onPlayCard: _handleHumanCardTap,
    );

    if (isWide) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          children: [
            buildBadge(topSeat),
            const SizedBox(height: 8),
            Expanded(
              child: Row(
                children: [
                  buildBadge(leftSeat),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Center(
                      child: SingleChildScrollView(child: centerArena),
                    ),
                  ),
                  const SizedBox(width: 12),
                  buildBadge(rightSeat),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: buildBadge(leftSeat, compact: true)),
                const SizedBox(width: 4),
                Expanded(child: buildBadge(topSeat, compact: true)),
                const SizedBox(width: 4),
                Expanded(child: buildBadge(rightSeat, compact: true)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Center(child: SingleChildScrollView(child: centerArena)),
          ),
        ],
      ),
    );
  }

  String _displayNameForSeat(int seat, MatchStateModel state, int humanPos) {
    final mapped = state.playerNames[TafaronSeat.nameOf(seat)]?.trim();
    if (mapped != null && mapped.isNotEmpty) {
      return mapped;
    }
    if (seat == humanPos && widget.humanPlayerName.trim().isNotEmpty) {
      return widget.humanPlayerName.trim();
    }
    for (final rank in state.rankings) {
      if (rank.position == seat && rank.playerName.trim().isNotEmpty) {
        return rank.playerName.trim();
      }
    }
    for (final evt in widget.controller.recentBotEvents) {
      if (evt.position == seat && evt.playerName.trim().isNotEmpty) {
        return evt.playerName.trim();
      }
    }
    return TafaronSeat.nameOf(seat);
  }

  int _cardCountForSeat(int seat, MatchStateModel state, int humanPos) {
    if (seat == humanPos) {
      return state.humanHand.length;
    }
    return state.opponentCardCountForSeat(seat) ?? 0;
  }

  String? _statusTextForSeat(int seat, MatchStateModel state) {
    final finishers = state.reussiteBoard?.finishers ?? const <int>[];
    final finishIdx = finishers.indexOf(seat);
    if (finishIdx == 0) return '1st Out (+200)';
    if (finishIdx == 1) return '2nd Out (+120)';

    for (final evt in widget.controller.recentBotEvents.reversed) {
      if (evt.position == seat) {
        if (evt.isPass) return 'Passed';
        if (evt.action == 'contract_selected' && evt.contract != null) {
          return 'Chose ${ContractMapper.toDisplayName(evt.contract!)}';
        }
        break;
      }
    }
    return null;
  }

  void _openRules(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RulesScreen(controller: widget.controller),
      ),
    );
  }

  void _openStats(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StatsHistoryScreen(controller: widget.controller),
      ),
    );
  }

  Future<void> _confirmLeave(
    BuildContext context,
    MatchStateModel state,
  ) async {
    if (state.isMatchFinished) {
      await widget.controller.leaveMatch();
      return;
    }
    final shouldLeave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Leave Match?'),
        content: const Text(
          'Leaving returns to the lobby and disconnects from the current table.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Stay'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    if (shouldLeave == true) {
      await widget.controller.leaveMatch();
    }
  }
}

class _TopHudBar extends StatelessWidget {
  const _TopHudBar({
    required this.controller,
    required this.state,
    required this.onOpenRules,
    required this.onRequestLeave,
  });

  final MatchController controller;
  final MatchStateModel state;
  final VoidCallback onOpenRules;
  final VoidCallback onRequestLeave;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = TafaronColors.of(context);
    final activeContract = state.activeContract;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest.withValues(alpha: 0.72),
        border: Border(
          bottom: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _HudPill(
                icon: Icons.layers_outlined,
                label:
                    'Deal ${state.currentDeal}/${state.totalDeals} · Series ${state.currentSeries}',
              ),
              if (activeContract != null)
                Tooltip(
                  message: activeContract.description,
                  child: _HudPill(
                    icon: Icons.style_rounded,
                    label:
                        '${activeContract.name} (${activeContract.totalDealPoints > 0 ? '+${activeContract.totalDealPoints}' : activeContract.totalDealPoints})',
                    accentColor: palette.brassGold,
                  ),
                )
              else
                _HudPill(
                  icon: Icons.hourglass_top_rounded,
                  label: 'Waiting Contract',
                  accentColor: palette.brassGold,
                ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _WsStatusChip(
                connected: controller.wsConnected,
                onReconnect: controller.wsConnected
                    ? null
                    : () => controller.reconnectWebSocket(),
              ),
              IconButton(
                key: const Key('table_rules_button'),
                onPressed: onOpenRules,
                tooltip: 'Rules',
                icon: const Icon(Icons.menu_book_rounded, size: 20),
              ),
              IconButton(
                key: const Key('leave_match_button'),
                onPressed: onRequestLeave,
                tooltip: 'Leave Match',
                icon: const Icon(Icons.exit_to_app_rounded, size: 20),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HudPill extends StatelessWidget {
  const _HudPill({required this.icon, required this.label, this.accentColor});

  final IconData icon;
  final String label;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: (accentColor ?? theme.colorScheme.outlineVariant).withValues(
            alpha: accentColor != null ? 0.65 : 1.0,
          ),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 14,
            color: accentColor ?? theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class _WsStatusChip extends StatelessWidget {
  const _WsStatusChip({required this.connected, this.onReconnect});

  final bool connected;
  final VoidCallback? onReconnect;

  @override
  Widget build(BuildContext context) {
    final palette = TafaronColors.of(context);
    final color = connected ? palette.positiveScore : palette.brassBright;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: color.withValues(alpha: 0.45)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 5),
              Text(
                connected ? 'Live' : 'REST',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
        ),
        if (!connected && onReconnect != null)
          IconButton(
            key: const Key('ws_reconnect_button'),
            onPressed: onReconnect,
            tooltip: 'Reconnect WebSocket',
            icon: const Icon(Icons.sync_rounded, size: 19),
          ),
      ],
    );
  }
}

class _TableErrorBanner extends StatelessWidget {
  const _TableErrorBanner({required this.message, required this.onDismiss});

  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      key: const Key('table_error_banner'),
      color: theme.colorScheme.errorContainer,
      elevation: 6,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: theme.colorScheme.error.withValues(alpha: 0.7),
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.warning_amber_rounded,
              size: 18,
              color: theme.colorScheme.onErrorContainer,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onErrorContainer,
                ),
              ),
            ),
            IconButton(
              key: const Key('dismiss_error_button'),
              onPressed: onDismiss,
              visualDensity: VisualDensity.compact,
              tooltip: 'Dismiss error',
              icon: Icon(
                Icons.close_rounded,
                size: 18,
                color: theme.colorScheme.onErrorContainer,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BotEventsStrip extends StatelessWidget {
  const _BotEventsStrip({required this.events});

  final List<BotEventModel> events;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = TafaronColors.of(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest.withValues(alpha: 0.45),
        border: Border(
          bottom: BorderSide(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            Icon(Icons.smart_toy_outlined, size: 14, color: palette.brassGold),
            const SizedBox(width: 6),
            for (final evt in events)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Tooltip(
                  message: evt.commentary ?? '',
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainer,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: theme.colorScheme.outlineVariant,
                      ),
                    ),
                    child: Text(
                      _formatEvent(evt),
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _formatEvent(BotEventModel evt) {
    final who = evt.playerName.isNotEmpty ? evt.playerName : evt.seatName;
    if (evt.isPass) {
      return '$who: Pass';
    }
    if (evt.isCardPlayed && evt.card != null) {
      return '$who: ${evt.card!.effectiveShort}';
    }
    if (evt.contract != null) {
      return '$who: ${ContractMapper.toDisplayName(evt.contract!)}';
    }
    return '$who: ${evt.action}';
  }
}

class _CenterArena extends StatelessWidget {
  const _CenterArena({
    required this.controller,
    required this.state,
    required this.order,
    required this.isCompact,
    required this.nameOfSeat,
    required this.slotKeys,
    required this.reussiteSlotKeys,
    required this.isInteractionLocked,
    required this.onPlayCard,
    this.displayedTrick,
    this.collectingWinnerSeat,
    this.collectingPenaltyBanner,
    this.displayedReussiteBoard,
    this.highlightedReussiteCard,
    this.reussiteActionLabel,
  });

  final MatchController controller;
  final MatchStateModel state;
  final List<int> order;
  final bool isCompact;
  final String Function(int seat) nameOfSeat;
  final Map<int, GlobalKey> slotKeys;
  final Map<String, GlobalKey> reussiteSlotKeys;
  final bool isInteractionLocked;
  final void Function(CardModel card) onPlayCard;
  final List<TrickCardModel>? displayedTrick;
  final int? collectingWinnerSeat;
  final String? collectingPenaltyBanner;
  final ReussiteBoardModel? displayedReussiteBoard;
  final String? highlightedReussiteCard;
  final String? reussiteActionLabel;

  @override
  Widget build(BuildContext context) {
    final Widget phaseChild;
    if (controller.canHumanSelectContract) {
      phaseChild = _ContractPickerPanel(
        key: const ValueKey<String>('phase_picker'),
        controller: controller,
        state: state,
        isCompact: isCompact,
      );
    } else if (state.isWaitingContract) {
      phaseChild = _StatusCard(
        key: const ValueKey<String>('phase_waiting'),
        icon: Icons.hourglass_bottom_rounded,
        title: 'Selecting Contract',
        subtitle:
            '${nameOfSeat(state.announcer)} is choosing from ${state.unplayedContracts.length} remaining contracts.',
      );
    } else if (controller.isReussite) {
      phaseChild = _ReussiteArena(
        key: const ValueKey<String>('phase_reussite'),
        controller: controller,
        state: state,
        isCompact: isCompact,
        nameOfSeat: nameOfSeat,
        slotKeys: reussiteSlotKeys,
        displayedBoard: displayedReussiteBoard,
        highlightedShortCard: highlightedReussiteCard,
        actionLabel: reussiteActionLabel,
        isInteractionLocked: isInteractionLocked,
        onPlayCard: onPlayCard,
      );
    } else {
      phaseChild = _TrickArena(
        key: const ValueKey<String>('phase_trick'),
        controller: controller,
        state: state,
        order: order,
        isCompact: isCompact,
        nameOfSeat: nameOfSeat,
        slotKeys: slotKeys,
        displayedTrick: displayedTrick,
        collectingWinnerSeat: collectingWinnerSeat,
        collectingPenaltyBanner: collectingPenaltyBanner,
      );
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (currentChild, previousChildren) {
        return currentChild ?? const SizedBox.shrink();
      },
      child: phaseChild,
    );
  }
}

class _ContractPickerPanel extends StatelessWidget {
  const _ContractPickerPanel({
    super.key,
    required this.controller,
    required this.state,
    required this.isCompact,
  });

  final MatchController controller;
  final MatchStateModel state;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = TafaronColors.of(context);
    final contracts = state.unplayedContractTypes;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: Card(
        elevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: palette.brassGold, width: 1.5),
        ),
        child: Padding(
          padding: EdgeInsets.all(isCompact ? 12 : 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.workspace_premium_rounded,
                    color: palette.brassBright,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Your Announce · Choose a Contract',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Inspect your hand below before selecting an unplayed contract.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final useTwoCols = !isCompact && constraints.maxWidth >= 360;
                  final itemWidth = useTwoCols
                      ? (constraints.maxWidth - 8) / 2
                      : constraints.maxWidth;
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final contract in contracts)
                        SizedBox(
                          width: itemWidth,
                          child: _ContractChoiceButton(
                            contract: contract,
                            rule: _findRule(contract),
                            enabled: !controller.isBusy,
                            onTap: () =>
                                controller.selectContract(contract.slug),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  ContractRuleModel? _findRule(TafaronContract contract) {
    final rules = controller.rules?.contracts;
    if (rules == null) return null;
    for (final rule in rules) {
      if (rule.slug == contract.slug || rule.id == contract.id) {
        return rule;
      }
    }
    return null;
  }
}

class _ContractChoiceButton extends StatelessWidget {
  const _ContractChoiceButton({
    required this.contract,
    required this.rule,
    required this.enabled,
    required this.onTap,
  });

  final TafaronContract contract;
  final ContractRuleModel? rule;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = TafaronColors.of(context);
    final points = contract.totalPoints;
    final ptsLabel = points > 0 ? '+$points' : '$points';
    final ptsColor = points >= 0
        ? palette.positiveScore
        : palette.negativeScore;

    return InkWell(
      key: Key('contract_option_${contract.slug}'),
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: palette.brassGold.withValues(alpha: 0.45)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    contract.displayName,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: ptsColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    ptsLabel,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: ptsColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              rule?.description ?? _fallbackDescription(contract),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _fallbackDescription(TafaronContract c) {
    return switch (c) {
      TafaronContract.roiDeCoeur => 'Avoid the King of Hearts (-40). Deal ends immediately when R♥ is taken.',
      TafaronContract.lesPlis => 'Avoid winning tricks (-5 pts per trick).',
      TafaronContract.lesDames => 'Avoid taking Queens (-10 pts per Queen).',
      TafaronContract.lesCoeurs => 'Avoid taking Hearts (-5 pts per Heart).',
      TafaronContract.reussite =>
        'Domino ladders 7–A. 1st +200, 2nd +120. Ace gives replay.',
      TafaronContract.salade =>
        'All negative contracts combined (-160 total penalty).',
    };
  }
}

class _ReussiteArena extends StatelessWidget {
  const _ReussiteArena({
    super.key,
    required this.controller,
    required this.state,
    required this.isCompact,
    required this.nameOfSeat,
    required this.slotKeys,
    required this.isInteractionLocked,
    required this.onPlayCard,
    this.displayedBoard,
    this.highlightedShortCard,
    this.actionLabel,
  });

  final MatchController controller;
  final MatchStateModel state;
  final bool isCompact;
  final String Function(int seat) nameOfSeat;
  final Map<String, GlobalKey> slotKeys;
  final bool isInteractionLocked;
  final void Function(CardModel card) onPlayCard;
  final ReussiteBoardModel? displayedBoard;
  final String? highlightedShortCard;
  final String? actionLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = TafaronColors.of(context);
    final board = displayedBoard ?? state.reussiteBoard;
    for (final suit in TafaronSuit.orderedSuits) {
      for (var rank = 1; rank <= 8; rank++) {
        slotKeys.putIfAbsent('${suit}_$rank', GlobalKey.new);
      }
    }
    final lanes = board == null
        ? const <ReussiteSuitLaneData>[]
        : [
            for (final seq in board.suits)
              ReussiteSuitLaneData(
                suit: seq.suit,
                isOpen: seq.isOpen,
                lowRank: seq.lowRank,
                highRank: seq.highRank,
              ),
          ];
    final finishers = board == null
        ? const <String>[]
        : [for (final pos in board.finishers) nameOfSeat(pos)];

    final playableShorts =
        state.isHumanTurn && !state.mustPass && !isInteractionLocked
        ? <String>{for (final card in state.legalPlays) card.effectiveShort}
        : const <String>{};

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ReussiteBoardView(
            isOpened: board?.isOpened ?? false,
            baseRank: board?.baseRank ?? 0,
            suits: lanes,
            finisherLabels: finishers,
            playableShortCards: playableShorts,
            highlightedShortCard: highlightedShortCard,
            slotKeys: slotKeys,
            isCompact: isCompact,
            onSlotTap:
                (state.isHumanTurn &&
                    !state.mustPass &&
                    !controller.isBusy &&
                    !isInteractionLocked)
                ? (suit, rank) {
                    for (final card in state.legalPlays) {
                      if (TafaronSuit.canonical(card.suit) ==
                              TafaronSuit.canonical(suit) &&
                          card.rank == rank) {
                        onPlayCard(card);
                        break;
                      }
                    }
                  }
                : null,
          ),
          const SizedBox(height: 10),
          if (actionLabel != null)
            Text(
              actionLabel!,
              style: theme.textTheme.labelLarge?.copyWith(
                color: palette.brassBright,
                fontWeight: FontWeight.w700,
              ),
            )
          else if (state.isHumanTurn && state.mustPass && !isInteractionLocked)
            FilledButton.icon(
              key: const Key('reussite_pass_button'),
              onPressed: controller.isBusy ? null : controller.passReussite,
              icon: const Icon(Icons.skip_next_rounded),
              label: const Text('Pass Turn'),
            )
          else
            Text(
              state.isHumanTurn
                  ? 'Your turn — play a matching domino card'
                  : 'Waiting for ${nameOfSeat(state.currentTurn)}...',
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

class _TrickArena extends StatelessWidget {
  const _TrickArena({
    super.key,
    required this.controller,
    required this.state,
    required this.order,
    required this.isCompact,
    required this.nameOfSeat,
    required this.slotKeys,
    this.displayedTrick,
    this.collectingWinnerSeat,
    this.collectingPenaltyBanner,
  });

  final MatchController controller;
  final MatchStateModel state;
  final List<int> order;
  final bool isCompact;
  final String Function(int seat) nameOfSeat;
  final Map<int, GlobalKey> slotKeys;
  final List<TrickCardModel>? displayedTrick;
  final int? collectingWinnerSeat;
  final String? collectingPenaltyBanner;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = TafaronColors.of(context);

    final isChoreographing = displayedTrick != null;
    final showingLastTrick =
        !isChoreographing &&
        state.currentTrick.isEmpty &&
        controller.lastCompletedTrick.isNotEmpty;
    final trickCards = isChoreographing
        ? displayedTrick!
        : (showingLastTrick
              ? controller.lastCompletedTrick
              : state.currentTrick);

    TrickCardModel? cardForSeat(int seat) {
      for (final entry in trickCards) {
        if (entry.position == seat) return entry;
      }
      return null;
    }

    Widget buildSlot(int seat) {
      return KeyedSubtree(
        key: slotKeys[seat],
        child: _TrickCardSlot(
          seatName: nameOfSeat(seat),
          trickCard: cardForSeat(seat),
          isCompact: isCompact,
          isMuted: showingLastTrick,
          isWinner: collectingWinnerSeat == seat,
        ),
      );
    }

    final bottomSlot = buildSlot(order[0]);
    final rightSlot = buildSlot(order[1]);
    final topSlot = buildSlot(order[2]);
    final leftSlot = buildSlot(order[3]);

    final lastWinner =
        collectingWinnerSeat ?? controller.lastCompletedTrickWinner;
    final showBanner = showingLastTrick || collectingWinnerSeat != null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          child: showBanner
              ? Container(
                  key: ValueKey<String>(
                    'trick_banner_${collectingWinnerSeat ?? -1}_${lastWinner ?? -1}',
                  ),
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: palette.brassGold.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: palette.brassGold.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Text(
                    collectingPenaltyBanner ??
                        (collectingWinnerSeat != null
                            ? 'Trick Won by ${nameOfSeat(collectingWinnerSeat!)}'
                            : (lastWinner != null
                                  ? 'Last Trick · Won by ${nameOfSeat(lastWinner)}'
                                  : 'Last Completed Trick')),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: palette.brassBright,
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
        topSlot,
        SizedBox(height: isCompact ? 6 : 10),
        Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            leftSlot,
            SizedBox(width: isCompact ? 28 : 56),
            rightSlot,
          ],
        ),
        SizedBox(height: isCompact ? 6 : 10),
        bottomSlot,
        const SizedBox(height: 10),
        if (state.isPlayingDeal && !isChoreographing)
          Text(
            state.isHumanTurn
                ? 'Your turn — tap a highlighted card'
                : 'Turn: ${nameOfSeat(state.currentTurn)}',
            style: theme.textTheme.labelLarge?.copyWith(
              color: state.isHumanTurn
                  ? palette.brassBright
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

class _TrickCardSlot extends StatelessWidget {
  const _TrickCardSlot({
    required this.seatName,
    required this.trickCard,
    required this.isCompact,
    required this.isMuted,
    this.isWinner = false,
  });

  final String seatName;
  final TrickCardModel? trickCard;
  final bool isCompact;
  final bool isMuted;
  final bool isWinner;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final w = isCompact ? 50.0 : 62.0;
    final h = isCompact ? 72.0 : 90.0;

    if (trickCard != null) {
      return AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: isMuted ? 0.78 : 1.0,
        child: PlayingCardWidget(
          suit: trickCard!.card.suit,
          rank: trickCard!.card.rank,
          rankName: trickCard!.card.effectiveRankName,
          shortLabel: trickCard!.card.effectiveShort,
          isCompact: isCompact,
          isSelected: isWinner,
          width: w,
          height: h,
        ),
      );
    }

    return Container(
      width: w,
      height: h,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(isCompact ? 8 : 11),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Text(
        seatName.isNotEmpty ? seatName[0].toUpperCase() : '·',
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.45),
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = TafaronColors.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 32, color: palette.brassGold),
            const SizedBox(height: 10),
            Text(title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HumanHandTray extends StatelessWidget {
  const _HumanHandTray({
    required this.controller,
    required this.state,
    required this.humanPos,
    required this.humanName,
    required this.handCardWrapKeys,
    required this.isInteractionLocked,
    required this.onPlayCard,
    this.seatBadgeKey,
    this.capturedBadges = const <String>[],
  });

  final MatchController controller;
  final MatchStateModel state;
  final int humanPos;
  final String humanName;
  final GlobalKey? seatBadgeKey;
  final Map<String, GlobalKey> handCardWrapKeys;
  final bool isInteractionLocked;
  final void Function(CardModel card) onPlayCard;
  final List<String> capturedBadges;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sortedHand = List<CardModel>.from(state.humanHand)
      ..sort((a, b) {
        final suitOrderA = TafaronSuit.orderedSuits.indexOf(
          TafaronSuit.canonical(a.suit),
        );
        final suitOrderB = TafaronSuit.orderedSuits.indexOf(
          TafaronSuit.canonical(b.suit),
        );
        if (suitOrderA != suitOrderB) {
          return suitOrderA.compareTo(suitOrderB);
        }
        return a.rank.compareTo(b.rank);
      });

    final isActivePlayTurn =
        state.isPlayingDeal &&
        state.isHumanTurn &&
        !state.mustPass &&
        !isInteractionLocked &&
        !controller.isBusy;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest.withValues(alpha: 0.65),
        border: Border(
          top: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompactCards = constraints.maxWidth < 600;
          final cardW = isCompactCards ? 52.0 : 68.0;
          final cardH = isCompactCards ? 76.0 : 98.0;
          final usableW = constraints.maxWidth - 4.0;
          final idealGap = isCompactCards ? 4.0 : 8.0;
          final n = sortedHand.length;
          final stepX = n <= 1
              ? 0.0
              : math
                    .min(cardW + idealGap, (usableW - cardW) / (n - 1))
                    .clamp(28.0, cardW + idealGap);
          final handW = n <= 1 ? cardW : (n - 1) * stepX + cardW;
          const topClearance = 20.0;
          const bottomClearance = 8.0;

          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  KeyedSubtree(
                    key: seatBadgeKey,
                    child: SeatBadgeWidget(
                      key: Key('seat_badge_$humanPos'),
                      playerName: humanName,
                      seatLabel: TafaronSeat.nameOf(humanPos),
                      cardCount: state.humanHand.length,
                      isAnnouncer: state.announcer == humanPos,
                      isCurrentTurn:
                          !isInteractionLocked &&
                          (state.isPlayingDeal || state.isWaitingContract) &&
                          state.currentTurn == humanPos,
                      isHuman: true,
                      score: state.scoreForSeat(humanPos),
                      isCompact: true,
                      lastDelta: controller
                          .currentDealScoreDelta?[TafaronSeat.nameOf(humanPos)],
                      capturedBadges: capturedBadges,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (sortedHand.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    'No cards in hand',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              else
                Center(
                  child: SizedBox(
                    width: handW,
                    height: cardH + topClearance + bottomClearance,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        for (var i = 0; i < sortedHand.length; i++)
                          AnimatedPositioned(
                            key: ValueKey(
                              'pos_${sortedHand[i].effectiveShort}',
                            ),
                            left: i * stepX,
                            top: topClearance,
                            duration: const Duration(milliseconds: 170),
                            curve: Curves.easeOutCubic,
                            child: _buildHandCard(
                              card: sortedHand[i],
                              isActivePlayTurn: isActivePlayTurn,
                              isCompactCards: isCompactCards,
                              cardWidth: cardW,
                              cardHeight: cardH,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildHandCard({
    required CardModel card,
    required bool isActivePlayTurn,
    required bool isCompactCards,
    required double cardWidth,
    required double cardHeight,
  }) {
    final isLegal = isActivePlayTurn && state.isCardLegal(card);
    final isDimmed = isActivePlayTurn && !isLegal;
    final wrapKey = handCardWrapKeys.putIfAbsent(
      card.effectiveShort,
      GlobalKey.new,
    );

    return KeyedSubtree(
      key: wrapKey,
      child: PlayingCardWidget(
        key: Key('hand_card_${card.effectiveShort}'),
        suit: card.suit,
        rank: card.rank,
        rankName: card.effectiveRankName,
        shortLabel: card.effectiveShort,
        isPlayable: isLegal,
        isDimmed: isDimmed,
        isCompact: isCompactCards,
        width: cardWidth,
        height: cardHeight,
        onTap: (isLegal && !controller.isBusy && !isInteractionLocked)
            ? () => onPlayCard(card)
            : null,
      ),
    );
  }
}

class _ContractAnnouncementBanner extends StatelessWidget {
  const _ContractAnnouncementBanner({
    super.key,
    required this.info,
    required this.announcerName,
    required this.isHumanAnnouncer,
    required this.onTap,
  });

  final _ContractAnnouncementInfo info;
  final String announcerName;
  final bool isHumanAnnouncer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = TafaronColors.of(context);
    final pts = info.contract.totalDealPoints;
    final ptsLabel = pts > 0 ? '+$pts pts' : '$pts pts';
    final ptsColor = pts >= 0 ? palette.positiveScore : palette.negativeScore;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: ColoredBox(
        color: Colors.black.withValues(alpha: 0.36),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Card(
                key: const Key('contract_announcement_banner'),
                elevation: 12,
                margin: EdgeInsets.zero,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(color: palette.brassGold, width: 1.8),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 18,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.workspace_premium_rounded,
                            size: 20,
                            color: palette.brassBright,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              isHumanAnnouncer
                                  ? 'You announce'
                                  : '$announcerName announces',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: palette.brassBright,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        info.contract.name,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: ptsColor.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: ptsColor.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Text(
                          ptsLabel,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: ptsColor,
                          ),
                        ),
                      ),
                      if (info.contract.description.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          info.contract.description,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DealFinishedOverlay extends StatelessWidget {
  const _DealFinishedOverlay({
    super.key,
    required this.controller,
    required this.state,
    required this.humanPos,
    required this.nameOfSeat,
  });

  final MatchController controller;
  final MatchStateModel state;
  final int humanPos;
  final String Function(int seat) nameOfSeat;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = TafaronColors.of(context);
    final deltas = controller.currentDealScoreDelta ?? const <String, int>{};
    final isLastDeal = state.currentDeal >= state.totalDeals;

    return ColoredBox(
      color: Colors.black.withValues(alpha: 0.65),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Card(
              key: const Key('deal_finished_overlay'),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: palette.brassGold, width: 1.6),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Deal ${state.currentDeal} of ${state.totalDeals} Complete',
                      style: theme.textTheme.titleLarge,
                      textAlign: TextAlign.center,
                    ),
                    if (state.activeContract != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        state.activeContract!.name,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: palette.brassBright,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    const SizedBox(height: 16),
                    const Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: Text(
                            'Player',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(
                            'Deal',
                            textAlign: TextAlign.right,
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(
                            'Total',
                            textAlign: TextAlign.right,
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 16),
                    for (var pos = 0; pos < 4; pos++)
                      _DealScoreRow(
                        label: pos == humanPos
                            ? '${nameOfSeat(pos)} (You)'
                            : nameOfSeat(pos),
                        dealDelta: deltas[TafaronSeat.nameOf(pos)] ?? 0,
                        cumulative: state.scoreForSeat(pos),
                        highlight: pos == humanPos,
                      ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      key: const Key('next_deal_button'),
                      onPressed: controller.isBusy ? null : controller.nextDeal,
                      icon: Icon(
                        isLastDeal
                            ? Icons.emoji_events_rounded
                            : Icons.arrow_forward_rounded,
                      ),
                      label: Text(isLastDeal ? 'Finish Match' : 'Next Deal'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DealScoreRow extends StatelessWidget {
  const _DealScoreRow({
    required this.label,
    required this.dealDelta,
    required this.cumulative,
    required this.highlight,
  });

  final String label;
  final int dealDelta;
  final int cumulative;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final palette = TafaronColors.of(context);
    final deltaStr = dealDelta > 0 ? '+$dealDelta' : '$dealDelta';
    final totalStr = cumulative > 0 ? '+$cumulative' : '$cumulative';
    final deltaColor = dealDelta > 0
        ? palette.positiveScore
        : dealDelta < 0
        ? palette.negativeScore
        : palette.neutralScore;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: highlight ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              deltaStr,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: deltaColor,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              totalStr,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MatchFinishedOverlay extends StatelessWidget {
  const _MatchFinishedOverlay({
    super.key,
    required this.controller,
    required this.state,
    required this.humanPos,
    required this.onPlayAgain,
    required this.onOpenStats,
  });

  final MatchController controller;
  final MatchStateModel state;
  final int humanPos;
  final Future<void> Function()? onPlayAgain;
  final VoidCallback onOpenStats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = TafaronColors.of(context);
    final winner = state.winner;

    return ColoredBox(
      color: Colors.black.withValues(alpha: 0.72),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Card(
              key: const Key('match_finished_overlay'),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: palette.brassGold, width: 1.8),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(
                      Icons.emoji_events_rounded,
                      size: 42,
                      color: palette.brassBright,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      winner != null
                          ? '${winner.playerName} Wins!'
                          : 'Match Complete',
                      style: theme.textTheme.headlineSmall,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${state.mode} · Final Standings',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    for (final entry in state.rankings)
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: entry.isWinner
                              ? palette.brassGold.withValues(alpha: 0.14)
                              : theme.colorScheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: entry.isWinner
                                ? palette.brassGold
                                : theme.colorScheme.outlineVariant,
                          ),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 14,
                              backgroundColor: entry.isWinner
                                  ? palette.brassGold
                                  : theme.colorScheme.surfaceContainerHighest,
                              child: Text(
                                '#${entry.rank}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: entry.isWinner
                                      ? TafaronPalette.suitObsidian
                                      : theme.colorScheme.onSurface,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                '${entry.playerName} · ${entry.seatName}'
                                '${entry.position == humanPos ? ' (You)' : ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight:
                                      entry.position == humanPos ||
                                          entry.isWinner
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              entry.score > 0
                                  ? '+${entry.score}'
                                  : '${entry.score}',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                                color: entry.score >= 0
                                    ? palette.positiveScore
                                    : palette.negativeScore,
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 12),
                    if (onPlayAgain != null) ...[
                      FilledButton.icon(
                        key: const Key('play_again_button'),
                        onPressed: controller.isBusy ? null : onPlayAgain,
                        icon: const Icon(Icons.replay_rounded),
                        label: const Text('Play Again'),
                      ),
                      const SizedBox(height: 8),
                    ],
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final buttonStyle = OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                        );
                        final statsButton = OutlinedButton.icon(
                          key: const Key('match_finished_stats_button'),
                          style: buttonStyle,
                          onPressed: onOpenStats,
                          icon: const Icon(Icons.bar_chart_rounded),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'Stats & History',
                              maxLines: 1,
                              softWrap: false,
                            ),
                          ),
                        );
                        final backButton = OutlinedButton.icon(
                          key: const Key('back_to_lobby_button'),
                          style: buttonStyle,
                          onPressed: controller.leaveMatch,
                          icon: const Icon(Icons.home_outlined),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'Back to Lobby',
                              maxLines: 1,
                              softWrap: false,
                            ),
                          ),
                        );

                        if (constraints.maxWidth < 320) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              statsButton,
                              const SizedBox(height: 8),
                              backButton,
                            ],
                          );
                        }
                        return Row(
                          children: [
                            Expanded(child: statsButton),
                            const SizedBox(width: 8),
                            Expanded(child: backButton),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
