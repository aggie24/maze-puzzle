extends Node2D
# Maze.gd
# Generates a random "perfect" maze (exactly one path between any two cells)
# with the iterative Recursive Backtracker (depth-first search) algorithm,
# solves it with Breadth-First Search (BFS), and draws it with _draw().

# Each cell stores its walls as a bitmask. A set bit means "wall is there".
const N = 1
const E = 2
const S = 4
const W = 8
const ALL_WALLS = 15  # N | E | S | W

# Colours used when drawing
const COLOR_FLOOR = Color(0.13, 0.15, 0.20)
const COLOR_VISITED = Color(0.18, 0.24, 0.34)
const COLOR_WALL = Color(0.85, 0.88, 0.95)
const COLOR_START = Color(0.25, 0.45, 0.85, 0.5)
const COLOR_EXIT_OPEN = Color(0.2, 0.8, 0.35)
const COLOR_EXIT_LOCKED = Color(0.85, 0.25, 0.25)
const COLOR_KEY = Color(1.0, 0.82, 0.2)
const COLOR_HINT = Color(1.0, 0.85, 0.3, 0.7)

var cols = 0
var rows = 0
var cell_size = 32.0
var walls = []            # one int (wall bitmask) per cell, row by row
var start_cell = Vector2.ZERO
var exit_cell = Vector2.ZERO
var key_cell = Vector2.ZERO
var key_taken = false
var key_guarded = false   # true while the soldier guarding the key is alive
var visited_cells = {}    # cells the player has walked on (for the trail)
var hint_path = []        # cells to highlight when a hint is shown


# Direction bit -> grid offset
func dir_vector(d):
	match d:
		N: return Vector2(0, -1)
		E: return Vector2(1, 0)
		S: return Vector2(0, 1)
		W: return Vector2(-1, 0)
	return Vector2.ZERO


func opposite(d):
	match d:
		N: return S
		E: return W
		S: return N
		W: return E
	return 0


func idx(cell):
	return int(cell.y) * cols + int(cell.x)


func in_bounds(cell):
	return cell.x >= 0 and cell.y >= 0 and cell.x < cols and cell.y < rows


# Build a new maze of size c x r. The same seed always gives the same maze,
# which is how "restart level" replays the same layout.
func generate(c, r, seed_value):
	cols = c
	rows = r
	var rng = RandomNumberGenerator.new()
	rng.seed = seed_value

	walls = []
	for i in range(cols * rows):
		walls.append(ALL_WALLS)

	# --- Recursive Backtracker (iterative, with an explicit stack) ---
	# 1. Start at a cell and mark it visited.
	# 2. If the current cell has unvisited neighbours, pick one at random,
	#    knock down the wall between them, and push it on the stack.
	# 3. Otherwise pop the stack (backtrack). Repeat until the stack is empty.
	var visited = {}
	var stack = [Vector2.ZERO]
	visited[Vector2.ZERO] = true
	while stack.size() > 0:
		var current = stack.back()
		var options = []
		for d in [N, E, S, W]:
			var next = current + dir_vector(d)
			if in_bounds(next) and not visited.has(next):
				options.append(d)
		if options.empty():
			stack.pop_back()
		else:
			var d = options[rng.randi_range(0, options.size() - 1)]
			var next = current + dir_vector(d)
			walls[idx(current)] = walls[idx(current)] & ~d
			walls[idx(next)] = walls[idx(next)] & ~opposite(d)
			visited[next] = true
			stack.append(next)

	_place_objects()
	key_taken = false
	visited_cells = {start_cell: true}
	hint_path = []
	update()


# Start is the top-left corner. The exit is the cell furthest from the start,
# and the key is the cell that makes the longest detour (furthest from both),
# so the player has to explore instead of walking straight to the exit.
func _place_objects():
	start_cell = Vector2.ZERO
	var from_start = bfs(start_cell)[0]
	exit_cell = _furthest(from_start)
	var from_exit = bfs(exit_cell)[0]
	var best = -1
	for y in range(rows):
		for x in range(cols):
			var cell = Vector2(x, y)
			if cell == start_cell or cell == exit_cell:
				continue
			var detour = from_start[cell] + from_exit[cell]
			if detour > best:
				best = detour
				key_cell = cell


func _furthest(dist):
	var best_cell = start_cell
	var best = -1
	for cell in dist.keys():
		if dist[cell] > best:
			best = dist[cell]
			best_cell = cell
	return best_cell


