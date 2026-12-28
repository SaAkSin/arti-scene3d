# Runs cases.txt in SketchUp and writes one line of JSON for each case. The model stays as it was.
# load "shapes.rb"; g_all("cases.txt", "answer.jsonl")
# ShapeCases.dpr does the same with our model, and compare.py shows the differences.
# A case that ends with "solid *" is one for each solid tool.
require 'json'
M = Sketchup.active_model unless defined?(M)
def g_pt(s); Geom::Point3d.new(*s.split(',').map { |v| v.to_f.mm }); end
def g_way(s); Geom::Transformation.translation(Geom::Vector3d.new(*s.split(',').map { |v| v.to_f.mm })); end
def g_near(list, p); list.min_by { |e| yield(e).distance(p) }; end
def g_face(ents, p)
  ents.grep(Sketchup::Face).find { |f| [1, 2, 4].include?(f.classify_point(p)) } or raise 'no face there'
end
def g_mid(e); Geom.linear_combination(0.5, e.start.position, 0.5, e.end.position); end
def g_poly(ents, pts, up)
  f = ents.add_face(pts) or return
  n = Geom::Vector3d.new(0, 0, 0)
  pts.each_index { |i| a = pts[i] - pts[0]; b = pts[(i + 1) % pts.size] - pts[0]; c = a.cross(b); n = n + c }
  f.reverse! if (f.normal.dot(n) > 0) != up
  f
end
def g_num(v); r = v.to_f.round(2); r == 0 ? 0.0 : r; end
def g_xyz(p); [g_num(p.x.to_mm), g_num(p.y.to_mm), g_num(p.z.to_mm)]; end
G_TOOLS = { 'shell' => :outer_shell, 'union' => :union, 'intersect' => :intersect,
            'subtract' => :subtract, 'trim' => :trim, 'split' => :split }
# What is in groups counts too, at its place in the world.
def g_dump(ents, way = Geom::Transformation.new)
  all = g_level(ents, way)
  ents.grep(Sketchup::Group).each do |g|
    inner = g_dump(g.entities, way * g.transformation)
    %w[edges faces paints].each { |k| all[k] = (all[k] + inner[k]).sort_by(&:to_s) }
    all['parts'] << [g.name, g_num([g.volume, 0].max * 25.4**3 / 1e6), g.material ? g.material.name : '']
  end
  all['parts'] = all['parts'].sort_by(&:to_s)
  all
end
def g_level(ents, way)
  at = ->(v) { g_xyz(v.position.transform(way)) }
  up = ->(f) { f.normal.transform(way).normalize }
  { 'edges' => ents.grep(Sketchup::Edge).map { |e| [[at.(e.start), at.(e.end)].sort, (e.soft? ? 's' : '') + (e.smooth? ? 'm' : '')] }.sort_by(&:to_s),
    'faces' => ents.grep(Sketchup::Face).map { |f| n = up.(f)
      [g_num(f.area * 645.16), [n.x, n.y, n.z].map { |v| g_num(v) }, f.loops.size, f.outer_loop.vertices.map { |v| at.(v) }.sort] }.sort_by(&:to_s),
    'paints' => ents.grep(Sketchup::Face).select { |f| f.material || f.back_material }.map { |f|
      [g_num(f.area * 645.16), up.(f).to_a.map { |v| g_num(v) }, f.material ? f.material.name : '',
       f.back_material ? f.back_material.name : ''] }.sort_by(&:to_s),
    'groups' => ents.grep(Sketchup::Group).size, 'parts' => [] }
