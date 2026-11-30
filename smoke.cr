require "./game"

module Garnet::Examples::FireflyTrail
  # Starts the run to the right, turns up after collecting the first light,
  # and checks the score, the turn and that a frame was rendered.
  class Smoke
    include Plugin

    TAPE = Input::Tape.build do |script|
      script.tap(Key::Right).wait(2).tap(Key::Up)
    end

    def build(world : World) : Nil
      capture = world.add_plugin(App::Capture.new(frames: 8, tape: TAPE))
      capture.on_finish do |w|
        board = w.resource(Board)
        # On a device the presenter reads the last frame back; headless runs keep the built frame.
        rendered = (presenter = w.resource?(App::Presenter)) ? !presenter.readback.nil? : !w.plugin(App::Rendering).last_frame.nil?
        passed = board.score == 1 && board.head.y < 11 && board.direction.up? && rendered
        STDERR.puts "GARNET_FIREFLY_COMPLETE frames=#{capture.count} score=#{board.score} turned=#{board.direction.up?} rendered=#{rendered}"
        raise "Firefly smoke failed" unless passed
      end
    end
  end
end
