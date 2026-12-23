extends SceneTree

const ProfileStoreScript = preload("res://scripts/profile_store.gd")

var failures: int = 0
var test_path: String

func _initialize() -> void:
	test_path = "user://knaw_profile_test_%d.json" % OS.get_process_id()
	_cleanup()
	_test_defaults_and_mutation()
	_test_persistence()
	_test_legacy_migration()
	_test_corrupt_recovery()
	_test_backup_recovery()
	_test_future_schema_protection()
	_test_size_limit_protection()
	_cleanup()
	if failures == 0:
		print("PASS: profile_store tests")
		quit(0)
	else:
		print("FAIL: %d profile_store assertion(s)" % failures)
		quit(1)

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("ASSERTION FAILED: " + message)

func _test_defaults_and_mutation() -> void:
	var profile = ProfileStoreScript.new(test_path)
	_check(not profile.load_profile(), "missing profile reports not loaded")
	_check(profile.get_loadouts().size() == 3, "defaults include three loadouts")
	_check(profile.get_selected_loadout()["primary"] == "ak12", "default primary uses a catalog ID")
	_check(profile.get_selected_loadout()["secondary"] == "mp5", "default secondary uses a catalog ID")
	_check(profile.select_loadout(1), "valid loadout can be selected")
	_check(not profile.select_loadout(99), "invalid loadout is rejected")
	_check(profile.update_selected_loadout({"primary": "m14_ebr", "secondary": "ak12", "melee": "heavy_knife", "grenades": "heavy_frag", "accessories": ["res://weapons/attachments/acog.gmat", "res://weapons/attachments/acog.gmat"], "secondary_accessories": ["res://weapons/attachments/grip.gmat"], "skin": "olive"}), "complete loadout update succeeds")
	var selected: Dictionary = profile.get_selected_loadout()
	_check(selected["primary"] == "m14_ebr" and selected["secondary"] == "ak12", "both weapon slots persist")
	_check(selected["melee"] == "heavy_knife" and selected["grenades"] == "heavy_frag" and selected["skin"] == "olive", "melee, grenade and skin persist")
	_check(selected["accessories"].size() == 1 and selected["secondary_accessories"].size() == 1, "accessory lists are deduplicated independently")
	_check(profile.add_xp(250) == 3, "xp updates level")
	_check(profile.add_kill(2) == 2, "kills update")
	_check(profile.is_weapon_unlocked("m14_ebr"), "level progression unlocks M14 EBR")
	_check(profile.is_skin_unlocked("cobalt"), "level progression unlocks Cobalt skin")
	_check(profile.unlock_weapon("test_weapon"), "manual weapon unlock succeeds")
	_check(not profile.unlock_weapon("test_weapon"), "duplicate weapon unlock is rejected")
	_check(profile.is_weapon_unlocked("test_weapon"), "weapon unlock is queryable")
	_check(profile.unlock_skin("test_skin"), "manual skin unlock succeeds")
	_check(profile.is_skin_unlocked("test_skin"), "skin unlock is queryable")
	_check(profile.save_profile(), "profile saves")

func _test_persistence() -> void:
	var loaded = ProfileStoreScript.new(test_path)
	_check(loaded.load_profile(), "saved profile loads")
	_check(loaded.get_selected_loadout_index() == 1, "selected loadout persists")
	var loadout: Dictionary = loaded.get_selected_loadout()
	_check(loadout["primary"] == "m14_ebr" and loadout["secondary"] == "ak12", "weapon slots persist")
	_check(loadout["melee"] == "heavy_knife" and loadout["grenades"] == "heavy_frag" and loadout["skin"] == "olive", "gear and skin persist")
	_check(loaded.get_profile()["xp"] == 250, "xp persists")
	_check(loaded.get_profile()["level"] == 3, "derived level persists")
	_check(loaded.get_profile()["kills"] == 2, "kills persist")
	_check(loaded.is_weapon_unlocked("m14_ebr") and loaded.is_skin_unlocked("cobalt"), "level unlocks persist")
	_check(loaded.is_weapon_unlocked("test_weapon") and loaded.is_skin_unlocked("test_skin"), "manual unlocks persist")
	loaded.add_kill(1)
	_check(loaded.save_profile(), "el guardado sustituye un perfil existente mediante temporal")
	_check(not FileAccess.file_exists(test_path + ".tmp"), "el guardado elimina el temporal al completar la sustitución")
	var replaced = ProfileStoreScript.new(test_path)
	_check(replaced.load_profile() and replaced.get_profile()["kills"] == 3, "la sustitución conserva JSON válido y el cambio más reciente")

