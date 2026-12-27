{ Where a photo was taken from. Four bars lie on edges in it, two along the red axis and two
  along the green one. The bars of a pair meet where the axis vanishes, and both of these points
  together tell how the camera was held and how much it saw. Where the origin is seen, and how
  large something there is, comes from the user. The middle of the photo is where the camera
  looked to, so it must not be a part of a larger one. }
unit Scene3D.Sketch.Match;

{$mode delphi}{$H+}

interface

uses
  Math, Scene3D.Geometry, Scene3D.Sketch.Look;

type
  TMatchView = record
    { How wide the photo is, when it is 1 high }
    Ratio: Double;
    { How far the eye is from it then }
    Focal: Double;
    { Where the axes go, as seen by the camera: to the right, up, and toward the viewer. Each
      has the length 1. }
    Ways: array[0..2] of TVector3;
    { Where the origin is seen }
    Origin: TMatchPoint;
    { How much the photo is high at the origin. Less than zero when that is behind the eye. }
    Size: Double;
  end;

function MatchPoint(X, Y: Double): TMatchPoint;
{ A photo of a corner that is seen from outside, for a start }
function UsualView(Ratio: Double): TMatchView;
{ Takes over what the bars tell. The origin stays where it is in the photo, and as large. False
  when the bars fit no camera, and then the view stays as it was. The blue axis always goes up
  in the photo, and the red one goes to the side to which it went before. }
function TurnToBars(var View: TMatchView; const Bars: TMatchBars): Boolean;
{ Bars that fit the view }
function BarsOf(const View: TMatchView): TMatchBars;
{ Whether these do }
function BarsFit(const View: TMatchView; const Bars: TMatchBars): Boolean;
{ Where an axis vanishes. False when it stays parallel to the photo. }
function VanishingOf(const View: TMatchView; Axis: Integer; out Point: TMatchPoint): Boolean;
{ How far along an axis a place in the photo is. False when it does not lead there. }
function AlongAxis(const View: TMatchView; Axis: Integer; const Point: TMatchPoint;
  out Distance: Double): Boolean;
{ Changes how large everything is, so that a place in the photo, which is on an axis, is so far
  from the origin. False when the axis does not lead there. }
function MeasureView(var View: TMatchView; Axis: Integer; const Point: TMatchPoint;
  Distance: Double): Boolean;
{ Where a place on an axis is seen. False when it is behind the eye. }
function PlaceOnAxis(const View: TMatchView; Axis: Integer; Distance: Double;
  out Point: TMatchPoint): Boolean;
{ Axes is where the axes are in the world. }
function CameraOf(const View: TMatchView; const Axes: TPlace3): TSketchCamera;
{ The view of a camera that has perspective }
function ViewOf(const Camera: TSketchCamera; const Axes: TPlace3; Ratio: Double): TMatchView;
{ How a photo falls on the world from its camera, as the map of a texture }
function PhotoMap(const Camera: TSketchCamera): TArray<Double>;

implementation

const
  { Fields of view outside of these are none of a real photo: 3 and 150 degrees }
  MostFocal = 19;
  LeastFocal = 0.134;

type
  { With a Z of 0 it is a direction }
  TFlat3 = TVector3;

function MatchPoint(X, Y: Double): TMatchPoint;
begin
  Result.X := X;
  Result.Y := Y;
end;

{ From the middle of the photo }
function Centered(const View: TMatchView; const P: TMatchPoint): TFlat3;
begin
  Result := Vector3(P.X - View.Ratio / 2, P.Y - 0.5, 1);
end;

{ Where two bars meet, or in which direction they never do }
function Meeting(const View: TMatchView; const A, B: TMatchBar; out Point: TFlat3): Boolean;
var
  P, Q: TFlat3;
  Size: Double;
begin
  P := Cross3(Centered(View, A[0]), Centered(View, A[1]));
  Q := Cross3(Centered(View, B[0]), Centered(View, B[1]));
  Result := (Hypot(P.X, P.Y) > 1e-9) and (Hypot(Q.X, Q.Y) > 1e-9);
  if not Result then Exit;
  Point := Cross3(Normalize3(P), Normalize3(Q));
  Size := Length3(Point);
  { Both on one line }
  Result := Size > 1e-9;
  if not Result then Exit;
  Point := Scale3(Point, 1 / Size);
  if Abs(Point.Z) < 1e-6 then Point.Z := 0;
