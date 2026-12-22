extends Area3D
## Zona de control local para los modos hill y dominación.

signal score_awarded(team: String, points: int)

var objective_name := "OBJETIVO"
var objective_type := "hill"
var owner_team := ""
var capture_time := 1.5
var score_period := 5.0
var capture_progress := 0.0
var score_timer := 0.0
var occupants: Array[Node3D] = []
var label: Label3D

func _ready() -> void:
    collision_layer = 0
    collision_mask = 2 | 4
    body_entered.connect(_on_body_entered)
    body_exited.connect(_on_body_exited)
    var marker := MeshInstance3D.new()
    var mesh := CylinderMesh.new()
    mesh.top_radius = 0.55
    mesh.bottom_radius = 0.55
    mesh.height = 0.06
    mesh.radial_segments = 24
    marker.mesh = mesh
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(0.15, 0.75, 1.0, 0.35)
    mat.emission_enabled = true
    mat.emission = Color(0.1, 0.55, 1.0)
    mat.emission_energy_multiplier = 0.6
    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    marker.material_override = mat
    add_child(marker)
    label = Label3D.new()
    label.position.y = 0.45
    label.font_size = 42
    label.pixel_size = 0.006
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    label.outline_size = 8
    label.outline_modulate = Color(0, 0, 0, 0.9)
    add_child(label)
    update_label()

func _process(delta: float) -> void:
    var teams := {"A": 0, "B": 0}
    for i in range(occupants.size() - 1, -1, -1):
        var body: Node3D = occupants[i]
        if not is_instance_valid(body) or (body.has_method("is_alive") and not bool(body.call("is_alive"))):
            occupants.remove_at(i)
            continue
        var team: String = str(body.get("team"))
        if teams.has(team):
            teams[team] += 1
    var present: String = ""
    if teams["A"] > 0 and teams["B"] == 0:
        present = "A"
    elif teams["B"] > 0 and teams["A"] == 0:
        present = "B"
    if present != "" and present != owner_team:
        capture_progress += delta
        if capture_progress >= capture_time:
            owner_team = present
            capture_progress = 0.0
            update_label()
    elif present == owner_team:
        capture_progress = 0.0
    if owner_team != "" and (present == owner_team or present == ""):
        score_timer += delta
        if score_timer >= score_period:
            score_timer = 0.0
            score_awarded.emit(owner_team, 1)
    else:
        score_timer = 0.0

func _on_body_entered(body: Node3D) -> void:
    if body not in occupants:
        occupants.append(body)

func _on_body_exited(body: Node3D) -> void:
    occupants.erase(body)

func update_label() -> void:
    if label:
        label.text = "%s  ·  %s" % [objective_name, "NEUTRAL" if owner_team == "" else "EQUIPO " + owner_team]
        label.modulate = Color(0.78, 0.88, 0.96) if owner_team == "" else (Color(0.3, 0.65, 1.0) if owner_team == "A" else Color(1.0, 0.58, 0.3))
