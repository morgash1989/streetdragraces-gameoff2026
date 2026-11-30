class_name UpgradeData
extends Resource
## Amélioration de la voiture du joueur, achetée niveau par niveau au garage.
## Pour en ajouter une : créer un .tres et l'ajouter à GameState.upgrades.
## Chaque course gagnée (contre-la-montre compris) ouvre un niveau de plus à l'achat, pour
## toutes les améliorations : voir GameState.upgrade_cap().

## Caractéristique de CarData modifiée. Les `steps` des niveaux achetés s'additionnent (total) :
## - MASS : mass - total (kg)
## - GEARBOX : total rapports de plus, chacun dans la même progression que les deux derniers
##   (plus long que le précédent : plus de vitesse de pointe, moins de force)
## - SHIFT_WINDOW : zones de départ et de passage parfait élargies de total tr/min (moitié de
##   chaque côté, bornées à max_rpm)
enum Stat { MASS, GEARBOX, SHIFT_WINDOW }

## Clé de sauvegarde : ne pas la changer une fois le jeu distribué.
@export var id := &"upgrade"
@export var display_name := "Amélioration"
@export_multiline var description := ""
@export var stat := Stat.MASS
## Prix de chaque niveau ($). Le nombre d'entrées fixe le niveau max.
@export var costs := PackedInt32Array([200, 400, 800])
## Effet de chaque niveau, une entrée par niveau (unité selon `stat`).
@export var steps := PackedFloat32Array([0.0, 0.0, 0.0])
## Numéro du premier niveau vendu : les niveaux d'avant n'existent pas pour cette amélioration.
## Avec 3, le premier achat est le niveau 3 et demande GameState.upgrade_cap() ≥ 3.
@export_range(1, 10) var first_level := 1


## Nombre d'achats possibles (`costs.size()`).
func max_level() -> int:
	return costs.size()


## Numéro du niveau atteint après `bought` achats (0 s'il n'y en a aucun).
func level_number(bought: int) -> int:
	return first_level - 1 + bought if bought > 0 else 0


## Numéro du niveau vendu après `bought` achats : c'est aussi le GameState.upgrade_cap()
## qu'il demande.
func next_level_number(bought: int) -> int:
	return first_level + bought


## Prix du niveau suivant, -1 s'il est déjà au max.
func next_cost(level: int) -> int:
	return costs[level] if level < costs.size() else -1


## Somme des effets des `level` premiers niveaux.
func total(level: int) -> float:
	var sum := 0.0
	for i in mini(level, steps.size()):
		sum += steps[i]
	return sum


## Applique `level` niveaux de l'amélioration à `car` (à dupliquer avant : modifié sur place).
func apply(car: CarData, level: int) -> void:
	if level <= 0:
		return
	var amount := total(level)
	match stat:
		Stat.MASS:
			car.mass -= amount
		Stat.GEARBOX:
			# Copie : Resource.duplicate() partage le tableau avec la voiture d'origine.
			var speeds := car.gear_top_speeds_kmh.duplicate()
			for i in roundi(amount):
				if speeds.size() >= 2:
					speeds.append(speeds[-1] * speeds[-1] / speeds[-2])
			car.gear_top_speeds_kmh = speeds
		Stat.SHIFT_WINDOW:
			var half := amount / 2.0
			car.perfect_shift_min_rpm -= half
			car.perfect_shift_max_rpm = minf(car.perfect_shift_max_rpm + half, car.max_rpm)
			car.launch_min_rpm -= half
			car.launch_max_rpm = minf(car.launch_max_rpm + half, car.max_rpm)


## Effet affiché au garage pour `level` niveaux, appliqués à la voiture de base.
func describe(base: CarData, level: int) -> String:
	var car: CarData = base.duplicate()
	apply(car, level)
	match stat:
		Stat.MASS:
			return tr("Poids : %d kg") % roundi(car.mass)
		Stat.GEARBOX:
			return tr("%d rapports, %d km/h max") % [car.gear_count(), roundi(car.gear_top_speeds_kmh[-1])]
		Stat.SHIFT_WINDOW:
			return tr("Zone parfaite : %d tr/min, zone de départ : %d tr/min") % [roundi(car.perfect_shift_max_rpm - car.perfect_shift_min_rpm), roundi(car.launch_max_rpm - car.launch_min_rpm)]
	return ""
