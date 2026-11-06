extends SceneTree
## Génère les textures de lumière des phares avant (.png) pour PointLight2D.
## Blanc pur avec dégradé d'alpha : la couleur se règle sur la lumière.
##
## Lancer depuis la racine du projet :
##   godot --headless --script res://tools/generate_light_textures.gd
##   godot --headless --import
## (ou rouvrir l'éditeur, qui importe les .png tout seul).
##
## headlight_beam.png : cône orienté vers le haut (-Y, l'avant de la voiture),
## sommet au milieu du bord bas. Sur la PointLight2D, mettre
## offset = Vector2(0, -BEAM_SIZE.y / 2) pour que le sommet soit sur le phare.
## headlight_glow.png : halo rond, centré, pour le phare lui-même.

const OUT_DIR := "res://textures/lights/"
const BEAM_SIZE := Vector2i(256, 512)
const BEAM_HALF_ANGLE := deg_to_rad(24.0)
const GLOW_SIZE := 128


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_beam().save_png(OUT_DIR + "headlight_beam.png")
	_glow().save_png(OUT_DIR + "headlight_glow.png")
	quit()


func _beam() -> Image:
	var img := Image.create_empty(BEAM_SIZE.x, BEAM_SIZE.y, false, Image.FORMAT_RGBA8)
	var apex := Vector2(BEAM_SIZE.x * 0.5, BEAM_SIZE.y)
	var length := float(BEAM_SIZE.y)
	for y in BEAM_SIZE.y:
		for x in BEAM_SIZE.x:
			var v := Vector2(x + 0.5, y + 0.5) - apex
			var d := v.length() / length
			var angle := absf(atan2(v.x, -v.y))
			# Bords du cône adoucis, avec un point chaud au centre du faisceau.
			var edge := 1.0 - smoothstep(BEAM_HALF_ANGLE * 0.55, BEAM_HALF_ANGLE, angle)
			var core := 1.0 - smoothstep(0.0, BEAM_HALF_ANGLE * 0.6, angle)
			# Atténuation avec la distance ; fondu au sommet pour éviter un point dur.
			var falloff := pow(clampf(1.0 - d, 0.0, 1.0), 1.6)
			var near := smoothstep(0.0, 0.08, d)
			var a := edge * (0.65 + 0.35 * core) * falloff * near
			img.set_pixel(x, y, Color(1, 1, 1, clampf(a, 0.0, 1.0)))
	return img


func _glow() -> Image:
	var img := Image.create_empty(GLOW_SIZE, GLOW_SIZE, false, Image.FORMAT_RGBA8)
	var center := Vector2.ONE * GLOW_SIZE * 0.5
	for y in GLOW_SIZE:
		for x in GLOW_SIZE:
			var d := (Vector2(x + 0.5, y + 0.5) - center).length() / (GLOW_SIZE * 0.5)
			var a := pow(clampf(1.0 - d, 0.0, 1.0), 2.2)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return img
