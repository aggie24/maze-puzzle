extends Node2D
# Player.gd
# The player token. Movement is grid-based (cell by cell); the token slides
# smoothly to the new cell and gives a small "bump" when it hits a wall.

const SLIDE_SPEED = 18.0
const BUMP_RECOVERY = 12.0

var cell = Vector2.ZERO   # current grid cell
var target = Vector2.ZERO # pixel position of the current cell's centre
var radius = 10.0
var bump_offset = Vector2.ZERO


func setup(start_cell, start_pos, cell_size):
	cell = start_cell
	target = start_pos
	position = start_pos
	radius = cell_size * 0.3
	bump_offset = Vector2.ZERO
	update()


func move_to(new_cell, new_pos):
	cell = new_cell
	target = new_pos


func bump(direction):
	bump_offset = direction * radius * 0.4


func _process(delta):
	position = position.linear_interpolate(target, min(1.0, SLIDE_SPEED * delta))
	bump_offset = bump_offset.linear_interpolate(Vector2.ZERO, min(1.0, BUMP_RECOVERY * delta))
	update()


func _draw():
	draw_circle(bump_offset, radius, Color(0.3, 0.7, 1.0))
	draw_circle(bump_offset + Vector2(-radius, -radius) * 0.3, radius * 0.25, Color(1, 1, 1, 0.6))
