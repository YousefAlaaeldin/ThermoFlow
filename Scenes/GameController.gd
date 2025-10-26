# scripts/GameController.gd
extends Node2D

@export_range(8,64,1) var GRID_W: int = 20
@export_range(8,64,1) var GRID_H: int = 12
@export var CELL_SIZE: int = 48

# simulation tuning
@export var tick_rate: float = 0.15  # seconds per sim tick
@export var conductor_rate: float = 0.45
@export var insulator_rate: float = 0.12
@export var empty_rate: float = 0.25

# spawn timings
@export var spawn_interval: float = 6.0
@export var sensor_spawn_interval: float = 12.0

# internal
var grid: Array = []  # grid[x][y] = GridCell
var spawn_timer: Timer
var sensor_spawn_timer: Timer
var sim_timer: Timer

func _ready():
	# Initialize grid
	_init_grid()
	_place_initial_entities()

	# Wait one frame to ensure GridRenderer is ready
	await get_tree().process_frame

	# Create timers (or use existing ones)
	sim_timer = Timer.new()
	sim_timer.wait_time = tick_rate
	sim_timer.one_shot = false
	add_child(sim_timer)

	spawn_timer = Timer.new()
	spawn_timer.wait_time = spawn_interval
	spawn_timer.one_shot = false
	add_child(spawn_timer)

	sensor_spawn_timer = Timer.new()
	sensor_spawn_timer.wait_time = sensor_spawn_interval
	sensor_spawn_timer.one_shot = false
	add_child(sensor_spawn_timer)

	# Connect signals
	sim_timer.timeout.connect(_on_sim_tick)
	spawn_timer.timeout.connect(_on_spawn_tick)
	sensor_spawn_timer.timeout.connect(_on_sensor_spawn)

	# Start all timers **after one frame**
	sim_timer.start()
	spawn_timer.start()
	sensor_spawn_timer.start()

	print("GameController ready, timers started ✅")


# initialize grid (correct implementation)
func _init_grid():
	grid.clear()
	for x in range(GRID_W):
		var col = []
		for y in range(GRID_H):
			var c = GridCell.new()
			c.type = "empty"
			c.temperature = 0.5
			c.next_temperature = 0.5
			col.append(c)
		grid.append(col)

# helper: check in bounds
func _in_bounds(x:int, y:int) -> bool:
	return x >= 0 and y >= 0 and x < GRID_W and y < GRID_H

# neighbor list (4-directional)
func _get_neighbors(x:int, y:int) -> Array:
	var out = []
	var deltas = [Vector2(-1,0), Vector2(1,0), Vector2(0,-1), Vector2(0,1)]
	for d in deltas:
		var nx = x + int(d.x)
		var ny = y + int(d.y)
		if _in_bounds(nx, ny):
			out.append(Vector2(nx, ny))
	return out

# setters
func _set_cell_type(x:int, y:int, t:String):
	if _in_bounds(x,y):
		grid[x][y].type = t
		match t:
			"heat":
				grid[x][y].temperature = 1.0
			"cold":
				grid[x][y].temperature = 0.0
			"conductor":
				pass
			"insulator":
				pass
			"sensor":
				grid[x][y].target_temp = grid[x][y].temperature
		grid[x][y].next_temperature = grid[x][y].temperature

# initial seeds
# initial seeds
func _place_initial_entities():
	var taken_positions: Array[Vector2i] = []

	var get_random_empty_pos = func() -> Vector2i:
		var tries = 50
		while tries > 0:
			var x = randi() % GRID_W
			var y = randi() % GRID_H
			var pos = Vector2i(x, y)
			if pos not in taken_positions:
				taken_positions.append(pos)
				return pos
			tries -= 1
		return Vector2i(0, 0)

	# random heat source
	var heat_pos = get_random_empty_pos.call()
	_set_cell_type(heat_pos.x, heat_pos.y, "heat")
	grid[heat_pos.x][heat_pos.y].temperature = 1.0

	# random cold source
	var cold_pos = get_random_empty_pos.call()
	while heat_pos.distance_to(cold_pos) < GRID_W / 3.0:
		cold_pos = get_random_empty_pos.call()
	_set_cell_type(cold_pos.x, cold_pos.y, "cold")
	grid[cold_pos.x][cold_pos.y].temperature = 0.0

	# random sensor
	var sensor_pos = get_random_empty_pos.call()
	while sensor_pos.distance_to(heat_pos) < GRID_W / 4.0 or sensor_pos.distance_to(cold_pos) < GRID_W / 4.0:
		sensor_pos = get_random_empty_pos.call()
	_set_cell_type(sensor_pos.x, sensor_pos.y, "sensor")
	grid[sensor_pos.x][sensor_pos.y].target_temp = 0.5
	grid[sensor_pos.x][sensor_pos.y].temperature = 0.5

	print("Initial entities placed:")
	print("  Heat at: ", heat_pos)
	print("  Cold at: ", cold_pos)
	print("  Sensor at: ", sensor_pos)



