extends CanvasLayer
## Menu principal: escanea res://maps/*.map, res://weapons/*.gmdl y
## *.gmcl (cada arma del pack sale por separado) y accesorios
## res://weapons/attachments/*.gmat. Deja elegir mapa, arma, accesorios,
## equipo, numero de bots y dificultad. Al pulsar JUGAR emite start_game.
## Disenado para caber en 1280x720 sin que se corte nada por abajo.

signal start_game(map_path: String, weapon_path: String, team: String, bot_count: int, difficulty: int, attachments: Array, loadout: Dictionary, game_mode: String)
signal host_requested(config: Dictionary, port: int)
signal join_requested(address: String, port: int, config: Dictionary)

const Sounds := preload("res://scripts/sounds.gd")
const Gmdl := preload("res://scripts/gmdl.gd")
const ProfileStoreScript := preload("res://scripts/profile_store.gd")
const ComparisonChartScript := preload("res://scripts/weapon_comparison_chart.gd")
const LoadoutCatalog := preload("res://scripts/loadout_catalog.gd")
const WeaponPreviewScript := preload("res://scripts/weapon_preview.gd")

var map_list: ItemList
var weapon_list: ItemList
var weapon_preview: SubViewportContainer
var preview_status_label: Label
var team_a_button: Button
var team_b_button: Button
var bots_slider: HSlider
var bots_label: Label
var difficulty_option: OptionButton
var play_button: Button
var selected_team := "A"
var attachment_options: Dictionary = {}
var meta_label: Label
var weapon_diag_label: Label
var duplicate_resource_names: Dictionary = {}
var profile_store
var loadout_option: OptionButton
var compare_button: Button
var loadout_selectors: Dictionary = {}
var profile_status_label: Label
var game_mode_option: OptionButton
var secondary_accessory_option: OptionButton
var network_button: Button
var network_window: Window
var network_ip_input: LineEdit
var network_port_input: SpinBox
var network_status_label: Label
var refresh_assets_button: Button
var asset_refresh_timer: Timer
var map_catalog_folder := "res://maps"
var weapon_catalog_folder := "res://weapons"
var attachment_catalog_folder := "res://weapons/attachments"
var _last_asset_catalog_signature := ""

const COL_BG := Color(0.03, 0.05, 0.09)
const COL_PANEL := Color(0.07, 0.10, 0.16, 0.95)
const COL_ACCENT := Color(1.0, 0.55, 0.10)
const COL_CYAN := Color(0.15, 0.75, 1.0)
const COL_TEXT := Color(0.92, 0.96, 1.0)
const COL_DIM := Color(0.62, 0.70, 0.82)

