extends Node2D
# Main.gd
# Game controller: game states, input, levels, countdown timer, health,
# sword combat, soldiers, hints and score.

const MazeLib = preload("res://scripts/Maze.gd")
const SoldierScript = preload("res://scripts/Soldier.gd")

const MAX_LEVEL = 5
const HUD_HEIGHT = 48
const MARGIN = 16
const MOVE_DELAY = 0.12         # seconds between moves while a key is held
const HINT_DURATION = 3.0       # seconds the hint path stays visible
const HINT_TIME_COST = 10.0     # seconds taken off the clock per hint
const STATUS_DURATION = 2.5
const MAX_HEALTH = 3
const INVULNERABLE_TIME = 1.0   # seconds of safety after being hit
const LOW_TIME_WARNING = 10.0

enum State { TITLE, PLAYING, LEVEL_DONE, FAILED, GAME_WON }

onready var maze = $Maze
onready var player = $Maze/Player
onready var info_label = $HUD/Info
onready var status_label = $HUD/Status
onready var overlay = $HUD/Overlay
onready var message_label = $HUD/Overlay/Message

var state = State.TITLE
var level = 1
var level_seed = 0
var moves = 0
var time_limit = 0.0
var time_left = 0.0
var hints_used = 0
var has_key = false
var health = MAX_HEALTH
var invulnerable_timer = 0.0
var soldiers = []
var soldiers_defeated = 0
var optimal_moves = 0
var total_score = 0
var move_cooldown = 0.0
var hint_timer = 0.0
var status_timer = 0.0
var rng = RandomNumberGenerator.new()


func _ready():
	rng.randomize()
	show_title()


# ---------------------------------------------------------------- screens

func show_title():
	state = State.TITLE
	clear_soldiers()
	show_overlay("M A Z E   P U Z Z L E\n\n"
		+ "A SOLDIER guards the KEY. Defeat him with your sword,\n"
		+ "take the key, and escape through the EXIT before time runs out!\n"
		+ "Clear all %d levels. From level 4 a second soldier guards the exit.\n\n" % MAX_LEVEL
		+ "Arrow keys / WASD  -  move\n"
		+ "SPACE or J  -  swing your sword (in the direction you face)\n"
		+ "H  -  hint (shows the way for 3 s, costs 10 s)\n"
		+ "R  -  restart this maze\n\n"
		+ "When a soldier shows \"!\" he is about to strike - step back!\n\n"
		+ "Press ENTER to start")
	info_label.text = ""
	status_label.text = ""
	update()


func show_overlay(text):
	message_label.text = text
	overlay.visible = true


func flash_status(text):
	status_label.text = text
	status_timer = STATUS_DURATION


# ---------------------------------------------------------------- levels

func new_level():
	level_seed = rng.randi()
	start_level()


# (Re)starts the current level using level_seed, so R replays the same maze.
func start_level():
	var cols = 8 + (level - 1) * 4
	var rows = 5 + (level - 1) * 2
	maze.generate(cols, rows, level_seed)

	# Fit the maze into the window below the HUD and centre it.
	var view = get_viewport_rect().size
	var avail = Vector2(view.x - MARGIN * 2, view.y - HUD_HEIGHT - MARGIN * 2)
	var cs = floor(min(avail.x / cols, avail.y / rows))
	maze.cell_size = cs
	var maze_px = Vector2(cols, rows) * cs
	maze.position = Vector2((view.x - maze_px.x) / 2.0,
		HUD_HEIGHT + MARGIN + (avail.y - maze_px.y) / 2.0).floor()

	moves = 0
	hints_used = 0
	has_key = false
	health = MAX_HEALTH
	invulnerable_timer = 0.0
	soldiers_defeated = 0
	hint_timer = 0.0
	move_cooldown = 0.0

	var to_key = maze.shortest_path(maze.start_cell, maze.key_cell)
	var to_exit = maze.shortest_path(maze.key_cell, maze.exit_cell)
	optimal_moves = to_key.size() - 1 + to_exit.size() - 1

	player.setup(maze.start_cell, maze.cell_to_pos(maze.start_cell), cs)
	spawn_soldiers(to_key, to_exit)

	# Time limit: enough to walk the best route at a steady pace, plus extra
	# for exploring and for each soldier to fight.
	time_limit = ceil(optimal_moves * 0.4 + 30 + soldiers.size() * 10)
	time_left = time_limit

	maze.update()
	update()
	overlay.visible = false
	state = State.PLAYING
	flash_status("Level %d - defeat the soldier and grab the key!" % level)
	update_hud()


