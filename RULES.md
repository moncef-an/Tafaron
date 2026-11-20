# Tafaron : Game Rules & Engine Specification (Source of Truth)

> **MANDATORY SOURCE OF TRUTH**: This document is the definitive specification for all game mechanics, card rules, contract logic, scoring, and engine invariants in **Tafaron** (Barbu variant).
> 
> Whenever implementing, modifying, or testing any domain logic, game state, or scoring formulas, **ALWAYS refer back to this file**. The code must strictly comply with this specification.

---

## 1. General Rules & Deck Setup

| Element | Specification |
|---|---|
| **Players** | Exactly 4 players seated North, East, South, West (positions 0, 1, 2, 3) |
| **Deck** | Exactly 32 cards: 7, 8, 9, 10, Valet, Dame, Roi, As in 4 suits |
| **Suits** | Trèfle (0), Cœur (1), Carreau (2), Pique (3) |
| **Rank Order (Low → High)** | `Sept (1) < Huit (2) < Neuf (3) < Dix (4) < Valet (5) < Dame (6) < Roi (7) < As (8)` |
| **Cards per Player** | Exactly 8 cards per deal (4 × 8 = 32 cards) |
| **Turn Direction** | Counter-clockwise: seat order is `(i + 1) % 4` (North → East → South → West) |
| **Trumps (Atout)** | None (Aucun) |
| **Trick-Taking Rule** | **Must follow suit** (obligation de suivre la couleur). If void in the led suit, play any card (*jeu libre*) |
| **Trick Winner** | The player who played the highest rank of the led suit |
| **First Lead of a Deal** | The announcer of the contract leads the first trick (or opening card in Réussite) |

---

## 2. Match Setup: Shuffler & First Announcer Determination

1. At the very start of a match, an initial setup deal distributes 8 cards to each of the 4 players from a shuffled 32-card deck.
2. The player dealt the **King of Hearts (`Roi de cœur`)** is designated as the **shuffler (*mélangeur*)**.
3. The shuffler is the **last announcer** of the match (4th series).
4. The **first announcer** is the player immediately following the shuffler in counter-clockwise order: `NextPosition(shuffler)`.
5. Announcer rotation order:
   - 1st Announcer: `NextPosition(shuffler)`
   - 2nd Announcer: `NextPosition(1st Announcer)`
   - 3rd Announcer: `NextPosition(2nd Announcer)`
   - 4th Announcer: `shuffler`
6. Once the first announcer is determined, the deck is reshuffled and a fresh deal of 8 cards each is dealt for the first contract.

---

## 3. Match Progression & Series Lifecycle

- **Series structure**: The match consists of 4 announcer series. Each announcer plays **all 6 contracts consecutively** in their series before passing the announcement to the next player.
- **Contract selection**: For each deal in their series, the announcer selects any contract they have **not yet played** in that series.
- **Match duration**: Exactly **4 announcers × 6 contracts = 24 deals**.
- **Deal cycle**:
  1. Shuffle and deal 8 cards to each player (4 × 8 = 32).
  2. Active announcer selects an unplayed contract.
  3. Play the deal according to the chosen contract rules.
  4. Compute and add deal scores to player totals.
  5. Check deal & series invariants (series total score sum = `0`).
- **End of Match**: After all 24 deals are completed, players are ranked by cumulative score in descending order. Ties are accepted (no tie-breaker).

---

## 4. The 6 Contracts Specifications

| Contract | Enum / ID | Deal Score Formula | Total Deal Points |
|---|---|---|---|
| **Roi de cœur** | `RoiDeCoeur` (1) | -40 for taking the King of Hearts, 0 for others | **-40** |
| **Les plis** | `LesPlis` (2) | -5 per trick taken (8 tricks × -5) | **-40** |
| **Les dames** | `LesDames` (3) | -10 per Queen taken (4 queens × -10) | **-40** |
| **Les cœurs** | `LesCoeurs` (4) | -5 per Heart taken (8 hearts × -5) | **-40** |
| **Réussite** | `Reussite` (5) | +200 (1st out), +120 (2nd out), 0 (3rd & 4th) | **+320** |
| **Salade** | `Salade` (6) | Cumulative sum of the 4 negative contracts | **-160** |

---

### 4.1 Roi de cœur (King of Hearts)
- **Objective**: Avoid taking the King of Hearts (`Roi de cœur` / `R♥`).
- **Scoring**: The player who takes the trick containing `R♥` receives **-40 points**. All other players receive **0 points**. Deal total: **-40**.
- **Heart Lead Restriction**: A player **cannot lead a trick with a Heart** (`Cœur`) unless their hand contains **only Hearts**.
- **Following Suit**: If a Heart is led, any player holding Hearts must follow suit. If a player holds `R♥` as their only Heart, they are required to play it.
- **Void Play**: If a player has no cards in the led suit, they may slough any card, including `R♥`.

### 4.2 Les plis (Tricks)
- **Objective**: Avoid taking tricks.
- **Scoring**: Each trick taken awards **-5 points**. 8 tricks total = **-40 points**.
- **Lead Restriction**: None. The leader may open with any suit (including Hearts).

### 4.3 Les dames (Queens)
- **Objective**: Avoid taking Queens (`Dames`).
- **Scoring**: Each Queen taken awards **-10 points**. 4 Queens total (`D♠, D♥, D♦, D♣`) = **-40 points**.
- **Lead Restriction**: None. The leader may open with any suit.

### 4.4 Les cœurs (Hearts)
- **Objective**: Avoid taking Heart cards.
- **Scoring**: Each Heart taken awards **-5 points**. 8 Hearts total = **-40 points**. The `R♥` is scored as a normal Heart (-5 pts).
- **Heart Lead Restriction**: A player **cannot lead a trick with a Heart** unless their hand contains **only Hearts**.

