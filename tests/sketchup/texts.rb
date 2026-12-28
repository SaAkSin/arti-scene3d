# Writes how SketchUp reads typed lengths, and how it writes areas and volumes. Each line has the
# settings and then what came out. ShapeCases does the same.
# load "texts.rb"; g_texts("texts.jsonl")
require 'json'
G_TYPED = ['1', '1.5', '1,5', '.5', '5.', '+5', '-5', '1e3', '1 000', '1,000', '', 'abc', '1m', '1 m', '1M',
           '1.2cm', '1CM', '1 mm', '-1m', '1km', '1yd', '1 yard', '3\'', '3\'6"', '3\' 6"', '3\'6', '3\'6 1/2"',
           '3\'-6"', '3\'-6 1/2"', '3 \'', '-3\'6"', '1/2', '1/2"', '6 1/2', '6 1/2"', '6-1/2"', '1 1/2\'', '0.5\'',
           '1\'6.5"', '1\'1\'', '12"6\'', '2ft', '2feet', '2 feet', '1 foot', '8in', '8inch', '8 inches', '8"',
           '1m20cm', '1m 20cm', '1m50', '5mm5', '1/2m', '1 1/2m', '1/0', '~ 5', '~5mm', '5mm,', '2*3', '2+3'].freeze
G_SPACES = [0, 0.004, 1, 12.5, 645.16, 1234.5678, 92903.04, 1e6, 12345678.9, 1e12, 1e13 / 3].freeze
def g_texts(to)
  u = Sketchup.active_model.options['UnitsOptions']
  old = {}; u.each { |k, v| old[k] = v }
  File.open(to, 'w') do |out|
    out.puts ['keys', old].to_json
    [[0, 0], [0, 1], [0, 2], [0, 3], [0, 4], [1, 0], [2, 1], [3, 0], [0, 5]].each do |f, l|
      u['LengthFormat'] = f; u['LengthUnit'] = l; u['LengthPrecision'] = 3
      read = G_TYPED.map { |t| begin; (t.to_l.to_f * 25.4).round(5); rescue => e; nil; end }
      out.puts ['typed', f, l, read].to_json
    end
    # Without decimal lengths, areas would be in inches whatever their unit is.
    u['LengthFormat'] = 0; u['LengthUnit'] = 2
    (0..5).each do |unit|
      [0, 1, 2, 3, 6].each do |digits|
        [false, true].each do |bare|
          begin
            u['SuppressUnitsDisplay'] = bare
            u['AreaUnit'] = unit; u['AreaPrecision'] = digits
            u['VolumeUnit'] = unit; u['VolumePrecision'] = digits
            out.puts ['area', unit, digits, bare ? 1 : 0, G_SPACES.map { |v| Sketchup.format_area(v / 25.4**2) }].to_json
            out.puts ['volume', unit, digits, bare ? 1 : 0, G_SPACES.map { |v| Sketchup.format_volume(v / 25.4**3) }].to_json
          rescue => e
            out.puts ['error', unit, digits, bare ? 1 : 0, e.message].to_json
          end
        end
      end
    end
    u['SuppressUnitsDisplay'] = false
    u['AreaUnit'] = 4; u['AreaPrecision'] = 2; u['VolumeUnit'] = 4; u['VolumePrecision'] = 2
    (0..3).each do |format|
      u['LengthFormat'] = format
      out.puts ['format', format, u['LengthUnit'], u['AreaUnit'], u['VolumeUnit'],
                G_SPACES.map { |v| [Sketchup.format_area(v / 25.4**2), Sketchup.format_volume(v / 25.4**3)] }].to_json
    end
    u['LengthFormat'] = 0; u['LengthUnit'] = 5
    [0, 2, 3, 6].each do |digits|
      u['LengthPrecision'] = digits
      out.puts ['yards', digits, [0, 1, 304.8, 914.4, 1000, -457.2, 123456.789].map { |v| Sketchup.format_length(v / 25.4) }].to_json
    end
    [0, 1, 2, 3].each do |digits|
      u['AnglePrecision'] = digits
      out.puts ['angle', digits, [0, 0.04, 1, 30, 33.3333, 89.96, 90, 180, 359.999, -45.5].map { |v| Sketchup.format_angle(v.degrees) }].to_json
    end
  end
ensure
  old.each { |k, v| begin; u[k] = v; rescue; end } if old
end
