extends SceneTree

const MenuScript := preload("res://scripts/menu.gd")
const ProfileStoreScript := preload("res://scripts/profile_store.gd")
const LoadoutCatalog := preload("res://scripts/loadout_catalog.gd")

var failures: Array[String] = []
var assertions := 0
var test_root := "user://menu_asset_refresh_%d" % OS.get_process_id()

func _initialize() -> void:
    call_deferred("_run")

func check(condition: bool, message: String) -> void:
    assertions += 1
    if not condition:
        failures.append(message)
        push_error("TEST FAILED: " + message)

func _run() -> void:
    var maps_dir := test_root.path_join("maps")
    var weapons_dir := test_root.path_join("weapons")
    var attachments_dir := weapons_dir.path_join("attachments")
    _make_directory(maps_dir)
    _make_directory(weapons_dir)
    _make_directory(attachments_dir)
    _write_asset(maps_dir.path_join("a.map"), "map \"Compartido\"\nmeta author \"Test\"\nmeta modes \"DUEL\"\n")
    _write_asset(weapons_dir.path_join("a.gmdl"), "weapon \"Compartido\"\n")
    _write_asset(attachments_dir.path_join("a.gmat"), "attachment \"Compartido\" optic\n")

    var profile_path := test_root.path_join("profile.json")
    var menu = MenuScript.new()
    menu.profile_store = ProfileStoreScript.new(profile_path)
    menu.profile_store.load_profile()
    menu.map_catalog_folder = maps_dir
    menu.weapon_catalog_folder = weapons_dir
    menu.attachment_catalog_folder = attachments_dir
    menu.map_list = ItemList.new()
    menu.weapon_list = ItemList.new()
    menu.meta_label = Label.new()
    menu.bots_slider = HSlider.new()
    menu.bots_label = Label.new()
    menu.profile_status_label = Label.new()
    menu.play_button = Button.new()
    for slot in ["optic", "underbarrel", "barrel", "mag", "other", "ammo"]:
        menu.attachment_options[slot] = OptionButton.new()
    for field in ["secondary", "melee", "grenades", "skin"]:
        menu.loadout_selectors[field] = OptionButton.new()
    menu.secondary_accessory_option = OptionButton.new()
    menu.add_child(menu.map_list)
    menu.add_child(menu.weapon_list)
    menu.add_child(menu.meta_label)
    menu.add_child(menu.bots_slider)
    menu.add_child(menu.bots_label)
    menu.add_child(menu.profile_status_label)
    menu.add_child(menu.play_button)
    for option_value in menu.attachment_options.values():
        menu.add_child(option_value)
    for option_value in menu.loadout_selectors.values():
        menu.add_child(option_value)
    menu.add_child(menu.secondary_accessory_option)
    root.add_child(menu)

    menu.refresh_asset_catalogs()
    check(menu.map_list.item_count == 1, "el catálogo inicial carga el mapa de prueba")
    check(menu.weapon_list.item_count == 1, "el catálogo inicial carga el arma de prueba")
    var selected_map := menu.selected_path(menu.map_list)
    var selected_weapon := menu.selected_path(menu.weapon_list)
    var optic: OptionButton = menu.attachment_options["optic"]
    var selected_attachment := _select_option_metadata(optic, attachments_dir.path_join("a.gmat"))
    check(selected_attachment, "se puede elegir el accesorio inicial")

    _write_asset(maps_dir.path_join("b.map"), "map \"Mapa nuevo\"\nmeta modes \"DUEL\"\n")
    _write_asset(weapons_dir.path_join("b.gmdl"), "weapon \"Arma nueva\"\n")
    _write_asset(attachments_dir.path_join("b.gmat"), "attachment \"Compartido\" optic\n")
    menu._check_asset_catalog_changes()

    check(menu.map_list.item_count == 2, "el sondeo descubre un mapa añadido mientras el menú sigue abierto")
    check(menu.weapon_list.item_count == 2, "el sondeo descubre un arma añadida mientras el menú sigue abierto")
    check(_has_item_metadata(menu.map_list, maps_dir.path_join("b.map")), "el mapa nuevo aparece con su ruta como metadata")
    check(_has_item_metadata(menu.weapon_list, weapons_dir.path_join("b.gmdl")), "el arma nueva aparece con su ruta como metadata")
    check(menu.selected_path(menu.map_list) == selected_map, "el refresh conserva el mapa seleccionado si sigue disponible")
    check(menu.selected_path(menu.weapon_list) == selected_weapon, "el refresh conserva el arma seleccionada si sigue disponible")
    check(str(optic.get_item_metadata(optic.selected)) == attachments_dir.path_join("a.gmat"), "el refresh conserva el accesorio seleccionado si sigue disponible")
    check(int(menu.duplicate_resource_names.get("compartido", 0)) == 4, "el recálculo cuenta los nombres duplicados en mapas, armas y accesorios")
    check(_item_text_contains(menu.map_list, maps_dir.path_join("a.map"), "NOMBRE DUPLICADO"), "la marca de duplicado se reaplica al mapa")
    check(_item_text_contains(menu.weapon_list, weapons_dir.path_join("a.gmdl"), "NOMBRE DUPLICADO"), "la marca de duplicado se reaplica al arma")
    check(_option_text_contains(optic, attachments_dir.path_join("a.gmat"), "NOMBRE DUPLICADO"), "la marca de duplicado se reaplica al accesorio")

    _remove_asset(attachments_dir.path_join("b.gmat"))
    menu._check_asset_catalog_changes()
    check(int(menu.duplicate_resource_names.get("compartido", 0)) == 3, "al retirar un recurso se recalcula la cantidad de nombres duplicados")

    _write_asset(maps_dir.path_join("c.map"), "map \"Mapa del botón\"\n")
    check(menu.refresh_assets_button != null, "el menú ofrece el botón de actualización manual")
    menu.refresh_assets_button.pressed.emit()
    check(menu.map_list.item_count == 3, "el botón manual vuelve a escanear sin reiniciar el menú")

    var new_map_index := _find_item_index(menu.map_list, maps_dir.path_join("b.map"))
    menu.map_list.select(new_map_index)
    _remove_asset(maps_dir.path_join("b.map"))
    menu._check_asset_catalog_changes()
    check(menu.map_list.item_count == 2, "el sondeo retira recursos borrados del catálogo")
    check(menu.selected_path(menu.map_list) != maps_dir.path_join("b.map"), "si la selección desaparece, el menú conserva una opción existente")

    menu.map_catalog_folder = "res://maps"
    menu.weapon_catalog_folder = "res://weapons"
    menu.attachment_catalog_folder = "res://weapons/attachments"
    menu.refresh_asset_catalogs()
    var locked_weapon_path := LoadoutCatalog.weapon_path("m14_ebr")
    var locked_weapon_index := _find_item_index(menu.weapon_list, locked_weapon_path)
    check(locked_weapon_index >= 0, "el catálogo real incluye el arma de nivel bloqueado")
    if locked_weapon_index >= 0:
        check(menu.weapon_list.is_item_disabled(locked_weapon_index), "el refresh mantiene bloqueada el arma que aún no se ha desbloqueado")
    var secondary: OptionButton = menu.loadout_selectors["secondary"]
    var locked_secondary_index := _find_option_metadata_index(secondary, "m14_ebr")
    check(locked_secondary_index >= 0 and secondary.is_item_disabled(locked_secondary_index), "el refresh mantiene el estado bloqueado de la secundaria")
    var skin: OptionButton = menu.loadout_selectors["skin"]
    var locked_skin_index := _find_option_metadata_index(skin, "olive")
    check(locked_skin_index >= 0 and skin.is_item_disabled(locked_skin_index), "el refresh mantiene el estado bloqueado de las skins")

    menu.free()
    _remove_tree(test_root)
    if failures.is_empty():
        print("PASS: %d comprobaciones de refresco de assets del menú" % assertions)
        quit(0)
    else:
        printerr("FAIL: %d/%d comprobaciones fallaron" % [failures.size(), assertions])
        quit(1)

