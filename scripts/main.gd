class_name Main
extends Control
## The conductor. Shows the pixelated 3D view, swaps screens, and moves the run along:
## menu -> wave -> choose an evolution -> (new form) -> next wave -> ... -> game over.

enum Mode { MENU, PLAYING, CHOOSING, MOLTING, FORM, PAUSED, GAME_OVER } ## which screen the game is on

const WORLD := preload("res://scenes/world.tscn") ## the arena scene, made fresh for every run
const HEAL_BETWEEN_WAVES := 0.3 ## share of max health restored after a wave

var mode := Mode.MENU ## the screen showing now

var _last_offer: Array[StringName] = [] ## last three cards, so the same ones don't come straight back

@onready var view: SubViewportContainer = $View ## shows the pixelated 3D picture
@onready var viewport: SubViewport = $View/SubViewport ## where the 3D world is drawn, at low resolution
@onready var overlay: Overlay = $UI/Overlay ## floating numbers and names
@onready var hud: Hud = $UI/Hud ## health, fire and wave bars
@onready var menu: MainMenu = $UI/MainMenu ## main menu
@onready var chooser: EvolutionScreen = $UI/EvolutionScreen ## the three upgrade cards
@onready var form_screen: FormScreen = _find_form_screen() ## new form announcement
@onready var pause_menu: PauseMenu = $UI/PauseMenu ## pause screen
@onready var game_over: GameOverScreen = $UI/GameOver ## results screen
@onready var fade: ColorRect = $UI/Fade ## black cover used between screens


## Connects every screen's buttons, makes a world and opens the main menu.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	resized.connect(_layout)
	_layout()
	menu.play_pressed.connect(start_run)
	menu.practice_pressed.connect(start_practice)
	menu.quit_pressed.connect(func() -> void: get_tree().quit())
	pause_menu.resumed.connect(_resume)
	pause_menu.restarted.connect(func() -> void: _to_run_from_scratch())
	pause_menu.left.connect(func() -> void: _to_menu())
	game_over.retried.connect(func() -> void: _to_run_from_scratch())
	game_over.left.connect(func() -> void: _to_menu())
	chooser.chosen.connect(_on_evolution_chosen)
	form_screen.continued.connect(_on_form_seen)
	Game.wave_cleared.connect(_on_wave_cleared)
	Game.player_died.connect(_on_player_died)
	_new_world()
	_show(Mode.MENU)
	fade.color.a = 1.0
	create_tween().tween_property(fade, "color:a", 0.0, 0.6)


## An editor window left open from an older version can save its old main.tscn over a newer one.
## If that happened and the screen is missing, make it here.
func _find_form_screen() -> FormScreen:
	var f := get_node_or_null("UI/FormScreen") as FormScreen
	if f == null:
		f = FormScreen.new()
		f.hide()
		$UI.add_child(f)
		$UI.move_child(f, $UI/PauseMenu.get_index())
	return f


## Fits the 3D picture and the mouse cursor to the window size.
func _layout() -> void:
	var m := CameraRig.MARGIN
	view.size = size + Vector2(m, m) * 2.0
	view.position = -Vector2(m, m)
	if DisplayServer.get_name() != "headless":
		var s := clampi(int(get_window().size.y / 360.0), 1, 4)
		Input.set_custom_mouse_cursor(UiKit.cursor(s), Input.CURSOR_ARROW, Vector2(5.5, 5.5) * s)


## Keeps the picture steady and the aim point current.
func _process(_delta: float) -> void:
	var world := Game.world
	if world == null or not world.is_node_ready():
		return
	# Slide the finished picture by the fraction of a pixel the camera could not move.
	var m := float(CameraRig.MARGIN)
	var sub := world.camera_rig.subpixel
	view.position = Vector2(-m - sub.x, -m + sub.y)
	_update_aim(world)


## Finds the spot on the floor under the mouse.
func _update_aim(world: GameWorld) -> void:
	var cam := world.camera_rig.cam
	var p := view.get_local_mouse_position()
	var from := cam.project_ray_origin(p)
	var dir := cam.project_ray_normal(p)
	if absf(dir.y) > 0.001:
		# Follow the mouse ray down to half a metre above the floor
		Game.aim_point = from - dir * ((from.y - 0.5) / dir.y)
		Game.aim_point.y = 0.0


