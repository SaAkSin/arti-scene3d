# For tools that only a hand can use: draws one case after the other, chooses the tool, and writes
# what the clicks made. The next case comes as soon as the model has changed and is quiet again.
# load "ground.rb" and "hands.rb"; g_hands("hands.jsonl") in an empty model, seen from above with
# (10 m, 5 m) in the middle and 11 m from the bottom to the top.
# paste-*, place-*: click the guide point at 15000,7000. offset-*: click 9000,3000 and then the guide point,
# which is 500 above or below it. line-*, rect-*: each click is a little off, to see what it goes to:
# from 8000,3000 (inside: 9000,4500; guide, rect: 9000,4000 and 8000,4000; mid: 9100,3000; axis: 9000,5000) to
# the upper side. back: 7000,3000 11000,3000 11000,6000 and then above the first one. axis: to the green axis.
require 'json'
G_OUTLINES = {
  'square' => [[7000, 3000], [11000, 3000], [11000, 6000], [7000, 6000]],
  'ell' => [[7000, 3000], [12000, 3000], [12000, 4500], [9500, 4500], [9500, 7000], [7000, 7000]],
  'neck' => [[7000, 3000], [10000, 3000], [10000, 4200], [11000, 4200], [11000, 3000], [14000, 3000], [14000, 6000],
             [11000, 6000], [11000, 5000], [10000, 5000], [10000, 6000], [7000, 6000]],
  'step' => [[7000, 3000], [11000, 3000], [11000, 5000], [9400, 5000], [9400, 5300], [9100, 5300], [9100, 5000], [7000, 5000]],
  'spike' => [[7000, 3000], [13000, 3000], [7000, 4500]],
  'thin' => [[7000, 3000], [11000, 3000], [11000, 3700], [7000, 3700]],
  'bent' => [[7000, 3000], [11000, 3000], [12000, 5000], [9500, 6500], [6500, 5500]]
}.freeze
G_HAND_CASES = %w[paste-loose paste-high paste-round paste-group paste-group-off paste-component paste-turned paste-two paste-mixed paste-edge
                  offset-square-in offset-square-out offset-ell-in offset-ell-out offset-neck-in offset-neck-out offset-step-in offset-step-out
                  offset-spike-in offset-spike-out offset-thin-in offset-bent-in offset-bent-out offset-hole-in offset-hole-out
                  offset-circle-in offset-circle-out offset-arch-in offset-arch-out
                  offset-edges-in offset-edges-out offset-curve-in offset-curve-out
                  offset-poly-in offset-poly-out offset-half-in offset-half-out offset-bow-in offset-bow-out offset-arc-in offset-arc-out
                  place-component
                  line-edge line-slope line-inside line-group line-guide line-mid line-back line-axis rect-edge].freeze

