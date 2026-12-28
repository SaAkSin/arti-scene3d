# Where the axes go: draws one case after the other and writes the axes that the hand made of them.
# align-* and face-* can also be found in the menu "edit", "face".
# The next case comes as soon as the axes have changed and are quiet again.
# load "ground.rb" and "axes.rb"; g_axes("axes.jsonl") in an empty model, seen from above with
# (10 m, 5 m) in the middle and 11 m from the bottom to the top.
# tool-*: click the points of the case with the axes tool. align-*: "align axes" in the menu of the
# selected face. move-*: "move" in the menu of the axes, with the numbers of the case.
require 'json'
G_AXES_CASES = {
  # Clicks: origin, red, green
  'tool-left' => [[8000, 3000, 0], [12000, 4000, 0], [9000, 6000, 0]],
  'tool-right' => [[8000, 3000, 0], [12000, 4000, 0], [9500, 1500, 0]],
  'tool-high' => [[8000, 3000, 0], [12000, 4000, 2000], [9000, 6000, 0]],
  'tool-lifted' => [[8000, 3000, 1000], [12000, 4000, 1000], [9000, 6000, 2500]],
  'tool-again' => [[8000, 3000, 0], [12000, 4000, 0], [9000, 6000, 0]], # with turned axes before
  'align-wide' => [[7000, 3000, 0], [11000, 3000, 0], [11000, 6000, 0], [7000, 6000, 0]],
  'align-tall' => [[8000, 2000, 0], [11000, 2000, 0], [11000, 8000, 0], [8000, 8000, 0]],
  'align-turned' => [[8000, 2000, 0], [12000, 4000, 0], [11000, 6000, 0], [7000, 4000, 0]],
  'align-three' => [[8000, 3000, 0], [12000, 4000, 0], [9000, 7000, 0]],
  'align-slope' => [[7000, 3000, 0], [11000, 3000, 0], [11000, 6000, 2000], [7000, 6000, 2000]],
  'align-steep' => [[8000, 2000, 500], [12000, 4000, 1500], [11000, 6000, 3500], [7000, 4000, 2500]],
  'align-back' => [[7000, 6000, 0], [11000, 6000, 0], [11000, 3000, 0], [7000, 3000, 0]],
  'align-five' => [[7000, 3000, 0], [11000, 3000, 0], [12000, 5000, 0], [9500, 6500, 0], [6500, 5500, 0]],
  # Which corner and which side: 'before' below puts the axes somewhere else first
  'face-start' => [[11000, 6000, 0], [7000, 6000, 0], [7000, 3000, 0], [11000, 3000, 0]],
  'face-lean' => [[9000, 2000, 0], [11000, 5464, 0], [9268, 6464, 0], [7268, 3000, 0]],
  'face-far' => [[7000, 3000, 0], [11000, 3000, 0], [11000, 6000, 0], [7000, 6000, 0]],
  'face-quarter' => [[7000, 3000, 0], [11000, 3000, 0], [11000, 6000, 0], [7000, 6000, 0]],
  'face-over' => [[7000, 3000, 0], [11000, 3000, 0], [11000, 6000, 0], [7000, 6000, 0]],
  'face-wall' => [[7000, 3000, 0], [11000, 3000, 0], [11000, 3000, 3000], [7000, 3000, 3000]],
  'face-wallback' => [[11000, 3000, 0], [7000, 3000, 0], [7000, 3000, 3000], [11000, 3000, 3000]],
  'face-under' => [[7000, 3000, 0], [11000, 3000, 0], [11000, 6000, 0], [7000, 6000, 0]],
  'face-low' => [[12000, 8000, 0], [6000, 6000, 0], [14000, 2000, 0]],
  'face-down' => [[7000, 3000, 2000], [11000, 3000, 2000], [11000, 6000, 0], [7000, 6000, 0]],
  'face-backslope' => [[7000, 6000, 2000], [11000, 6000, 2000], [11000, 3000, 0], [7000, 3000, 0]],
  'face-notch' => [[9000, 4500, 0], [11000, 4500, 0], [11000, 7000, 0], [6000, 7000, 0], [6000, 3000, 0], [9000, 3000, 0]],
  # Lengths in mm along red, green and blue and then degrees around them
  'move-way' => [100, 200, 300, 0, 0, 0], 'move-turn' => [0, 0, 0, 30, 0, 0], 'move-both' => [100, 200, 300, 0, 0, 90],
  'move-three' => [0, 0, 0, 10, 20, 30], 'move-again' => [100, 200, 300, 10, 20, 30] # with turned axes before
}.freeze
# Origin and degrees around the blue axis; the last one turns them over
G_AXES_BEFORE = { 'face-far' => [20000, 20000, 0, 0], 'face-quarter' => [0, 0, 0, 90], 'face-over' => [0, 0, 0, 0, true] }.freeze

