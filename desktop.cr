# Desktop build of Firefly Trail, for development and screenshots: arrow keys
# or WASD steer, and the regular capture variables apply.
require "garnet-engine/desktop"
require "garnet-text-system"
require "./game"
require "./smoke"

alias Firefly = Garnet::Examples::FireflyTrail

smoke = ARGV.includes?("--smoke")
family = Garnet::Text.system_family

world = Garnet::World.new(fixed_seconds: Firefly::Board::STEP, max_fixed_steps: 3)
world.add_plugins(
  Garnet::DefaultPlugins.new(
    project_dir: __DIR__,
    title: "Firefly Trail",
    width: 430,
    height: 932,
    clear_color: Firefly::BACKGROUND,
    capture_from_env: !smoke,
    input_tick_mode: :frame,
  )
)
world.add_plugin(Firefly::Game.new(family, Garnet::Text.system_family(bold: true)))
world.add_plugin(Firefly::Smoke.new) if smoke
world.run
