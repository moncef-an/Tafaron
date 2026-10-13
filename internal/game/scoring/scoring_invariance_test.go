package scoring_test

// Scoring invariants.
//
// These tests do not re-check individual formulas (that is the job of the
// unit tests). They check properties that must hold for EVERY valid deal:
// totals that never change, signs that never flip, and results that always
// cover the four players. They only use the public scoring API.

import (
	"math/rand"
	"reflect"
	"testing"

	"github.com/moncef-an/Tafaron/internal/game/contract"
	"github.com/moncef-an/Tafaron/internal/game/player"
	"github.com/moncef-an/Tafaron/internal/game/scoring"
)

var invPositions = []player.Position{player.North, player.East, player.South, player.West}

// invDistributions returns EVERY way of splitting `total` items between the
// four players (compositions of total into 4 non-negative parts).
// For 8 items that is 165 deals, for 4 items 35, for 1 item 4: small enough
// to test exhaustively instead of picking a few examples by hand.
func invDistributions(total int) []map[player.Position]int {
	var out []map[player.Position]int

	var rec func(idx, remaining int, cur [4]int)
	rec = func(idx, remaining int, cur [4]int) {
		if idx == len(invPositions)-1 {
			cur[idx] = remaining // the last player takes whatever is left
			m := make(map[player.Position]int, len(invPositions))
			for i, pos := range invPositions {
				m[pos] = cur[i]
			}
			out = append(out, m)
			return
		}
		for n := 0; n <= remaining; n++ {
			cur[idx] = n
			rec(idx+1, remaining-n, cur)
		}
	}
	rec(0, total, [4]int{})
	return out
}

// invCopy returns an independent copy of a stats map.
func invCopy(m map[player.Position]int) map[player.Position]int {
	c := make(map[player.Position]int, len(m))
	for k, v := range m {
		c[k] = v
	}
	return c
}

// invRandomDeal hands out `cards` items one by one to random players.
func invRandomDeal(rng *rand.Rand, cards int) map[player.Position]int {
	m := make(map[player.Position]int, len(invPositions))
	for _, pos := range invPositions {
		m[pos] = 0 // every position must be present, even with 0 cards
	}
	for i := 0; i < cards; i++ {
		m[invPositions[rng.Intn(len(invPositions))]]++
	}
	return m
}

// invAssertAllPositions fails if the result does not cover the four players.
func invAssertAllPositions(t *testing.T, res scoring.ScoreRes) {
	t.Helper()
	if len(res) != len(invPositions) {
		t.Fatalf("result must contain %d positions, got %d: %v", len(invPositions), len(res), res)
	}
	for _, pos := range invPositions {
		if _, ok := res[pos]; !ok {
			t.Fatalf("result is missing position %v: %v", pos, res)
		}
	}
}

// ---------------------------------------------------------------------------
// Sanity check of the helper itself
// ---------------------------------------------------------------------------

// If invDistributions had a bug and produced too few deals, every exhaustive
// test below would silently cover less than it claims. C(n+3, 3) is the
// number of ways to split n items between 4 players.
func TestInvariants_DistributionHelperIsExhaustive(t *testing.T) {
	tests := []struct {
		items int
		want  int
	}{
		{items: 1, want: 4},
		{items: 4, want: 35},
		{items: 8, want: 165},
	}
	for _, tt := range tests {
		tt := tt
		got := invDistributions(tt.items)
		if len(got) != tt.want {
			t.Errorf("invDistributions(%d) returned %d deals, want %d", tt.items, len(got), tt.want)
		}
		seen := make(map[[4]int]bool, len(got))
		for _, d := range got {
			key := [4]int{d[player.North], d[player.East], d[player.South], d[player.West]}
			if seen[key] {
				t.Errorf("invDistributions(%d) returned duplicate deal %v", tt.items, d)
			}
			seen[key] = true
		}
	}
}

// ---------------------------------------------------------------------------
// A. Negative contracts
// ---------------------------------------------------------------------------

var invNegativeContracts = []struct {
	name  string
	c     contract.Contract
	items int // tricks / queens / hearts / kings to hand out in the deal
}{
	{"LesPlis", contract.LesPlis, 8},
	{"RoiDeCoeur", contract.RoiDeCoeur, 1},
	{"LesDames", contract.LesDames, 4},
	{"LesCoeurs", contract.LesCoeurs, 8},
}

