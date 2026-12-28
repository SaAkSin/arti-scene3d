# Uses the sandbox tools on prepared ground the way a hand does, and writes what came out.
# load "ground.rb"; g_ground("ground.jsonl") in an empty model
# Each step is a turn of a timer. Messages are written down instead of shown, and what the tools
# want to remember for the next time is not kept.
require 'json'
G_GROUND = {
  'contours-rings' => [], 'contours-open' => [], 'contours-island' => [], 'contours-peak' => [], 'contours-flat' => [],
  'grid-even' => [[:text, '1m'], [:click, 4000, 2000, 0], [:move, 9000, 2000, 0], [:click, 8000, 2000, 0], [:move, 8000, 6000, 0], [:click, 8000, 5000, 0]],
  'grid-typed' => [[:text, '1m'], [:click, 4000, 2000, 0], [:move, 9000, 2000, 0], [:text, '4400mm'], [:move, 8400, 6000, 0], [:text, '2700mm']],
  'grid-uneven' => [[:text, '1m'], [:click, 4000, 2000, 0], [:move, 9000, 2000, 0], [:click, 8600, 2000, 0], [:move, 8600, 6000, 0], [:click, 8600, 5300, 0]],
  'grid-turned' => [[:text, '1m'], [:click, 4000, 2000, 0], [:move, 7000, 6000, 0], [:text, '3m'], [:move, 3000, 7000, 0], [:text, '2m']],
  'smoove-point' => [[:text, '3m'], [:click, 9000, 5000, 0], [:move, 9000, 5000, 400], [:text, '1m']],
  'smoove-off' => [[:text, '3m'], [:click, 9300, 5400, 0], [:move, 9300, 5400, 400], [:text, '1m']],
  'smoove-down' => [[:text, '2500mm'], [:click, 9000, 5000, 0], [:move, 9000, 5000, 400], [:text, '-700mm']],
  'smoove-far' => [[:text, '20m'], [:click, 9000, 5000, 0], [:move, 9000, 5000, 400], [:text, '1m']],
  'smoove-hand' => [[:text, '3m'], [:click, 9000, 5000, 0], [:move, 9000, 5000, 400], [:click, 9000, 5000, 800]],
  'smoove-again' => [[:text, '3m'], [:click, 9000, 5000, 0], [:move, 9000, 5000, 400], [:text, '1m'], [:text, '2m']],
  'smoove-bumpy' => [[:text, '3m'], [:click, 9000, 5000, 200], [:move, 9000, 5000, 600], [:text, '1m']],
  'smoove-line' => [[:text, '3m'], [:click, 9000, 5000, 0], [:move, 9000, 5000, 400], [:text, '1m']],
  'smoove-face' => [[:text, '3m'], [:click, 9000, 5000, 0], [:move, 9000, 5000, 400], [:text, '1m']],
  'stamp-box' => [[:text, '1m'], [:click, 9000, 4500, 6000], [:move, 4500, 1500, 0], [:click, 4500, 1500, 0], [:move, 9000, 4500, 1000], [:click, 9000, 4500, 1000]],
  'stamp-none' => [[:text, '0'], [:click, 9000, 4500, 6000], [:move, 4500, 1500, 0], [:click, 4500, 1500, 0], [:move, 9000, 4500, 1000], [:click, 9000, 4500, 1000]],
  'stamp-wide' => [[:text, '2500mm'], [:click, 9000, 4500, 6000], [:move, 4500, 1500, 0], [:click, 4500, 1500, 0], [:move, 9000, 4500, 1000], [:click, 9000, 4500, 1000]],
  'stamp-slope' => [[:text, '1m'], [:click, 9000, 4500, 6000], [:move, 4500, 1500, 0], [:click, 4500, 1500, 0], [:move, 9000, 4500, 1000], [:click, 9000, 4500, 1000]],
  'stamp-turned' => [[:text, '1m'], [:click, 9000, 5000, 6000], [:move, 4500, 1500, 0], [:click, 4500, 1500, 0], [:move, 9000, 5000, 1000], [:click, 9000, 5000, 1000]],
  'stamp-round' => [[:text, '1m'], [:click, 9000, 5000, 5000], [:move, 4500, 1500, 0], [:click, 4500, 1500, 0], [:move, 9000, 5000, 1000], [:click, 9000, 5000, 1000]],
  'drape-line' => [[:click, 14500, 8500, 200]], 'drape-curve' => [[:click, 14500, 8500, 200]],
  'drape-outside' => [[:click, 14500, 8500, 200]], 'drape-slope' => [[:click, 14500, 8500, 2300]],
  'detail-all' => [], 'detail-face' => [], 'detail-edge' => [], 'detail-two' => [], 'detail-smooth' => [],
  'detail-click-face' => [[:click, 9600, 5200, 200]], 'detail-click-edge' => [[:click, 9000, 5000, 200]],
  'detail-click-point' => [[:click, 9000, 4000, 200], [:text, '500mm']],
  'flip-slope' => [[:move, 10000, 5000, 200], [:click, 10000, 5000, 200]], 'flip-flat' => [[:move, 10000, 5000, 0], [:click, 10000, 5000, 0]],
  'flip-side' => [[:move, 10000, 4000, 200], [:click, 10000, 4000, 200]]
}.freeze
G_HANDS = { 'contours' => 'FromContoursTool', 'grid' => 'FromScratchTool', 'smoove' => 'SmooveTool', 'stamp' => 'StampTool',
            'drape' => 'DrapeTool', 'detail' => 'AddDetailTool', 'flip' => 'FlipEdgeTool' }.freeze