### 4.5 Réussite (Domino / Fan Tan)
- **Objective**: Shed all cards in hand as quickly as possible. This contract does not use tricks or trick-taking rules.
- **Scoring**:
  - 1st player to shed all cards: **+200 points**
  - 2nd player to shed all cards: **+120 points**
  - 3rd and 4th players: **0 points**
  - Deal total: **+320 points**
- **Opening Card**:
  - The announcer plays the opening card.
  - The opening card may be **any card EXCEPT an As (8) or a Sept (1)**. Opening with an Ace or a 7 is strictly forbidden and rejected.
  - The rank of this opening card establishes the **base rank** for all 4 suits.
- **Playable Cards**:
  1. **New Suit Base**: Any card matching the base rank in a suit not yet on the table.
  2. **Sequence Extension**: Any card directly adjacent (+1 upward towards As, or -1 downward towards Sept) to an existing sequence of the same suit.
- **Turn Sequence & Rules**:
  - Turn advances counter-clockwise starting from the announcer.
  - **Mandatory Play**: If a player holds at least one legally playable card, they **must play**. Passing voluntarily is forbidden.
  - **Pass**: If a player has no legally playable cards, they pass their turn.
  - **Ace Replay Rule**: Playing an **As (Ace)** immediately awards that player a **consecutive bonus turn**. If they have no valid card to play on the bonus turn, they pass.
  - **Finishing & Termination**:
    - When a player plays their last card, they have finished and exit the active turn rotation.
    - The deal **ends immediately when the 2nd player finishes** their hand. The remaining two players are assigned 3rd/4th rank (0 points each).

### 4.6 Salade (The Salad / Compote)
- **Objective**: Avoid all penalty elements simultaneously.
- **Scoring**: Combines all four negative contracts scored on the same deal:
  - Tricks: -5 each (8 tricks = -40 pts)
  - Queens: -10 each (4 Queens = -40 pts)
  - Hearts: -5 each (8 Hearts = -40 pts)
  - King of Hearts: -40 pts
- **King of Hearts in Salade**: The player taking `R♥` takes **-45 points** from that single card (-40 for King of Hearts + -5 for Heart).
- **Total Deal Points**: **-160 points**.
- **Heart Lead Restriction**: Same as Roi de cœur and Les cœurs—cannot lead Hearts unless holding only Hearts.

---

## 5. Trick-Taking & Turn Resolution Rules

1. **Lead**: The announcer leads the first trick of the deal. Each subsequent trick is led by the winner of the previous trick.
2. **Follow Suit**: Players must follow the suit of the lead card if able.
3. **Sloughing (Jeu libre)**: If unable to follow suit, a player may discard any card from their hand.
4. **Resolution**: The trick is won by the highest card of the **led suit**. Because there are no trumps, a card of another suit can never win the trick.
5. **Heart Lead Constraint**:
   - Applies to: `RoiDeCoeur`, `LesCoeurs`, and `Salade`.
   - Engine must reject leading a Heart if the player holds at least one non-Heart card.
   - If the player holds strictly Hearts (`HasOnlySuit(card.Coeur)`), leading a Heart is allowed.

---

## 6. Mathematical & Scoring Invariants (Strict Engine Rules)

These invariants must be satisfied by the engine and verified by automated tests:

1. **Deck Invariant**: Exactly 32 unique cards distributed into 4 hands of 8 cards.
2. **Deal Score Totals**:
   - `Sum(RoiDeCoeur) == -40`
   - `Sum(LesPlis) == -40`
   - `Sum(LesDames) == -40`
   - `Sum(LesCoeurs) == -40`
   - `Sum(Salade) == -160`
   - `Sum(Reussite) == +320`
3. **No False Positives**: Negative contracts never award points > 0. Réussite never awards points < 0.
4. **Announcer Series Zero-Sum Invariant**:
   For every announcer's series of 6 contracts:
   $$\text{Total Series Points} = (-40) + (-40) + (-40) + (-40) + (-160) + (+320) = 0$$
   The sum of points scored across all 4 players in any series is **strictly 0**.
5. **Match Total Zero-Sum Invariant**:
   Across the entire 24-deal match:
   $$\sum_{\text{deal}=1}^{24} \sum_{\text{player}=0}^{3} \text{Score}(\text{player}, \text{deal}) = 0$$
   The sum of all 4 players' final scores is **strictly 0**.

---

## 7. Engine Configuration & Resolved Defaults

```go
// Hearts lead restriction contracts
HeartsLeadForbiddenContracts = []contract.Contract{
    contract.RoiDeCoeur,
    contract.LesCoeurs,
    contract.Salade,
}

// Heart lead exception: allowed if and only if player hand contains only Hearts
HeartsLeadAllowedIfOnlyHearts = true

// Reussite scoring distribution
ReussiteScores = [4]int{200, 120, 0, 0}

// Reussite extra turn on Ace
ReussiteAceReplay = true

// Forbidden opening ranks in Reussite (As=8, Sept=1)
ReussiteForbiddenOpeningRanks = []card.Rank{card.As, card.Sept}

// Reussite deal completion threshold
ReussiteEndsAfterFinishers = 2

// Announcer rotation mode: 6 contracts per announcer in a row
AnnouncerRotation = "all_contracts_in_a_row"
```

---

## 8. Hard Rules for Implementation

- **Strict Source of Truth**: When coding game logic, state transitions, or card validation, always refer back to this document.
- **Never bypass validation**: Hand size, contract selection uniqueness per series, suit-following requirements, and opening restrictions in Réussite must be validated on every turn.
- **Exhaustive testing**: Any change touching game rules or scoring must pass unit tests and invariance checks (`go test -race ./...`).
