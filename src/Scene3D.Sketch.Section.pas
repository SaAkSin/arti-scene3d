{ A section plane: what lies behind it, seen along its arrows, stays, and the rest is not
  shown. It cuts the model or the part that it is in, where only one cuts at a time. This unit only knows where it is. Cut finds what
  the plane goes through, and SectionShow draws the plane itself. }
unit Scene3D.Sketch.Section;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Math, Scene3D.Geometry, Scene3D.Sketch.Hatch;

type
  TSketchSection = record
    { Another one for each plane of a model. A view tells with it which ones cut. }
    Number: Integer;
    Name: string;
    { A few letters that are drawn at the corners }
    Symbol: string;
    { Some point in it }
    Origin: TVector3;
    { To the side that stays, with the length 1 }
    Normal: TVector3;
    Hidden, Selected, Dead: Boolean;
    { As those of a face }
    Tag: Integer;
    Off: Boolean;
    { The numbers of the scenes that hide it }
    HiddenIn: TArray<Integer>;
    { For what it cuts, where that has none itself }
    Hatch: TSketchHatches;
  end;
  PSketchSection = ^TSketchSection;
  TSketchSections = array of TSketchSection;

  { The side of a plane that stays }
  TCutPlane = record
    Origin, Normal: TVector3;
    { That of the section }
    Hatch: TSketchHatches;
  end;
  TCutPlanes = array of TCutPlane;

  TSectionFrame = array[0..3] of TVector3;

const
  { The cut goes a little deeper, so that no face in the plane stays and flickers. }
  CutRoom = 0.02;

function NewSection(const Origin, Normal: TVector3): TSketchSection;
function SectionPlane(const Section: TSketchSection): TCutPlane;
{ The plane when what it is in is at a place }
function PlacedCut(const Plane: TCutPlane; const Place: TPlace3): TCutPlane;
{ Leaves the part of a line that stays. False when nothing does. }
function CutLine(const Planes: TCutPlanes; var A, B: TVector3): Boolean;
{ Leaves the part of a way along a ray, which has the length 1 for each unit of Direction }
function CutWay(const Plane: TCutPlane; const Ray: TRay3; var Start, Stop: Double): Boolean;
{ How far a point is on the side that stays. Less than zero is cut away. }
function CutSide(const Plane: TCutPlane; const P: TVector3): Double;
{ Where the plane is drawn: around the box of the model, with some room }
function SectionFrame(const Section: TSketchSection; const Box: TBox3): TSectionFrame;
{ Two directions in a plane that make a right-handed system with the normal }
procedure SectionAxes(const Normal: TVector3; out U, V: TVector3);

implementation

function NewSection(const Origin, Normal: TVector3): TSketchSection;
begin
  Result := Default(TSketchSection);
  Result.Origin := Origin;
  Result.Normal := Normalize3(Normal);
end;

function SectionPlane(const Section: TSketchSection): TCutPlane;
begin
  Result.Normal := Section.Normal;
  Result.Origin := Add3(Section.Origin, Scale3(Section.Normal, CutRoom));
  Result.Hatch := Section.Hatch;
end;

function PlacedCut(const Plane: TCutPlane; const Place: TPlace3): TCutPlane;
begin
  Result.Origin := PlacePoint(Place, Plane.Origin);
  Result.Normal := Normalize3(PlaceNormal(Place, Plane.Normal));
  Result.Hatch := Plane.Hatch;
end;

function CutLine(const Planes: TCutPlanes; var A, B: TVector3): Boolean;
var
  I: Integer;
  SideA, SideB: Double;
  Middle: TVector3;
begin
  Result := True;
  for I := 0 to High(Planes) do
  begin
    SideA := CutSide(Planes[I], A);
    SideB := CutSide(Planes[I], B);
    if (SideA < 0) and (SideB < 0) then Exit(False);
    if (SideA >= 0) and (SideB >= 0) then Continue;
    Middle := Add3(A, Scale3(Sub3(B, A), SideA / (SideA - SideB)));
    if SideA < 0 then
      A := Middle
    else
      B := Middle;
  end;
end;

function CutWay(const Plane: TCutPlane; const Ray: TRay3; var Start, Stop: Double): Boolean;
var
  Side, Slope: Double;
begin
  Side := CutSide(Plane, Ray.Origin);
  Slope := Dot3(Ray.Direction, Plane.Normal);
  if Abs(Slope) < 1e-12 then Exit(Side >= 0);
  if Slope > 0 then
    Start := Max(Start, -Side / Slope)
  else
    Stop := Min(Stop, -Side / Slope);
  Result := Stop >= Start;
end;

function CutSide(const Plane: TCutPlane; const P: TVector3): Double;
begin
  Result := Dot3(Sub3(P, Plane.Origin), Plane.Normal);
end;

procedure SectionAxes(const Normal: TVector3; out U, V: TVector3);
begin
  { Level where that is possible }
  if (Abs(Normal.X) < 1e-9) and (Abs(Normal.Y) < 1e-9) then
    U := Vector3(1, 0, 0)
  else
    U := Normalize3(Cross3(Vector3(0, 0, 1), Normal));
  V := Normalize3(Cross3(Normal, U));
end;

function SectionFrame(const Section: TSketchSection; const Box: TBox3): TSectionFrame;
const
  LeastHalf = 500;
var
  U, V, P: TVector3;
  X1, Y1, X2, Y2, X, Y, Room: Double;
  I: Integer;

  function Corner(X, Y: Double): TVector3;
  begin
    Result := Add3(Section.Origin, Add3(Scale3(U, X), Scale3(V, Y)));
  end;

begin
  SectionAxes(Section.Normal, U, V);
  X1 := 0;
  Y1 := 0;
  X2 := 0;
  Y2 := 0;
  if Box.Filled then
    for I := 0 to 7 do
    begin
      P := Box.Min;
      if I and 1 <> 0 then P.X := Box.Max.X;
      if I and 2 <> 0 then P.Y := Box.Max.Y;
      if I and 4 <> 0 then P.Z := Box.Max.Z;
      P := Sub3(P, Section.Origin);
      X := Dot3(P, U);
      Y := Dot3(P, V);
      if (I = 0) or (X < X1) then X1 := X;
      if (I = 0) or (X > X2) then X2 := X;
      if (I = 0) or (Y < Y1) then Y1 := Y;
      if (I = 0) or (Y > Y2) then Y2 := Y;
    end
  else
  begin
    X1 := -LeastHalf;
    Y1 := -LeastHalf;
    X2 := LeastHalf;
    Y2 := LeastHalf;
  end;
  Room := (X2 - X1 + Y2 - Y1) * 0.05;
  Result[0] := Corner(X1 - Room, Y1 - Room);
  Result[1] := Corner(X2 + Room, Y1 - Room);
  Result[2] := Corner(X2 + Room, Y2 + Room);
  Result[3] := Corner(X1 - Room, Y2 + Room);
end;

end.