def g_mm(x, y, z); Geom::Point3d.new(x.to_f.mm, y.to_f.mm, z.to_f.mm); end

# A square ground of cells of 1 m; the height comes from the block.
def g_plain(ents, x0, y0, nx, ny, step = 1000)
  group = ents.add_group
  mesh = Geom::PolygonMesh.new
  at = ->(i, j) { g_mm(x0 + i * step, y0 + j * step, yield(i, j)) }
  ny.times do |j|
    nx.times do |i|
      a, b, c, d = at.(i, j), at.(i + 1, j), at.(i + 1, j + 1), at.(i, j + 1)
      (i + j).odd? ? (mesh.add_polygon(a, b, d); mesh.add_polygon(b, c, d)) : (mesh.add_polygon(a, b, c); mesh.add_polygon(a, c, d))
    end
  end
  group.entities.add_faces_from_mesh(mesh, 0)
  group.entities.grep(Sketchup::Edge).each { |e| e.soft = false; e.smooth = false }
  group
end

def g_box(ents, corners, low, high)
  group = ents.add_group
  face = group.entities.add_face(corners.map { |x, y| g_mm(x, y, low) })
  face.reverse! if face.normal.z < 0
  face.pushpull((high - low).to_f.mm)
  group
end

def g_scene(name)
  m = Sketchup.active_model; e = m.entities
  bumpy = ->(i, j) { (i * 7 + j * 13) % 5 * 100 }
  slope = ->(i, _) { i * 200 }
  ring = ->(r, z, n) { (0..n).map { |k| t = 2 * Math::PI * k / n; g_mm(10000 + r * Math.cos(t), 5000 + r * Math.sin(t), z) } }
  chosen = []
  case name
  when 'contours-rings'
    [[4000, 0], [2500, 1000], [1000, 2000]].each { |r, z| chosen += e.add_edges(ring.(r, z, 12)) }
  when 'contours-peak'
    [[4000, 0], [2000, 1000]].each { |r, z| chosen += e.add_edges(ring.(r, z, 8)) }
    chosen += e.add_edges(g_mm(10000, 5000, 1000), g_mm(10000, 5000, 1500))
  when 'contours-open'
    4.times { |k| chosen += e.add_edges((0..5).map { |i| g_mm(5000 + i * 2000, 2000 + k * 2000 + (i.odd? ? 700 : 0), k * 500) }) }
  when 'contours-island'
    chosen += e.add_edges(ring.(4000, 0, 12))
    [[8000, 5000], [12000, 5000]].each do |x, y|
      chosen += e.add_edges([[-1, -1], [1, -1], [1, 1], [-1, 1], [-1, -1]].map { |a, b| g_mm(x + a * 800, y + b * 800, 700) })
    end
  when 'contours-flat'
    chosen += e.add_edges([[4, 2], [14, 2], [14, 8], [10, 8], [10, 5], [4, 5], [4, 2]].map { |x, y| g_mm(x * 1000, y * 1000, 0) })
    chosen += e.add_edges(g_mm(4500, 3500, 600), g_mm(13500, 3500, 600))
  when /^grid/ then nil
  when 'smoove-line', 'smoove-face'
    parts = g_plain(e, 3000, 1000, 12, 8) { 0 }.explode
    near = parts.grep(name == 'smoove-line' ? Sketchup::Edge : Sketchup::Face).select { |x| x.bounds.center.distance(g_mm(9000, 5000, 0)) < 1600.mm }
    chosen = name == 'smoove-line' ? near.select { |x| x.vertices.all? { |v| (v.position.y - 5000.mm).abs < 0.01 } } : near.first(2)
  when /^smoove/ then g_plain(e, 3000, 1000, 12, 8, &(name == 'smoove-bumpy' ? bumpy : ->(_, _) { 0 }))
  when 'stamp-slope' then g_plain(e, 3000, 1000, 12, 8, &slope); g_box(e, [[7, 3], [11, 3], [11, 6], [7, 6]].map { |x, y| [x * 1000 + 300, y * 1000 + 300] }, 4000, 6000)
  when 'stamp-turned' then g_plain(e, 3000, 1000, 12, 8, &bumpy); g_box(e, [[9000, 2500], [12000, 5000], [9000, 7500], [6000, 5000]], 4000, 6000)
  when 'stamp-round'
    g_plain(e, 3000, 1000, 12, 8, &bumpy)
    g = e.add_group; f = g.entities.add_face(g.entities.add_circle(g_mm(9000, 5000, 4000), Z_AXIS, 1700.mm, 12))
    f.reverse! if f.normal.z < 0
    f.pushpull(1000.mm)
  when /^stamp/ then g_plain(e, 3000, 1000, 12, 8, &bumpy); g_box(e, [[7300, 3300], [10700, 3300], [10700, 6200], [7300, 6200]], 4000, 6000)
  when /^drape/
    g_plain(e, 3000, 1000, 12, 8, &(name == 'drape-slope' ? slope : bumpy))
    pts = case name
          when 'drape-line', 'drape-slope' then [[4300, 2200], [9100, 6700], [13400, 3100]]
          when 'drape-curve' then (0..8).map { |k| [5000 + k * 1000, 5000 + 2000 * Math.sin(k * 0.8)] }
          else [[1000, 5200], [16500, 4700]]
          end
    pts = pts.map { |x, y| g_mm(x, y, 5000) }
    g = e.add_group
    name == 'drape-curve' ? g.entities.add_curve(pts) : g.entities.add_edges(pts)
    chosen = [g]
  when /^detail/, /^flip/
    g = g_plain(e, 5000, 2000, 4, 3, 2000, &(name == 'flip-flat' ? ->(_, _) { 0 } : bumpy))
    g.entities.grep(Sketchup::Edge).each { |x| x.soft = true; x.smooth = true } if name == 'detail-smooth'
    # These work on what is open.
    parts = g.explode
    faces = parts.grep(Sketchup::Face).sort_by { |f| c = f.bounds.center; [c.y.round(3), c.x.round(3)] }
    edges = parts.grep(Sketchup::Edge).sort_by { |f| c = f.bounds.center; [c.y.round(3), c.x.round(3)] }
    chosen = case name
             when 'detail-all', 'detail-smooth' then parts.grep(Sketchup::Face) + edges
             when 'detail-face' then [faces[9]]
             when 'detail-edge' then [edges.find { |x| x.faces.size == 2 && x.bounds.center.y > 4500.mm }]
             when 'detail-two' then faces[9, 2]
             else []
             end
  end
  m.selection.clear
  chosen = chosen.compact.select(&:valid?)
  m.selection.add(chosen) unless chosen.empty?