func _ready() -> void:
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    if profile_store == null:
        profile_store = ProfileStoreScript.new()
    profile_store.load_profile()
    var bg := ColorRect.new()
    bg.color = Color(0.018, 0.028, 0.047)
    bg.set_anchors_preset(Control.PRESET_FULL_RECT)
    add_child(bg)
    var left_rule := ColorRect.new()
    left_rule.color = COL_ACCENT
    left_rule.anchor_right = 0.0
    left_rule.anchor_bottom = 1.0
    left_rule.offset_right = 5.0
    left_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(left_rule)
    var margin := MarginContainer.new()
    margin.set_anchors_preset(Control.PRESET_FULL_RECT)
    margin.add_theme_constant_override("margin_left", 38)
    margin.add_theme_constant_override("margin_right", 38)
    margin.add_theme_constant_override("margin_top", 22)
    margin.add_theme_constant_override("margin_bottom", 18)
    add_child(margin)
    var vbox := VBoxContainer.new()
    vbox.add_theme_constant_override("separation", 12)
    margin.add_child(vbox)
    var header := HBoxContainer.new()
    header.add_theme_constant_override("separation", 18)
    header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    vbox.add_child(header)
    var brand := VBoxContainer.new()
    brand.add_theme_constant_override("separation", 1)
    brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    header.add_child(brand)
    brand.add_child(make_label("PF  /  MOVEMENT", 34, COL_TEXT))
    brand.add_child(make_label("ARENA DE MOVIMIENTO TÁCTICO  ·  PARTIDA LOCAL", 13, COL_DIM))
    var ready_tag := Label.new()
    ready_tag.text = "  PARTIDA LOCAL  "
    ready_tag.add_theme_font_size_override("font_size", 13)
    ready_tag.add_theme_color_override("font_color", COL_CYAN)
    header.add_child(ready_tag)
    loadout_option = OptionButton.new()
    style_option_button(loadout_option)
    loadout_option.add_theme_font_size_override("font_size", 12)
    loadout_option.custom_minimum_size = Vector2(132, 36)
    var loadouts: Array = profile_store.get_loadouts()
    for index in range(loadouts.size()):
        loadout_option.add_item("CLASE %02d" % (index + 1), index)
    loadout_option.select(profile_store.get_selected_loadout_index())
    header.add_child(loadout_option)
    network_button = Button.new()
    network_button.text = "LAN / IP"
    network_button.custom_minimum_size = Vector2(88, 36)
    network_button.pressed.connect(_open_network_window)
    header.add_child(network_button)
    refresh_assets_button = Button.new()
    refresh_assets_button.text = "ACTUALIZAR"
    refresh_assets_button.custom_minimum_size = Vector2(104, 36)
    refresh_assets_button.tooltip_text = "Busca mapas, armas y accesorios nuevos sin cerrar el menú."
    refresh_assets_button.pressed.connect(refresh_asset_catalogs)
    header.add_child(refresh_assets_button)
    _build_network_window()
    var header_rule := ColorRect.new()
    header_rule.color = Color(0.14, 0.22, 0.34)
    header_rule.custom_minimum_size = Vector2(0, 1)
    header_rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    vbox.add_child(header_rule)
    var content_scroll := ScrollContainer.new()
    content_scroll.name = "OptionsScroll"
    content_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    content_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
    content_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    content_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
    vbox.add_child(content_scroll)
    var columns := HBoxContainer.new()
    columns.add_theme_constant_override("separation", 18)
    columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
    content_scroll.add_child(columns)

    # Panel de mapa y personalizacion del arma.
    var map_card := make_card()
    map_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    map_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
    columns.add_child(map_card)
    var map_box := card_content(map_card, 18)
    map_box.add_child(make_label("01  /  MAPA", 13, COL_CYAN))
    map_box.add_child(make_label("Elige dónde jugar", 23, COL_TEXT))
    map_list = make_list()
    map_list.custom_minimum_size = Vector2(420, 215)
    map_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
    map_box.add_child(map_list)
    var intel_card := make_card(Color(0.035, 0.055, 0.086))
    map_box.add_child(intel_card)
    var intel_margin := MarginContainer.new()
    intel_margin.add_theme_constant_override("margin_left", 11)
    intel_margin.add_theme_constant_override("margin_right", 11)
    intel_margin.add_theme_constant_override("margin_top", 7)
    intel_margin.add_theme_constant_override("margin_bottom", 7)
    intel_card.add_child(intel_margin)
    meta_label = make_label("", 15, COL_DIM)
    meta_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    meta_label.custom_minimum_size = Vector2(0, 48)
    intel_margin.add_child(meta_label)
    map_box.add_child(make_label("02  /  ACCESORIOS", 13, COL_CYAN))
    var att_row := HBoxContainer.new()
    att_row.add_theme_constant_override("separation", 8)
    map_box.add_child(att_row)
    for slot in [["optic", "Óptica"], ["underbarrel", "Agarre"], ["barrel", "Cañón"], ["mag", "Cargador"]]:
        var cell := VBoxContainer.new()
        cell.add_theme_constant_override("separation", 3)
        cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        cell.add_child(make_label(slot[1].to_upper(), 11, COL_DIM))
        var option := OptionButton.new()
        style_option_button(option)
        option.add_theme_font_size_override("font_size", 14)
        option.custom_minimum_size = Vector2(0, 38)
        option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        option.item_selected.connect(func(_i: int) -> void: click(); validate_selected_weapon(); persist_selected_loadout())
        cell.add_child(option)
        att_row.add_child(cell)
        attachment_options[slot[0]] = option
    var extra_row := HBoxContainer.new()
    extra_row.add_theme_constant_override("separation", 8)
    map_box.add_child(extra_row)
    for slot in [["other", "OTRO"], ["ammo", "MUNICIÓN"]]:
        var cell := VBoxContainer.new()
        cell.add_theme_constant_override("separation", 3)
        cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        cell.add_child(make_label(slot[1], 11, COL_DIM))
        var option := OptionButton.new()
        style_option_button(option)
        option.custom_minimum_size = Vector2(0, 38)
        option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        option.item_selected.connect(func(_i: int) -> void: click(); validate_selected_weapon(); persist_selected_loadout())
        cell.add_child(option)
        extra_row.add_child(cell)
        attachment_options[slot[0]] = option
    var loadout_row := HBoxContainer.new()
    loadout_row.add_theme_constant_override("separation", 7)
    map_box.add_child(make_label("03  /  CLASE", 13, COL_CYAN))
    map_box.add_child(loadout_row)
    for entry in [["secondary", "SECUNDARIA"], ["melee", "MELEE"], ["grenades", "GRANADA"], ["skin", "SKIN"]]:
        var cell := VBoxContainer.new()
        cell.add_theme_constant_override("separation", 3)
        cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        cell.add_child(make_label(entry[1], 10, COL_DIM))
        var option := OptionButton.new()
        style_option_button(option)
        option.add_theme_font_size_override("font_size", 12)
        option.custom_minimum_size = Vector2(0, 34)
        option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        option.item_selected.connect(func(_index: int) -> void: click(); persist_selected_loadout())
        cell.add_child(option)
        loadout_row.add_child(cell)
        loadout_selectors[entry[0]] = option
    var secondary_accessory_cell := VBoxContainer.new()
    secondary_accessory_cell.add_theme_constant_override("separation", 3)
    secondary_accessory_cell.add_child(make_label("ACCESORIO SECUNDARIA", 10, COL_DIM))
    secondary_accessory_option = OptionButton.new()
    style_option_button(secondary_accessory_option)
    secondary_accessory_option.custom_minimum_size = Vector2(0, 34)
    secondary_accessory_option.item_selected.connect(func(_index: int) -> void: click(); persist_selected_loadout())
    secondary_accessory_cell.add_child(secondary_accessory_option)
    map_box.add_child(secondary_accessory_cell)
    profile_status_label = make_label("", 11, COL_DIM)
    map_box.add_child(profile_status_label)
    weapon_diag_label = make_label("", 12, COL_DIM)
    weapon_diag_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    weapon_diag_label.custom_minimum_size = Vector2(0, 32)
    map_box.add_child(weapon_diag_label)
    map_box.add_child(make_label("Doble clic en un mapa también inicia la partida.", 12, COL_DIM))

    # Panel de equipamiento y parametros de partida.
    var opt_card := make_card(Color(0.045, 0.065, 0.10))
    opt_card.custom_minimum_size = Vector2(390, 0)
    opt_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
    columns.add_child(opt_card)
    var opt_box := card_content(opt_card, 18)
    opt_box.add_child(make_label("03  /  EQUIPAMIENTO", 13, COL_CYAN))
    opt_box.add_child(make_label("Arma principal", 20, COL_TEXT))
    weapon_list = make_list()
    weapon_list.custom_minimum_size = Vector2(340, 132)
    weapon_list.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
    opt_box.add_child(weapon_list)
    var preview_card := make_card(Color(0.035, 0.055, 0.086))
    preview_card.name = "WeaponPreviewCard"
    preview_card.custom_minimum_size = Vector2(0, 198)
    opt_box.add_child(preview_card)
    var preview_margin := MarginContainer.new()
    preview_margin.add_theme_constant_override("margin_left", 9)
    preview_margin.add_theme_constant_override("margin_right", 9)
    preview_margin.add_theme_constant_override("margin_top", 7)
    preview_margin.add_theme_constant_override("margin_bottom", 7)
    preview_card.add_child(preview_margin)
    var preview_box := VBoxContainer.new()
    preview_box.add_theme_constant_override("separation", 5)
    preview_margin.add_child(preview_box)
    preview_box.add_child(make_label("VISTA 3D · PROXY ORIENTATIVO", 11, COL_CYAN))
    weapon_preview = WeaponPreviewScript.new() as SubViewportContainer
    weapon_preview.name = "WeaponPreview"
    weapon_preview.custom_minimum_size = Vector2(0, 142)
    weapon_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    preview_box.add_child(weapon_preview)
    preview_status_label = make_label("Arrastra para girar · el arma mantiene sus datos GMDL.", 10, COL_DIM)
    preview_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    preview_status_label.custom_minimum_size = Vector2(0, 28)
    preview_box.add_child(preview_status_label)
    compare_button = Button.new()
    compare_button.text = "COMPARAR ARMAS · DAÑO / FALLOFF"
    compare_button.custom_minimum_size = Vector2(0, 36)
    compare_button.add_theme_font_size_override("font_size", 12)
    compare_button.pressed.connect(_show_weapon_comparison)
    opt_box.add_child(compare_button)
    opt_box.add_child(make_label("04  /  EQUIPO", 13, COL_CYAN))
    var team_row := HBoxContainer.new()
    team_row.add_theme_constant_override("separation", 8)
    opt_box.add_child(team_row)
    var group := ButtonGroup.new()
    team_a_button = make_team_button("EQUIPO A", Color(0.10, 0.45, 0.85), group)
    team_b_button = make_team_button("EQUIPO B", Color(0.85, 0.38, 0.08), group)
    team_a_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    team_b_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    team_row.add_child(team_a_button)
    team_row.add_child(team_b_button)
    team_a_button.button_pressed = true
    team_a_button.pressed.connect(func() -> void: selected_team = "A"; click())
    team_b_button.pressed.connect(func() -> void: selected_team = "B"; click())

    var bots_header := HBoxContainer.new()
    bots_header.add_theme_constant_override("separation", 8)
    bots_header.add_child(make_label("05  /  BOTS", 13, COL_CYAN))
    bots_label = make_label("06 BOTS", 13, COL_TEXT)
    bots_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    bots_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    bots_header.add_child(bots_label)
    opt_box.add_child(bots_header)
    var bots_card := make_card(Color(0.035, 0.055, 0.086))
    opt_box.add_child(bots_card)
    var bots_inner := MarginContainer.new()
    bots_inner.add_theme_constant_override("margin_left", 10)
    bots_inner.add_theme_constant_override("margin_right", 10)
    bots_inner.add_theme_constant_override("margin_top", 2)
    bots_inner.add_theme_constant_override("margin_bottom", 2)
    bots_card.add_child(bots_inner)
    var bots_content := VBoxContainer.new()
    bots_content.add_theme_constant_override("separation", 1)
    bots_inner.add_child(bots_content)
    bots_slider = HSlider.new()
    bots_slider.min_value = 0
    bots_slider.max_value = 14
    bots_slider.step = 1
    bots_slider.value = 6
    bots_slider.custom_minimum_size = Vector2(0, 28)
    bots_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    bots_content.add_child(bots_slider)
    bots_slider.value_changed.connect(func(value: float) -> void: bots_label.text = "%02d BOTS" % int(value))
    bots_content.add_child(make_label("Mitad aliados · mitad enemigos", 11, COL_DIM))

    opt_box.add_child(make_label("06  /  DIFICULTAD", 13, COL_CYAN))
    difficulty_option = OptionButton.new()
    style_option_button(difficulty_option)
    difficulty_option.add_item("Fácil", 0)
    difficulty_option.add_item("Normal", 1)
    difficulty_option.add_item("Difícil", 2)
    difficulty_option.selected = 1
    difficulty_option.add_theme_font_size_override("font_size", 15)
    difficulty_option.custom_minimum_size = Vector2(0, 40)
    difficulty_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    difficulty_option.item_selected.connect(func(_i: int) -> void: click())
    opt_box.add_child(difficulty_option)
    opt_box.add_child(make_label("07  /  MODO DE PARTIDA", 13, COL_CYAN))
    game_mode_option = OptionButton.new()
    style_option_button(game_mode_option)
    game_mode_option.add_item("Clásico", 0)
    game_mode_option.add_item("Gun Game local", 1)
    game_mode_option.selected = 0
    game_mode_option.custom_minimum_size = Vector2(0, 38)
    game_mode_option.item_selected.connect(func(_index: int) -> void: click())
    opt_box.add_child(game_mode_option)

    play_button = Button.new()
    play_button.text = "INICIAR PARTIDA   →"
    play_button.custom_minimum_size = Vector2(0, 54)
    play_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    play_button.add_theme_font_size_override("font_size", 19)
    play_button.add_theme_color_override("font_color", Color.WHITE)
    var play_style := StyleBoxFlat.new()
    play_style.bg_color = COL_ACCENT
    play_style.set_corner_radius_all(9)
    play_style.content_margin_left = 14
    play_style.content_margin_right = 14
    play_button.add_theme_stylebox_override("normal", play_style)
    var play_hover: StyleBoxFlat = play_style.duplicate() as StyleBoxFlat
    play_hover.bg_color = COL_ACCENT.lightened(0.18)
    play_button.add_theme_stylebox_override("hover", play_hover)
    play_button.add_theme_stylebox_override("pressed", play_hover)
    play_button.tooltip_text = "Inicia la partida con el mapa y las opciones seleccionadas."
    vbox.add_child(play_button)
    play_button.pressed.connect(_on_play)
    map_list.item_activated.connect(func(_index: int) -> void: _on_play())
    map_list.item_selected.connect(func(_index: int) -> void: click(); update_meta_label())
    weapon_list.item_selected.connect(func(_index: int) -> void: click(); validate_selected_weapon(); update_weapon_preview(); persist_selected_loadout())
    loadout_option.item_selected.connect(_on_loadout_selected)
    var footer := HBoxContainer.new()
    footer.add_theme_constant_override("separation", 18)
    footer.add_child(make_label("M  MENÚ", 12, COL_DIM))
    footer.add_child(make_label("H  AYUDA", 12, COL_DIM))
    footer.add_child(make_label("T  REAPARECER", 12, COL_DIM))
    footer.add_child(make_label("F / F11  PANTALLA COMPLETA", 12, COL_DIM))
    footer.add_child(make_label("ESC  LIBERAR RATÓN", 12, COL_DIM))
    vbox.add_child(footer)
    fill_list(map_list, map_catalog_folder, [".map", ".tscn", ".scn"], "map")
    fill_weapons(weapon_catalog_folder)
    fill_attachments(attachment_catalog_folder)
    fill_loadout_options()
    mark_global_duplicate_names()
    apply_selected_loadout()
    update_meta_label()
    update_profile_status()
    validate_selected_weapon()
    update_weapon_preview()
    play_button.disabled = map_list.item_count == 0 or weapon_list.item_count == 0
    _last_asset_catalog_signature = _asset_catalog_signature()
    asset_refresh_timer = Timer.new()
    asset_refresh_timer.wait_time = 1.5
    asset_refresh_timer.timeout.connect(_check_asset_catalog_changes)
    add_child(asset_refresh_timer)
    asset_refresh_timer.start()


