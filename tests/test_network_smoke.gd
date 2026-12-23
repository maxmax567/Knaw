extends SceneTree
## Smoke de multiplayer en dos procesos.
## Uso: KNAW_SMOKE_ROLE=game_host|game_client|protocol_host|protocol_client|validation_host|validation_client
##      KNAW_SMOKE_PORT=24567 godot --headless --path . --script tests/test_network_smoke.gd

const MainScript := preload("res://scripts/main.gd")
const NetworkSessionScript := preload("res://scripts/network_session.gd")
const Sounds := preload("res://scripts/sounds.gd")
const PROTOCOL_VERSION := 2

var network_session: Node
var app: Node
var test_role := ""
var test_port := 24567
var rejected_reason := ""
var peer_was_disconnected := false
var validation_inputs: Array[Dictionary] = []
var validation_join_count := 0
var validation_peer_disconnected := false
var validation_rejection_reason := ""

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    test_role = OS.get_environment("KNAW_SMOKE_ROLE")
    var port_text := OS.get_environment("KNAW_SMOKE_PORT")
    if not port_text.is_empty():
        test_port = int(port_text)
    network_session = root.get_node_or_null("NetworkSession")
    if network_session == null:
        network_session = NetworkSessionScript.new()
        network_session.name = "NetworkSession"
        root.add_child(network_session)
        await process_frame
    match test_role:
        "game_host":
            await _run_game_host()
        "game_client":
            await _run_game_client()
        "protocol_host":
            await _run_protocol_host()
        "protocol_client":
            await _run_protocol_client()
        "validation_host":
            await _run_validation_host()
        "validation_client":
            await _run_validation_client()
        _:
            _finish(1, "KNAW_SMOKE_ROLE no reconocido: %s" % test_role)

func _game_config() -> Dictionary:
    return {
        "map_path": "res://maps/arena.map",
        "weapon_path": "res://weapons/ak12.gmdl",
        "team": "A",
        "attachments": [],
        "loadout": {},
    }

func _make_app() -> Node:
    var instance: Node = MainScript.new()
    instance.name = "KnawMain"
    root.add_child(instance)
    return instance

func _run_game_host() -> void:
    app = _make_app()
    await process_frame
    var config := _game_config()
    app.call("_on_network_host_requested", config, test_port)
    print("HOST START role=%s error=%s match=%s players=%s" % [network_session.get("role"), network_session.get("last_error"), app.get("network_match_started"), (app.get("network_players") as Dictionary).keys()])
    var client_spawned := await _wait_until(func() -> bool:
        return _has_remote_player()
    , 8.0)
    if not client_spawned:
        print("HOST TIMEOUT role=%s error=%s roster=%s players=%s" % [network_session.get("role"), network_session.get("last_error"), (app.get("network_roster") as Dictionary).keys(), (app.get("network_players") as Dictionary).keys()])
        _finish(1, "el anfitrión no incorporó al peer remoto")
        return
    var input_applied := await _wait_until(func() -> bool:
        return _host_input_applied()
    , 6.0)
    if not input_applied:
        _finish(1, "el host no aplicó el input enviado por el cliente")
        return
    var remote_player: Node = (app.get("network_players") as Dictionary).get(_remote_peer_id())
    var host_player: Node = app.get("player")
    if str(remote_player.get("team")) == str(host_player.get("team")):
        _finish(1, "el balance de equipos duplicó el equipo del anfitrión")
        return
    var protection_expired := await _wait_until(func() -> bool:
        return float(remote_player.get("spawn_protection_timer")) <= 0.0
    , 3.0)
    if not protection_expired:
        _finish(1, "la protección inicial del jugador remoto no expiró")
        return
    var damage_accepted: bool = bool(remote_player.call("take_damage", 250.0, "A", "Anfitrión", Vector3.ZERO, app.get("player").global_position))
    if not damage_accepted or not bool(remote_player.get("dead")):
        _finish(1, "el host no pudo resolver daño y muerte autoritativos")
        return
    var respawned := await _wait_until(func() -> bool:
        return not bool(remote_player.get("dead")) and float(remote_player.get("health")) >= 99.9
    , 5.0)
    if not respawned:
        _finish(1, "el jugador remoto no reapareció bajo autoridad del host")
        return
    await create_timer(0.35).timeout
    _finish(0, "NETWORK GAME HOST OK: input, daño, snapshot y respawn autoritativos")

func _host_input_applied() -> bool:
    var players: Dictionary = app.get("network_players")
    for peer_value in players.keys():
        if int(peer_value) <= 1:
            continue
        var remote_player: Node = players.get(peer_value)
        if not is_instance_valid(remote_player):
            continue
        var spawn_position: Vector3 = remote_player.get("spawn_position")
        var moved_distance: float = remote_player.global_position.distance_to(spawn_position)
        if int(remote_player.get("last_authoritative_input_sequence")) >= 1000 and moved_distance > 0.25:
            return true
    return false

func _has_remote_player() -> bool:
    return _remote_peer_id() > 1

