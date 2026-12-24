class_name TimeArcBoltPool
extends RefCounted
## Bolts generated and encoded ahead of time, so that an arc showing a new bolt 20 to 30 times
## a second only uploads two buffers instead of running the generator in GDScript.
##
## A pool holds [constant VARIANTS] bolts for a held arc and as many for a transferring one,
## all for an arc [member TimeArcBoltStyle.reference_metres] long. [TimeArc] picks one per
## re-seed and gives it a random roll around the arc's axis, which the ribbon shader applies
## together with the fit to the arc's real length; the eye never meets the same bolt twice.
## Bolt [code]i[/code] of a pool always has the seed [method seed_of], so pools are the same
## on every run. One pool per style is shared by every arc ([method for_style]).

## Bolts per charge level.
const VARIANTS: int = 16

static var _pools: Dictionary[TimeArcBoltStyle, TimeArcBoltPool] = {}
static var _default_style: TimeArcBoltStyle = null

## The style the bolts were generated with.
var style: TimeArcBoltStyle
## Most points any bolt of the pool has.
var max_points: int = 0

var _positions: Array[PackedByteArray] = []
var _attributes: Array[PackedByteArray] = []
var _point_counts: PackedInt32Array = PackedInt32Array()
var _branch_counts: PackedInt32Array = PackedInt32Array()


func _init(bolt_style: TimeArcBoltStyle) -> void:
	style = bolt_style
	var generator: TimeArcBoltGenerator = TimeArcBoltGenerator.new()
	var bolt: TimeArcBolt = TimeArcBolt.new()
	for index: int in VARIANTS * 2:
		var transfer: bool = index >= VARIANTS
		generator.generate(
			bolt,
			style,
			seed_of(transfer, index % VARIANTS),
			style.reference_metres,
			1.0 if transfer else 0.0
		)
		var positions: PackedByteArray = PackedByteArray()
		positions.resize(TimeArcRibbon.VERTEX_BUFFER_BYTES)
		var attributes: PackedByteArray = PackedByteArray()
		attributes.resize(TimeArcRibbon.ATTRIBUTE_BUFFER_BYTES)
		TimeArcRibbon.encode(bolt, positions, attributes)
		_positions.append(positions)
		_attributes.append(attributes)
		_point_counts.append(bolt.point_count)
		_branch_counts.append(bolt.count_kind(TimeArcBolt.Kind.BRANCH))
		max_points = maxi(max_points, bolt.point_count)


## Encoded vertex positions of bolt [param variant] (any integer; it wraps).
func positions_of(transfer: bool, variant: int) -> PackedByteArray:
	return _positions[_slot(transfer, variant)]


## Encoded vertex attributes of bolt [param variant] (any integer; it wraps).
func attributes_of(transfer: bool, variant: int) -> PackedByteArray:
	return _attributes[_slot(transfer, variant)]


## Points of bolt [param variant].
func point_count(transfer: bool, variant: int) -> int:
	return _point_counts[_slot(transfer, variant)]


## Branches of bolt [param variant].
func branch_count(transfer: bool, variant: int) -> int:
	return _branch_counts[_slot(transfer, variant)]


## The pool of [param bolt_style], built on first use (about 16 ms) and then shared. Null
## stands for [method default_style].
static func for_style(bolt_style: TimeArcBoltStyle) -> TimeArcBoltPool:
	var key: TimeArcBoltStyle = bolt_style if bolt_style != null else default_style()
	var pool: TimeArcBoltPool = _pools.get(key)
	if pool == null:
		pool = TimeArcBoltPool.new(key)
		_pools[key] = pool
	return pool


## The style of an arc that sets none.
static func default_style() -> TimeArcBoltStyle:
	if _default_style == null:
		_default_style = TimeArcBoltStyle.new()
	return _default_style


## Seed of bolt [param variant] of a pool.
static func seed_of(transfer: bool, variant: int) -> int:
	return 0x7A3C0000 + (0x1000 if transfer else 0) + posmod(variant, VARIANTS)


static func _slot(transfer: bool, variant: int) -> int:
	return posmod(variant, VARIANTS) + (VARIANTS if transfer else 0)
