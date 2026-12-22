extends CanvasLayer
## HUD: estado, vida, marcador, municion, mensajes, hitmarker y ayuda.
## El jugador le pasa los datos y conserva la gestion de controles.

var debug_label: Label
var state_label: Label
var help_label: Label
var ammo_label: Label
var ammo_weapon_label: Label
var health_label: Label
var score_label: Label
var message_label: Label
var crosshair_label: Label
var damage_rect: ColorRect
var health_bar: ProgressBar
var health_fill_style: StyleBoxFlat
var killfeed_label: Label
var damage_label: Label
var damage_direction_label: Label
var damage_number_enabled := true
var damage_number_timer := 0.0
var direction_timer := 0.0
var killfeed_lines: Array[String] = []
var message_panel: PanelContainer
var help_panel: PanelContainer
var scoreboard_panel: PanelContainer
var scoreboard_a_card: PanelContainer
var scoreboard_b_card: PanelContainer
var scoreboard_a_value: Label
var scoreboard_b_value: Label
var message_timer := 0.0
var hitmarker_timer := 0.0
var damage_alpha := 0.0

const COL_TEXT := Color(0.92, 0.96, 1.0)
const COL_DIM := Color(0.62, 0.70, 0.82)
const COL_CYAN := Color(0.15, 0.75, 1.0)
const COL_PANEL := Color(0.025, 0.042, 0.067, 0.94)

func set_help_visible(value: bool) -> void:
    if help_label:
        help_label.visible = value
    if help_panel:
        help_panel.visible = value

func toggle_help() -> void:
    if help_label:
        set_help_visible(not help_label.visible)

func _input(event: InputEvent) -> void:
    if scoreboard_panel == null or not event is InputEventKey:
        return
    var key_event := event as InputEventKey
    if key_event.keycode == KEY_TAB:
        scoreboard_panel.visible = key_event.pressed
        get_viewport().set_input_as_handled()

func show_message(text: String) -> void:
    if message_label:
        message_label.text = text
        message_timer = 3.2
        message_panel.visible = text != ""

func show_hitmarker(headshot: bool = false, eliminated: bool = false, damage: float = 0.0, _hit_pos: Vector3 = Vector3.ZERO) -> void:
    hitmarker_timer = 0.22 if eliminated else 0.16
    if crosshair_label:
        crosshair_label.text = "X" if eliminated else ("+" if headshot else "x")
    if damage_number_enabled and damage_label and damage > 0.0:
        damage_label.text = "%d%s" % [roundi(damage), "  ·  HEADSHOT" if headshot else ""]
        damage_label.visible = true
        damage_number_timer = 0.9

func add_killfeed(killer_name: String, victim_name: String, headshot: bool = false) -> void:
    killfeed_lines.push_front("%s  >  %s%s" % [killer_name, victim_name, "  HS" if headshot else ""])
    while killfeed_lines.size() > 5:
        killfeed_lines.pop_back()
    if killfeed_label:
        killfeed_label.text = "\n".join(killfeed_lines)
        killfeed_label.visible = true

func flash_damage(direction: float = 0.0) -> void:
    damage_alpha = minf(0.45, damage_alpha + 0.22)
    if damage_direction_label:
        var labels := ["↑", "↗", "→", "↘", "↓", "↙", "←", "↖"]
        var index: int = posmod(roundi(direction / (PI / 4.0)), 8)
        damage_direction_label.text = labels[index]
        damage_direction_label.visible = true
        direction_timer = 0.55

func _process(delta: float) -> void:
    if message_timer > 0.0:
        message_timer -= delta
        if message_timer <= 0.0 and message_label:
            message_label.text = ""
            message_panel.visible = false
    if hitmarker_timer > 0.0:
        hitmarker_timer -= delta
    if crosshair_label and hitmarker_timer <= 0.0:
        crosshair_label.text = "+"
        crosshair_label.label_settings.font_color = Color(0.9, 1.0, 0.95)
    if damage_number_timer > 0.0:
        damage_number_timer -= delta
        if damage_number_timer <= 0.0 and damage_label:
            damage_label.visible = false
    if direction_timer > 0.0:
        direction_timer -= delta
        if direction_timer <= 0.0 and damage_direction_label:
            damage_direction_label.visible = false
    if damage_alpha > 0.0:
        damage_alpha = maxf(0.0, damage_alpha - delta * 0.9)
    if damage_rect:
        damage_rect.color = Color(0.85, 0.08, 0.05, damage_alpha)

