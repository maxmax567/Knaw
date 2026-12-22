extends RefCounted
## Catálogo de opciones que no modifica los recursos GMDL/GMC existentes.

const WEAPONS: Array[Dictionary] = [
	{"id": "ak12", "name": "AK-12", "path": "res://weapons/ak12.gmdl", "level": 1},
	{"id": "mp5", "name": "MP5", "path": "res://weapons/mp5.gmdl", "level": 1},
	{"id": "m870", "name": "M870", "path": "res://weapons/m870.gmdl", "level": 1},
	{"id": "m14_ebr", "name": "M14 EBR", "path": "res://weapons/m14_ebr.gmdl", "level": 2},
	{"id": "m4a1", "name": "M4A1", "path": "res://weapons/coleccion_pf.gmcl#M4A1", "level": 3},
	{"id": "awp", "name": "AWP", "path": "res://weapons/coleccion_pf.gmcl#AWP", "level": 4},
]

const MELEE: Array[Dictionary] = [
	{"id": "knife", "name": "Cuchillo", "damage": 36.0, "range": 1.8, "cooldown": 0.55},
	{"id": "heavy_knife", "name": "Cuchillo pesado", "damage": 48.0, "range": 1.65, "cooldown": 0.78},
	{"id": "baton", "name": "Bastón", "damage": 28.0, "range": 2.05, "cooldown": 0.62},
]

const GRENADES: Array[Dictionary] = [
	{"id": "frag", "name": "Fragmentación", "damage": 80.0, "radius": 5.0, "fuse": 2.4, "speed": 11.0, "count": 1},
	{"id": "heavy_frag", "name": "Fragmentación pesada", "damage": 105.0, "radius": 4.2, "fuse": 2.8, "speed": 9.5, "count": 1},
]

const SKINS: Array[Dictionary] = [
	{"id": "default", "name": "Estándar", "level": 1, "tint": Color.WHITE},
	{"id": "olive", "name": "Oliva", "level": 2, "tint": Color(0.78, 0.90, 0.70)},
	{"id": "cobalt", "name": "Cobalto", "level": 3, "tint": Color(0.65, 0.80, 1.0)},
	{"id": "ember", "name": "Brasa", "level": 4, "tint": Color(1.0, 0.68, 0.48)},
]

static func weapon_definition(item_id: String) -> Dictionary:
	for item in WEAPONS:
		if str(item.get("id", "")) == item_id:
			return item
	return {}

static func weapon_path(item_id: String) -> String:
	return str(weapon_definition(item_id).get("path", ""))

static func weapon_id_for_path(path: String) -> String:
	for item in WEAPONS:
		if str(item.get("path", "")) == path:
			return str(item.get("id", ""))
	return ""

static func melee_definition(item_id: String) -> Dictionary:
	for item in MELEE:
		if str(item.get("id", "")) == item_id:
			return item
	return {}

static func grenade_definition(item_id: String) -> Dictionary:
	for item in GRENADES:
		if str(item.get("id", "")) == item_id:
			return item
	return {}

static func skin_definition(item_id: String) -> Dictionary:
	for item in SKINS:
		if str(item.get("id", "")) == item_id:
			return item
	return {}

static func starting_weapon_ids() -> Array[String]:
	return ["ak12", "mp5", "m870"]

static func weapon_unlocks_for_level(level: int) -> Array[String]:
	var result: Array[String] = []
	for item in WEAPONS:
		if int(item.get("level", 1)) <= level:
			result.append(str(item["id"]))
	return result

static func skin_unlocks_for_level(level: int) -> Array[String]:
	var result: Array[String] = []
	for item in SKINS:
		if int(item.get("level", 1)) <= level:
			result.append(str(item["id"]))
	return result