def g_hand_scene(name)
  m = Sketchup.active_model; e = m.entities
  what, shape, side = name.split('-')
  m.selection.clear
  m.axes.set(name == 'line-axis' ? g_mm(7000, 3000, 0) : ORIGIN, X_AXIS, Y_AXIS, Z_AXIS)
  if %w[line rect].include?(what)
    case shape
    when 'back', 'axis' then return
    when 'guide' then e.add_cline(g_mm(7000, 6000, 0), X_AXIS)
    else
      to = shape == 'group' ? e.add_group.entities : e
      f = to.add_face((shape == 'slope' ? [[7000, 3000], [11000, 3000], [11000, 7000], [7000, 5000]] : G_OUTLINES['square']).map { |x, y| g_mm(x, y, 0) })
      f.reverse! if f.normal.z < 0
    end
    return
  end
  if what == 'place'
    e.add_cpoint(g_mm(15000, 7000, 0))
    d = m.definitions.add('part')
    d.entities.add_face([[500, 300], [2500, 300], [2500, 1300], [500, 1300]].map { |x, y| g_mm(x, y, 200) })
    return
  end
  if what == 'paste'
    e.add_cpoint(g_mm(15000, 7000, 0))
    box = [[2000, 2000], [4000, 2000], [4000, 3000], [2000, 3000]]
    case name
    when 'paste-loose', 'paste-high'
      f = e.add_face(box.map { |x, y| g_mm(x, y, name == 'paste-high' ? 700 : 0) }); f.reverse! if f.normal.z < 0
      f.pushpull(500.mm); m.selection.add(f.all_connected)
    when 'paste-round' then m.selection.add(e.add_circle(g_mm(3000, 3000, 0), Z_AXIS, 1000.mm, 7))
    when 'paste-edge' then m.selection.add(e.add_line(g_mm(2000, 3000, 0), g_mm(4000, 2000, 500)))
    when 'paste-group' then m.selection.add(g_box(e, box, 0, 500))
    when 'paste-group-off', 'paste-turned', 'paste-component'
      g = e.add_group
      f = g.entities.add_face([[500, 300], [2500, 300], [2500, 1300], [500, 1300]].map { |x, y| g_mm(x, y, 200) }); f.reverse! if f.normal.z < 0
      f.pushpull(500.mm)
      way = Geom::Transformation.translation(g_mm(2000, 2000, 0) - ORIGIN)
      way *= Geom::Transformation.rotation(ORIGIN, Z_AXIS, 30.degrees) if name == 'paste-turned'
      g.transformation = way
      g = g.to_component if name == 'paste-component'
      m.selection.add(g)
    when 'paste-two'
      m.selection.add(g_box(e, box, 300, 500)); m.selection.add(g_box(e, [[1000, 4000], [2000, 4000], [2000, 5000], [1000, 5000]], 600, 800))
    when 'paste-mixed'
      m.selection.add(g_box(e, box, 300, 500)); m.selection.add(e.add_line(g_mm(1000, 4000, 0), g_mm(1500, 1500, 0)))
    end
    return
  end
  e.add_cpoint(g_mm(9000, side == 'in' ? 3500 : 2500, 0))
  case shape
  when 'edges' then m.selection.add(e.add_edges([[7000, 5000], [7000, 3000], [11000, 3000], [12500, 5000], [13500, 5000]].map { |x, y| g_mm(x, y, 0) }))
  when 'curve' then m.selection.add(e.add_curve([[6000, 4000], [7500, 3000], [10500, 3000], [12000, 4200]].map { |x, y| g_mm(x, y, 0) }))
  when 'circle' then m.selection.add(e.add_face(e.add_circle(g_mm(9000, 5000, 0), Z_AXIS, 2000.mm / Math.cos(Math::PI / 12), 12))) # a side below
  when 'poly' then m.selection.add(e.add_face(e.add_ngon(g_mm(9000, 5000, 0), Z_AXIS, 2000.mm / Math.cos(Math::PI / 6), 6)))
  when 'arc' then m.selection.add(e.add_arc(g_mm(9000, 5000, 0), X_AXIS, Z_AXIS, 2000.mm, 200.degrees, 340.degrees, 7))
  when 'half', 'bow'
    far = shape == 'half' ? 0 : 1500 # from the middle of the arc to the straight side
    size = Math.hypot(2000, far); from = Math.atan2(far, 2000)
    a = e.add_arc(g_mm(9000, 3000 - far, 0), X_AXIS, Z_AXIS, size.mm, from, Math::PI - from, 6)
    m.selection.add(e.add_face(a + [e.add_line(g_mm(7000, 3000, 0), g_mm(11000, 3000, 0))]))
  when 'arch'
    a = e.add_arc(g_mm(9000, 5000, 0), X_AXIS, Z_AXIS, 2000.mm, 0, Math::PI, 12)
    m.selection.add(e.add_face(a + e.add_edges(g_mm(7000, 5000, 0), g_mm(7000, 3000, 0), g_mm(11000, 3000, 0), g_mm(11000, 5000, 0))))
  when 'hole'
    f = e.add_face(G_OUTLINES['square'].map { |x, y| g_mm(x, y, 0) })
    e.add_face([[8500, 4500], [9500, 4500], [9500, 5200], [8500, 5200]].map { |x, y| g_mm(x, y, 0) }).erase!
    m.selection.add(f)
  else m.selection.add(e.add_face(G_OUTLINES[shape].map { |x, y| g_mm(x, y, 0) }))
  end
  m.selection.grep(Sketchup::Face).each { |f| f.reverse! if f.normal.z < 0 }
end

def g_hands(to, only = nil)
  m = Sketchup.active_model; left = G_HAND_CASES.select { |k| only.nil? || k.start_with?(only) }
  name = nil; steps = []; first = quiet = nil; since = 0; busy = false
  put = ->(line) { File.open(to, 'a') { |o| o.puts line.to_json } }
  look = lambda do
    g_shape(m.entities).merge('groups' => m.entities.select { |x| x.respond_to?(:definition) }.map { |x|
      [x.transformation.to_a.each_with_index.map { |v, i| (i.between?(12, 14) ? v * 25.4 : v).round(4) + 0.0 }, x.bounds.min.to_a.map { |v| (v * 25.4).round(1) }] })
  end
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
        m.start_operation('case', true); m.entities.clear!; g_hand_scene(name); m.commit_operation
        v = m.active_view
        v.camera = Sketchup::Camera.new(g_mm(10000, 5000, 50000), g_mm(10000, 5000, 0), Y_AXIS, false)
        v.camera.height = 11000.mm
        first = quiet = look.call; since = 0
        put.({ 'case' => name, 'before' => first })
        m.place_component(m.definitions['part']) if name.start_with?('place')
        steps = { 'paste' => %w[copy: paste:], 'offset' => %w[selectOffsetTool:],
                  'line' => %w[selectLineTool:], 'rect' => %w[selectRectangleTool:] }.fetch(name.split('-')[0], [])
      elsif steps.any?
        Sketchup.send_action(steps.shift)
        Sketchup.status_text = "#{name} ready" if steps.empty?
      else
        now = look.call
        since = now == quiet ? since + 1 : 0
        quiet = now
        if now != first && since >= 3
          put.({ 'case' => name, 'after' => now, 'tool' => m.tools.active_tool_id }); name = nil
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
