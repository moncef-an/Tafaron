package contract


type ContractData struct {
	Contract    Contract
	Name        string
	Description string
	TotalPoints int
}

var ContractRegestry = map[Contract]ContractData{
	RoiDeCoeur: {
		Contract:    RoiDeCoeur,
		Name:        "Roi de cœur",
		Description: "Penalty for taking the King of Hearts (-40 pts)",
		TotalPoints: -40,
	},
	LesPlis: {
		Contract:    LesPlis,
		Name:        "Les plis",
		Description: "Penalty of -5 pts per trick taken (8 tricks = -40 pts)",
		TotalPoints: -40,
	},
	LesDames: {
		Contract:    LesDames,
		Name:        "Les dames",
		Description: "Penalty of -10 pts per Queen taken (4 queens = -40 pts)",
		TotalPoints: -40,
	},
	LesCoeurs: {
		Contract:    LesCoeurs,
		Name:        "Les cœurs",
		Description: "Penalty of -5 pts per Heart taken (8 hearts = -40 pts)",
		TotalPoints: -40,
	},
	Reussite: {
		Contract:    Reussite,
		Name:        "Réussite",
		Description: "Domino layout with positive placement bonuses (+200, +120, 0, 0)",
		TotalPoints: 320,
	},
	Salade: {
		Contract:    Salade,
		Name:        "Salade",
		Description: "Combination of all negative contracts (-160 pts total)",
		TotalPoints: -160,
	},
}

func (c Contract) Data() (ContractData, bool) {
	meta,ok := ContractRegestry[c]
	return meta , ok  

}