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
    bg.color = COL_BG
    bg.set_anchors_preset(Control.PRESET_FULL_RECT)
    add_child(bg)
    var margin := MarginContainer.new()
    margin.set_anchors_preset(Control.PRESET_FULL_RECT)
    margin.add_theme_constant_override("margin_left", 40)
    margin.add_theme_constant_override("margin_right", 40)
    margin.add_theme_constant_override("margin_top", 20)
    margin.add_theme_constant_override("margin_bottom", 16)
    add_child(margin)
    var vbox := VBoxContainer.new()
    vbox.add_theme_constant_override("separation", 8)
    margin.add_child(vbox)
    vbox.add_child(make_label("PHANTOM FORCES", 40, COL_TEXT))
    vbox.add_child(make_label("Movimiento PF · mapas .map · armas .gmdl · bots por equipos", 17, COL_DIM))
    var columns := HBoxContainer.new()
    columns.add_theme_constant_override("separation", 24)
    columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
    vbox.add_child(columns)
    # Columna de mapas y accesorios
    var map_box := VBoxContainer.new()
    map_box.add_theme_constant_override("separation", 7)
    map_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    columns.add_child(map_box)
    map_box.add_child(make_label("MAPA", 20, COL_CYAN))
    map_list = make_list()
    map_box.add_child(map_list)
    meta_label = make_label("", 15, COL_DIM)
    meta_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    map_box.add_child(meta_label)
    map_box.add_child(make_label("ACCESORIOS", 20, COL_CYAN))
    var att_row := HBoxContainer.new()
    att_row.add_theme_constant_override("separation", 10)
    map_box.add_child(att_row)
    for slot in [["optic", "Optica"], ["grip", "Agarre"], ["barrel", "Canon"], ["mag", "Cargador"]]:
        var cell := VBoxContainer.new()
        cell.add_theme_constant_override("separation", 3)
        cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        cell.add_child(make_label(slot[1], 15, COL_DIM))
        var option := OptionButton.new()
        option.add_theme_font_size_override("font_size", 17)
        option.custom_minimum_size = Vector2(0, 36)
        option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        option.item_selected.connect(func(_i: int) -> void: click())
        cell.add_child(option)
        att_row.add_child(cell)
        attachment_options[slot[0]] = option
    map_box.add_child(make_label("Doble clic en un mapa para jugarlo. .map en maps/, .gmdl y .gmcl en weapons/, .gmat en weapons/attachments/.", 15, COL_DIM))
    # Columna de opciones
    var opt_box := VBoxContainer.new()
    opt_box.add_theme_constant_override("separation", 7)
    opt_box.custom_minimum_size = Vector2(360, 0)
    columns.add_child(opt_box)
    opt_box.add_child(make_label("ARMA", 20, COL_CYAN))
    weapon_list = make_list()
    weapon_list.custom_minimum_size = Vector2(360, 112)
    weapon_list.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
    opt_box.add_child(weapon_list)
    opt_box.add_child(make_label("EQUIPO", 20, COL_CYAN))
    var team_row := HBoxContainer.new()
    team_row.add_theme_constant_override("separation", 10)
    opt_box.add_child(team_row)
    var group := ButtonGroup.new()
    team_a_button = make_team_button("EQUIPO A", Color(0.10, 0.45, 0.85), group)
    team_b_button = make_team_button("EQUIPO B", Color(0.85, 0.38, 0.08), group)
    team_row.add_child(team_a_button)
    team_row.add_child(team_b_button)
    team_a_button.button_pressed = true
    team_a_button.pressed.connect(func() -> void: selected_team = "A"; click())
    team_b_button.pressed.connect(func() -> void: selected_team = "B"; click())
    bots_label = make_label("BOTS: 6", 20, COL_CYAN)
    opt_box.add_child(bots_label)
    bots_slider = HSlider.new()
    bots_slider.min_value = 0
    bots_slider.max_value = 14
    bots_slider.step = 1
    bots_slider.value = 6
    bots_slider.custom_minimum_size = Vector2(360, 26)
    opt_box.add_child(bots_slider)
    bots_slider.value_changed.connect(func(value: float) -> void: bots_label.text = "BOTS: %d" % int(value))
    opt_box.add_child(make_label("Mitad aliados, mitad enemigos.", 15, COL_DIM))
    opt_box.add_child(make_label("DIFICULTAD", 20, COL_CYAN))
    difficulty_option = OptionButton.new()
    difficulty_option.add_item("Facil", 0)
    difficulty_option.add_item("Normal", 1)
    difficulty_option.add_item("Dificil", 2)
    difficulty_option.selected = 1
    difficulty_option.add_theme_font_size_override("font_size", 19)
    difficulty_option.custom_minimum_size = Vector2(360, 38)
    difficulty_option.item_selected.connect(func(_i: int) -> void: click())
    opt_box.add_child(difficulty_option)
    play_button = Button.new()
    play_button.text = "JUGAR"
    play_button.custom_minimum_size = Vector2(360, 52)
    play_button.add_theme_font_size_override("font_size", 28)
    play_button.add_theme_color_override("font_color", Color.WHITE)
    var play_style := StyleBoxFlat.new()
    play_style.bg_color = COL_ACCENT
    play_style.corner_radius_top_left = 8
    play_style.corner_radius_top_right = 8
    play_style.corner_radius_bottom_left = 8
    play_style.corner_radius_bottom_right = 8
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
    vbox.add_child(make_label("En partida: M menu · H ayuda · T respawn · F pantalla completa · Esc suelta el raton", 15, COL_DIM))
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
    list.add_theme_font_size_override("font_size", 20)
    list.add_theme_color_override("font_color", COL_TEXT)
    list.add_theme_color_override("font_selected_color", Color.WHITE)
    var style := StyleBoxFlat.new()
    style.bg_color = COL_PANEL
    style.border_color = Color(0.20, 0.32, 0.48)
    style.border_width_left = 2
    style.border_width_right = 2
    style.border_width_top = 2
    style.border_width_bottom = 2
    style.corner_radius_top_left = 8
    style.corner_radius_top_right = 8
    style.corner_radius_bottom_left = 8
    style.corner_radius_bottom_right = 8
    list.add_theme_stylebox_override("panel", style)
    var selected := StyleBoxFlat.new()
    selected.bg_color = Color(0.12, 0.38, 0.62)
    selected.corner_radius_top_left = 5
    selected.corner_radius_top_right = 5
    selected.corner_radius_bottom_left = 5
    selected.corner_radius_bottom_right = 5
    list.add_theme_stylebox_override("selected", selected)
    list.add_theme_stylebox_override("selected_focus", selected)
    return list

func make_team_button(text: String, color: Color, group: ButtonGroup) -> Button:
    var button := Button.new()
    button.text = text
    button.toggle_mode = true
    button.button_group = group
    button.custom_minimum_size = Vector2(175, 42)
    button.add_theme_font_size_override("font_size", 19)
    button.add_theme_color_override("font_color", Color.WHITE)
    var normal := StyleBoxFlat.new()
    normal.bg_color = color.darkened(0.45)
    normal.corner_radius_top_left = 8
    normal.corner_radius_top_right = 8
    normal.corner_radius_bottom_left = 8
    normal.corner_radius_bottom_right = 8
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