func can_move(cell, d):
	return in_bounds(cell) and (walls[idx(cell)] & d) == 0


# Breadth-First Search from one cell. Returns [distances, previous]:
# distances[cell] = number of steps from `from`,
# previous[cell]  = the cell we came from (used to rebuild a path).
func bfs(from):
	var dist = {from: 0}
	var prev = {}
	var queue = [from]
	var head = 0
	while head < queue.size():
		var current = queue[head]
		head += 1
		for d in [N, E, S, W]:
			if not can_move(current, d):
				continue
			var next = current + dir_vector(d)
			if dist.has(next):
				continue
			dist[next] = dist[current] + 1
			prev[next] = current
			queue.append(next)
	return [dist, prev]


# Shortest path between two cells, as a list of cells (both ends included).
func shortest_path(from, to):
	var prev = bfs(from)[1]
	var path = [to]
	var current = to
	while current != from:
		current = prev[current]
		path.push_front(current)
	return path


func cell_to_pos(cell):
	return cell * cell_size + Vector2(cell_size, cell_size) / 2.0


func mark_visited(cell):
	visited_cells[cell] = true
	update()


func set_hint(path):
	hint_path = path
	update()


func _draw():
	if cols == 0:
		return
	var cs = cell_size
	var size = Vector2(cs, cs)

	# Floor, player trail and start tile
	draw_rect(Rect2(Vector2.ZERO, Vector2(cols, rows) * cs), COLOR_FLOOR)
	for cell in visited_cells.keys():
		draw_rect(Rect2(cell * cs, size), COLOR_VISITED)
	draw_rect(Rect2(start_cell * cs, size), COLOR_START)

	# Exit door: red with a padlock when locked, green when open
	var exit_rect = Rect2(exit_cell * cs + size * 0.12, size * 0.76)
	if key_taken:
		draw_rect(exit_rect, COLOR_EXIT_OPEN)
	else:
		draw_rect(exit_rect, COLOR_EXIT_LOCKED)
		var c = cell_to_pos(exit_cell)
		draw_rect(Rect2(c + Vector2(-cs * 0.15, -cs * 0.02), Vector2(cs * 0.3, cs * 0.22)), COLOR_FLOOR)
		draw_arc(c + Vector2(0, -cs * 0.04), cs * 0.1, PI, TAU, 12, COLOR_FLOOR, max(2.0, cs * 0.05))

	# Key
	if not key_taken:
		var k = cell_to_pos(key_cell)
		if key_guarded:
			draw_arc(k, cs * 0.4, 0, TAU, 20, COLOR_EXIT_LOCKED, max(2.0, cs * 0.05))
		draw_circle(k + Vector2(-cs * 0.14, 0), cs * 0.13, COLOR_KEY)
		draw_circle(k + Vector2(-cs * 0.14, 0), cs * 0.05, COLOR_FLOOR)
		draw_rect(Rect2(k + Vector2(-cs * 0.03, -cs * 0.035), Vector2(cs * 0.32, cs * 0.07)), COLOR_KEY)
		draw_rect(Rect2(k + Vector2(cs * 0.18, 0), Vector2(cs * 0.06, cs * 0.12)), COLOR_KEY)

	# Hint path
	if hint_path.size() > 1:
		var points = PoolVector2Array()
		for cell in hint_path:
			points.append(cell_to_pos(cell))
		draw_polyline(points, COLOR_HINT, max(2.0, cs * 0.12), true)

	# Walls. Each cell draws its north and west walls; the last column and row
	# also draw east and south. Walls are thin rectangles that overlap at the
	# corners so there are no gaps.
	var t = max(2.0, round(cs * 0.08))
	for y in range(rows):
		for x in range(cols):
			var w = walls[y * cols + x]
			var p = Vector2(x, y) * cs
			if w & N:
				draw_rect(Rect2(p - Vector2(t, t) / 2, Vector2(cs + t, t)), COLOR_WALL)
			if w & W:
				draw_rect(Rect2(p - Vector2(t, t) / 2, Vector2(t, cs + t)), COLOR_WALL)
			if x == cols - 1 and w & E:
				draw_rect(Rect2(p + Vector2(cs, 0) - Vector2(t, t) / 2, Vector2(t, cs + t)), COLOR_WALL)
			if y == rows - 1 and w & S:
				draw_rect(Rect2(p + Vector2(0, cs) - Vector2(t, t) / 2, Vector2(cs + t, t)), COLOR_WALL)