def g_axes_now(m)
  a = m.axes
  { 'origin' => a.origin.to_a.map { |v| (v * 25.4).round(2) }, 'axes' => a.axes.map { |x| x.to_a.map { |v| v.round(5) + 0.0 } } }
end

def g_axes_scene(name)
  m = Sketchup.active_model; e = m.entities
  what = name.split('-')[0]; points = G_AXES_CASES[name]
  m.selection.clear
  m.axes.set(ORIGIN, X_AXIS, Y_AXIS, Z_AXIS)
  if name.end_with?('again')
    x = Geom::Vector3d.new(Math.cos(20.degrees), Math.sin(20.degrees), 0)
    m.axes.set(g_mm(9000, 4000, 500), x, Z_AXIS * x, Z_AXIS)
  end
  if (x, y, z, turn, over = G_AXES_BEFORE[name])
    red = Geom::Vector3d.new(Math.cos(turn.degrees), Math.sin(turn.degrees), 0); up = over ? Z_AXIS.reverse : Z_AXIS
    m.axes.set(g_mm(x, y, z), red, up * red, up)
  end
  points.each { |p| e.add_cpoint(g_mm(*p)) } if what == 'tool'
  return unless %w[align face].include?(what)
  face = e.add_face(points.map { |p| g_mm(*p) })
  if name.start_with?('face-wall')
    face.reverse! if (face.normal.y > 0) != (name == 'face-wallback')
  elsif (face.normal.z < 0) != name.include?('back')
    face.reverse!
  end
  m.selection.add(face)
end

def g_axes(to, only = nil)
  m = Sketchup.active_model; left = G_AXES_CASES.keys.select { |k| only.nil? || k.start_with?(only) }
  name = nil; first = quiet = nil; since = 0; busy = false; tool = false
  put = ->(line) { File.open(to, 'a') { |o| o.puts line.to_json } }
  File.write(to, '')
  timer = UI.start_timer(0.4, true) do
    next if busy
    busy = true
    begin
      if name.nil?
        name = left.shift
        if name.nil?
          UI.stop_timer(timer); put.({ 'done' => true }); m.select_tool(nil); Sketchup.status_text = 'done'
          next
        end
        m.select_tool(nil)
        m.start_operation('case', true); m.entities.clear!; g_axes_scene(name); m.commit_operation
        v = m.active_view
        v.camera = Sketchup::Camera.new(g_mm(10000, 5000, 50000), g_mm(10000, 5000, 0), Y_AXIS, false)
        v.camera = Sketchup::Camera.new(g_mm(10000, 5000, -50000), g_mm(10000, 5000, 0), Y_AXIS, false) if name == 'face-under'
        v.camera.height = 11000.mm
        first = quiet = g_axes_now(m); since = 0; tool = name.start_with?('tool')
        put.({ 'case' => name, 'before' => first, 'face' => m.entities.grep(Sketchup::Face).map { |f|
          [f.normal.to_a.map { |c| c.round(5) }, f.outer_loop.vertices.map { |p| p.position.to_a.map { |c| (c * 25.4).round(1) } }] } })
        Sketchup.status_text = "#{name} ready"
      elsif tool
        tool = false
        Sketchup.send_action('selectAxisTool:')
      else
        now = g_axes_now(m)
        since = now == quiet ? since + 1 : 0
        quiet = now
        if now != first && since >= 3
          c = m.active_view.camera
          put.({ 'case' => name, 'after' => now, 'tool' => m.tools.active_tool_id, 'eye' => c.eye.to_a.map { |x| (x * 25.4).round }, 'up' => c.up.to_a.map { |x| x.round(4) } })
          name = nil
        end
      end
    rescue => e
      put.({ 'case' => name, 'error' => "#{e.class}: #{e.message}", 'at' => e.backtrace.to_a.first(2) }); name = nil
    ensure
      busy = false
    end
  end
  timer
end
