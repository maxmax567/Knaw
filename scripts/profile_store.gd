class_name ProfileStore
extends RefCounted

## Persistent, local-only profile storage. Instantiate directly with ProfileStore.new().
const DEFAULT_PATH: String = "user://knaw_profile.json"
const SCHEMA_VERSION: int = 2
const LOADOUT_FIELDS: Array[String] = ["primary", "secondary", "melee", "grenades", "accessories", "secondary_accessories", "skin"]
const MAX_ID_LENGTH: int = 64
const MAX_PROFILE_BYTES: int = 512 * 1024
const MAX_RECOVERY_FILES: int = 100
const Catalog = preload("res://scripts/loadout_catalog.gd")

var path: String
var data: Dictionary
var unsupported_schema_version: int = 0
var storage_warning: String = ""
var _write_protected: bool = false

func _init(profile_path: String = DEFAULT_PATH) -> void:
	path = _validated_path(profile_path)
	data = _default_profile()

func load_profile() -> bool:
	data = _default_profile()
	unsupported_schema_version = 0
	storage_warning = ""
	_write_protected = false
	if not FileAccess.file_exists(path):
		if not _restore_profile_backup():
			return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		storage_warning = "read_failed"
		_write_protected = true
		return false
	if file.get_length() > MAX_PROFILE_BYTES:
		file.close()
		storage_warning = "size_limit"
		_write_protected = true
		return false
	var text := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		_recover_broken_file()
		if not FileAccess.file_exists(path) and _restore_profile_backup():
			return load_profile()
		return false
	var source_version := maxi(1, _safe_int(json.data.get("version", 1)))
	if source_version > SCHEMA_VERSION:
		unsupported_schema_version = source_version
		storage_warning = "future_schema"
		_write_protected = true
		return false
	data = _sanitize_profile(json.data, source_version < SCHEMA_VERSION)
	_cleanup_profile_backups()
	if source_version < SCHEMA_VERSION:
		if not save_profile():
			storage_warning = "migration_save_failed"
			return false
	return true

func save_profile() -> bool:
	if _write_protected:
		return false
	data = _sanitize_profile(data, false)
	var serialized := JSON.stringify(data, "\t")
	var serialized_size := serialized.to_utf8_buffer().size()
	if serialized_size > MAX_PROFILE_BYTES:
		storage_warning = "size_limit"
		return false
	var temp_path := path + ".tmp"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		storage_warning = "write_failed"
		return false
	file.store_string(serialized)
	file.flush()
	var write_ok := file.get_error() == OK and file.get_length() == serialized_size
	file.close()
	if not write_ok:
		_remove_file_if_present(temp_path)
		storage_warning = "write_failed"
		return false
	if not _replace_profile_file(temp_path):
		_remove_file_if_present(temp_path)
		if storage_warning != "backup_restore_failed":
			storage_warning = "replace_failed"
		return false
	_cleanup_profile_backups()
	storage_warning = ""
	return true

func _replace_profile_file(temp_path: String) -> bool:
	if DirAccess.rename_absolute(temp_path, path) == OK:
		return true
	if not FileAccess.file_exists(path):
		return false
	var backup_path := _unique_profile_backup_path()
	if backup_path.is_empty() or DirAccess.rename_absolute(path, backup_path) != OK:
		return false
	if DirAccess.rename_absolute(temp_path, path) == OK:
		_remove_file_if_present(backup_path)
		return true
	if DirAccess.rename_absolute(backup_path, path) != OK:
		storage_warning = "backup_restore_failed"
	return false

func _restore_profile_backup() -> bool:
	if FileAccess.file_exists(path):
		return true
	for candidate in _profile_backup_candidates():
		if not FileAccess.file_exists(candidate):
			continue
		if DirAccess.rename_absolute(candidate, path) == OK:
			return true
		storage_warning = "backup_restore_failed"
		_write_protected = true
		return false
	return false

func _unique_profile_backup_path() -> String:
	for candidate in _profile_backup_candidates():
		if not FileAccess.file_exists(candidate):
			return candidate
	return ""

func _profile_backup_candidates() -> Array[String]:
	var candidates: Array[String] = []
	for suffix in range(MAX_RECOVERY_FILES):
		candidates.append(path + ".bak" if suffix == 0 else path + ".bak.%d" % suffix)
	return candidates

