package contract

import (
	"testing"
)

func TestContract_ExistsAndUnique(t *testing.T) {
	contracts := []Contract{
		RoiDeCoeur,
		LesPlis,
		LesDames,
		LesCoeurs,
		Reussite,
		Salade,
	}

	// Test that 6 contracts exist (length of our known slice)
	if len(contracts) != 6 {
		t.Errorf("Expected 6 contracts, got %d", len(contracts))
	}

	// Test that each contract has a unique value
	seen := make(map[Contract]bool)
	for _, c := range contracts {
		if seen[c] {
			t.Errorf("Duplicate contract value found: %d", c)
		}
		seen[c] = true
	}
}

func TestContract_IsValid(t *testing.T) {
	validContracts := []Contract{
		RoiDeCoeur,
		LesPlis,
		LesDames,
		LesCoeurs,
		Reussite,
		Salade,
	}

	// Test that all 6 valid contracts return true for IsValid()
	for _, c := range validContracts {
		if !c.IsValid() {
			t.Errorf("Expected contract %v to be valid", c)
		}
	}
}

func TestContract_IsInvalid(t *testing.T) {
	invalidContracts := []Contract{0, -1, 7, 99}

	// Test that invalid contract values return false for IsValid()
	for _, c := range invalidContracts {
		if c.IsValid() {
			t.Errorf("Expected contract %v to be invalid", c)
		}
	}
}
