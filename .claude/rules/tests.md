---
paths:
  - "test/**"
---

# Unit tests

- A suite is `test/<Name>Test.gd`, `extends GdUnitTestSuite`, with `func test_*()`. Wrap nodes
  in `auto_free()`.
- Keep file IO out of code a test reaches. The game save in a test run is the run's own
  (`Pilots.save_file`, set by the Playtest autoload), never the player's, but every suite shares
  it: a suite that saves points `Pilots.save_file` at a file of its own and puts it back.
- A bare `GameState.new()` keeps its Progress ledger in memory; to test the file itself use
  `Progress.new(Progress.FileStore.new(path))`. `Session.resume` and `Save.load_into` take a
  `SaveSnapshot.read(path)`.
- Log tabs take `handle_action(&"menu_down")` and the like, not key events.
- A test that instances `SpaceStation.tscn` leaves Freight behind: end it with
  `Freight.clear_all(get_tree())`.