func _cleanup_profile_backups() -> void:
	for candidate in _profile_backup_candidates():
		_remove_file_if_present(candidate)

func _remove_file_if_present(candidate: String) -> void:
	if FileAccess.file_exists(candidate):
		DirAccess.remove_absolute(candidate)

func get_profile() -> Dictionary:
	return data.duplicate(true)

func get_loadouts() -> Array:
	return data["loadouts"].duplicate(true)

func get_selected_loadout_index() -> int:
	return int(data["selected_loadout"])

func get_selected_loadout() -> Dictionary:
	var index := get_selected_loadout_index()
	return data["loadouts"][index].duplicate(true)

func select_loadout(index: int) -> bool:
	if index < 0 or index >= data["loadouts"].size():
		return false
	data["selected_loadout"] = index
	return true

func update_loadout(index: int, changes: Dictionary) -> bool:
	if index < 0 or index >= data["loadouts"].size():
		return false
	if changes.is_empty():
		return true
	var loadout: Dictionary = data["loadouts"][index]
	for field in LOADOUT_FIELDS:
		if not changes.has(field):
			continue
		var value = changes[field]
		if field in ["accessories", "secondary_accessories"]:
			if not (value is Array):
				return false
			loadout[field] = _sanitize_string_array(value)
		else:
			if not (value is String) or String(value).strip_edges().is_empty():
				return false
			loadout[field] = _sanitize_id(value)
	data["loadouts"][index] = loadout
	return true

func update_selected_loadout(changes: Dictionary) -> bool:
	return update_loadout(get_selected_loadout_index(), changes)

func add_xp(amount: int) -> int:
	data["xp"] = maxi(0, int(data["xp"]) + maxi(0, amount))
	data["level"] = _level_for_xp(int(data["xp"]))
	_unlock_level_items()
	return int(data["level"])

func add_kill(amount: int = 1) -> int:
	data["kills"] = maxi(0, int(data["kills"]) + maxi(0, amount))
	return int(data["kills"])

func unlock_weapon(weapon_id: String) -> bool:
	return _unlock_in("unlocked_weapons", weapon_id)

func unlock_skin(skin_id: String) -> bool:
	return _unlock_in("unlocked_skins", skin_id)

func is_weapon_unlocked(weapon_id: String) -> bool:
	return _is_unlocked("unlocked_weapons", weapon_id)

func is_skin_unlocked(skin_id: String) -> bool:
	return _is_unlocked("unlocked_skins", skin_id)

func _default_profile() -> Dictionary:
	return {
		"version": SCHEMA_VERSION,
		"selected_loadout": 0,
		"xp": 0,
		"level": 1,
		"kills": 0,
		"unlocked_weapons": Catalog.starting_weapon_ids(),
		"unlocked_skins": ["default"],
		"loadouts": [
			{"primary": "ak12", "secondary": "mp5", "melee": "knife", "grenades": "frag", "accessories": [], "secondary_accessories": [], "skin": "default"},
			{"primary": "mp5", "secondary": "ak12", "melee": "knife", "grenades": "frag", "accessories": [], "secondary_accessories": [], "skin": "default"},
			{"primary": "m870", "secondary": "mp5", "melee": "knife", "grenades": "frag", "accessories": [], "secondary_accessories": [], "skin": "default"}
		]
	}

func _sanitize_profile(raw: Dictionary, migrate_legacy: bool = false) -> Dictionary:
	var clean := _default_profile()
	clean["version"] = SCHEMA_VERSION
	clean["xp"] = maxi(0, _safe_int(raw.get("xp", 0)))
	clean["level"] = _level_for_xp(int(clean["xp"]))
	clean["kills"] = maxi(0, _safe_int(raw.get("kills", 0)))
	clean["unlocked_weapons"] = _sanitize_unlocks(raw.get("unlocked_weapons", clean["unlocked_weapons"]), migrate_legacy, true)
	clean["unlocked_skins"] = _sanitize_unlocks(raw.get("unlocked_skins", clean["unlocked_skins"]), false, false)
	for weapon_id in Catalog.starting_weapon_ids():
		if weapon_id not in clean["unlocked_weapons"]:
			clean["unlocked_weapons"].append(weapon_id)
	if "default" not in clean["unlocked_skins"]:
		clean["unlocked_skins"].push_front("default")
	if raw.get("loadouts") is Array and not raw["loadouts"].is_empty():
		var loadouts: Array = []
		for item in raw["loadouts"]:
			if item is Dictionary:
				loadouts.append(_sanitize_loadout(item, migrate_legacy))
		if not loadouts.is_empty():
			clean["loadouts"] = loadouts
	clean["selected_loadout"] = clampi(_safe_int(raw.get("selected_loadout", 0)), 0, clean["loadouts"].size() - 1)
	_unlock_level_items_for(int(clean["level"]), clean)
	return clean

