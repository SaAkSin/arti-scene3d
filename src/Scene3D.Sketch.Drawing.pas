{ A plan that lies in space to be traced: a picture, or the lines of a CAD file. It does not
  stick to the model. This unit only knows where it is. Dxf and Images read files. }
unit Scene3D.Sketch.Drawing;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Math, Scene3D.Geometry;

type
  { In units of the drawing: pixels of a picture, or millimeters of a CAD file. X goes to
    the right and Y up, from the lower left corner. }
  TDrawingLine = packed record
    X1, Y1, X2, Y2: Double;
    { Part of a circle, an arc or another round line }
    Round: LongBool;
  end;
  TDrawingLines = array of TDrawingLine;

  TDrawingPoint = packed record
    X, Y: Double;
  end;
  TDrawingPoints = array of TDrawingPoint;

  { Where a text has its place }
  TTextAlign = (taStart, taMiddle, taEnd);
  TTextStand = (tsBaseline, tsBottom, tsCenter, tsTop);

  TDrawingText = record
    { Lines end with #10. What follows #2 up to #3 is a number, and the letters after it are
      that much larger than those at the beginning. }
    Text: string;
    X, Y: Double;
    { As long as a capital letter is high, to its right and to its top }
    AcrossX, AcrossY, UpX, UpY: Double;
    Align: TTextAlign;
    Stand: TTextStand;
    { Longer lines are broken, unless it is 0. The width and the distance of the lines are in
      heights of a capital letter. }
    Wrap, Spacing: Double;
  end;
  TDrawingTexts = array of TDrawingText;

  { The arrays are never changed, so that copies of a drawing share them. }
  TSketchDrawing = record
    Name: string;
    { The file of a picture in the format PNG, JPEG or BMP. Empty for a CAD file. }
    Image: TBytes;
    Lines: TDrawingLines;
    { Of circles and arcs }
    Centers: TDrawingPoints;
    Texts: TDrawingTexts;
    Width, Height: Double;
    { Where the lower left corner is, and one unit to the right and up. These two have the
      same length and a right angle between them. }
    Origin, Across, Up: TVector3;
    Hidden, Selected: Boolean;
  end;

function DrawingPoint(const Drawing: TSketchDrawing; X, Y: Double): TVector3;
{ The other way round, for a point in the plane of the drawing }
procedure DrawingPlace(const Drawing: TSketchDrawing; const P: TVector3; out X, Y: Double);
function DrawingNormal(const Drawing: TSketchDrawing): TVector3;
{ How many millimeters one unit is }
function DrawingScale(const Drawing: TSketchDrawing): Double;
{ Whether the ray meets the drawing between its borders }
function RayMeetsDrawing(const Ray: TRay3; const Drawing: TSketchDrawing;
  out Distance: Double): Boolean;
{ Lays it on the ground with the lower left corner at the origin }
procedure LayDown(var Drawing: TSketchDrawing; Scale: Double);

implementation

function DrawingPoint(const Drawing: TSketchDrawing; X, Y: Double): TVector3;
begin
  Result := Add3(Drawing.Origin, Add3(Scale3(Drawing.Across, X), Scale3(Drawing.Up, Y)));
end;

procedure DrawingPlace(const Drawing: TSketchDrawing; const P: TVector3; out X, Y: Double);
var
  Way: TVector3;
begin
  Way := Sub3(P, Drawing.Origin);
  X := Dot3(Way, Drawing.Across) / Dot3(Drawing.Across, Drawing.Across);
  Y := Dot3(Way, Drawing.Up) / Dot3(Drawing.Up, Drawing.Up);
end;

function DrawingNormal(const Drawing: TSketchDrawing): TVector3;
begin
  Result := Normalize3(Cross3(Drawing.Across, Drawing.Up));
end;

function DrawingScale(const Drawing: TSketchDrawing): Double;
begin
  Result := Length3(Drawing.Across);
end;

function RayMeetsDrawing(const Ray: TRay3; const Drawing: TSketchDrawing;
  out Distance: Double): Boolean;
var
  X, Y: Double;
begin
  Result := RayMeetsPlane(Ray, Drawing.Origin, DrawingNormal(Drawing), Distance);
  if not Result then Exit;
  DrawingPlace(Drawing, PointOnRay(Ray, Distance), X, Y);
  Result := (X >= 0) and (Y >= 0) and (X <= Drawing.Width) and (Y <= Drawing.Height);
end;

procedure LayDown(var Drawing: TSketchDrawing; Scale: Double);
begin
  Drawing.Origin := Vector3(0, 0, 0);
  Drawing.Across := Vector3(Scale, 0, 0);
  Drawing.Up := Vector3(0, Scale, 0);
end;

end.
