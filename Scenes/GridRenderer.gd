# scripts/GridRenderer.gd
extends Node2D

@export var controller_path: NodePath = ".."  # default up one level
var controller: Node = null

# UI: currently selected tile to place
var selected_type: String = "conductor" # "conductor" / "insulator" / "erase"

func _ready():
	controller = get_node(controller_path)
	set_process_input(true)
	
	# Center grid based on controller dimensions
	var total_w = controller.GRID_W * controller.CELL_SIZE
	var total_h = controller.GRID_H * controller.CELL_SIZE
	position = Vector2(-total_w/2, -total_h/2)
	
	queue_redraw()


func _input(event):
	if event is InputEventMouseButton and event.pressed:
		var world_pos = get_global_mouse_position()
		var grid_x = int(world_pos.x / controller.CELL_SIZE)
		var grid_y = int(world_pos.y / controller.CELL_SIZE)
		if not controller._in_bounds(grid_x, grid_y):
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			_place_tile(grid_x, grid_y)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			# quick erase
			controller._set_cell_type(grid_x, grid_y, "empty")
			queue_redraw()


	# keyboard shortcuts for tile select
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_1:
			selected_type = "conductor"
		elif event.keycode == KEY_2:
			selected_type = "insulator"
		elif event.keycode == KEY_3:
			selected_type = "erase"
		queue_redraw()


func _place_tile(x:int, y:int):
	if selected_type == "conductor":
		controller._set_cell_type(x,y,"conductor")
	elif selected_type == "insulator":
		controller._set_cell_type(x,y,"insulator")
	elif selected_type == "erase":
		controller._set_cell_type(x,y,"empty")
	# request redraw
	queue_redraw()


func _draw():
	if controller == null:
		return
	var W = controller.GRID_W
	var H = controller.GRID_H
	var cs = controller.CELL_SIZE
	# draw cells
	for x in range(W):
		for y in range(H):
			var cell = controller.grid[x][y]
			var t = clamp(cell.temperature, 0.0, 1.0)
			var color = _temp_to_color(t)
			var rect = Rect2(x*cs, y*cs, cs, cs)
			draw_rect(rect, color)
			# border
			draw_rect_outline(rect, Color(0,0,0,0.2), 1)
			# if sensor, draw ring and indicator
			if cell.type == "sensor":
				var center = Vector2((x+0.5)*cs, (y+0.5)*cs)
				var radius = cs * 0.28
				var diff = abs(cell.temperature - cell.target_temp)
				var tol = 0.12
				var ok = diff <= tol
				var ring_color 
				if ok: ring_color = Color(0, 1, 0, 0.9) 
				else: ring_color = Color(1, 0, 0, 0.9)
				draw_circle(center, radius, ring_color)
				# inner small dot
				draw_circle(center, radius*0.5, _temp_to_color(cell.temperature))

# helper: convert temperature (0..1) to color gradient blue->white->red
func _temp_to_color(t:float) -> Color:
	if t <= 0.5:
		var mix = t / 0.5
		return Color(0.2 + 0.8*mix, 0.6 + 0.4*mix, 1.0, 1.0) # bluish -> white
	else:
		var mix = (t - 0.5) / 0.5
		return Color(1.0, 1.0 - 0.6*mix, 1.0 - 1.0*mix, 1.0) # white -> red-ish

# outline draw helper
func draw_rect_outline(rect:Rect2, col:Color, width:int = 1):
	draw_line(rect.position, rect.position + Vector2(rect.size.x, 0), col, width)
	draw_line(rect.position + Vector2(0, rect.size.y), rect.position + Vector2(rect.size.x, rect.size.y), col, width)
	draw_line(rect.position, rect.position + Vector2(0, rect.size.y), col, width)
	draw_line(rect.position + Vector2(rect.size.x, 0), rect.position + Vector2(rect.size.x, rect.size.y), col, width)
