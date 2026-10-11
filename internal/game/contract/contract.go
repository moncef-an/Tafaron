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
	if data, ok := c.Data(); ok {
		return data.Name
	}
	return fmt.Sprintf("Unknown (%d)", c)
}
