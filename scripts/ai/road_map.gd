class_name RoadMap
extends RefCounted

const SAMPLE_M: float = 2.0
const TURN_SAMPLE_M: float = 1.5

const LINK_REACH_M: float = 1.2
const LINK_ALIGN: float = 0.5

const STRAIGHT_RAD: float = 0.7
const U_TURN_RAD: float = 2.6

const CONFLICT_M: float = 2.6

const LATERAL_MPS2: float = 3.2
const BEND_SPAN_M: float = 5.0

const THROUGH_DOT: float = -0.85

const FAST_MPS: float = 22.0
const MAIN_MPS: float = 16.0
const STREET_MPS: float = 12.5
const ONE_WAY_MPS: float = 9.0
const LOOSE_MPS: float = 8.0
const RIGHT_TURN_MPS: float = 6.5
const LEFT_TURN_MPS: float = 8.5

enum Turn { LEFT = -1, STRAIGHT = 0, RIGHT = 1 }


class Lane extends RefCounted:
	var id: int = 0
	var points: PackedVector3Array = PackedVector3Array()
	var run: PackedFloat32Array = PackedFloat32Array()
	var safe: PackedFloat32Array = PackedFloat32Array()
	var curve: PackedFloat32Array = PackedFloat32Array()
	var length: float = 0.0
	var limit: float = 12.0
	var width: float = 3.5

	var next: Array[Lane] = []

	var left: Lane = null
	var right: Lane = null
	var two_way: bool = false
	var loose: bool = false

	var junction: Junction = null
	var from_edge: int = 0
	var exit: Lane = null
	var turn: int = 0
	var rank: int = 0

	var from_point: int = 0
	var to_point: int = 0


	func finish() -> void:
		run.resize(points.size())
		var total: float = 0.0

		for i in range(points.size()):
			if i > 0:
				total += points[i - 1].distance_to(points[i])
			run[i] = total

		length = total


	func segment_at(s: float) -> int:
		return clampi(run.bsearch(s) - 1, 0, points.size() - 2)


	func point_at(s: float) -> Vector3:
		var i: int = segment_at(s)
		var span: float = run[i + 1] - run[i]
		var share: float = clampf((s - run[i]) / span, 0.0, 1.0) if span > 0.0001 else 0.0

		return points[i].lerp(points[i + 1], share)


	func direction_at(s: float) -> Vector3:
		var i: int = segment_at(s)

		return (points[i + 1] - points[i]).normalized()


	func safe_at(s: float) -> float:
		return safe[segment_at(s)]


	func speed_at(s: float, of_limit: float, of_bends: float) -> float:
		return minf(limit * of_limit, curve[segment_at(s)] * of_bends)


	func project(at: Vector3, near_s: float, reach_m: float) -> float:
		var best: float = INF
		var found: float = near_s

		var i: int = segment_at(near_s - 2.0)
		while i < points.size() - 1 and run[i] <= near_s + reach_m:
			var from: Vector3 = points[i]
			var step: Vector3 = points[i + 1] - from
			var size: float = step.length_squared()
			var share: float = clampf((at - from).dot(step) / size, 0.0, 1.0) if size > 0.0001 else 0.0
			var gap: float = at.distance_squared_to(from + step * share)

			if gap < best:
				best = gap
				found = run[i] + (run[i + 1] - run[i]) * share

			i += 1

		return found


class Junction extends RefCounted:
	var position: Vector3
	var connectors: Array[Lane] = []

	var _conflicts: Dictionary = { }


	func conflicts(a: Lane, b: Lane) -> bool:
		if a == b:
			return false

		if a.exit == b.exit:
			return true

		if a.from_edge == b.from_edge:
			return false

		var key: int = mini(a.id, b.id) * 100000 + maxi(a.id, b.id)
		if not _conflicts.has(key):
			_conflicts[key] = _cross(a, b)

		return _conflicts[key]


	func _cross(a: Lane, b: Lane) -> bool:
		var reach: float = CONFLICT_M * CONFLICT_M

		for p in a.points:
			for q in b.points:
				var x: float = p.x - q.x
				var z: float = p.z - q.z
				if x * x + z * z < reach and absf(p.y - q.y) < 2.0:
					return true

		return false


