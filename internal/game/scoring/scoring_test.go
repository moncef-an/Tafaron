package scoring

import (
	"reflect"
	"strings"
	"testing"

	"github.com/moncef-an/Tafaron/internal/game/contract"
	"github.com/moncef-an/Tafaron/internal/game/player"
)

func TestScoreRes_Total(t *testing.T) {
	tests := []struct {
		name     string
		scores   ScoreRes
		expected int
	}{
		{
			name:     "Empty score result",
			scores:   ScoreRes{},
			expected: 0,
		},
		{
			name: "Negative scores (penalties)",
			scores: ScoreRes{
				player.North: -10,
				player.East:  -15,
				player.South: -5,
				player.West:  -10,
			},
			expected: -40,
		},
		{
			name: "Positive scores (réussite bonus)",
			scores: ScoreRes{
				player.North: 200,
				player.East:  120,
				player.South: 0,
				player.West:  0,
			},
			expected: 320,
		},
		{
			name: "Mixed scores",
			scores: ScoreRes{
				player.North: -40,
				player.East:  200,
				player.South: 0,
				player.West:  -10,
			},
			expected: 150,
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			if got := tt.scores.Total(); got != tt.expected {
				t.Errorf("ScoreRes.Total() = %d, want %d", got, tt.expected)
			}
		})
	}
}

func TestScoreRes_Add(t *testing.T) {
	base := ScoreRes{
		player.North: -10,
		player.East:  -15,
		player.South: 0,
		player.West:  -5,
	}

	addend := ScoreRes{
		player.North: 200,
		player.East:  0,
		player.South: 120,
		player.West:  -40,
	}

	expected := ScoreRes{
		player.North: 190,
		player.East:  -15,
		player.South: 120,
		player.West:  -45,
	}

	base.Add(addend)

	if !reflect.DeepEqual(base, expected) {
		t.Errorf("ScoreRes.Add() result = %v, want %v", base, expected)
	}
}

func TestCalculateScore_LesPlis(t *testing.T) {
	tests := []struct {
		name        string
		tricks      map[player.Position]int
		expected    ScoreRes
		expectError bool
	}{
		{
			name: "Equal distribution (2, 2, 2, 2)",
			tricks: map[player.Position]int{
				player.North: 2,
				player.East:  2,
				player.South: 2,
				player.West:  2,
			},
			expected: ScoreRes{
				player.North: -10,
				player.East:  -10,
				player.South: -10,
				player.West:  -10,
			},
			expectError: false,
		},
		{
			name: "Unequal distribution (3, 2, 2, 1)",
			tricks: map[player.Position]int{
				player.North: 3,
				player.East:  2,
				player.South: 2,
				player.West:  1,
			},
			expected: ScoreRes{
				player.North: -15,
				player.East:  -10,
				player.South: -10,
				player.West:  -5,
			},
			expectError: false,
		},
		{
			name: "One player takes all (8, 0, 0, 0)",
			tricks: map[player.Position]int{
				player.North: 8,
				player.East:  0,
				player.South: 0,
				player.West:  0,
			},
			expected: ScoreRes{
				player.North: -40,
				player.East:  0,
				player.South: 0,
				player.West:  0,
			},
			expectError: false,
		},
		{
			name: "Zero tricks (0, 0, 0, 0)",
			tricks: map[player.Position]int{
				player.North: 0,
				player.East:  0,
				player.South: 0,
				player.West:  0,
			},
			expectError: true,
		},
		{
			name: "Negative trick count",
			tricks: map[player.Position]int{
				player.North: -1,
				player.East:  3,
				player.South: 3,
				player.West:  3,
			},
			expectError: true,
		},
		{
			name: "Total tricks sum less than 8 (sum = 7)",
			tricks: map[player.Position]int{
				player.North: 2,
				player.East:  2,
				player.South: 2,
				player.West:  1,
			},
			expectError: true,
		},
		{
			name: "Total tricks sum greater than 8 (sum = 9)",
			tricks: map[player.Position]int{
				player.North: 3,
				player.East:  2,
				player.South: 2,
				player.West:  2,
			},
			expectError: true,
		},
		{
			name: "Missing player position (only 3 positions)",
			tricks: map[player.Position]int{
				player.North: 3,
				player.East:  3,
				player.South: 2,
			},
			expectError: true,
		},
		{
			name:        "Empty tricks map",
			tricks:      map[player.Position]int{},
			expectError: true,
		},
		{
			name:        "Nil tricks map",
			tricks:      nil,
			expectError: true,
		},
		{
			name: "Invalid player position key",
			tricks: map[player.Position]int{
				player.Position(99): 2,
				player.East:         2,
				player.South:        2,
				player.West:         2,
			},
			expectError: true,
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			res, err := CalculateScore(contract.LesPlis, tt.tricks)
			if tt.expectError {
				if err == nil {
					t.Fatalf("expected error, but got nil")
				}
				return
			}

			if err != nil {
				t.Fatalf("expected no error, but got: %v", err)
			}

			if !reflect.DeepEqual(res, tt.expected) {
				t.Errorf("got score %v, want %v", res, tt.expected)
			}
		})
	}
}