func refresh_asset_catalogs() -> void:
    if map_list == null or weapon_list == null or profile_store == null:
        return
    var selected_map_path := selected_path(map_list)
    var selected_weapon_path := selected_path(weapon_list)
    var selected_attachments: Dictionary = {}
    for slot_name in attachment_options:
        selected_attachments[slot_name] = _selected_option_metadata(attachment_options[slot_name] as OptionButton)
    var selected_loadout_values: Dictionary = {}
    for field in loadout_selectors:
        selected_loadout_values[field] = _selected_option_metadata(loadout_selectors[field] as OptionButton)
    var selected_secondary_accessory := _selected_option_metadata(secondary_accessory_option)

    map_list.clear()
    weapon_list.clear()
    for option_value in attachment_options.values():
        (option_value as OptionButton).clear()
    for option_value in loadout_selectors.values():
        (option_value as OptionButton).clear()
    if secondary_accessory_option != null:
        secondary_accessory_option.clear()

    fill_list(map_list, map_catalog_folder, [".map", ".tscn", ".scn"], "map")
    fill_weapons(weapon_catalog_folder)
    fill_attachments(attachment_catalog_folder)
    fill_loadout_options()
    mark_global_duplicate_names()

    if selected_map_path != "":
        select_item_by_path(map_list, selected_map_path)
    if not _select_unlocked_weapon_by_path(selected_weapon_path):
        select_first_unlocked_weapon()
    for slot_name in attachment_options:
        _restore_option_selection(attachment_options[slot_name] as OptionButton, str(selected_attachments.get(slot_name, "")))
    for field in loadout_selectors:
        _restore_option_selection(loadout_selectors[field] as OptionButton, str(selected_loadout_values.get(field, "")))
    _restore_option_selection(secondary_accessory_option, selected_secondary_accessory)

    update_meta_label()
    update_profile_status()
    validate_selected_weapon()
    update_weapon_preview()
    if play_button != null:
        play_button.disabled = map_list.item_count == 0 or weapon_list.item_count == 0
    _last_asset_catalog_signature = _asset_catalog_signature()