func _sanitize_loadout(raw: Dictionary, migrate_legacy: bool = false) -> Dictionary:
	var fallback: Dictionary = _default_profile()["loadouts"][0]
	var clean: Dictionary = fallback.duplicate(true)
	for field in LOADOUT_FIELDS:
		if not raw.has(field):
			continue
		if field in ["accessories", "secondary_accessories"]:
			if raw[field] is Array:
				clean[field] = _sanitize_string_array(raw[field])
		elif raw[field] is String and not String(raw[field]).strip_edges().is_empty():
			var value := _sanitize_id(raw[field])
			if migrate_legacy and field in ["primary", "secondary"]:
				value = _migrate_legacy_weapon_id(value, str(fallback[field]))
			clean[field] = value
	return clean

func _sanitize_unlocks(raw, migrate_legacy: bool, weapon_unlocks: bool) -> Array:
	var result: Array = []
	if raw is Array:
		for item in raw:
			if not item is String:
				continue
			var value := _sanitize_id(item)
			if weapon_unlocks and migrate_legacy:
				value = _migrate_legacy_weapon_id(value, "")
			if not value.is_empty() and value not in result:
				result.append(value)
	return result

func _migrate_legacy_weapon_id(value: String, fallback: String) -> String:
	var legacy_aliases := {"rifle": "ak12", "smg": "mp5", "shotgun": "m870", "pistol": "ak12"}
	if legacy_aliases.has(value.to_lower()):
		return str(legacy_aliases[value.to_lower()])
	var catalog_id := Catalog.weapon_id_for_path(value)
	if catalog_id != "":
		return catalog_id
	if not Catalog.weapon_definition(value).is_empty():
		return value
	return fallback

func _sanitize_string_array(value) -> Array:
	var result: Array = []
	if not (value is Array):
		return result
	for item in value:
		if item is String:
			var clean_id := _sanitize_id(item)
			if not clean_id.is_empty() and clean_id not in result:
				result.append(clean_id)
	return result

func _sanitize_id(value) -> String:
	return String(value).strip_edges().left(MAX_ID_LENGTH)

func _safe_int(value) -> int:
	if value is int or value is float:
		return int(value)
	return 0

func _level_for_xp(xp: int) -> int:
	return maxi(1, (maxi(0, xp) / 100) + 1)

func _unlock_level_items() -> void:
	_unlock_level_items_for(int(data.get("level", 1)), data)

func _unlock_level_items_for(level: int, target: Dictionary) -> void:
	for weapon_id in Catalog.weapon_unlocks_for_level(level):
		if weapon_id not in target["unlocked_weapons"]:
			target["unlocked_weapons"].append(weapon_id)
	for skin_id in Catalog.skin_unlocks_for_level(level):
		if skin_id not in target["unlocked_skins"]:
			target["unlocked_skins"].append(skin_id)

func _unlock_in(key: String, item_id: String) -> bool:
	var clean_id := _sanitize_id(item_id)
	if clean_id.is_empty() or not key in data or clean_id in data[key]:
		return false
	data[key].append(clean_id)
	return true

func _is_unlocked(key: String, item_id: String) -> bool:
	return _sanitize_id(item_id) in data.get(key, [])

func _validated_path(candidate: String) -> String:
	if candidate.is_empty() or candidate.to_utf8_buffer().has(0):
		return DEFAULT_PATH
	return candidate

func _recover_broken_file() -> void:
	var broken_path := path + ".broken"
	var suffix := 0
	while FileAccess.file_exists(broken_path) and suffix < 100:
		suffix += 1
		broken_path = path + ".broken.%d" % suffix
	if FileAccess.file_exists(path):
		if DirAccess.rename_absolute(path, broken_path) == OK:
			storage_warning = "corrupt_recovered"
		else:
			storage_warning = "broken_recovery_failed"
			_write_protected = true
