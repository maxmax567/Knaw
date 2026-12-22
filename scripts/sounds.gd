extends RefCounted
## Reproductor de sonidos con cache: crea un player temporal por sonido
## y lo libera al terminar. Uso:
##   Sounds.play_2d(self, "assets/sounds/ui_click.wav")
##   Sounds.play_3d(self, "assets/sounds/shoot_rifle.wav", global_position)
## Las rutas relativas se resuelven desde res://.

static var cache: Dictionary = {}

static func stream_for(path: String) -> AudioStream:
    var full: String = path if path.begins_with("res://") else "res://" + path
    if cache.has(full):
        return cache[full] as AudioStream
    var stream: AudioStream = load(full) as AudioStream
    if stream == null:
        push_warning("Sonido no encontrado: " + full)
    cache[full] = stream
    return stream

static func play_2d(owner: Node, path: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
    if owner == null or not owner.is_inside_tree():
        return
    var stream: AudioStream = stream_for(path)
    if stream == null:
        return
    var player := AudioStreamPlayer.new()
    player.stream = stream
    player.volume_db = volume_db
    player.pitch_scale = pitch
    owner.get_tree().root.add_child(player)
    player.finished.connect(player.queue_free)
    player.play()

static func play_3d(owner: Node, path: String, pos: Vector3, volume_db: float = 0.0, pitch: float = 1.0, max_distance: float = 60.0) -> void:
    if owner == null or not owner.is_inside_tree():
        return
    var stream: AudioStream = stream_for(path)
    if stream == null:
        return
    var player := AudioStreamPlayer3D.new()
    player.stream = stream
    player.volume_db = volume_db
    player.pitch_scale = pitch
    player.max_distance = max_distance
    player.unit_size = 6.0
    owner.get_tree().root.add_child(player)
    player.global_position = pos
    player.finished.connect(player.queue_free)
    player.play()
