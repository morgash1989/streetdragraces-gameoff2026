extends SceneTree
## Vérifie la traduction anglaise (locale/en.po), dont les clés sont les textes français :
## - textes du jeu sans traduction : tr("…") des scripts, `text` des scènes, titres,
##   descriptions et noms des .tres ;
## - traductions qui ne correspondent plus à aucun texte du jeu (texte français modifié).
## Lancer : godot --headless --path . --script res://tools/check_translations.gd

const PO := "res://locale/en.po"
const DIRS := ["res://scenes/", "res://autoload/", "res://data/"]
## Textes de scène remplacés par le script avant affichage, ou identiques dans les deux langues.
const IGNORED := [
	"0.000 s", "0 m", "0 pts  ×0.0", "0 km/h", "Argent : 0 $", "Niveau max ouvert : 1",
	"Mise : 0 $", "Course", "STREET DRAG RACES", "GitHub Game Off 2026", "OPTIONS",
	"Player",
]


func _initialize() -> void:
	var translation: Translation = load(PO)
	var known := {}
	for message in translation.get_message_list():
		known[message] = true
	var used := {}
	var problems := PackedStringArray()
	var tr_call := RegEx.create_from_string("tr\\(\"((?:[^\"\\\\]|\\\\.)*)\"\\)")
	var scene_text := RegEx.create_from_string("(?m)^(?:text|title|description|display_name) = \"((?:[^\"\\\\]|\\\\.)*)\"")
	for path in _files():
		var content := FileAccess.get_file_as_string(path)
		var found: Array[String] = []
		if path.ends_with(".gd"):
			for match in tr_call.search_all(content):
				found.append(match.get_string(1).c_unescape())
			# Constantes passées à tr() ailleurs (ENDLESS_DESCRIPTION…) : on les compte si connues.
			for message in known:
				if content.contains("\"%s\"" % _gd_escape(message)):
					used[message] = true
		else:
			for match in scene_text.search_all(content):
				found.append(match.get_string(1).c_unescape())
		for text in found:
			used[text] = true
			if text.is_empty() or IGNORED.has(text) or known.has(text):
				continue
			problems.append("%s : pas de traduction pour « %s »." % [path, text.c_escape()])
	for message: String in known:
		if message != "" and not used.has(message):
			problems.append("%s : « %s » ne correspond plus à aucun texte du jeu." % [PO.get_file(), message.c_escape()])
	for problem in problems:
		printerr(problem)
	print("%d message(s) traduit(s), %d problème(s)." % [known.size(), problems.size()])
	quit(1 if problems.size() > 0 else 0)


func _files() -> PackedStringArray:
	var found := PackedStringArray()
	for dir in DIRS:
		found.append_array(_files_in(dir))
	return found


func _files_in(dir: String) -> PackedStringArray:
	var found := PackedStringArray()
	for entry in DirAccess.get_files_at(dir):
		if entry.get_extension() in ["gd", "tscn", "tres"]:
			found.append(dir + entry)
	for sub in DirAccess.get_directories_at(dir):
		found.append_array(_files_in(dir + sub + "/"))
	return found


## Texte tel qu'écrit entre guillemets dans un script (c_escape() échappe aussi les apostrophes).
func _gd_escape(text: String) -> String:
	return text.replace("\\", "\\\\").replace("\n", "\\n").replace("\"", "\\\"")
