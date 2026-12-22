extends Node
## Capa de transporte para partidas LAN/direct-IP. El host es el servidor ENet.

signal session_state_changed(state: String, message: String)
signal remote_peer_connected(peer_id: int)
signal remote_peer_disconnected(peer_id: int)
signal client_connected
signal client_connection_failed
signal server_disconnected
signal protocol_rejected(reason: String)
signal join_requested(peer_id: int, payload: Dictionary)
signal input_received(peer_id: int, payload: Dictionary)
signal snapshot_received(snapshot: Dictionary)

const DEFAULT_PORT := 24567
const MAX_PLAYERS := 4
const PROTOCOL_VERSION := 2
const MAX_INPUT_FIELDS := 8
const MAX_SNAPSHOT_FIELDS := 8

var role := "offline"
var current_port := DEFAULT_PORT
var last_error := ""
var _peer: ENetMultiplayerPeer

func _ready() -> void:
    if not multiplayer.peer_connected.is_connected(_on_peer_connected):
        multiplayer.peer_connected.connect(_on_peer_connected)
    if not multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
        multiplayer.peer_disconnected.connect(_on_peer_disconnected)
    if not multiplayer.connected_to_server.is_connected(_on_connected_to_server):
        multiplayer.connected_to_server.connect(_on_connected_to_server)
    if not multiplayer.connection_failed.is_connected(_on_connection_failed):
        multiplayer.connection_failed.connect(_on_connection_failed)
    if not multiplayer.server_disconnected.is_connected(_on_server_disconnected):
        multiplayer.server_disconnected.connect(_on_server_disconnected)

func is_active() -> bool:
    return role != "offline"

func is_server() -> bool:
    return multiplayer.is_server() and (role == "host")

func is_client() -> bool:
    return role == "client" or role == "connecting"

func host(port: int = DEFAULT_PORT) -> int:
    stop()
    var new_peer := ENetMultiplayerPeer.new()
    var error := new_peer.create_server(port, MAX_PLAYERS - 1)
    if error != OK:
        last_error = error_string(error)
        session_state_changed.emit("offline", "No se pudo abrir el puerto %d: %s" % [port, last_error])
        return error
    _peer = new_peer
    multiplayer.multiplayer_peer = _peer
    role = "host"
    current_port = port
    last_error = ""
    session_state_changed.emit("host", "Anfitrión listo · puerto %d · máximo %d jugadores" % [port, MAX_PLAYERS])
    return OK

func join(address: String, port: int = DEFAULT_PORT) -> int:
    stop()
    var clean_address := address.strip_edges()
    if clean_address.is_empty():
        last_error = "Escribe la IP del anfitrión."
        session_state_changed.emit("offline", last_error)
        return ERR_INVALID_PARAMETER
    var new_peer := ENetMultiplayerPeer.new()
    var error := new_peer.create_client(clean_address, port)
    if error != OK:
        last_error = error_string(error)
        session_state_changed.emit("offline", "No se pudo conectar: %s" % last_error)
        return error
    _peer = new_peer
    multiplayer.multiplayer_peer = _peer
    role = "connecting"
    current_port = port
    last_error = ""
    session_state_changed.emit("connecting", "Conectando con %s:%d…" % [clean_address, port])
    return OK

func stop() -> void:
    if _peer != null:
        _peer.close()
    multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
    _peer = null
    role = "offline"
    current_port = DEFAULT_PORT
    last_error = ""
    session_state_changed.emit("offline", "Sin conexión")

func request_join(payload: Dictionary) -> void:
    if role != "client":
        return
    rpc_id(1, "_rpc_join_request", PROTOCOL_VERSION, payload)

func send_input(payload: Dictionary) -> void:
    if role == "host":
        input_received.emit(multiplayer.get_unique_id(), payload)
    elif role == "client":
        rpc_id(1, "_rpc_input", PROTOCOL_VERSION, payload)

func send_snapshot(snapshot: Dictionary) -> void:
    if not is_server():
        return
    rpc("_rpc_snapshot", PROTOCOL_VERSION, snapshot)

@rpc("any_peer", "call_remote", "reliable")
func _rpc_join_request(protocol_version: int, payload: Dictionary) -> void:
    if not is_server():
        return
    var sender_id := multiplayer.get_remote_sender_id()
    if sender_id <= 1:
        return
    if protocol_version != PROTOCOL_VERSION:
        var reason := "Versión de protocolo incompatible; actualiza el juego y vuelve a conectar."
        session_state_changed.emit("host", "Peer %d usa una versión de protocolo incompatible." % sender_id)
        rpc_id(sender_id, "_rpc_join_rejected", reason)
        return
    if payload.size() > 4 or not payload.get("config", {}) is Dictionary:
        rpc_id(sender_id, "_rpc_join_rejected", "Solicitud de entrada no válida.")
        return
    join_requested.emit(sender_id, payload)

@rpc("any_peer", "call_remote", "reliable")
func _rpc_input(protocol_version: int, payload: Dictionary) -> void:
    if not is_server() or protocol_version != PROTOCOL_VERSION:
        return
    var sender_id := multiplayer.get_remote_sender_id()
    if sender_id <= 1 or payload.size() > MAX_INPUT_FIELDS:
        return
    if not payload.has("seq") or typeof(payload.get("seq")) != TYPE_INT or int(payload.get("seq")) < 0:
        return
    input_received.emit(sender_id, payload)

@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_snapshot(protocol_version: int, snapshot: Dictionary) -> void:
    if not is_client() or role != "client" or protocol_version != PROTOCOL_VERSION:
        return
    if snapshot.size() > MAX_SNAPSHOT_FIELDS:
        return
    snapshot_received.emit(snapshot)

@rpc("authority", "call_remote", "reliable")
func _rpc_join_rejected(reason: String) -> void:
    if role != "client" and role != "connecting":
        return
    last_error = reason.left(200)
    session_state_changed.emit("offline", last_error)
    protocol_rejected.emit(last_error)
    _clear_peer()

func _on_peer_connected(peer_id: int) -> void:
    remote_peer_connected.emit(peer_id)

func _on_peer_disconnected(peer_id: int) -> void:
    remote_peer_disconnected.emit(peer_id)

func _on_connected_to_server() -> void:
    role = "client"
    session_state_changed.emit("client", "Conectado al anfitrión")
    client_connected.emit()

func _on_connection_failed() -> void:
    last_error = "No se pudo establecer conexión con el anfitrión."
    session_state_changed.emit("offline", last_error)
    client_connection_failed.emit()
    _clear_peer()

func _on_server_disconnected() -> void:
    last_error = "Se perdió la conexión con el anfitrión."
    session_state_changed.emit("offline", last_error)
    server_disconnected.emit()
    _clear_peer()

func _clear_peer() -> void:
    if _peer != null:
        _peer.close()
    _peer = null
    role = "offline"
    multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
