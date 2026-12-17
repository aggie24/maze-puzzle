extends Node2D
# Main.gd
# Game controller: game states, input, levels, timer, moves, hints and score.

const MazeLib = preload("res://scripts/Maze.gd")

const MAX_LEVEL = 5
const HUD_HEIGHT = 48
const MARGIN = 16
const MOVE_DELAY = 0.12        # seconds between moves while a key is held
const HINT_DURATION = 3.0      # seconds the hint path stays visible
const HINT_TIME_PENALTY = 10.0 # seconds added to the timer per hint
const STATUS_DURATION = 2.5

enum State { TITLE, PLAYING, LEVEL_DONE, GAME_WON }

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
var elapsed = 0.0
var hints_used = 0
var has_key = false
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
	show_overlay("M A Z E   P U Z Z L E\n\n"
		+ "Find the KEY to unlock the EXIT door.\n"
		+ "Mazes get bigger every level - clear all %d levels!\n\n" % MAX_LEVEL
		+ "Arrow keys / WASD  -  move\n"
		+ "H  -  hint (shows the way for %d s, +%d s penalty)\n" % [HINT_DURATION, HINT_TIME_PENALTY]
		+ "R  -  restart this maze\n\n"
		+ "Press ENTER to start")
	info_label.text = ""
	status_label.text = ""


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
	elapsed = 0.0
	hints_used = 0
	has_key = false
	hint_timer = 0.0
	move_cooldown = 0.0
	optimal_moves = (maze.shortest_path(maze.start_cell, maze.key_cell).size() - 1
		+ maze.shortest_path(maze.key_cell, maze.exit_cell).size() - 1)

	player.setup(maze.start_cell, maze.cell_to_pos(maze.start_cell), cs)
	maze.update()
	overlay.visible = false
	state = State.PLAYING
	flash_status("Level %d - find the key!" % level)
	update_hud()


func complete_level():
	state = State.LEVEL_DONE
	maze.set_hint([])
	var score = calculate_score()
	total_score += score
	var text = "LEVEL %d COMPLETE!\n\n" % level
	text += "Time: %.1f s\nMoves: %d   (best possible: %d)\nHints used: %d\n\n" % [elapsed, moves, optimal_moves, hints_used]
	text += "Level score: %d\nTotal score: %d\n\n" % [score, total_score]
	if level >= MAX_LEVEL:
		state = State.GAME_WON
		text += "*** YOU ESCAPED EVERY MAZE! ***\n\nPress ENTER to play again"
	else:
		text += "Press ENTER for level %d" % (level + 1)
	show_overlay(text)


# Score rewards bigger levels and punishes wasted moves, time and hints.
func calculate_score():
	var base = 1000 + level * 250
	var wasted_moves = max(0, moves - optimal_moves)
	var score = base - wasted_moves * 5 - int(elapsed) * 3 - hints_used * 150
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
			if event.scancode == KEY_R:
				start_level()
				flash_status("Maze restarted.")
			elif event.scancode == KEY_H:
				use_hint()
		State.LEVEL_DONE:
			if event.is_action_pressed("ui_accept"):
				level += 1
				new_level()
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

	elapsed += delta

	if hint_timer > 0.0:
		hint_timer -= delta
		if hint_timer <= 0.0:
			maze.set_hint([])

	move_cooldown -= delta
	if move_cooldown <= 0.0:
		var d = read_direction()
		if d != 0:
			try_move(d)

	update_hud()


# ---------------------------------------------------------------- gameplay

func try_move(d):
	move_cooldown = MOVE_DELAY
	var current = player.cell
	var direction = maze.dir_vector(d)

	if not maze.can_move(current, d):
		player.bump(direction)
		return

	var next = current + direction
	if next == maze.exit_cell and not has_key:
		player.bump(direction)
		flash_status("The exit is locked - find the key first!")
		return

	moves += 1
	player.move_to(next, maze.cell_to_pos(next))
	maze.mark_visited(next)

	if next == maze.key_cell and not has_key:
		has_key = true
		maze.key_taken = true
		maze.update()
		flash_status("You found the key! The exit is now open.")

	if hint_timer > 0.0:
		show_hint_path()

	if next == maze.exit_cell:
		complete_level()


func current_goal():
	return maze.exit_cell if has_key else maze.key_cell


func use_hint():
	hints_used += 1
	elapsed += HINT_TIME_PENALTY
	hint_timer = HINT_DURATION
	show_hint_path()
	flash_status("Hint! +%d seconds" % HINT_TIME_PENALTY)


func show_hint_path():
	maze.set_hint(maze.shortest_path(player.cell, current_goal()))


func update_hud():
	var goal = "Reach the EXIT" if has_key else "Find the KEY"
	info_label.text = "Level %d/%d    Time: %.1f s    Moves: %d    Hints: %d    Score: %d    Goal: %s" % [
		level, MAX_LEVEL, elapsed, moves, hints_used, total_score, goal]