func _make_directory(path: String) -> void:
    DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))

func _write_asset(path: String, contents: String) -> void:
    _make_directory(path.get_base_dir())
    var file := FileAccess.open(path, FileAccess.WRITE)
    if file != null:
        file.store_string(contents)
        file.close()

func _remove_asset(path: String) -> void:
    var absolute_path := ProjectSettings.globalize_path(path)
    if FileAccess.file_exists(path):
        DirAccess.remove_absolute(absolute_path)

func _remove_tree(path: String) -> void:
    var directory := DirAccess.open(path)
    if directory == null:
        return
    directory.list_dir_begin()
    var child := directory.get_next()
    while child != "":
        var child_path := path.path_join(child)
        if directory.current_is_dir():
            if child != "." and child != "..":
                _remove_tree(child_path)
        else:
            _remove_asset(child_path)
        child = directory.get_next()
    directory.list_dir_end()
    DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _find_item_index(list: ItemList, path: String) -> int:
    for index in range(list.item_count):
        if str(list.get_item_metadata(index)) == path:
            return index
    return -1

func _has_item_metadata(list: ItemList, path: String) -> bool:
    return _find_item_index(list, path) >= 0

func _find_option_metadata_index(option: OptionButton, metadata: String) -> int:
    for index in range(option.item_count):
        if str(option.get_item_metadata(index)) == metadata:
            return index
    return -1

func _select_option_metadata(option: OptionButton, metadata: String) -> bool:
    var index := _find_option_metadata_index(option, metadata)
    if index < 0:
        return false
    option.select(index)
    return true

func _item_text_contains(list: ItemList, path: String, text: String) -> bool:
    var index := _find_item_index(list, path)
    return index >= 0 and list.get_item_text(index).contains(text)

func _option_text_contains(option: OptionButton, metadata: String, text: String) -> bool:
    var index := _find_option_metadata_index(option, metadata)
    return index >= 0 and option.get_item_text(index).contains(text)
