# Street Drag Races — Architecture du projet

Ce document décrit le rôle de chaque scène et de chaque script, et détaille leurs fonctions.

Godot 4.7, GDScript, 2D vue de dessus, résolution de base 1280×720.

---

## Sommaire

1. [Vue d'ensemble](#vue-densemble)
2. [Autoloads](#autoloads)
   - [GameState](#gamestate--autoloadgame_stategd)
   - [SceneManager](#scenemanager--autoloadscene_managergd)
3. [Données (Resources)](#données-resources)
   - [CarData](#cardata--datacar_datagd)
   - [LevelData](#leveldata--datalevel_datagd)
   - [UpgradeData](#upgradedata--dataupgrade_datagd)
   - [Fichiers .tres](#fichiers-tres)
4. [Voitures](#voitures--scenescars)
   - [car.tscn / Car](#cartscn--cargd-car)
   - [LaneVehicle](#lanevehicle--lane_vehiclegd)
   - [PlayerInput](#playerinput--player_inputgd)
   - [AIDriver](#aidriver--ai_drivergd)
   - [EngineAudio](#engineaudio--engine_audiogd)
5. [Course](#course--scenesrace)
   - [race.tscn / race.gd](#racetscn--racegd)
   - [Road](#road--roadgd)
   - [Score de la course infinie](#endlessscore--endless_scoregd)
   - [Places de parking](#places-de-parking--parkingspot)
   - [Circulation](#circulation--scenestraffic)
   - [Obstacles](#obstacles--scenesroadsprops)
   - [Tuiles de route](#tuiles-de-route--scenesroads)
   - [Pistes posées à la main](#pistes-posées-à-la-main--roadtrack)
   - [HUD](#hudtscn--hudgd-racehud)
   - [Compte-tours](#tachometergd)
   - [Barre de progression](#race_progressgd)
   - [Compte à rebours](#countdowntscn--countdowngd-countdown)
6. [Écrans d'interface](#écrans-dinterface--scenesui)
7. [Input Map](#input-map)
8. [Sons et générateur](#sons-et-générateur)
9. [Traduction](#traduction)
10. [Ajouter du contenu](#ajouter-du-contenu)

---

## Vue d'ensemble

### Arborescence

```
project.godot
audio/
  engine/              engine_low, engine_mid, engine_high (.wav, boucles)
  sfx/                 shift, backfire, tire_screech (.wav)
autoload/
  game_state.gd        Progression, sauvegarde, réglages
  scene_manager.gd     Changements de scène avec fondu
data/
  car_data.gd          Resource : caractéristiques d'une voiture
  level_data.gd        Resource : définition d'une course
  road_tile_set.gd     Resource : catalogue des tuiles de route
  upgrade_data.gd      Resource : amélioration de la voiture vendue au garage
  cars/                player, rival_rookie, rival_street, rival_boss, torque_default (.tres)
  levels/              level_01 … level_05 (.tres)
  upgrades/            weight, gearbox, clutch (.tres)
  roads/               road_tiles.tres (catalogue utilisé par la course)
scenes/
  cars/                lane_vehicle.gd, car.tscn, car.gd, player_input.gd, ai_driver.gd, engine_audio.gd
  race/                race.tscn, race.gd, road.gd, endless_score.gd, hud.tscn, hud.gd,
                       tachometer.gd, race_progress.gd, countdown.tscn, countdown.gd
  roads/               road_tile.gd, road_track.gd, et les scènes de tuiles rangées par famille (2ways/…)
    lines/             race_line.gd, start_line.tscn, finish_line.tscn
    parking/           parking_spot.gd, parking_spot.tscn
  traffic/             traffic.gd, traffic_car.gd, civil_1.tscn, civil_2.tscn (véhicules civils)
  tracks/              track_01 … track_05 (.tscn) : pistes, une par course
  ui/                  main_menu, level_select, garage, results, options, credits, pause_menu (.tscn + .gd)
tools/
  generate_sfx.gd      Générateur des sons placeholder (à lancer à la main)
  check_road_tiles.gd  Vérifie le catalogue de tuiles et la piste de chaque course
  generate_tracks.gd   Retire les tuiles des pistes avec les règles de la course infinie
  check_translations.gd  Vérifie la traduction anglaise (textes manquants ou obsolètes)
locale/
  en.po                Traduction anglaise (clés = textes français)
ui/
  theme.tres           Thème global (taille de police 26)
```

### Enchaînement des écrans

```
main_menu ──► level_select ──► race ──► results ──► race (rejouer)
    │          (choix mise)      │          ├──────► level_select (sur la course suivante après une victoire)
    │               │            │          └──────► garage
    │               └──► garage  └── pause_menu (superposé) ──► level_select
    ├──► garage (Retour : main_menu ; ouvert ailleurs, Retour : level_select)
    ├──► options
    └──► credits
```

### Boucle de jeu et argent

- **Course tuto** (`level_01`, contre-la-montre sans adversaire) : pas de mise, elle sert juste à débloquer la course suivante. Plus généralement, une course sans adversaire se lance sans mise (`LevelData.has_bet()`).
- **Courses contre adversaire** : on choisit une mise dans `level_select`, entre `min_bet` et `max_bet` de la course. Elle est prise au « GO ! ». Gagner rend la mise doublée et débloque la course suivante. Perdre, abandonner ou recommencer après le départ fait perdre la mise.
- **Mode circulation** (courses avec mise, ouvert une fois la course gagnée ; case « Avec circulation » du choix de la mise) : la même course avec des civils en sens inverse (`Traffic.way`). Victoire : mise triplée (`TRAFFIC_WIN_MULTIPLIER`). Arrivée sans victoire : moitié de la mise rendue (`TRAFFIC_FINISH_REFUND`). Accident (comme en course infinie) : course et mise perdues.
- **Course infinie** (dernier bouton de `level_select`, toujours ouvert) : c'est là qu'on gagne de l'argent. Chaque mètre rapporte des points, multipliés par la vitesse ([EndlessScore](#endlessscore--endless_scoregd)). La course finit en s'arrêtant sur une [place de parking](#places-de-parking--parkingspot) : on encaisse tout. Elle finit aussi sur un accident avec la [circulation](#circulation--scenestraffic), qui retire une partie des gains.
- **Garage** (menu principal, choix des courses, résultats) : l'argent achète des améliorations de la voiture ([UpgradeData](#upgradedata--dataupgrade_datagd)), niveau par niveau. Les victoires ouvrent les niveaux : 1 au départ, +1 par course gagnée au moins une fois (`GameState.upgrade_cap()`). La course utilise `GameState.get_player_car()`, la voiture de base avec les niveaux achetés.

La scène de démarrage est `scenes/ui/main_menu.tscn`. Tous les changements de scène passent par `SceneManager.change_scene()`.

### Principes

- **Données séparées du code.** Les voitures et les courses sont des fichiers `.tres` modifiables dans l'inspecteur. On équilibre le jeu sans toucher au code.
- **Une seule scène de voiture.** Le joueur et l'IA utilisent `car.tscn`. Seul le nœud « pilote » enfant change : `PlayerInput` ou `AIDriver`.
- **Ordre de traitement physique :**

  | Étape | Nœud | Priorité physique |
  |---|---|---|
  | 1 | Pilote (`PlayerInput` / `AIDriver`) | `-1` |
  | 2 | Voitures (`Car`, `TrafficCar`) et circulation (`Traffic`) | `0` |
  | 3 | Course (`race.gd`) | `1` |
  | 4 | Étape du moteur physique : `_integrate_forces` de chaque véhicule, puis chocs | — |

  Le pilote écrit d'abord ses commandes (accélérateur, frein, braquage). Le moteur physique déplace ensuite les véhicules (des `RigidBody2D`) selon le modèle de [LaneVehicle](#lanevehicle--lane_vehiclegd). Les chocs avec le joueur arrivent à la course par le signal `impact`.
- **Coordonnées.** La ligne de départ est en `y = 0`. On avance vers les `y` négatifs : `distance = -position.y / 40`, car 1 mètre vaut 40 pixels (`Road.PX_PER_M`). La distance mesure l'avancée le long de la route, pas le chemin parcouru.
- **Les voies** servent aux tuiles (raccords), à la circulation et à l'adversaire, qui les suivent en braquant. Le joueur conduit librement entre les murs de la route.

---

## Autoloads

Les autoloads sont déclarés dans `project.godot` et accessibles partout par leur nom.

### GameState — `autoload/game_state.gd`

`extends Node`. Garde la progression, l'argent, les réglages et la course en cours. Sauvegarde dans `user://save.cfg`.

**Constantes :** `SAVE_PATH`, `STARTING_MONEY` (0 $ : une nouvelle partie commence sans argent, il se gagne d'abord en course infinie), `TRAFFIC_WIN_MULTIPLIER` (3 : mise triplée en cas de victoire en mode circulation), `TRAFFIC_FINISH_REFUND` (0,5 : part de la mise rendue quand on finit sans gagner en mode circulation).

**Variables**

| Variable | Rôle |
|---|---|
| `levels: Array[LevelData]` | Liste ordonnée des courses (preload des 5 `.tres`). |
| `player_car: CarData` | Voiture du joueur sans améliorations (`data/cars/player.tres`). En course, utiliser `get_player_car()`. |
| `upgrades: Array[UpgradeData]` | Améliorations vendues au garage, dans l'ordre d'affichage (preload des `.tres` de `data/upgrades/`). |
| `won_levels: Array[int]` | Index des courses gagnées au moins une fois (sauvegardé). Une ancienne sauvegarde le déduit de `unlocked_count`. |
| `upgrade_levels` | Dictionnaire `id d'amélioration → niveau acheté` (sauvegardé). |
| `current_level_index` | Index de la course choisie. |
| `endless_mode` | `true` pour une course infinie : route tirée au hasard, sans adversaire ni arrivée. Réglé par `level_select`. |
| `traffic_mode` | `true` pour une course contre adversaire avec circulation. Réglé par `level_select` avec la mise, gardé par « Rejouer ». |
| `unlocked_count` | Nombre de courses débloquées (1 au départ). |
| `best_times` | Dictionnaire `index de course → meilleur temps (s)`. |
| `best_endless_score` | Record de points en course infinie. |
| `money` | Argent du joueur (sauvegardé). |
| `bet` | Mise choisie pour la course en cours. Réglée par `level_select`, prise par `take_bet()`. |
| `last_result` | Résultat de la dernière course, lu par l'écran de résultats. |
| `master_volume`, `fullscreen`, `steering_assist` | Réglages, sauvegardés. `steering_assist` (aide à la conduite, active par défaut) : voir `PlayerInput`. |
| `language` | Langue choisie dans les options (`"fr"`, `"en"`), sauvegardée. `""` = celle du système (`get_language()`). |

**Fonctions**

| Fonction | Description |
|---|---|
| `_ready()` | Charge la sauvegarde puis applique les réglages. |
| `current_level() -> LevelData` | Renvoie la course choisie. L'index est borné pour éviter un dépassement. |
| `has_next_level() -> bool` | `true` s'il existe une course après la course choisie. |
| `is_unlocked(index) -> bool` | `true` si la course `index` est débloquée. |
| `can_afford(level) -> bool` | `true` si la course est sans mise, ou si l'argent couvre sa mise min. |
| `max_bet(level) -> int` | Mise max possible : `max_bet` de la course, borné par l'argent. |
| `take_bet()` | Appelée par la course au « GO ! » : met `bet` à 0 si la course est sans mise (pas d'adversaire), sinon borne `bet` à l'argent disponible, le retire et sauvegarde. Abandonner ensuite ne le rend pas. |
| `has_traffic_mode(index) -> bool` | Le mode circulation de la course est ouvert : course avec mise, déjà gagnée (`won_levels`). |
| `register_result(player_time, opponent_time, won, crashed = false)` | Appelée par la course à l'arrivée, ou après un accident en mode circulation (`player_time` = -1, `crashed`). Met à jour le record si le joueur a fini. Paie : victoire = mise ×2 (×3 en mode circulation) ; arrivée sans victoire en mode circulation = moitié de la mise (`TRAFFIC_FINISH_REFUND`) ; sinon rien. En cas de victoire, note aussi la course dans `won_levels` (ouvre un niveau d'amélioration) et débloque la course suivante. Remplit `last_result` puis sauvegarde. |
| `get_player_car() -> CarData` | Copie de `player_car` avec les niveaux achetés de chaque amélioration. |
| `upgrade_level(upgrade) -> int` | Niveau acheté d'une amélioration (0 par défaut). |
| `upgrade_cap() -> int` | Niveau max achetable : `1 + won_levels.size()`. |
| `can_buy_upgrade(upgrade) -> bool` | Le niveau suivant existe, est ouvert par les victoires, et l'argent suffit. |
| `buy_upgrade(upgrade) -> bool` | Paie et monte d'un niveau si `can_buy_upgrade()`, puis sauvegarde. |
| `register_endless_result(points, distance, earnings, crash_loss, crashed)` | Appelée à la fin d'une course infinie. Ajoute les gains, met à jour le record de points, remplit `last_result` puis sauvegarde. |
| `apply_settings()` | Règle le volume du bus audio principal, passe en plein écran ou en fenêtré si besoin, et règle la langue (`TranslationServer.set_locale()`). |
| `get_language() -> String` | Langue affichée : `language`, sinon le français si le système est en français, sinon l'anglais. |
| `_load_translations()` | Au démarrage : ajoute `locale/en.po` et une traduction française où chaque texte se traduit par lui-même (voir [Traduction](#traduction)). |
| `save_game()` | Écrit la progression, l'argent et les réglages dans `user://save.cfg`. |
| `load_game()` | Relit le fichier s'il existe. Sinon garde les valeurs par défaut. |
| `static format_time(seconds) -> String` | Formate un temps : `"12.345 s"`. |
| `static format_money(amount) -> String` | Formate une somme : `"12 345 $"` en français, `"$12,345"` en anglais (format `"%s $"` traduit). |
| `static format_number(value) -> String` | Entier avec un séparateur tous les trois chiffres : une espace en français, une virgule sinon. |

`register_result()` remplit `last_result` avec les clés suivantes :

| Clé | Contenu |
|---|---|
| `won` | Victoire ou non. |
| `player_time` | Temps du joueur. |
| `opponent_time` | Temps de l'adversaire. Vaut `-1` s'il n'y a pas d'adversaire ou s'il n'a pas fini. |
| `best_time` | Meilleur temps sur cette course. |
| `new_record` | `true` si le joueur vient de battre son record. |
| `bet` | Mise jouée. |
| `crashed` | Course perdue sur un accident (mode circulation). |
| `traffic` | Course jouée en mode circulation. |
| `gain` | Argent gagné ou perdu par rapport à avant la mise (négatif = mise perdue). |

`register_endless_result()` remplit `last_result` avec `crashed`, `points`, `distance` (m), `earnings` (argent gagné), `crash_loss` (argent perdu dans l'accident), `best_score` et `new_record`.

### SceneManager — `autoload/scene_manager.gd`

`extends CanvasLayer`. Change de scène avec un fondu au noir. Il est sur le calque 100 et fonctionne même quand le jeu est en pause.

**Constantes :** `MAIN_MENU`, `LEVEL_SELECT`, `GARAGE`, `RACE`, `RESULTS`, `OPTIONS`, `CREDITS` (chemins des scènes) et `FADE_TIME` (0,25 s).

**Variable :** `garage_back`, l'écran où revient le bouton Retour du garage.

**Fonctions**

| Fonction | Description |
|---|---|
| `_ready()` | Crée le `ColorRect` noir plein écran, transparent au départ. |
| `change_scene(path, fade_out = FADE_TIME)` | Fondu vers le noir en `fade_out` secondes (plus long après un accident), levée de la pause, changement de scène, puis fondu retour en `FADE_TIME`. Pendant le fondu, les clics sont bloqués et les nouveaux appels sont ignorés (`_busy`). |
| `reload_scene()` | Recharge la scène courante. Sert au bouton « Recommencer » et à la touche R. |
| `open_garage()` | Ouvre le garage. Règle `garage_back` : le menu principal si on en vient, sinon le choix des courses. |
| `_fade_to(alpha, duration)` | Tween de l'opacité du fondu. S'utilise avec `await`. |

> Comme un appel pendant un fondu est ignoré, un bouton ne doit rien modifier d'autre avant d'appeler `change_scene`, ou le faire de façon idempotente. Voir le bouton « Choix des courses » dans `results.gd`.

---

## Données (Resources)

### CarData — `data/car_data.gd`

`class_name CarData extends Resource`. Décrit une voiture avec un modèle arcade. Chaque rapport a une vitesse max, et le régime est proportionnel à la vitesse dans le rapport engagé.

**Propriétés exportées**

| Propriété | Rôle |
|---|---|
| `display_name`, `color` | Nom affiché et couleur de carrosserie (placeholder). |
| `mass` | Masse du corps physique (kg, 1200 par défaut), appliquée par `Car.setup()`. Plus lourd accélère moins (`engine_accel × REFERENCE_MASS / mass`) mais se fait moins bousculer dans les chocs. |
| `idle_rpm`, `max_rpm` | Ralenti et régime max (rupteur). |
| `engine_accel` | Accélération en 1ʳᵉ au pic de couple (m/s²). C'est la « puissance » de la voiture. |
| `torque_curve: Curve` | Couple selon le régime. En x : régime / régime max. En y : multiplicateur entre 0 et 1. |
| `drag` | Résistance de l'air : décélération = `drag × vitesse²`. |
| `gear_top_speeds_kmh` | Vitesse max de chaque rapport en km/h. Le nombre d'entrées donne le nombre de rapports. |
| `perfect_shift_min_rpm` / `perfect_shift_max_rpm` | Zone verte : passage de rapport parfait. |
| `launch_min_rpm` / `launch_max_rpm` | Zone bleue : régime de départ idéal. |

**Fonctions**

| Fonction | Description |
|---|---|
| `gear_count() -> int` | Nombre de rapports. |
| `top_speed(gear) -> float` | Vitesse max du rapport, en m/s. |
| `gear_factor(gear) -> float` | Démultiplication relative : 1,0 en 1ʳᵉ, puis plus faible à chaque rapport (moins de force, plus de vitesse). |
| `torque_at(rpm) -> float` | Multiplicateur de couple au régime donné, lu dans la courbe. Renvoie 1,0 s'il n'y a pas de courbe. |

### LevelData — `data/level_data.gd`

`class_name LevelData extends Resource`. Définit une course.

| Propriété | Rôle |
|---|---|
| `title`, `description` | Textes affichés dans le choix de course. |
| `track: PackedScene` | Piste posée à la main (racine `RoadTrack`, voir [Pistes](#pistes-posées-à-la-main--roadtrack)). Sans piste, la course est désactivée dans le menu. |
| `opponent: CarData` | Voiture adverse. Si elle est vide, la course est un contre-la-montre. |
| `opponent_skill` | Niveau de l'IA, de 0 à 1. |
| `target_time` | Temps à battre, en contre-la-montre uniquement. |
| `min_bet`, `max_bet` | Mise min et max ($). Ignorées sans adversaire : la course se joue sans mise (`has_bet()`). Sans assez d'argent pour la mise min, la course est désactivée dans le menu. |
| `traffic_density` | Pas encore utilisé : la circulation n'existe qu'en course infinie. |

| Fonction | Description |
|---|---|
| `get_distance_m() -> float` | Distance de la course, lue sur la piste (écart entre les lignes de départ et d'arrivée). La piste est instanciée une fois, puis la valeur est gardée en cache. |

### UpgradeData — `data/upgrade_data.gd`

`class_name UpgradeData extends Resource`. Amélioration de la voiture du joueur, achetée niveau par niveau au garage.

| Propriété | Rôle |
|---|---|
| `id` | Clé de sauvegarde (`GameState.upgrade_levels`). Ne plus la changer une fois le jeu distribué. |
| `display_name`, `description` | Textes du garage. |
| `stat` | Caractéristique de `CarData` modifiée (voir ci-dessous). |
| `costs` | Prix de chaque achat ($), une entrée par niveau vendu. Le nombre d'entrées fixe le nombre d'achats : une amélioration peut en avoir moins que les autres. |
| `steps` | Effet de chaque niveau vendu, une entrée par niveau. Les effets des niveaux achetés s'additionnent (`total`). |
| `first_level` | Numéro du premier niveau vendu (1 par défaut). Les niveaux d'avant n'existent pas pour cette amélioration : avec 3, le premier achat est le niveau 3 et demande `GameState.upgrade_cap()` ≥ 3, soit 2 victoires. |

Le n-ième achat (n à partir de 0) est le niveau `first_level + n`, ouvert quand `GameState.upgrade_cap()` l'atteint. `GameState.upgrade_levels` compte les achats, pas les numéros de niveau.

| `stat` | Effet des niveaux achetés (`total` = somme de leurs `steps`) |
|---|---|
| `MASS` | `mass - total` (kg). |
| `GEARBOX` | `total` rapports de plus, chacun dans la même progression que les deux derniers (vitesse du dernier × dernier / avant-dernier). Le nouveau rapport est plus long : plus de vitesse de pointe, moins de force. Les autres rapports ne changent pas. |
| `SHIFT_WINDOW` | Zones de départ et de passage parfait élargies de `total` tr/min (moitié de chaque côté, bornées à `max_rpm`). |

| Fonction | Description |
|---|---|
| `max_level() -> int` | Nombre d'achats possibles (`costs.size()`). |
| `level_number(bought) -> int` | Numéro du niveau atteint après `bought` achats (0 sans achat). |
| `next_level_number(bought) -> int` | Numéro du niveau vendu après `bought` achats, et donc `upgrade_cap()` qu'il demande. |
| `next_cost(level) -> int` | Prix de l'achat suivant, -1 au max. |
| `total(level) -> float` | Somme des `steps` des `level` premiers niveaux. |
| `apply(car, level)` | Applique les niveaux à `car`, modifiée sur place (à dupliquer avant). |
| `describe(base, level) -> String` | Effet affiché au garage, par exemple « Poids : 1200 kg ». |

### Fichiers .tres

| Fichier | Contenu |
|---|---|
| `data/cars/torque_default.tres` | Courbe de couple partagée par toutes les voitures : 0,45 au ralenti, pic à 75 % du régime, 0,8 au rupteur. |
| `data/cars/player.tres` | « Ta caisse », orange, 5 rapports, 1300 kg (les rivaux sont à 1200 kg). |
| `data/cars/rival_rookie.tres` | « Le Rookie », bleu, moins puissant. |
| `data/cars/rival_street.tres` | « Vipère », violet. |
| `data/cars/rival_boss.tres` | « Le Boss », jaune, 6 rapports. |

| Course | Titre | Piste | Distance | Adversaire | Mise |
|---|---|---|---|---|---|
| `level_01.tres` | Premier run (tuto) | `track_01.tscn` | 402 m | Aucun : contre-la-montre en 13 s | Sans mise |
| `level_02.tres` | Le Rookie | `track_02.tscn` | 402 m | Rookie, niveau 0,4 | 100 – 400 $ |
| `level_03.tres` | Boulevard de nuit | `track_03.tscn` | 402 m | Vipère, niveau 0,6 | 200 – 800 $ |
| `level_04.tres` | Le demi-mile | `track_04.tscn` | 804 m | Vipère, niveau 0,75 | 400 – 1 500 $ |
| `level_05.tres` | Le Boss du quartier | `track_05.tscn` | 804 m | Boss, niveau 0,9 | 800 – 3 000 $ |

Les pistes sont générées par `tools/generate_tracks.gd` avec les règles de la course infinie (voir [Pistes](#pistes-posées-à-la-main--roadtrack)) : départ à 720 px du bas, tuiles tirées dans le catalogue.

| Amélioration | `stat` | Effet de chaque niveau (`steps`) | Prix (`costs`) |
|---|---|---|---|
| `weight.tres` — Allègement | `MASS` | -100 / -50 / -50 / -25 / -25 kg (1300 → 1050 kg) | 150 / 300 / 600 / 1 200 / 2 400 $ |
| `gearbox.tres` — Boîte de vitesses | `GEARBOX` | Niveau 3 seulement (`first_level` = 3) : swap 6 vitesses, +1 rapport (274 km/h max) | 2 000 $ |
| `clutch.tres` — Embrayage | `SHIFT_WINDOW` | +50 / +50 / +50 / +20 / +20 tr/min | 150 / 300 / 600 / 1 000 / 1 600 $ |

---

## Voitures — `scenes/cars/`

### car.tscn / car.gd (`Car`)

**Scène**

```
Car (RigidBody2D, car.gd, mass 1200)
├─ Visual (Node2D)
│  ├─ HeadLights, BrakeLights ← PointLight2D des phares et des feux
│  ├─ Braking                 ← feux stop, visibles quand on freine
│  ├─ body                    ← Sprite2D teinté par CarData.color
│  └─ body_details, tailLight
├─ Hitbox (CollisionShape2D)  ← carrosserie, 62 × 168
└─ EngineAudio (Node2D, engine_audio.gd)   ← sons de la voiture
```

`car.gd` utilise `Visual/body` (la couleur) et `Visual/Braking` (feux stop).

**Script :** `class_name Car extends LaneVehicle`. Le moteur et la boîte de vitesses donnent la vitesse d'avancée. Le moteur physique fait le reste : adhérence, braquage et chocs ([LaneVehicle](#lanevehicle--lane_vehiclegd)). La voiture ne lit aucune entrée elle-même : un nœud pilote enfant remplit `throttle`, `brake` et `steer` à chaque frame et appelle les méthodes publiques.

**Signal :** `feedback(kind: Feedback)`, émis après un départ ou un passage de rapport.

**Enum `Feedback`**

| Valeur | Événement |
|---|---|
| `PERFECT_SHIFT` | Passage dans la zone verte. |
| `GOOD_SHIFT` | Passage jusqu'à 800 tr/min sous la zone verte. |
| `EARLY_SHIFT` | Passage trop tôt. |
| `LATE_SHIFT` | Passage trop tard. |
| `PERFECT_LAUNCH` | Départ dans la zone bleue. |
| `WHEELSPIN` | Départ à un régime trop haut (patinage). |
| `BOG` | Départ à un régime trop bas (départ mou). |

**Constantes d'équilibrage**

| Constante | Rôle |
|---|---|
| `PERFECT_SHIFT_TIME`, `GOOD_SHIFT_TIME`, `BAD_SHIFT_TIME` | Temps sans puissance pendant un passage de rapport : 0,1 / 0,2 / 0,3 s. |
| `GOOD_SHIFT_MARGIN` | 800 tr/min sous la zone parfaite qui comptent encore comme « bien ». |
| `FREE_REV_UP`, `FREE_REV_DOWN` | Vitesse de montée et de descente du régime avant le départ. |
| `BRAKE_DECEL`, `COAST_DECEL` | Décélération au frein et quand on lâche l'accélérateur. |
| `REVERSE_SPEED`, `REVERSE_ACCEL` | Marche arrière en gardant le frein à l'arrêt : 4 m/s max, 3 m/s². Utile pour se dégager d'un mur ou d'un obstacle. |

**État public :** `data`, `throttle`, `brake`, `gear` (0 = 1ʳᵉ), `rpm`, `launched`, `finished`, plus ceux de `LaneVehicle` (`road`, `steer`, `speed`, `distance`, `lane`…).

**Fonctions publiques**

| Fonction | Description |
|---|---|
| `setup(car_data, track, start_lane)` | Initialise la voiture : données, route, régime au ralenti, position sur la ligne de départ dans l'axe de sa voie, et couleur de carrosserie. |
| `launch()` | Appelée au « GO ! ». Juge le départ selon le régime à cet instant et donne un multiplicateur de puissance temporaire. |
| `finish()` | Marque la voiture comme arrivée : elle freine doucement, roues droites, et n'accepte plus de commandes. |
| `crash()` | Accident avec la circulation : la voiture est figée (`freeze`) telle quelle, pour qu'on voie le choc. |
| `shift_up()` | Passe le rapport supérieur et juge le passage selon le régime. Ignorée avant le départ, après l'arrivée, pendant un passage en cours ou au dernier rapport. |
| `shift_down()` | Rétrograde. Refusée si la vitesse dépasse la vitesse max du rapport inférieur, pour éviter un sur-régime. Coûte toujours 0,3 s sans puissance. |

Effet de `launch()` selon le régime :

| Régime au « GO ! » | Puissance | Feedback |
|---|---|---|
| Au-dessus de la zone bleue | × 0,6 pendant 0,8 s | `WHEELSPIN` |
| Dans la zone bleue | × 1,3 pendant 0,8 s | `PERFECT_LAUNCH` |
| En dessous | × 0,75 pendant 0,6 s | `BOG` |

Un passage parfait avec `shift_up()` donne en plus un boost de × 1,2 pendant 0,6 s.

**Fonctions internes**

| Fonction | Description |
|---|---|
| `_physics_process(delta)` | Si la voiture a fini, force le frein et remet les roues droites. Avant le départ, appelle `_free_rev`. Allume les feux stop si on freine. |
| `_update_speed(step)` | Appelée par `LaneVehicle` à chaque étape physique : `_drive` après le départ, vitesse nulle avant (freins serrés sur la ligne). |
| `_free_rev(delta)` | Avant le départ, le régime suit l'accélérateur : ralenti à 0 %, rupteur à 100 %, avec une inertie. |
| `_drive(delta)` | Modèle moteur, détaillé ci-dessous. Part de la vitesse d'avancée réelle, chocs compris. |
| `_set_power(mult, duration)` | Applique un multiplicateur de puissance temporaire (départ ou passage parfait). |

Étapes de `_drive(delta)` :

1. Décompte des minuteries de passage et de puissance.
2. En marche arrière (frein maintenu à l'arrêt), ou si un choc a repoussé la voiture en arrière : régime au ralenti, et vitesse vers `-REVERSE_SPEED × frein`, ou vers 0 dès qu'on accélère. On s'arrête là.
3. Calcul du régime : `vitesse / vitesse max du rapport × régime max`.
4. Au rupteur, aucune puissance : l'aiguille rebondit.
5. Sinon, hors passage de rapport, accélération : `engine_accel × gear_factor × couple(régime) × accélérateur × multiplicateur`.
6. On retranche ensuite la traînée, le frein et la décélération en roue libre, puis on intègre la vitesse.

Le moteur physique reproduit exactement ce modèle : 402 m en 12,30 s pour le modèle seul, contre 12,28 s en course, avec des passages au début de la zone verte.

### LaneVehicle — `lane_vehicle.gd`

`class_name LaneVehicle extends RigidBody2D`. Base commune de `Car` et `TrafficCar` : un véhicule vu de dessus, déplacé par le moteur physique. L'avant pointe vers les y négatifs (rotation 0 = vers le haut). La scène doit avoir une ou plusieurs `CollisionShape2D` en enfants directs : la carrosserie. On la dessine un peu plus petite que le sprite, pour qu'un choc se voie toujours à l'écran. Elle fait 62 × 168 dans `car.tscn` (sprite de 68 × 175) , 62 × 145 dans `civil_1.tscn` et 62 × 173 dans `civil_2.tscn`. Menu Débogage → Formes de collision visibles pour la voir en jeu.

Au `_ready`, le corps est réglé pour une vue de dessus : pas de gravité, pas d'amortissement (les vitesses sont gérées ici), pas de mise en veille, contacts signalés. La masse (`mass`) se règle dans la scène : elle décide qui pousse qui.

**À chaque étape physique** (`_integrate_forces`) :

1. **Chocs :** l'écart entre la vitesse laissée à l'étape précédente et celle rendue par le moteur physique mesure le choc. Au-dessus de `IMPACT_MIN` (1 m/s), `impact(other, delta_v)` est émis pour chaque corps touché.
2. **Mesures :** vitesse d'avancée (`speed`), glissement latéral, `distance` et voie la plus proche (`lane`).
3. **Avancée :** la sous-classe calcule la nouvelle vitesse d'avancée (`_update_speed`).
4. **Adhérence :** le glissement latéral est freiné jusqu'à `grip`. Un choc plus fort pousse la voiture de côté, ou la fait partir en travers.
5. **Braquage :** `steer` donne une vitesse de rotation. Elle est nulle à l'arrêt et pleine à partir de `STEER_FULL_SPEED` (8 m/s), puis diminue avec la vitesse (÷ (1 + vitesse / `STEER_FALLOFF_SPEED`)). La rotation réelle la rejoint à `STEER_RESPONSE`, ce qui stabilise aussi la voiture après un choc qui l'a fait tourner.

| Propriété | Rôle |
|---|---|
| `grip` (export) | Décélération latérale max que les pneus encaissent (20 m/s²). |
| `steer_rate` (export) | Vitesse de rotation à plein braquage, à basse vitesse (1,6 rad/s). |
| `steer` | Braquage, -1 (gauche) à +1 (droite), rempli par le pilote. |
| `speed` | Vitesse d'avancée (m/s), négative en marche arrière. |
| `distance` | Avancée depuis la ligne de départ, le long de la route (m). |
| `way` | Voies suivies : `ANY` (pilotes, toutes les voies, en montant), `UP` ou `DOWN` (civils, seulement les voies de ce sens ; `DOWN` roule vers le bas). |
| `lane` | Voie la plus proche, à cette étape (du sens `way`). Les indices sont propres à chaque tuile. |
| `hitbox_shapes`, `hitbox_size` | Formes de la carrosserie, et leur taille sans rotation : la circulation s'en sert pour garder ses distances. |

| Fonction | Description |
|---|---|
| `lane_steer() -> float` | Braquage pour suivre sa voie : vise le point de la voie à `LANE_LOOKAHEAD_TIME` (0,5 s) de route devant, dans son sens de marche, et au moins `LANE_LOOKAHEAD_MIN` (200 px), via `Road.lane_x_ahead`. Sert à l'adversaire et aux civils. |
| `up_sign() -> float` | +1 si le véhicule roule vers le haut, -1 en sens inverse (`way == DOWN`). |
| `_place(track, start_lane, start_distance)` | Pose le véhicule à l'arrêt sur une voie, dans son axe et tourné dans son sens de marche, à une distance donnée de la ligne de départ. |
| `_update_speed(step)` | À remplacer : nouvelle valeur de `speed`. |

### PlayerInput — `player_input.gd`

`class_name PlayerInput extends Node`. Pilote du joueur, à placer en enfant d'une `Car`.

| Fonction | Description |
|---|---|
| `_ready()` | Met la priorité physique à `-1` pour passer avant la voiture. |
| `_physics_process(delta)` | Copie la force des actions `accelerate` et `brake` dans la voiture (analogique à la manette). `lane_left` / `lane_right` donnent le braquage (`steer`) : analogique au stick, plein tant que la touche est enfoncée au clavier. Direction au neutre et `GameState.steering_assist` actif, braque avec `_assist_steer()`. Sur appui, appelle `shift_up` ou `shift_down`. |
| `_assist_steer() -> float` | Aide à la conduite : braquage qui réaligne la voiture vers le haut (sens de la course), proportionnel à l'écart d'angle (`ASSIST_STEER_GAIN` = 3 par rad), inversé en marche arrière. |

### AIDriver — `ai_driver.gd`

`class_name AIDriver extends Node`. Pilote IA, à placer en enfant d'une `Car`. `skill` (de 0 à 1) règle sa précision : à 0, l'erreur sur le régime visé peut atteindre ±1500 tr/min ; à 1, elle est nulle.

| Fonction | Description |
|---|---|
| `_ready()` | Priorité physique `-1`. |
| `_physics_process(delta)` | Avant le départ, choisit une fois un régime de départ visé et dose l'accélérateur pour le maintenir. Après le départ, accélère à fond, braque pour suivre sa voie (`lane_steer()`) et passe le rapport en atteignant son régime visé (au plus tard 200 tr/min avant le rupteur), puis vise un nouveau régime. |
| `_aim(zone_min, zone_max) -> float` | Renvoie un régime visé : le centre de la zone plus une erreur aléatoire de `(1 - skill) × 1500` au maximum. |

L'IA reste sur sa voie et ne freine jamais. Le joueur peut la pousser : poussée hors de sa voie, elle y revient.

### EngineAudio — `engine_audio.gd`

`class_name EngineAudio extends Node2D`. Sons d'une voiture, en enfant de `Car` dans `car.tscn`. Le joueur et l'adversaire ont donc chacun le leur. Les lecteurs sont des `AudioStreamPlayer2D` créés en code : le son de l'adversaire baisse quand il s'éloigne de la caméra.

**Principe du moteur :** trois boucles sont enregistrées à 1500, 3500 et 6000 tr/min. Elles jouent en permanence. Chacune est accélérée ou ralentie (`pitch_scale = régime / régime de la boucle`) et seules les deux boucles qui encadrent le régime sont audibles, avec un fondu entre elles. Le volume monte avec l'accélérateur et avec le régime.

**Propriétés exportées** (modifiables dans l'inspecteur, sur le nœud `EngineAudio` de `car.tscn`) :

| Propriété | Rôle |
|---|---|
| `engine_streams` | Boucles moteur, du bas au haut régime. |
| `engine_rpms` | Régime auquel chaque boucle a été enregistrée. Une valeur par boucle, dans le même ordre. |
| `shift_stream`, `backfire_stream`, `screech_stream` | Passage de rapport, pétarade, crissement de pneus. |
| `volume_db` | Volume général de la voiture. `race.gd` le met à -4 dB pour l'adversaire. |

**Constantes :** `IDLE_LOUDNESS` (volume pied levé), `THROTTLE_SMOOTHING`, `LIMITER_POPS_PER_SECOND`, `LIFT_POP_MIN_RPM`, `MAX_QUEUED_POPS`.

**Quand chaque son se déclenche**

| Son | Déclencheur |
|---|---|
| Moteur | Toujours, dès que la voiture a des données. Avant le départ, il suit le régime à vide : on entend le joueur faire monter les tours. |
| Passage de rapport | Quand `car.gear` change. Plus faible en rétrogradant. Une chance sur deux d'ajouter une pétarade en montant. |
| Pétarades | Accélérateur lâché d'un coup au-dessus de 4500 tr/min (2 à 4 pétarades, donc aussi à l'arrivée), ou au rupteur pied au plancher (au hasard). |
| Crissement | Départ `WHEELSPIN` : fort, 1,2 s. Départ `PERFECT_LAUNCH` : court et discret. |

**Fonctions**

| Fonction | Description |
|---|---|
| `_ready()` | Crée et lance les lecteurs des boucles (muets au départ), crée les lecteurs de bruitages et écoute le signal `feedback` de la voiture. Les pétarades passent par un `AudioStreamRandomizer` qui varie la hauteur et le volume à chaque tir. |
| `_process(delta)` | Lisse l'accélérateur, puis met à jour le moteur, les passages de rapport et les pétarades. |
| `_update_engine()` | Règle la hauteur et le volume de chaque boucle selon le régime et l'accélérateur. |
| `_layer_weight(i, rpm) -> float` | Poids de la boucle `i` : fondu à puissance constante (cos/sin) entre les deux boucles qui encadrent le régime. |
| `_update_gear()` | Détecte un changement de rapport et joue le son de passage. |
| `_update_pops(delta)` | Ajoute des pétarades à la file selon les déclencheurs, puis les joue espacées de 60 à 160 ms. |
| `_queue_pops(count)` | Ajoute des pétarades à jouer (4 au maximum en attente). |
| `_on_car_feedback(kind)` | Joue le crissement au départ selon la qualité du départ. |
| `_play_screech(db, duration)` | Joue le crissement puis l'éteint en fondu. |
| `_add_player(stream) -> AudioStreamPlayer2D` | Crée un lecteur enfant pour le son donné. |

---

## Course — `scenes/race/`

### race.tscn / race.gd

**Scène**

```
Race (Node2D, race.gd)
├─ Road (road.gd)
├─ Traffic (traffic.gd)          ← circulation, course infinie seulement
├─ EndlessScore (endless_score.gd)
├─ Opponent (car.tscn)
│  └─ AIDriver
├─ Player (car.tscn)
│  └─ PlayerInput
├─ Background (CanvasLayer -100)  ← fond noir, fixe à l'écran
├─ Camera2D
└─ UI (CanvasLayer)
   ├─ HUD (hud.tscn)
   ├─ Countdown (countdown.tscn)
   └─ PauseMenu (pause_menu.tscn)
```

**Script :** prépare la course à partir de `GameState.current_level()`, ou une course infinie si `GameState.endless_mode`. Gère le compte à rebours et la fin de course, puis envoie vers les résultats.

- **Course de niveau** : la mise est prise au « GO ! », la course finit à la ligne d'arrivée, ou sur un accident (course et mise perdues).
- **Course infinie** : `level` vaut `null` et `road.finish_distance` vaut `INF`. La circulation est lancée et le score compté à chaque frame. La course finit à l'arrêt sur une `ParkingSpot`, ou sur un accident.
- **Accident** (tous les modes) : un choc qui change la vitesse du joueur d'au moins `crash_speed_kmh` contre un véhicule civil (en dessous, « FROTTEMENT » s'affiche, sans conséquence), ou d'au moins `solid_crash_speed_kmh` contre un décor solide : bâtiment ou feu tricolore (groupe `SOLID_GROUP`). La variation de vitesse vaut à peu près la vitesse d'un choc de face, et beaucoup moins quand on longe le bâtiment. Les murs de bord de route et les obstacles ne causent jamais d'accident.

**Machine à états :** `COUNTDOWN` → `RACING` → `FINISHED`.

**Voies de départ :** choisies par position. L'adversaire prend la voie montante la plus proche du centre (`Road.nearest_lane(0, 0, Way.UP)`) et le joueur celle à sa gauche (`Road.next_lane`), en sens inverse sur une route à deux voies. Seul (course infinie), le joueur part sur la voie montante.

**Constantes**

| Constante | Rôle |
|---|---|
| `CAMERA_LEAD` | Le joueur est affiché 220 px d'écran sous le centre, quel que soit le zoom : la caméra regarde `CAMERA_LEAD / zoom` px devant lui. |
| `ZOOM_RATE` | Vitesse (3 par s) à laquelle le zoom rejoint sa valeur visée, pour suivre la vitesse sans à-coups. |
| `RESULTS_DELAY` | Attente de 2,5 s entre l'arrivée et l'écran de résultats. |
| `OPPONENT_VOLUME_DB` | Volume du son de l'adversaire (-4 dB), pour que le joueur entende surtout son propre moteur. |
| `ENDLESS_START` | Connecteur de la première tuile en course infinie (`&"2v"`). |
| `PARKED_SPEED` | Sous 0,3 m/s, la voiture est considérée à l'arrêt sur une place de parking. |
| `COLOR_SCRAPE` | Couleur du message « FROTTEMENT ». |
| `SOLID_GROUP` | Groupe du décor solide (`&"solid"`), à mettre sur le `StaticBody2D` qui porte les `CollisionShape2D` : racine de `building.tscn`, `StaticBody2D` de `stoplight_1w.tscn` et `stoplight_2w.tscn`. |
| `CRASH_FADE_TIME` | Après un accident, durée du fondu au noir vers les résultats (3 s). |

**Exports :**

- `crash_speed_kmh` (15 km/h) : variation de vitesse du joueur, dans un choc avec un civil, à partir de laquelle c'est un accident.
- `solid_crash_speed_kmh` (30 km/h) : la même chose contre un décor solide (`SOLID_GROUP`).
- `zoom_stopped` (1,1), `zoom_fast` (0,4), `zoom_fast_kmh` (100 km/h) : zoom de la caméra à l'arrêt et à `zoom_fast_kmh` ou plus. Entre les deux, il suit la vitesse du joueur (en avant comme en arrière).


**Fonctions**

| Fonction | Description |
|---|---|
| `_ready()` | Priorité physique `1`, pour passer après les voitures. Construit la route (`build_endless()` ou `build_track()` avec la piste de la course) et configure les voitures. S'il n'y a pas d'adversaire (contre-la-montre ou course infinie), supprime `Opponent`. En course infinie, lance `Traffic`. Règle le niveau de l'IA, initialise le HUD et lance le compte à rebours. |
| `_process(delta)` | Met à jour la caméra (`_update_camera(delta)`). |
| `_physics_process(delta)` | Fait avancer le chrono une fois la course lancée. Détecte l'arrivée de l'adversaire, puis celle du joueur, qui termine la course. En course infinie, appelle `_update_endless()`. |
| `_unhandled_input(event)` | Touche `restart` (R) : recharge la course. Après le « GO ! », la mise ou les gains en cours sont perdus. |
| `_on_go()` | Reçu au « GO ! » : passe en `RACING`, prend la mise (`GameState.take_bet()`, course de niveau seulement) démarre la circulation s'il y en a (`_with_traffic` : course infinie ou mode circulation ; pas avant, sinon un civil arrivé pendant le compte à rebours bloquerait le joueur sur la ligne) et appelle `launch()` sur les voitures. Abandonner pendant le compte à rebours ne coûte donc rien. |
| `_finish_race()` | Passe en `FINISHED`, décide de la victoire et affiche « VICTOIRE ! » ou « PERDU... ». Après le délai, appelle `GameState.register_result()` puis change de scène vers les résultats. L'enregistrement attend la fin du délai pour prendre en compte un adversaire qui arrive juste après. |
| `_update_endless()` | Ajoute au score les mètres gagnés vers l'avant (reculer ne compte pas) et met à jour le HUD. Si le joueur est arrêté sur une place de parking, la course finit. |
| `_on_player_impact(other, delta_v)` | Reçu (en différé) quand le joueur percute quelque chose, dans tous les modes. Contre un civil : « FROTTEMENT » sous `crash_speed_kmh`, accident au-dessus. Contre un décor solide (`SOLID_GROUP`) : rien sous `solid_crash_speed_kmh`, accident au-dessus. En cas d'accident, le joueur (et le civil) sont figés (`crash()`), puis `_lose_by_crash()` (course de niveau) ou `_end_endless(true)` est appelée. |
| `_lose_by_crash()` | Course de niveau : passe en `FINISHED`, montre l'accident (`_show_crash()`), enregistre une défaite avec `crashed` (mise perdue s'il y en a une) et passe aux résultats par un fondu au noir de `CRASH_FADE_TIME` (3 s). |
| `_show_crash(text)` | Fige la circulation (les autres civils sortent de la simulation et restent en place) et affiche `text`. L'appelant passe ensuite aux résultats par un fondu de `CRASH_FADE_TIME` : on voit l'accident s'éteindre, sans touche à presser. |
| `_is_parked() -> bool` | `true` si le centre du joueur est dans une `ParkingSpot` (groupe `parking_spots`). |
| `_end_endless(crashed)` | Passe en `FINISHED`. Parking : affiche « GARÉ ! » avec le gain, et passe aux résultats après le délai. Accident : `_show_crash()` avec le gain, puis fondu de `CRASH_FADE_TIME` vers les résultats. Appelle `GameState.register_endless_result()` avant de changer d'écran. |
| `_crossing_time(car) -> float` | Instant exact du passage de la ligne, interpolé dans la frame, pour départager deux voitures arrivées dans la même frame. |
| `_update_camera(delta)` | Rapproche le zoom de `_target_zoom()` et centre la caméra sur l'axe de la route, au-dessus du joueur. |
| `_target_zoom() -> float` | Zoom visé à la vitesse actuelle du joueur, entre `zoom_stopped` et `zoom_fast`. |

Le joueur gagne si :

- l'adversaire n'a pas encore fini, ou si son temps est inférieur ou égal à celui de l'adversaire ;
- en contre-la-montre, si son temps est inférieur ou égal à `target_time`.

### Road — `road.gd`

`class_name Road extends Node2D`. Route faite de [tuiles](#tuiles-de-route--scenesroads) empilées vers le haut. Elle se construit de deux façons :

- **Piste posée à la main** (`build_track`) : la scène `RoadTrack` de la course est instanciée et décalée pour que sa ligne de départ soit en y = 0. Après sa dernière tuile, la route continue avec des tuiles tirées au hasard jusqu'à l'arrivée + `FRONT_MARGIN_M`, le temps que les voitures freinent.
- **Course infinie** (`build_endless`) : des tuiles tirées au hasard sont ajoutées au fur et à mesure devant la caméra, et libérées une fois passées derrière. Il reste environ 5 tuiles en mémoire.

Une tuile tirée au hasard entre toujours par le connecteur de sortie de la précédente.

**Constantes :**

- `PX_PER_M` (40) : échelle mètres → pixels, utilisée partout.
- `LANE_WIDTH` (128 px) : largeur de la ligne de départ en course infinie, et écart qui distingue deux voies.
- `FRONT_MARGIN_M` (250 m) : route construite après l'arrivée.
- `ENDLESS_BACK` (720 px) : en course infinie, route sous la ligne de départ.
- `ENDLESS_AHEAD` (1 700 px), `ENDLESS_BEHIND` (500 px) : en course infinie, route préparée au-dessus du haut de l'écran et gardée sous son bas. Le haut et le bas de l'écran suivent le zoom (`visible_half_height()`). `ENDLESS_AHEAD` doit rester plus grand que `Traffic.DESPAWN_AHEAD`.

**Variables :** `tile_set: RoadTileSet` (réglé dans `race.tscn` sur `data/roads/road_tiles.tres`), `finish_distance` (lu sur la piste, `INF` en course infinie).

**Export :** `edge_x` (640 px). Deux murs invisibles (`WorldBoundaryShape2D`) à cette distance de l'axe, pour ne pas sortir de l'écran. Les tuiles peuvent avoir leurs propres murs (`StaticBody2D`) en plus.

| Fonction | Description |
|---|---|
| `build_track(scene)` | Pose une piste faite à la main, puis la prolonge au hasard. La piste est empilée et placée avant d'entrer dans l'arbre : les corps physiques des tuiles (obstacles) gardent la position qu'ils ont en entrant dans la simulation. |
| `build_endless(start)` | Commence une route infinie par le connecteur `start` et pose une ligne de départ à la largeur des voies. |
| `_process(delta)` | Course infinie seulement : ajoute des tuiles devant la caméra et libère celles qui sont derrière. |
| `lane_count_at(y) -> int` | Nombre de voies de la tuile à cette hauteur. |
| `lane_x(lane, y) -> float` | Position X d'une voie à la hauteur y, lue sur sa spline. |
| `lane_way(lane, y) -> RoadTile.Way` | Sens de circulation d'une voie (`UP` ou `DOWN`). |
| `lane_x_ahead(lane, y, ahead) -> float` | Position X de la voie `ahead` px plus loin : vers le haut si `ahead` > 0, vers le bas s'il est négatif. D'une tuile à l'autre, on reprend la voie la plus proche du même sens, comme une voiture. Sert au suivi de voie (`LaneVehicle.lane_steer`) et à la circulation pour voir venir les voies qui se referment. |
| `lane_heading(lane, y) -> float` | Angle de la voie par rapport à la verticale (vers le haut), pour orienter les voitures. `_place` ajoute un demi-tour en sens inverse. |
| `tile_at(y) -> RoadTile` | Tuile qui contient y : la plus proche si y est hors de la route, `null` s'il n'y a aucune tuile. |
| `nearest_lane(x, y, way = ANY) -> int` | Voie de sens `way` la plus proche de x à cette hauteur (tous sens confondus s'il n'y en a aucune dans ce sens). |
| `next_lane(lane, direction, y) -> int` | Voie voisine à gauche (-1) ou à droite (+1). Sert à placer les voitures au départ. |
| `visible_half_height(camera) -> float` (statique) | Demi-hauteur du monde visible à l'écran (px), selon le zoom. Sert aussi à `Traffic`. |
| `_extend_to(y)` | Ajoute des tuiles tirées au hasard jusqu'à dépasser y. S'arrête avec une erreur si aucune tuile n'entre par le connecteur attendu. |

Les tuiles tirées au hasard sont rangées sous un nœud placé avant la piste, pour que les lignes de départ et d'arrivée de la piste restent dessinées par-dessus.

### EndlessScore — `endless_score.gd`

`class_name EndlessScore extends Node`. Score de la course infinie. Chaque mètre rapporte `points_per_m × multiplicateur`, et le multiplicateur vaut `vitesse / reference_speed_kmh`. 1 km à 100 km/h rapporte 1 000 points, à 30 km/h 300. Les points par seconde montent donc avec le carré de la vitesse.

| Propriété exportée | Rôle |
|---|---|
| `reference_speed_kmh` | Vitesse qui donne un multiplicateur de 1 (100 km/h). |
| `points_per_m` | Points par mètre avant multiplicateur (1). |
| `money_per_point` | Argent par point (0,1 : 1 km à 100 km/h rapporte 100 $). |
| `crash_penalty` | Part des gains perdue en cas d'accident (0,5)... |
| `crash_loss_cap` | ... sans dépasser cette somme (500 $). |

| Fonction | Description |
|---|---|
| `add_distance(meters, speed)` | Appelée à chaque frame par la course avec les mètres parcourus et la vitesse (m/s). Met à jour `multiplier` et `points`. |
| `earnings(crashed) -> int` | Argent gagné : `total()`, moins `crash_loss()` si `crashed`. |
| `total() -> int` | Argent gagné sans accident. |
| `crash_loss() -> int` | Perte due à un accident : `crash_penalty` du total, plafonnée à `crash_loss_cap`. |

### Places de parking — `ParkingSpot`

`scenes/roads/parking/parking_spot.tscn` (`parking_spot.gd`, `@tool`), à instancier dans une tuile. S'y arrêter, le centre de la voiture dans le rectangle, termine la course infinie et encaisse les gains. Le joueur conduit librement : elle peut être n'importe où, sur le bas-côté par exemple.

| Propriété | Rôle |
|---|---|
| `size` | Taille du rectangle (150 × 320 px par défaut), centré sur le nœud. |
| `show_marking`, `marking_color` | Marquage au sol dessiné (contour et « P »). À couper si le décor de la tuile le dessine déjà. |

| Fonction | Description |
|---|---|
| `contains(point) -> bool` | `true` si le point (coordonnées globales) est dans la place. Tient compte de la rotation du nœud. |

En jeu, chaque place s'ajoute au groupe `ParkingSpot.GROUP` (`&"parking_spots"`). Une place libérée avec sa tuile disparaît donc toute seule.

Freiner de 200 km/h à 0 prend environ 130 m : une place se prépare de loin, et sa longueur règle la difficulté.

### Circulation — `scenes/traffic/`

**`traffic.gd` (`Traffic`)** : nœud de `race.tscn`, actif seulement après `start(road, player)`, appelé en course infinie. Il doit rester à l'origine, comme la route.

- **Apparition :** un véhicule tous les `spacing_m` mètres (± 50 %) parcourus par la caméra, `SPAWN_AHEAD` (700 px) au-dessus du haut de l'écran. Le haut et le bas de l'écran suivent le zoom (`Road.visible_half_height()`). La voie est tirée au hasard, parmi celles où aucun véhicule ne se trouve à moins de `SPAWN_CLEARANCE`. Sur une voie `Down`, le véhicule roule vers le bas, en sens inverse.
- **Libération :** un véhicule à plus de `DESPAWN_BEHIND` (500 px) sous le bas de l'écran, ou à plus de `DESPAWN_AHEAD` (1 500 px) au-dessus du haut, est libéré.
- **Suivi :** chaque véhicule reçoit une vitesse max (`speed_limit`) pour ne pas rentrer dans un véhicule dont le centre est devant le sien dans son sens de marche, joueur compris. La vitesse de celui de devant est prise dans ce sens : un véhicule qui arrive en face (le joueur sur la voie en sens inverse) compte en négatif, et le civil freine jusqu'à s'arrêter à `SAFE_GAP_M` devant lui, pour se laisser esquiver. Il en tient compte dans quatre cas :
  - le véhicule est sur sa voie ;
  - il est assez près sur le côté pour le toucher ;
  - il est sur la voie qu'il va rejoindre ;
  - il se rabat sur sa voie (seulement s'il roule dans le même sens).

  Les voies sont regardées `LOOKAHEAD` (900 px) plus loin, pour voir venir celles qui se referment. À hauteur égale, celui de derrière recule (`BACK_OFF_RATE`), donc deux véhicules ne s'attendent jamais l'un l'autre. Le joueur, lui, ne cède à personne : c'est à lui d'éviter. Ce suivi gère la vitesse. Les chocs, eux, sont réels : les véhicules se poussent, et un civil poussé hors de sa voie y revient en braquant.

| Export | Rôle |
|---|---|
| `cars` | Scènes de véhicules (racine `TrafficCar`), tirées au hasard. |
| `spacing_m` | Distance moyenne parcourue par la caméra entre deux apparitions (40 m). |

**Variable :** `way`, sens des voies où les véhicules apparaissent (`ANY` par défaut). La course contre adversaire en mode circulation le met à `DOWN` avant `start()` : l'IA adverse suit sa voie montante à fond sans savoir éviter, donc seuls des véhicules en sens inverse apparaissent, et le joueur (qui part sur la voie en sens inverse) les a en face.

| Fonction | Description |
|---|---|
| `start(road, player)` | Active la circulation (si `cars` n'est pas vide). Appelée par la course au « GO ! ». |
| `get_cars() -> Array[TrafficCar]` | Véhicules civils en vie. |

**`traffic_car.gd` (`TrafficCar extends LaneVehicle`)** : véhicule civil (`RigidBody2D`, masse 1 300). Il suit sa voie (`lane_steer()`) à une vitesse de croisière tirée entre `min_speed_kmh` et `max_speed_kmh` (30 à 50 km/h), ou entre `oncoming_min_speed_kmh` et `oncoming_max_speed_kmh` (20 à 35 km/h) en sens inverse, sans dépasser `speed_limit`. Son sens (`way`) est celui de la voie où il apparaît. Il accélère à 3 m/s² et freine à 10 m/s². `body_colors` donne les teintes possibles du sprite `Visual/body`, une tirée au hasard. `crash()` le fige tel quel.

**`civil_1.tscn`, `civil_2.tscn`** : les modèles de véhicules civils (racine `TrafficCar`). `Traffic` en tire un au hasard, à chances égales, dans sa liste `cars` (réglée dans `race.tscn`) à chaque apparition. Pour un nouveau modèle, voir [Ajouter du contenu](#ajouter-du-contenu).

### Obstacles — `scenes/roads/props/`

`obstacle.gd` (`Obstacle extends RigidBody2D`) : obstacle de trottoir, à poser dans une tuile (par exemple sous `Decor`). La voiture qui le percute ralentit selon la masse de l'obstacle, sans jamais causer d'accident. Percuté, il est projeté sur le côté (`knock_side_speed`, `knock_spin`) et ne touche plus rien pendant `knock_time` (0,8 s), le temps de « voler ». Sans ça, une voiture bien droite le pousserait devant elle sur des centaines de mètres.

| Scène | Masse | Effet mesuré |
|---|---|---|
| `cone.tscn` | 15 | À peine sensible. |
| `trash_bin.tscn` | 150 | Environ -14 km/h, percutée vers 150 km/h. |

Les visuels sont des `Polygon2D` placeholder. Pour un obstacle fixe (lampadaire, borne), un `StaticBody2D` suffit : il arrête net la voiture, sans accident.



### Tuiles de route — `scenes/roads/`

**`road_tile.gd` (`RoadTile`, `@tool`)** : racine de chaque scène de tuile.

```
Road2Way0 (Node2D, road_tile.gd)
├─ Decor (Node2D)        ← sprites, props… libre
│  └─ Sprite2D
└─ Lanes (Node2D)
   ├─ Up (Node2D)       ← voies vers le haut, comme la course
   │  └─ Lane1 (Path2D) ← une spline par voie, dans n'importe quel ordre
   └─ Down (Node2D)     ← voies en sens inverse (circulation vers le bas)
      └─ Lane0 (Path2D)
```

- **Origine au centre du bord bas.** La tuile va de y = 0 (entrée) à y = -`length` (sortie). La largeur d'écran est 1280 px, donc x va de -640 à 640.
- **Voies** : chaque `Path2D` est rangée sous `Lanes/Up` ou `Lanes/Down` selon son sens de circulation. Elle part de y = 0, finit à y = -`length` et ne redescend jamais (elle peut être tracée dans un sens ou dans l'autre : seul le nœud parent donne le sens). Le nombre de voies est fixe dans une tuile : pour ouvrir ou fermer une voie, on superpose deux splines à un bout.
- Les problèmes de construction apparaissent en avertissement sur le nœud racine dans l'éditeur (rafraîchi toutes les 0,5 s).

| Propriété | Rôle |
|---|---|
| `entry` | Connecteur du bord bas (`&"2v"` par défaut). La tuile peut suivre toute tuile dont `exit` porte ce nom. |
| `exit` | Connecteur du bord haut. |
| `length` | Hauteur en pixels, libre. |
| `weight` | Chance relative d'être tirée parmi les tuiles compatibles. `0` = jamais. |

| Fonction | Description |
|---|---|
| `lane_count() -> int` | Nombre de voies (`Up` puis `Down`). |
| `lane_way(lane) -> Way` | Sens d'une voie : `Way.UP` ou `Way.DOWN` (`Way.ANY` sert aux recherches qui acceptent les deux). |
| `closest_lane(x, y, way = ANY) -> int` | Voie de sens `way` la plus proche de x à la hauteur locale y. |
| `lane_x(lane, y) -> float` | X d'une voie à la hauteur locale y, par recherche dichotomique dans les points de la spline. |
| `lane_profile(y, way = ANY) -> PackedFloat32Array` | X distincts des voies de ce sens à cette hauteur, triés. Les voies superposées comptent une fois. Sert à comparer les raccords. |
| `get_problems() -> PackedStringArray` | Pas de voie, `Path2D` rangée directement sous `Lanes` (ni `Up` ni `Down`), spline qui ne commence pas en 0 ou ne finit pas en -`length`, spline qui redescend. |

**`data/road_tile_set.gd` (`RoadTileSet`)** : catalogue, avec `tiles: Array[PackedScene]`.

| Fonction | Description |
|---|---|
| `pick(connector, rng) -> PackedScene` | Tire une tuile dont `entry` vaut `connector`, selon les poids. `null` s'il n'y en a aucune. Les connecteurs sont lus une fois par scène, puis gardés en cache. |
| `check() -> PackedStringArray` | Problèmes de chaque tuile, voies qui ne tombent pas aux mêmes X pour un même connecteur (sens par sens : une voie montante ne se raccorde jamais à une voie en sens inverse), connecteurs de sortie qu'aucune tuile ne prend en entrée (la route s'y arrêterait). |

### Pistes posées à la main — `RoadTrack`

**`road_track.gd` (`RoadTrack`, `@tool`)** : racine d'une piste de course (`scenes/tracks/`).

```
Track01 (Node2D, road_track.gd)
├─ Tiles (Node2D)
│  ├─ Tile00 (road_2w.tscn)   ← empilées toutes seules, dans l'ordre de l'arbre
│  ├─ Tile01 (…)
│  └─ …
├─ Start (start_line.tscn)    ← placées à la main
└─ Finish (finish_line.tscn)
```

- **Les tuiles s'empilent toutes seules.** Dans l'éditeur, chaque tuile est replacée sur la précédente, à x = 0. Pour modifier la piste, on ajoute, supprime ou réordonne des tuiles dans l'arbre de scène. Leur position ne se règle pas à la main.
- **Le départ et l'arrivée** sont des enfants directs de la piste, posés où l'on veut. La distance de la course est l'écart vertical entre les deux. L'éditeur l'affiche en jaune à droite de la ligne d'arrivée.
- **Avertissements dans l'éditeur** :
  - deux tuiles qui se suivent sans le même connecteur ;
  - ligne manquante ou en double ;
  - arrivée sous le départ ;
  - départ à moins de `MIN_ROAD_BEHIND_START` (200 px) du bas de la première tuile, sinon la caméra verrait le vide ;
  - arrivée au-dessus de la dernière tuile.

| Fonction | Description |
|---|---|
| `stack_tiles()` | Place chaque tuile sur la précédente. Appelée au `_ready` et à chaque frame dans l'éditeur. |
| `get_tiles() -> Array[RoadTile]` | Tuiles du bas vers le haut. |
| `get_line(kind) -> RaceLine` | Ligne de départ ou d'arrivée. |
| `get_distance_m() -> float` | Distance du départ à l'arrivée, 0 s'il manque une ligne. |
| `get_problems() -> PackedStringArray` | Les avertissements ci-dessus. |

**`lines/race_line.gd` (`RaceLine`, `@tool`)** : ligne de départ (`start_line.tscn`) ou d'arrivée (`finish_line.tscn`). Damier noir et blanc centré sur le nœud. Propriétés : `kind` (`START` ou `FINISH`) et `width` (256 px par défaut, soit 2 voies). Le décor de la ligne (arche, marquage…) s'ajoute en enfant dans sa scène.

**Vérifier le catalogue et les pistes** (renvoie le code 1 s'il y a des problèmes, affiche la distance de chaque course) :

```
godot --headless --path . --script res://tools/check_road_tiles.gd
```

**Régénérer les pistes** avec les règles de la course infinie : la première tuile entre par `&"2v"` (`ENDLESS_START` de `race.gd`), puis chaque tuile est tirée dans `road_tiles.tres`, selon les poids, parmi celles qui entrent par la sortie de la précédente, jusqu'à dépasser l'arrivée. Chaque piste de `data/levels/` garde son uid, son nom et sa distance. Le départ est à `Road.ENDLESS_BACK` (720 px) du bas, et les lignes couvrent toutes les voies à leur hauteur. Sans graine, le tirage change à chaque lancement ; la graine utilisée est affichée, pour refaire le même tirage :

```
godot --headless --path . --script res://tools/generate_tracks.gd [-- graine]
```

### hud.tscn / hud.gd (`RaceHUD`)

**Scène :** un `Control` plein écran. Tous ses enfants ont un nom unique et ignorent la souris.

| Nœud | Contenu |
|---|---|
| `%Chrono` | Temps de course, en haut au centre. |
| `%Distance` | Distance parcourue, sous le chrono. Course infinie seulement. |
| `%Score` | Points et multiplicateur (« 1 234 pts  ×1.8 »), sous la distance. Course infinie seulement. |
| `%Message` | Gros texte central temporaire : feedback de passage, victoire… |
| `%Speed` | Vitesse en km/h, en bas à droite. |
| `%Tachometer` | Compte-tours (`tachometer.gd`). |
| `%Progress` | Barre de progression verticale à droite (`race_progress.gd`). |

**Script :** la constante `FEEDBACK` associe chaque `Car.Feedback` à un texte et une couleur, par exemple `PERFECT_SHIFT` → « PARFAIT ! » en vert.

| Fonction | Description |
|---|---|
| `setup(player, opponent, distance)` | Branche le compte-tours et la progression sur les voitures, écoute le signal `feedback` du joueur et remet le chrono à 0. Avec `distance = INF` (course infinie), cache la barre de progression et affiche `%Distance` et `%Score` à la place. |
| `set_time(seconds)` | Met à jour le chrono. |
| `set_score(points, multiplier)` | Met à jour `%Score`. Appelée par la course à chaque frame en course infinie. |
| `show_message(text, color, hold)` | Affiche un message, le garde `hold` secondes puis le fait disparaître. Avec `hold = INF`, il reste affiché. Un nouveau message remplace le précédent. |
| `_process(delta)` | Met à jour la vitesse et, en course infinie, la distance affichées. |
| `_on_player_feedback(kind)` | Affiche le message correspondant au feedback. |

### tachometer.gd

`extends Control`. Compte-tours dessiné en code (placeholder). Le cadran va de 135° à 405°. Il affiche :

- une zone **bleue** (régime de départ) avant le « GO ! », puis une zone **verte** (passage parfait) ;
- une zone rouge sur les 400 derniers tr/min ;
- des graduations tous les 1000 tr/min ;
- l'aiguille, qui devient verte dans la zone parfaite ;
- le numéro du rapport en bas.

| Fonction | Description |
|---|---|
| `_process(delta)` | Redessine à chaque frame. |
| `_draw()` | Dessine le cadran complet à partir de `car` (réglé par le HUD). |
| `_draw_zone(center, radius, from_rpm, to_rpm, color)` | Arc coloré entre deux régimes. |
| `_rpm_to_angle(rpm) -> float` | Convertit un régime en angle sur le cadran. |

### race_progress.gd

`extends Control`. Ligne verticale avec le départ en bas et l'arrivée en haut. Chaque voiture y est un point de sa couleur. Le joueur est cerclé de blanc, l'adversaire de noir.

| Fonction | Description |
|---|---|
| `setup(player, opponent, distance)` | Mémorise les voitures et la longueur de course. `opponent` peut être `null`. |
| `_process(delta)` | Redessine à chaque frame. |
| `_draw()` | Dessine la ligne, la marque d'arrivée et les points. |
| `_draw_marker(car, x, top, bottom, outline)` | Place le point d'une voiture selon `distance / longueur`. |

### countdown.tscn / countdown.gd (`Countdown`)

**Scène :** `Label` (gros chiffres) et `Hint` (« Dose l'accélérateur pour garder l'aiguille dans la zone bleue ! »).

**Signal :** `go`, émis au « GO ! ».

| Fonction | Description |
|---|---|
| `start()` | Séquence asynchrone : « PRÊT ? » (1,5 s), puis 3, 2, 1 (0,8 s chacun), puis « GO ! » en vert. Au « GO ! », cache l'astuce et émet `go`, puis se cache 0,8 s plus tard. |
| `_wait(seconds)` | Attente qui **respecte la pause** (`create_timer(seconds, false)`) : mettre le jeu en pause gèle le compte à rebours. |

Pendant le compte à rebours, le joueur peut déjà accélérer pour faire monter le régime en vue du départ.

---

## Écrans d'interface — `scenes/ui/`

Tous ces écrans sont des `Control` plein écran. Leurs boutons ont des noms uniques (`%NomDuBouton`) et sont branchés en code dans `_ready()`. Le premier bouton prend le focus pour permettre la navigation au clavier et à la manette.

### main_menu.tscn / main_menu.gd

Écran titre « STREET DRAG RACES ».

| Fonction | Description |
|---|---|
| `_ready()` | Branche les boutons Jouer (choix de course), Garage, Options, Crédits et Quitter. Le bouton Quitter est caché dans la version web, où quitter n'a pas de sens. |

### level_select.tscn / level_select.gd

Liste des courses, générée à partir de `GameState.levels`, suivie du bouton de course infinie (toujours ouvert). L'argent est affiché sous le titre (`%Money`). Une course reste verrouillée tant que la précédente n'est pas gagnée, et désactivée sans assez d'argent pour sa mise min. Choisir une course ouvre le choix de la mise (`%BetPanel`) à la place de la liste ; une course sans adversaire (le tuto) n'a pas de mise et se lance directement.

| Fonction | Description |
|---|---|
| `_ready()` | Branche le panneau de mise, affiche l'argent, crée un bouton par course dans `%LevelList` puis celui de la course infinie. Donne le focus au dernier mode joué, ou à la course infinie si cette course est désactivée. |
| `_unhandled_input(event)` | `ui_cancel` ferme le choix de la mise. |
| `_make_level_button(index) -> Button` | Crée le bouton d'une course : numéro, titre et distance (lue sur la piste), rien d'autre. Désactivé si `_blocked_reason()` donne une raison ; une course verrouillée a en plus un cadenas à droite (`textures/ui/lock.svg`). Affiche la description au survol et au focus. |
| `_make_endless_button() -> Button` | Crée le bouton « ∞ Course infinie » et branche sa description. |
| `_make_button(text) -> Button` | Bouton de largeur fixe (`BUTTON_SIZE`) : un texte trop long finit par « … » au lieu d'élargir la liste et de faire déborder l'écran. |
| `_blocked_reason(index) -> String` | Pourquoi la course ne peut pas être lancée (pas de piste, verrouillée, pas assez d'argent pour la mise min), `""` sinon. |
| `_show_description(index)` | Affiche dans `%Description` le texte de la course, l'adversaire (ou le temps à battre), la mise (ou « Sans mise »), le record et `_blocked_reason()`. |
| `_show_endless_description()` | Description de la course infinie, avec le record de points. |
| `_on_level_pressed(index)` | Course avec mise : ouvre le choix de la mise. Sans mise : met `GameState.bet` à 0 et lance la course. |
| `_open_bet(index)` | Mémorise la course choisie et ouvre le choix de la mise. `%BetSlider` va de la mise min à `GameState.max_bet()`, par pas de 10 $, et part de la dernière mise jouée. La case `%TrafficToggle` (« Avec circulation ») n'apparaît que si `GameState.has_traffic_mode()`, cochée si c'était le dernier choix. |
| `_close_bet()` | Revient à la liste. |
| `_on_bet_changed(value)` | Met à jour `%BetLabel` et rappelle dans `%Description` les règles du mode choisi, avec les sommes en jeu. Rappelée quand on coche ou décoche la circulation. |
| `_traffic_chosen() -> bool` | La case circulation est proposée et cochée. |
| `_on_bet_confirmed()` | « Parier et courir » : enregistre la mise dans `GameState.bet` et le mode dans `GameState.traffic_mode`, puis lance la course. |
| `_start_level()` | Désactive le mode infini et lance la scène de course. |
| `_start_endless()` | Active le mode infini et lance la scène de course. |

Mise en page (comme le garage) : un `MarginContainer` plein écran, titre et argent en haut, puis les colonnes sur toute la hauteur restante. À gauche, la liste (ou `%BetPanel`), un `Spacer` extensible, et les boutons collés en bas : `%MenuButtons` (Garage, Retour) ou, pendant le choix de la mise, `%BetButtons` (Parier et courir, Annuler) à la même place. À droite, `%Description`, alignée en haut. Changer le texte de la description ou passer au choix de la mise ne déplace donc rien.

### garage.tscn / garage.gd

Achat des améliorations (`GameState.upgrades`). Sous le titre : l'argent (`%Money`) et le niveau max ouvert par les victoires (`%Unlock`). Un bouton par amélioration dans `%UpgradeList` : nom, niveaux (■ acheté, □ restant) et prix du suivant, ou « MAX », avec un cadenas à droite si les victoires n'ouvrent pas encore le niveau suivant. L'activer achète le niveau suivant. `%Description` montre le texte de l'amélioration, la valeur actuelle → suivante, et ce qui manque (argent ou victoires). `%Feedback` confirme ou refuse l'achat. Retour (ou `ui_cancel`) va à `SceneManager.garage_back`. Même mise en page que le choix des courses : titre en haut, colonnes sur toute la hauteur, `%Feedback` et Retour collés en bas, la description à droite alignée en haut.

| Fonction | Description |
|---|---|
| `_ready()` | Crée les boutons, remplit l'écran, donne le focus au premier. |
| `_refresh()` | Met à jour l'argent, le niveau ouvert, le texte des boutons et la description. |
| `_select(upgrade)` | Affiche la description de l'amélioration (au focus et au survol). |
| `_on_upgrade_pressed(upgrade)` | Achète le niveau suivant via `GameState.buy_upgrade()`. |

### results.tscn / results.gd

Écran de fin de course. Il lit `GameState.last_result`.

| Élément | Rôle |
|---|---|
| `_menu_level_index` | Course sélectionnée en ouvrant le choix des courses : la suivante après une victoire, sinon la même. Calculée une seule fois, un double appui ne peut donc pas sauter de course. |
| `_ready()` | Remplit l'écran selon le mode (fonctions ci-dessous), affiche l'argent (`%Money`), branche les boutons (dont Garage) et donne le focus au premier bouton utilisable. |
| `_show_level(result)` | Course de niveau. Affiche le titre (« VICTOIRE ! » en vert, « DÉFAITE » ou « ACCIDENT ! » en rouge), le nom de la course (suivi de « avec circulation » dans ce mode), le temps du joueur, le temps de l'adversaire (ou le temps à battre), le record (avec « NOUVEAU RECORD ! » s'il y a lieu) et `%Gain` selon `gain` : mise gagnée, « moitié de la mise rendue » (arrivée sans victoire en mode circulation) ou mise perdue. Après une victoire, s'il reste une course, « Choix des courses » prend le focus et ouvrira la liste sur la course suivante. « Rejouer » reprend la même mise, bornée à l'argent restant (course sans mise : rejoue sans mise), et le même mode (circulation ou non). Sans assez d'argent pour la mise min, il est désactivé (« Pas assez d'argent »). |
| `_show_endless(result)` | Course infinie. Affiche « GARÉ ! » ou « ACCIDENT ! », la distance, le score, le record de points et le gain. Après un accident, `%Breakdown` détaille au-dessus du gain : le total, puis les réparations dues à l'accident (« Réparations : -500 $ »). |
| `_on_menu_pressed()` | Sélectionne `_menu_level_index` et ouvre le choix des courses. |
| `_time_text(seconds) -> String` | Formate un temps, ou affiche « — » si le temps est négatif (pas de temps). |

### options.tscn / options.gd

Réglages : volume, langue, plein écran, aide à la conduite, et rappel des contrôles (texte fixe dans la scène).

`LANGUAGES` liste les langues proposées dans `%LanguageOption` : code de locale et nom dans sa propre langue (la liste n'est pas traduite, `auto_translate_mode` désactivé).

| Fonction | Description |
|---|---|
| `_ready()` | Initialise les contrôles avec les valeurs de `GameState` et les branche. |
| `_on_language_selected(index)` | Règle `GameState.language` et l'applique : les textes fixes des scènes se traduisent tout seuls. |
| `_on_volume_changed(value)` | Applique le volume immédiatement. |
| `_on_fullscreen_toggled(enabled)` | Bascule le plein écran immédiatement. |
| `_on_assist_toggled(enabled)` | Active ou coupe l'aide à la conduite. |
| `_on_back_pressed()` | Sauvegarde puis retourne au menu. |

### credits.tscn / credits.gd

Texte de crédits (placeholder). Pense à y ajouter les licences des assets.

| Fonction | Description |
|---|---|
| `_ready()` | Branche le bouton Retour vers le menu. |

### pause_menu.tscn / pause_menu.gd

Menu superposé à la course, instancié dans `race.tscn` sous `UI`. Son `process_mode` est **Always** : il reçoit les entrées même quand le jeu est en pause.

| Fonction | Description |
|---|---|
| `_ready()` | Se cache et branche les boutons Reprendre, Recommencer et Quitter (vers le choix de course). Quand une mise ou des gains sont en jeu, ajoute « (mise perdue) » ou « (gains perdus) » aux deux derniers. |
| `_unhandled_input(event)` | L'action `pause` (Échap, P, Start) met le jeu en pause ou le relance. |
| `_set_paused(paused)` | Met en pause ou relance l'arbre de scènes, affiche ou cache le menu et donne le focus à « Reprendre ». |

`SceneManager.change_scene()` lève automatiquement la pause. Quitter ou recommencer depuis la pause ne laisse donc pas le jeu figé.

---

## Input Map

Définie dans `project.godot`. Toutes les touches utilisent le **code physique**, donc ZQSD sur AZERTY correspond aux mêmes touches que WASD sur QWERTY.

| Action | Clavier | Manette |
|---|---|---|
| `accelerate` | ↑ / W (Z en AZERTY) | Gâchette droite |
| `brake` | ↓ / S | Gâchette gauche |
| `lane_left` | ← / A (Q en AZERTY) | Croix gauche, stick gauche vers la gauche |
| `lane_right` | → / D | Croix droite, stick gauche vers la droite |
| `shift_up` | Espace / E | A (Croix), RB |
| `shift_down` | Maj gauche / Q (A en AZERTY) | X (Carré), LB |
| `pause` | Échap / P | Start |
| `restart` | R | Back / Select |

`lane_left` / `lane_right` braquent : leur nom date des changements de voie. À renommer (`steer_left` / `steer_right`) dans les paramètres du projet, Godot fermé, puis dans `player_input.gd`.

---

## Sons et générateur

Tous les sons actuels sont **générés par synthèse** avec `tools/generate_sfx.gd`. Aucun échantillon externe n'est utilisé, donc il n'y a pas de licence à créditer.

| Fichier | Contenu |
|---|---|
| `audio/engine/engine_low.wav` | Boucle de 2 s à 1500 tr/min, grave. |
| `audio/engine/engine_mid.wav` | Boucle à 3500 tr/min. |
| `audio/engine/engine_high.wav` | Boucle à 6000 tr/min, plus brillante et rugueuse. |
| `audio/sfx/shift.wav` | « Clonk » de boîte + souffle de soupape de décharge, 0,45 s. |
| `audio/sfx/backfire.wav` | Pétarade d'échappement, 0,35 s. |
| `audio/sfx/tire_screech.wav` | Crissement de pneus, 1,2 s. |

**Comment le moteur est synthétisé :** un 4 cylindres produit 4 explosions par cycle de 2 tours. Chaque explosion est une courte impulsion bruitée, filtrée par des résonances d'échappement (90, 260, 700 et 2200 Hz), puis saturée doucement. De petites différences fixes entre cylindres donnent le grondement irrégulier. La boucle dure un nombre entier de cycles moteur et les filtres tournent en boucle, donc elle se raccorde sans clic. Les boucles contiennent un chunk WAV `smpl` : Godot active la répétition tout seul à l'import.

**Régénérer les sons** (éditeur fermé, depuis la racine du projet) :

```
godot --headless --script res://tools/generate_sfx.gd
godot --headless --import
```

Les paramètres se trouvent en haut du script : régimes et brillance des boucles, durée, irrégularités des cylindres. La graine aléatoire est fixe, donc le résultat est identique à chaque génération. Si tu changes le régime d'une boucle, mets à jour `engine_rpms` dans `EngineAudio`.

**Remplacer par de vrais enregistrements :** prends des boucles à régime constant (on en trouve sur Freesound en filtrant par licence CC0). Note leur régime, puis glisse-les dans `engine_streams` et `engine_rpms` du nœud `EngineAudio`. Pour qu'un `.wav` boucle, sélectionne-le dans le FileSystem, puis dans l'onglet *Import* choisis *Loop Mode : Forward* et clique *Réimporter*. Le nombre de boucles est libre (2, 3, 4…) : il suffit qu'il y ait autant de régimes que de boucles.

---

## Traduction

Le jeu est écrit en français, et **le texte français sert de clé** : `locale/en.po` associe chaque texte français (`msgid`) à sa traduction anglaise (`msgstr`). Le français est la langue de repli : un texte sans traduction reste en français.

- **Textes fixes des scènes** (`text` d'un Label, d'un Button…) : traduits automatiquement par Godot à l'affichage, et de nouveau quand la langue change.
- **Textes écrits par les scripts** : passés par `tr()`, avant le formatage : `tr("Argent : %s") % montant`. Un texte composé de morceaux se traduit morceau par morceau.
- **Données** (`title` et `description` des courses, `display_name` des voitures et des améliorations) : `tr()` à l'affichage.
- **Nombres et argent** : `GameState.format_number()` et `format_money()` suivent la langue (« 12 345 $ » / « $12,345 »).
- **Langue** : choisie dans les options, sinon celle du système (français si le système est en français, anglais sinon). Voir `GameState.get_language()`.

`GameState._load_translations()` ajoute aussi une traduction française où chaque texte se traduit par lui-même. Sans elle, Godot afficherait l'anglais en français, parce que l'anglais est la langue de repli du projet (`internationalization/locale/fallback`).

**Vérifier la traduction** : signale les textes du jeu sans traduction (`tr()`, textes des scènes, titres et descriptions des `.tres`) et les traductions qui ne correspondent plus à aucun texte (texte français modifié depuis) :

```
godot --headless --path . --script res://tools/check_translations.gd
```

**Ajouter une langue** : copier `locale/en.po` (par exemple en `es.po`), régler l'en-tête `Language: es` et traduire les `msgstr`. L'ajouter dans `GameState._load_translations()` et dans `LANGUAGES` de `options.gd`. Un éditeur de `.po` comme Poedit facilite le travail.

---

## Ajouter du contenu

**Un nouveau texte affiché** : l'écrire en français, avec `tr()` s'il est écrit par un script, ajouter sa traduction dans `locale/en.po`, puis lancer `tools/check_translations.gd`.

**Une nouvelle course**

1. Dupliquer une piste de `scenes/tracks/`. Dans sa scène, ajouter ou réordonner les tuiles sous `Tiles` (elles s'empilent toutes seules), puis placer `Start` et `Finish`. La distance s'affiche à côté de l'arrivée.
2. Dupliquer un `.tres` de `data/levels/`, l'assigner à la piste dans `track` et régler le reste dans l'inspecteur.
3. L'ajouter à la liste `levels` dans `autoload/game_state.gd`. L'ordre de la liste est l'ordre de déblocage.
4. Lancer `tools/check_road_tiles.gd`.

Pour une piste tirée au hasard plutôt que posée à la main : faire les étapes 2 et 3 avec une copie d'une piste existante, puis lancer `tools/generate_tracks.gd` (attention : il régénère aussi toutes les autres pistes).

**Une nouvelle amélioration**

1. Dupliquer un `.tres` de `data/upgrades/`, lui donner un `id` unique et régler `stat`, `costs` et `steps` (une entrée par niveau dans les deux).
2. L'ajouter à la liste `upgrades` dans `autoload/game_state.gd` (ordre d'affichage au garage).

**Une nouvelle tuile de route**

1. Dupliquer une scène de `scenes/roads/`, ou créer un `Node2D` avec `road_tile.gd`, un nœud `Decor` et un nœud `Lanes` avec deux enfants `Up` et `Down`.
2. Régler `length`, puis tracer une `Path2D` par voie de y = 0 à y = -`length`, sous `Lanes/Up` (vers le haut) ou `Lanes/Down` (sens inverse).
3. Régler `entry` et `exit`. Une nouvelle famille de raccords (par exemple `&"3v"`) a besoin d'au moins une tuile qui y entre, sinon la route s'arrête.
4. Pour qu'elle soit tirée au hasard (course infinie et prolongement des pistes), l'ajouter à `tiles` dans `data/roads/road_tiles.tres`, puis lancer `tools/check_road_tiles.gd` (il signale aussi les tuiles de `scenes/roads/` oubliées dans le catalogue). Pour les pistes à la main, il suffit de l'instancier sous `Tiles`.

**Une tuile avec places de parking et obstacles**

1. Instancier `scenes/roads/parking/parking_spot.tscn` dans une tuile, par exemple sur le bas-côté.
2. Poser des obstacles (`scenes/roads/props/`) sur les trottoirs, et des `StaticBody2D` pour les murs des bâtiments si besoin. Un décor qui doit causer un accident au-delà de 30 km/h (bâtiment, feu…) : mettre son `StaticBody2D` dans le groupe `solid`, avec ses `CollisionShape2D` en enfants directs.
3. Ajouter la tuile au catalogue avec un `weight` assez bas pour que les places restent rares.

**Un nouveau véhicule civil**

1. Dupliquer un `scenes/traffic/civil_N.tscn` existant (le nommer `civil_<N+1>.tscn`), remplacer les sprites sous `Visual`, redessiner la `CollisionShape2D` `Hitbox` sur le nouveau sprite, puis régler la masse (`mass`), les vitesses et `body_colors` (vide = garder la couleur des sprites).
2. L'ajouter à la liste `cars` du nœud `Traffic` dans `race.tscn`.

**Une nouvelle voiture adverse**

1. Dupliquer un `.tres` de `data/cars/`.
2. Régler la puissance (`engine_accel`), les rapports et les zones.
3. L'assigner au champ `opponent` d'une course.

**Équilibrer**

- **Difficulté d'un adversaire :** `opponent_skill` dans la course, ou `engine_accel` de sa voiture.
- **Tolérance des passages de rapport :** la largeur de la zone verte dans `CarData`.
- **Durées et bonus :** les constantes en tête de `car.gd`.
- **Gains de la course infinie :** les exports du nœud `EndlessScore` dans `race.tscn`.
- **Densité de circulation :** `spacing_m` du nœud `Traffic`. Vitesse des civils : exports de chaque scène de véhicule.
- **Mises :** `min_bet` / `max_bet` de chaque course, `STARTING_MONEY` dans `game_state.gd`.
- **Conduite :** `grip` et `steer_rate` sur la racine de `car.tscn` (et de chaque véhicule civil), constantes `STEER_*` de `lane_vehicle.gd`.
- **Gravité des chocs :** `crash_speed_kmh` du nœud `Race`, masses des véhicules et des obstacles.

**Remplacer les graphismes placeholder**

| Élément | Où |
|---|---|
| Voiture | Enfants de `Visual` dans `car.tscn` |
| Route et décor | Scènes de tuiles dans `scenes/roads/` (voir [Tuiles de route](#tuiles-de-route--scenesroads)) |
| Compte-tours | `_draw()` de `tachometer.gd` |
| Barre de progression | `_draw()` de `race_progress.gd` |
| Polices et styles des menus | `ui/theme.tres` |
| Sons de voiture | Propriétés du nœud `EngineAudio` dans `car.tscn` (voir [Sons et générateur](#sons-et-générateur)) |