func update_info(state_text: String, stance_text: String, speed: float, vertical: float, grounded: bool, show_state: bool, weapon_name: String, ammo: int, reserve: int, fire_mode: String, reloading: bool, health: float, max_health: float, team: String, score_a: int, score_b: int, dead: bool, respawn_in: float) -> void:
    if debug_label == null:
        return
    debug_label.text = "ESTADO  %s\nPOSTURA  %s\nVELOCIDAD  %.2f m/s  ·  %.1f studs/s\nVERTICAL  %.2f m/s\nEN SUELO  %s" % [state_text, stance_text, speed, speed / 0.35, vertical, "sí" if grounded else "no"]
    if dead:
        state_label.text = "REAPARICIÓN EN  %.0f" % ceil(respawn_in)
    else:
        state_label.text = state_text if show_state else ""
    var mode_text: String = fire_mode.to_upper()
    ammo_weapon_label.text = "%s   ·   %s" % [weapon_name.to_upper(), "RECARGANDO" if reloading else mode_text]
    ammo_label.text = "%02d   /   %03d" % [ammo, reserve]
    ammo_label.label_settings.font_color = Color(1.0, 0.35, 0.30) if ammo <= 5 else COL_TEXT
    if ammo <= 5 and not reloading:
        ammo_weapon_label.text += "   ·   MUNICIÓN BAJA"
    health_label.text = "♥  %03d / %03d" % [int(ceil(maxf(0.0, health))), int(ceil(max_health))]
    var health_frac: float = clampf(health / maxf(1.0, max_health), 0.0, 1.0)
    health_label.label_settings.font_color = Color(1.0, 0.35, 0.30) if health_frac < 0.35 else COL_TEXT
    health_fill_style.bg_color = Color(1.0, 0.26, 0.22) if health_frac < 0.35 else COL_CYAN
    health_bar.max_value = maxf(1.0, max_health)
    health_bar.value = clampf(health, 0.0, max_health)
    score_label.text = "A  %02d   —   %02d  B     ·     TÚ: %s" % [score_a, score_b, team]
    scoreboard_a_value.text = "%02d" % score_a
    scoreboard_b_value.text = "%02d" % score_b
    scoreboard_a_card.modulate = Color.WHITE if team == "A" else Color(0.78, 0.84, 0.92)
    scoreboard_b_card.modulate = Color.WHITE if team == "B" else Color(0.78, 0.84, 0.92)

func make_label(text: String, size: int, color: Color = Color.WHITE) -> Label:
    var label := Label.new()
    label.text = text
    label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var settings := LabelSettings.new()
    settings.font_size = size
    settings.font_color = color
    settings.outline_size = 3
    settings.outline_color = Color(0.0, 0.0, 0.0, 0.75)
    label.label_settings = settings
    return label

func place_control(control: Control, al: float, at: float, ar: float, ab: float, offsets: Vector4) -> void:
    control.anchor_left = al
    control.anchor_top = at
    control.anchor_right = ar
    control.anchor_bottom = ab
    control.offset_left = offsets.x
    control.offset_top = offsets.y
    control.offset_right = offsets.z
    control.offset_bottom = offsets.w