func _check_asset_catalog_changes() -> void:
    var current_signature := _asset_catalog_signature()
    if current_signature != _last_asset_catalog_signature:
        refresh_asset_catalogs()


func _asset_catalog_signature() -> String:
    var entries: Array[String] = []
    _append_catalog_signature_entries(entries, map_catalog_folder, [".map", ".tscn", ".scn"])
    _append_catalog_signature_entries(entries, weapon_catalog_folder, [".gmdl", ".gmcl"])
    _append_catalog_signature_entries(entries, attachment_catalog_folder, [".gmat", ".gmdl"])
    entries.sort()
    return "\n".join(entries)


func _append_catalog_signature_entries(entries: Array[String], folder: String, extensions: Array[String]) -> void:
    var dir := DirAccess.open(folder)
    if dir == null:
        entries.append(folder + "|missing")
        return
    dir.list_dir_begin()
    var file_name := dir.get_next()
    while file_name != "":
        if not dir.current_is_dir():
            var lower := file_name.to_lower()
            for extension in extensions:
                if lower.ends_with(extension):
                    var path := folder.path_join(file_name)
                    entries.append("%s|%d" % [path, FileAccess.get_modified_time(path)])
                    break
        file_name = dir.get_next()
    dir.list_dir_end()


func _selected_option_metadata(option: OptionButton) -> String:
    if option == null or option.selected < 0 or option.selected >= option.item_count:
        return ""
    return str(option.get_item_metadata(option.selected))


func _restore_option_selection(option: OptionButton, metadata: String) -> void:
    if option == null:
        return
    for index in range(option.item_count):
        if str(option.get_item_metadata(index)) == metadata and not option.is_item_disabled(index):
            option.select(index)
            return
    for index in range(option.item_count):
        if not option.is_item_disabled(index):
            option.select(index)
            return
    option.selected = -1


func _select_unlocked_weapon_by_path(path: String) -> bool:
    if path.is_empty() or weapon_list == null:
        return false
    for index in range(weapon_list.item_count):
        if str(weapon_list.get_item_metadata(index)) == path and not weapon_list.is_item_disabled(index):
            weapon_list.select(index)
            return true
    return false


func update_meta_label() -> void:
    var path: String = selected_path(map_list)
    if path == "":
        meta_label.text = ""
        bots_slider.editable = true
        return
    var meta: Dictionary = {}
    if path.get_extension().to_lower() in ["tscn", "scn"]:
        meta = _scene_map_data(path).get("meta", {})
    else:
        var file := FileAccess.open(path, FileAccess.READ)
        if file:
            for line in file.get_as_text().split("\n"):
                var trimmed: String = line.strip_edges()
                if trimmed.begins_with("meta "):
                    var rest: String = trimmed.substr(5).strip_edges()
                    var space: int = rest.find(" ")
                    if space != -1:
                        var key: String = rest.substr(0, space)
                        var value: String = rest.substr(space + 1).strip_edges().trim_prefix("\"").trim_suffix("\"")
                        meta[key] = value
    var parts: Array[String] = []
    if meta.has("author"):
        parts.append("por " + str(meta["author"]))
    if meta.has("players"):
        parts.append(str(meta["players"]) + " jugadores")
    if meta.has("modes"):
        parts.append(str(meta["modes"]))
    var practice_map: bool = str(meta.get("modes", "")).to_upper().contains("PRACTICE")
    bots_slider.editable = not practice_map
    if practice_map:
        bots_slider.value = 0
        bots_label.text = "PRÁCTICA · 0 BOTS"
    else:
        bots_label.text = "%02d BOTS" % int(bots_slider.value)
    var text: String = " · ".join(parts)
    if meta.has("description"):
        text += ("\n" if text != "" else "") + str(meta["description"])
    meta_label.text = text

func _on_loadout_selected(index: int) -> void:
    if not profile_store.select_loadout(index):
        return
    apply_selected_loadout()
    persist_selected_loadout()

func apply_selected_loadout() -> void:
    if profile_store == null or weapon_list == null:
        return
    var loadout: Dictionary = profile_store.get_selected_loadout()
    var primary: String = str(loadout.get("primary", ""))
    if primary != "" and not select_item_by_path(weapon_list, LoadoutCatalog.weapon_path(primary)):
        select_first_unlocked_weapon()
    for field in loadout_selectors:
        var option: OptionButton = loadout_selectors[field]
        var selected_id := str(loadout.get(field, ""))
        for index in range(option.item_count):
            if str(option.get_item_metadata(index)) == selected_id:
                option.select(index)
                break
    for slot_name in attachment_options:
        var option: OptionButton = attachment_options[slot_name]
        if option.item_count > 0:
            option.select(0)
    for accessory in loadout.get("accessories", []):
        for option_value in attachment_options.values():
            var option: OptionButton = option_value
            for item_index in range(option.item_count):
                if str(option.get_item_metadata(item_index)) == str(accessory):
                    option.select(item_index)
                    break
    secondary_accessory_option.select(0)
    var secondary_accessories: Array = loadout.get("secondary_accessories", [])
    if not secondary_accessories.is_empty():
        for item_index in range(secondary_accessory_option.item_count):
            if str(secondary_accessory_option.get_item_metadata(item_index)) == str(secondary_accessories[0]):
                secondary_accessory_option.select(item_index)
                break
    validate_selected_weapon()
    update_weapon_preview()

func persist_selected_loadout() -> void:
    if profile_store == null or weapon_list == null:
        return
    var primary_path: String = selected_path(weapon_list)
    var primary_id := LoadoutCatalog.weapon_id_for_path(primary_path)
    var secondary_option: OptionButton = loadout_selectors.get("secondary") as OptionButton
    if primary_id == "" or secondary_option == null or secondary_option.item_count == 0:
        return
    var accessories: Array[String] = []
    for slot_name in attachment_options:
        var option: OptionButton = attachment_options[slot_name]
        var path: String = str(option.get_item_metadata(option.selected))
        if path != "":
            accessories.append(path)
    var changes := {
        "primary": primary_id,
        "secondary": str(secondary_option.get_item_metadata(secondary_option.selected)),
        "accessories": accessories,
    }
    var secondary_accessories: Array[String] = []
    if secondary_accessory_option != null and secondary_accessory_option.selected >= 0:
        var secondary_path := str(secondary_accessory_option.get_item_metadata(secondary_accessory_option.selected))
        if secondary_path != "":
            secondary_accessories.append(secondary_path)
    changes["secondary_accessories"] = secondary_accessories
    for field in ["melee", "grenades", "skin"]:
        var option: OptionButton = loadout_selectors.get(field) as OptionButton
        if option != null and option.item_count > 0:
            changes[field] = str(option.get_item_metadata(option.selected))
    profile_store.update_selected_loadout(changes)
    profile_store.save_profile()
    update_profile_status()