end;

function TurnToBars(var View: TMatchView; const Bars: TMatchBars): Boolean;
var
  Red, Green, X, Y, Z: TVector3;
  Focal, Across: Double;
begin
  Result := Meeting(View, Bars[0], Bars[1], Red) and Meeting(View, Bars[2], Bars[3], Green);
  if not Result then Exit;
  { The lines of sight to both points have a right angle between them. }
  Across := Red.X * Green.X + Red.Y * Green.Y;
  Focal := View.Focal;
  if (Red.Z <> 0) and (Green.Z <> 0) then
  begin
    Focal := -Across / (Red.Z * Green.Z);
    if Focal <= 0 then Exit(False);
    Focal := Sqrt(Focal);
    if (Focal > MostFocal) or (Focal < LeastFocal) then Exit(False);
  end
  { Then the photo does not tell how much the camera saw. }
  else if Abs(Across) > 0.02 * Hypot(Red.X, Red.Y) * Hypot(Green.X, Green.Y) then
    Exit(False);
  X := Normalize3(Vector3(Red.X, Red.Y, -Red.Z * Focal));
  if Dot3(X, View.Ways[0]) < 0 then X := Scale3(X, -1);
  Y := Normalize3(Vector3(Green.X, Green.Y, -Green.Z * Focal));
  Z := Cross3(X, Y);
  if Length3(Z) < 1e-6 then Exit(False);
  Z := Normalize3(Z);
  { Straight from above nothing goes up. }
  if (Abs(Z.Y) < 1e-6) and (Dot3(Z, View.Ways[2]) < 0) or (Z.Y <= -1e-6) then
    Z := Scale3(Z, -1);
  View.Ways[0] := X;
  View.Ways[1] := Cross3(Z, X);
  View.Ways[2] := Z;
  View.Focal := Focal;
end;

function UsualView(Ratio: Double): TMatchView;
const
  { Where the axes vanish at both sides of the middle, and how high }
  Away = 1.15;
  High = 0.17;
var
  Bars: TMatchBars;

  procedure Lay(First: Integer; const Lower, Upper, Vanishing: TMatchPoint);
  begin
    Bars[First][0] := Lower;
    Bars[First][1] := Vanishing;
    Bars[First + 1][0] := Upper;
    Bars[First + 1][1] := Vanishing;
  end;

begin
  Result := Default(TMatchView);
  Result.Ratio := Ratio;
  Result.Focal := 1;
  Result.Ways[0] := Vector3(1, 0, -1);
  Result.Origin := MatchPoint(Ratio / 2, 0.3);
  Result.Size := 5000;
  Lay(0, MatchPoint(Ratio / 2, 0.2), MatchPoint(Ratio / 2, 0.8),
    MatchPoint(Ratio / 2 + Away, 0.5 + High));
  Lay(2, MatchPoint(Ratio / 2, 0.2), MatchPoint(Ratio / 2, 0.8),
    MatchPoint(Ratio / 2 - Away, 0.5 + High));
  TurnToBars(Result, Bars);
end;

{ The way to where an axis vanishes, in heights of the photo, and how far that is. The way does
  not depend on whether the axis goes there or comes from there. }
function WayToVanishing(const View: TMatchView; Axis: Integer; const From: TFlat3;
  out Distance: Double): TFlat3;
var
  Way: TVector3;
  Size: Double;
begin
  Way := View.Ways[Axis];
  Result := Vector3(View.Focal * Way.X + From.X * Way.Z, View.Focal * Way.Y + From.Y * Way.Z, 0);
  Size := Length3(Result);
  Distance := 0;
  if Size < 1e-12 then Exit(Vector3(1, 0, 0));
  Distance := 1e9;
  if Abs(Way.Z) > 1e-9 then Distance := Min(Distance, Size / Abs(Way.Z));
  if Way.Z > 0 then Size := -Size;
  Result := Scale3(Result, 1 / Size);
end;

function BarsOf(const View: TMatchView): TMatchBars;
const
  { Half as long as a bar }
  Reach = 0.15;
var
  Axis, I, Side: Integer;
  Middle, Way: TFlat3;
  Point: TMatchPoint;
  Far, Half: Double;
