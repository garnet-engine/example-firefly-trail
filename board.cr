module Garnet::Examples::FireflyTrail
  record Cell, x : Int32, y : Int32

  enum Direction
    Up
    Right
    Down
    Left

    def opposite?(other : self) : Bool
      (value + 2) % 4 == other.value
    end
  end

  class Board
    WIDTH  =       16
    HEIGHT =       22
    STEP   = 0.14_f32

    getter score = 0
    getter revision = 0_u64
    getter direction = Direction::Right
    getter light : Cell?
    getter? over = false
    @pending : Direction?
    @trail = [] of Cell

    def initialize(@random : Random = Random::PCG32.new)
      restart
    end

    def head : Cell
      @trail.first
    end

    def trail : Array(Cell)
      @trail.dup
    end

    def restart : Nil
      @trail = [Cell.new(6, 11), Cell.new(5, 11), Cell.new(4, 11)]
      @direction = Direction::Right
      @pending = nil
      @light = Cell.new(8, 11)
      @score = 0
      @over = false
      @revision += 1
    end

    def steer(direction : Direction) : Bool
      return false if over? || @pending || direction == @direction || direction.opposite?(@direction)
      @pending = direction
      true
    end

    def step : Nil
      return if over?
      @direction = @pending || @direction
      @pending = nil
      x, y = head.x, head.y
      next_head = case @direction
                  in Direction::Up    then Cell.new(x, y - 1)
                  in Direction::Right then Cell.new(x + 1, y)
                  in Direction::Down  then Cell.new(x, y + 1)
                  in Direction::Left  then Cell.new(x - 1, y)
                  end
      grows = next_head == @light
      occupied = @trail.size - (grows ? 0 : 1)
      if !(0 <= next_head.x < WIDTH && 0 <= next_head.y < HEIGHT) ||
         @trail.index(next_head).try { |index| index < occupied }
        @over = true
      else
        @trail.unshift(next_head)
        if grows
          @score += 1
          @light = next_light
          @over = @light.nil?
        else
          @trail.pop
        end
      end
      @revision += 1
    end

    private def next_light : Cell?
      free = [] of Cell
      HEIGHT.times do |y|
        WIDTH.times do |x|
          cell = Cell.new(x, y)
          free << cell unless @trail.includes?(cell)
        end
      end
      free.empty? ? nil : free[@random.rand(free.size)]
    end
  end
end
