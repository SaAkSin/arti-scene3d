{ Guides to draw by, and dimensions that say how long something is. They are no edges, and
  nothing sticks to them. Nothing here draws. }
unit Scene3D.Sketch.Notes;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Math, Scene3D.Geometry, Scene3D.Sketch.Units;

type
  PVector3 = ^TVector3;

  TSketchGuide = record
    { A line from A to B, or a single point when both are the same }
    A, B: TVector3;
    { It goes on in both directions. }
    Endless: Boolean;
    { Only its line is drawn, without a cross at its end. }
    Plain: Boolean;
    { Its line has dots instead of dashes. }
    Dotted: Boolean;
    Hidden: Boolean;
    Tag: Integer;
    { Its tag is hidden. The model keeps this up to date. }
    Off: Boolean;
    Selected: Boolean;
    Dead: Boolean;
    { The numbers of the scenes that hide it }
    HiddenIn: TArray<Integer>;
  end;
  TSketchGuides = array of TSketchGuide;

  { A label measures nothing. It only has a text for a point. }
  TSizeKind = (zkLength, zkRadius, zkDiameter, zkLabel);

  { What the lines of a dimension or label end with }
  TSizeEnds = (seArrow, seOpenArrow, seSlash, seDot, seNone);

  { The usual one when all of it is empty }
  TNoteFont = record
    Name: string;
    { 12 are the usual size. }
    Points: Double;
    Bold, Italic: Boolean;
    { For a text that gets smaller with what it belongs to: how high it is in the model }
    Height: Double;
  end;

  TSketchSize = record
    Kind: TSizeKind;
    Ends: TSizeEnds;
    { What is measured. A radius begins at the center. For a label both are its point. }
    A, B: TVector3;
    { A length is only measured in this direction. Zero is the one from A to B. }
    Axis: TVector3;
    { From A to its end of the line with the arrows, across what is measured. For a circle
      and a label from B to the text. Zero for a label that has no line. }
    Way: TVector3;
    { A label that always is at the same place of the picture, over everything else. The place
      goes from 0 to 1, from the left and from the top. }
    Fixed: Boolean;
    FixedX, FixedY: Double;
    { In place of the length. In it <> stands for the length. Only a label can have more
      than one line, with #10 between them. }
    Text: string;
    Font: TNoteFont;
    { The text of a length lies beside the line and in the plane of the lines. Otherwise it is
      in a gap of the line and looks at the camera. }
    Along: Boolean;
    { The material whose color it has, or 0 }
    Paint: Integer;
    Hidden: Boolean;
    Tag: Integer;
    { As for a guide }
    Off: Boolean;
    Selected: Boolean;
    Dead: Boolean;
    HiddenIn: TArray<Integer>;
  end;
  TSketchSizes = array of TSketchSize;
  PSketchSize = ^TSketchSize;

function NewGuide(const A, B: TVector3; Endless: Boolean): TSketchGuide;
{ With the length 1, or zero for a point }
function GuideWay(const Guide: TSketchGuide): TVector3;
function IsGuidePoint(const Guide: TSketchGuide): Boolean;
function MovedGuide(const Guide: TSketchGuide; const Place: TPlace3): TSketchGuide;

{ The direction that is measured, with the length 1 }
function SizeWay(const Size: TSketchSize): TVector3;
function SizeValue(const Size: TSketchSize): Double;
function SizeText(const Size: TSketchSize; const Units: TSketchUnits): string;
{ The line with the arrows. For a circle it is what is measured. }
procedure SizeLine(const Size: TSketchSize; out P, Q: TVector3);
{ The line is across what is measured again, as far away as before. }
procedure StraightenSize(var Size: TSketchSize);
{ All of it goes to another place. }
function MovedSize(const Size: TSketchSize; const Place: TPlace3): TSketchSize;
function NewLabel(const Point, Way: TVector3; const Text: string): TSketchSize;
{ A label at a place of the picture, from 0 to 1 }
function NewFixedLabel(X, Y: Double; const Text: string): TSketchSize;
{ The dimension between two points whose line is at the mouse. Of the directions and planes
  that are possible, it takes the one where the mouse is closest to the middle of what is
  measured. With Lock the line goes away along that axis, from 1 to 3. When At is not nil,
  the line goes through that point. }
function AimSize(const A, B: TVector3; const Ray: TRay3; Lock: Integer;
  At: PVector3 = nil): TSketchSize;

implementation

const
  Axes: array[1..3] of TVector3 = ((X: 1; Y: 0; Z: 0), (X: 0; Y: 1; Z: 0), (X: 0; Y: 0; Z: 1));
  { As in SketchModel }
  SamePoint = 0.001;

function NewGuide(const A, B: TVector3; Endless: Boolean): TSketchGuide;
begin
  Result := Default(TSketchGuide);
  Result.A := A;
  Result.B := B;
  Result.Endless := Endless and (Length3(Sub3(B, A)) > SamePoint);
end;

function IsGuidePoint(const Guide: TSketchGuide): Boolean;
begin
  Result := Length3(Sub3(Guide.B, Guide.A)) <= SamePoint;
end;

function GuideWay(const Guide: TSketchGuide): TVector3;
begin
  Result := Vector3(0, 0, 0);
  if not IsGuidePoint(Guide) then
    Result := Normalize3(Sub3(Guide.B, Guide.A));
end;

function MovedGuide(const Guide: TSketchGuide; const Place: TPlace3): TSketchGuide;
begin
  Result := Guide;
  Result.A := PlacePoint(Place, Guide.A);
  Result.B := PlacePoint(Place, Guide.B);
end;

function SizeWay(const Size: TSketchSize): TVector3;
begin
  if (Size.Kind = zkLength) and (Length3(Size.Axis) > 0.5) then
    Result := Size.Axis
  else
    Result := Normalize3(Sub3(Size.B, Size.A));
end;

function SizeValue(const Size: TSketchSize): Double;
begin
  Result := Abs(Dot3(Sub3(Size.B, Size.A), SizeWay(Size)));
end;

function NewLabel(const Point, Way: TVector3; const Text: string): TSketchSize;
begin
  Result := Default(TSketchSize);
  Result.Kind := zkLabel;
  Result.A := Point;
  Result.B := Point;
  Result.Way := Way;
  Result.Text := Text;
end;

function NewFixedLabel(X, Y: Double; const Text: string): TSketchSize;
begin
  Result := NewLabel(Vector3(0, 0, 0), Vector3(0, 0, 0), Text);
  Result.Fixed := True;
  Result.FixedX := X;
  Result.FixedY := Y;
end;

function SizeText(const Size: TSketchSize; const Units: TSketchUnits): string;
const
  Signs: array[TSizeKind] of string = ('', 'R ', 'Ø ', '');
begin
  if Size.Kind = zkLabel then Exit(Size.Text);
  Result := Signs[Size.Kind] + PlainLengthText(SizeValue(Size), Units);
  if Size.Text <> '' then
    Result := StringReplace(Size.Text, '<>', Result, [rfReplaceAll]);
end;

procedure SizeLine(const Size: TSketchSize; out P, Q: TVector3);
var
  Way: TVector3;
begin
  P := Size.A;
  Q := Size.B;
  if Size.Kind <> zkLength then Exit;
  Way := SizeWay(Size);
  P := Add3(Size.A, Size.Way);
  Q := Add3(P, Scale3(Way, Dot3(Sub3(Size.B, Size.A), Way)));
end;

procedure StraightenSize(var Size: TSketchSize);
var
  Way, Straight: TVector3;
begin
  if Size.Kind <> zkLength then Exit;
  Way := SizeWay(Size);
  Straight := Sub3(Size.Way, Scale3(Way, Dot3(Size.Way, Way)));
  { Along what is measured now there is no better way than none. }
  if Length3(Straight) > Length3(Size.Way) * 1e-6 then
    Straight := Scale3(Normalize3(Straight), Length3(Size.Way));
  Size.Way := Straight;
end;

function MovedSize(const Size: TSketchSize; const Place: TPlace3): TSketchSize;
begin
  Result := Size;
  if Size.Fixed then Exit;
  Result.A := PlacePoint(Place, Size.A);
  Result.B := PlacePoint(Place, Size.B);
  Result.Way := PlaceVector(Place, Size.Way);
  if Length3(Size.Axis) > 0.5 then
    Result.Axis := Normalize3(PlaceVector(Place, Size.Axis));
  StraightenSize(Result);
end;

function AimSize(const A, B: TVector3; const Ray: TRay3; Lock: Integer;
  At: PVector3): TSketchSize;
var
  All, Aligned, Level: TVector3;
  Best: Double;
  I, J: Integer;

  procedure Offer(const Along, Axis, Away: TVector3; Less: Double);
  var
    Extent, Way, Far, Score: Double;
    P, Normal: TVector3;
  begin
    if (Lock > 0) and (Length3(Cross3(Away, Axes[Lock])) > 1e-6) then Exit;
    Extent := Dot3(All, Along);
    Normal := Cross3(Along, Away);
    { Seen from its side a plane tells nothing. }
    if (Abs(Dot3(Normal, Ray.Direction)) < 0.05) or
      not RayMeetsPlane(Ray, A, Normal, Way) then Exit;
    P := Sub3(PointOnRay(Ray, Way), A);
    Score := Abs(Dot3(P, Along) / Extent - 0.5) - Less;
    if Score >= Best then Exit;
    Best := Score;
    Far := Dot3(P, Away);
    if At <> nil then
      Far := Dot3(Sub3(At^, A), Away);
    Result.Axis := Axis;
    Result.Way := Scale3(Away, Far);
  end;

begin
  Result := Default(TSketchSize);
  Result.A := A;
  Result.B := B;
  All := Sub3(B, A);
  if Length3(All) <= SamePoint then Exit;
  Aligned := Normalize3(All);
  Best := MaxDouble;
  Level := Cross3(Vector3(0, 0, 1), Aligned);
  if Length3(Level) < 1e-6 then
  begin
    Offer(Aligned, Vector3(0, 0, 0), Axes[1], 0.15);
    Offer(Aligned, Vector3(0, 0, 0), Axes[2], 0.15);
  end
  else
  begin
    Level := Normalize3(Level);
    Offer(Aligned, Vector3(0, 0, 0), Level, 0.15);
    Offer(Aligned, Vector3(0, 0, 0), Cross3(Aligned, Level), 0.15);
  end;
  { Along an axis, when the points are not one after the other there }
  for I := 1 to 3 do
  begin
    if (Abs(Dot3(Aligned, Axes[I])) < 1e-4) or (Abs(Dot3(Aligned, Axes[I])) > 1 - 1e-9) then
      Continue;
    for J := 1 to 3 do
      if J <> I then
        Offer(Axes[I], Axes[I], Axes[J], 0);
  end;
end;

end.