func select_item_by_path(list: ItemList, path: String) -> bool:
    for index in range(list.item_count):
        if str(list.get_item_metadata(index)) == path:
            list.select(index)
            return true
    return false

func click() -> void:
    Sounds.play_2d(self, "assets/sounds/ui_click.wav", -12.0)

func make_card(fill_color: Color = COL_PANEL) -> PanelContainer:
    var panel := PanelContainer.new()
    var style := StyleBoxFlat.new()
    style.bg_color = fill_color
    style.border_color = Color(0.15, 0.23, 0.35, 0.92)
    style.set_border_width_all(1)
    style.set_corner_radius_all(10)
    panel.add_theme_stylebox_override("panel", style)
    return panel

func card_content(panel: PanelContainer, inset: int = 16) -> VBoxContainer:
    var margin := MarginContainer.new()
    margin.add_theme_constant_override("margin_left", inset)
    margin.add_theme_constant_override("margin_right", inset)
    margin.add_theme_constant_override("margin_top", inset)
    margin.add_theme_constant_override("margin_bottom", inset)
    panel.add_child(margin)
    var box := VBoxContainer.new()
    box.add_theme_constant_override("separation", 8)
    margin.add_child(box)
    return box

func style_option_button(option: OptionButton) -> void:
    var normal := StyleBoxFlat.new()
    normal.bg_color = Color(0.035, 0.055, 0.086)
    normal.border_color = Color(0.20, 0.30, 0.44)
    normal.set_border_width_all(1)
    normal.set_corner_radius_all(6)
    normal.content_margin_left = 10
    normal.content_margin_right = 10
    var hover: StyleBoxFlat = normal.duplicate() as StyleBoxFlat
    hover.bg_color = Color(0.08, 0.12, 0.18)
    hover.border_color = COL_CYAN
    option.add_theme_stylebox_override("normal", normal)
    option.add_theme_stylebox_override("hover", hover)
    option.add_theme_stylebox_override("pressed", hover)
    option.add_theme_stylebox_override("focus", hover)

func make_label(text: String, size: int, color: Color) -> Label:
    var label := Label.new()
    label.text = text
    label.add_theme_font_size_override("font_size", size)
    label.add_theme_color_override("font_color", color)
    return label

func make_list() -> ItemList:
    var list := ItemList.new()
    list.size_flags_vertical = Control.SIZE_EXPAND_FILL
    list.custom_minimum_size = Vector2(360, 120)
    list.add_theme_font_size_override("font_size", 17)
    list.add_theme_constant_override("v_separation", 6)
    list.add_theme_constant_override("h_separation", 8)
    list.add_theme_color_override("font_color", COL_TEXT)
    list.add_theme_color_override("font_selected_color", Color.WHITE)
    var style := StyleBoxFlat.new()
    style.bg_color = Color(0.025, 0.04, 0.065)
    style.border_color = Color(0.15, 0.23, 0.35)
    style.set_border_width_all(1)
    style.set_corner_radius_all(7)
    style.content_margin_left = 10
    style.content_margin_right = 10
    list.add_theme_stylebox_override("panel", style)
    var selected := StyleBoxFlat.new()
    selected.bg_color = Color(0.10, 0.25, 0.37, 0.95)
    selected.border_color = COL_CYAN
    selected.set_border_width_all(1)
    selected.set_corner_radius_all(5)
    list.add_theme_stylebox_override("selected", selected)
    list.add_theme_stylebox_override("selected_focus", selected)
    return list

func make_team_button(text: String, color: Color, group: ButtonGroup) -> Button:
    var button := Button.new()
    button.text = text
    button.toggle_mode = true
    button.button_group = group
    button.custom_minimum_size = Vector2(0, 40)
    button.add_theme_font_size_override("font_size", 14)
    button.add_theme_color_override("font_color", Color.WHITE)
    var normal := StyleBoxFlat.new()
    normal.bg_color = color.darkened(0.45)
    normal.border_color = color.darkened(0.1)
    normal.set_border_width_all(1)
    normal.set_corner_radius_all(6)
    var pressed: StyleBoxFlat = normal.duplicate() as StyleBoxFlat
    pressed.bg_color = color
    pressed.border_color = Color.WHITE
    pressed.border_width_left = 2
    pressed.border_width_right = 2
    pressed.border_width_top = 2
    pressed.border_width_bottom = 2
    button.add_theme_stylebox_override("normal", normal)
    button.add_theme_stylebox_override("hover", pressed)
    button.add_theme_stylebox_override("pressed", pressed)
    button.add_theme_stylebox_override("hover_pressed", pressed)
    return button

# Escanea una carpeta y rellena la lista con "Nombre bonito  (archivo)".
func fill_list(list: ItemList, folder: String, extensions: Array[String], name_command: String) -> void:
    var files: Array[String] = []
    var dir := DirAccess.open(folder)
    if dir:
        dir.list_dir_begin()
        var file_name: String = dir.get_next()
        while file_name != "":
            if not dir.current_is_dir():
                var lower_name := file_name.to_lower()
                for extension in extensions:
                    if lower_name.ends_with(extension):
                        files.append(file_name)
                        break
            file_name = dir.get_next()
        dir.list_dir_end()
    files.sort()
    for file_name in files:
        var path: String = folder + "/" + file_name
        var display: String = read_display_name(path, name_command)
        if display == "":
            display = file_name.get_basename()
        var idx: int = list.add_item("%s   (%s)" % [display, file_name])
        list.set_item_metadata(idx, path)
    if list.item_count > 0:
        list.select(0)

func fill_weapons(folder: String = "res://weapons") -> void:
    # .gmdl sueltos y cada arma de los .gmcl como entrada propia.
    var files: Array[String] = []
    var dir := DirAccess.open(folder)
    if dir:
        dir.list_dir_begin()
        var file_name: String = dir.get_next()
        while file_name != "":
            var lower: String = file_name.to_lower()
            if not dir.current_is_dir() and (lower.ends_with(".gmdl") or lower.ends_with(".gmcl")):
                files.append(file_name)
            file_name = dir.get_next()
        dir.list_dir_end()
    files.sort()
    for file_name in files:
        var path: String = folder + "/" + file_name
        if file_name.to_lower().ends_with(".gmcl"):
            for weapon_name in Gmdl.list_collection(path):
                add_weapon_entry(str(weapon_name), path + "#" + str(weapon_name), file_name)
        else:
            var display: String = read_display_name(path, "weapon")
            if display == "":
                display = file_name.get_basename()
            add_weapon_entry(display, path, file_name)
    select_first_unlocked_weapon()

