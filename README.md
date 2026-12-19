# Maze Puzzle (Godot 3.5, GDScript)

A 2D maze puzzle game with sword combat. Each level is a new randomly
generated maze. A **soldier** guards the **key**: the player must find him,
defeat him with a sword, take the key to unlock the **exit door**, and escape
before the **time limit** runs out. Mazes get bigger and soldiers tougher each
level; from level 4 a second soldier guards the exit. There are 5 levels.

## How to run

1. Install **Godot 3.5.x** (standard version, not Mono). Godot 4 cannot open this project.
2. Open Godot, click **Import**, and select the `project.godot` file in this folder.
3. Press **F5** (or the Play button) to run the game.

## Controls

| Key | Action |
|---|---|
| Arrow keys / WASD | Move one cell (hold to keep moving) |
| Space or J | Swing the sword at the cell you are facing |
| H | Hint: shows the shortest path to your current goal for 3 seconds (costs 10 s) |
| R | Restart the current maze (same layout, stats reset) |
| Enter | Start the game / go to the next level |

## Game rules

- You start in the top-left corner (blue tile) with 3 hearts.
- A soldier (red, with a grey helmet and a health bar) guards the key. While he
  is alive the key has a red ring around it and cannot be picked up.
- The exit (red door with a padlock) is locked until you collect the key (gold).
  Once you have the key the door turns green and you can walk through it.
- Every level has a countdown. The time turns red below 10 seconds. If it
  reaches 0 you fail the level and can retry the same maze.
- The cells you have visited are shaded, so you can see where you have already been.

### Combat

- Your sword points the way you last moved. Press Space (or J) to swing it at
  the next cell. Walls block the blade. You can swing about 2.5 times a second.
- When a soldier is next to you he raises his sword and a yellow **"!"**
  appears. After a short wind-up he strikes. If you are still next to him you
  lose a heart; step away during the wind-up to dodge.
- After being hit you blink and are safe for 1 second.
- Hitting a soldier stuns him and cancels his attack, but only once every
  1.3 seconds, so you cannot just keep swinging. You have to time your attacks
  and step back when you see the "!".
- Lose all 3 hearts and you fail the level.

| Level | Maze size | Soldier health | Soldiers |
|---|---|---|---|
| 1 | 8×5 | 2 | key guard |
| 2 | 12×7 | 2 | key guard |
| 3 | 16×9 | 3 | key guard |
| 4 | 20×11 | 3 | key guard + exit guard |
| 5 | 24×13 | 4 | key guard + exit guard |

Soldiers also walk faster and wind up their strikes faster on later levels.

### Scoring

For each level:

```
score = 1000 + 250 × level
        + 10 × seconds left on the clock
        + 100 × hearts left
        + 200 × soldiers defeated
        − 3 × (moves − best possible moves)
        − 150 × hints used
(minimum 100)
```

The time limit for each level is `0.4 × best possible moves + 30 s + 10 s per soldier`.

"Best possible moves" is the length of the shortest route start → key → exit,
calculated by the game with BFS and shown at the end of every level.

## Project structure

```
project.godot        Project settings (1024×640 window, main scene)
scenes/Main.tscn     Main scene: Main → Maze → Player, plus HUD (CanvasLayer)
scripts/Main.gd      Game controller: states, input, levels, timer, hints, score
scripts/Maze.gd      Maze generation (DFS), solving (BFS) and drawing
scripts/Player.gd    Player token: grid movement, sword, smooth sliding, wall bump
scripts/Soldier.gd   Enemy soldier: guard / chase / attack AI, health, drawing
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

### 4. Soldier AI

Each soldier is a small state machine (`Soldier.gd`), updated by `Main.gd`
every frame through `tick()`, so soldiers freeze whenever the game is not being played:

- **Guard**: stands on its post. The key guard's post is 2 cells before the
  key on the route from the start, so the player cannot reach the key without
  passing him. The exit guard stands 2 cells before the exit.
- **Chase**: if the player is within 5 steps through the maze (measured with
  BFS, so walls count) and within 7 steps of the post, the soldier follows the
  BFS path towards the player. Otherwise he walks back to his post. This
  "leash" stops soldiers chasing the player across the whole maze.
- **Wind-up and strike**: when next to the player (with no wall between), the
  soldier raises his sword and strikes after a delay. The strike only lands if
  the player is still next to him.
- **Stunned**: hit by the player, he pauses briefly. A "poise" timer stops him
  being stunned again straight away.

The soldiers tell `Main.gd` what happened using Godot **signals**
(`hit_player` and `defeated`), so the soldier code does not need to know
about health, the key or scoring. Soldiers and the player can never stand on
the same cell (`Main.is_blocked()`).

### 5. Game states

`Main.gd` uses a simple state machine: `TITLE → PLAYING → LEVEL_DONE → …
→ GAME_WON → TITLE`, plus `FAILED` (time up or out of hearts), from which
Enter restarts the same maze. Input is handled differently in each state. Movement is
polled every frame in `_process()` with a short delay (`MOVE_DELAY`), so
holding a key moves the player smoothly cell by cell.

### 6. Level size

Level `n` is `8 + 4(n−1)` columns by `5 + 2(n−1)` rows (8×5 up to 24×13). The
cell size is calculated so that every maze fits the window.

## Testing

The game was tested with Godot 3.5.3 using scripted bots:

- A bot that follows the BFS path, fights every soldier in its way and steps
  back when a soldier winds up. It finished all 5 levels with no failures and
  no script errors (on level 4 it finished with 1 heart left).
- A rules test that checked: running out of time fails the level, losing 3
  hearts fails the level, Enter restarts the same maze with full health and
  time, and the key cannot be taken while its guard is alive.
- Every maze is perfect: every cell can be reached from the start.