var lanes: Array[Lane] = []
var roads: Array[Lane] = []
var junctions: Array[Junction] = []


static func build(manager: Node, with_loose_roads: bool) -> RoadMap:
	var map := RoadMap.new()
	var points: Array[Node3D] = []
	var crossings: Array[Node3D] = []
	var loose: Dictionary = { }

	for container in manager.get_children():
		var group: String = String(container.get("collider_group_name"))
		var soft: bool = group.begins_with("surface_") and group != "surface_asphalt" \
				and group != "surface_concrete"
		if soft and not with_loose_roads:
			continue

		for child in container.get_children():
			if child is RoadPoint:
				points.append(child)
				loose[child.get_instance_id()] = soft
			elif child.has_method("is_road_intersection"):
				crossings.append(child)

	var done: Dictionary = { }

	for point in points:
		for side in [1, -1]:
			var path: NodePath = point.next_pt_init if side == 1 else point.prior_pt_init
			var other := point.get_node_or_null(path) as RoadPoint
			if other == null:
				continue

			var key: String = "%d:%d" % [
				mini(point.get_instance_id(), other.get_instance_id()),
				maxi(point.get_instance_id(), other.get_instance_id()),
			]
			if done.has(key):
				continue
			done[key] = true

			var other_side: int = 1 if other.get_node_or_null(other.next_pt_init) == point else -1
			map._add_segment(point, side, other, other_side, loose[point.get_instance_id()])

	map._link_roads()

	for crossing in crossings:
		map._add_junction(crossing)

	return map


func release() -> void:
	for lane in lanes:
		lane.next.clear()
		lane.junction = null
		lane.exit = null
		lane.left = null
		lane.right = null

	for junction in junctions:
		junction.connectors.clear()

	lanes.clear()
	roads.clear()
	junctions.clear()


func nearest_road(at: Vector3, heading: Vector3 = Vector3.ZERO) -> Array:
	var best: float = INF
	var found: Lane = null
	var found_s: float = 0.0

	for lane in roads:
		for i in range(lane.points.size()):
			var gap: float = lane.points[i].distance_squared_to(at)
			if gap < best:
				if heading != Vector3.ZERO and lane.direction_at(lane.run[i]).dot(heading) < 0.0:
					continue

				best = gap
				found = lane
				found_s = lane.run[i]

	return [found, found_s, sqrt(best)]


func _new_lane() -> Lane:
	var lane := Lane.new()
	lane.id = lanes.size()
	lanes.append(lane)

	return lane


static func _lanes_at(point: Node3D, side: int, arriving: bool) -> Array:
	var along: Array = []
	var against: Array = []

	var count: int = point.traffic_dir.size()
	var width: float = point.lane_width
	var flip: int = side if not arriving else -side

	for i in range(count):
		var kind: int = point.traffic_dir[i]
		if kind != 1 and kind != 2:
			continue

		var x: float = (count * 0.5 - (i + 0.5)) * width
		var offset: float = -x * flip
		var way: int = flip if kind == 1 else -flip

		if way > 0:
			along.append(offset)
		else:
			against.append(offset)

	along.sort()
	against.sort()
	against.reverse()

	return [along, against]


