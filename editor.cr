# Opens Firefly Trail's board scene in the Garnet editor (`garnet edit`).
require "garnet-scene-data/editor/host"
require "./scene"

Garnet::Editor::Host.run(project_dir: __DIR__) do |registry|
  Garnet::Examples::FireflyTrail.register(registry)
end
