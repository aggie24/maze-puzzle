# Maze Puzzle (Godot 3.5, GDScript)

A 2D maze puzzle game. Each level is a new randomly generated maze. The player
must first find the **key**, which unlocks the **exit door**, then reach the
exit. Mazes get bigger each level; there are 5 levels in total.

## How to run

1. Install **Godot 3.5.x** (standard version, not Mono). Godot 4 cannot open this project.
2. Open Godot, click **Import**, and select the `project.godot` file in this folder.
3. Press **F5** (or the Play button) to run the game.

## Controls

| Key | Action |
|---|---|
| Arrow keys / WASD | Move one cell (hold to keep moving) |
| H | Hint: shows the shortest path to your current goal for 3 seconds (+10 s penalty) |
| R | Restart the current maze (same layout, stats reset) |
| Enter | Start the game / go to the next level |

## Game rules

- You start in the top-left corner (blue tile).
- The exit (red door with a padlock) is locked until you collect the key (gold).
- Once you have the key the door turns green and you can walk through it.
- The cells you have visited are shaded, so you can see where you have already been.

### Scoring

For each level:

```
score = 1000 + 250 × level
        − 5 × (moves − best possible moves)
        − 3 × seconds taken
        − 150 × hints used
(minimum 100)
```

"Best possible moves" is the length of the shortest route start → key → exit,
calculated by the game with BFS and shown at the end of every level.

## Project structure

```
project.godot        Project settings (1024×640 window, main scene)
scenes/Main.tscn     Main scene: Main → Maze → Player, plus HUD (CanvasLayer)
scripts/Main.gd      Game controller: states, input, levels, timer, hints, score
scripts/Maze.gd      Maze generation (DFS), solving (BFS) and drawing
scripts/Player.gd    Player token: grid movement, smooth sliding, wall bump
```

All graphics are drawn in code with Godot's `_draw()` functions, so the project
needs no image files.

## How it works

### 1. Storing the maze

The maze is a grid of `cols × rows` cells. Each cell stores its walls as a
4-bit number (a bitmask): `N = 1`, `E = 2`, `S = 4`, `W = 8`. A value of `15`
means all four walls are present. Removing a wall clears its bit, e.g.
`walls[i] & ~N` removes the north wall.

### 2. Generating the maze: Recursive Backtracker (depth-first search)

`Maze.generate()` uses the recursive backtracker algorithm, written with an
explicit stack instead of recursion so large mazes cannot overflow the call stack:

1. Start with every wall up. Push the start cell on a stack and mark it visited.
2. Look at the cell on top of the stack. If it has unvisited neighbours, pick
   one at random, remove the wall between the two cells, mark the neighbour
   visited and push it.
3. If it has no unvisited neighbours, pop it (backtrack).
4. Repeat until the stack is empty.

This visits every cell exactly once and creates a **perfect maze**: every cell
can be reached and there is exactly one path between any two cells. Each maze
is created from a random seed; **R** reuses the same seed to rebuild the same maze.

### 3. Solving the maze: Breadth-First Search

`Maze.bfs()` explores the maze outward from a cell, one step at a time, using a
queue. It records each cell's distance from the start and the cell it was
reached from. `Maze.shortest_path()` follows those "previous" links backwards
from the goal to rebuild the shortest path.

BFS is used for three things:

- **Placing the exit**: the exit goes on the cell furthest from the start.
- **Placing the key**: the key goes on the cell with the largest
  `distance from start + distance from exit`, i.e. the biggest detour. This
  forces the player to explore a different branch of the maze instead of
  walking straight to the door.
- **Hints and scoring**: the hint draws the shortest path from the player to
  the current goal, and the "best possible moves" figure is the length of
  start → key → exit.

### 4. Game states

`Main.gd` uses a simple state machine: `TITLE → PLAYING → LEVEL_DONE → …
→ GAME_WON → TITLE`. Input is handled differently in each state. Movement is
polled every frame in `_process()` with a short delay (`MOVE_DELAY`), so
holding a key moves the player smoothly cell by cell.

### 5. Level size

Level `n` is `8 + 4(n−1)` columns by `5 + 2(n−1)` rows (8×5 up to 24×13). The
cell size is calculated so that every maze fits the window.

## Testing

The game was tested with Godot 3.5.3 using a scripted bot that plays every
level by following the BFS path. It checked that:

- every cell of every maze is reachable (the maze is perfect),
- the locked exit blocks the player until the key is collected,
- the bot finishes each level in exactly the "best possible" number of moves,
- all 5 levels run to the win screen with no script errors or warnings.
