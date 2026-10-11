package scoring

import (
	"reflect"
	"testing"

	"github.com/moncef-an/Tafaron/internal/game/contract"
	"github.com/moncef-an/Tafaron/internal/game/player"
)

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

func TestCalculateScore_InvalidContract(t *testing.T) {
	invalidContracts := []contract.Contract{0, -1, 7, 99}
	tricks := map[player.Position]int{
		player.North: 2,
		player.East:  2,
		player.South: 2,
		player.West:  2,
	}

	for _, c := range invalidContracts {
		t.Run(c.String(), func(t *testing.T) {
			_, err := CalculateScore(c, tricks)
			if err == nil {
				t.Errorf("expected error for invalid contract %v, got nil", c)
			}
		})
	}
}

func TestCalculateScore_UnsupportedContract(t *testing.T) {
	unsupportedContracts := []contract.Contract{
		contract.RoiDeCoeur,
		contract.LesDames,
		contract.LesCoeurs,
		contract.Reussite,
		contract.Salade,
	}

	tricks := map[player.Position]int{
		player.North: 2,
		player.East:  2,
		player.South: 2,
		player.West:  2,
	}

	for _, c := range unsupportedContracts {
		t.Run(c.String(), func(t *testing.T) {
			_, err := CalculateScore(c, tricks)
			if err == nil {
				t.Errorf("expected error for unimplemented/unsupported contract %v, got nil", c)
			}
		})
	}
}