func _add_segment(a: Node3D, a_side: int, b: Node3D, b_side: int, loose: bool) -> void:
	var from: Vector3 = a.global_position
	var to: Vector3 = b.global_position

	var out: Vector3 = a.global_basis.z * (a.next_mag if a_side == 1 else -a.prior_mag)
	var back: Vector3 = b.global_basis.z * (b.next_mag if b_side == 1 else -b.prior_mag)

	var first: Vector3 = from + out
	var second: Vector3 = to + back

	var start: Array = _lanes_at(a, a_side, false)
	var finish: Array = _lanes_at(b, b_side, true)

	var steps: int = maxi(ceili(from.distance_to(to) / SAMPLE_M), 2)
	var wide: int = maxi(a.traffic_dir.size(), b.traffic_dir.size())
	var width: float = maxf(a.lane_width, b.lane_width)
	var both: bool = not (start[0] as Array).is_empty() and not (start[1] as Array).is_empty()

	var limit: float = STREET_MPS
	if loose:
		limit = LOOSE_MPS
	elif not both and wide == 1:
		limit = ONE_WAY_MPS
	elif wide >= 4 and width >= 3.6:
		limit = FAST_MPS
	elif wide >= 4 or width >= 3.6:
		limit = MAIN_MPS

	for way in range(2):
		var here: Array = start[way]
		var there: Array = finish[way]
		if here.is_empty() or there.is_empty():
			continue

		var inner: Lane = null

		for k in range(maxi(here.size(), there.size())):
			var begin: float = here[mini(k, here.size() - 1)]
			var end: float = there[mini(k, there.size() - 1)]
			var lane: Lane = _new_lane()
			lane.limit = limit
			lane.width = minf(a.lane_width, b.lane_width)
			lane.two_way = both
			lane.loose = loose

			if inner != null:
				lane.left = inner
				inner.right = lane
			inner = lane

			for i in range(steps + 1):
				var t: float = float(i) / steps
				var middle: Vector3 = from.bezier_interpolate(first, second, to, t)
				var ahead: Vector3 = from.bezier_derivative(
					first,
					second,
					to,
					clampf(t, 0.001, 0.999),
				)
				var right: Vector3 = ahead.cross(Vector3.UP).normalized()

				lane.points.append(middle + right * lerpf(begin, end, smoothstep(0.0, 1.0, t)))

			if way == 0:
				lane.from_point = a.get_instance_id()
				lane.to_point = b.get_instance_id()
			else:
				lane.points.reverse()
				lane.from_point = b.get_instance_id()
				lane.to_point = a.get_instance_id()

			lane.finish()
			_rate(lane)
			roads.append(lane)


func _rate(lane: Lane) -> void:
	lane.safe.resize(lane.points.size())
	lane.curve.resize(lane.points.size())

	for i in range(lane.points.size()):
		var s: float = lane.run[i]
		var low: float = maxf(s - BEND_SPAN_M, 0.0)
		var high: float = minf(s + BEND_SPAN_M, lane.length)
		var bending: float = INF

		if high - low > 1.0:
			var before: Vector3 = lane.direction_at(low + 0.01)
			var after: Vector3 = lane.direction_at(high - 0.01)
			var bend: float = absf(
				Vector2(before.x, before.z).angle_to(Vector2(after.x, after.z))
			) / (high - low)

			if bend > 0.001:
				bending = sqrt(LATERAL_MPS2 / bend)

		lane.curve[i] = bending
		lane.safe[i] = minf(lane.limit, bending)


func _link_roads() -> void:
	var starts: Dictionary = { }

	for lane in roads:
		if not starts.has(lane.from_point):
			starts[lane.from_point] = []
		starts[lane.from_point].append(lane)

	for lane in roads:
		var end: Vector3 = lane.points[-1]
		var heading: Vector3 = lane.direction_at(lane.length)

		for other: Lane in starts.get(lane.to_point, []):
			if (
				other.points[0].distance_to(end) < LINK_REACH_M
				and other.direction_at(0.0).dot(heading) > LINK_ALIGN
			):
				lane.next.append(other)


func _add_junction(crossing: Node3D) -> void:
	var junction := Junction.new()
	junction.position = crossing.global_position

	var edges: Array = crossing.edge_points
	var entering: Array = []
	var leaving: Array = []

	for edge: Node3D in edges:
		var id: int = edge.get_instance_id()
		var into: Array[Lane] = []
		var out: Array[Lane] = []

		for lane in roads:
			if lane.to_point == id:
				into.append(lane)
			elif lane.from_point == id:
				out.append(lane)

		_sort_from_middle(into, edge.global_position, true)
		_sort_from_middle(out, edge.global_position, false)
		entering.append(into)
		leaving.append(out)

	var ranks: Array[int] = _rank_edges(edges, entering, leaving, junction.position)

	for i in range(edges.size()):
		var into: Array = entering[i]

		for k in range(into.size()):
			var lane: Lane = into[k]
			var heading: Vector3 = lane.direction_at(lane.length)
			var spare: Array = []

			for j in range(edges.size()):
				if i == j or (leaving[j] as Array).is_empty():
					continue

				var out: Array = leaving[j]
				var away: Vector3 = (out[0] as Lane).direction_at(0.0)
				var angle: float = Vector2(away.x, away.z).angle_to(Vector2(heading.x, heading.z))
				if absf(angle) > U_TURN_RAD:
					continue

				var turn: int = Turn.STRAIGHT
				if absf(angle) >= STRAIGHT_RAD:
					turn = Turn.LEFT if angle > 0.0 else Turn.RIGHT

				var target: Lane = out[mini(k, out.size() - 1)]
				if turn == Turn.RIGHT:
					target = out[-1]
				elif turn == Turn.LEFT:
					target = out[0]

				spare.append([absf(angle), target, i, turn, ranks[i]])

				if (turn == Turn.RIGHT and k != into.size() - 1) or (turn == Turn.LEFT and k != 0):
					continue

				_connect(junction, lane, target, i, turn, ranks[i])

			if lane.next.is_empty() and not spare.is_empty():
				spare.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
				_connect(junction, lane, spare[0][1], spare[0][2], spare[0][3], spare[0][4])

	junctions.append(junction)


