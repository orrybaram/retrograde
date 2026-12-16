extends GdUnitTestSuite

## The harvest meter stays up between cuts (no handing back to the prompt), lets go on the
## last cut, and keeps the prompt away while its PERFECT sparkle plays.

const G := HarvestTiming.Grade


## Stands in for a ScrapNode: the meter only asks it these four.
class FakeScrap extends Node:
	var timing: HarvestTiming = HarvestTiming.new()
	var engaged := true
	var spent := false

	func harvest_timing() -> HarvestTiming:
		return timing

	func is_harvesting() -> bool:
		return false

	func harvest_spent() -> bool:
		return spent

	func harvest_engaged() -> bool:
		return engaged


func _meter(scrap: FakeScrap) -> HarvestMeter:
	var meter: HarvestMeter = auto_free(HarvestMeter.new())
	meter._source = scrap
	return meter


func test_stays_up_between_cuts_while_the_scrap_can_be_cut() -> void:
	var scrap: FakeScrap = auto_free(FakeScrap.new())
	var meter := _meter(scrap)
	assert_bool(meter._active()).is_true()
	meter._on_harvest_hit(scrap, G.GOOD, [] as Array[String], false)
	scrap.timing = HarvestTiming.new()  # the fresh sweep for the next cut, nothing held yet
	assert_bool(meter._active()).is_true()


func test_goes_down_once_the_scrap_cannot_be_cut() -> void:
	var scrap: FakeScrap = auto_free(FakeScrap.new())
	var meter := _meter(scrap)
	scrap.engaged = false
	assert_bool(meter._active()).is_false()


func test_lets_go_on_the_last_cut() -> void:
	var scrap: FakeScrap = auto_free(FakeScrap.new())
	var meter := _meter(scrap)
	meter._on_harvest_hit(scrap, G.PERFECT, [] as Array[String], true)
	assert_bool(meter._active()).is_false()


func test_perfect_sparkle_starts_where_the_cut_was_let_go() -> void:
	var scrap: FakeScrap = auto_free(FakeScrap.new())
	var meter := _meter(scrap)
	scrap.timing.progress = 0.71
	meter._on_harvest_hit(scrap, G.PERFECT, [] as Array[String], true)
	assert_float(meter._flash_at).is_equal(0.71)
	assert_float(meter._flash_time).is_equal(HarvestMeter.FLASH_TIME)
	assert_int(meter._flash_grade).is_equal(G.PERFECT)


func test_every_perfect_throws_its_bits_differently() -> void:
	var scrap: FakeScrap = auto_free(FakeScrap.new())
	var meter := _meter(scrap)
	meter._on_harvest_hit(scrap, G.PERFECT, [] as Array[String], false)
	var first := meter._bits
	assert_int(first.size()).is_equal(HarvestMeter.SPARK_BITS)
	meter._on_harvest_hit(scrap, G.PERFECT, [] as Array[String], false)
	assert_bool(meter._bits == first).is_false()