func place_label(label: Label, al: float, at: float, ar: float, ab: float, offsets: Vector4, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
    place_control(label, al, at, ar, ab, offsets)
    label.horizontal_alignment = align
    label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

func make_panel(fill_color: Color = COL_PANEL) -> PanelContainer:
    var panel := PanelContainer.new()
    panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var style := StyleBoxFlat.new()
    style.bg_color = fill_color
    style.border_color = Color(0.14, 0.23, 0.34, 0.92)
    style.set_border_width_all(1)
    style.set_corner_radius_all(8)
    panel.add_theme_stylebox_override("panel", style)
    return panel

func add_panel_body(panel: PanelContainer, margin_size: int = 12) -> VBoxContainer:
    var margin := MarginContainer.new()
    margin.add_theme_constant_override("margin_left", margin_size)
    margin.add_theme_constant_override("margin_right", margin_size)
    margin.add_theme_constant_override("margin_top", margin_size)
    margin.add_theme_constant_override("margin_bottom", margin_size)
    panel.add_child(margin)
    var body := VBoxContainer.new()
    body.add_theme_constant_override("separation", 3)
    margin.add_child(body)
    return body

func make_health_bar() -> ProgressBar:
    var bar := ProgressBar.new()
    bar.show_percentage = false
    bar.custom_minimum_size = Vector2(0, 9)
    var background := StyleBoxFlat.new()
    background.bg_color = Color(0.10, 0.14, 0.19)
    background.set_corner_radius_all(4)
    health_fill_style = StyleBoxFlat.new()
    health_fill_style.bg_color = COL_CYAN
    health_fill_style.set_corner_radius_all(4)
    bar.add_theme_stylebox_override("background", background)
    bar.add_theme_stylebox_override("fill", health_fill_style)
    return bar

func _ready() -> void:
    damage_rect = ColorRect.new()
    damage_rect.color = Color(0.85, 0.08, 0.05, 0.0)
    damage_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
    damage_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(damage_rect)

    crosshair_label = make_label("+", 28, Color(0.9, 1.0, 0.95))
    place_label(crosshair_label, 0.5, 0.5, 0.5, 0.5, Vector4(-25, -25, 25, 25), HORIZONTAL_ALIGNMENT_CENTER)
    add_child(crosshair_label)
    damage_label = make_label("", 15, Color(1.0, 0.82, 0.38))
    place_label(damage_label, 0.5, 0.5, 0.5, 0.5, Vector4(-110, 24, 110, 54), HORIZONTAL_ALIGNMENT_CENTER)
    damage_label.visible = false
    add_child(damage_label)
    damage_direction_label = make_label("↑", 32, Color(1.0, 0.28, 0.22))
    place_label(damage_direction_label, 0.5, 0.5, 0.5, 0.5, Vector4(-22, -72, 22, -34), HORIZONTAL_ALIGNMENT_CENTER)
    damage_direction_label.visible = false
    add_child(damage_direction_label)
    killfeed_label = make_label("", 14, Color(1.0, 0.9, 0.75))
    place_label(killfeed_label, 1.0, 0.0, 1.0, 0.0, Vector4(-318, 92, -20, 226), HORIZONTAL_ALIGNMENT_RIGHT)
    killfeed_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
    add_child(killfeed_label)

    var debug_panel := make_panel(Color(0.02, 0.035, 0.055, 0.82))
    place_control(debug_panel, 0.0, 0.0, 0.0, 0.0, Vector4(18, 16, 300, 150))
    add_child(debug_panel)
    var debug_body := add_panel_body(debug_panel, 10)
    debug_label = make_label("", 13, Color(0.78, 0.88, 0.96))
    debug_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
    debug_body.add_child(debug_label)

    var score_panel := make_panel(Color(0.025, 0.04, 0.064, 0.92))
    place_control(score_panel, 0.5, 0.0, 0.5, 0.0, Vector4(-210, 14, 210, 66))
    add_child(score_panel)
    var score_body := add_panel_body(score_panel, 8)
    score_label = make_label("", 19, COL_TEXT)
    score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    score_body.add_child(score_label)

    message_panel = make_panel(Color(0.04, 0.055, 0.075, 0.92))
    place_control(message_panel, 1.0, 0.0, 1.0, 0.0, Vector4(-430, 16, -20, 76))
    add_child(message_panel)
    var message_body := add_panel_body(message_panel, 10)
    message_label = make_label("", 16, Color(1.0, 0.86, 0.42))
    message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    message_body.add_child(message_label)
    message_panel.visible = false

    state_label = make_label("", 19, Color(1.0, 0.86, 0.42))
    place_label(state_label, 0.5, 1.0, 0.5, 1.0, Vector4(-300, -148, 300, -105), HORIZONTAL_ALIGNMENT_CENTER)
    add_child(state_label)

    var health_panel := make_panel()
    place_control(health_panel, 0.0, 1.0, 0.0, 1.0, Vector4(20, -94, 300, -18))
    add_child(health_panel)
    var health_body := add_panel_body(health_panel, 10)
    var health_header := HBoxContainer.new()
    health_header.add_theme_constant_override("separation", 8)
    health_body.add_child(health_header)
    health_header.add_child(make_label("VITALIDAD", 12, COL_DIM))
    health_label = make_label("", 19, COL_TEXT)
    health_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    health_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    health_header.add_child(health_label)
    health_bar = make_health_bar()
    health_body.add_child(health_bar)

    var ammo_panel := make_panel()
    place_control(ammo_panel, 1.0, 1.0, 1.0, 1.0, Vector4(-350, -94, -20, -18))
    add_child(ammo_panel)
    var ammo_body := add_panel_body(ammo_panel, 10)
    ammo_weapon_label = make_label("", 12, COL_DIM)
    ammo_weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    ammo_body.add_child(ammo_weapon_label)
    ammo_label = make_label("", 28, COL_TEXT)
    ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    ammo_body.add_child(ammo_label)

    help_panel = make_panel(Color(0.018, 0.03, 0.05, 0.97))
    place_control(help_panel, 0.5, 0.5, 0.5, 0.5, Vector4(-390, -220, 390, 220))
    add_child(help_panel)
    var help_body := add_panel_body(help_panel, 20)
    var help_title := make_label("CONTROLES  /  MOVIMIENTO PF", 18, COL_CYAN)
    help_body.add_child(help_title)
    var help_rule := ColorRect.new()
    help_rule.color = Color(0.15, 0.27, 0.39)
    help_rule.custom_minimum_size = Vector2(0, 1)
    help_body.add_child(help_rule)
    help_label = make_label("Haz clic para jugar\nShift o doble W: sprint · C: crouch / slide · C C: prone\nCtrl: prone / slide · X: stance o dive · Z: stand o dive\nEspacio: salto / vault · Shift+Z: dive · Espacio+Z: super jump\nLMB: disparar · RMB o Q: apuntar · R: recargar · V: cambiar modo\nG: granada · B: melee · I: inspeccionar · F6: recargar mapa y arma\nM: menú · T: reaparecer · H: ayuda · Mantén Tab: marcador · F/F11: pantalla completa", 17, COL_TEXT)
    help_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    help_body.add_child(help_label)
    help_panel.visible = true

    scoreboard_panel = make_panel(Color(0.018, 0.03, 0.05, 0.98))
    place_control(scoreboard_panel, 0.5, 0.5, 0.5, 0.5, Vector4(-270, -128, 270, 128))
    add_child(scoreboard_panel)
    var scoreboard_body := add_panel_body(scoreboard_panel, 18)
    var scoreboard_header := HBoxContainer.new()
    scoreboard_header.add_theme_constant_override("separation", 12)
    scoreboard_body.add_child(scoreboard_header)
    scoreboard_header.add_child(make_label("MARCADOR DE EQUIPOS", 15, COL_TEXT))
    var scoreboard_hint := make_label("MANTÉN TAB", 11, COL_DIM)
    scoreboard_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    scoreboard_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    scoreboard_header.add_child(scoreboard_hint)
    var scoreboard_row := HBoxContainer.new()
    scoreboard_row.add_theme_constant_override("separation", 12)
    scoreboard_body.add_child(scoreboard_row)

    scoreboard_a_card = make_panel(Color(0.04, 0.10, 0.18, 0.98))
    scoreboard_a_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    scoreboard_row.add_child(scoreboard_a_card)
    var scoreboard_a_body := add_panel_body(scoreboard_a_card, 12)
    scoreboard_a_body.add_child(make_label("EQUIPO A", 12, Color(0.48, 0.75, 1.0)))
    scoreboard_a_value = make_label("00", 34, COL_TEXT)
    scoreboard_a_body.add_child(scoreboard_a_value)

    scoreboard_b_card = make_panel(Color(0.17, 0.075, 0.035, 0.98))
    scoreboard_b_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    scoreboard_row.add_child(scoreboard_b_card)
    var scoreboard_b_body := add_panel_body(scoreboard_b_card, 12)
    scoreboard_b_body.add_child(make_label("EQUIPO B", 12, Color(1.0, 0.68, 0.40)))
    scoreboard_b_value = make_label("00", 34, COL_TEXT)
    scoreboard_b_body.add_child(scoreboard_b_value)
    scoreboard_panel.visible = false
