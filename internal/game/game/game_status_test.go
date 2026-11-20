package game

import "testing"

func TestGameStatus(t *testing.T) {
	validStatuses := []GameStatus{
		Waiting,
		Playing,
		DealFinished,
		Finished,
	}

	if len(validStatuses) != 4 {
		t.Fatalf("expected 4 game statuses, got %d", len(validStatuses))
	}

	seen := make(map[GameStatus]bool)
	for _, s := range validStatuses {
		if seen[s] {
			t.Errorf("duplicate game status value found: %d (%s)", s, s)
		}
		seen[s] = true
	}

	for _, s := range validStatuses {
		if !s.IsValid() {
			t.Errorf("expected game status %s (%d) to be valid", s, s)
		}
	}

	invalidStatuses := []GameStatus{
		0,
		-1,
		GameStatus(5),
		GameStatus(99),
	}

	for _, is := range invalidStatuses {
		if is.IsValid() {
			t.Errorf("expected invalid game status %d to be rejected", is)
		}
	}

	if Waiting.String() != "Waiting" {
		t.Errorf("expected 'Waiting', got '%s'", Waiting.String())
	}
	if Playing.String() != "Playing" {
		t.Errorf("expected 'Playing', got '%s'", Playing.String())
	}
	if DealFinished.String() != "DealFinished" {
		t.Errorf("expected 'DealFinished', got '%s'", DealFinished.String())
	}
	if Finished.String() != "Finished" {
		t.Errorf("expected 'Finished', got '%s'", Finished.String())
	}
	if unknown := GameStatus(99).String(); unknown != "Unknown (99)" {
		t.Errorf("expected 'Unknown (99)', got '%s'", unknown)
	}
}