# SIMULATION TICK
func _on_sim_tick():
	# compute next_temperature for every tile based on neighbors
	for x in range(GRID_W):
		for y in range(GRID_H):
			var cell = grid[x][y]
			# fixed sources keep their temperature
			if cell.type == "heat":
				cell.next_temperature = 1.0
				continue
			if cell.type == "cold":
				cell.next_temperature = 0.0
				continue

			# average neighbors with conductivity weights
			var total_temp = 0.0
			var total_weight = 0.0
			for npos in _get_neighbors(x,y):
				var nx = int(npos.x)
				var ny = int(npos.y)
				var ncell = grid[nx][ny]
				var weight = 0.5 # default
				match ncell.type:
					"conductor":
						weight = 1.0
					"insulator":
						weight = 0.15
					"heat", "cold":
						weight = 1.0
					_:
						weight = 0.4
				total_temp += ncell.temperature * weight
				total_weight += weight

			var neighbor_avg = total_temp / max(total_weight, 0.0001)

			var blend_speed = empty_rate
			if cell.type == "conductor":
				blend_speed = conductor_rate
			elif cell.type == "insulator":
				blend_speed = insulator_rate

			cell.next_temperature = lerp(cell.temperature, neighbor_avg, clamp(blend_speed, 0.01, 1.0))

	# commit next temps
	for x in range(GRID_W):
		for y in range(GRID_H):
			grid[x][y].temperature = grid[x][y].next_temperature

	_update_sensors()

	if has_node("GridRenderer"):
		var renderer = $GridRenderer
		if renderer.has_method("queue_redraw"):
			renderer.queue_redraw()



# spawn random heat/cold near edges
func _on_spawn_tick():
	var tries = 8
	while tries > 0:
		var x = randi() % GRID_W
		var y = randi() % GRID_H
		var cell = grid[x][y]
		if cell.type == "empty":
			if randf() < 0.5:
				_set_cell_type(x,y,"heat")
				grid[x][y].temperature = 1.0
			else:
				_set_cell_type(x,y,"cold")
				grid[x][y].temperature = 0.0
			break
		tries -= 1

func _on_sensor_spawn():
	var tries = 16
	while tries > 0:
		var x = randi() % GRID_W
		var y = randi() % GRID_H
		var cell = grid[x][y]
		if cell.type == "empty":
			_set_cell_type(x,y,"sensor")
			grid[x][y].target_temp = clamp(randf() * 0.6 + 0.2, 0.0, 1.0)
			grid[x][y].temperature = grid[x][y].target_temp
			grid[x][y].sensor_health = 100.0
			break
		tries -= 1

# check sensors for deviation
func _update_sensors():
	for x in range(GRID_W):
		for y in range(GRID_H):
			var cell = grid[x][y]
			if cell.type == "sensor":
				var diff = abs(cell.temperature - cell.target_temp)
				var tolerance = 0.12  # tweak: how strict sensor is
				if diff > tolerance:
					# degrade health proportional to difference
					cell.sensor_health -= (diff - tolerance) * 5.0
				else:
					# recover slowly
					cell.sensor_health = min(cell.sensor_health + 1.0, 100.0)

				if cell.sensor_health <= 0.0:
					game_over()

func game_over():
	print("Game Over")
	if sim_timer: sim_timer.stop()
	if spawn_timer: spawn_timer.stop()
	if sensor_spawn_timer: sensor_spawn_timer.stop()
	
	
	
# --- Placement controls ---
var current_type := "conductor"

func _unhandled_input(event):
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_1:
				current_type = "conductor"
				print("Selected CONDUCTOR placement")
			KEY_2:
				current_type = "insulator"
				print("Selected INSULATOR placement")

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_place_at_mouse()


func _place_at_mouse():
	var mouse_pos = get_viewport().get_mouse_position()
	var grid_pos = Vector2i(int(mouse_pos.x / CELL_SIZE), int(mouse_pos.y / CELL_SIZE))

	if not _in_bounds(grid_pos.x, grid_pos.y):
		print("Clicked outside grid bounds.")
		return

	print("Placing %s at %s" % [current_type, grid_pos])
	_set_cell_type(grid_pos.x, grid_pos.y, current_type)

	# Refresh renderer
	if has_node("GridRenderer"):
		$GridRenderer.queue_redraw()