func TestCalculateScore_RoiDeCoeur(t *testing.T) {
	tests := []struct {
		name        string
		stats       map[player.Position]int
		expected    ScoreRes
		expectError bool
	}{
		{
			name: "North takes the King of Hearts",
			stats: map[player.Position]int{
				player.North: 1,
				player.East:  0,
				player.South: 0,
				player.West:  0,
			},
			expected: ScoreRes{
				player.North: -40,
				player.East:  0,
				player.South: 0,
				player.West:  0,
			},
			expectError: false,
		},
		{
			name: "West takes the King of Hearts",
			stats: map[player.Position]int{
				player.North: 0,
				player.East:  0,
				player.South: 0,
				player.West:  1,
			},
			expected: ScoreRes{
				player.North: 0,
				player.East:  0,
				player.South: 0,
				player.West:  -40,
			},
			expectError: false,
		},
		{
			name: "Single player count exceeds 1",
			stats: map[player.Position]int{
				player.North: 2,
				player.East:  0,
				player.South: 0,
				player.West:  0,
			},
			expectError: true,
		},
		{
			name: "Multiple players take the king (sum = 2)",
			stats: map[player.Position]int{
				player.North: 1,
				player.East:  1,
				player.South: 0,
				player.West:  0,
			},
			expectError: true,
		},
		{
			name: "No one takes the king (sum = 0)",
			stats: map[player.Position]int{
				player.North: 0,
				player.East:  0,
				player.South: 0,
				player.West:  0,
			},
			expectError: true,
		},
		{
			name: "Negative count",
			stats: map[player.Position]int{
				player.North: -1,
				player.East:  1,
				player.South: 1,
				player.West:  0,
			},
			expectError: true,
		},
		{
			name: "Missing player position",
			stats: map[player.Position]int{
				player.North: 1,
				player.East:  0,
				player.South: 0,
			},
			expectError: true,
		},
		{
			name: "Invalid player position",
			stats: map[player.Position]int{
				player.Position(-1): 1,
				player.East:         0,
				player.South:        0,
				player.West:         0,
			},
			expectError: true,
		},
		{
			name:        "Nil stats map",
			stats:       nil,
			expectError: true,
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			res, err := CalculateScore(contract.RoiDeCoeur, tt.stats)
			if tt.expectError {
				if err == nil {
					t.Fatalf("expected error, but got nil")
				}
				return
			}

			if err != nil {
				t.Fatalf("expected no error, but got: %v", err)
			}

			if !reflect.DeepEqual(res, tt.expected) {
				t.Errorf("got score %v, want %v", res, tt.expected)
			}
		})
	}
}