// Whoever takes the penalty cards, the table as a whole always loses exactly
// 40 points, and nobody can ever gain points from a negative contract.
func TestInvariants_NegativeContracts(t *testing.T) {
	const wantTotal = -40

	for _, tt := range invNegativeContracts {
		tt := tt
		t.Run(tt.name, func(t *testing.T) {
			deals := invDistributions(tt.items)
			for _, stats := range deals {
				before := invCopy(stats)

				res, err := scoring.CalculateScore(tt.c, stats)
				if err != nil {
					t.Fatalf("deal %v: unexpected error: %v", before, err)
				}

				invAssertAllPositions(t, res)

				if got := res.Total(); got != wantTotal {
					t.Fatalf("deal %v: total = %d, want %d (scores: %v)", before, got, wantTotal, res)
				}
				for pos, pts := range res {
					if pts > 0 {
						t.Fatalf("deal %v: %v got %d points, a negative contract must never give points", before, pos, pts)
					}
				}
				if !reflect.DeepEqual(stats, before) {
					t.Fatalf("scoring modified its input: before %v, after %v", before, stats)
				}
			}
		})
	}
}

// The scoring code and the contract registry both know the contract totals.
// This test makes sure they cannot drift apart without somebody noticing.
func TestInvariants_TotalsMatchContractRegistry(t *testing.T) {
	for _, tt := range invNegativeContracts {
		tt := tt
		t.Run(tt.name, func(t *testing.T) {
			data, ok := tt.c.Data()
			if !ok {
				t.Fatalf("%v has no registry entry", tt.c)
			}
			res, err := scoring.CalculateScore(tt.c, invDistributions(tt.items)[0])
			if err != nil {
				t.Fatalf("unexpected error: %v", err)
			}
			if res.Total() != data.TotalPoints {
				t.Errorf("scoring total = %d, registry TotalPoints = %d", res.Total(), data.TotalPoints)
			}
		})
	}

	t.Run("Salade", func(t *testing.T) {
		data, ok := contract.Salade.Data()
		if !ok {
			t.Fatal("Salade has no registry entry")
		}
		res, err := scoring.CalculateSaladeScore(invSaladeFixtures()[0].stats)
		if err != nil {
			t.Fatalf("unexpected error: %v", err)
		}
		if res.Total() != data.TotalPoints {
			t.Errorf("scoring total = %d, registry TotalPoints = %d", res.Total(), data.TotalPoints)
		}
	})

	t.Run("Reussite", func(t *testing.T) {
		data, ok := contract.Reussite.Data()
		if !ok {
			t.Fatal("Reussite has no registry entry")
		}
		res, err := scoring.CalculateScore(contract.Reussite, map[player.Position]int{
			player.North: 1,
			player.East:  2,
		})
		if err != nil {
			t.Fatalf("unexpected error: %v", err)
		}
		if res.Total() != data.TotalPoints {
			t.Errorf("scoring total = %d, registry TotalPoints = %d", res.Total(), data.TotalPoints)
		}
	})
}

// ---------------------------------------------------------------------------
// B. Salade
// ---------------------------------------------------------------------------

type invSaladeFixture struct {
	name  string
	stats scoring.SaladeStats
}

func invStats(n, e, s, w int) map[player.Position]int {
	return map[player.Position]int{
		player.North: n,
		player.East:  e,
		player.South: s,
		player.West:  w,
	}
}

// invSaladeFixtures are hand-written deals. Each one is valid: 8 tricks,
// 1 king of hearts, 4 queens, 8 hearts.
func invSaladeFixtures() []invSaladeFixture {
	return []invSaladeFixture{
		{
			name: "everything to one player",
			stats: scoring.SaladeStats{
				Tricks:       invStats(8, 0, 0, 0),
				KingOfHearts: invStats(1, 0, 0, 0),
				Queens:       invStats(4, 0, 0, 0),
				Hearts:       invStats(8, 0, 0, 0),
			},
		},
		{
			name: "evenly spread",
			stats: scoring.SaladeStats{
				Tricks:       invStats(2, 2, 2, 2),
				KingOfHearts: invStats(0, 1, 0, 0),
				Queens:       invStats(1, 1, 1, 1),
				Hearts:       invStats(2, 2, 2, 2),
			},
		},
		{
			name: "each penalty goes to a different player",
			stats: scoring.SaladeStats{
				Tricks:       invStats(8, 0, 0, 0),
				KingOfHearts: invStats(0, 1, 0, 0),
				Queens:       invStats(0, 0, 4, 0),
				Hearts:       invStats(0, 0, 0, 8),
			},
		},
		{
			name: "uneven mix",
			stats: scoring.SaladeStats{
				Tricks:       invStats(1, 3, 0, 4),
				KingOfHearts: invStats(0, 0, 1, 0),
				Queens:       invStats(2, 0, 1, 1),
				Hearts:       invStats(5, 1, 0, 2),
			},
		},
	}
}