## Esc pauses and unpauses.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if mode == Mode.PLAYING:
			_pause()
		elif mode == Mode.PAUSED:
			_resume()


## Pauses when the player switches to another window.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready() and mode == Mode.PLAYING and not OS.has_feature("movie"):
		_pause()


# --- run flow ----------------------------------------------------------------------------------

## Throws away the old arena and builds a new one, at a later level for practice.
func _new_world(level := 1) -> void:
	GameWorld.start_level = level
	Game.practice = level > 1
	_last_offer.clear()
	Sfx.stop_loops()
	if Game.world and is_instance_valid(Game.world):
		var old := Game.world
		viewport.remove_child(old)
		old.queue_free()
	Game.reset_run()
	var w: GameWorld = WORLD.instantiate()
	viewport.add_child(w)
	# Practice: pick random upgrades and the matching form
	if level > 1:
		w.player.ranks = UpgradeDB.random_build(level)
		w.player.level = level
		w.player.take_form()
		w.player.health = w.player.max_health


## Switches to a screen: what is visible, paused and playing in the background.
func _show(m: Mode) -> void:
	mode = m
	# Freeze the arena behind the cards, the form screen and the pause menu
	get_tree().paused = m == Mode.CHOOSING or m == Mode.PAUSED or m == Mode.FORM
	menu.visible = m == Mode.MENU
	hud.visible = m == Mode.PLAYING or m == Mode.MOLTING or m == Mode.PAUSED
	overlay.visible = hud.visible
	chooser.visible = m == Mode.CHOOSING
	form_screen.visible = m == Mode.FORM
	pause_menu.visible = m == Mode.PAUSED
	game_over.visible = m == Mode.GAME_OVER
	Sfx.music_dim(m == Mode.PAUSED or m == Mode.CHOOSING or m == Mode.MOLTING or m == Mode.FORM)
	var rig := Game.world.camera_rig
	match m:
		# Close, low camera on the sleeping dragon
		Mode.MENU:
			menu.open()
			Sfx.music("music_menu")
			rig.zoom = 3.4
			rig.target_zoom = 3.4
			rig.pitch = 24.0
			rig.target_pitch = 24.0
			rig.menu_offset = Vector3(-1.75, 1.0, 0)
			rig.snap_to(rig.menu_offset)
			Game.player.rotation.y = deg_to_rad(-34)
		# Normal play camera and the music for this form
		Mode.PLAYING:
			rig.target_zoom = CameraRig.FORM_ZOOM[Game.player.stage]
			rig.target_pitch = CameraRig.PITCH_DEG
			Sfx.battle_music(Game.player.stage)


## Starts playing in the world that is already loaded.
func start_run() -> void:
	_show(Mode.PLAYING)
	hud.begin()
	Game.world.begin_run()


## Jumps in at a later level with a random set of evolutions.
func start_practice(level: int) -> void:
	_fade_through(func() -> void:
		_new_world(level)
		start_run())


## Restarts at the level this run began at.
func _to_run_from_scratch() -> void:
	var level := GameWorld.start_level
	await _fade_through(func() -> void:
		_new_world(level)
		start_run())


## Leaves the run and returns to the main menu.
func _to_menu() -> void:
	await _fade_through(func() -> void:
		_new_world()
		_show(Mode.MENU))


## Fades to black, makes the change, then fades back in.
func _fade_through(change: Callable) -> void:
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, 0.22)
	tw.tween_callback(change)
	tw.tween_property(fade, "color:a", 0.0, 0.3)
	await tw.finished


## Opens the pause menu.
func _pause() -> void:
	Sfx.stop_loops()
	_show(Mode.PAUSED)
	pause_menu.open()


## Returns to the fight.
func _resume() -> void:
	_show(Mode.PLAYING)


## Heals the dragon a little, then offers three upgrades.
func _on_wave_cleared(_n: int) -> void:
	Sfx.play("wave_clear", -4.0, 0.0)
	Game.world.clear_projectiles()
	var p := Game.player
	p.heal(p.max_health * HEAL_BETWEEN_WAVES)
	await get_tree().create_timer(1.1, false).timeout
	if mode != Mode.PLAYING or p != Game.player or not p.alive:
		return # restarted or left in the meantime
	var next := Game.wave + 1
	var offer := UpgradeDB.offer(p.ranks, next, 3, _last_offer)
	# Everything is maxed out: heal fully and carry on
	if offer.is_empty():
		p.heal(p.max_health)
		_next_wave()
		return
	_last_offer = offer.duplicate()
	Sfx.stop_loops()
	chooser.present(p.ranks, p.stage, next, offer)
	_show(Mode.CHOOSING)