func TestCalculateScore_LesDames(t *testing.T) {
	tests := []struct {
		name        string
		stats       map[player.Position]int
		expected    ScoreRes
		expectError bool
	}{
		{
			name: "One queen each (1, 1, 1, 1)",
			stats: map[player.Position]int{
				player.North: 1,
				player.East:  1,
				player.South: 1,
				player.West:  1,
			},
			expected: ScoreRes{
				player.North: -10,
				player.East:  -10,
				player.South: -10,
				player.West:  -10,
			},
			expectError: false,
		},
		{
			name: "All 4 queens to South (0, 0, 4, 0)",
			stats: map[player.Position]int{
				player.North: 0,
				player.East:  0,
				player.South: 4,
				player.West:  0,
			},
			expected: ScoreRes{
				player.North: 0,
				player.East:  0,
				player.South: -40,
				player.West:  0,
			},
			expectError: false,
		},
		{
			name: "Unequal distribution (2, 1, 0, 1)",
			stats: map[player.Position]int{
				player.North: 2,
				player.East:  1,
				player.South: 0,
				player.West:  1,
			},
			expected: ScoreRes{
				player.North: -20,
				player.East:  -10,
				player.South: 0,
				player.West:  -10,
			},
			expectError: false,
		},
		{
			name: "Sum less than 4 (sum = 3)",
			stats: map[player.Position]int{
				player.North: 1,
				player.East:  1,
				player.South: 1,
				player.West:  0,
			},
			expectError: true,
		},
		{
			name: "Sum greater than 4 (sum = 5)",
			stats: map[player.Position]int{
				player.North: 2,
				player.East:  1,
				player.South: 1,
				player.West:  1,
			},
			expectError: true,
		},
		{
			name: "Negative queen count",
			stats: map[player.Position]int{
				player.North: -1,
				player.East:  2,
				player.South: 2,
				player.West:  1,
			},
			expectError: true,
		},
		{
			name: "Missing player position",
			stats: map[player.Position]int{
				player.North: 2,
				player.East:  1,
				player.South: 1,
			},
			expectError: true,
		},
		{
			name: "Invalid player position",
			stats: map[player.Position]int{
				player.Position(4): 1,
				player.East:        1,
				player.South:       1,
				player.West:        1,
			},
			expectError: true,
		},
		{
			name:        "Nil stats map",
			stats:       nil,
			expectError: true,
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			res, err := CalculateScore(contract.LesDames, tt.stats)
			if tt.expectError {
				if err == nil {
					t.Fatalf("expected error, but got nil")
				}
				return
			}

			if err != nil {
				t.Fatalf("expected no error, but got: %v", err)
			}

			if !reflect.DeepEqual(res, tt.expected) {
				t.Errorf("got score %v, want %v", res, tt.expected)
			}
		})
	}
}

