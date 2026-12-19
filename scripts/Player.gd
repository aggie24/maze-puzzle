extends Node2D
# Player.gd
# The player token. Movement is grid-based (cell by cell); the token slides
# smoothly to the new cell and gives a small "bump" when it hits a wall.
# The player carries a sword that points the way they last moved.

const SLIDE_SPEED = 18.0
const BUMP_RECOVERY = 12.0
const ATTACK_COOLDOWN = 0.4
const SWING_TIME = 0.15

var cell = Vector2.ZERO   # current grid cell
var target = Vector2.ZERO # pixel position of the current cell's centre
var radius = 10.0
var bump_offset = Vector2.ZERO
var facing_dir = 4               # direction bit (starts facing south)
var facing = Vector2(0, 1)       # same direction as a vector
var attack_timer = 0.0
var swing_timer = 0.0
var blink_timer = 0.0


func setup(start_cell, start_pos, cell_size):
	cell = start_cell
	target = start_pos
	position = start_pos
	radius = cell_size * 0.3
	bump_offset = Vector2.ZERO
	attack_timer = 0.0
	swing_timer = 0.0
	blink_timer = 0.0
	update()


func move_to(new_cell, new_pos):
	cell = new_cell
	target = new_pos


func face(dir_bit, dir_vec):
	facing_dir = dir_bit
	facing = dir_vec


func bump(direction):
	bump_offset = direction * radius * 0.4


func can_attack():
	return attack_timer <= 0.0


func swing():
	attack_timer = ATTACK_COOLDOWN
	swing_timer = SWING_TIME


func hurt(duration):
	blink_timer = duration


func _process(delta):
	position = position.linear_interpolate(target, min(1.0, SLIDE_SPEED * delta))
	bump_offset = bump_offset.linear_interpolate(Vector2.ZERO, min(1.0, BUMP_RECOVERY * delta))
	attack_timer -= delta
	swing_timer -= delta
	blink_timer -= delta
	update()


func _draw():
	# Blink while invulnerable after being hit
	if blink_timer > 0.0 and int(blink_timer * 12) % 2 == 0:
		return
	var o = bump_offset
	var steel = Color(0.9, 0.9, 0.95)
	var r = radius

	if swing_timer > 0.0:
		# Sword slash: a blade pointing forward and a curved swoosh
		var angle = facing.angle()
		draw_arc(o, r * 1.7, angle - 0.9, angle + 0.9, 12, Color(1, 1, 1, 0.8), 3.0)
		draw_line(o, o + facing * r * 1.9, steel, 3.0)
	else:
		var side = Vector2(-facing.y, facing.x) * r * 0.8
		draw_line(o + side, o + side + facing * r * 1.2, steel, 3.0)

	draw_circle(o, r, Color(0.3, 0.7, 1.0))
	draw_circle(o + Vector2(-r, -r) * 0.3, r * 0.25, Color(1, 1, 1, 0.6))