func _connect(junction: Junction, from: Lane, to: Lane, edge: int, turn: int, rank: int) -> void:
	var start: Vector3 = from.points[-1]
	var end: Vector3 = to.points[0]
	var out: Vector3 = from.direction_at(from.length)
	var into: Vector3 = to.direction_at(0.0)

	var chord: float = start.distance_to(end)
	var angle: float = out.angle_to(into)
	var handle: float = chord / 3.0
	if angle > 0.05:
		handle = chord * (4.0 / 3.0) * tan(angle / 4.0) / (2.0 * sin(angle / 2.0))

	var lane: Lane = _new_lane()
	lane.junction = junction
	lane.from_edge = edge
	lane.exit = to
	lane.turn = turn
	lane.rank = rank * 2 + (0 if turn == Turn.LEFT else 1)

	lane.limit = minf(from.limit, to.limit)
	lane.width = minf(from.width, to.width)
	if turn == Turn.RIGHT:
		lane.limit = minf(lane.limit, RIGHT_TURN_MPS)
	elif turn == Turn.LEFT:
		lane.limit = minf(lane.limit, LEFT_TURN_MPS)

	var steps: int = maxi(ceili(chord / TURN_SAMPLE_M), 3)
	for i in range(steps + 1):
		lane.points.append(
			start.bezier_interpolate(
				start + out * handle,
				end - into * handle,
				end,
				float(i) / steps,
			)
		)

	lane.finish()
	_rate(lane)
	lane.next.append(to)
	from.next.append(lane)
	junction.connectors.append(lane)


static func _sort_from_middle(list: Array[Lane], at: Vector3, arriving: bool) -> void:
	list.sort_custom(
		func(a: Lane, b: Lane) -> bool:
			var heading: Vector3 = a.direction_at(a.length if arriving else 0.0)
			var right: Vector3 = heading.cross(Vector3.UP)
			var first: Vector3 = a.points[-1] if arriving else a.points[0]
			var second: Vector3 = b.points[-1] if arriving else b.points[0]

			return (first - at).dot(right) < (second - at).dot(right)
	)


static func _rank_edges(edges: Array, entering: Array, leaving: Array, middle: Vector3) -> Array[int]:
	var ranks: Array[int] = []
	ranks.resize(edges.size())
	ranks.fill(0)

	var one_way: Array[int] = []
	for i in range(edges.size()):
		if (entering[i] as Array).is_empty() != (leaving[i] as Array).is_empty():
			one_way.append(i)

	if one_way.size() >= 2 and one_way.size() < edges.size():
		for i in one_way:
			ranks[i] = 2

		return ranks

	var pairs: Array = []
	for i in range(edges.size()):
		for j in range(i + 1, edges.size()):
			var a: Vector3 = ((edges[i] as Node3D).global_position - middle).normalized()
			var b: Vector3 = ((edges[j] as Node3D).global_position - middle).normalized()
			if a.dot(b) < THROUGH_DOT:
				var size: float = (
					edges[i].traffic_dir.size() * edges[i].lane_width
					+ edges[j].traffic_dir.size() * edges[j].lane_width
				)
				pairs.append([size, i, j])

	if pairs.is_empty():
		return ranks

	pairs.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	if pairs.size() > 1 and pairs[0][0] - pairs[1][0] < 0.5:
		return ranks

	ranks[pairs[0][1]] = 1
	ranks[pairs[0][2]] = 1

	return ranks