func TestCalculateScore_LesCoeurs(t *testing.T) {
	tests := []struct {
		name        string
		stats       map[player.Position]int
		expected    ScoreRes
		expectError bool
	}{
		{
			name: "Equal distribution (2, 2, 2, 2)",
			stats: map[player.Position]int{
				player.North: 2,
				player.East:  2,
				player.South: 2,
				player.West:  2,
			},
			expected: ScoreRes{
				player.North: -10,
				player.East:  -10,
				player.South: -10,
				player.West:  -10,
			},
			expectError: false,
		},
		{
			name: "All 8 hearts to North (8, 0, 0, 0)",
			stats: map[player.Position]int{
				player.North: 8,
				player.East:  0,
				player.South: 0,
				player.West:  0,
			},
			expected: ScoreRes{
				player.North: -40,
				player.East:  0,
				player.South: 0,
				player.West:  0,
			},
			expectError: false,
		},
		{
			name: "Unequal distribution (0, 4, 3, 1)",
			stats: map[player.Position]int{
				player.North: 0,
				player.East:  4,
				player.South: 3,
				player.West:  1,
			},
			expected: ScoreRes{
				player.North: 0,
				player.East:  -20,
				player.South: -15,
				player.West:  -5,
			},
			expectError: false,
		},
		{
			name: "Sum less than 8 (sum = 7)",
			stats: map[player.Position]int{
				player.North: 2,
				player.East:  2,
				player.South: 2,
				player.West:  1,
			},
			expectError: true,
		},
		{
			name: "Sum greater than 8 (sum = 9)",
			stats: map[player.Position]int{
				player.North: 3,
				player.East:  2,
				player.South: 2,
				player.West:  2,
			},
			expectError: true,
		},
		{
			name: "Negative heart count",
			stats: map[player.Position]int{
				player.North: -1,
				player.East:  3,
				player.South: 3,
				player.West:  3,
			},
			expectError: true,
		},
		{
			name: "Missing player position",
			stats: map[player.Position]int{
				player.North: 2,
				player.East:  2,
				player.South: 4,
			},
			expectError: true,
		},
		{
			name: "Invalid player position",
			stats: map[player.Position]int{
				player.Position(5): 2,
				player.East:        2,
				player.South:       2,
				player.West:        2,
			},
			expectError: true,
		},
		{
			name:        "Nil stats map",
			stats:       nil,
			expectError: true,
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			res, err := CalculateScore(contract.LesCoeurs, tt.stats)
			if tt.expectError {
				if err == nil {
					t.Fatalf("expected error, but got nil")
				}
				return
			}

			if err != nil {
				t.Fatalf("expected no error, but got: %v", err)
			}

			if !reflect.DeepEqual(res, tt.expected) {
				t.Errorf("got score %v, want %v", res, tt.expected)
			}
		})
	}
}

func TestCalculateScore_Reussite(t *testing.T) {
	tests := []struct {
		name        string
		ranks       map[player.Position]int
		expected    ScoreRes
		expectError bool
	}{
		{
			name: "Order: North 1st, East 2nd, South 3rd, West 4th",
			ranks: map[player.Position]int{
				player.North: 1,
				player.East:  2,
				player.South: 3,
				player.West:  4,
			},
			expected: ScoreRes{
				player.North: 200,
				player.East:  120,
				player.South: 0,
				player.West:  0,
			},
			expectError: false,
		},
		{
			name: "Order: West 1st, South 2nd, East 3rd, North 4th",
			ranks: map[player.Position]int{
				player.North: 4,
				player.East:  3,
				player.South: 2,
				player.West:  1,
			},
			expected: ScoreRes{
				player.North: 0,
				player.East:  0,
				player.South: 120,
				player.West:  200,
			},
			expectError: false,
		},
		{
			name: "Only top two finishers provided",
			ranks: map[player.Position]int{
				player.North: 1,
				player.East:  2,
			},
			expected: ScoreRes{
				player.North: 200,
				player.East:  120,
				player.South: 0,
				player.West:  0,
			},
			expectError: false,
		},
		{
			name: "Non-finishers listed with rank 0",
			ranks: map[player.Position]int{
				player.North: 1,
				player.East:  2,
				player.South: 0,
				player.West:  0,
			},
			expected: ScoreRes{
				player.North: 200,
				player.East:  120,
				player.South: 0,
				player.West:  0,
			},
			expectError: false,
		},
		{
			name: "Rank below 1 (rank 0)",
			ranks: map[player.Position]int{
				player.North: 0,
				player.East:  2,
				player.South: 3,
				player.West:  4,
			},
			expectError: true,
		},
		{
			name: "Rank above 4 (rank 5)",
			ranks: map[player.Position]int{
				player.North: 1,
				player.East:  2,
				player.South: 3,
				player.West:  5,
			},
			expectError: true,
		},
		{
			name: "Duplicate ranks (North and East both 1st)",
			ranks: map[player.Position]int{
				player.North: 1,
				player.East:  1,
				player.South: 3,
				player.West:  4,
			},
			expectError: true,
		},
		{
			name: "Missing player position (only 3 entries)",
			ranks: map[player.Position]int{
				player.North: 1,
				player.East:  2,
				player.South: 3,
			},
			expectError: true,
		},
		{
			name: "Invalid player position",
			ranks: map[player.Position]int{
				player.Position(10): 1,
				player.East:         2,
				player.South:        3,
				player.West:         4,
			},
			expectError: true,
		},
		{
			name:        "Nil ranks map",
			ranks:       nil,
			expectError: true,
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			res, err := CalculateScore(contract.Reussite, tt.ranks)
			if tt.expectError {
				if err == nil {
					t.Fatalf("expected error, but got nil")
				}
				return
			}

			if err != nil {
				t.Fatalf("expected no error, but got: %v", err)
			}

			if !reflect.DeepEqual(res, tt.expected) {
				t.Errorf("got score %v, want %v", res, tt.expected)
			}
		})
	}
}

