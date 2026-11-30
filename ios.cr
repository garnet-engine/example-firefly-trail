# iPhone entry point. Link engine/native/ios/host.m and text-system/native/system_font.c.
# `--smoke` replays arrow presses through App::Capture and checks the run.
require "garnet-engine/ios"
require "garnet-text-system"
require "./game"
require "./smoke"

alias Firefly = Garnet::Examples::FireflyTrail

world = Garnet::World.new(fixed_seconds: Firefly::Board::STEP, max_fixed_steps: 3)
world.add_plugins(
  Garnet::DefaultPlugins.new(
    project_dir: __DIR__,
    clear_color: Firefly::BACKGROUND,
    input_tick_mode: :frame,
  )
)
world.add_plugin(Firefly::Game.new(Garnet::Text::SystemFont.family, Garnet::Text::SystemFont.family(bold: true)))
world.add_plugin(Firefly::Smoke.new) if ARGV.includes?("--smoke")
world.run
