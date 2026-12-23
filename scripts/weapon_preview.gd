extends SubViewportContainer
## Preview 3D del menú: usa los proxies GLB de la galería sin alterar los datos GMDL.

const GalleryScene: PackedScene = preload("res://assets/flat_guns_east_gallery/weapons_gallery.tscn")
const MAPPING_PATH: String = "res://assets/flat_guns_east_gallery/WEAPON_MODEL_MAPPING.md"
const STATION_BY_MODEL: Dictionary = {
	"Pistol_Compact_East.glb": "Station_01_PistolCompact",
	"Pistol_Full_East.glb": "Station_02_PistolFull",
	"Rifle_Assault_East.glb": "Station_03_AssaultRifle",
	"Rifle_Battle_East.glb": "Station_04_BattleRifle",
	"Shotgun_Auto_East.glb": "Station_05_AutoShotgun",
	"Shotgun_Pump_East.glb": "Station_06_PumpShotgun",
	"SMG_Compact_East.glb": "Station_07_CompactSMG",
	"SMG_Full_East.glb": "Station_08_FullSMG",
	"Sniper_Material_East.glb": "Station_09_SniperMaterial",
	"Sniper_Rifle_East.glb": "Station_10_SniperRifle",
}

var viewport: SubViewport
var gallery: Node3D
var preview_camera: Camera3D
var active_station: Node3D
var current_model_filename: String = ""
var current_weapon_key: String = ""
var _mapping: Dictionary = {}
var _orbit_angle: float = 0.0
var _dragging: bool = false

func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = "Arrastra horizontalmente para girar el modelo."
	_mapping = _read_mapping()
	viewport = SubViewport.new()
	viewport.name = "WeaponViewport"
	viewport.size = Vector2i(640, 360)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)
	gallery = GalleryScene.instantiate() as Node3D
	if gallery == null:
		push_error("La escena de galería de armas no tiene una raíz Node3D.")
		return
	viewport.add_child(gallery)
	preview_camera = gallery.get_node_or_null("Camera3D") as Camera3D
	if preview_camera == null:
		push_error("La galería de armas no contiene Camera3D.")
		return
	_hide_stations()
	_request_render()

func set_weapon_path(weapon_path: String) -> bool:
	if gallery == null or preview_camera == null:
		return false
	var weapon_key := _weapon_key_for_path(weapon_path)
	var model_filename := str(_mapping.get(weapon_key, ""))
	var station_name := str(STATION_BY_MODEL.get(model_filename, ""))
	var station := gallery.get_node_or_null(station_name) as Node3D if station_name != "" else null
	if station == null:
		_hide_stations()
		active_station = null
		current_model_filename = ""
		current_weapon_key = weapon_key
		_request_render()
		return false
	for child in gallery.get_children():
		if child is Node3D and str(child.name).begins_with("Station_"):
			(child as Node3D).visible = child == station
	active_station = station
	current_model_filename = model_filename
	current_weapon_key = weapon_key
	_orbit_angle = 0.0
	_focus_active_station()
	return true

func _read_mapping() -> Dictionary:
	var result: Dictionary = {}
	var file := FileAccess.open(MAPPING_PATH, FileAccess.READ)
	if file == null:
		push_warning("No se pudo abrir el mapping visual de armas: %s" % MAPPING_PATH)
		return result
	for line in file.get_as_text().split("\n"):
		var columns: PackedStringArray = line.split("|", false)
		if columns.size() < 3:
			continue
		var weapon_key := _first_code_span(columns[0]).to_lower()
		var model_filename := _first_code_span(columns[1])
		if weapon_key.ends_with(".gmdl") and model_filename.ends_with(".glb"):
			result[weapon_key] = model_filename
	file.close()
	return result

func _first_code_span(cell: String) -> String:
	var start := cell.find("`")
	if start < 0:
		return ""
	var finish := cell.find("`", start + 1)
	if finish <= start:
		return ""
	return cell.substr(start + 1, finish - start - 1).strip_edges()

func _weapon_key_for_path(weapon_path: String) -> String:
	var selector := weapon_path.find("#")
	if selector >= 0:
		return weapon_path.substr(selector + 1).strip_edges().to_lower() + ".gmdl"
	return weapon_path.get_file().to_lower()

func _hide_stations() -> void:
	if gallery == null:
		return
	for child in gallery.get_children():
		if child is Node3D and str(child.name).begins_with("Station_"):
			(child as Node3D).visible = false

func _focus_active_station() -> void:
	if active_station == null or preview_camera == null:
		return
	var is_pistol := active_station.name in ["Station_01_PistolCompact", "Station_02_PistolFull"]
	var distance := 2.45 if is_pistol else 3.35
	var camera_height := 1.35 if is_pistol else 1.6
	var pivot: Vector3 = active_station.position + Vector3(0.0, 0.48, 0.0)
	preview_camera.position = active_station.position + Vector3(sin(_orbit_angle) * distance, camera_height, cos(_orbit_angle) * distance)
	preview_camera.look_at(pivot, Vector3.UP)
	_request_render()

func _request_render() -> void:
	if viewport != null:
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT:
			_dragging = button.pressed
			if _dragging:
				accept_event()
	elif event is InputEventMouseMotion and _dragging and active_station != null:
		var motion := event as InputEventMouseMotion
		_orbit_angle -= motion.relative.x * 0.01
		_focus_active_station()
		accept_event()