func TestCalculateScore_SaladeDirectCall(t *testing.T) {
	dummyStats := map[player.Position]int{
		player.North: 2,
		player.East:  2,
		player.South: 2,
		player.West:  2,
	}

	_, err := CalculateScore(contract.Salade, dummyStats)
	if err == nil {
		t.Fatalf("expected error when calling CalculateScore for Salade, got nil")
	}

	expectedErrSubstr := "use CalculateSaladeScore"
	if !strings.Contains(err.Error(), expectedErrSubstr) {
		t.Errorf("expected error message containing %q, got %q", expectedErrSubstr, err.Error())
	}
}

func TestCalculateScore_InvalidContract(t *testing.T) {
	invalidContracts := []contract.Contract{0, -1, 7, 99}
	dummyStats := map[player.Position]int{
		player.North: 2,
		player.East:  2,
		player.South: 2,
		player.West:  2,
	}

	for _, c := range invalidContracts {
		t.Run(c.String(), func(t *testing.T) {
			_, err := CalculateScore(c, dummyStats)
			if err == nil {
				t.Errorf("expected error for invalid contract %v, got nil", c)
			}
		})
	}
}

func TestCalculateSaladeScore(t *testing.T) {
	t.Run("Valid Salade scoring", func(t *testing.T) {
		stats := SaladeStats{
			// Total tricks: 8 (-40 pts)
			Tricks: map[player.Position]int{
				player.North: 2, // -10
				player.East:  3, // -15
				player.South: 1, // -5
				player.West:  2, // -10
			},
			// Total king: 1 (-40 pts)
			KingOfHearts: map[player.Position]int{
				player.North: 0, // 0
				player.East:  1, // -40
				player.South: 0, // 0
				player.West:  0, // 0
			},
			// Total queens: 4 (-40 pts)
			Queens: map[player.Position]int{
				player.North: 1, // -10
				player.East:  1, // -10
				player.South: 1, // -10
				player.West:  1, // -10
			},
			// Total hearts: 8 (-40 pts)
			Hearts: map[player.Position]int{
				player.North: 2, // -10
				player.East:  2, // -10
				player.South: 3, // -15
				player.West:  1, // -5
			},
		}

		expected := ScoreRes{
			player.North: -30, // -10 + 0 - 10 - 10
			player.East:  -75, // -15 - 40 - 10 - 10
			player.South: -30, // -5 + 0 - 10 - 15
			player.West:  -25, // -10 + 0 - 10 - 5
		}

		res, err := CalculateSaladeScore(stats)
		if err != nil {
			t.Fatalf("expected no error, got %v", err)
		}

		if !reflect.DeepEqual(res, expected) {
			t.Errorf("CalculateSaladeScore() = %v, want %v", res, expected)
		}

		// Total across all 4 players must equal -160 points
		if total := res.Total(); total != -160 {
			t.Errorf("total salade points = %d, want -160", total)
		}
	})

	t.Run("Error when Tricks stat is invalid", func(t *testing.T) {
		stats := SaladeStats{
			Tricks: map[player.Position]int{
				player.North: 2,
				player.East:  2,
				player.South: 2,
				player.West:  1, // sum = 7 != 8
			},
			KingOfHearts: map[player.Position]int{
				player.North: 1,
				player.East:  0,
				player.South: 0,
				player.West:  0,
			},
			Queens: map[player.Position]int{
				player.North: 1,
				player.East:  1,
				player.South: 1,
				player.West:  1,
			},
			Hearts: map[player.Position]int{
				player.North: 2,
				player.East:  2,
				player.South: 2,
				player.West:  2,
			},
		}

		_, err := CalculateSaladeScore(stats)
		if err == nil {
			t.Fatalf("expected error, got nil")
		}
		if !strings.HasPrefix(err.Error(), "salade: ") {
			t.Errorf("expected error prefixed with 'salade: ', got %q", err.Error())
		}
	})

	t.Run("Error when KingOfHearts stat is invalid", func(t *testing.T) {
		stats := SaladeStats{
			Tricks: map[player.Position]int{
				player.North: 2,
				player.East:  2,
				player.South: 2,
				player.West:  2,
			},
			KingOfHearts: map[player.Position]int{
				player.North: 2, // cannot take King 2 times
				player.East:  0,
				player.South: 0,
				player.West:  0,
			},
			Queens: map[player.Position]int{
				player.North: 1,
				player.East:  1,
				player.South: 1,
				player.West:  1,
			},
			Hearts: map[player.Position]int{
				player.North: 2,
				player.East:  2,
				player.South: 2,
				player.West:  2,
			},
		}

		_, err := CalculateSaladeScore(stats)
		if err == nil {
			t.Fatalf("expected error, got nil")
		}
		if !strings.HasPrefix(err.Error(), "salade: ") {
			t.Errorf("expected error prefixed with 'salade: ', got %q", err.Error())
		}
	})

	t.Run("Error when Queens stat is invalid", func(t *testing.T) {
		stats := SaladeStats{
			Tricks: map[player.Position]int{
				player.North: 2,
				player.East:  2,
				player.South: 2,
				player.West:  2,
			},
			KingOfHearts: map[player.Position]int{
				player.North: 1,
				player.East:  0,
				player.South: 0,
				player.West:  0,
			},
			Queens: map[player.Position]int{
				player.North: 0,
				player.East:  0,
				player.South: 0,
				player.West:  0, // sum = 0 != 4
			},
			Hearts: map[player.Position]int{
				player.North: 2,
				player.East:  2,
				player.South: 2,
				player.West:  2,
			},
		}

		_, err := CalculateSaladeScore(stats)
		if err == nil {
			t.Fatalf("expected error, got nil")
		}
		if !strings.HasPrefix(err.Error(), "salade: ") {
			t.Errorf("expected error prefixed with 'salade: ', got %q", err.Error())
		}
	})

	t.Run("Error when Hearts stat is invalid", func(t *testing.T) {
		stats := SaladeStats{
			Tricks: map[player.Position]int{
				player.North: 2,
				player.East:  2,
				player.South: 2,
				player.West:  2,
			},
			KingOfHearts: map[player.Position]int{
				player.North: 1,
				player.East:  0,
				player.South: 0,
				player.West:  0,
			},
			Queens: map[player.Position]int{
				player.North: 1,
				player.East:  1,
				player.South: 1,
				player.West:  1,
			},
			Hearts: map[player.Position]int{
				player.North: 3,
				player.East:  3,
				player.South: 3,
				player.West:  3, // sum = 12 != 8
			},
		}

		_, err := CalculateSaladeScore(stats)
		if err == nil {
			t.Fatalf("expected error, got nil")
		}
		if !strings.HasPrefix(err.Error(), "salade: ") {
			t.Errorf("expected error prefixed with 'salade: ', got %q", err.Error())
		}
	})
}