func add_weapon_entry(display: String, path: String, file_name: String) -> void:
    var weapon_id := LoadoutCatalog.weapon_id_for_path(path)
    var definition := LoadoutCatalog.weapon_definition(weapon_id)
    var locked: bool = weapon_id != "" and not profile_store.is_weapon_unlocked(weapon_id)
    var suffix := " · BLOQUEADA NIVEL %d" % int(definition.get("level", 1)) if locked else ""
    var index := weapon_list.add_item("%s   (%s)%s" % [display, file_name, suffix])
    weapon_list.set_item_metadata(index, path)
    if locked:
        weapon_list.set_item_disabled(index, true)

func select_first_unlocked_weapon() -> void:
    if weapon_list == null:
        return
    for index in range(weapon_list.item_count):
        if not weapon_list.is_item_disabled(index):
            weapon_list.select(index)
            return

func count_duplicate_names(names: Array) -> Dictionary:
    var counts: Dictionary = {}
    for raw_name in names:
        var key: String = str(raw_name).strip_edges().to_lower()
        if key.is_empty():
            continue
        counts[key] = int(counts.get(key, 0)) + 1
    return counts

func mark_global_duplicate_names() -> void:
    var names: Array[String] = []
    var entries: Array[Dictionary] = []
    for list in [map_list, weapon_list]:
        for index in range(list.item_count):
            var text: String = list.get_item_text(index)
            var separator: int = text.find("   (")
            var display_name: String = text.substr(0, separator) if separator >= 0 else text
            names.append(display_name)
            entries.append({"list": list, "index": index, "name": display_name})
    for option_value in attachment_options.values():
        var option: OptionButton = option_value
        for index in range(option.item_count):
            var path: String = str(option.get_item_metadata(index))
            if path.is_empty():
                continue
            var display_name: String = option.get_item_text(index).trim_suffix("  ⚠ NOMBRE DUPLICADO")
            names.append(display_name)
            entries.append({"option": option, "index": index, "name": display_name})
    duplicate_resource_names = count_duplicate_names(names)
    for entry in entries:
        var key: String = str(entry["name"]).strip_edges().to_lower()
        if int(duplicate_resource_names.get(key, 0)) <= 1:
            continue
        var index: int = int(entry["index"])
        if entry.has("list"):
            var list: ItemList = entry["list"]
            var list_text: String = list.get_item_text(index)
            if not list_text.contains("NOMBRE DUPLICADO"):
                list.set_item_text(index, list_text + "  ⚠ NOMBRE DUPLICADO")
        else:
            var option: OptionButton = entry["option"]
            var option_text: String = option.get_item_text(index)
            if not option_text.contains("NOMBRE DUPLICADO"):
                option.set_item_text(index, option_text + "  ⚠ NOMBRE DUPLICADO")

func fill_attachments(folder: String = "res://weapons/attachments") -> void:
    for slot_name in attachment_options:
        var option: OptionButton = attachment_options[slot_name]
        option.add_item("Ninguno")
        option.set_item_metadata(0, "")
    var dir := DirAccess.open(folder)
    if dir == null:
        return
    var files: Array[String] = []
    dir.list_dir_begin()
    var file_name: String = dir.get_next()
    while file_name != "":
        var lower: String = file_name.to_lower()
        if not dir.current_is_dir() and (lower.ends_with(".gmat") or lower.ends_with(".gmdl")):
            files.append(file_name)
        file_name = dir.get_next()
    dir.list_dir_end()
    files.sort()
    for att_file in files:
        var path: String = folder + "/" + att_file
        var slot_name: String = read_attachment_slot(path)
        if slot_name == "grip":
            slot_name = "underbarrel"
        if not attachment_options.has(slot_name):
            continue
        var display: String = read_display_name(path, "attachment")
        if display == "":
            display = read_display_name(path, "weapon")
        if display == "":
            display = att_file.get_basename()
        var option: OptionButton = attachment_options[slot_name]
        option.add_item(display)
        option.set_item_metadata(option.item_count - 1, path)

func fill_loadout_options() -> void:
    var secondary: OptionButton = loadout_selectors["secondary"]
    for entry in LoadoutCatalog.WEAPONS:
        var item_id := str(entry["id"])
        var locked: bool = not profile_store.is_weapon_unlocked(item_id)
        var suffix := " · NIVEL %d" % int(entry.get("level", 1)) if locked else ""
        secondary.add_item(str(entry["name"]) + suffix)
        secondary.set_item_metadata(secondary.item_count - 1, item_id)
        if locked:
            secondary.set_item_disabled(secondary.item_count - 1, true)
    secondary.select(0)
    _fill_catalog_selector(loadout_selectors["melee"], LoadoutCatalog.MELEE, "id", "name")
    _fill_catalog_selector(loadout_selectors["grenades"], LoadoutCatalog.GRENADES, "id", "name")
    var skin: OptionButton = loadout_selectors["skin"]
    for entry in LoadoutCatalog.SKINS:
        var item_id := str(entry["id"])
        var locked: bool = not profile_store.is_skin_unlocked(item_id)
        var suffix := " · NIVEL %d" % int(entry.get("level", 1)) if locked else ""
        skin.add_item(str(entry["name"]) + suffix)
        skin.set_item_metadata(skin.item_count - 1, item_id)
        if locked:
            skin.set_item_disabled(skin.item_count - 1, true)
    skin.select(0)
    secondary_accessory_option.add_item("Ninguno")
    secondary_accessory_option.set_item_metadata(0, "")
    var seen_paths: Dictionary = {}
    for option_value in attachment_options.values():
        var option: OptionButton = option_value
        for index in range(option.item_count):
            var path := str(option.get_item_metadata(index))
            if path.is_empty() or seen_paths.has(path):
                continue
            seen_paths[path] = true
            secondary_accessory_option.add_item(option.get_item_text(index))
            secondary_accessory_option.set_item_metadata(secondary_accessory_option.item_count - 1, path)
    secondary_accessory_option.select(0)

func _fill_catalog_selector(option: OptionButton, entries: Array, id_key: String, name_key: String) -> void:
    for entry in entries:
        option.add_item(str(entry.get(name_key, entry.get(id_key, ""))))
        option.set_item_metadata(option.item_count - 1, str(entry.get(id_key, "")))
    if option.item_count > 0:
        option.select(0)