end

def g_shape(ents, way = Geom::Transformation.new)
  r = ->(p) { q = p.transform(way); [q.x, q.y, q.z].map { |v| v.to_mm.to_f.round(1) + 0.0 } }
  { 'edges' => ents.grep(Sketchup::Edge).map { |x| [[r.(x.start.position), r.(x.end.position)].sort, (x.soft? ? 's' : '') + (x.smooth? ? 'm' : '') + (x.hidden? ? 'h' : '')] }.sort_by(&:to_s),
    'faces' => ents.grep(Sketchup::Face).map { |f| [f.normal.transform(way).z > 0 ? 1 : -1, f.outer_loop.vertices.map { |v| r.(v.position) }.sort] }.sort_by(&:to_s),
    'groups' => ents.grep(Sketchup::Group).map { |g| [g.name, g_shape(g.entities, way * g.transformation)] } }
end

def g_step(view, tool, what, *more)
  if what == :text
    tool.onUserText(more[0], view)
    return
  end
  at = view.screen_coords(g_mm(*more))
  x = at.x.round; y = at.y.round
  tool.onMouseMove(0, x, y, view)
  return if what == :move
  tool.onLButtonDown(1, x, y, view)
  tool.onLButtonUp(0, x, y, view) if tool.respond_to?(:onLButtonUp)