# Soldiers get tougher and faster each level.
func spawn_soldiers(to_key, to_exit):
	clear_soldiers()
	var hp = 2 + int(floor((level - 1) / 2.0))  # 2, 2, 3, 3, 4
	var step = 0.45 - 0.04 * (level - 1)       # time between soldier steps
	var windup = 0.55 - 0.03 * (level - 1)     # warning time before a strike

	# Key guard: stands 2 cells before the key on the route from the start.
	var post = to_key[max(1, to_key.size() - 3)]
	add_soldier(post, hp, step, windup, true)
	maze.key_guarded = true

	# Exit guard from level 4: stands 2 cells before the exit.
	if level >= 4 and to_exit.size() >= 4 and soldier_at(to_exit[to_exit.size() - 3]) == null:
		add_soldier(to_exit[to_exit.size() - 3], hp, step, windup, false)


func add_soldier(post, hp, step, windup, is_key_guard):
	var s = SoldierScript.new()
	maze.add_child(s)
	maze.move_child(player, maze.get_child_count() - 1)  # player drawn on top
	s.setup(maze, self, post, hp, step, windup, is_key_guard)
	s.connect("hit_player", self, "_on_soldier_hit_player")
	s.connect("defeated", self, "_on_soldier_defeated")
	soldiers.append(s)


func clear_soldiers():
	for s in soldiers:
		s.queue_free()
	soldiers = []


func complete_level():
	state = State.LEVEL_DONE
	maze.set_hint([])
	var score = calculate_score()
	total_score += score
	var text = "LEVEL %d COMPLETE!\n\n" % level
	text += "Time left: %.1f s of %d s\n" % [time_left, time_limit]
	text += "Moves: %d   (best possible: %d)\n" % [moves, optimal_moves]
	text += "Soldiers defeated: %d   Health left: %d/%d   Hints used: %d\n\n" % [soldiers_defeated, health, MAX_HEALTH, hints_used]
	text += "Level score: %d\nTotal score: %d\n\n" % [score, total_score]
	if level >= MAX_LEVEL:
		state = State.GAME_WON
		text += "*** YOU ESCAPED EVERY MAZE! ***\n\nPress ENTER to play again"
	else:
		text += "Press ENTER for level %d" % (level + 1)
	show_overlay(text)


func fail_level(reason):
	state = State.FAILED
	maze.set_hint([])
	show_overlay("%s\n\nLevel %d   Total score: %d\n\nPress ENTER to try this maze again" % [reason, level, total_score])


# Score rewards bigger levels, time left, health and beaten soldiers,
# and takes points off for wasted moves and hints.
func calculate_score():
	var score = 1000 + level * 250
	score += int(time_left) * 10
	score += health * 100
	score += soldiers_defeated * 200
	score -= max(0, moves - optimal_moves) * 3
	score -= hints_used * 150
	return int(max(100, score))


# ---------------------------------------------------------------- input

func _unhandled_input(event):
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match state:
		State.TITLE:
			if event.is_action_pressed("ui_accept"):
				level = 1
				total_score = 0
				new_level()
		State.PLAYING:
			if event.scancode == KEY_SPACE or event.scancode == KEY_J:
				attack()
			elif event.scancode == KEY_R:
				start_level()
				flash_status("Maze restarted.")
			elif event.scancode == KEY_H:
				use_hint()
		State.LEVEL_DONE:
			if event.is_action_pressed("ui_accept"):
				level += 1
				new_level()
		State.FAILED:
			if event.is_action_pressed("ui_accept"):
				start_level()
		State.GAME_WON:
			if event.is_action_pressed("ui_accept"):
				show_title()


# Returns the direction bit of the key being held, or 0.
func read_direction():
	if Input.is_action_pressed("ui_up") or Input.is_key_pressed(KEY_W):
		return MazeLib.N
	if Input.is_action_pressed("ui_down") or Input.is_key_pressed(KEY_S):
		return MazeLib.S
	if Input.is_action_pressed("ui_left") or Input.is_key_pressed(KEY_A):
		return MazeLib.W
	if Input.is_action_pressed("ui_right") or Input.is_key_pressed(KEY_D):
		return MazeLib.E
	return 0


func _process(delta):
	if status_timer > 0.0:
		status_timer -= delta
		if status_timer <= 0.0:
			status_label.text = ""

	if state != State.PLAYING:
		return

	time_left -= delta
	if time_left <= 0.0:
		time_left = 0.0
		update_hud()
		fail_level("TIME'S UP!")
		return

	invulnerable_timer -= delta

	if hint_timer > 0.0:
		hint_timer -= delta
		if hint_timer <= 0.0:
			maze.set_hint([])

	for s in soldiers:
		s.tick(delta)
		if state != State.PLAYING:
			return

	move_cooldown -= delta
	if move_cooldown <= 0.0:
		var d = read_direction()
		if d != 0:
			try_move(d)

	update_hud()