// Salade is worth -160 for any valid deal, and nobody can gain points.
// The expected per-player result is built by scoring the four component
// contracts separately and adding them up: the combined result has to match
// that, not just have the right total.
func TestInvariants_Salade(t *testing.T) {
	const wantTotal = -160

	check := func(t *testing.T, s scoring.SaladeStats) {
		t.Helper()

		res, err := scoring.CalculateSaladeScore(s)
		if err != nil {
			t.Fatalf("unexpected error: %v", err)
		}
		invAssertAllPositions(t, res)

		if got := res.Total(); got != wantTotal {
			t.Fatalf("total = %d, want %d (scores: %v)", got, wantTotal, res)
		}
		for pos, pts := range res {
			if pts > 0 {
				t.Fatalf("%v got %d points, Salade must never give points", pos, pts)
			}
		}

		// Per-player check against the four independent contracts.
		want := make(scoring.ScoreRes)
		for _, part := range []struct {
			c     contract.Contract
			stats map[player.Position]int
		}{
			{contract.LesPlis, s.Tricks},
			{contract.RoiDeCoeur, s.KingOfHearts},
			{contract.LesDames, s.Queens},
			{contract.LesCoeurs, s.Hearts},
		} {
			partial, err := scoring.CalculateScore(part.c, part.stats)
			if err != nil {
				t.Fatalf("component %v: unexpected error: %v", part.c, err)
			}
			want.Add(partial)
		}
		if !reflect.DeepEqual(map[player.Position]int(res), map[player.Position]int(want)) {
			t.Fatalf("combined result %v differs from the sum of the four components %v", res, want)
		}
	}

	t.Run("fixtures", func(t *testing.T) {
		for _, f := range invSaladeFixtures() {
			f := f
			t.Run(f.name, func(t *testing.T) { check(t, f.stats) })
		}
	})

	// Many random but valid deals. The seed is fixed so a failure can be
	// reproduced exactly.
	t.Run("random deals", func(t *testing.T) {
		rng := rand.New(rand.NewSource(20261012))
		for i := 0; i < 1000; i++ {
			check(t, scoring.SaladeStats{
				Tricks:       invRandomDeal(rng, 8),
				KingOfHearts: invRandomDeal(rng, 1),
				Queens:       invRandomDeal(rng, 4),
				Hearts:       invRandomDeal(rng, 8),
			})
		}
	})
}

// Regression: Salade is the sum of FOUR negative contracts. In this deal
// each component hits a different player, and each player must lose exactly
// 40. If any one component were left out of the calculation, one player
// would be at 0 and the total would be -120, so this test fails.
func TestInvariants_SaladeDoesNotOmitAnyComponent(t *testing.T) {
	res, err := scoring.CalculateSaladeScore(scoring.SaladeStats{
		Tricks:       invStats(8, 0, 0, 0), // North: 8 tricks    -> -40
		KingOfHearts: invStats(0, 1, 0, 0), // East:  king        -> -40
		Queens:       invStats(0, 0, 4, 0), // South: 4 queens    -> -40
		Hearts:       invStats(0, 0, 0, 8), // West:  8 hearts    -> -40
	})
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}

	want := map[player.Position]int{
		player.North: -40,
		player.East:  -40,
		player.South: -40,
		player.West:  -40,
	}
	if !reflect.DeepEqual(map[player.Position]int(res), want) {
		t.Fatalf("got %v, want %v (a component is probably missing from Salade)", res, want)
	}
	if res.Total() != -160 {
		t.Fatalf("total = %d, want -160", res.Total())
	}
}

// A component that is not provided must be an error. Silently treating a
// missing component as "0 points" would make Salade total less than -160.
func TestInvariants_SaladeRejectsMissingComponent(t *testing.T) {
	valid := invSaladeFixtures()[1].stats

	tests := []struct {
		name   string
		mutate func(s *scoring.SaladeStats)
	}{
		{"no tricks", func(s *scoring.SaladeStats) { s.Tricks = nil }},
		{"no king of hearts", func(s *scoring.SaladeStats) { s.KingOfHearts = nil }},
		{"no queens", func(s *scoring.SaladeStats) { s.Queens = nil }},
		{"no hearts", func(s *scoring.SaladeStats) { s.Hearts = nil }},
	}
	for _, tt := range tests {
		tt := tt
		t.Run(tt.name, func(t *testing.T) {
			s := valid
			tt.mutate(&s)
			res, err := scoring.CalculateSaladeScore(s)
			if err == nil {
				t.Fatalf("expected an error, got result %v", res)
			}
			if res != nil {
				t.Errorf("expected a nil result on error, got %v", res)
			}
		})
	}
}

