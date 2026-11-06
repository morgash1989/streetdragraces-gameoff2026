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
   - [Tuiles de route](#tuiles-de-route--scenesroads)
   - [Pistes posées à la main](#pistes-posées-à-la-main--roadtrack)
   - [HUD](#hudtscn--hudgd-racehud)
   - [Compte-tours](#tachometergd)
   - [Barre de progression](#race_progressgd)
   - [Compte à rebours](#countdowntscn--countdowngd-countdown)
6. [Écrans d'interface](#écrans-dinterface--scenesui)
7. [Input Map](#input-map)
8. [Sons et générateur](#sons-et-générateur)
9. [Ajouter du contenu](#ajouter-du-contenu)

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
  cars/                player, rival_rookie, rival_street, rival_boss, torque_default (.tres)
  levels/              level_01 … level_05 (.tres)
  roads/               road_tiles.tres (catalogue utilisé par la course)
scenes/
  cars/                lane_vehicle.gd, car.tscn, car.gd, player_input.gd, ai_driver.gd, engine_audio.gd
  race/                race.tscn, race.gd, road.gd, endless_score.gd, hud.tscn, hud.gd,
                       tachometer.gd, race_progress.gd, countdown.tscn, countdown.gd
  roads/               road_tile.gd, road_track.gd, et les scènes de tuiles rangées par famille (2ways/…)
    lines/             race_line.gd, start_line.tscn, finish_line.tscn
    parking/           parking_spot.gd, parking_spot.tscn
  traffic/             traffic.gd, traffic_car.gd, traffic_car.tscn (véhicule civil placeholder)
  tracks/              track_01 … track_05 (.tscn) : pistes posées à la main, une par course
  ui/                  main_menu, level_select, results, options, credits, pause_menu (.tscn + .gd)
tools/
  generate_sfx.gd      Générateur des sons placeholder (à lancer à la main)
  check_road_tiles.gd  Vérifie le catalogue de tuiles et la piste de chaque course
ui/
  theme.tres           Thème global (taille de police 26)
```

### Enchaînement des écrans

```
main_menu ──► level_select ──► race ──► results ──► race (rejouer)
    │          (choix mise)      │          └──────► level_select (choix des courses / course suivante)
    ├──► options                 └── pause_menu (superposé) ──► level_select
    └──► credits
```

### Boucle de jeu et argent

- **Courses contre adversaire** (et contre-la-montre) : on choisit une mise dans `level_select`, entre `min_bet` et `max_bet` de la course. Elle est prise au « GO ! ». Gagner rend la mise doublée et débloque la course suivante. Perdre, abandonner ou recommencer après le départ fait perdre la mise.
- **Course infinie** (dernier bouton de `level_select`, toujours ouvert) : c'est là qu'on gagne de l'argent. Chaque mètre rapporte des points, multipliés par la vitesse ([EndlessScore](#endlessscore--endless_scoregd)). La course finit en s'arrêtant sur une [place de parking](#places-de-parking--parkingspot) : on encaisse tout. Elle finit aussi sur un accident avec la [circulation](#circulation--scenestraffic), qui retire une partie des gains.
- Les améliorations de la voiture débloquées par les victoires ne sont pas encore définies (`TODO` dans `GameState.register_result`).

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

  Le pilote écrit d'abord ses commandes. Les voitures les appliquent. La course lit ensuite les positions à jour, et c'est elle qui détecte les accidents et le stationnement.
- **Coordonnées.** La ligne de départ est en `y = 0`. On avance vers les `y` négatifs : `position.y = -distance × 40`, car 1 mètre vaut 40 pixels (`Road.PX_PER_M`). En X, la voiture suit la spline de sa voie dans la tuile où elle se trouve.

---

## Autoloads

Les autoloads sont déclarés dans `project.godot` et accessibles partout par leur nom.

### GameState — `autoload/game_state.gd`

`extends Node`. Garde la progression, l'argent, les réglages et la course en cours. Sauvegarde dans `user://save.cfg`.

**Constantes :** `SAVE_PATH`, `STARTING_MONEY` (300 $, argent d'une nouvelle partie).

**Variables**

| Variable | Rôle |
|---|---|
| `levels: Array[LevelData]` | Liste ordonnée des courses (preload des 5 `.tres`). |
| `player_car: CarData` | Voiture du joueur (`data/cars/player.tres`). |
| `current_level_index` | Index de la course choisie. |
| `endless_mode` | `true` pour une course infinie : route tirée au hasard, sans adversaire ni arrivée. Réglé par `level_select`. |
| `unlocked_count` | Nombre de courses débloquées (1 au départ). |
| `best_times` | Dictionnaire `index de course → meilleur temps (s)`. |
| `best_endless_score` | Record de points en course infinie. |
| `money` | Argent du joueur (sauvegardé). |
| `bet` | Mise choisie pour la course en cours. Réglée par `level_select`, prise par `take_bet()`. |
| `last_result` | Résultat de la dernière course, lu par l'écran de résultats. |
| `master_volume`, `fullscreen` | Réglages. |

**Fonctions**

| Fonction | Description |
|---|---|
| `_ready()` | Charge la sauvegarde puis applique les réglages. |
| `current_level() -> LevelData` | Renvoie la course choisie. L'index est borné pour éviter un dépassement. |
| `has_next_level() -> bool` | `true` s'il existe une course après la course choisie. |
| `is_unlocked(index) -> bool` | `true` si la course `index` est débloquée. |
| `can_afford(level) -> bool` | `true` si l'argent couvre la mise min de la course. |
| `max_bet(level) -> int` | Mise max possible : `max_bet` de la course, borné par l'argent. |
| `take_bet()` | Appelée par la course au « GO ! » : borne `bet` à l'argent disponible, le retire et sauvegarde. Abandonner ensuite ne le rend pas. |
| `register_result(player_time, opponent_time, won)` | Appelée par la course à l'arrivée. Met à jour le record. En cas de victoire, rend la mise doublée et débloque la course suivante. Remplit `last_result` puis sauvegarde. |
| `register_endless_result(points, distance, earnings, crash_loss, crashed)` | Appelée à la fin d'une course infinie. Ajoute les gains, met à jour le record de points, remplit `last_result` puis sauvegarde. |
| `apply_settings()` | Règle le volume du bus audio principal et passe en plein écran ou en fenêtré si besoin. |
| `save_game()` | Écrit la progression, l'argent et les réglages dans `user://save.cfg`. |
| `load_game()` | Relit le fichier s'il existe. Sinon garde les valeurs par défaut. |
| `static format_time(seconds) -> String` | Formate un temps : `"12.345 s"`. |
| `static format_money(amount) -> String` | Formate une somme : `"12 345 $"`. |
| `static format_number(value) -> String` | Entier avec une espace tous les trois chiffres. |

`register_result()` remplit `last_result` avec les clés suivantes :

| Clé | Contenu |
|---|---|
| `won` | Victoire ou non. |
| `player_time` | Temps du joueur. |
| `opponent_time` | Temps de l'adversaire. Vaut `-1` s'il n'y a pas d'adversaire ou s'il n'a pas fini. |
| `best_time` | Meilleur temps sur cette course. |
| `new_record` | `true` si le joueur vient de battre son record. |
| `bet` | Mise jouée. |

`register_endless_result()` remplit `last_result` avec `crashed`, `points`, `distance` (m), `earnings` (argent gagné), `crash_loss` (argent perdu dans l'accident), `best_score` et `new_record`.

### SceneManager — `autoload/scene_manager.gd`

`extends CanvasLayer`. Change de scène avec un fondu au noir. Il est sur le calque 100 et fonctionne même quand le jeu est en pause.

**Constantes :** `MAIN_MENU`, `LEVEL_SELECT`, `RACE`, `RESULTS`, `OPTIONS`, `CREDITS` (chemins des scènes) et `FADE_TIME` (0,25 s).

**Fonctions**

| Fonction | Description |
|---|---|
| `_ready()` | Crée le `ColorRect` noir plein écran, transparent au départ. |
| `change_scene(path)` | Fondu vers le noir, levée de la pause, changement de scène, puis fondu retour. Pendant le fondu, les clics sont bloqués et les nouveaux appels sont ignorés (`_busy`). |
| `reload_scene()` | Recharge la scène courante. Sert au bouton « Recommencer » et à la touche R. |
| `_fade_to(alpha)` | Tween de l'opacité du fondu. S'utilise avec `await`. |

> Comme un appel pendant un fondu est ignoré, un bouton ne doit rien modifier d'autre avant d'appeler `change_scene`, ou le faire de façon idempotente. Voir le bouton « Course suivante » dans `results.gd`.

---

## Données (Resources)

### CarData — `data/car_data.gd`

`class_name CarData extends Resource`. Décrit une voiture avec un modèle arcade. Chaque rapport a une vitesse max, et le régime est proportionnel à la vitesse dans le rapport engagé.

**Propriétés exportées**

| Propriété | Rôle |
|---|---|
| `display_name`, `color` | Nom affiché et couleur de carrosserie (placeholder). |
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
| `min_bet`, `max_bet` | Mise min et max ($). Sans assez d'argent pour la mise min, la course est désactivée dans le menu. |
| `traffic_density` | Pas encore utilisé : la circulation n'existe qu'en course infinie. |

| Fonction | Description |
|---|---|
| `get_distance_m() -> float` | Distance de la course, lue sur la piste (écart entre les lignes de départ et d'arrivée). La piste est instanciée une fois, puis la valeur est gardée en cache. |

### Fichiers .tres

| Fichier | Contenu |
|---|---|
| `data/cars/torque_default.tres` | Courbe de couple partagée par toutes les voitures : 0,45 au ralenti, pic à 75 % du régime, 0,8 au rupteur. |
| `data/cars/player.tres` | « Ta caisse », orange, 5 rapports. |
| `data/cars/rival_rookie.tres` | « Le Rookie », bleu, moins puissant. |
| `data/cars/rival_street.tres` | « Vipère », violet. |
| `data/cars/rival_boss.tres` | « Le Boss », jaune, 6 rapports. |

| Course | Titre | Piste | Distance | Adversaire | Mise |
|---|---|---|---|---|---|
| `level_01.tres` | Premier run | `track_01.tscn` | 402 m | Aucun : contre-la-montre en 13 s | 0 – 200 $ |
| `level_02.tres` | Le Rookie | `track_02.tscn` | 402 m | Rookie, niveau 0,4 | 100 – 400 $ |
| `level_03.tres` | Boulevard de nuit | `track_03.tscn` | 402 m | Vipère, niveau 0,6 | 200 – 800 $ |
| `level_04.tres` | Le demi-mile | `track_04.tscn` | 804 m | Vipère, niveau 0,75 | 400 – 1 500 $ |
| `level_05.tres` | Le Boss du quartier | `track_05.tscn` | 804 m | Boss, niveau 0,9 | 800 – 3 000 $ |

Les pistes actuelles sont provisoires : uniquement des lignes droites `road_2w`, départ à 720 px du bas.

---

## Voitures — `scenes/cars/`

### car.tscn / car.gd (`Car`)

**Scène**

```
Car (Node2D, car.gd)
├─ Visual (Node2D)            ← suit le cap de la voie, s'incline pendant les changements de voie
│  ├─ HeadLights, BrakeLights ← PointLight2D des phares et des feux
│  ├─ Braking                 ← feux stop, visibles quand on freine
│  ├─ body                    ← Sprite2D teinté par CarData.color
│  ├─ body_details, tailLight
│  └─ Hitbox (Area2D)         ← zone de collision, 62 × 168
│     └─ CollisionShape2D
└─ EngineAudio (Node2D, engine_audio.gd)   ← sons de la voiture
```

`car.gd` utilise `Visual/body` (la couleur), `Visual/Braking` (feux stop) et `Visual/Hitbox`.

**Script :** `class_name Car extends LaneVehicle`. Simule le moteur, la boîte de vitesses et l'avancée. Le suivi de voie vient de [LaneVehicle](#lanevehicle--lane_vehiclegd). La voiture ne lit aucune entrée elle-même : un nœud pilote enfant remplit `throttle` et `brake` à chaque frame et appelle les méthodes publiques.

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

**État public :** `data`, `throttle`, `brake`, `gear` (0 = 1ʳᵉ), `rpm`, `launched`, `finished`, plus ceux de `LaneVehicle` (`road`, `speed`, `distance`, `lane`, `hitbox`). `crash()` coupe aussi son `_physics_process` : la voiture reste figée, même au milieu d'un changement de voie.

**Fonctions publiques**

| Fonction | Description |
|---|---|
| `setup(car_data, track, start_lane)` | Initialise la voiture : données, route, voie, régime au ralenti, position sur la ligne de départ et couleur de carrosserie. |
| `launch()` | Appelée au « GO ! ». Juge le départ selon le régime à cet instant et donne un multiplicateur de puissance temporaire. |
| `finish()` | Marque la voiture comme arrivée : elle freine doucement et n'accepte plus de commandes. |
| `crash()` | Accident avec la circulation : comme `finish()`, avec un arrêt net. |
| `shift_up()` | Passe le rapport supérieur et juge le passage selon le régime. Ignorée avant le départ, après l'arrivée, pendant un passage en cours ou au dernier rapport. |
| `shift_down()` | Rétrograde. Refusée si la vitesse dépasse la vitesse max du rapport inférieur, pour éviter un sur-régime. Coûte toujours 0,3 s sans puissance. |
| `change_lane(direction)` | `-1` = gauche, `+1` = droite. Va à la voie voisine en sautant les voies superposées à cet endroit. Sans effet s'il n'y en a pas, ou hors de la course (avant le départ, après l'arrivée). |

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
| `_physics_process(delta)` | Boucle principale. Si la voiture a fini, elle force le frein. Ensuite elle appelle `_drive` (après le départ) ou `_free_rev` (avant), puis `_follow_lane` et allume les feux stop si on freine. |
| `_free_rev(delta)` | Avant le départ, le régime suit l'accélérateur : ralenti à 0 %, rupteur à 100 %, avec une inertie. |
| `_drive(delta)` | Physique de conduite, détaillée ci-dessous. |
| `_set_power(mult, duration)` | Applique un multiplicateur de puissance temporaire (départ ou passage parfait). |

Étapes de `_drive(delta)` :

1. Décompte des minuteries de passage et de puissance.
2. Calcul du régime : `vitesse / vitesse max du rapport × régime max`.
3. Au rupteur, aucune puissance : l'aiguille rebondit.
4. Sinon, hors passage de rapport, accélération : `engine_accel × gear_factor × couple(régime) × accélérateur × multiplicateur`.
5. On retranche ensuite la traînée, le frein et la décélération en roue libre, puis on intègre la vitesse et la distance.

### LaneVehicle — `lane_vehicle.gd`

`class_name LaneVehicle extends Node2D`. Base commune de `Car` et `TrafficCar` : un véhicule qui avance de `distance` mètres le long de la route en suivant la spline de sa voie. La scène doit avoir :

- un nœud `Visual`, orienté selon la voie ;
- une `Area2D` `Visual/Hitbox` avec une ou plusieurs `CollisionShape2D` : la zone de collision. Elle est sous `Visual`, donc elle tourne avec le véhicule (cap de la voie et inclinaison). On la dessine dans l'éditeur, un peu plus petite que le sprite, pour qu'un accident se voie toujours à l'écran. Elle fait 62 × 168 dans `car.tscn` et `traffic_car.tscn`, pour un sprite de 68 × 175.

Les voitures ne sont pas déplacées par le moteur physique : leur position vient de la route. L'`Area2D` sert seulement à la détection, et `monitoring` est coupé, puisque les contacts sont demandés directement à l'espace physique. Menu Débogage → Formes de collision visibles pour les voir en jeu.

**Constantes :** `LANE_CHANGE_SPEED` (450 px/s, vitesse latérale), `LEAN_ANGLE` (0,15 rad, inclinaison visuelle pendant un changement de voie).

**Propriétés :** `hitbox` (l'`Area2D`), `hitbox_shapes` (ses `CollisionShape2D`), `hitbox_size` (taille de la zone dans le repère de la route, sans rotation, lue au `_ready` : la circulation s'en sert pour garder ses distances), `road`, `speed` (m/s), `distance` (m depuis la ligne de départ), `lane`.

| Fonction | Description |
|---|---|
| `get_touching() -> Array[LaneVehicle]` | Véhicules dont la zone touche la nôtre, à leur position actuelle. Interroge l'espace physique (`intersect_shape`), car `get_overlapping_areas()` voit le contact 2 frames trop tard. |
| `_place(track, start_lane, start_distance)` | Pose le véhicule sur une voie, à une distance donnée de la ligne de départ. |
| `_switch_lane(direction) -> bool` | Passe sur la voie voisine en sautant les voies superposées. Renvoie `false` s'il n'y en a pas. |
| `_follow_lane(delta)` | Place le véhicule en Y selon `distance`, et en X sur la spline de sa voie, plus l'écart `_lane_offset` d'un changement de voie en cours, qui se résorbe à `LANE_CHANGE_SPEED`. Oriente `Visual` selon le cap de la voie, avec une inclinaison selon l'écart restant. En entrant dans une nouvelle tuile, reprend la voie la plus proche, car les indices de voie sont propres à chaque tuile. |

### PlayerInput — `player_input.gd`

`class_name PlayerInput extends Node`. Pilote du joueur, à placer en enfant d'une `Car`.

| Fonction | Description |
|---|---|
| `_ready()` | Met la priorité physique à `-1` pour passer avant la voiture. |
| `_physics_process(delta)` | Copie la force des actions `accelerate` et `brake` dans la voiture (analogique à la manette). Sur appui, appelle `shift_up`, `shift_down` ou `change_lane(±1)`. |

### AIDriver — `ai_driver.gd`

`class_name AIDriver extends Node`. Pilote IA, à placer en enfant d'une `Car`. `skill` (de 0 à 1) règle sa précision : à 0, l'erreur sur le régime visé peut atteindre ±1500 tr/min ; à 1, elle est nulle.

| Fonction | Description |
|---|---|
| `_ready()` | Priorité physique `-1`. |
| `_physics_process(delta)` | Avant le départ, choisit une fois un régime de départ visé et dose l'accélérateur pour le maintenir. Après le départ, accélère à fond et passe le rapport en atteignant son régime visé (au plus tard 200 tr/min avant le rupteur), puis vise un nouveau régime. |
| `_aim(zone_min, zone_max) -> float` | Renvoie un régime visé : le centre de la zone plus une erreur aléatoire de `(1 - skill) × 1500` au maximum. |

L'IA ne change jamais de voie et ne freine jamais.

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
├─ Camera2D
└─ UI (CanvasLayer)
   ├─ HUD (hud.tscn)
   ├─ Countdown (countdown.tscn)
   └─ PauseMenu (pause_menu.tscn)
```

**Script :** prépare la course à partir de `GameState.current_level()`, ou une course infinie si `GameState.endless_mode`. Gère le compte à rebours et la fin de course, puis envoie vers les résultats.

- **Course de niveau** : la mise est prise au « GO ! », la course finit à la ligne d'arrivée.
- **Course infinie** : `level` vaut `null` et `road.finish_distance` vaut `INF`. La circulation est lancée et le score compté à chaque frame. La course finit à l'arrêt sur une `ParkingSpot`, ou sur un accident (hitbox du joueur contre celle d'un véhicule civil).

**Machine à états :** `COUNTDOWN` → `RACING` → `FINISHED`.

**Constantes**

| Constante | Rôle |
|---|---|
| `PLAYER_LANE` / `OPPONENT_LANE` | Voies de départ : 0 et 1. |
| `CAMERA_LEAD` | La caméra regarde 200 px devant le joueur, qui est donc affiché vers le bas de l'écran. |
| `RESULTS_DELAY` | Attente de 2,5 s entre l'arrivée et l'écran de résultats. |
| `OPPONENT_VOLUME_DB` | Volume du son de l'adversaire (-4 dB), pour que le joueur entende surtout son propre moteur. |
| `ENDLESS_START` | Connecteur de la première tuile en course infinie (`&"2v"`). |
| `PARKED_SPEED` | Sous 0,3 m/s, la voiture est considérée à l'arrêt sur une place de parking. |


**Fonctions**

| Fonction | Description |
|---|---|
| `_ready()` | Priorité physique `1`, pour passer après les voitures. Construit la route (`build_endless()` ou `build_track()` avec la piste de la course) et configure les voitures. S'il n'y a pas d'adversaire (contre-la-montre ou course infinie), supprime `Opponent`. En course infinie, lance `Traffic`. Règle le niveau de l'IA, initialise le HUD et lance le compte à rebours. |
| `_process(delta)` | Met à jour la caméra. |
| `_physics_process(delta)` | Fait avancer le chrono une fois la course lancée. Détecte l'arrivée de l'adversaire, puis celle du joueur, qui termine la course. En course infinie, appelle `_update_endless()`. |
| `_unhandled_input(event)` | Touche `restart` (R) : recharge la course. Après le « GO ! », la mise ou les gains en cours sont perdus. |
| `_on_go()` | Reçu au « GO ! » : passe en `RACING`, prend la mise (`GameState.take_bet()`, course de niveau seulement) et appelle `launch()` sur les voitures. Abandonner pendant le compte à rebours ne coûte donc rien. |
| `_finish_race()` | Passe en `FINISHED`, décide de la victoire et affiche « VICTOIRE ! » ou « PERDU... ». Après le délai, appelle `GameState.register_result()` puis change de scène vers les résultats. L'enregistrement attend la fin du délai pour prendre en compte un adversaire qui arrive juste après. |
| `_update_endless()` | Ajoute les mètres de la frame au score et met à jour le HUD. Ensuite, si le joueur touche un véhicule civil, les deux s'arrêtent net et la course finit (accident). Sinon, si le joueur est arrêté sur une place de parking, la course finit aussi. |
| `_is_parked() -> bool` | `true` si le centre du joueur est dans une `ParkingSpot` (groupe `parking_spots`). |
| `_end_endless(crashed)` | Passe en `FINISHED`. Parking : affiche « GARÉ ! » avec le gain, et passe aux résultats après le délai. Accident : fige la circulation, dessine en rouge les boîtes des deux véhicules et leur zone de contact, et attend la touche Entrée pour passer aux résultats. Espace et le bouton A, qui passent les rapports, ne comptent pas. Appelle ensuite `GameState.register_endless_result()`. |
| `_draw_hitboxes()` | Après un accident, dessine en rouge transparent les zones de collision des deux véhicules : la zone de contact apparaît plus foncée. |
| `_crossing_time(car) -> float` | Instant exact du passage de la ligne, interpolé dans la frame, pour départager deux voitures arrivées dans la même frame. |
| `_update_camera()` | Centre la caméra sur l'axe de la route, au-dessus du joueur. |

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
- `LANE_WIDTH` (128 px) : sert pour l'inclinaison des voitures, la largeur de la ligne de départ en course infinie, et pour savoir si deux voies sont distinctes.
- `FRONT_MARGIN_M` (250 m) : route construite après l'arrivée.
- `ENDLESS_BACK` (720 px), `ENDLESS_AHEAD` (2000 px), `ENDLESS_BEHIND` (800 px) : en course infinie, route sous la ligne de départ, route préparée devant la caméra et route gardée derrière elle.

**Variables :** `tile_set: RoadTileSet` (réglé dans `race.tscn` sur `data/roads/road_tiles.tres`), `finish_distance` (lu sur la piste, `INF` en course infinie).

| Fonction | Description |
|---|---|
| `build_track(scene)` | Pose une piste faite à la main, puis la prolonge au hasard. |
| `build_endless(start)` | Commence une route infinie par le connecteur `start` et pose une ligne de départ à la largeur des voies. |
| `_process(delta)` | Course infinie seulement : ajoute des tuiles devant la caméra et libère celles qui sont derrière. |
| `lane_count_at(y) -> int` | Nombre de voies de la tuile à cette hauteur. |
| `lane_x(lane, y) -> float` | Position X d'une voie à la hauteur y, lue sur sa spline. |
| `lane_x_ahead(lane, y, ahead) -> float` | Position X de la voie `ahead` px plus loin. D'une tuile à l'autre, on reprend la voie la plus proche, comme une voiture. Sert à la circulation pour voir venir les voies qui se referment. |
| `lane_heading(lane, y) -> float` | Angle de la voie par rapport à la verticale, pour orienter les voitures. |
| `tile_at(y) -> RoadTile` | Tuile qui contient y : la plus proche si y est hors de la route, `null` s'il n'y a aucune tuile. |
| `nearest_lane(x, y) -> int` | Voie la plus proche de x à cette hauteur. |
| `next_lane(lane, direction, y) -> int` | Voie la plus proche dans la direction donnée, en ignorant celles qui sont superposées (écart inférieur à une demi-voie). Se base sur les X, donc l'ordre des voies dans la tuile ne compte pas. |
| `_extend_to(y)` | Ajoute des tuiles tirées au hasard jusqu'à dépasser y. S'arrête avec une erreur si aucune tuile n'entre par le connecteur attendu. |

Les tuiles tirées au hasard sont rangées sous un nœud placé avant la piste, pour que les lignes de départ et d'arrivée de la piste restent dessinées par-dessus.

### EndlessScore — `endless_score.gd`

`class_name EndlessScore extends Node`. Score de la course infinie. Chaque mètre rapporte `points_per_m × multiplicateur`, et le multiplicateur vaut `vitesse / reference_speed_kmh`. 1 km à 100 km/h rapporte 1 000 points, à 30 km/h 300. Les points par seconde montent donc avec le carré de la vitesse.

| Propriété exportée | Rôle |
|---|---|
| `reference_speed_kmh` | Vitesse qui donne un multiplicateur de 1 (100 km/h). |
| `points_per_m` | Points par mètre avant multiplicateur (1). |
| `money_per_point` | Argent par point (0,1 : 1 km à 100 km/h rapporte 100 $). |
| `crash_penalty` | Part des gains perdue en cas d'accident (0,5). |

| Fonction | Description |
|---|---|
| `add_distance(meters, speed)` | Appelée à chaque frame par la course avec les mètres parcourus et la vitesse (m/s). Met à jour `multiplier` et `points`. |
| `earnings(crashed) -> int` | Argent gagné, moins la pénalité si `crashed`. |

### Places de parking — `ParkingSpot`

`scenes/roads/parking/parking_spot.tscn` (`parking_spot.gd`, `@tool`), à instancier dans une tuile. S'y arrêter, le centre de la voiture dans le rectangle, termine la course infinie et encaisse les gains. Les voitures ne quittent pas les voies : la place doit être **posée sur une voie**, par exemple une voie qui s'écarte sur le bas-côté puis revient. Sinon, l'éditeur affiche un avertissement sur la place.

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

- **Apparition :** un véhicule tous les `spacing_m` mètres (± 50 %) parcourus par la caméra, `SPAWN_AHEAD` (1 100 px) au-dessus d'elle, hors de l'écran. La voie est tirée au hasard, parmi celles où aucun véhicule ne se trouve à moins de `SPAWN_CLEARANCE`.
- **Libération :** un véhicule à plus de `DESPAWN_BEHIND` (900 px) derrière la caméra, ou à plus de `DESPAWN_AHEAD` (1 900 px) devant elle, est libéré.
- **Suivi :** chaque véhicule reçoit une vitesse max (`speed_limit`) pour ne pas rentrer dans un véhicule dont le centre est devant le sien, joueur compris. Il en tient compte dans quatre cas :
  - le véhicule est sur sa voie ;
  - il est assez près sur le côté pour le toucher ;
  - il est sur la voie qu'il va rejoindre ;
  - il se rabat sur sa voie.

  Les voies sont regardées `LOOKAHEAD` (900 px) plus loin, pour voir venir celles qui se referment. À hauteur égale, celui de derrière recule (`BACK_OFF_RATE`), donc deux véhicules ne s'attendent jamais l'un l'autre. Le joueur, lui, ne cède à personne : c'est à lui d'éviter.

| Export | Rôle |
|---|---|
| `cars` | Scènes de véhicules (racine `TrafficCar`), tirées au hasard. |
| `spacing_m` | Distance moyenne parcourue par la caméra entre deux apparitions (40 m). |

| Fonction | Description |
|---|---|
| `start(road, player)` | Active la circulation (si `cars` n'est pas vide). |
| `hit(vehicle) -> TrafficCar` | Véhicule civil dont la zone de collision touche celle de `vehicle` (`get_touching()`), ou `null`. |
| `get_cars() -> Array[TrafficCar]` | Véhicules civils en vie. |

**`traffic_car.gd` (`TrafficCar extends LaneVehicle`)** : véhicule civil. Il roule à une vitesse de croisière tirée entre `min_speed_kmh` et `max_speed_kmh` (40 à 80 km/h), sans dépasser `speed_limit`. Il accélère à 3 m/s² et freine à 10 m/s². `body_colors` donne les teintes possibles du sprite `Visual/body`, une tirée au hasard. `crash()` l'arrête net.

**`traffic_car.tscn`** : placeholder, la voiture de course réduite à 90 % et teintée. Pour un nouveau modèle, voir [Ajouter du contenu](#ajouter-du-contenu).

### Tuiles de route — `scenes/roads/`

**`road_tile.gd` (`RoadTile`, `@tool`)** : racine de chaque scène de tuile.

```
Road2Way0 (Node2D, road_tile.gd)
├─ Decor (Node2D)        ← sprites, props… libre
│  └─ Sprite2D
└─ Lanes (Node2D)
   ├─ Lane0 (Path2D)     ← une spline par voie, dans n'importe quel ordre
   └─ Lane1 (Path2D)
```

- **Origine au centre du bord bas.** La tuile va de y = 0 (entrée) à y = -`length` (sortie). La largeur d'écran est 1280 px, donc x va de -640 à 640.
- **Voies** : chaque `Path2D` sous `Lanes` part de y = 0, finit à y = -`length` et monte tout du long. Le nombre de voies est fixe dans une tuile : pour ouvrir ou fermer une voie, on superpose deux splines à un bout.
- Les problèmes de construction apparaissent en avertissement sur le nœud racine dans l'éditeur (rafraîchi toutes les 0,5 s).

| Propriété | Rôle |
|---|---|
| `entry` | Connecteur du bord bas (`&"2v"` par défaut). La tuile peut suivre toute tuile dont `exit` porte ce nom. |
| `exit` | Connecteur du bord haut. |
| `length` | Hauteur en pixels, libre. |
| `weight` | Chance relative d'être tirée parmi les tuiles compatibles. `0` = jamais. |

| Fonction | Description |
|---|---|
| `lane_count() -> int` | Nombre de voies. |
| `lane_x(lane, y) -> float` | X d'une voie à la hauteur locale y, par recherche dichotomique dans les points de la spline. |
| `lane_profile(y) -> PackedFloat32Array` | X distincts des voies à cette hauteur, triés. Les voies superposées comptent une fois. Sert à comparer les raccords. |
| `get_problems() -> PackedStringArray` | Pas de voie, spline qui ne commence pas en 0 ou ne finit pas en -`length`, spline qui redescend. |

**`data/road_tile_set.gd` (`RoadTileSet`)** : catalogue, avec `tiles: Array[PackedScene]`.

| Fonction | Description |
|---|---|
| `pick(connector, rng) -> PackedScene` | Tire une tuile dont `entry` vaut `connector`, selon les poids. `null` s'il n'y en a aucune. Les connecteurs sont lus une fois par scène, puis gardés en cache. |
| `check() -> PackedStringArray` | Problèmes de chaque tuile, voies qui ne tombent pas aux mêmes X pour un même connecteur, connecteurs de sortie qu'aucune tuile ne prend en entrée (la route s'y arrêterait). |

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
| `_ready()` | Branche les boutons Jouer (choix de course), Options, Crédits et Quitter. Le bouton Quitter est caché dans la version web, où quitter n'a pas de sens. |

### level_select.tscn / level_select.gd

Liste des courses, générée à partir de `GameState.levels`, suivie du bouton de course infinie (toujours ouvert). L'argent est affiché sous le titre (`%Money`). Une course reste verrouillée tant que la précédente n'est pas gagnée, et désactivée sans assez d'argent pour sa mise min. Choisir une course ouvre le choix de la mise (`%BetPanel`) à la place de la liste.

| Fonction | Description |
|---|---|
| `_ready()` | Branche le panneau de mise, affiche l'argent, crée un bouton par course dans `%LevelList` puis celui de la course infinie. Donne le focus au dernier mode joué, ou à la course infinie si cette course est désactivée. |
| `_unhandled_input(event)` | `ui_cancel` ferme le choix de la mise. |
| `_make_level_button(index) -> Button` | Crée le bouton d'une course : numéro, titre, distance (lue sur la piste), record éventuel. Le bouton est désactivé avec la mention « (pas de piste) », « (verrouillée) » ou « (mise min …) » s'il y a lieu. Affiche la description au survol et au focus. |
| `_make_endless_button() -> Button` | Crée le bouton « ∞ Course infinie », avec le record de points, et sa description. |
| `_show_description(level)` | Affiche dans `%Description` le texte de la course, le défi (adversaire ou temps à battre) et la fourchette de mise. |
| `_open_bet(index)` | Mémorise la course choisie et ouvre le choix de la mise. `%BetSlider` va de la mise min à `GameState.max_bet()`, par pas de 10 $, et part de la dernière mise jouée. |
| `_close_bet()` | Revient à la liste. |
| `_on_bet_changed(value)` | Met à jour `%BetLabel` et rappelle les règles dans `%Description`. |
| `_on_bet_confirmed()` | « Parier et courir » : enregistre la mise dans `GameState.bet`, désactive le mode infini et lance la course. |
| `_start_endless()` | Active le mode infini et lance la scène de course. |

### results.tscn / results.gd

Écran de fin de course. Il lit `GameState.last_result`.

| Élément | Rôle |
|---|---|
| `_next_level_index` | Index de la course suivante, calculé une seule fois à la création. Un double appui sur « Course suivante » ne peut donc pas sauter de course. |
| `_ready()` | Remplit l'écran selon le mode (fonctions ci-dessous), affiche l'argent (`%Money`), branche les boutons et donne le focus au premier bouton utilisable. |
| `_show_level(result)` | Course de niveau. Affiche le titre (« VICTOIRE ! » en vert ou « DÉFAITE » en rouge), le nom de la course, le temps du joueur, le temps de l'adversaire (ou le temps à battre), le record (avec « NOUVEAU RECORD ! » s'il y a lieu) et la mise gagnée ou perdue (`%Gain`). « Course suivante » n'apparaît qu'après une victoire, s'il reste une course. « Rejouer » reprend la même mise, bornée à l'argent restant. Sans assez d'argent pour la mise min, il est désactivé (« Pas assez d'argent »). |
| `_show_endless(result)` | Course infinie. Affiche « GARÉ ! » ou « ACCIDENT ! », la distance, le score, le record de points et le gain, avec la somme perdue dans l'accident s'il y a lieu. |
| `_on_next_pressed()` | Passe à la course suivante et ouvre le choix des courses, pour choisir la mise. |
| `_time_text(seconds) -> String` | Formate un temps, ou affiche « — » si le temps est négatif (pas de temps). |

### options.tscn / options.gd

Réglages : volume, plein écran, et rappel des contrôles (texte fixe dans la scène).

| Fonction | Description |
|---|---|
| `_ready()` | Initialise les contrôles avec les valeurs de `GameState` et les branche. |
| `_on_volume_changed(value)` | Applique le volume immédiatement. |
| `_on_fullscreen_toggled(enabled)` | Bascule le plein écran immédiatement. |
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

## Ajouter du contenu

**Une nouvelle course**

1. Dupliquer une piste de `scenes/tracks/`. Dans sa scène, ajouter ou réordonner les tuiles sous `Tiles` (elles s'empilent toutes seules), puis placer `Start` et `Finish`. La distance s'affiche à côté de l'arrivée.
2. Dupliquer un `.tres` de `data/levels/`, l'assigner à la piste dans `track` et régler le reste dans l'inspecteur.
3. L'ajouter à la liste `levels` dans `autoload/game_state.gd`. L'ordre de la liste est l'ordre de déblocage.
4. Lancer `tools/check_road_tiles.gd`.

**Une nouvelle tuile de route**

1. Dupliquer une scène de `scenes/roads/`, ou créer un `Node2D` avec `road_tile.gd`, un nœud `Decor` et un nœud `Lanes`.
2. Régler `length`, puis tracer une `Path2D` par voie sous `Lanes`, de y = 0 à y = -`length`.
3. Régler `entry` et `exit`. Une nouvelle famille de raccords (par exemple `&"3v"`) a besoin d'au moins une tuile qui y entre, sinon la route s'arrête.
4. Pour qu'elle soit tirée au hasard (course infinie et prolongement des pistes), l'ajouter à `tiles` dans `data/roads/road_tiles.tres`, puis lancer `tools/check_road_tiles.gd`. Pour les pistes à la main, il suffit de l'instancier sous `Tiles`.

**Une tuile avec places de parking**

1. Dans une tuile, tracer une voie qui s'écarte de la route puis la rejoint : deux splines superposées en bas qui se séparent, puis se superposent à nouveau en haut.
2. Instancier `scenes/roads/parking/parking_spot.tscn` sur cette voie. Un avertissement s'affiche si aucune voie ne passe dans la place.
3. Ajouter la tuile au catalogue avec un `weight` assez bas pour que les places restent rares.

**Un nouveau véhicule civil**

1. Dupliquer `scenes/traffic/traffic_car.tscn`, remplacer les sprites sous `Visual`, redessiner la forme de `Visual/Hitbox` sur le nouveau sprite, puis régler les vitesses et `body_colors` (vide = garder la couleur des sprites).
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

**Remplacer les graphismes placeholder**

| Élément | Où |
|---|---|
| Voiture | Enfants de `Visual` dans `car.tscn` |
| Route et décor | Scènes de tuiles dans `scenes/roads/` (voir [Tuiles de route](#tuiles-de-route--scenesroads)) |
| Compte-tours | `_draw()` de `tachometer.gd` |
| Barre de progression | `_draw()` de `race_progress.gd` |
| Polices et styles des menus | `ui/theme.tres` |
| Sons de voiture | Propriétés du nœud `EngineAudio` dans `car.tscn` (voir [Sons et générateur](#sons-et-générateur)) |
