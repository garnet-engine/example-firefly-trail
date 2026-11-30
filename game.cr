require "garnet-engine"
require "garnet-ui/plugin"
require "./board"

module Garnet::Examples::FireflyTrail
  include Garnet::Prelude

  DARK       = Color.new(0.008, 0.018, 0.027, 1)
  TRAIL      = Color.new(0.115, 0.55, 0.35, 1)
  HEAD       = Color.new(0.38, 0.92, 0.55, 1)
  GLOW       = Color.new(0.97, 0.55, 0.09, 1)
  # The HUD colours are the original UIKit (sRGB) values.
  BACKGROUND = Color.srgb(0.085, 0.14, 0.18)
  TEXT       = Color.srgb(0.82, 0.96, 0.90)
  HINT       = Color.srgb(0.62, 0.77, 0.75)
  BUTTON     = Color.srgb(0.66, 0.96, 0.79)
  BUTTON_BG  = Color.srgb(0.07, 0.22, 0.32)
  WHITE      = TextureRegion.new(Drawing.white)
  # Minimum swipe length in logical units.
  SWIPE = 24_f32

  enum Phase
    Ready
    Playing
    Over
  end

  # Ask the board to turn; emitted by swipes and the menu actions.
  record Steer, direction : Direction
  # Emit to set up a new run.
  record Restart

  # Marks the entities that show the board's state.
  struct Segment < Component
    getter index : Int32

    def initialize(@index)
    end
  end

  struct LightMarker < Component
  end

  struct BoardRoot < Component
  end

  struct StatusLabel < Component
  end

  class SwipeState
    getter active = {} of UInt64 => Tuple(Float32, Float32)
  end

  class BoardViewState
    property revision : UInt64 = 0_u64
  end

  # Pure ECS game plugin: rules in the `Board` resource, one entity per trail
  # segment, a camera fitted to the board area of the HUD, and swipe/arrow steering.
  class Game
    include Plugin

    def initialize(@family : Garnet::Text::FontFamily, @bold : Garnet::Text::FontFamily = family,
                   @random : Random = Random::PCG32.new)
    end

    def build(world : World) : Nil
      world.add_resource(Board.new(@random))
      world.resource(SwipeState) { SwipeState.new }
      world.resource(BoardViewState) { BoardViewState.new }
      world.add_state(Phase::Ready)

      camera = build_board(world)
      hud_root, stage = build_hud
      # Arrow keys and the D-pad steer, so they never move UI focus.
      world.add_plugin(UI::Plugin.new(hud_root, navigation: :none))
      world.adopt(hud_root)
      # The camera's viewport follows the stage panel's laid-out bounds.
      stage << UI::Bounds.new
      camera << Scene::Components::ViewportAnchor.new(stage)

      world.schedule.add(:update, name: "firefly.swipe") { |w, _| swipe(w) }
      world.schedule.add(:update, 10, name: "firefly.steer") { |w, _| steer(w) }
      world.schedule.add(:update, 20, name: "firefly.restart") { |w, _| restart(w) unless w.events(Restart).empty? }
      world.schedule.add(:fixed_update, name: "firefly.step", in_state: Phase::Playing) do |w, _|
        board = w.resource(Board)
        board.step
        w.state(Phase).set(Phase::Over) if board.over?
      end
      world.schedule.add(:post_update, Scene::TRANSFORM_ORDER - 50, name: "firefly.view") { |w, _| show(w) }
    end

    # Swipes on the board (touches the UI did not claim) become `Steer` events.
    private def swipe(world : World) : Nil
      swipes = world.resource(SwipeState).active
      world.events(Input::TouchEvent) do |touch|
        case touch.phase
        in .begin? then swipes[touch.id] = {touch.x, touch.y}
        in .move?, .end?
          start = swipes[touch.id]? || next
          dx, dy = touch.x - start[0], touch.y - start[1]
          if {dx.abs, dy.abs}.max >= SWIPE
            direction = dx.abs > dy.abs ? (dx > 0 ? Direction::Right : Direction::Left) : (dy > 0 ? Direction::Down : Direction::Up)
            world.emit(Steer.new(direction))
            swipes.delete(touch.id)
          end
          swipes.delete(touch.id) if touch.phase.end?
        in .cancel? then swipes.delete(touch.id)
        end
      end
    end

    # The first accepted (or same-direction) turn starts the run.
    private def steer(world : World) : Nil
      actions = world.resource(Actions)
      {Direction::Up => :menu_up, Direction::Right => :menu_right, Direction::Down => :menu_down, Direction::Left => :menu_left}.each do |direction, action|
        world.emit(Steer.new(direction)) if actions.pressed?(action)
      end
      board = world.resource(Board)
      phase = world.state(Phase)
      world.events(Steer) do |steer|
        accepted = board.steer(steer.direction)
        if phase.current.ready? && (accepted || steer.direction == board.direction)
          phase.set(Phase::Playing)
        end
      end
    end

    private def restart(world : World) : Nil
      world.resource(Board).restart
      world.state(Phase).set(Phase::Ready)
    end

    # Mirrors the board into the scene and the HUD when it changes.
    private def show(world : World) : Nil
      board = world.resource(Board)
      view_state = world.resource(BoardViewState)
      return if board.revision == view_state.revision
      view_state.revision = board.revision

      if light = board.light
        world.query(Mut(Transform), Mut(Scene::Components::Visibility), has: {LightMarker}) do |_, transform, visibility|
          transform.set(x: light.x + 0.5, y: light.y + 0.5)
          visibility.value = Scene::Components::Visibility.new(true)
        end
      else
        world.query(Mut(Scene::Components::Visibility), has: {LightMarker}) { |_, visibility| visibility.value = Scene::Components::Visibility.new(false) }
      end

      board_root : Entity? = nil
      world.query(BoardRoot) do |entity, _|
        board_root = entity
        break
      end
      return unless parent = board_root

      trail = board.trail
      existing = {} of Int32 => Entity
      stale = [] of Entity
      world.query(Segment) do |entity, seg|
        if seg.index < trail.size
          existing[seg.index] = entity
        else
          stale << entity
        end
      end
      stale.each { |entity| world.destroy(entity) }

      trail.each_with_index do |cell, index|
        entity = existing[index]? || segment(world, parent, index)
        angle = index == 0 ? ((board.direction.value - 1) * ::Math::PI / 2).to_f32 : 0_f32
        entity.mut(Transform).set(x: cell.x + 0.5, y: cell.y + 0.5, angle: angle)
      end

      text = board.over? ? "Trail ended · #{board.score} lights" : "Lights #{board.score}"
      world.query(StatusLabel) do |entity, _|
        entity << UI::Caption.new(UI::Label.new(text, @bold, 16))
      end
    end

    private def build_board(world : World) : Entity
      bytes = Bytes.new(Board::WIDTH * Board::HEIGHT * 4) do |index|
        cell, channel = index.divmod(4)
        x, y = cell % Board::WIDTH, cell // Board::WIDTH
        palette = (x + y).even? ? {10_u8, 24_u8, 32_u8, 255_u8} : {12_u8, 28_u8, 36_u8, 255_u8}
        palette[channel]
      end
      checker = TextureRegion.new(Texture.new(Graphics::Image.new(Board::WIDTH, Board::HEIGHT, bytes, color_space: Graphics::ColorSpace::Linear)))
      board = world.spawn(Name.new("board"), BoardRoot.new)
      world.spawn(Sprite.new(checker, Board::WIDTH, Board::HEIGHT), parent: board)
      light = world.spawn(LightMarker.new, Transform.new(angle: ::Math::PI / 4), Scene::Components::Visibility.new(true), parent: board)
      world.spawn(square(0.68, GLOW.lerp(DARK, 0.45)), parent: light)
      world.spawn(square(0.4, GLOW), parent: light)
      # Fit the board with a 4% margin into the stage panel (see `build`).
      margin_x, margin_y = Board::WIDTH / 0.96 - Board::WIDTH, Board::HEIGHT / 0.96 - Board::HEIGHT
      world.spawn(Name.new("camera"), Camera2D.new(clear_color: DARK,
        fit: {-margin_x / 2, -margin_y / 2, Board::WIDTH + margin_x, Board::HEIGHT + margin_y}), parent: board)
    end

    private def segment(world : World, parent : Entity, index : Int32) : Entity
      if index == 0
        head = world.spawn(Segment.new(0), Transform.new, square(0.86, HEAD), parent: parent)
        world.spawn(Transform.new(x: 0.185, y: -0.155), square(0.13, DARK), parent: head)
        world.spawn(Transform.new(x: 0.185, y: 0.155), square(0.13, DARK), parent: head)
        head
      else
        world.spawn(Segment.new(index), Transform.new, square(0.76, TRAIL), parent: parent)
      end
    end

    private def square(size, tint : Color) : Sprite
      Sprite.new(WHITE, size, size, 0.5, 0.5, tint)
    end

    # Title and Restart, the score, the board area and a hint, in a column.
    private def build_hud : Tuple(Entity, Entity)
      # No background: the world draws below the UI, so the app clears to BACKGROUND.
      root = UI::Widgets.panel(UI::Style.new(layout: Layout::Style.new(padding: 18_f32, gap: 9_f32)))
      heading = UI::Widgets.panel(UI::Style.new(layout: Layout::Style.new(direction: :row, align: :center, justify: :space_between)))
      heading << text("Firefly Trail", @bold, 30, TEXT)
      restart = UI::Widgets.button(UI::Label.new("Restart", @family, 17), UI::Style.new(
        layout: Layout::Style.new(padding: 11)))
      restart << UI::BoxStyle.new(fill: BUTTON_BG, radius: 22_f32)
      restart << UI::Foreground.new(BUTTON)
      restart << UI::Semantics.new(:button, "Restart", test_id: "restart")
      restart[UI::Interactive].state.on_click_emit(Restart.new)
      heading << restart
      root << heading
      status = text("Lights 0", @bold, 16, TEXT)
      status << StatusLabel.new
      root << status
      stage = UI::Widgets.panel(UI::Style.new(layout: Layout::Style.new(grow: 1_f32, basis: Layout::Length.points(0_f32))))
      stage << UI::Semantics.new(:image, "Firefly Trail game board")
      root << stage
      root << text("Swipe to start and steer. Collect the amber lights.", @family, 13, HINT)
      {root, stage}
    end

    private def text(value : String, family : Garnet::Text::FontFamily, size : Number, color : Color) : Entity
      node = UI::Widgets.label(UI::Label.new(value, family, size))
      node << UI::Foreground.new(color)
      node
    end
  end
end
