package player

import "testing"

func TestNextPosition(t *testing.T) {
	tests := []struct {
		name     string
		position Position
		want     Position
	}{
		{"North to East", North, East},
		{"East to South", East, South},
		{"South to West", South, West},
		{"West to North", West, North},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			if got := NextPosition(tt.position); got != tt.want {
				t.Errorf("NextPosition() = %v, want %v", got, tt.want)
			}
		})
	}
}
