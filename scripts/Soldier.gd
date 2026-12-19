extends Node2D
# Soldier.gd
# An enemy soldier that guards a spot in the maze (its "post").
#
# Behaviour (a small state machine, updated by Main through tick()):
#   GUARD   - stands at its post or walks back to it.
#   CHASE   - if the player comes within CHASE_RANGE steps (and is not too far
#             from the post), it walks towards the player along the BFS path.
#   WINDUP  - when next to the player it raises its sword (shown with a "!")
#             and strikes after a short delay. Moving away dodges the blow.
#   STUNNED - after being hit by the player's sword it is stunned briefly.
#             It cannot be stunned again for a moment ("poise"), so the
#             player cannot just spam the sword.

const MazeLib = preload("res://scripts/Maze.gd")

signal hit_player(soldier)
signal defeated(soldier)

const CHASE_RANGE = 5      # steps: how close the player must be to be chased
const LEASH = 7            # steps: never chase further than this from the post
const ATTACK_COOLDOWN = 0.9
const STUN_TIME = 0.5
const POISE_TIME = 1.3
const FLASH_TIME = 0.12
const SLIDE_SPEED = 14.0

var maze
var main
var cell = Vector2.ZERO
var post = Vector2.ZERO
var facing = Vector2(0, 1)
var max_hp = 2
var hp = 2
var move_interval = 0.45
var windup_time = 0.55
var guards_key = false
var alive = true

var move_timer = 0.0
var windup_timer = 0.0
var attack_cooldown = 0.0
var stun_timer = 0.0
var poise_timer = 0.0
var flash_timer = 0.0
var target_pos = Vector2.ZERO
var radius = 10.0


func setup(maze_node, main_node, post_cell, health, step_interval, windup, is_key_guard):
	maze = maze_node
	main = main_node
	post = post_cell
	cell = post_cell
	max_hp = health
	hp = health
	move_interval = step_interval
	windup_time = windup
	guards_key = is_key_guard
	radius = maze.cell_size * 0.32
	target_pos = maze.cell_to_pos(cell)
	position = target_pos
	move_timer = move_interval


# Steps between two cells through the maze (BFS), so walls are respected.
func path_to(goal):
	return maze.shortest_path(cell, goal)


func is_next_to_player():
	var player_cell = main.player.cell
	for d in [MazeLib.N, MazeLib.E, MazeLib.S, MazeLib.W]:
		if maze.can_move(cell, d) and cell + maze.dir_vector(d) == player_cell:
			return true
	return false


# Called by Main every frame while the level is being played.
func tick(delta):
	if not alive:
		return
	attack_cooldown -= delta
	poise_timer -= delta

	if stun_timer > 0.0:
		stun_timer -= delta
		return

	# Sword raised: strike when the wind-up ends (only hits if still adjacent).
	if windup_timer > 0.0:
		windup_timer -= delta
		if windup_timer <= 0.0:
			if is_next_to_player():
				emit_signal("hit_player", self)
			attack_cooldown = ATTACK_COOLDOWN
		return

	if is_next_to_player():
		facing = main.player.cell - cell
		if attack_cooldown <= 0.0:
			windup_timer = windup_time
		return

	move_timer -= delta
	if move_timer > 0.0:
		return
	move_timer = move_interval

	var player_cell = main.player.cell
	var to_player = path_to(player_cell)
	var player_from_post = maze.shortest_path(post, player_cell).size() - 1
	if to_player.size() - 1 <= CHASE_RANGE and player_from_post <= LEASH:
		_step(to_player[1])
	elif cell != post:
		_step(path_to(post)[1])


func _step(next):
	if main.is_blocked(next, self):
		return
	facing = next - cell
	cell = next
	target_pos = maze.cell_to_pos(cell)


func take_hit():
	if not alive:
		return
	hp -= 1
	flash_timer = FLASH_TIME
	if hp <= 0:
		alive = false
		visible = false
		emit_signal("defeated", self)
		return
	# Being hit interrupts the soldier, unless it was hit very recently.
	if poise_timer <= 0.0:
		stun_timer = STUN_TIME
		windup_timer = 0.0
		poise_timer = POISE_TIME


func _process(delta):
	position = position.linear_interpolate(target_pos, min(1.0, SLIDE_SPEED * delta))
	flash_timer -= delta
	update()


func _draw():
	var r = radius
	var body = Color(0.75, 0.2, 0.2)
	if flash_timer > 0.0:
		body = Color(1, 1, 1)
	elif stun_timer > 0.0:
		body = Color(0.55, 0.4, 0.4)

	# Sword: raised above the head during the wind-up, otherwise held forward.
	var steel = Color(0.85, 0.85, 0.9)
	if windup_timer > 0.0:
		draw_line(Vector2(r * 0.6, 0), Vector2(r * 0.6, -r * 2.0), steel, 3.0)
	else:
		var side = Vector2(-facing.y, facing.x) * r * 0.7
		draw_line(side, side + facing * r * 1.4, steel, 3.0)

	# Body and helmet
	draw_circle(Vector2.ZERO, r, body)
	draw_arc(Vector2.ZERO, r * 0.85, PI, TAU, 12, Color(0.55, 0.55, 0.6), r * 0.35)
	draw_circle(facing * r * 0.45, r * 0.15, Color(0.1, 0.1, 0.1))

	# "!" warning while about to strike
	if windup_timer > 0.0:
		var c = Color(1, 0.9, 0.2)
		draw_rect(Rect2(Vector2(-r * 0.12, -r * 2.4), Vector2(r * 0.24, r * 0.7)), c)
		draw_circle(Vector2(0, -r * 1.5), r * 0.13, c)

	# Health bar
	var w = r * 2.0
	var top = Vector2(-w / 2, -r - 7)
	draw_rect(Rect2(top, Vector2(w, 4)), Color(0.2, 0.2, 0.2))
	draw_rect(Rect2(top, Vector2(w * float(hp) / max_hp, 4)), Color(0.3, 0.9, 0.3))