## Gives the dragon the chosen upgrade and moves on.
func _on_evolution_chosen(id: StringName) -> void:
	_show(Mode.PLAYING)
	Sfx.play("evolve", -2.0, 0.0)
	Game.player.evolve(id)
	_next_wave()


## One wave is one level. At 10, 20, 30, 40 and 50 the dragon molts before the wave begins.
func _next_wave() -> void:
	var next := Game.wave + 1
	if Game.player.set_level(next):
		_molt()
	else:
		Game.world.director.start_wave(next)


# --- new forms ---------------------------------------------------------------------------------

## Plays the transformation: embers gather, the shell bursts, the arena grows.
func _molt() -> void:
	var world := Game.world
	var p := Game.player
	_show(Mode.MOLTING)
	p.controllable = false
	p.invulnerable = true
	var rig := world.camera_rig
	rig.target_zoom = CameraRig.FORM_ZOOM[p.stage] * 1.45
	p.model.asleep = true
	Sfx.play("molt", -1.0, 0.0)
	# Embers gather on the curled-up dragon
	for i in 16:
		await get_tree().create_timer(0.085, false).timeout
		# Stop if the player quit to the menu meanwhile
		if not is_instance_valid(world) or Game.world != world:
			return
		for n in 5:
			var a := randf() * TAU
			var from := p.global_position + Vector3(cos(a), 0.2, sin(a)) * randf_range(2.0, 4.0) * p.size
			world.fx.beam(from, from.lerp(p.global_position + Vector3.UP * 0.6, 0.35), Color("ffb35c"), 0.2, 0.06 * p.size)
			world.fx.ember(from, Color("ff9a2e"), 1.0, 0.1 * p.size, 0.5)
		p.model.play_flash(i / 18.0)
		Game.shake(0.03 + i * 0.006)
	# The shell bursts, the walls come down
	p.take_form()
	p.model.asleep = false
	p.model.play_roar()
	Sfx.play("roar", 1.0, 0.0, [1.0, 1.0, 0.9, 0.82, 0.74, 0.66][p.stage])
	Sfx.play("blast", -5.0, 0.0, 0.7)
	world.arena.expand(p.stage)
	world.set_mood(p.stage, 2.0)
	world.fx.burst(p.global_position + Vector3.UP * 0.8, [DragonModel.HIDE[p.stage - 1], DragonModel.HIDE_LIGHT[p.stage - 1], VoxelModel.glow(Color("ffb35c"))], 110, 9.0, 0.17, 1.2, 12.0, 1.5, 0.7 * p.size)
	world.fx.ring(p.global_position, 9.0 * p.size, Color("ffb35c"), 0.8)
	world.fx.ring(p.global_position, 5.0 * p.size, Color("fff0c0"), 0.5)
	world.fx.flash(p.global_position, Color("ff9a4a"), 8.0, 16.0, 1.0)
	rig.target_zoom = CameraRig.FORM_ZOOM[p.stage]
	Game.shake(1.0)
	await get_tree().create_timer(0.6, false).timeout
	if is_instance_valid(world) and Game.world == world:
		Game.shake(0.7)
	await get_tree().create_timer(1.3, false).timeout
	if not is_instance_valid(world) or Game.world != world:
		return
	form_screen.present(p.level, p.ranks, p.stage, p)
	_show(Mode.FORM)


## Hands control back and starts the next wave.
func _on_form_seen() -> void:
	_show(Mode.PLAYING)
	Game.player.controllable = true
	Game.player.invulnerable = false
	hud.remind()
	Game.world.director.start_wave(Game.wave + 1)


## Saves the best run, waits for the death to play out, then shows the results.
func _on_player_died() -> void:
	Sfx.stop_loops()
	var record := false if Game.practice else Settings.submit_run(Game.wave, Game.kills)
	var world := Game.world
	await get_tree().create_timer(1.9, true, false, true).timeout
	if Game.world != world:
		return
	game_over.present(record)
	_show(Mode.GAME_OVER)