func _test_legacy_migration() -> void:
	_cleanup()
	var file := FileAccess.open(test_path, FileAccess.WRITE)
	_check(file != null, "legacy profile fixture can be written")
	if file == null:
		return
	file.store_string(JSON.stringify({
		"version": 1,
		"selected_loadout": 2,
		"xp": 100,
		"kills": 7,
		"unlocked_weapons": ["pistol"],
		"unlocked_skins": ["default"],
		"loadouts": [
			{"primary": "rifle", "accessories": ["res://weapons/attachments/acog.gmat"]},
			{"primary": "smg", "accessories": []},
			{"primary": "shotgun", "accessories": []}
		]
	}))
	file.close()
	var migrated = ProfileStoreScript.new(test_path)
	_check(migrated.load_profile(), "legacy profile loads")
	_check(migrated.get_profile()["version"] == 2, "legacy profile upgrades to schema v2")
	_check(migrated.get_selected_loadout_index() == 2, "legacy selected class is preserved")
	var loadouts: Array = migrated.get_loadouts()
	_check(loadouts[0]["primary"] == "ak12" and loadouts[1]["primary"] == "mp5" and loadouts[2]["primary"] == "m870", "legacy class aliases map to real weapons")
	_check(loadouts[0]["secondary"] == "mp5" and loadouts[0]["melee"] == "knife" and loadouts[0]["grenades"] == "frag", "missing legacy slots receive safe defaults")
	_check(loadouts[0]["accessories"] == ["res://weapons/attachments/acog.gmat"], "legacy primary accessories are preserved")
	_check(migrated.is_weapon_unlocked("ak12") and migrated.is_weapon_unlocked("mp5") and migrated.is_weapon_unlocked("m870"), "legacy unlocks migrate and starter weapons remain available")
	var stored := FileAccess.open(test_path, FileAccess.READ)
	var migrated_json := JSON.new()
	_check(stored != null and migrated_json.parse(stored.get_as_text()) == OK and int(migrated_json.data.get("version", 0)) == 2, "migration is written back to JSON")
	if stored:
		stored.close()

func _test_corrupt_recovery() -> void:
	_cleanup()
	var file := FileAccess.open(test_path, FileAccess.WRITE)
	_check(file != null, "corrupt fixture can be written")
	if file != null:
		file.store_string("{ definitely not valid json")
		file.close()
	var recovered = ProfileStoreScript.new(test_path)
	_check(not recovered.load_profile(), "corrupt profile reports not loaded")
	_check(recovered.get_profile()["xp"] == 0, "corrupt profile falls back to defaults")
	_check(FileAccess.file_exists(test_path + ".broken"), "corrupt file is recovered as .broken")

func _test_backup_recovery() -> void:
	_cleanup()
	var backup_path := test_path + ".bak"
	var file := FileAccess.open(backup_path, FileAccess.WRITE)
	_check(file != null, "profile backup fixture can be written")
	if file == null:
		return
	file.store_string(JSON.stringify({"version": 2, "xp": 200, "kills": 9}))
	file.close()
	var restored = ProfileStoreScript.new(test_path)
	_check(restored.load_profile(), "missing profile restores from backup")
	_check(restored.get_profile()["xp"] == 200 and restored.get_profile()["kills"] == 9, "backup data is preserved during recovery")
	_check(FileAccess.file_exists(test_path) and not FileAccess.file_exists(backup_path), "backup is promoted to the primary profile path")

func _test_future_schema_protection() -> void:
	_cleanup()
	var future_json := JSON.stringify({"version": 3, "xp": 900, "future_progress": {"season": 4}})
	var file := FileAccess.open(test_path, FileAccess.WRITE)
	_check(file != null, "future-schema profile fixture can be written")
	if file == null:
		return
	file.store_string(future_json)
	file.close()
	var future = ProfileStoreScript.new(test_path)
	_check(not future.load_profile(), "a newer profile schema is not loaded as the older schema")
	_check(future.unsupported_schema_version == 3 and future.storage_warning == "future_schema", "the unsupported version is exposed to the menu")
	_check(_read_text(test_path) == future_json, "future-schema file remains byte-for-byte unchanged")
	_check(not future.save_profile() and _read_text(test_path) == future_json, "an accidental save cannot overwrite a future profile")

func _test_size_limit_protection() -> void:
	_cleanup()
	var oversized_json := "{\"version\":2,\"padding\":\"" + "x".repeat(ProfileStoreScript.MAX_PROFILE_BYTES) + "\"}"
	var file := FileAccess.open(test_path, FileAccess.WRITE)
	_check(file != null, "oversized profile fixture can be written")
	if file == null:
		return
	file.store_string(oversized_json)
	file.close()
	var oversized = ProfileStoreScript.new(test_path)
	_check(not oversized.load_profile() and oversized.storage_warning == "size_limit", "an oversized profile is rejected before JSON parsing")
	_check(FileAccess.file_exists(test_path) and not FileAccess.file_exists(test_path + ".broken"), "oversized profile is preserved rather than classified as corrupt")
	_check(not oversized.save_profile() and _read_text(test_path) == oversized_json, "the size-protected profile cannot be overwritten")

func _read_text(file_path: String) -> String:
	var file := FileAccess.open(file_path, FileAccess.READ)
	if file == null:
		return ""
	var text := file.get_as_text()
	file.close()
	return text

func _cleanup() -> void:
	for candidate in [test_path, test_path + ".tmp", test_path + ".bak", test_path + ".broken"]:
		if FileAccess.file_exists(candidate):
			DirAccess.remove_absolute(candidate)
	for index in range(1, 100):
		var numbered := test_path + ".broken.%d" % index
		if FileAccess.file_exists(numbered):
			DirAccess.remove_absolute(numbered)
		var backup := test_path + ".bak.%d" % index
		if FileAccess.file_exists(backup):
			DirAccess.remove_absolute(backup)
