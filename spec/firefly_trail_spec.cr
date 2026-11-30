require "spec"
require "garnet-engine"
require "garnet-engine/default_plugins"
require "garnet-text-harfbuzz"
require "harfbuzz/testing"
require "../game"
require "../smoke"

alias FireflyGame = Garnet::Examples::FireflyTrail

def firefly_world(tape : Garnet::Input::Tape?, frames : Int32) : {Garnet::World, FireflyGame::Game, Garnet::App::Rendering}
  world = Garnet::World.new(fixed_seconds: FireflyGame::Board::STEP, max_fixed_steps: 3)
  world.add_resource(Garnet::Scene::Screen.new(430, 932, 1))
  world.add_plugins(Garnet::DefaultPlugins.headless(
    project_dir: File.expand_path("..", __DIR__),
    input_tick_mode: :frame,
  ))
  rendering = world.add_plugin(Garnet::App::Rendering.new)
  font = Garnet::Text::HarfBuzzFont.load(Garnet::Content::FileSource.new(HarfBuzz::Testing::SANS))
  game = world.add_plugin(FireflyGame::Game.new(Garnet::Text::FontFamily.new([font.as(Garnet::Text::Font)]), random: Random::PCG32.new(7)))
  world.add_plugin(Garnet::App::Capture.new(frames: frames, tape: tape)) if tape
  # HeadlessDriver ignores App::Capture's fixed delta, so pass the step.
  world.driver = Garnet::HeadlessDriver.new(frames: frames + 10, seconds: FireflyGame::Board::STEP)
  {world, game, rendering}
end

describe FireflyGame::Board do
  it "accepts one perpendicular swipe before each tick" do
    board = FireflyGame::Board.new
    board.steer(:left).should be_false
    board.steer(:up).should be_true
    board.steer(:left).should be_false
    start = board.head
    board.step
    board.head.should eq(FireflyGame::Cell.new(start.x, start.y - 1))
    board.steer(:down).should be_false
    board.steer(:right).should be_true
  end

  it "collects a light, grows the trail and ends the run on collision" do
    board = FireflyGame::Board.new
    length = board.trail.size
    2.times { board.step }
    board.score.should eq(1)
    board.trail.size.should eq(length + 1)
    board.trail.includes?(board.light).should be_false
    FireflyGame::Board::WIDTH.times { board.step }
    board.over?.should be_true
    final = board.head
    board.step
    board.head.should eq(final)
    board.restart
    board.over?.should be_false
    board.score.should eq(0)
  end
end

describe FireflyGame::Game do
  it "waits for a turn, plays on fixed ticks, mirrors the trail as entities and restarts from the UI" do
    # Frames 13 and 14 tap Restart, laid out at (332, 18) 80×46 on a 430×932 screen.
    tape = Garnet::Input::Tape.build do |script|
      script.wait(3).tap(Garnet::Input::Key::Right).wait(2).tap(Garnet::Input::Key::Up).wait(3).wait(2)
      script.touch(9, :begin, 372, 41).wait.touch(9, :end, 372, 41).wait
    end
    world, _, rendering = firefly_world(tape, 16)
    states = [] of FireflyGame::Phase
    scores = [] of Int32
    segments = [] of Int32
    world.schedule.add(:render, name: "spec.sample") do |w, _|
      states << w.state(FireflyGame::Phase).current
      scores << w.resource(FireflyGame::Board).score
      segments << w.count(FireflyGame::Segment)
    end
    world.run

    states[0..3].all?(&.ready?).should be_true
    states[5].playing?.should be_true
    scores.max.should eq(1)
    segments.max.should eq(4)
    states.last.ready?.should be_true
    scores.last.should eq(0)
    segments.last.should eq(3)
    rendering.last_frame.not_nil!.drawing.size.should be > 1
  end

  it "turns on swipes that begin on the board" do
    tape = Garnet::Input::Tape.build do |script|
      script.wait.touch(1, :begin, 200, 500).wait.touch(1, :move, 202, 440).wait.touch(1, :end, 202, 440).wait
    end
    world, _, _ = firefly_world(tape, 6)
    world.run
    board = world.resource(FireflyGame::Board)
    board.direction.up?.should be_true
    board.head.y.should be < 11
  end

  it "passes the iOS smoke script" do
    world, _, _ = firefly_world(nil, 8)
    world.add_plugin(FireflyGame::Smoke.new)
    world.run # raises unless the script passes
  end
end