func update_profile_status() -> void:
    if profile_status_label == null or profile_store == null:
        return
    var future_version := int(profile_store.get("unsupported_schema_version"))
    var storage_warning := str(profile_store.get("storage_warning"))
    if future_version > 0:
        profile_status_label.text = "PERFIL v%d · FORMATO NUEVO · solo lectura" % future_version
        profile_status_label.add_theme_color_override("font_color", COL_ACCENT)
        return
    if storage_warning == "size_limit":
        profile_status_label.text = "PERFIL > 512 KiB · datos protegidos"
        profile_status_label.add_theme_color_override("font_color", COL_ACCENT)
        return
    if storage_warning == "corrupt_recovered":
        profile_status_label.text = "PERFIL corrupto · copia .broken conservada"
        profile_status_label.add_theme_color_override("font_color", COL_ACCENT)
        return
    if storage_warning in ["read_failed", "write_failed", "replace_failed", "migration_save_failed", "backup_restore_failed", "broken_recovery_failed"]:
        profile_status_label.text = "PERFIL · aviso de almacenamiento; datos protegidos"
        profile_status_label.add_theme_color_override("font_color", COL_ACCENT)
        return
    var profile: Dictionary = profile_store.get_profile()
    profile_status_label.text = "PROGRESO  ·  NIVEL %d  ·  %d XP  ·  %d BAJAS" % [int(profile.get("level", 1)), int(profile.get("xp", 0)), int(profile.get("kills", 0))]
    profile_status_label.add_theme_color_override("font_color", COL_DIM)

func validate_selected_weapon() -> void:
    if weapon_diag_label == null:
        return
    var path: String = selected_path(weapon_list)
    if path == "":
        weapon_diag_label.text = ""
        return
    var temp := Node3D.new()
    var data: Dictionary = Gmdl.load_weapon(path, temp)
    var issues: Array = data.get("diagnostics", [])
    var messages: Array[String] = []
    var selected: PackedInt32Array = weapon_list.get_selected_items()
    if not selected.is_empty():
        var selected_text: String = weapon_list.get_item_text(selected[0])
        var separator: int = selected_text.find("   (")
        var selected_name: String = selected_text.substr(0, separator) if separator >= 0 else selected_text
        if int(duplicate_resource_names.get(selected_name.strip_edges().to_lower(), 0)) > 1:
            messages.append("Nombre duplicado en mapas, armas o accesorios.")
    for issue in issues:
        messages.append("Línea %d: %s" % [int(issue.get("line", 0)), str(issue.get("message", ""))])
        if messages.size() >= 3:
            break
    temp.free()
    if messages.is_empty():
        weapon_diag_label.text = "Validación del arma: sin errores de parser."
        weapon_diag_label.add_theme_color_override("font_color", Color(0.45, 0.85, 0.65))
    else:
        weapon_diag_label.text = "Avisos de contenido: " + " · ".join(messages)
        weapon_diag_label.add_theme_color_override("font_color", Color(1.0, 0.68, 0.32))

func update_weapon_preview() -> void:
    if weapon_preview == null or weapon_list == null or preview_status_label == null:
        return
    var path := selected_path(weapon_list)
    var has_preview := bool(weapon_preview.call("set_weapon_path", path))
    if not has_preview:
        preview_status_label.text = "Sin proxy visual para esta arma · se conserva el recurso GMDL."
        preview_status_label.add_theme_color_override("font_color", COL_DIM)
        return
    var model_filename := str(weapon_preview.get("current_model_filename"))
    var selected := weapon_list.get_selected_items()
    var display_name := model_filename
    if not selected.is_empty():
        var selected_text := weapon_list.get_item_text(selected[0])
        var separator := selected_text.find("   (")
        display_name = selected_text.substr(0, separator) if separator >= 0 else selected_text
    preview_status_label.text = "%s · proxy %s\nEstadísticas y comportamiento: GMDL" % [display_name, model_filename]
    preview_status_label.add_theme_color_override("font_color", COL_DIM)

func _show_weapon_comparison() -> void:
    var primary_path := selected_path(weapon_list)
    if primary_path.is_empty():
        return
    var popup := Window.new()
    popup.title = "Comparativa de armas · Daño según distancia"
    popup.size = Vector2i(720, 560)
    popup.min_size = Vector2i(620, 500)
    popup.close_requested.connect(popup.queue_free)
    add_child(popup)
    var margin := MarginContainer.new()
    margin.set_anchors_preset(Control.PRESET_FULL_RECT)
    margin.add_theme_constant_override("margin_left", 20)
    margin.add_theme_constant_override("margin_right", 20)
    margin.add_theme_constant_override("margin_top", 18)
    margin.add_theme_constant_override("margin_bottom", 18)
    popup.add_child(margin)
    var content := VBoxContainer.new()
    content.add_theme_constant_override("separation", 12)
    margin.add_child(content)
    var reference_row := HBoxContainer.new()
    reference_row.add_theme_constant_override("separation", 12)
    reference_row.add_child(make_label("ARMA DE REFERENCIA", 13, COL_CYAN))
    var reference_option := OptionButton.new()
    style_option_button(reference_option)
    reference_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    for index in range(weapon_list.item_count):
        var path: String = str(weapon_list.get_item_metadata(index))
        if path == primary_path:
            continue
        reference_option.add_item(weapon_list.get_item_text(index))
        var item_index: int = reference_option.item_count - 1
        reference_option.set_item_metadata(item_index, path)
    if reference_option.item_count == 0:
        reference_option.add_item(weapon_list.get_item_text(weapon_list.get_selected_items()[0]))
        var fallback_index: int = reference_option.item_count - 1
        reference_option.set_item_metadata(fallback_index, primary_path)
    reference_option.select(0)
    reference_row.add_child(reference_option)
    content.add_child(reference_row)
    var stats_label := make_label("", 14, COL_TEXT)
    stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    content.add_child(stats_label)
    var chart: Control = ComparisonChartScript.new()
    chart.custom_minimum_size = Vector2(660, 340)
    chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
    content.add_child(chart)
    var primary_name := weapon_list.get_item_text(weapon_list.get_selected_items()[0])
    var update_comparison := func() -> void:
        if reference_option.item_count == 0:
            return
        var reference_path := str(reference_option.get_item_metadata(reference_option.selected))
        var primary_data := _load_comparison_data(primary_path)
        var reference_data := _load_comparison_data(reference_path)
        var reference_name := reference_option.get_item_text(reference_option.selected)
        stats_label.text = "%s  ·  daño %d → %d  ·  %d RPM  ·  cargador %d\n%s  ·  daño %d → %d  ·  %d RPM  ·  cargador %d" % [
            primary_name, roundi(float(primary_data.get("damage", 0.0))), roundi(float(primary_data.get("damage_min", 0.0))), roundi(float(primary_data.get("rpm", 0.0))), int(primary_data.get("mag", 0)),
            reference_name, roundi(float(reference_data.get("damage", 0.0))), roundi(float(reference_data.get("damage_min", 0.0))), roundi(float(reference_data.get("rpm", 0.0))), int(reference_data.get("mag", 0)),
        ]
        chart.call("set_series", primary_name, primary_data, reference_name, reference_data)
    reference_option.item_selected.connect(func(_index: int) -> void: update_comparison.call())
    update_comparison.call()
    popup.popup_centered(Vector2i(720, 560))

func _load_comparison_data(path: String) -> Dictionary:
    var holder := Node3D.new()
    var data: Dictionary = Gmdl.load_weapon(path, holder)
    holder.free()
    return data

