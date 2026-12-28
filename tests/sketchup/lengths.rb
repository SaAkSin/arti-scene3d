# Writes lengths as SketchUp shows them: load "lengths.rb"; g_fmt("lengths.jsonl")
require 'json'
def g_fmt(to)
  u = Sketchup.active_model.options['UnitsOptions']; old = {}; u.each { |k, v| old[k] = v }
  vals = [0, 0.04, 0.06, 0.4, 1, 3.175, 12.7, 25.4, 25.5, 299.9, 304.7, 304.8, 304.79, 1000, 1234.5678, 2438.4, 2500.05, 99999.96, 1234567.891, -12.7, -330.2, -1234.56]
  File.open(to, 'w') do |out|
    [[0,0],[0,1],[0,2],[0,3],[0,4],[1,0],[2,1],[3,0]].each do |f, l|
      [0, 1, 2, 3, 6].each do |p|
        [false, true].each do |s|
          begin
            u['LengthFormat'] = f; u['LengthUnit'] = l; u['LengthPrecision'] = p; u['SuppressUnitsDisplay'] = s
            out.puts [f, l, p, s ? 1 : 0, vals.map { |v| Sketchup.format_length(v.mm) }].to_json
          rescue => e
            out.puts [f, l, p, s ? 1 : 0, e.message].to_json
          end
        end
      end
    end
    out.puts old.to_json
  end
ensure
  old.each { |k, v| begin; u[k] = v; rescue; end } if old
end