// ---------------------------------------------------------------------------
// C. Réussite
// ---------------------------------------------------------------------------

// The deal ends as soon as TWO players have emptied their hands. The other
// two players have not finished: they are not "3rd" and "4th", they simply
// score nothing. The input therefore only lists the finishers.
func TestInvariants_Reussite(t *testing.T) {
	// Every ordered pair (first, second) of different players: 12 cases.
	for _, first := range invPositions {
		for _, second := range invPositions {
			if first == second {
				continue
			}
			first, second := first, second
			t.Run(first.String()+"_then_"+second.String(), func(t *testing.T) {
				res, err := scoring.CalculateScore(contract.Reussite, map[player.Position]int{
					first:  1,
					second: 2,
				})
				if err != nil {
					t.Fatalf("unexpected error: %v", err)
				}
				invAssertAllPositions(t, res)

				if res[first] != 200 {
					t.Errorf("first place (%v) = %d, want +200", first, res[first])
				}
				if res[second] != 120 {
					t.Errorf("second place (%v) = %d, want +120", second, res[second])
				}
				if res.Total() != 320 {
					t.Errorf("total = %d, want +320", res.Total())
				}
				for _, pos := range invPositions {
					if pos != first && pos != second && res[pos] != 0 {
						t.Errorf("%v did not finish but got %d, want 0", pos, res[pos])
					}
				}
			})
		}
	}
}

// Two equivalent ways to say "this player did not finish" must give the same
// result: leaving the player out of the map, or giving them rank 0.
func TestInvariants_ReussiteNonFinishersScoreZero(t *testing.T) {
	tests := []struct {
		name  string
		ranks map[player.Position]int
	}{
		{
			name:  "non-finishers left out",
			ranks: map[player.Position]int{player.East: 1, player.West: 2},
		},
		{
			name: "non-finishers listed with rank 0",
			ranks: map[player.Position]int{
				player.North: 0,
				player.East:  1,
				player.South: 0,
				player.West:  2,
			},
		},
		{
			// Old input shape: all 4 ranks given. Still accepted, 3rd and
			// 4th still score 0.
			name: "all four ranks given",
			ranks: map[player.Position]int{
				player.North: 3,
				player.East:  1,
				player.South: 4,
				player.West:  2,
			},
		},
	}
	for _, tt := range tests {
		tt := tt
		t.Run(tt.name, func(t *testing.T) {
			res, err := scoring.CalculateScore(contract.Reussite, tt.ranks)
			if err != nil {
				t.Fatalf("unexpected error: %v", err)
			}
			want := map[player.Position]int{
				player.North: 0,
				player.East:  200,
				player.South: 0,
				player.West:  120,
			}
			if !reflect.DeepEqual(map[player.Position]int(res), want) {
				t.Fatalf("got %v, want %v", res, want)
			}
		})
	}
}

// A finish order that cannot happen in a real deal must be rejected rather
// than scored.
func TestInvariants_ReussiteRejectsImpossibleFinishOrders(t *testing.T) {
	tests := []struct {
		name  string
		ranks map[player.Position]int
	}{
		{"nobody finished", map[player.Position]int{}},
		{"only one finisher", map[player.Position]int{player.North: 1}},
		{"only one finisher, others rank 0", map[player.Position]int{player.North: 1, player.East: 0, player.South: 0, player.West: 0}},
		{"two players share first place", map[player.Position]int{player.North: 1, player.East: 1}},
		{"second place without first", map[player.Position]int{player.North: 2, player.East: 3}},
		{"gap between ranks", map[player.Position]int{player.North: 1, player.East: 3}},
		{"negative rank", map[player.Position]int{player.North: 1, player.East: -1}},
		{"rank above 4", map[player.Position]int{player.North: 1, player.East: 5}},
		{"invalid position", map[player.Position]int{player.North: 1, player.Position(7): 2}},
	}
	for _, tt := range tests {
		tt := tt
		t.Run(tt.name, func(t *testing.T) {
			res, err := scoring.CalculateScore(contract.Reussite, tt.ranks)
			if err == nil {
				t.Fatalf("expected an error, got result %v", res)
			}
		})
	}
}