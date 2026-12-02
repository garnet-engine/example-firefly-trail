require "garnet-scene-data"
require "garnet-scene-data/standard_2d"
require "./board"

module Garnet::Examples::FireflyTrail
  # The board's checkerboard, one cell per board square, drawn from its
  # node's origin. The scene file (`scenes/board.json`) lays out the board,
  # the light and the camera; edit it with `garnet edit`.
  @[SceneData::Component(id: "firefly.checker", version: 1, label: "Checkerboard", category: "Firefly Trail",
    description: "Alternating board squares, one per cell")]
  struct CheckerSetup
    include SceneData::Authored

    @[SceneData::Property(min: 1.0, max: 256.0, label: "Columns")]
    getter columns : Int32 = Board::WIDTH

    @[SceneData::Property(min: 1.0, max: 256.0, label: "Rows")]
    getter rows : Int32 = Board::HEIGHT

    def initialize(@columns = Board::WIDTH, @rows = Board::HEIGHT)
    end

    def component : Graphics::Components::Picture
      bytes = Bytes.new(columns * rows * 4) do |index|
        cell, channel = index.divmod(4)
        x, y = cell % columns, cell // columns
        palette = (x + y).even? ? {10_u8, 24_u8, 32_u8, 255_u8} : {12_u8, 28_u8, 36_u8, 255_u8}
        palette[channel]
      end
      image = Graphics::Image.new(columns, rows, bytes, color_space: Graphics::ColorSpace::Linear)
      region = Graphics::TextureRegion.new(Graphics::Texture.new(image))
      Graphics::Components::Picture.new(Graphics::Drawing.record(&.draw_image(region, columns, rows)))
    end
  end

  # The authored board layout, compiled in so every target (iOS included)
  # loads it without the project directory.
  BOARD_SCENE = {{ read_file("#{__DIR__}/scenes/board.json") }}

  # Registers the schemas the board scene uses.
  def self.register(registry : SceneData::Registry) : Nil
    SceneData::Standard2D.register(registry) unless registry.schema?("garnet.transform2d")
    registry.register(CheckerSetup, Graphics::Components::Picture, live: true, &.component) unless registry.schema?("firefly.checker")
  end
end
