# Barbu / Tafaron : Règles du projet

> Ce fichier est la source de vérité. Si un test échoue ou si le code et ce
> document se contredisent, on relit ce fichier, puis on corrige le code ou on
> modifie le fichier (avec un commit).
>
> Légende : **[TOI]** = règle donnée par toi. **[DÉFAUT]** = choix par défaut
> proposé, à confirmer ou à changer.

---

## 1. Règles générales

| Élément | Règle |
|---|---|
| Joueurs | 4 (sièges numérotés 0 à 3) **[TOI]** |
| Cartes | 32 cartes : 7, 8, 9, 10, V, D, R, As dans 4 couleurs **[TOI]** |
| Cartes par joueur | 8 **[TOI]** |
| Ordre des cartes (faible → fort) | 7 < 8 < 9 < 10 < V < D < R < As **[DÉFAUT]** |
| Sens du jeu | Antihoraire : le joueur suivant est `(i + 1) % 4` si les sièges sont numérotés dans le sens antihoraire **[TOI]** |
| Atout | Aucun |
| Obligation de suivre la couleur | Oui. Si on n'a pas la couleur demandée, jeu libre **[TOI]** |
| Qui ouvre le premier pli | L'annonceur du contrat **[DÉFAUT]** |
| Qui ramasse un pli | Celui qui a posé la plus haute carte de la couleur demandée **[DÉFAUT]** |

> Note : ta liste de cartes (7, 8, 9, V, D, R, As) ne contient pas le 10, mais
> 4 × 7 = 28 cartes seulement. Pour arriver à 32 cartes, le 10 est inclus.

---

## 2. Début de partie : mélangeur et annonceurs

1. Au tout début, on mélange et on distribue 8 cartes à chacun.
2. Le joueur qui reçoit le **Roi de cœur** devient le **mélangeur**.
3. Le mélangeur est **le dernier annonceur** de la partie.
4. L'ordre des annonceurs est donc : le joueur après le mélangeur (dans le sens
   antihoraire), puis le suivant, puis le suivant, et enfin le mélangeur.
5. On redistribue ensuite une vraie donne pour jouer le premier contrat.

Exemple : sièges 0, 1, 2, 3. Le siège 2 reçoit le R♥. Il est mélangeur.
Ordre des annonceurs : 3, puis 0, puis 1, et enfin 2 (le mélangeur).

---

## 3. Structure d'une partie

- Il y a 4 annonceurs, chacun joue **ses 6 contrats à la suite** (une « série »),
  dans l'ordre de son choix, chaque contrat une seule fois. **[TOI]**
- Une partie fait donc **4 × 6 = 24 donnes**.
- À chaque donne : mélange, distribution (4 × 8 cartes), l'annonceur choisit
  un contrat qu'il n'a pas encore joué dans sa série, puis on joue.
- L'annonceur ouvre toujours (premier pli, ou première carte de la réussite).
- À la fin de la série d'un annonceur, l'annonceur suivant prend la main.
- Fin : classement par score total décroissant.
- Égalité : égalité acceptée, pas de départage. **[DÉFAUT]**

```
Partie :
  Déterminer le mélangeur (qui reçoit le R♥)
  Ordre des annonceurs = [après mélangeur, ..., mélangeur]
  Pour chaque annonceur A dans l'ordre :
    Pour k de 1 à 6 :
      Mélanger, distribuer 4 × 8 cartes
      A choisit un contrat qu'il n'a pas encore joué dans sa série
      Jouer la donne selon le contrat
      Ajouter les scores au total
    (vérifier : somme des scores de la série = 0)
  Classement final
```

---

## 4. Les 6 contrats

| Contrat | Score | Total par donne |
|---|---|---|
| Roi de cœur | -40 pour celui qui ramasse le R♥, 0 pour les autres | -40 |
| Les plis | -5 par pli ramassé | -40 |
| Les dames | -10 par dame ramassée | -40 |
| Les cœurs | -5 par cœur ramassé | -40 |
| Réussite | +200 au 1er, +120 au 2e, 0 aux deux autres | +320 |
| Salade | somme des 4 contrats négatifs ci-dessus | -160 |

### 4.1 Roi de cœur
- Celui qui ramasse le R♥ prend **-40**. Les autres ont 0. **[TOI]**
- **On ne peut pas attaquer à cœur** : on ne peut pas ouvrir un pli en jouant
  un cœur. **[TOI]**
- Exception **[DÉFAUT]** : si le joueur n'a que des cœurs en main, il doit en
  ouvrir un.
- Un joueur qui a la couleur demandée doit la jouer (suivre la couleur). S'il
  n'a que le R♥ dans la couleur demandée (cœur), il doit donc le jouer.

### 4.2 Les plis
- Chaque pli ramassé vaut **-5**. 8 plis, total **-40**. **[TOI]**
- Pas de restriction sur l'ouverture.

### 4.3 Les dames
- Chaque dame ramassée vaut **-10**. 4 dames, total **-40**. **[TOI]**
- Pas de restriction sur l'ouverture.

