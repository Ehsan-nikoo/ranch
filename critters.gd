## Little animals wandering about inside a pen: hens pecking in the coop's run, sheep grazing in
## theirs. Each picks a spot inside `area` (the pen's own x/z), walks there, stands a while, and
## goes again; hens hop as they go and bob their heads down to peck, sheep swing their legs. The
## animals are the baked models in Beasts; kept as children of the building so they turn with it.
class_name Critters
extends Node3D

var area := Rect2(-2, -2, 4, 4)
var count := 6
var beast := "hen"         # Beasts id
var first := ""            # a different one for the first animal (the coop's rooster)
var walk := 0.8            # m/s
var hop := 0.0             # hens: the little bounce while walking
var legs := 0.0            # four-legged: how far the legs swing while walking (radians)
var _kids: Array = []      # {node, target, wait, t}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	for i in count:
		var mi := Beasts.make(first if i == 0 and first != "" else beast)
		mi.position = _spot()
		mi.rotation.y = _rng.randf() * TAU
		add_child(mi)
		_kids.append({node = mi, target = mi.position, wait = _rng.randf_range(0.0, 3.0), t = _rng.randf() * TAU})


func _spot() -> Vector3:
	return Vector3(_rng.randf_range(area.position.x, area.end.x), 0, _rng.randf_range(area.position.y, area.end.y))


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	for k in _kids:
		var n: MeshInstance3D = k.node
		k.t += delta
		if k.wait > 0.0:
			k.wait -= delta
			n.position.y = 0.0
			if hop > 0.0:  # pecking
				n.rotation.x = maxf(0.0, sin(k.t * 5.0)) * 0.3
			elif legs > 0.0 and k.get("walking", false):
				k.walking = false
				n.set_instance_shader_parameter("amp", 0.0)
			continue
		var d: Vector3 = k.target - n.position
		d.y = 0.0
		if d.length() < 0.1:
			k.wait = _rng.randf_range(1.5, 6.0)
			k.target = _spot()
			continue
		n.rotation.x = 0.0
		n.rotation.y = lerp_angle(n.rotation.y, atan2(d.x, d.z), minf(1.0, delta * 5.0))
		n.position += d.normalized() * minf(walk * delta, d.length())
		n.position.y = absf(sin(k.t * 12.0)) * hop
		if legs > 0.0:
			k.walking = true
			n.set_instance_shader_parameter("amp", legs)
			n.set_instance_shader_parameter("phase", k.t * walk * 9.0)


## A pen's area in the building's own x/z, as meters for animals that don't grow with the building.
static func scaled(r: Rect2, sc: Vector3) -> Rect2:
	return Rect2(r.position.x * sc.x, r.position.y * sc.z, r.size.x * sc.x, r.size.y * sc.z)