func read_attachment_slot(path: String) -> String:
    var file := FileAccess.open(path, FileAccess.READ)
    if file == null:
        return ""
    for line in file.get_as_text().split("\n"):
        var trimmed: String = line.strip_edges()
        if trimmed.begins_with("attachment "):
            var rest: String = trimmed.substr("attachment ".length()).strip_edges()
            if rest.begins_with("\""):
                var closing: int = rest.find("\"", 1)
                if closing != -1:
                    return rest.substr(closing + 1).strip_edges().split(" ")[0]
            return rest.split(" ")[0]
    return ""

func read_display_name(path: String, command: String) -> String:
    if command == "map" and path.get_extension().to_lower() in ["tscn", "scn"]:
        return str(_scene_map_data(path).get("name", ""))
    var file := FileAccess.open(path, FileAccess.READ)
    if file == null:
        return ""
    for line in file.get_as_text().split("\n"):
        var trimmed: String = line.strip_edges()
        if trimmed.begins_with(command + " "):
            var first: int = trimmed.find("\"")
            var last: int = trimmed.rfind("\"")
            if first != -1 and last > first:
                return trimmed.substr(first + 1, last - first - 1)
    return ""

func _scene_map_data(path: String) -> Dictionary:
    var packed_scene := ResourceLoader.load(path) as PackedScene
    if packed_scene == null:
        return {}
    var scene_root := packed_scene.instantiate()
    if not scene_root is Node3D:
        scene_root.free()
        return {}
    var result := {
        "name": str(scene_root.get_meta("map_name", scene_root.name)),
        "meta": {},
    }
    var metadata: Dictionary = {}
    for meta_key in ["author", "description", "players", "modes"]:
        if scene_root.has_meta(meta_key):
            metadata[meta_key] = scene_root.get_meta(meta_key)
    var extra_meta: Variant = scene_root.get_meta("map_meta", {})
    if extra_meta is Dictionary:
        metadata.merge(extra_meta, true)
    result["meta"] = metadata
    scene_root.free()
    return result

func selected_path(list: ItemList) -> String:
    var selected: PackedInt32Array = list.get_selected_items()
    if selected.is_empty():
        return ""
    return str(list.get_item_metadata(selected[0]))

func _collect_game_config() -> Dictionary:
    var map_path: String = selected_path(map_list)
    var weapon_path: String = selected_path(weapon_list)
    if map_path == "" or weapon_path == "":
        return {}
    persist_selected_loadout()
    click()
    var attachments: Array = []
    for slot_name in attachment_options:
        var option: OptionButton = attachment_options[slot_name]
        var path: String = str(option.get_item_metadata(option.selected))
        if path != "":
            attachments.append(path)
    var loadout: Dictionary = profile_store.get_selected_loadout()
    loadout["primary_path"] = weapon_path
    loadout["secondary_path"] = LoadoutCatalog.weapon_path(str(loadout.get("secondary", "")))
    loadout["secondary_accessories"] = []
    if secondary_accessory_option.selected >= 0:
        var secondary_path := str(secondary_accessory_option.get_item_metadata(secondary_accessory_option.selected))
        if secondary_path != "":
            loadout["secondary_accessories"].append(secondary_path)
    var game_mode := "gun_game" if game_mode_option.get_selected_id() == 1 else "classic"
    return {
        "map_path": map_path,
        "weapon_path": weapon_path,
        "team": selected_team,
        "bot_count": int(bots_slider.value),
        "difficulty": difficulty_option.get_selected_id(),
        "attachments": attachments,
        "loadout": loadout,
        "game_mode": game_mode,
    }

func _on_play() -> void:
    var config := _collect_game_config()
    if config.is_empty():
        return
    emit_signal("start_game", str(config["map_path"]), str(config["weapon_path"]), str(config["team"]), int(config["bot_count"]), int(config["difficulty"]), config["attachments"], config["loadout"], str(config["game_mode"]))

func _build_network_window() -> void:
    network_window = Window.new()
    network_window.title = "MULTIPLAYER · LAN / IP"
    network_window.size = Vector2i(460, 290)
    network_window.min_size = Vector2i(440, 280)
    network_window.close_requested.connect(func() -> void: network_window.hide())
    add_child(network_window)
    var margin := MarginContainer.new()
    margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    margin.add_theme_constant_override("margin_left", 18)
    margin.add_theme_constant_override("margin_right", 18)
    margin.add_theme_constant_override("margin_top", 14)
    margin.add_theme_constant_override("margin_bottom", 14)
    network_window.add_child(margin)
    var box := VBoxContainer.new()
    box.add_theme_constant_override("separation", 10)
    margin.add_child(box)
    box.add_child(make_label("Anfitrión autoritativo · ENet UDP", 16, COL_TEXT))
    box.add_child(make_label("El anfitrión elige mapa y reglas. Comparte su IP con los demás jugadores.", 12, COL_DIM))
    var endpoint := HBoxContainer.new()
    endpoint.add_theme_constant_override("separation", 8)
    box.add_child(endpoint)
    network_ip_input = LineEdit.new()
    network_ip_input.placeholder_text = "IP del anfitrión (p. ej. 192.168.1.20)"
    network_ip_input.text = "127.0.0.1"
    network_ip_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    endpoint.add_child(network_ip_input)
    network_port_input = SpinBox.new()
    network_port_input.min_value = 1
    network_port_input.max_value = 65535
    network_port_input.step = 1
    network_port_input.value = 24567
    network_port_input.custom_minimum_size = Vector2(105, 0)
    endpoint.add_child(network_port_input)
    var actions := HBoxContainer.new()
    actions.add_theme_constant_override("separation", 8)
    box.add_child(actions)
    var host_button := Button.new()
    host_button.text = "CREAR PARTIDA"
    host_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    host_button.pressed.connect(_request_host)
    actions.add_child(host_button)
    var join_button := Button.new()
    join_button.text = "UNIRSE A IP"
    join_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    join_button.pressed.connect(_request_join)
    actions.add_child(join_button)
    network_status_label = make_label("Sin conexión", 12, COL_CYAN)
    box.add_child(network_status_label)

func _open_network_window() -> void:
    if network_window:
        network_window.popup_centered()

func set_network_status(message: String) -> void:
    if network_status_label:
        network_status_label.text = message

func _request_host() -> void:
    var config := _collect_game_config()
    if config.is_empty():
        set_network_status("Selecciona un mapa y un arma antes de crear la partida.")
        return
    host_requested.emit(config, int(network_port_input.value))

func _request_join() -> void:
    var config := _collect_game_config()
    var address := network_ip_input.text.strip_edges()
    if address.is_empty():
        set_network_status("Escribe la IP del anfitrión.")
        return
    if config.is_empty():
        set_network_status("Selecciona un arma y un loadout antes de unirte.")
        return
    join_requested.emit(address, int(network_port_input.value), config)