### 4.4 Les cœurs
- Chaque cœur ramassé vaut **-5**. 8 cœurs, total **-40**. **[TOI]**
- **On ne peut pas attaquer à cœur** (même exception que 4.1). **[TOI]**
- Le R♥ vaut -5 comme n'importe quel cœur dans ce contrat.

### 4.5 Réussite
Ce contrat se joue sans plis ni couleur demandée. Le but est de poser toutes
ses cartes le plus vite possible.

**Score** **[TOI]** : 1er à finir sa main = **+200**, 2e = **+120**, les autres = **0**.

**Ouverture** **[TOI]** : l'annonceur ouvre avec **n'importe quelle carte sauf
un As ou un 7**. Le rang de cette carte devient le **rang de départ** des 4
couleurs. Exemple : ouverture avec un Valet, le Valet est la base de chaque
couleur.

**Cartes posables** **[TOI]** : une carte est posable dans deux cas.
1. **Elle prolonge une séquence existante**, vers le haut (à droite) ou vers le
   bas (à gauche). Exemple : la séquence de ♠ contient V♠, on peut poser
   D♠ (vers le haut) ou 10♠ (vers le bas).
2. **Elle ouvre une nouvelle couleur** : c'est une carte du même rang que
   l'ouverture. Exemple : ouverture au Valet, on peut poser un autre Valet.

Les séquences montent jusqu'à l'As et descendent jusqu'au 7.

**Tour de jeu** :
- Le jeu continue dans le sens antihoraire à partir de l'annonceur.
- **Si on peut jouer, on est obligé de jouer** (pas de passe volontaire). **[TOI]**
- **Si on ne peut pas jouer, on passe.** **[DÉFAUT]**
- **Si on joue un As, on rejoue une deuxième fois.** **[TOI]**
  Si on n'a alors aucune carte posable, on passe. **[DÉFAUT]**
- Un joueur qui a fini sa main sort du tour.
- La donne se termine quand 2 joueurs ont fini leur main (les deux derniers
  valent 0). **[DÉFAUT]**

Remarque d'implémentation : il n'y a pas de talon, donc toutes les cartes
non posées sont dans les mains. Le blocage total est impossible tant qu'un joueur
a des cartes, ce qui évite une boucle infinie.

### 4.6 Salade
- Les 4 contrats négatifs (roi de cœur, plis, dames, cœurs) comptent
  **tous en même temps** sur la même donne. **[TOI]**
- Le R♥ vaut donc -40 (roi) + -5 (cœur) = **-45**. Total de la donne : **-160**.
- Interdiction d'attaquer à cœur : oui, comme pour les contrats « roi de cœur »
  et « cœurs ». **[DÉFAUT]**

---

## 5. Cas limites à tester

- Annonceur n'ayant que des cœurs en main sur un contrat avec interdiction
  d'attaquer à cœur : il peut ouvrir à cœur.
- Joueur qui n'a pas la couleur demandée : peut jouer n'importe quelle carte
  (y compris le R♥ ou une dame).
- Réussite : ouverture à l'As ou au 7 refusée par le serveur.
- Réussite : As posé, le joueur rejoue ; s'il n'a rien, il passe.
- Réussite : un joueur sans carte posable passe ; un joueur avec une carte
  posable ne peut pas passer.
- Réussite : le 2e joueur à finir termine la donne, les autres marquent 0.
- Salade : le preneur du R♥ marque -45 sur cette carte.

## 6. Invariants du moteur (pour les tests automatiques)

- 32 cartes uniques, 4 mains de 8.
- Roi de cœur, plis, dames, cœurs : la somme des scores des 4 joueurs = **-40**.
- Salade : somme = **-160**.
- Réussite : somme = **+320**.
- Un contrat à score négatif ne donne jamais de points positifs.
- Chaque annonceur a joué chacun des 6 contrats exactement une fois à la fin de sa série.
- **Équilibre d'une série** : pour chaque annonceur, le total négatif
  (-40 -40 -40 -40 -160 = **-320**) est égal au total positif de la réussite
  (+200 +120 = **+320**). La somme des points de la série vaut **0**. **[TOI]**
- La somme des scores finaux des 4 joueurs sur toute la partie vaut **0**.

## 7. Paramètres de configuration (pas en dur dans le code)

```
HEARTS_LEAD_FORBIDDEN_CONTRACTS = [roi_de_coeur, coeurs, salade]
HEARTS_LEAD_ALLOWED_IF_ONLY_HEARTS = true
REUSSITE_SCORES = [200, 120, 0, 0]
REUSSITE_ACE_REPLAY = true
REUSSITE_FORBIDDEN_OPENING_RANKS = [A, 7]
REUSSITE_ENDS_AFTER_FINISHERS = 2
ANNOUNCER_ROTATION = "all_contracts_in_a_row"   # ou "per_deal"
```

## 8. Décisions ouvertes

- [ ] Le 7 donne-t-il aussi un rejeu, comme l'As (fin de la séquence vers le bas) ?
- [ ] Le 10 est bien dans le jeu de 32 cartes ?
- [ ] Qui mélange les donnes d'une série (proposition : le joueur qui précède l'annonceur) ?
- [ ] Peut-on attaquer à cœur dans la salade ?
- [ ] Égalité au classement final : acceptée ou départage ?