end
def g_run(lines)
  root = M.entities; ents = root; group = nil; path = nil; groups = []
  lines.each do |line|
    w = line.split; v = w.shift
    case v
    when 'poly', 'polyr' then g_poly(ents, w.map { |s| g_pt(s) }, v == 'poly')
    when 'line'
      w.map { |s| g_pt(s) }.each_cons(2) { |a, b| e = ents.add_line(a, b); e.find_faces if e }
    when 'path' then path = ents.add_edges(w.map { |s| g_pt(s) })
    when 'circle'
      path = ents.add_circle(g_pt(w[0]), Geom::Vector3d.new(*w[1].split(',').map(&:to_f)), w[2].to_f.mm, w[3].to_i)
      ents.add_face(path)
    when 'post'
      up = Geom::Vector3d.new(*w[1].split(',').map(&:to_f))
      f = ents.add_face(ents.add_circle(g_pt(w[0]), up, w[2].to_f.mm, w[3].to_i))
      f.pushpull((f.normal.dot(up) < 0 ? -1 : 1) * w[4].to_f.mm)
    when 'box'
      a = g_pt(w[0]); b = g_pt(w[1])
      f = g_poly(ents, [a, [b.x, a.y, a.z], [b.x, b.y, a.z], [a.x, b.y, a.z]].map { |q| Geom::Point3d.new(*q.to_a) }, false)
      f.pushpull(-(b.z - a.z))
    when 'push' then g_face(ents, g_pt(w[0])).pushpull(w[1].to_f.mm)
    when 'follow' then r = g_face(ents, g_pt(w[0])).followme(path.select(&:valid?)); raise 'refused' unless r
    when 'erase' then ents.erase_entities(g_near(ents.grep(Sketchup::Edge), g_pt(w[0])) { |e| g_mid(e) })
    when 'paint'
      # A model can have a material of that color, which SketchUp would take instead.
      M.materials[w[1]] || M.materials.add(w[1]).tap { |m| m.color = w[1] }
      g_face(ents, g_pt(w[0])).material = M.materials[w[1]]
    when 'movev'
      p = g_pt(w[0]); e = g_near(ents.grep(Sketchup::Edge), p) { |x| [x.start, x.end].map(&:position).min_by { |q| q.distance(p) } }
      ents.transform_entities(g_way(w[1]), [[e.start, e.end].min_by { |x| x.position.distance(p) }])
    when 'movee' then ents.transform_entities(g_way(w[1]), [g_near(ents.grep(Sketchup::Edge), g_pt(w[0])) { |e| g_mid(e) }])
    when 'movef' then ents.transform_entities(g_way(w[1]), [g_face(ents, g_pt(w[0]))])
    when 'turnf'
      t = Geom::Transformation.rotation(g_pt(w[1]), Geom::Vector3d.new(*w[2].split(',').map(&:to_f)), w[3].to_f.degrees)
      ents.transform_entities(t, [g_face(ents, g_pt(w[0]))])
    when 'sizef' then ents.transform_entities(Geom::Transformation.scaling(g_pt(w[1]), w[2].to_f), [g_face(ents, g_pt(w[0]))])
    when 'flip' then g_face(ents, g_pt(w[0])).reverse!
    when 'eraseface' then g_face(ents, g_pt(w[0])).erase!
    when 'group' then group = root.add_group; ents = group.entities
    when 'end'
      group.material = M.materials[w[0]] || M.materials.add(w[0]).tap { |m| m.color = w[0] } if w[0]
      groups << group; ents = root
    when 'turng'
      group.transform!(Geom::Transformation.rotation(g_pt(w[0]), Geom::Vector3d.new(*w[1].split(',').map(&:to_f)), w[2].to_f.degrees))
    when 'solid'
      r = groups[-2].send(G_TOOLS[w[0]], groups[-1])
      raise 'refused' unless r
    when 'explode' then group.explode
    when 'meet'
      t = Geom::Transformation.new
      ents.intersect_with(false, t, ents, t, true, ents.to_a)
    end
  end
  g_dump(root)
end
def g_all(from, to)
  cases = []; File.readlines(from, encoding: 'UTF-8').each { |l| l = l.strip; l.start_with?('case ') ? cases << [l[5..-1], []] : (cases[-1][1] << l unless l.empty?) }
  cases = cases.flat_map do |name, lines|
    next [[name, lines]] unless lines[-1] == 'solid *'
    G_TOOLS.keys.map { |t| [name + '-' + t, lines[0..-2] + ['solid ' + t]] }
  end
  File.open(to, 'w') do |out|
    cases.each do |name, lines|
      M.start_operation('geo', true)
      begin
        M.entities.clear!
        r = g_run(lines)
      rescue => e
        r = { 'error' => e.message }
      end
      M.abort_operation
      out.puts({ 'case' => name }.merge(r).to_json)
    end
  end
  cases.size
end