begin
  { Both pairs would lie on each other when the axes vanish on the same side. }
  Side := 1;
  if VanishingOf(View, 0, Point) then
  begin
    if Point.X < View.Ratio / 2 then Side := -1;
  end
  else if VanishingOf(View, 1, Point) and (Point.X > View.Ratio / 2) then
    Side := -1;
  for Axis := 0 to 1 do
    for I := 0 to 1 do
    begin
      Middle := Vector3(View.Ratio * 0.22 * Side, 0.2 - 0.4 * I, 1);
      Way := WayToVanishing(View, Axis, Middle, Far);
      Half := Max(Min(Reach, Far * 0.4), 0.01);
      Result[Axis * 2 + I][0] := MatchPoint(Middle.X - Way.X * Half + View.Ratio / 2,
        Middle.Y - Way.Y * Half + 0.5);
      Result[Axis * 2 + I][1] := MatchPoint(Middle.X + Way.X * Half + View.Ratio / 2,
        Middle.Y + Way.Y * Half + 0.5);
      if I = 1 then Side := -Side;
    end;
end;

function BarsFit(const View: TMatchView; const Bars: TMatchBars): Boolean;
var
  I: Integer;
  A, B, Bar, Way: TFlat3;
  Far: Double;
begin
  Result := True;
  for I := 0 to 3 do
  begin
    A := Centered(View, Bars[I][0]);
    B := Centered(View, Bars[I][1]);
    Bar := Sub3(B, A);
    Way := WayToVanishing(View, I div 2, Scale3(Add3(A, B), 0.5), Far);
    if (Length3(Bar) < 1e-6) or (Length3(Cross3(Normalize3(Bar), Way)) > 0.01) then
      Exit(False);
  end;
end;

function VanishingOf(const View: TMatchView; Axis: Integer; out Point: TMatchPoint): Boolean;
var
  Way: TVector3;
begin
  Way := View.Ways[Axis];
  Result := Abs(Way.Z) > 1e-6;
  Point := MatchPoint(0, 0);
  if Result then
    Point := MatchPoint(-View.Focal * Way.X / Way.Z + View.Ratio / 2,
      -View.Focal * Way.Y / Way.Z + 0.5);
end;

{ Where the origin is, seen from the eye }
function OriginOf(const View: TMatchView): TVector3;
begin
  Result := Centered(View, View.Origin);
  Result.Z := -View.Focal;
  Result := Scale3(Result, View.Size);
end;

function AlongAxis(const View: TMatchView; Axis: Integer; const Point: TMatchPoint;
  out Distance: Double): Boolean;
var
  Origin, Way, Line: TVector3;
  Far, Along, Under: Double;
begin
  Distance := 0;
  Origin := OriginOf(View);
  Way := View.Ways[Axis];
  { How the axis goes in the photo, at the origin }
  Line := Vector3(Origin.X * Way.Z - Way.X * Origin.Z, Origin.Y * Way.Z - Way.Y * Origin.Z, 0);
  Result := (View.Size > 0) and (Length3(Line) > 1e-6 * View.Size);
  if not Result then Exit;
  Line := Normalize3(Line);
  { The point of the line that is nearest to the place }
  Along := Dot3(Centered(View, Point), Line) - Dot3(Centered(View, View.Origin), Line);
  Line := Add3(Centered(View, View.Origin), Scale3(Line, Along));
  { Every point of the axis is Origin + Distance * Way, and lies there when it is a multiple
    of the line of sight. }
  if Abs(Way.X * View.Focal + Line.X * Way.Z) > Abs(Way.Y * View.Focal + Line.Y * Way.Z) then
  begin
    Under := Way.X * View.Focal + Line.X * Way.Z;
    Far := -(Origin.X * View.Focal + Line.X * Origin.Z);
  end
  else
  begin
    Under := Way.Y * View.Focal + Line.Y * Way.Z;
    Far := -(Origin.Y * View.Focal + Line.Y * Origin.Z);
  end;
  Result := Abs(Under) > 1e-9;
  if not Result then Exit;
  Distance := Far / Under;
  { Behind the eye }
  Result := Origin.Z + Distance * Way.Z < 0;
end;

function MeasureView(var View: TMatchView; Axis: Integer; const Point: TMatchPoint;
  Distance: Double): Boolean;
var
  Now: Double;
begin
  Result := (Distance > 0) and AlongAxis(View, Axis, Point, Now) and
    (Abs(Now) > 1e-6 * View.Size);
  if Result then View.Size := EnsureRange(View.Size * Distance / Abs(Now), 1e-2, 1e9);
