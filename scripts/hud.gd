extends CanvasLayer
## HUD: crosshair con hitmarker, estado, vida, marcador, municion,
## mensajes (killfeed) y ayuda. El jugador le pasa los datos.

var debug_label: Label
var state_label: Label
var help_label: Label
var ammo_label: Label
var health_label: Label
var score_label: Label
var message_label: Label
var crosshair_label: Label
var damage_rect: ColorRect
var message_timer := 0.0
var hitmarker_timer := 0.0
var damage_alpha := 0.0

func set_help_visible(value: bool) -> void:
    if help_label:
        help_label.visible = value

func toggle_help() -> void:
    if help_label:
        help_label.visible = not help_label.visible

func show_message(text: String) -> void:
    if message_label:
        message_label.text = text
        message_timer = 3.2

func show_hitmarker() -> void:
    hitmarker_timer = 0.14

func flash_damage() -> void:
    damage_alpha = minf(0.45, damage_alpha + 0.22)

func _process(delta: float) -> void:
    if message_timer > 0.0:
        message_timer -= delta
        if message_timer <= 0.0 and message_label:
            message_label.text = ""
    if hitmarker_timer > 0.0:
        hitmarker_timer -= delta
    if crosshair_label:
        if hitmarker_timer > 0.0:
            crosshair_label.text = "x"
            crosshair_label.label_settings.font_color = Color(1.0, 0.35, 0.25)
        else:
            crosshair_label.text = "+"
            crosshair_label.label_settings.font_color = Color(0.9, 1.0, 0.95)
    if damage_alpha > 0.0:
        damage_alpha = maxf(0.0, damage_alpha - delta * 0.9)
    if damage_rect:
        damage_rect.color = Color(0.85, 0.08, 0.05, damage_alpha)

func update_info(state_text: String, stance_text: String, speed: float, vertical: float, grounded: bool, show_state: bool, weapon_name: String, ammo: int, reserve: int, auto_mode: bool, reloading: bool, health: float, max_health: float, team: String, score_a: int, score_b: int, dead: bool, respawn_in: float) -> void:
    if debug_label == null:
        return
    debug_label.text = "ESTADO  %s\nSTANCE  %s\nVELOCIDAD  %.2f m/s  (%.1f studs/s)\nVERTICAL  %.2f m/s\nSUELO  %s" % [state_text, stance_text, speed, speed / 0.35, vertical, "sí" if grounded else "no"]
    if dead:
        state_label.text = "MUERTO · respawn en %.0f" % ceil(respawn_in)
    else:
        state_label.text = state_text if show_state else ""
    var mode_text: String = "AUTO" if auto_mode else "SEMI"
    ammo_label.text = "%s  %d / %d  %s" % [weapon_name, ammo, reserve, mode_text]
    if reloading:
        ammo_label.text = "RECARGANDO  " + ammo_label.text
    health_label.text = "♥ %d" % int(ceil(maxf(0.0, health)))
    var health_frac: float = clampf(health / maxf(1.0, max_health), 0.0, 1.0)
    health_label.label_settings.font_color = Color(1.0, 0.30, 0.25) if health_frac < 0.35 else Color(0.92, 0.97, 1.0)
    score_label.text = "A  %d  —  %d  B   ·   Equipo %s" % [score_a, score_b, team]

func make_label(text: String, size: int, color: Color = Color.WHITE) -> Label:
    var label := Label.new()
    label.text = text
    label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var settings := LabelSettings.new()
    settings.font_size = size
    settings.font_color = color
    settings.outline_size = 6
    settings.outline_color = Color(0.0, 0.0, 0.0, 0.85)
    label.label_settings = settings
    return label

func place_label(label: Label, al: float, at: float, ar: float, ab: float, offsets: Vector4, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
    label.anchor_left = al
    label.anchor_top = at
    label.anchor_right = ar
    label.anchor_bottom = ab
    label.offset_left = offsets.x
    label.offset_top = offsets.y
    label.offset_right = offsets.z
    label.offset_bottom = offsets.w
    label.horizontal_alignment = align
    label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

func _ready() -> void:
    damage_rect = ColorRect.new()
    damage_rect.color = Color(0.85, 0.08, 0.05, 0.0)
    damage_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
    damage_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(damage_rect)
    crosshair_label = make_label("+", 28, Color(0.9, 1.0, 0.95))
    place_label(crosshair_label, 0.5, 0.5, 0.5, 0.5, Vector4(-25, -25, 25, 25), HORIZONTAL_ALIGNMENT_CENTER)
    add_child(crosshair_label)
    debug_label = make_label("", 20, Color(0.82, 0.95, 1.0))
    place_label(debug_label, 0.0, 0.0, 0.0, 0.0, Vector4(24, 18, 560, 190))
    debug_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
    add_child(debug_label)
    score_label = make_label("", 30, Color(0.92, 0.97, 1.0))
    place_label(score_label, 0.5, 0.0, 0.5, 0.0, Vector4(-320, 14, 320, 62), HORIZONTAL_ALIGNMENT_CENTER)
    add_child(score_label)
    message_label = make_label("", 24, Color(1.0, 0.86, 0.42))
    place_label(message_label, 1.0, 0.0, 1.0, 0.0, Vector4(-560, 18, -28, 62), HORIZONTAL_ALIGNMENT_RIGHT)
    add_child(message_label)
    state_label = make_label("", 30, Color(1.0, 0.86, 0.42))
    place_label(state_label, 0.5, 1.0, 0.5, 1.0, Vector4(-360, -96, 360, -42), HORIZONTAL_ALIGNMENT_CENTER)
    add_child(state_label)
    health_label = make_label("", 40, Color(0.92, 0.97, 1.0))
    place_label(health_label, 0.0, 1.0, 0.0, 1.0, Vector4(28, -104, 320, -40))
    add_child(health_label)
    ammo_label = make_label("", 34, Color(0.92, 0.97, 1.0))
    place_label(ammo_label, 1.0, 1.0, 1.0, 1.0, Vector4(-420, -104, -28, -40), HORIZONTAL_ALIGNMENT_RIGHT)
    add_child(ammo_label)
    help_label = make_label("MOVIMIENTO PF\n\nHaz clic para jugar\nShift o doble W: sprint · C: crouch / slide · C C: prone\nCtrl: prone / slide · X: stance o dive · Z: stand o dive\nEspacio: salto / vault · Shift+Z: dive · Espacio+Z: super jump\nLMB: disparar · RMB o Q: apuntar · R: recargar · V: auto/semi\nM: menu · T: respawn · H: ayuda · F: pantalla completa", 27)
    place_label(help_label, 0.5, 0.5, 0.5, 0.5, Vector4(-520, -230, 520, 230), HORIZONTAL_ALIGNMENT_CENTER)
    add_child(help_label)
