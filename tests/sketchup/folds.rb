# Moves the corners of the faces in folds.jsonl in SketchUp and writes how each face folds, as one
# line of JSON with the numbers of the corners. The model stays as it was.
# load "folds.rb"; g_folds("folds.jsonl", "answer.jsonl")
require 'json'
M = Sketchup.active_model unless defined?(M)
# As a number: SketchUp says that a Length as small as this is the same as any other.
def g_corner(list, p); list.index { |q| q.distance(p).to_f < 0.01.mm.to_f } || -1; end
def g_loops(face, list)
  outer = face.outer_loop
  [outer, *(face.loops - [outer])].map { |l| l.vertices.map { |v| g_corner(list, v.position) } }
end
def g_mesh(face, list)
  mesh = face.mesh(0)
  mesh.polygons.map { |t| t.map { |i| g_corner(list, mesh.point_at(i.abs)) } }
end
def g_fold(ents, data)
  loops = data['loops'].map { |l| l.map { |p| Geom::Point3d.new(*p.map(&:mm)) } }
  face = ents.add_face(loops[0])
  loops[1..-1].each { |l| ents.add_face(l).erase! }
  old = loops.flatten(1)
  ways = data['ways'].map { |w| Geom::Vector3d.new(*w.map(&:mm)) }
  answer = { 'normal' => face.normal.to_a.map { |v| v.round(3) }, 'loops' => g_loops(face, old),
             'mesh' => g_mesh(face, old) }
  vertices = face.vertices
  taken = vertices.map { |v| [v, ways[g_corner(old, v.position)]] }.select { |_, w| w.length > 0 }
  ents.transform_by_vectors(taken.map(&:first), taken.map(&:last))
  now = old.each_index.map { |i| ways[i].length > 0 ? old[i] + ways[i] : old[i] }
  answer.merge('faces' => ents.grep(Sketchup::Face).map { |f| g_loops(f, now) })
end
def g_folds(from, to)
  count = 0
  File.open(to, 'w') do |out|
    File.readlines(from).each do |line|
      data = JSON.parse(line)
      M.start_operation('folds', true)
      begin
        M.entities.clear!
        r = g_fold(M.entities, data)
      rescue => e
        r = { 'error' => e.message }
      end
      M.abort_operation
      out.puts({ 'name' => data['name'] }.merge(r).to_json)
      count += 1
    end
  end
  count
end
