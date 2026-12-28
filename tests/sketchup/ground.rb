# Lets a person, or something that clicks, use the sandbox tools on prepared ground, and writes what
# came out. Each case is drawn as soon as the one before is done: use the tool, then the arrow.
# load "ground.rb"; g_ground("ground.jsonl") in an empty model
# All cases are seen from above, 20 m wide, with the origin at the lower left.
require 'json'
G_CASES = %w[contours-rings contours-open contours-island contours-peak contours-flat
             grid-even grid-uneven
             smoove-point smoove-edge smoove-down smoove-selected smoove-far
             stamp-box stamp-wide stamp-slope stamp-turned stamp-round stamp-high
             drape-line drape-curve drape-outside drape-slope
             detail-all detail-face detail-edge detail-two detail-smooth
             flip-slope flip-flat].freeze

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
  when /^smoove/
    g = g_plain(e, 3000, 1000, 12, 8) { 0 }
    chosen = [g]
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

def g_ground(to, cases = G_CASES)
  m = Sketchup.active_model
  left = cases.dup; name = nil; first = nil; quiet = nil; since = 0
  start = lambda do
    m.start_operation('case', true)
    m.entities.clear!
    name = left.shift
    if name
      g_scene(name)
      m.active_view.camera = Sketchup::Camera.new(g_mm(10000, 5000, 50000), g_mm(10000, 5000, 0), Y_AXIS, false)
      m.active_view.camera.height = 11000.mm
    end
    m.commit_operation
    Sketchup.status_text = name.to_s
    first = quiet = g_shape(m.entities).to_json
    since = 0
    v = m.active_view
    File.open(to, 'a') { |o| o.puts({ 'case' => name, 'size' => [v.vpwidth, v.vpheight], 'before' => JSON.parse(first) }.to_json) } if name
  end
  m.select_tool(nil)
  start.call
  timer = UI.start_timer(0.7, true) do
    begin
      now = g_shape(m.entities).to_json
      since = now == quiet ? since + 1 : 0
      quiet = now
      if name && now != first && since >= 1 && m.tools.active_tool_id == 21022
        File.open(to, 'a') { |o| o.puts({ 'case' => name, 'after' => JSON.parse(now) }.to_json) }
        start.call
      end
      UI.stop_timer(timer) unless name
    rescue => e
      File.open(to, 'a') { |o| o.puts({ 'case' => name, 'error' => e.message }.to_json) }
      UI.stop_timer(timer)
    end
  end
  timer
end