# ---------------------------------------------------------------- gameplay

func soldier_at(cell):
	for s in soldiers:
		if s.alive and s.cell == cell:
			return s
	return null


# Used by soldiers so they never walk into the player or each other.
func is_blocked(cell, asking_soldier):
	if cell == player.cell:
		return true
	var s = soldier_at(cell)
	return s != null and s != asking_soldier


func key_guard_alive():
	for s in soldiers:
		if s.alive and s.guards_key:
			return true
	return false


func try_move(d):
	move_cooldown = MOVE_DELAY
	var current = player.cell
	var direction = maze.dir_vector(d)
	player.face(d, direction)

	if not maze.can_move(current, d):
		player.bump(direction)
		return

	var next = current + direction
	if soldier_at(next) != null:
		player.bump(direction)
		flash_status("A soldier blocks the way - press SPACE to fight!")
		return
	if next == maze.exit_cell and not has_key:
		player.bump(direction)
		flash_status("The exit is locked - find the key first!")
		return

	moves += 1
	player.move_to(next, maze.cell_to_pos(next))
	maze.mark_visited(next)

	if next == maze.key_cell:
		try_take_key()

	if hint_timer > 0.0:
		show_hint_path()

	if next == maze.exit_cell:
		complete_level()


func try_take_key():
	if has_key:
		return
	if key_guard_alive():
		flash_status("The soldier guards the key - defeat him first!")
		return
	has_key = true
	maze.key_taken = true
	maze.update()
	flash_status("You found the key! The exit is now open.")


# Swing the sword at the cell the player is facing (walls block the blade).
func attack():
	if not player.can_attack():
		return
	player.swing()
	if not maze.can_move(player.cell, player.facing_dir):
		return
	var s = soldier_at(player.cell + player.facing)
	if s != null:
		s.take_hit()


func _on_soldier_hit_player(_soldier):
	if invulnerable_timer > 0.0 or state != State.PLAYING:
		return
	health -= 1
	invulnerable_timer = INVULNERABLE_TIME
	player.hurt(INVULNERABLE_TIME)
	update()
	if health <= 0:
		fail_level("YOU WERE DEFEATED BY THE SOLDIER!")
	else:
		flash_status("Ouch! The soldier hit you.")


func _on_soldier_defeated(soldier):
	soldiers_defeated += 1
	if soldier.guards_key:
		maze.key_guarded = false
		maze.update()
		flash_status("Soldier defeated! Take the key.")
		if player.cell == maze.key_cell:
			try_take_key()
	else:
		flash_status("Exit guard defeated!")
	if hint_timer > 0.0:
		show_hint_path()


func current_goal():
	return maze.exit_cell if has_key else maze.key_cell


func use_hint():
	hints_used += 1
	time_left -= HINT_TIME_COST
	hint_timer = HINT_DURATION
	show_hint_path()
	flash_status("Hint! -%d seconds" % HINT_TIME_COST)


func show_hint_path():
	maze.set_hint(maze.shortest_path(player.cell, current_goal()))


func update_hud():
	var goal = "Reach the EXIT"
	if not has_key:
		goal = "Defeat the soldier" if key_guard_alive() else "Take the KEY"
	info_label.text = "Level %d/%d    Time left: %.1f s    Moves: %d    Hints: %d    Score: %d    Goal: %s" % [
		level, MAX_LEVEL, max(0.0, time_left), moves, hints_used, total_score, goal]
	if time_left <= LOW_TIME_WARNING:
		info_label.modulate = Color(1, 0.35, 0.35)
	else:
		info_label.modulate = Color(1, 1, 1)


# Hearts in the top-right corner show the player's health.
func _draw():
	if state == State.TITLE:
		return
	var view_w = get_viewport_rect().size.x
	for i in range(MAX_HEALTH):
		var c = Color(0.9, 0.2, 0.3) if i < health else Color(0.3, 0.3, 0.35)
		var p = Vector2(view_w - 30 - (MAX_HEALTH - 1 - i) * 26, 20)
		draw_circle(p + Vector2(-5, 0), 6, c)
		draw_circle(p + Vector2(5, 0), 6, c)
		draw_colored_polygon(PoolVector2Array([p + Vector2(-11, 2), p + Vector2(11, 2), p + Vector2(0, 14)]), c)
