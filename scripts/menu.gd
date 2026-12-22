extends CanvasLayer
## Menu principal: escanea res://maps/*.map, res://weapons/*.gmdl y
## *.gmcl (cada arma del pack sale por separado) y accesorios
## res://weapons/attachments/*.gmat. Deja elegir mapa, arma, accesorios,
## equipo, numero de bots y dificultad. Al pulsar JUGAR emite start_game.
## Disenado para caber en 1280x720 sin que se corte nada por abajo.

signal start_game(map_path: String, weapon_path: String, team: String, bot_count: int, difficulty: int, attachments: Array)

const Sounds := preload("res://scripts/sounds.gd")
const Gmdl := preload("res://scripts/gmdl.gd")

var map_list: ItemList
var weapon_list: ItemList
var team_a_button: Button
var team_b_button: Button
var bots_slider: HSlider
var bots_label: Label
var difficulty_option: OptionButton
var play_button: Button
var selected_team := "A"
var attachment_options: Dictionary = {}
var meta_label: Label

const COL_BG := Color(0.03, 0.05, 0.09)
const COL_PANEL := Color(0.07, 0.10, 0.16, 0.95)
const COL_ACCENT := Color(1.0, 0.55, 0.10)
const COL_CYAN := Color(0.15, 0.75, 1.0)
const COL_TEXT := Color(0.92, 0.96, 1.0)
const COL_DIM := Color(0.62, 0.70, 0.82)

func _ready() -> void:
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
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
    var header_rule := ColorRect.new()
    header_rule.color = Color(0.14, 0.22, 0.34)
    header_rule.custom_minimum_size = Vector2(0, 1)
    header_rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    vbox.add_child(header_rule)
    var columns := HBoxContainer.new()
    columns.add_theme_constant_override("separation", 18)
    columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
    vbox.add_child(columns)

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
    for slot in [["optic", "Óptica"], ["grip", "Agarre"], ["barrel", "Cañón"], ["mag", "Cargador"]]:
        var cell := VBoxContainer.new()
        cell.add_theme_constant_override("separation", 3)
        cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        cell.add_child(make_label(slot[1].to_upper(), 11, COL_DIM))
        var option := OptionButton.new()
        style_option_button(option)
        option.add_theme_font_size_override("font_size", 14)
        option.custom_minimum_size = Vector2(0, 38)
        option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        option.item_selected.connect(func(_i: int) -> void: click())
        cell.add_child(option)
        att_row.add_child(cell)
        attachment_options[slot[0]] = option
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

    var spacer := Control.new()
    spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
    opt_box.add_child(spacer)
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
    opt_box.add_child(play_button)
    play_button.pressed.connect(_on_play)
    map_list.item_activated.connect(func(_index: int) -> void: _on_play())
    map_list.item_selected.connect(func(_index: int) -> void: click(); update_meta_label())
    weapon_list.item_selected.connect(func(_index: int) -> void: click())
    var footer := HBoxContainer.new()
    footer.add_theme_constant_override("separation", 18)
    footer.add_child(make_label("M  MENÚ", 12, COL_DIM))
    footer.add_child(make_label("H  AYUDA", 12, COL_DIM))
    footer.add_child(make_label("T  REAPARECER", 12, COL_DIM))
    footer.add_child(make_label("F / F11  PANTALLA COMPLETA", 12, COL_DIM))
    footer.add_child(make_label("ESC  LIBERAR RATÓN", 12, COL_DIM))
    vbox.add_child(footer)
    fill_list(map_list, "res://maps", ".map", "map")
    fill_weapons()
    fill_attachments()
    update_meta_label()
    play_button.disabled = map_list.item_count == 0 or weapon_list.item_count == 0


func update_meta_label() -> void:
    var path: String = selected_path(map_list)
    if path == "":
        meta_label.text = ""
        return
    var meta: Dictionary = {}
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
    var text: String = " · ".join(parts)
    if meta.has("description"):
        text += ("\n" if text != "" else "") + str(meta["description"])
    meta_label.text = text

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
func fill_list(list: ItemList, folder: String, extension: String, name_command: String) -> void:
    var files: Array[String] = []
    var dir := DirAccess.open(folder)
    if dir:
        dir.list_dir_begin()
        var file_name: String = dir.get_next()
        while file_name != "":
            if not dir.current_is_dir() and file_name.to_lower().ends_with(extension):
                files.append(file_name)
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

func fill_weapons() -> void:
    # .gmdl sueltos y cada arma de los .gmcl como entrada propia.
    var folder := "res://weapons"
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
                var idx: int = weapon_list.add_item("%s   (%s)" % [weapon_name, file_name])
                weapon_list.set_item_metadata(idx, path + "#" + str(weapon_name))
        else:
            var display: String = read_display_name(path, "weapon")
            if display == "":
                display = file_name.get_basename()
            var idx: int = weapon_list.add_item("%s   (%s)" % [display, file_name])
            weapon_list.set_item_metadata(idx, path)
    if weapon_list.item_count > 0:
        weapon_list.select(0)

func fill_attachments() -> void:
    for slot_name in attachment_options:
        var option: OptionButton = attachment_options[slot_name]
        option.add_item("Ninguno")
        option.set_item_metadata(0, "")
    var folder := "res://weapons/attachments"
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

func selected_path(list: ItemList) -> String:
    var selected: PackedInt32Array = list.get_selected_items()
    if selected.is_empty():
        return ""
    return str(list.get_item_metadata(selected[0]))

func _on_play() -> void:
    var map_path: String = selected_path(map_list)
    var weapon_path: String = selected_path(weapon_list)
    if map_path == "" or weapon_path == "":
        return
    click()
    var attachments: Array = []
    for slot_name in attachment_options:
        var option: OptionButton = attachment_options[slot_name]
        var path: String = str(option.get_item_metadata(option.selected))
        if path != "":
            attachments.append(path)
    emit_signal("start_game", map_path, weapon_path, selected_team, int(bots_slider.value), difficulty_option.get_selected_id(), attachments)
