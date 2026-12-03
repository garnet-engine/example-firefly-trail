require "spec"
require "file_utils"
require "garnet-scene-data/editor/workspace"
require "garnet-text-harfbuzz"
require "harfbuzz/testing"
require "../scene"

private alias Trail = Garnet::Examples::FireflyTrail
private alias D = Garnet::SceneData
private alias E = Garnet::Editor

private def board_registry(_project = nil) : D::Registry
  registry = D::Registry.new
  Trail.register(registry)
  registry
end

# A copy of the project, so editor saves never touch the checked-in scene.
private def with_project_copy(&)
  root = File.join(Dir.tempdir, "firefly-board-#{Random::Secure.hex(6)}")
  Dir.mkdir_p(File.join(root, "scenes"))
  source = File.expand_path("..", __DIR__)
  # The iOS target names files beside the project; the copy keeps desktop only.
  project = JSON.parse(File.read(File.join(source, "garnet.project.json"))).as_h
  project["targets"] = JSON::Any.new(project["targets"].as_h.reject("ios"))
  File.write(File.join(root, "garnet.project.json"), project.to_json)
  {"desktop.cr", "editor.cr"}.each { |name| File.write(File.join(root, name), "") }
  Dir.each_child(File.join(source, "scenes")) { |name| File.copy(File.join(source, "scenes", name), File.join(root, "scenes", name)) }
  yield root
ensure
  FileUtils.rm_rf(root) if root
end

describe "Firefly Trail's board scene" do
  it "lays out the board, light and camera the game shows" do
    instance = board_registry.build(Trail::BOARD_SCENE)
    Garnet::World.new.adopt(instance.root)
    camera = instance["camera"][Garnet::Scene::Components::Camera2D]
    x, y, width, height = camera.fit || fail "The camera does not frame the board"
    (x + width / 2).should be_close(Trail::Board::WIDTH / 2, 0.01)
    (y + height / 2).should be_close(Trail::Board::HEIGHT / 2, 0.01)
    instance["light-core"][Garnet::Graphics::Components::Sprite].width.should eq(0.4_f32)
    instance["checker"][Garnet::Graphics::Components::Picture].drawing.should_not be_nil
  end

  it "opens in the editor's 2D view, where moving the light saves a layout the game loads" do
    with_project_copy do |root|
      session = E::ProjectSession.new(E::Project.open(File.join(root, "garnet.project.json")), ->(project : E::Project) { board_registry(project) })
      E::Workspace.two_d_scene?(session.active.document).should be_true
      face = Garnet::Text::HarfBuzzFont.new(Garnet::Content::FileSource.new(HarfBuzz::Testing::SANS))
      family = Garnet::Text::FontFamily.new([face.as(Garnet::Text::Font)])
      editor = E::Workspace.new(session.active.document.to_json, family, session.active.path, nil, project_session: session)
      router = Garnet::UI::Router.new
      begin
        editor.viewport.view2d?.should be_true
        editor.viewport.set_camera_2d(8_f32, 11_f32, 20_f32)
        editor.set_tool(:move)
        presented = editor.prepare_frame(1260_f32, 820_f32)
        editor.viewport.present(presented)
        router.present(presented.frame)
        camera = editor.viewport.projection || fail "No scene projection"
        bounds = editor.viewport.scene_bounds || fail "No scene bounds"
        point = camera.project(Garnet::Math::Vec3.new(8.5_f32, 11.5_f32, 0_f32)) || fail "The light is off screen"
        x, y = bounds.x + point[0], bounds.y + point[1]
        router.move(x, y)
        router.down
        router.move(x - 60_f32, y + 20_f32)
        router.up
        editor.selection.get.should eq("light-core")
        editor.save
      ensure
        router.close
        editor.close
      end
      saved = File.read(File.join(root, "scenes", "board.json"))
      instance = board_registry.build(saved)
      Garnet::World.new.adopt(instance.root)
      # The core sits under the turned light; its world position moved with the drag.
      world = Garnet::Scene.new.world_transform(instance["light-core"])
      world[0, 3].should be_close(5.5_f32, 0.01)
      world[1, 3].should be_close(12.5_f32, 0.01)
    end
  end

  it "declares art and code editor profiles with garnet-editor-sprites" do
    project = E::Project.open(File.expand_path("../garnet.project.json", __DIR__))
    project.definition.editor_dependencies.should contain("garnet-editor-sprites")
    art = project.definition.select_editor_profile("art") || fail "Missing art profile"
    code = project.definition.select_editor_profile("code") || fail "Missing code profile"
    art.modes.should contain("sprites")
    code.modes.should_not contain("sprites")
  end
end
