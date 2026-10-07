package contract

import "fmt"

type Contract int

const (
	RoiDeCoeur Contract = iota + 1
	LesPlis
	LesDames
	LesCoeurs
	Reussite
	Salade
)

func (c Contract) IsValid() bool {
	return c >= RoiDeCoeur && c <= Salade
}

func (c Contract) String() string {
	switch c {
	case RoiDeCoeur:
		return "Roi de cœur"
	case LesPlis:
		return "Les plis"
	case LesDames:
		return "Les dames"
	case LesCoeurs:
		return "Les cœurs"
	case Reussite:
		return "Réussite"
	case Salade:
		return "Salade"
	default:
		return fmt.Sprintf("Unknown (%d)", c)
	}
}