end;

function PlaceOnAxis(const View: TMatchView; Axis: Integer; Distance: Double;
  out Point: TMatchPoint): Boolean;
var
  P: TVector3;
begin
  P := Add3(OriginOf(View), Scale3(View.Ways[Axis], Distance));
  Result := P.Z < -1e-6;
  Point := MatchPoint(0, 0);
  if Result then
    Point := MatchPoint(-View.Focal * P.X / P.Z + View.Ratio / 2,
      -View.Focal * P.Y / P.Z + 0.5);
end;

function CameraOf(const View: TMatchView; const Axes: TPlace3): TSketchCamera;
var
  Eye, Origin: TVector3;

  { From what the camera sees to the axes, and from there to the world }
  function InWorld(const V: TVector3): TVector3;
  begin
    Result := Vector3(Dot3(V, View.Ways[0]), Dot3(V, View.Ways[1]), Dot3(V, View.Ways[2]));
    Result := Add3(Scale3(Axes.X, Result.X), Add3(Scale3(Axes.Y, Result.Y),
      Scale3(Axes.Z, Result.Z)));
  end;

begin
  Result := Default(TSketchCamera);
  Result.Known := True;
  Origin := OriginOf(View);
  Eye := Sub3(Axes.Origin, InWorld(Origin));
  Result.Eye := Eye;
  Result.Target := Add3(Eye, InWorld(Vector3(0, 0, -Max(Abs(Origin.Z), 1))));
  Result.Up := InWorld(Vector3(0, 1, 0));
  Result.FieldOfView := RadToDeg(2 * ArcTan(0.5 / View.Focal));
  Result.Ratio := View.Ratio;
end;

{ To the right, up and toward the viewer }
procedure GetCamera(const Camera: TSketchCamera; out Right, Up, Back: TVector3);
var
  Real: TCamera3D;
begin
  Real := TCamera3D.Create;
  try
    PutCamera(Camera, Real);
    Right := Real.Right;
    Up := Real.Up;
    Back := Scale3(Real.Forward, -1);
  finally
    Real.Free;
  end;
end;

function FocalOf(const Camera: TSketchCamera): Double;
begin
  Result := 0.5 / Tan(DegToRad(Camera.FieldOfView) / 2);
end;

function ViewOf(const Camera: TSketchCamera; const Axes: TPlace3; Ratio: Double): TMatchView;
var
  Right, Up, Back, Origin: TVector3;

  function Seen(const V: TVector3): TVector3;
  begin
    Result := Vector3(Dot3(V, Right), Dot3(V, Up), Dot3(V, Back));
  end;

begin
  GetCamera(Camera, Right, Up, Back);
  Result.Ratio := Ratio;
  Result.Focal := FocalOf(Camera);
  Result.Ways[0] := Seen(Axes.X);
  Result.Ways[1] := Seen(Axes.Y);
  Result.Ways[2] := Seen(Axes.Z);
  Origin := Seen(Sub3(Axes.Origin, Camera.Eye));
  { It cannot be beside the eye, where it would be seen nowhere. }
  if Abs(Origin.Z) < 1 then Origin.Z := -1;
  Result.Size := -Origin.Z / Result.Focal;
  Result.Origin := MatchPoint(Origin.X / Result.Size + Ratio / 2, Origin.Y / Result.Size + 0.5);
end;

function PhotoMap(const Camera: TSketchCamera): TArray<Double>;
var
  Right, Up, Back: TVector3;
  Focal: Double;

  procedure Row(Index: Integer; const Way: TVector3; Factor: Double);
  var
    All: TVector3;
  begin
    { Half of the depth more, because the picture begins at its corner }
    All := Scale3(Way, Factor);
    if Index < 2 then All := Sub3(All, Scale3(Back, 0.5));
    Result[Index * 4] := All.X;
    Result[Index * 4 + 1] := All.Y;
    Result[Index * 4 + 2] := All.Z;
    Result[Index * 4 + 3] := -Dot3(All, Camera.Eye);
  end;

begin
  GetCamera(Camera, Right, Up, Back);
  Focal := FocalOf(Camera);
  Result := nil;
  SetLength(Result, 12);
  Row(0, Right, Focal / Camera.Ratio);
  Row(1, Up, Focal);
  Row(2, Back, -1);
end;

end.