func _remote_peer_id() -> int:
    var players: Dictionary = app.get("network_players")
    for peer_value in players.keys():
        var peer_id := int(peer_value)
        if peer_id > 1:
            return peer_id
    return -1

func _run_game_client() -> void:
    app = _make_app()
    await process_frame
    app.call("_on_network_join_requested", "127.0.0.1", test_port, _game_config())
    var match_started := await _wait_until(func() -> bool:
        return bool(app.get("network_match_started")) and is_instance_valid(app.get("player"))
    , 8.0)
    print("CLIENT START role=%s error=%s match=%s players=%s" % [network_session.get("role"), network_session.get("last_error"), app.get("network_match_started"), (app.get("network_players") as Dictionary).keys()])
    if not match_started:
        _finish(1, "el cliente no recibió el roster/inicio de partida")
        return
    var local_player: Node = app.get("player")
    var players: Dictionary = app.get("network_players")
    var remote_host: Node = players.get(1)
    if bool(local_player.get("network_replica")) or not is_instance_valid(remote_host) or not bool(remote_host.get("network_replica")):
        _finish(1, "los roles local y réplica no están diferenciados correctamente")
        return
    var rejected_damage: bool = bool(local_player.call("take_damage", 200.0, "A", "Prueba", Vector3.ZERO, Vector3.ZERO))
    if rejected_damage or float(local_player.get("health")) < 99.9:
        _finish(1, "el cliente local alteró salud sin autoridad")
        return
    network_session.send_input({
        "seq": 1000,
        "keys": {KEY_A: false, KEY_D: false, KEY_W: true, KEY_S: false, KEY_SHIFT: false},
        "buttons": {"fire": false, "aim": false},
        "events": [],
        "yaw": local_player.rotation.y,
        "pitch": float(local_player.get("pitch")),
    })
    var saw_snapshot := await _wait_until(func() -> bool:
        return int(app.get("last_received_server_tick")) > 0
    , 5.0)
    if not saw_snapshot:
        _finish(1, "el cliente no recibió snapshots autoritativos")
        return
    var saw_score_and_respawn := false
    var observed_death := false
    var deadline := Time.get_ticks_msec() + 9000
    while Time.get_ticks_msec() < deadline:
        if not is_instance_valid(local_player):
            _finish(1, "el jugador local se liberó antes de completar la réplica")
            return
        if bool(local_player.get("dead")):
            observed_death = true
        if observed_death and not bool(local_player.get("dead")) and int(app.get("score_a")) >= 1:
            saw_score_and_respawn = true
            break
        await create_timer(0.05).timeout
    if not saw_score_and_respawn:
        _finish(1, "el cliente no observó muerte, score y respawn desde snapshots/evento")
        return
    var returned_to_menu := await _wait_until(func() -> bool:
        return str(network_session.get("role")) == "offline" and not bool(app.get("network_mode")) and is_instance_valid(app.get("menu"))
    , 5.0)
    if not returned_to_menu:
        _finish(1, "el cliente no volvió al menú tras perder al anfitrión")
        return
    _finish(0, "NETWORK GAME CLIENT OK: input, autoridad, snapshots, score, respawn y desconexión")

func _run_protocol_host() -> void:
    network_session.remote_peer_disconnected.connect(_on_peer_disconnected)
    var error: int = int(network_session.call("host", test_port))
    if error != OK:
        _finish(1, "no se pudo abrir el host de protocolo: %s" % network_session.get("last_error"))
        return
    var disconnected := await _wait_until(func() -> bool:
        return peer_was_disconnected
    , 8.0)
    if not disconnected:
        _finish(1, "el servidor no registró la desconexión tras rechazar el protocolo")
        return
    _finish(0, "NETWORK PROTOCOL HOST OK: peer incompatible desconectado")

func _run_protocol_client() -> void:
    network_session.protocol_rejected.connect(_on_protocol_rejected)
    var error: int = int(network_session.call("join", "127.0.0.1", test_port))
    if error != OK:
        _finish(1, "no se pudo conectar para probar protocolo: %s" % network_session.get("last_error"))
        return
    var connected := await _wait_until(func() -> bool:
        return str(network_session.get("role")) == "client"
    , 5.0)
    if not connected:
        _finish(1, "el cliente no conectó al servidor de protocolo")
        return
    network_session.rpc_id(1, "_rpc_join_request", PROTOCOL_VERSION + 1, {"name": "Smoke", "config": {}})
    var rejected := await _wait_until(func() -> bool:
        return not rejected_reason.is_empty()
    , 5.0)
    if not rejected or not rejected_reason.contains("incompatible") or str(network_session.get("role")) != "offline":
        _finish(1, "el protocolo incompatible no se rechazó correctamente")
        return
    _finish(0, "NETWORK PROTOCOL CLIENT OK: rechazo explícito de versión incompatible")

func _on_protocol_rejected(reason: String) -> void:
    rejected_reason = reason

func _on_peer_disconnected(_peer_id: int) -> void:
    peer_was_disconnected = true