end

def g_ground(to, only = nil)
  model = Sketchup.active_model; view = model.active_view
  told = []
  shown = UI.method(:messagebox); kept = Sketchup.method(:write_default)
  UI.define_singleton_method(:messagebox) { |*a| told << a[0].to_s; IDOK }
  Sketchup.define_singleton_method(:write_default) { |*_| true }
  put = ->(line) { File.open(to, 'a') { |o| o.puts line.to_json } }
  File.write(to, '')
  left = G_GROUND.keys.select { |k| only.nil? || k.start_with?(only) }
  name = nil; steps = nil; tool = nil; done = false; busy = false
  timer = UI.start_timer(0.25, true) do
    next if busy || done
    busy = true
    begin
      if name.nil?
        name = left.shift
        if name.nil?
          done = true
          model.select_tool(nil)
          UI.define_singleton_method(:messagebox, shown); Sketchup.define_singleton_method(:write_default, kept)
          put.({ 'done' => true })
          UI.stop_timer(timer)
        else
          model.select_tool(nil)
          model.start_operation('case', true); model.entities.clear!; g_scene(name); model.commit_operation
          view.camera = Sketchup::Camera.new(g_mm(10000, -15000, 30000), g_mm(10000, 5000, 0), Y_AXIS, false)
          view.camera.height = 13000.mm
          put.({ 'case' => name, 'before' => g_shape(model.entities) })
          steps = [[:take]] + G_GROUND[name]
        end
      elsif steps.empty?
        put.({ 'case' => name, 'after' => g_shape(model.entities), 'told' => told.dup })
        told.clear; name = nil
      else
        step = steps.shift
        if step[0] == :take
          tool = Sketchup::SandboxTools.const_get(G_HANDS[name[/^\w+/]]).new
          model.select_tool(tool)
        else
          g_step(view, tool, *step)
        end
      end
    rescue => e
      put.({ 'case' => name, 'error' => "#{e.class}: #{e.message}", 'at' => e.backtrace.to_a.reject { |l| l =~ /sandbox/i }.first(2), 'after' => g_shape(model.entities), 'told' => told.dup })
      told.clear; name = nil
    end
    busy = false
  end
  timer
end