func _run_validation_host() -> void:
    network_session.input_received.connect(_on_validation_input_received)
    network_session.join_requested.connect(_on_validation_join_requested)
    network_session.remote_peer_disconnected.connect(_on_validation_peer_disconnected)
    var error: int = int(network_session.call("host", test_port))
    if error != OK:
        _finish(1, "no se pudo abrir el host de validación: %s" % network_session.get("last_error"))
        return
    var disconnected := await _wait_until(func() -> bool:
        return validation_peer_disconnected
    , 8.0)
    if not disconnected:
        _finish(1, "el cliente de validación no se desconectó tras una solicitud inválida")
        return
    await create_timer(0.15).timeout
    if validation_join_count != 0:
        _finish(1, "el host emitió join_requested para una configuración inválida")
        return
    if validation_inputs.size() != 1:
        _finish(1, "el host aceptó un número inesperado de inputs: %d" % validation_inputs.size())
        return
    var received: Dictionary = validation_inputs[0]
    var payload: Dictionary = received.get("payload", {})
    if int(received.get("peer_id", -1)) <= 1 or int(payload.get("seq", -1)) != 42 or payload.size() != 8:
        _finish(1, "el host no conservó únicamente el input válido de ocho campos")
        return
    _finish(0, "NETWORK VALIDATION HOST OK: inputs inválidos ignorados y configuración inválida no emitida")

func _run_validation_client() -> void:
    network_session.protocol_rejected.connect(_on_validation_rejected)
    var error: int = int(network_session.call("join", "127.0.0.1", test_port))
    if error != OK:
        _finish(1, "no se pudo conectar para probar validación: %s" % network_session.get("last_error"))
        return
    var connected := await _wait_until(func() -> bool:
        return str(network_session.get("role")) == "client"
    , 5.0)
    if not connected:
        _finish(1, "el cliente de validación no conectó al servidor")
        return
    network_session.rpc_id(1, "_rpc_input", PROTOCOL_VERSION + 1, {"seq": 41})
    network_session.rpc_id(1, "_rpc_input", PROTOCOL_VERSION, {})
    network_session.rpc_id(1, "_rpc_input", PROTOCOL_VERSION, {"seq": -1})
    network_session.rpc_id(1, "_rpc_input", PROTOCOL_VERSION, {"seq": "7"})
    var oversized_payload := {"seq": 44}
    for field_index in range(8):
        oversized_payload["field_%d" % field_index] = field_index
    network_session.rpc_id(1, "_rpc_input", PROTOCOL_VERSION, oversized_payload)
    network_session.rpc_id(1, "_rpc_input", PROTOCOL_VERSION, {
        "seq": 42,
        "field_1": 1,
        "field_2": 2,
        "field_3": 3,
        "field_4": 4,
        "field_5": 5,
        "field_6": 6,
        "field_7": 7,
    })
    network_session.rpc_id(1, "_rpc_join_request", PROTOCOL_VERSION, {"name": "Smoke", "config": "not a dictionary"})
    var rejected := await _wait_until(func() -> bool:
        return not validation_rejection_reason.is_empty()
    , 5.0)
    if not rejected or not validation_rejection_reason.contains("no válida") or str(network_session.get("role")) != "offline":
        _finish(1, "la solicitud de entrada mal formada no se rechazó correctamente")
        return
    _finish(0, "NETWORK VALIDATION CLIENT OK: límites de input y rechazo de configuración inválida")

func _on_validation_input_received(peer_id: int, payload: Dictionary) -> void:
    validation_inputs.append({"peer_id": peer_id, "payload": payload.duplicate(true)})

func _on_validation_join_requested(_peer_id: int, _payload: Dictionary) -> void:
    validation_join_count += 1

func _on_validation_peer_disconnected(_peer_id: int) -> void:
    validation_peer_disconnected = true

func _on_validation_rejected(reason: String) -> void:
    validation_rejection_reason = reason

func _wait_until(predicate: Callable, timeout_seconds: float) -> bool:
    var deadline := Time.get_ticks_msec() + int(timeout_seconds * 1000.0)
    while Time.get_ticks_msec() < deadline:
        if bool(predicate.call()):
            return true
        await create_timer(0.05).timeout
    return bool(predicate.call())

func _finish(exit_code: int, message: String) -> void:
    print(message)
    if network_session != null:
        network_session.call("stop")
    if is_instance_valid(app):
        app.free()
    for audio_player in root.find_children("*", "AudioStreamPlayer", true, false):
        audio_player.stop()
        audio_player.stream = null
        audio_player.free()
    for audio_player in root.find_children("*", "AudioStreamPlayer3D", true, false):
        audio_player.stop()
        audio_player.stream = null
        audio_player.free()
    Sounds.cache.clear()
    call_deferred("_quit_after_cleanup", exit_code)

func _quit_after_cleanup(exit_code: int) -> void:
    await process_frame
    await process_frame
    await create_timer(0.1).timeout
    quit(exit_code)
