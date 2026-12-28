{ Tests of what the drawing tools do with points, edges and faces. See tests/run.sh. }
program SketchTests;

uses
  {$ifdef UNIX}cwstring, {$endif} SysUtils, Classes, Math, Scene3D.Geometry,
  Scene3D.Sketch.Model, Scene3D.Sketch.Texture,
  Scene3D.Sketch.Path, Scene3D.Sketch.Normals, Scene3D.Sketch.Solid, Scene3D.Sketch.Look, Scene3D.Sketch.Notes,
  Scene3D.Sketch.Section, Scene3D.Sketch.Cut,
  Scene3D.Sketch.Outlines, Scene3D.Sketch.Letters, Scene3D.Sketch.Terrain,
  Scene3D.Sketch.Ground, Scene3D.Sketch.Meet, Scene3D.Sketch.Units, Scene3D.Sketch.Storage,
  Scene3D.Sketch.Along, Scene3D.Sketch.Fold;

var
  Failures, Checks: Integer;
  CurrentTest: string;
  M: TSketchModel;

procedure Check(Condition: Boolean; const What: string);
begin
  Inc(Checks);
  if Condition then Exit;
  Inc(Failures);
  WriteLn('FAILED ', CurrentTest, ': ', What);
end;

procedure CheckNear(Expected, Actual, Tolerance: Double; const What: string);
begin
  Check(Abs(Expected - Actual) <= Tolerance,
    Format('%s: expected %.6g, got %.6g', [What, Expected, Actual]));
end;

procedure CheckInt(Expected, Actual: Integer; const What: string);
begin
  Check(Expected = Actual, Format('%s: expected %d, got %d', [What, Expected, Actual]));
end;

procedure CheckText(const Expected, Actual, What: string);
begin
  Check(Expected = Actual, Format('%s: expected "%s", got "%s"', [What, Expected, Actual]));
end;

{ What the outline has inside, without the holes }
function OutlineArea(const F: TSketchFace): Double;
var
  I, J: Integer;
  Sum: TVector3;
begin
  Sum := Vector3(0, 0, 0);
  for I := 0 to High(F.Loops) do
    for J := 0 to High(F.Loops[I]) do
      Sum := Add3(Sum, Cross3(M.Points[F.Loops[I][J]],
        M.Points[F.Loops[I][(J + 1) mod Length(F.Loops[I])]]));
  Result := Dot3(Sum, F.Normal) / 2;
end;

{ Everything that has to be true after any change }
procedure CheckCounts(Points, Edges, Faces: Integer; const What: string);
var
  I, J, K, N: Integer;
  F: TSketchFace;
begin
  Check((M.NumPoints = Points) and (M.NumEdges = Edges) and (M.NumFaces = Faces),
    Format('%s: expected %d points, %d edges, %d faces, got %d, %d, %d',
    [What, Points, Edges, Faces, M.NumPoints, M.NumEdges, M.NumFaces]));
  for I := 0 to M.NumFaces - 1 do
  begin
    F := M.Faces[I];
    CheckNear(OutlineArea(F), M.FaceArea(I), 1, What + ': the triangles fill a face');
    Check(M.FaceArea(I) > 0, What + ': a face has an area');
    for J := 0 to High(F.Loops) do
    begin
      N := Length(F.Loops[J]);
      for K := 0 to N - 1 do
      begin
        Check(M.EdgeBetween(F.Loops[J][K], F.Loops[J][(K + 1) mod N]) >= 0,
          What + ': a face has an edge at each side');
        CheckNear(0, Dot3(Sub3(M.Points[F.Loops[J][K]], M.Points[F.Loops[0][0]]), F.Normal), 0.01,
          What + ': a face is flat');
      end;
    end;
  end;
end;

{ Every edge has two faces }
procedure CheckClosed(const What: string);
var
  I: Integer;
begin
  for I := 0 to M.NumEdges - 1 do
    Check(Length(M.FacesAt(I)) = 2, Format('%s: edge %d has %d faces',
      [What, I, Length(M.FacesAt(I))]));
end;

procedure Rectangle(X1, Y1, X2, Y2, Z: Double);
begin
  M.BeginChange;
  M.DrawPath([Vector3(X1, Y1, Z), Vector3(X2, Y1, Z), Vector3(X2, Y2, Z), Vector3(X1, Y2, Z)],
    True, False);
  M.EndChange;
end;

procedure Circle(X, Y, Z, Radius: Double; Sides: Integer = 24);
var
  P: array of TVector3;
  I: Integer;
begin
  P := nil;
  SetLength(P, Sides);
  for I := 0 to Sides - 1 do
    P[I] := Vector3(X + Radius * Cos(I * 2 * Pi / Sides), Y + Radius * Sin(I * 2 * Pi / Sides), Z);
  M.BeginChange;
  M.DrawPath(P, True, True);
  M.EndChange;
end;

procedure Line(const A, B: TVector3);
begin
  M.BeginChange;
  M.DrawPath([A, B], False, False);
  M.EndChange;
end;

{ The face that a ray from far away along Way meets first at P }
function FaceAt(const P, Way: TVector3): Integer;
var
  Ray: TRay3;
  Distance: Double;
begin
  Ray.Direction := Normalize3(Way);
  Ray.Origin := Sub3(P, Scale3(Ray.Direction, 1e5));
  Result := M.FaceAt(Ray, Distance);
  if Result < 0 then
  begin
    Check(False, 'there is a face');
    Result := 0;
  end;
end;

function Top(X, Y: Double): Integer;
begin
  Result := FaceAt(Vector3(X, Y, 0), Vector3(0, 0, -1));
end;

procedure Push(Face: Integer; Distance: Double);
begin
  M.BeginChange;
  M.PushPull(Face, Distance);
  M.EndChange;
end;

procedure NewBox;
begin
  M.Clear;
  Rectangle(0, 0, 2000, 1000, 0);
  Push(0, 500);
end;

procedure TestDrawing;
begin
  CurrentTest := 'Drawing';
  M.Clear;
  Line(Vector3(0, 0, 0), Vector3(1000, 0, 0));
  Line(Vector3(1000, 0, 0), Vector3(1000, 1000, 0));
  CheckCounts(3, 2, 0, 'two lines');
  Line(Vector3(1000, 1000, 0), Vector3(0, 0, 0));
  CheckCounts(3, 3, 1, 'the third one closes a face');
  CheckNear(500000, M.FaceArea(0), 1, 'its area');
  Check(M.Faces[0].Normal.Z > 0.99, 'it looks up');

  M.Clear;
  Rectangle(0, 0, 1000, 1000, 0);
  Line(Vector3(500, 0, 0), Vector3(500, 1000, 0));
  CheckCounts(6, 7, 2, 'a line cuts a face');
  Line(Vector3(0, 500, 0), Vector3(1000, 500, 0));
  CheckCounts(9, 12, 4, 'a second one cuts both');

  M.Clear;
  Rectangle(0, 0, 1000, 1000, 0);
  Rectangle(200, 200, 600, 600, 0);
  CheckCounts(8, 8, 2, 'a rectangle within another');
  CheckNear(840000, M.FaceArea(Top(100, 100)), 1, 'the outer one has a hole');
  Rectangle(300, 300, 400, 400, 0);
  CheckCounts(12, 12, 3, 'and one more inside');
  Rectangle(500, 500, 1200, 1200, 0);
  CheckNear(1000000 + 490000 - 250000, M.FaceArea(0) + M.FaceArea(1) + M.FaceArea(2) +
    M.FaceArea(3) + M.FaceArea(4) + M.FaceArea(5), 1, 'overlapping ones share their parts');
  CheckCounts(20, 24, 6, 'overlapping');

  { A slanted plane }
  M.Clear;
  M.BeginChange;
  M.DrawPath([Vector3(0, 0, 0), Vector3(1000, 0, 300), Vector3(1000, 700, 800),
    Vector3(0, 700, 500)], True, False);
  M.EndChange;
  CheckCounts(4, 4, 1, 'slanted');
  Line(Vector3(0, 0, 0), Vector3(1000, 700, 800));
  CheckCounts(4, 5, 2, 'cut from corner to corner');
end;

procedure TestErasing;
begin
  CurrentTest := 'Erasing';
  M.Clear;
  Rectangle(0, 0, 1000, 1000, 0);
  Line(Vector3(500, 0, 0), Vector3(500, 1000, 0));
  M.BeginChange;
  M.EraseEdge(M.NumEdges - 1);
  M.EndChange;
  CheckCounts(4, 4, 1, 'the faces are one again');
  M.Undo;
  CheckCounts(6, 7, 2, 'undone');
  M.Redo;
  CheckCounts(4, 4, 1, 'and done again');
  M.BeginChange;
  M.EraseEdge(0);
  M.EndChange;
  CheckCounts(4, 3, 0, 'a face goes with its edge');
  NewBox;
  M.BeginChange;
  M.EraseFace(Top(100, 100));
  M.EndChange;
  CheckCounts(8, 12, 5, 'an open box');
  Line(Vector3(0, 0, 500), Vector3(2000, 1000, 500));
  CheckCounts(8, 13, 7, 'a line closes the opening');
end;

procedure TestPushPull;
var
  Face: Integer;
begin
  CurrentTest := 'Push and pull';
  NewBox;
  CheckCounts(8, 12, 6, 'a box');
  CheckClosed('a box');
  CheckNear(1e9, M.Volume, 1, 'its space');
  Push(Top(100, 100), 300);
  CheckCounts(8, 12, 6, 'higher');
  CheckNear(1.6e9, M.Volume, 1, 'more space');
  Push(Top(100, 100), -600);
  CheckCounts(8, 12, 6, 'lower');
  CheckNear(0.4e9, M.Volume, 1, 'less space');
  Push(FaceAt(Vector3(0, 500, 100), Vector3(1, 0, 0)), 1000);
  CheckCounts(8, 12, 6, 'longer');
  CheckNear(0.6e9, M.Volume, 1, 'more space to the side');

  NewBox;
  Rectangle(500, 300, 1000, 700, 500);
  CheckCounts(12, 16, 7, 'a rectangle on the box');
  Push(Top(600, 400), 200);
  CheckCounts(16, 24, 11, 'a tower');
  CheckClosed('a tower');
  CheckNear(1e9 + 500 * 400 * 200, M.Volume, 1, 'its space');
  Push(Top(600, 400), -400);
  CheckCounts(16, 24, 11, 'pushed down to a pit');
  CheckClosed('a pit');
  CheckNear(1e9 - 500 * 400 * 200, M.Volume, 1, 'the pit takes space');
  Face := Top(600, 400);
  CheckNear(300, M.Depth(Face), 0.01, 'the way that is left');
  Push(Face, -300);
  CheckCounts(16, 24, 10, 'a hole through the box');
  CheckClosed('a hole');
  CheckNear(1e9 - 500 * 400 * 500, M.Volume, 1, 'the hole takes space');

  { At the side of the box }
  NewBox;
  Rectangle(0, 0, 800, 1000, 500);
  CheckCounts(10, 15, 7, 'a part of the top');
  Push(Top(100, 100), 400);
  CheckClosed('a step');
  CheckNear(1e9 + 800 * 1000 * 400, M.Volume, 1, 'the space of a step');
  CheckCounts(12, 18, 8, 'a step has no lines on its sides');
  Push(Top(100, 100), -400);
  CheckNear(1e9, M.Volume, 1, 'down again');
  CheckClosed('down again');
  CheckCounts(10, 15, 7, 'and the line stays');
  Push(Top(1000, 100), -500);
  CheckNear(800 * 1000 * 500, M.Volume, 1, 'the other part cut off');
  CheckClosed('cut off');
  CheckCounts(8, 12, 6, 'a shorter box');

  { Out of the other side }
  NewBox;
  Rectangle(400, 300, 1200, 700, 500);
  Push(Top(600, 500), -900);
  CheckClosed('too far');
  CheckCounts(16, 24, 11, 'what is behind does not get a hole');
  NewBox;
  Push(Top(100, 100), -900);
  CheckCounts(8, 12, 6, 'a box below the box');

  { A sheet }
  M.Clear;
  Rectangle(0, 0, 1000, 1000, 0);
  Push(0, -200);
  CheckNear(2e8, M.Volume, 1, 'pulled down');
  CheckClosed('pulled down');

  M.Clear;
  Rectangle(0, 0, 1000, 1000, 0);
  Rectangle(200, 200, 600, 600, 0);
  Push(Top(100, 100), 300);
  CheckNear(840000 * 300, M.Volume, 1, 'a frame');
end;

procedure TestRound;

  { X and Y of the corners, one after the other. A change is begun. }
  procedure Outline(const Places: array of Double);
  var
    P: TVectors;
    I: Integer;
  begin
    P := nil;
    SetLength(P, Length(Places) div 2);
    for I := 0 to High(P) do
      P[I] := Vector3(Places[I * 2], Places[I * 2 + 1], 0);
    M.Clear;
    M.BeginChange;
    M.DrawPath(P, True, False);
    M.EndChange;
    M.BeginChange;
  end;

  function FacesAfter(Distance: Double): Integer;
  begin
    M.Clear;
    Rectangle(0, 0, 2000, 1000, 0);
    M.BeginChange;
    M.OffsetFace(0, Distance);
    M.EndChange;
    Result := M.NumFaces;
  end;

var
  Way: TSketchPath;
  P: TVectors;
  J, Count: Integer;
  State: TSketchState;
  I, Soft: Integer;
  Area: Double;
begin
  CurrentTest := 'Round';
  M.Clear;
  Circle(0, 0, 0, 500);
  CheckCounts(24, 24, 1, 'a circle');
  Area := M.FaceArea(0);
  CheckNear(12 * 500 * 500 * Sin(Pi / 12), Area, 1, 'its area');
  Push(0, 1000);
  CheckCounts(48, 72, 26, 'a cylinder');
  CheckClosed('a cylinder');
  CheckNear(Area * 1000, M.Volume, 10, 'its space');
  Soft := 0;
  for I := 0 to M.NumEdges - 1 do
    if M.Edges[I].Soft then Inc(Soft);
  Check(Soft = 24, 'its side is round');
  Push(Top(0, 0), 300);
  CheckCounts(48, 72, 26, 'a higher cylinder');
  { One that comes from another program knows no circles. }
  State := M.Copy;
  for I := 0 to High(State.Edges) do
    State.Edges[I].Curve := 0;
  M.Assign(State);
  Push(Top(0, 0), 200);
  CheckCounts(48, 72, 26, 'a cylinder without circles');
  Soft := 0;
  for I := 0 to M.NumEdges - 1 do
    if M.Edges[I].Soft and M.Edges[I].Smooth then Inc(Soft);
  Check(Soft = 24, 'is still round');
  CheckNear(Area * 1500, M.Volume, 10, 'and as high as it should be');

  NewBox;
  Circle(1000, 500, 500, 300);
  Push(Top(1000, 500), -500);
  CheckClosed('a round hole');
  CheckNear(1e9 - 12 * 300 * 300 * Sin(Pi / 12) * 500, M.Volume, 10, 'a round hole through a box');
  CheckCounts(56, 84, 30, 'a round hole');
  M.BeginChange;
  M.OffsetFace(Top(100, 100), 50);
  M.EndChange;
  CheckNear(1900 * 900 - 12 * 300 * 300 * Sin(Pi / 12), M.FaceArea(Top(600, 500)), 1, 'offset');

  { The radius is what gets smaller. }
  M.Clear;
  Circle(0, 0, 0, 400, 12);
  M.BeginChange;
  M.OffsetFace(0, 100);
  M.EndChange;
  CheckInt(2, M.NumFaces, 'a ring');
  CheckNear(3 * 300 * 300, Max(M.FaceArea(0), M.FaceArea(1)), 1, 'and what is in it');

  CheckInt(2, FacesAfter(400), 'inside');
  CheckInt(1, FacesAfter(501), 'nothing is left inside');
  CheckInt(1, FacesAfter(1200), 'and nothing turned around');
  CheckInt(2, FacesAfter(-200), 'outside');

  { Two sides of the new outline can come to lie on each other. As in SketchUp, a narrow
    neck leaves two faces, and a small step none of its own. }
  Outline([0, 0, 3000, 0, 3000, 1200, 4000, 1200, 4000, 0, 7000, 0, 7000, 3000, 4000, 3000,
    4000, 2000, 3000, 2000, 3000, 3000, 0, 3000]);
  M.OffsetFace(0, 500);
  M.EndChange;
  CheckInt(3, M.NumFaces, 'a neck');
  CheckInt(22, M.NumEdges, 'its edges');
  Area := 0;
  for I := 0 to M.NumFaces - 1 do
    if Abs(M.FaceArea(I) - 4e6) < 1 then Area := Area + M.FaceArea(I);
  CheckNear(8e6, Area, 1, 'both ends of it');
  Outline([0, 0, 4000, 0, 4000, 2000, 2400, 2000, 2400, 2300, 2100, 2300, 2100, 2000, 0, 2000]);
  M.OffsetFace(0, 500);
  M.EndChange;
  CheckInt(2, M.NumFaces, 'a small step');
  CheckNear(3e6, Min(M.FaceArea(0), M.FaceArea(1)), 1, 'is not there inside');

  { Where an arc goes on as a line, the new one does so at the same place. }
  M.Clear;
  M.BeginChange;
  SetLength(P, 13);
  for I := 0 to 12 do
    P[I] := Vector3(2000 * Cos(I * Pi / 12), 2000 * Sin(I * Pi / 12), 0);
  M.DrawPath(P, False, True);
  M.DrawPath([P[12], Vector3(-2000, -2000, 0), Vector3(2000, -2000, 0), P[0]], False, False);
  M.CloseFaces;
  M.EndChange;
  M.BeginChange;
  M.OffsetFace(0, 500);
  M.OffsetFace(0, -500);
  M.EndChange;
  Count := 0;
  for I := 0 to M.NumPoints - 1 do
  begin
    Area := Sqrt(Sqr(M.Points[I].X) + Sqr(M.Points[I].Y));
    if (M.Points[I].Y > -1) and (Min(Abs(Area - 1500), Abs(Area - 2500)) < 0.01) then
      Inc(Count);
  end;
  CheckInt(26, Count, 'an arch: both have their radius up to the ends');

  { One that a line cuts off goes on like any other sides. }
  M.Clear;
  M.BeginChange;
  SetLength(P, 7);
  for I := 0 to 6 do
    P[I] := Vector3(2000 * Cos(I * Pi / 6), 2000 * Sin(I * Pi / 6), 0);
  M.DrawPath(P, False, True);
  M.AddEdge(P[6], P[0]);
  M.CloseFaces;
  M.EndChange;
  M.BeginChange;
  M.OffsetFace(0, 500);
  M.EndChange;
  CheckNear(1880854, Min(M.FaceArea(0), M.FaceArea(1)), 200, 'half a circle as in SketchUp');

  { An arc alone keeps its middle and its angles. }
  M.Clear;
  Way := Default(TSketchPath);
  Way.Points := Copy(P, 0, 5);
  Way.Curves := [1, 1, 1, 1];
  M.BeginChange;
  M.OffsetPath(Way, Vector3(0, 0, 1), 500);
  M.EndChange;
  CheckInt(5, M.NumPoints, 'an arc');
  Count := 0;
  for I := 0 to 4 do
    for J := 0 to M.NumPoints - 1 do
      if Length3(Sub3(M.Points[J], Scale3(P[I], 0.75))) < 0.01 then Inc(Count);
  CheckInt(5, Count, 'with another radius');

  { A line that goes on, to one side and to the other }
  M.Clear;
  Way := Default(TSketchPath);
  Way.Points := [Vector3(0, 2000, 0), Vector3(0, 0, 0), Vector3(4000, 0, 0)];
  Way.Curves := [0, 0];
  M.BeginChange;
  M.OffsetPath(Way, Vector3(0, 0, 1), 500);
  M.OffsetPath(Way, Vector3(0, 0, 1), -500);
  M.OffsetPath(Way, Vector3(0, 0, 1), 2500);
  M.EndChange;
  CheckInt(4, M.NumEdges, 'two lines, and none where there is no place');
  CheckInt(6, M.NumPoints, 'with their corners');
  Check((M.Box.Min.X = -500) and (M.Box.Max.X = 4000) and (M.Box.Min.Y = -500) and
    (M.Box.Max.Y = 2000), 'their ends are across from the old ones');

  { Half a circle: its ends are cut off by the straight side. }
  M.Clear;
  M.BeginChange;
  SetLength(P, 13);
  for I := 0 to 12 do
    P[I] := Vector3(400 * Cos(I * Pi / 12), 400 * Sin(I * Pi / 12), 0);
  M.DrawPath(P, False, True);
  M.AddEdge(P[12], P[0]);
  M.CloseFaces;
  M.EndChange;
  M.BeginChange;
  M.OffsetFace(0, 100);
  M.EndChange;
  CheckInt(2, M.NumFaces, 'half a ring');
  Count := 0;
  for I := 0 to M.NumFaces - 1 do
    if M.FaceArea(I) < 100000 then
      for J := 0 to High(M.Faces[I].Loops[0]) do
      begin
        Inc(Count);
        Check(M.Points[M.Faces[I].Loops[0][J]].Y >= 100 - 1e-3, 'on the inner side');
      end;
  CheckInt(11, Count, 'the corners of half a circle');
end;

{ Two bodies become one, or what one of them leaves of the other }
procedure TestSolids;
var
  A, B: TSketchContent;
  Results: TSketchContents;
  I, J, K, N, X, Y, Z, Common: Integer;
  Answer: TSolidAnswer;
  Low, Upper: array[0..1, 0..2] of Integer;
  Own: array[0..1] of Integer;
  Spot: TPlace3;
  Painted: TSketchMaterial;
  Size, Both: Double;

  { What was built until now, moved and turned. The model is empty then. }
  function Take: TSketchContent;
  begin
    M.SelectAll;
    M.BeginChange;
    M.MakePart(True, 'Body');
    M.EndChange;
    Result := M.PlacedContent(0);
    M.Clear;
  end;

  function Box(X1, Y1, Z1, X2, Y2, Z2: Double): TSketchContent;
  begin
    M.Clear;
    Rectangle(X1, Y1, X2, Y2, Z1);
    Push(0, (Z2 - Z1) * M.Faces[0].Normal.Z);
    Result := Take;
  end;

  function Cylinder(X, Y, Z, Radius, Tall: Double): TSketchContent;
  begin
    M.Clear;
    Circle(X, Y, Z, Radius);
    Push(0, Tall * M.Faces[0].Normal.Z);
    Result := Take;
  end;

  function Ball(Radius: Double): TSketchContent;
  var
    P: TVectors;
    L: Integer;
    Path: TSketchPath;
    Face: Integer;
  begin
    M.Clear;
    P := nil;
    SetLength(P, 13);
    for L := 0 to 12 do
      P[L] := Vector3(Radius * Sin(L * Pi / 12), 0, -Radius * Cos(L * Pi / 12));
    M.BeginChange;
    M.DrawPath(P, False, True);
    M.DrawPath([P[12], P[0]], False, False);
    M.EndChange;
    Face := FaceAt(Vector3(Radius / 2, 0, 0), Vector3(0, 1, 0));
    Path := Default(TSketchPath);
    Path.Closed := True;
    SetLength(Path.Points, 24);
    SetLength(Path.Curves, 24);
    for L := 0 to 23 do
    begin
      Path.Points[L] := Vector3(Radius * 2 * Cos(L * Pi / 12), Radius * 2 * Sin(L * Pi / 12), 0);
      Path.Curves[L] := 1;
    end;
    M.BeginChange;
    Check(M.FollowMe(Face, Path), 'a ball');
    M.EndChange;
    Result := Take;
  end;

  function Turned(const Content: TSketchContent; const Axis, Way: TVector3;
    Angle: Double): TSketchContent;
  begin
    M.Clear;
    M.BeginChange;
    M.AddGroup('Body', Content);
    M.RotateSelected(Vector3(0, 0, 0), Axis, Angle);
    M.MoveSelected(Way);
    M.EndChange;
    Result := M.PlacedContent(0);
    M.Clear;
  end;

  procedure Combine(Tool: TSolidTool; const What: string);
  var
    L: Integer;
  begin
    Answer := CombineContents(A, B, Tool, Results);
    Check(Answer = saDone, What + ' ' + IntToStr(Ord(Answer)));
    for L := 0 to High(Results) do
      Check(IsSolid(Results[L]), What + ' is a solid');
  end;

  function Space(Index: Integer): Double;
  begin
    Result := 0;
    if Index < Length(Results) then Result := SolidVolume(Results[Index]);
  end;

  { How many edges have which material and tag }
  function Looks(const Content: TSketchContent): string;
  var
    List: TStringList;
    L, Count: Integer;
    S: string;
  begin
    Result := '';
    List := TStringList.Create;
    try
      for L := 0 to High(Content.Edges) do
      begin
        S := Format('%d %d', [Content.Edges[L].Paint, Content.Edges[L].Tag]);
        if Content.Edges[L].Hidden then S := S + ' hidden';
        if Content.Edges[L].Soft and Content.Edges[L].Smooth then S := S + ' soft';
        List.Add(S + ':');
      end;
      List.Sort;
      Count := 0;
      for L := 0 to List.Count - 1 do
      begin
        Inc(Count);
        if (L < List.Count - 1) and (List[L + 1] = List[L]) then Continue;
        if Result <> '' then Result := Result + ', ';
        Result := Result + List[L] + ' ' + IntToStr(Count);
        Count := 0;
      end;
    finally
      List.Free;
    end;
  end;

begin
  CurrentTest := 'Solids';
  A := Box(0, 0, 0, 1000, 1000, 1000);
  Check(IsSolid(A), 'a box is one');
  CheckNear(1e9, SolidVolume(A), 1, 'its space');
  B := Box(500, 500, 500, 1500, 1500, 1500);
  Combine(soUnion, 'both');
  CheckNear(1.875e9, Space(0), 10, 'both');
  CheckInt(12, Length(Results[0].Faces), 'the faces of both');
  CheckInt(30, Length(Results[0].Edges), 'the edges of both');
  Combine(soIntersect, 'the common part');
  CheckNear(1.25e8, Space(0), 1, 'the common part');
  CheckInt(6, Length(Results[0].Faces), 'which is a box');
  Combine(soSubtract, 'the second without the first');
  CheckNear(8.75e8, Space(0), 1, 'the second without the first');
  Combine(soSplit, 'three parts');
  CheckInt(3, Length(Results), 'three parts');
  CheckNear(1.25e8, Space(2), 1, 'the last one is the common one');

  { Edges keep their look, and new ones get the material of the group that cut. This is what
    SketchUp did with the same boxes. }
  for I := 0 to High(A.Edges) do
  begin
    A.Edges[I].Paint := 1;
    A.Edges[I].Tag := 7;
    A.Edges[I].Hidden := A.Points[A.Edges[I].A].Z + A.Points[A.Edges[I].B].Z = 0;
    A.Edges[I].Soft := A.Points[A.Edges[I].A].Z + A.Points[A.Edges[I].B].Z = 1000;
    A.Edges[I].Smooth := A.Edges[I].Soft;
  end;
  for I := 0 to High(B.Edges) do B.Edges[I].Paint := 2;
  Results := nil;
  Check(CombineContents(A, B, soUnion, Results, 3, 4) = saDone, 'with colors');
  CheckText('1 7 hidden: 4, 1 7 soft: 4, 1 7: 4, 2 0: 12, 4 0: 6', Looks(Results[0]), 'joined');
  Check(CombineContents(A, B, soSubtract, Results, 3, 4) = saDone, 'less');
  CheckText('1 7 soft: 1, 1 7: 2, 2 0: 12, 3 0: 6', Looks(Results[0]), 'cut');
  Check(CombineContents(A, B, soIntersect, Results, 3, 4) = saDone, 'common');
  CheckText('1 7 soft: 1, 1 7: 2, 2 0: 3, 4 0: 6', Looks(Results[0]), 'what both have');
  Check(CombineContents(A, B, soUnion, Results) = saDone, 'without');
  CheckText('0 0: 6, 1 7 hidden: 4, 1 7 soft: 4, 1 7: 4, 2 0: 12', Looks(Results[0]), 'none');
  A := Box(0, 0, 0, 1000, 1000, 1000);

  { Flat sides that go on lose the edge between them. }
  B := Box(1000, 0, 0, 1800, 1000, 1000);
  Combine(soUnion, 'side by side');
  CheckNear(1.8e9, Space(0), 1, 'side by side');
  CheckInt(6, Length(Results[0].Faces), 'one box');
  CheckInt(12, Length(Results[0].Edges), 'with its edges');
  Check(CombineContents(A, B, soIntersect, Results) = saApart, 'nothing in common');
  Check(CombineContents(A, B, soSubtract, Results) = saApart, 'and nothing to cut');

  { So does one that was drawn on a flat side, but not one between two colors. }
  M.Clear;
  Rectangle(0, 0, 1000, 1000, 0);
  Push(0, 1000 * M.Faces[0].Normal.Z);
  Line(Vector3(500, 0, 1000), Vector3(500, 1000, 1000));
  A := Take;
  CheckInt(15, Length(A.Edges), 'a line on top');
  B := Box(200, 200, 800, 700, 800, 1200);
  Combine(soSubtract, 'less a box with a line');
  CheckInt(12, Length(Results[0].Edges), 'the line is gone');
  Combine(soUnion, 'with a box');
  CheckInt(11, Length(Results[0].Faces), 'also at the top');
  A := Box(0, 0, 0, 1000, 1000, 1000);

  { Something hollow }
  B := Box(200, 200, 200, 600, 600, 600);
  Answer := CombineContents(B, A, soSubtract, Results);
  Check(Answer = saDone, 'a hollow box');
  CheckNear(1e9 - 6.4e7, Space(0), 1, 'a hollow box');
  CheckInt(12, Length(Results[0].Faces), 'with faces inside');
  A := Results[0];
  Check(IsSolid(A), 'which is a solid');
  B := Box(900, 100, 100, 1300, 300, 300);
  Combine(soUnion, 'stays hollow');
  CheckNear(1e9 - 6.4e7 + 1.2e7, Space(0), 1, 'stays hollow');
  Combine(soShell, 'is filled');
  CheckNear(1e9 + 1.2e7, Space(0), 1, 'is filled');

  { A round hole. Its side stays round, and its rims are edges. }
  A := Cylinder(500, 500, -200, 300, 1400);
  B := Box(0, 0, 0, 1000, 1000, 1000);
  Size := 12 * 9e4 * Sin(Pi / 12);
  Combine(soSubtract, 'a round hole');
  CheckNear(1e9 - Size * 1000, Space(0), 100, 'a round hole');
  CheckInt(6 + 24, Length(Results[0].Faces), 'one side for each corner');
  N := 0;
  for I := 0 to High(Results[0].Edges) do
    if Results[0].Edges[I].Soft then Inc(N);
  CheckInt(24, N, 'the side of the hole is round');
  { Two round ones through each other }
  A := Cylinder(0, 0, -1000, 300, 2000);
  B := Turned(Cylinder(0, 0, -1000, 200, 2000), Vector3(0, 1, 0), Vector3(13, 7, 5), Pi / 2);
  Combine(soIntersect, 'crossed cylinders');
  Both := Space(0);
  Combine(soUnion, 'crossed cylinders');
  CheckNear(SolidVolume(A) + SolidVolume(B) - Both, Space(0), 1e3, 'crossed cylinders');
  { The same sides, one on top of the other }
  B := Cylinder(0, 0, 1000, 300, 500);
  Combine(soUnion, 'one longer cylinder');
  CheckInt(26, Length(Results[0].Faces), 'one longer cylinder');

  { Balls }
  A := Ball(1000);
  B := Turned(Ball(700), Normalize3(Vector3(1, 2, 3)), Vector3(810, 120, 330), 0.7);
  Size := SolidVolume(A) + SolidVolume(B);
  Combine(soIntersect, 'balls');
  Both := Space(0);
  Check(Both > 1e8, 'that meet');
  Combine(soUnion, 'balls');
  CheckNear(Size - Both, Space(0), 1e4, 'balls');
  Combine(soSplit, 'balls');
  CheckNear(Size - Both, Space(0) + Space(1) + Space(2), 1e4, 'balls in three');

  { Faces that look the wrong way do not matter. }
  A := Box(0, 0, 0, 1000, 1000, 1000);
  M.Clear;
  M.BeginChange;
  M.AddGroup('Body', A);
  M.ExplodeSelected;
  M.SelectNone;
  M.SelectFace(0, True);
  M.SelectFace(3, True);
  M.ReverseSelected;
  M.EndChange;
  A := Take;
  CheckNear(1e9, SolidVolume(A), 1, 'the wrong way around');
  B := Box(500, 500, 500, 1500, 1500, 1500);
  Combine(soSubtract, 'the wrong way around');
  CheckNear(8.75e8, Space(0), 1, 'the wrong way around');

  { Boxes on a small grid, so that many sides lie in one plane }
  RandSeed := 7;
  for K := 1 to 1500 do
  begin
    for I := 0 to 1 do
      for J := 0 to 2 do
      begin
        Low[I, J] := Random(4);
        Upper[I, J] := Low[I, J] + 1 + Random(4);
      end;
    A := Box(Low[0, 0] * 100, Low[0, 1] * 100, Low[0, 2] * 100, Upper[0, 0] * 100,
      Upper[0, 1] * 100, Upper[0, 2] * 100);
    B := Box(Low[1, 0] * 100, Low[1, 1] * 100, Low[1, 2] * 100, Upper[1, 0] * 100,
      Upper[1, 1] * 100, Upper[1, 2] * 100);
    Common := 1;
    for J := 0 to 2 do
      Common := Common * Max(0, Min(Upper[0, J], Upper[1, J]) - Max(Low[0, J], Low[1, J]));
    for I := 0 to 1 do
      Own[I] := (Upper[I, 0] - Low[I, 0]) * (Upper[I, 1] - Low[I, 1]) *
        (Upper[I, 2] - Low[I, 2]);
    if K mod 2 = 0 then
    begin
      A := Turned(A, Normalize3(Vector3(1, 2, 3)), Vector3(10, 20, 30), K);
      B := Turned(B, Normalize3(Vector3(1, 2, 3)), Vector3(10, 20, 30), K);
    end;
    Answer := CombineContents(A, B, soUnion, Results);
    Check(Answer = saDone, Format('boxes %d %d', [K, Ord(Answer)]));
    { Two that only touch at an edge are not closed there. }
    if (Common > 0) or (Length(Results) > 0) and IsSolid(Results[0]) then
      CheckNear((Own[0] + Own[1] - Common) * 1e6, Space(0), 100, Format('boxes %d', [K]));
    Answer := CombineContents(A, B, soSubtract, Results);
    if Common = 0 then
      Check(Answer = saApart, Format('boxes %d apart', [K]))
    else
    begin
      Check(Answer = saDone, Format('boxes %d less %d', [K, Ord(Answer)]));
      CheckNear((Own[1] - Common) * 1e6, Space(0), 100, Format('boxes %d less', [K]));
      Answer := CombineContents(A, B, soIntersect, Results);
      Check(Answer = saDone, Format('boxes %d common', [K]));
      CheckNear(Common * 1e6, Space(0), 100, Format('boxes %d common', [K]));
      if Answer = saDone then
        CheckInt(6, Length(Results[0].Faces), Format('boxes %d is a box', [K]));
    end;
  end;

  { In the model }
  M.Clear;
  Painted := Default(TSketchMaterial);
  Painted.Name := 'Red';
  Painted.Color := 255;
  Painted.Opacity := 1;
  A := Box(500, 500, 500, 1500, 1500, 1500);
  B := Box(0, 0, 0, 1000, 1000, 1000);
  M.BeginChange;
  M.AddMaterial(Painted);
  X := M.AddGroup('Body', A);
  M.PaintPlace(X, 1);
  Y := M.AddGroup('Body', B);
  M.NamePlace(Y, 'House');
  M.EndChange;
  M.BeginChange;
  Check(CombinePlaces(M, X, Y, soTrim) = saDone, 'trims');
  M.EndChange;
  CheckInt(2, M.NumPlaces, 'both are still there');
  Z := 0;
  if M.Places[Z].Selected then Z := 1;
  Check(M.Places[1 - Z].Selected and (M.Places[1 - Z].Paint = 1), 'the one that cut waits');
  Check(M.Places[Z].Name = '차이', 'the other is called after what was done');
  B := M.PlacedContent(Z);
  CheckNear(8.75e8, SolidVolume(B), 1, 'and is smaller');
  N := 0;
  for I := 0 to High(B.Faces) do
    if B.Faces[I].Paint.Front = 1 then Inc(N);
  CheckInt(3, N, 'the notch has the color of what cut it');
  Check(Length3(M.Places[Z].Place.Origin) < 1e-6, 'its origin is at its corner');
  M.Undo;
  CheckNear(1e9, SolidVolume(M.PlacedContent(1)), 1, 'undone');
  Spot := M.Places[0].Place;
  M.BeginChange;
  Check(CombinePlaces(M, 0, 1, soUnion) = saDone, 'joins');
  M.EndChange;
  CheckInt(1, M.NumPlaces, 'one is left');
  Check(M.Places[0].Selected, 'and can be joined with the next one');
  M.Undo;
  Check(Length3(Sub3(M.Places[0].Place.Origin, Spot.Origin)) < 1e-9, 'undone again');
  { A box without a lid }
  M.Clear;
  NewBox;
  M.BeginChange;
  M.EraseFace(0);
  M.EndChange;
  A := Take;
  Check(not IsSolid(A), 'an open box is none');
  Check(CombineContents(A, B, soUnion, Results) = saNoSolid, 'and is refused');
  M.Clear;
end;

procedure TestFollow;
var
  Path: TSketchPath;
  I, Soft: Integer;
  Area, Expected: Double;
  Way: TEdgeWay;

  procedure Outline(const P: array of TVector3; IsRound: Boolean = False);
  begin
    M.BeginChange;
    M.DrawPath(P, True, IsRound);
    M.EndChange;
  end;

  procedure Upright(X, Radius: Double);
  var
    P: array of TVector3;
    J: Integer;
  begin
    P := nil;
    SetLength(P, 24);
    for J := 0 to 23 do
      P[J] := Vector3(X + Radius * Cos(J * Pi / 12), 0, Radius * Sin(J * Pi / 12));
    Outline(P, True);
  end;

  function Follow(Face: Integer): Boolean;
  begin
    M.BeginChange;
    Result := M.FollowMe(Face, Path);
    M.EndChange;
  end;

  procedure SetPath(const P: array of TVector3);
  var
    J: Integer;
  begin
    Path := Default(TSketchPath);
    SetLength(Path.Points, Length(P));
    for J := 0 to High(P) do
      Path.Points[J] := P[J];
  end;

  function Front(X, Z: Double): Integer;
  begin
    Result := FaceAt(Vector3(X, 0, Z), Vector3(0, 1, 0));
  end;

  function EdgeOf(const A, B: TVector3): Integer;
  var
    J: Integer;
  begin
    Result := -1;
    for J := 0 to M.NumEdges - 1 do
      if (Length3(Sub3(Scale3(Add3(M.Points[M.Edges[J].A], M.Points[M.Edges[J].B]), 0.5),
        Scale3(Add3(A, B), 0.5))) < 0.01) then Result := J;
    Check(Result >= 0, 'there is an edge');
  end;

begin
  CurrentTest := 'Follow';
  { Around a corner, with the path in the middle of the face }
  M.Clear;
  Outline([Vector3(-50, 0, -50), Vector3(50, 0, -50), Vector3(50, 0, 50), Vector3(-50, 0, 50)]);
  SetPath([Vector3(0, 0, 0), Vector3(0, 1000, 0), Vector3(700, 1000, 0)]);
  Check(Follow(0), 'a bar goes around a corner');
  CheckCounts(12, 18, 8, 'a bent bar');
  CheckClosed('a bent bar');
  CheckNear(1700 * 1e4, M.Volume, 1, 'a bent bar');
  M.Undo;
  CheckCounts(4, 4, 1, 'undone');
  { From the other end of the path it is the same. }
  SetPath([Vector3(700, 1000, 0), Vector3(0, 1000, 0), Vector3(0, 400, 0), Vector3(0, 0, 0)]);
  Check(Follow(0), 'a path from the other side');
  CheckCounts(12, 18, 8, 'the same bar');
  CheckNear(1700 * 1e4, M.Volume, 1, 'the same bar');
  M.Undo;
  SetPath([Vector3(0, 0, 0), Vector3(1000, 0, 0)]);
  Check(not Follow(0), 'not along itself');
  CheckCounts(4, 4, 1, 'and nothing changes');
  SetPath([Vector3(0, 0, 0), Vector3(0, 1000, 0), Vector3(0, 200, 0)]);
  Check(not Follow(0), 'not back on the same way');

  { A tube has a hole. }
  M.Clear;
  Upright(0, 100);
  Upright(0, 60);
  Area := M.FaceArea(Front(80, 0));
  SetPath([Vector3(0, 0, 0), Vector3(0, 1000, 0), Vector3(0, 1000, 800)]);
  Check(Follow(Front(80, 0)), 'a tube');
  CheckNear(Area * 1800, M.Volume, 10, 'a tube');

  { The top of a box gets slanted rims. }
  NewBox;
  Line(Vector3(1900, 0, 500), Vector3(2000, 0, 400));
  M.SelectNone;
  M.SelectFace(Top(1000, 500), True);
  Check(SelectedPath(M, Front(1980, 480), Path) = paFound, 'the outline of the top');
  Check(Path.Closed, 'is closed');
  Check(Follow(Front(1980, 480)), 'around a box');
  CheckCounts(12, 20, 10, 'a box with slanted rims');
  CheckClosed('a box with slanted rims');
  CheckNear(1e9 - 3e7 + 4e6 / 3, M.Volume, 100, 'a box with slanted rims');

  { Only one of them }
  NewBox;
  Line(Vector3(1900, 0, 500), Vector3(2000, 0, 400));
  M.SelectNone;
  M.SelectEdge(EdgeOf(Vector3(2000, 0, 500), Vector3(2000, 1000, 500)), True);
  Check(SelectedPath(M, Front(1980, 480), Path) = paFound, 'one edge');
  Check(Follow(Front(1980, 480)), 'along one edge');
  CheckCounts(10, 15, 7, 'a box with one slanted rim');
  CheckClosed('a box with one slanted rim');
  CheckNear(1e9 - 5000 * 1000, M.Volume, 1, 'a box with one slanted rim');
  { Half of the way }
  M.Undo;
  SetPath([Vector3(2000, 0, 500), Vector3(2000, 500, 500)]);
  Check(Follow(Front(1980, 480)), 'along half of an edge');
  CheckClosed('half of a rim');
  CheckNear(1e9 - 5000 * 500, M.Volume, 100, 'half of a rim');

  { Out of a box }
  NewBox;
  Outline([Vector3(500, 0, 100), Vector3(700, 0, 100), Vector3(700, 0, 300),
    Vector3(500, 0, 300)]);
  SetPath([Vector3(600, 0, 200), Vector3(600, -500, 200), Vector3(600, -500, 900)]);
  Check(Follow(Front(600, 200)), 'an arm of a box');
  CheckClosed('an arm');
  CheckNear(1e9 + 4e4 * 1200, M.Volume, 1, 'an arm');

  { A ledge around a box joins it. }
  NewBox;
  Outline([Vector3(2000, -200, 500), Vector3(2200, -200, 500), Vector3(2200, -200, 300),
    Vector3(2000, -200, 300)]);
  Path := OutlinePath(M, Top(1000, 500));
  Check(Follow(FaceAt(Vector3(2100, -200, 400), Vector3(0, 1, 0))), 'a ledge');
  CheckClosed('a ledge');
  CheckNear(1e9 + (2400 * 1400 - 2000 * 1000) * 200, M.Volume, 1, 'a ledge');
  CheckCounts(16, 24, 11, 'a ledge');

  { A half circle around a circle is a ball, and a whole one, too. }
  for I := 0 to 1 do
  begin
    M.Clear;
    Circle(0, 0, 0, 500);
    Upright(0, 300);
    if I = 1 then
    begin
      Line(Vector3(0, 0, -300), Vector3(0, 0, 300));
      M.BeginChange;
      M.EraseEdge(EdgeOf(Vector3(-300, 0, 0),
        Vector3(300 * Cos(Pi * 11 / 12), 0, 300 * Sin(Pi / 12))));
      M.EndChange;
    end;
    M.SelectNone;
    M.SelectEdge(0, True);
    Check(SelectedPath(M, Front(100, 0), Path) = paFound, 'a circle to go around');
    Check(Path.Closed and (Length(Path.Points) = 24), 'the whole circle');
    Check(Follow(Front(100, 0)), 'a ball');
    Expected := 0;
    for Soft := 0 to 11 do
      Expected := Expected + 4 * 300 * 300 * 300 * Sin(Pi / 12) *
        (Cos(Soft * Pi / 12) - Cos((Soft + 1) * Pi / 12)) *
        (Sqr(Sin(Soft * Pi / 12)) + Sin(Soft * Pi / 12) * Sin((Soft + 1) * Pi / 12) +
        Sqr(Sin((Soft + 1) * Pi / 12)));
    CheckNear(Expected, M.Volume, 1000, 'the space in a ball');
    if I = 0 then
    begin
      CheckCounts(24 + 24 * 11 + 2, 24 + 24 * 11 + 24 * 12, 1 + 24 * 12, 'a ball');
      Soft := 0;
      for Soft := 24 to M.NumEdges - 1 do
        if Length(M.FacesAt(Soft)) = 2 then
          Check(M.Edges[Soft].Soft, 'a ball is round');
    end;
  end;

  { What stands on the face of its path has a bottom, too. }
  M.Clear;
  Circle(0, 0, 0, 500);
  Outline([Vector3(0, 0, 0), Vector3(300, 0, 0), Vector3(200, 0, 600), Vector3(0, 0, 600)]);
  Path := OutlinePath(M, Top(-400, 0));
  Check(Follow(Front(100, 300)), 'a bowl');
  CheckCounts(72, 96, 27, 'a bowl on its circle');
  CheckNear(12 * Sin(Pi / 12) * 600 / 3 * (9e4 + 6e4 + 4e4), M.Volume, 10, 'a bowl');

  { The way to the mouse }
  NewBox;
  Line(Vector3(1900, 0, 500), Vector3(2000, 0, 400));
  I := Front(1980, 480);
  Way := Default(TEdgeWay);
  Check(LeadTo(M, I, EdgeOf(Vector3(2000, 0, 500), Vector3(2000, 1000, 500)), Way), 'begins');
  Path := PathOf(M, Way, Vector3(2000, 300, 500), 10);
  Check((Length(Path.Points) = 2) and (Abs(Path.Points[1].Y - 300) < 1e-6), 'up to the mouse');
  Check(LeadTo(M, I, EdgeOf(Vector3(0, 0, 500), Vector3(0, 1000, 500)), Way), 'goes on');
  Check(Length(Way.Edges) = 3, 'over the edge between');
  Check(LeadTo(M, I, EdgeOf(Vector3(0, 0, 500), Vector3(1900, 0, 500)), Way), 'and on');
  Check(LeadTo(M, I, EdgeOf(Vector3(1900, 0, 500), Vector3(2000, 0, 500)), Way), 'to the start');
  Path := PathOf(M, Way, Vector3(1999, 0, 500), 10);
  Check(Path.Closed and (Length(Path.Points) = 5), 'all around');
  Check(Follow(I), 'follows it');
  CheckNear(1e9 - 3e7 + 4e6 / 3, M.Volume, 100, 'as with the outline');
  M.Undo;
  Check(LeadTo(M, I, EdgeOf(Vector3(0, 1000, 500), Vector3(2000, 1000, 500)), Way), 'back');
  Check(Length(Way.Edges) = 2, 'the way gets shorter');

  { A path that divides }
  M.SelectNone;
  M.SelectEdge(EdgeOf(Vector3(2000, 0, 500), Vector3(2000, 1000, 500)), True);
  M.SelectEdge(EdgeOf(Vector3(2000, 1000, 500), Vector3(0, 1000, 500)), True);
  M.SelectEdge(EdgeOf(Vector3(2000, 1000, 500), Vector3(2000, 1000, 0)), True);
  Check(SelectedPath(M, I, Path) = paSplit, 'three edges at a point');
  M.SelectNone;
  M.SelectFace(I, True);
  Check(SelectedPath(M, I, Path) = paNone, 'the face itself is no path');
end;

procedure TestMoving;
var
  I, J: Integer;
  Before: Double;
begin
  CurrentTest := 'Moving';
  NewBox;
  M.SelectFace(Top(100, 100), True);
  M.BeginChange;
  M.MoveSelected(Vector3(0, 0, 200));
  M.EndChange;
  CheckCounts(8, 12, 6, 'the top goes up');
  CheckNear(1.4e9, M.Volume, 1, 'and the sides follow');
  M.BeginChange;
  M.MoveSelected(Vector3(300, 0, 0));
  M.EndChange;
  CheckCounts(8, 12, 6, 'a slanted box');
  CheckNear(1.4e9, M.Volume, 1, 'of the same size');

  { One corner, again and again }
  NewBox;
  for I := 1 to 40 do
  begin
    M.BeginChange;
    for J := 0 to M.NumPoints - 1 do
      if Length3(Sub3(M.Points[J], Vector3(2000, 0, 480 + I * 20))) < 1 then
        M.MovePoint(J, Vector3(0, 0, 20));
    M.EndChange;
  end;
  CheckCounts(8, 13, 7, 'only the top is folded');
  CheckClosed('a corner that went up');
  CheckNear(1e9 + 2000 * 1000 / 3 * 800, M.Volume, 1, 'the space below the corner');
  J := 0;
  for I := 0 to M.NumEdges - 1 do
    if M.Edges[I].Soft then Inc(J);
  CheckInt(0, J, 'the fold can be seen');

  NewBox;
  M.SelectAll;
  M.BeginChange;
  M.CopySelected(Vector3(3000, 0, 0));
  M.EndChange;
  CheckCounts(16, 24, 12, 'a copy');
  CheckNear(2e9, M.Volume, 1, 'twice the space');
  M.BeginChange;
  M.RotateSelected(Vector3(4000, 500, 0), Vector3(0, 0, 1), Pi / 6);
  M.EndChange;
  CheckNear(2e9, M.Volume, 1, 'turning changes nothing');
  M.BeginChange;
  M.ScaleSelected(Vector3(4000, 500, 0), Vector3(2, 2, 2));
  M.EndChange;
  CheckNear(9e9, M.Volume, 10, 'twice as large');

  { With a hole }
  NewBox;
  Rectangle(500, 300, 1000, 700, 500);
  Push(Top(600, 400), -500);
  Before := M.Volume;
  M.SelectAll;
  M.BeginChange;
  M.CopySelected(Vector3(3000, 0, 0));
  M.EndChange;
  CheckCounts(32, 48, 20, 'a copy with a hole');
  CheckClosed('a copy with a hole');
  CheckNear(Before * 2, M.Volume, 1, 'the space of a copy with a hole');

  { One corner }
  NewBox;
  Before := M.Volume;
  M.SelectEdge(M.EdgeBetween(M.Faces[Top(100, 100)].Loops[0][0], M.Faces[Top(100, 100)].Loops[0][1]),
    True);
  M.BeginChange;
  M.MoveSelected(Vector3(0, 0, 100));
  M.EndChange;
  CheckCounts(8, 12, 6, 'an edge goes up');
  Check(M.Volume > Before, 'with more space');
  M.BeginChange;
  M.MoveSelected(Vector3(0, 0, -100));
  M.EndChange;
  M.SelectNone;
  M.SelectAll;
  M.BeginChange;
  M.EraseSelected;
  M.EndChange;
  CheckCounts(0, 0, 0, 'all erased');
end;

{ Many steps in turn on a body, whose faces have to stay closed }
{ Parts: groups and components }
procedure TestParts;
var
  I, Found: Integer;
  Way, Before: Double;
  Normal: TVector3;
  Ray: TRay3;
  State: TSketchState;

  procedure SelectAllOf;
  begin
    M.SelectAll;
  end;

  procedure OpenAt(Index: Integer; const What: string);
  begin
    Check(M.OpenPart(Index), What);
  end;

begin
  CurrentTest := 'Parts';
  NewBox;
  M.BeginChange;
  SelectAllOf;
  M.MakePart(False, 'Box');
  M.EndChange;
  Check((M.NumPoints = 0) and (M.NumFaces = 0) and (M.NumPlaces = 1) and (M.NumParts = 1),
    'everything went into the part');
  Check(M.Places[0].Selected, 'which is selected');
  CheckNear(0, Length3(Sub3(M.PlacedBox(0).Max, M.Box.Max)), 1e-9, 'its box');
  Before := M.Box.Max.X;

  { A copy to the side is the same component. }
  M.BeginChange;
  M.CopySelected(Vector3(Before * 2, 0, 0));
  M.EndChange;
  Check((M.NumPlaces = 2) and (M.NumParts = 1) and M.Places[1].Selected, 'a copy');
  CheckNear(Before * 3, M.Box.Max.X, 1e-9, 'is at the side');

  { From above }
  Ray.Origin := Vector3(Before * 2.5, M.Box.Max.Y / 2, 100000);
  Ray.Direction := Vector3(0, 0, -1);
  Check(M.PlaceAt(Ray, Way, Normal) = 1, 'a ray meets the copy');
  CheckNear(1, Normal.Z, 1e-9, 'its top');
  Check(M.FaceAt(Ray, Way) < 0, 'but no loose face');

  { What changes in one changes in the other. }
  OpenAt(1, 'opens the copy');
  Check((M.NumOpen = 1) and (M.NumFaces = 6), 'its faces are there');
  Found := FaceAt(Vector3(Before * 2.5, M.Box.Max.Y / 2, 100000), Vector3(0, 0, -1));
  Check(Found >= 0, 'its top is where it is in the world');
  Way := M.Box.Max.Z;
  Push(Found, 500);
  M.ClosePart;
  Check((M.NumOpen = 0) and (M.NumFaces = 0) and M.Places[1].Selected, 'closed again');
  CheckNear(Way + 500, M.PlacedBox(0).Max.Z, 1e-6, 'the first one is higher, too');
  State := M.Whole;
  Check(State.Open = nil, 'nothing is open in the whole model');

  { Not after it got a part of its own }
  M.BeginChange;
  M.MakeUnique;
  M.EndChange;
  Check((M.NumParts = 2) and (M.Places[1].Part = 1), 'unique');
  OpenAt(1, 'opens the unique one');
  Push(FaceAt(Vector3(Before * 2.5, M.Box.Max.Y / 2, 100000), Vector3(0, 0, -1)), 100);
  M.ClosePart;
  CheckNear(Way + 500, M.PlacedBox(0).Max.Z, 1e-6, 'the first one stays');
  CheckNear(Way + 600, M.PlacedBox(1).Max.Z, 1e-6, 'the second one is higher');
  M.Undo;
  while M.NumOpen > 0 do M.ClosePart;
  CheckNear(Way + 500, M.PlacedBox(1).Max.Z, 1e-6, 'undo takes it back');

  { Turned and mirrored }
  M.SelectNone;
  M.SelectPlace(0, True);
  M.BeginChange;
  M.RotateSelected(Vector3(0, 0, 0), Vector3(0, 0, 1), Pi / 2);
  M.EndChange;
  CheckNear(Before, M.PlacedBox(0).Max.Y, 1e-6, 'turned');
  M.BeginChange;
  M.ScaleSelected(Vector3(0, 0, 0), Vector3(1, -2, 1));
  M.EndChange;
  CheckNear(-Before * 2, M.PlacedBox(0).Min.Y, 1e-6, 'twice as long, to the other side');
  OpenAt(0, 'opens a mirrored one');
  Check(M.Volume > 0, 'the faces still look outside');
  M.ClosePart;

  { Taken apart }
  M.BeginChange;
  M.ExplodeSelected;
  M.EndChange;
  Check((M.NumPlaces = 1) and (M.NumFaces = 6), 'taken apart');
  Check(M.Volume > 0, 'its faces look outside');

  { A group in a group. The copy of a group changes alone. }
  NewBox;
  M.SelectAll;
  M.BeginChange;
  M.MakePart(True, 'Inner');
  M.EndChange;
  M.BeginChange;
  M.MakePart(True, 'Outer');
  M.EndChange;
  Check((M.NumParts = 2) and (M.NumPlaces = 1), 'a group in a group');
  M.BeginChange;
  M.CopySelected(Vector3(0, 0, 5000));
  M.EndChange;
  OpenAt(0, 'opens the outer one');
  OpenAt(0, 'and the inner one');
  Check(M.NumOpen = 2, 'two are open');
  Way := M.Box.Max.Z;
  Before := M.Volume;
  for I := 0 to M.NumFaces - 1 do
    if M.Faces[I].Normal.X > 0.5 then Found := I;
  Push(Found, 300);
  Check(M.Volume > Before, 'larger');
  M.ClosePart;
  M.ClosePart;
  Check(M.PlacedBox(0).Max.X > M.PlacedBox(1).Max.X + 299, 'only the first one is larger');
  Check(M.Meets(Ray, Way) = False, 'nothing there');
  M.SelectAll;
  M.BeginChange;
  M.EraseSelected;
  M.EndChange;
  Check((M.NumPlaces = 0) and not M.Box.Filled, 'erased');
end;

{ A material with a picture keeps its place on a face that moves. }
procedure TestPaint;
var
  State: TSketchState;
  I, Top: Integer;
  Map: TTextureMap;
  P: TVector3;

  function Spot(const Map: TTextureMap; const P: TVector3): Double;
  begin
    Result := (Map[0] * P.X + Map[1] * P.Y + Map[2] * P.Z + Map[3]) /
      (Map[8] * P.X + Map[9] * P.Y + Map[10] * P.Z + Map[11]);
  end;

begin
  CurrentTest := 'Paint';
  NewBox;
  State := M.Copy;
  SetLength(State.Materials, 1);
  State.Materials[0].Name := 'Bricks';
  State.Materials[0].Opacity := 1;
  State.Materials[0].Image := TBytes.Create(1);
  State.Materials[0].Width := 500;
  State.Materials[0].Height := 250;
  Top := -1;
  for I := 0 to High(State.Faces) do
    if State.Faces[I].Normal.Z > 0.5 then Top := I;
  State.Faces[Top].Paint.Front := 1;
  State.Faces[Top].Paint.FrontMap := PlainMap(Vector3(0, 0, 1), State.Materials[0]);
  M.Assign(State);
  CheckNear(2, Spot(M.Faces[Top].Paint.FrontMap, Vector3(1000, 0, 0)), 1e-9, 'twice in a meter');
  M.SelectAll;
  M.BeginChange;
  M.MoveSelected(Vector3(120, 30, 7));
  M.EndChange;
  Map := M.Faces[Top].Paint.FrontMap;
  CheckNear(2, Spot(Map, Vector3(1120, 30, 7)), 1e-9, 'it moves with the face');
  { In and out of a part }
  M.SelectAll;
  M.BeginChange;
  M.MakePart(True, 'Box');
  M.EndChange;
  M.BeginChange;
  M.RotateSelected(Vector3(0, 0, 0), Vector3(0, 0, 1), Pi / 2);
  M.EndChange;
  M.BeginChange;
  M.ExplodeSelected;
  M.EndChange;
  Top := -1;
  for I := 0 to M.NumFaces - 1 do
    if M.Faces[I].Paint.Front = 1 then Top := I;
  Check(Top >= 0, 'still painted');
  P := Rotate3(Vector3(1120, 30, 7), Vector3(0, 0, 1), Pi / 2);
  CheckNear(2, Spot(M.Faces[Top].Paint.FrontMap, P), 1e-9, 'and turned with it');
  { The back of a face in a part that is opened, turned and mirrored }
  M.BeginChange;
  M.PaintFace(Top, 1, True);
  M.PlaceTexture(Top, True, nil);
  M.SelectAll;
  M.MakePart(True, 'Box');
  M.RotateSelected(Vector3(0, 0, 0), Vector3(1, 0, 0), 0.4);
  M.ScaleSelected(Vector3(0, 0, 0), Vector3(-1, 1.5, 1));
  M.EndChange;
  Check(M.OpenPart(0), 'opened');
  Top := -1;
  for I := 0 to M.NumFaces - 1 do
    if M.Faces[I].Paint.Back = 1 then Top := I;
  Map := M.OpenMap(1, M.Faces[Top].Normal, 1);
  for I := 0 to 11 do
    CheckNear(Map[I], M.Faces[Top].Paint.BackMap[I], 1e-9, 'the back lies as when closed');
  { A face that is turned over looks the same from both sides. }
  M.BeginChange;
  M.PlaceTexture(Top, True, nil);
  Check(M.TextureOf(Top, True, Map), 'without a map of its own');
  M.SelectNone;
  M.SelectFace(Top, True);
  M.ReverseSelected;
  M.EndChange;
  for I := 0 to 11 do
    CheckNear(Map[I], M.Faces[Top].Paint.FrontMap[I], 1e-9, 'the back is the front now');
  M.Undo;
  M.ClosePart;
  M.Undo;
  Top := -1;
  for I := 0 to M.NumFaces - 1 do
    if M.Faces[I].Paint.Front = 1 then Top := I;
  { The parts of a face keep its material. }
  M.BeginChange;
  P := M.Box.Min;
  M.DrawPath([Vector3(P.X, (P.Y + M.Box.Max.Y) / 2, M.Box.Max.Z),
    Vector3(M.Box.Max.X, (P.Y + M.Box.Max.Y) / 2, M.Box.Max.Z)], False, False);
  M.EndChange;
  Top := 0;
  for I := 0 to M.NumFaces - 1 do
    if M.Faces[I].Paint.Front = 1 then Inc(Top);
  Check(Top = 2, 'both halves are painted');
end;

{ Edges with a material of their own }
procedure TestEdgePaint;
var
  Material: TSketchMaterial;
  Style: TSketchStyle;
  Stored: TSketchModel;
  FileName: string;
  I: Integer;

  function Painted(const Content: TSketchContent; Material: Integer): Integer;
  var
    N: Integer;
  begin
    Result := 0;
    for N := 0 to High(Content.Edges) do
      Inc(Result, Ord(not Content.Edges[N].Dead and (Content.Edges[N].Paint = Material)));
  end;

begin
  CurrentTest := 'EdgePaint';
  M.Clear;
  M.Style := DefaultStyle;
  M.BeginChange;
  Material := Default(TSketchMaterial);
  Material.Opacity := 1;
  Material.Name := 'Other';
  M.AddMaterial(Material);
  Material.Name := 'Red';
  Material.Color := $0000FF;
  M.AddMaterial(Material);
  M.EndChange;
  Rectangle(0, 0, 1000, 600, 0);
  M.BeginChange;
  M.SelectNone;
  M.SelectEdge(0, True);
  M.PaintSelected(2, False);
  M.EndChange;
  Check((Painted(M.Content, 2) = 1) and (M.Edges[0].Paint = 2) and
    (M.Faces[0].Paint.Front = 0), 'only what is selected');
  { Across the middle of that edge }
  M.BeginChange;
  if Abs(M.Points[M.Edges[0].A].X - M.Points[M.Edges[0].B].X) > 1 then
    M.DrawPath([Vector3(500, 0, 0), Vector3(500, 600, 0)], False, False)
  else
    M.DrawPath([Vector3(0, 300, 0), Vector3(1000, 300, 0)], False, False);
  M.EndChange;
  Check(Painted(M.Content, 2) = 2, 'both halves keep it');
  M.Undo;
  Style := M.Style;
  Style.EdgeColors := ecMaterial;
  M.Style := Style;
  FileName := IncludeTrailingPathDelimiter(ParamStr(1)) + 'edge-paint.ask';
  Stored := TSketchModel.Create;
  try
    SaveSketch(M, FileName);
    LoadSketch(Stored, FileName);
    Check((Painted(Stored.Content, 2) = 1) and (Stored.Style.EdgeColors = ecMaterial),
      'a file keeps it');
  finally
    Stored.Free;
  end;
  { In and out of a group with a material }
  M.BeginChange;
  M.SelectAll;
  M.MakePart(True, 'Sheet');
  M.PaintPlace(0, 1);
  M.EndChange;
  Check((Painted(M.Parts[0].Content, 2) = 1) and (Painted(M.Parts[0].Content, 1) = 0),
    'the edges inside of a group stay as they are');
  I := Painted(M.PlacedContent(0), 1);
  Check((I = 3) and (Painted(M.PlacedContent(0), 2) = 1),
    'and get its material when it is exploded');
  M.BeginChange;
  M.RemoveMaterial(1);
  M.EndChange;
  Check(Painted(M.Parts[0].Content, 1) = 1, 'the number changes with the material');
  M.BeginChange;
  M.RemoveMaterial(1);
  M.EndChange;
  Check(Painted(M.Parts[0].Content, 0) = 4, 'and it goes with it');
  M.Style := DefaultStyle;
  M.Clear;
end;

procedure TestTexturePins;
const
  Up: TVector3 = (X: 0; Y: 0; Z: 1);
var
  Brick: TSketchMaterial;
  Map, Same: TTextureMap;
  Pins, Moved, Other: TTexturePins;
  Normal, Spot, P: TVector3;
  I: Integer;

  procedure CheckSpot(X, Y: Double; const P: TVector3; const What: string);
  var
    W: Double;
  begin
    W := Map[8] * P.X + Map[9] * P.Y + Map[10] * P.Z + Map[11];
    CheckNear(X, (Map[0] * P.X + Map[1] * P.Y + Map[2] * P.Z + Map[3]) / W, 1e-7, What);
    CheckNear(Y, (Map[4] * P.X + Map[5] * P.Y + Map[6] * P.Z + Map[7]) / W, 1e-7, What);
  end;

begin
  CurrentTest := 'Texture pins';
  Brick := Default(TSketchMaterial);
  Brick.Width := 500;
  Brick.Height := 250;
  Map := PlainMap(Up, Brick);
  Check(PinsOf(Map, Up, Vector3(1100, 300, 40), Pins), 'pins of a plain map');
  Check((Pins.Column = 2) and (Pins.Row = 1), 'the copy at that place');
  CheckNear(0, Length3(Sub3(Pins.Points[tpMove], Vector3(1000, 250, 40))), 1e-9, 'corner');
  CheckNear(0, Length3(Sub3(Pins.Points[tpDistort], Vector3(1500, 500, 40))), 1e-9,
    'the opposite one');
  Check(MapOfPins(Pins, Up, Same), 'and back');
  for I := 0 to 11 do
    CheckNear(Map[I], Same[I], 1e-9, 'the same map');
  Check((Same[8] = 0) and (Same[9] = 0) and (Same[10] = 0) and (Same[11] = 1), 'exactly flat');

  Moved := Pins;
  MovePin(Moved, tpMove, Vector3(1030, 260, 40), Up);
  Check(MapOfPins(Moved, Up, Map), 'moved');
  CheckSpot(2, 1, Vector3(1030, 260, 40), 'the corner went there');
  CheckSpot(3, 2, Vector3(1530, 510, 40), 'and all the rest');

  Moved := Pins;
  MovePin(Moved, tpTurn, Vector3(1000, 1250, 40), Up);
  Check(MapOfPins(Moved, Up, Map), 'turned and scaled');
  CheckSpot(3, 1, Vector3(1000, 1250, 40), 'its lower side goes up');
  CheckSpot(2, 2, Vector3(500, 250, 40), 'twice as high to the left');
  Moved := Pins;
  MovePin(Moved, tpTurn, Vector3(1000, 1250, 40), Up, True);
  CheckNear(500, PinsWidth(Moved), 1e-9, 'only turned');
  CheckNear(250, PinsHeight(Moved), 1e-9, 'only turned');

  Moved := Pins;
  MovePin(Moved, tpStretch, Vector3(1100, 750, 40), Up);
  Check(MapOfPins(Moved, Up, Map), 'stretched and slanted');
  CheckSpot(3, 1, Vector3(1500, 250, 40), 'the lower side stays');
  CheckSpot(3, 2, Vector3(1600, 750, 40), 'the upper one went along');

  Moved := Pins;
  MovePin(Moved, tpDistort, Vector3(1400, 450, 40), Up);
  Check(MapOfPins(Moved, Up, Map), 'distorted');
  CheckSpot(2, 1, Moved.Points[tpMove], 'first corner');
  CheckSpot(3, 1, Moved.Points[tpTurn], 'second');
  CheckSpot(2, 2, Moved.Points[tpStretch], 'third');
  CheckSpot(3, 2, Moved.Points[tpDistort], 'fourth');
  Check(PinsOf(Map, Up, Vector3(1200, 300, 40), Other) and
    (Length3(Sub3(Other.Points[tpDistort], Vector3(1400, 450, 40))) < 1e-6),
    'the pins of a distorted map');
  SizePins(Other, 0, 0);
  CheckNear(0, Length3(Sub3(Other.Points[tpDistort], Pins.Points[tpDistort])), 1e-6,
    'straight again');

  { No picture }
  Moved := Pins;
  MovePin(Moved, tpDistort, Vector3(1100, 300, 40), Up);
  Check(not MapOfPins(Moved, Up, Map), 'a corner inside of the others');
  Moved := Pins;
  MovePin(Moved, tpStretch, Vector3(1700, 250, 40), Up);
  Check(not MapOfPins(Moved, Up, Map), 'all on one line');

  Moved := Pins;
  FlipPins(Moved, True);
  Check(MapOfPins(Moved, Up, Map), 'mirrored');
  CheckSpot(2, 1, Vector3(1500, 250, 40), 'right is left');
  CheckSpot(2, 2, Vector3(1500, 500, 40), 'and up stays up');
  Moved := Pins;
  FlipPins(Moved, False);
  Check(MapOfPins(Moved, Up, Map), 'upside down');
  CheckSpot(2, 1, Vector3(1000, 500, 40), 'up is down');
  Moved := Pins;
  SizePins(Moved, 800, 0);
  CheckNear(800, PinsWidth(Moved), 1e-9, 'typed width');
  CheckNear(250, PinsHeight(Moved), 1e-9, 'the same height');
  Moved := Pins;
  TurnPins(Moved, PinsCenter(Moved), Up, Pi);
  CheckNear(0, Length3(Sub3(Moved.Points[tpMove], Pins.Points[tpDistort])), 1e-9, 'half way');

  { On a plane that stands askew, far from the origin }
  Normal := Normalize3(Vector3(1, -2, 0.7));
  Spot := Vector3(20000, -7000, 3000);
  Map := PlainMap(Normal, Brick);
  Check(PinsOf(Map, Normal, Spot, Pins), 'askew');
  P := Pins.Points[tpDistort];
  CheckNear(0, Dot3(Sub3(P, Spot), Normal), 1e-6, 'on the plane');
  MovePin(Pins, tpDistort, Add3(P, Scale3(Sub3(P, Pins.Points[tpMove]), 0.2)), Normal);
  Check(MapOfPins(Pins, Normal, Map), 'askew and distorted');
  CheckSpot(Pins.Column + 1, Pins.Row + 1, Pins.Points[tpDistort], 'askew');
  CheckSpot(Pins.Column, Pins.Row, Pins.Points[tpMove], 'askew');
  Check(not PinsOf(nil, Up, Spot, Pins), 'no map');
end;

procedure TestTags;
var
  Material: TSketchMaterial;
  Tag: TSketchTag;
  Side, I, Count: Integer;
  Way: Double;
  Ray: TRay3;
begin
  CurrentTest := 'Materials and tags';
  NewBox;
  Material := Default(TSketchMaterial);
  Material.Name := 'Red';
  Material.Color := $FF;
  Material.Opacity := 1;
  M.BeginChange;
  Check(M.AddMaterial(Material) = 1, 'the first one');
  Check(M.AddMaterial(Material) = 2, 'and the second');
  Side := Top(500, 500);
  M.PaintFace(Side, 2, False);
  M.EndChange;
  Check((M.Materials[2].Name = 'Red #2') and (M.FindMaterial('Red') = 1), 'other names');
  Check((M.Faces[Side].Paint.Front = 2) and (M.Faces[Side].Paint.Back = 0), 'one side');
  Ray.Origin := Vector3(500, 500, 1e5);
  Ray.Direction := Vector3(0, 0, -1);
  Check(M.MaterialAt(Ray) = 2, 'it is seen from above');
  { A part inside of the model is changed, too. }
  M.SelectAll;
  M.BeginChange;
  M.MakePart(True, 'Box');
  M.EndChange;
  Check(M.MaterialAt(Ray) = 2, 'also in a part');
  M.BeginChange;
  M.PaintPlace(0, 1);
  M.RemoveMaterial(2);
  M.EndChange;
  Check((M.NumMaterials = 1) and (M.MaterialAt(Ray) = 1), 'now it has that of its place');
  M.BeginChange;
  M.RemoveMaterial(1);
  M.EndChange;
  Check(M.MaterialAt(Ray) = 0, 'and now none');
  M.Undo;
  Check((M.NumMaterials = 1) and (M.MaterialAt(Ray) = 1), 'Undo brings it back');

  { A tag inside of a part }
  Check(M.OpenPart(0), 'goes in');
  M.BeginChange;
  M.AddTag('Lid');
  M.SelectFace(Top(500, 500), True);
  M.TagSelected(1);
  M.EndChange;
  M.ClosePart;
  Check(M.PlaceAt(Ray, Way) = 0, 'the lid is there');
  CheckNear(1e5 - M.Box.Max.Z, Way, 1e-6, 'on top');
  Tag := M.Tags[1];
  Tag.Hidden := True;
  M.BeginChange;
  M.ChangeTag(1, Tag);
  M.EndChange;
  M.PlaceAt(Ray, Way);
  CheckNear(1e5 - M.Box.Min.Z, Way, 1e-6, 'without the lid the floor is seen');
  M.BeginChange;
  M.ExplodeSelected;
  M.EndChange;
  M.SelectAll;
  Count := 0;
  for I := 0 to M.NumFaces - 1 do
    if M.Faces[I].Selected then Inc(Count);
  Check((M.NumFaces = 6) and (Count = 5), 'what is hidden is not selected');
  M.BeginChange;
  M.RemoveTag(1);
  M.EndChange;
  M.FaceAt(Ray, Way);
  CheckNear(1e5 - M.Box.Max.Z, Way, 1e-6, 'without the tag it is back');

  { Hiding by hand }
  M.SelectNone;
  M.SelectFace(Top(500, 500), True);
  M.BeginChange;
  M.HideSelected;
  M.EndChange;
  M.FaceAt(Ray, Way);
  CheckNear(1e5 - M.Box.Min.Z, Way, 1e-6, 'hidden');
  M.BeginChange;
  M.ShowAll;
  M.EndChange;
  M.FaceAt(Ray, Way);
  CheckNear(1e5 - M.Box.Max.Z, Way, 1e-6, 'and shown');

  { A picture gets larger. }
  Material.Name := 'Bricks';
  Material.Image := TBytes.Create(1);
  Material.Width := 500;
  Material.Height := 250;
  M.BeginChange;
  I := M.AddMaterial(Material);
  M.SelectAll;
  M.MakePart(True, 'Box');
  M.EndChange;
  Check(M.OpenPart(0), 'in again');
  M.BeginChange;
  M.PaintFace(Top(500, 500), I, False);
  M.EndChange;
  Side := Top(500, 500);
  CheckNear(1 / 500, M.Faces[Side].Paint.FrontMap[0], 1e-12, 'twice in a meter');
  Material.Width := 1000;
  Material.Height := 1000;
  M.BeginChange;
  M.ChangeMaterial(I, Material);
  M.EndChange;
  CheckNear(1 / 1000, M.Faces[Side].Paint.FrontMap[0], 1e-12, 'once in a meter');
  CheckNear(1 / 1000, M.Faces[Side].Paint.FrontMap[5], 1e-12, 'and up');
  M.ClosePart;
end;

procedure TestLook;
var
  Shadows: TSketchShadows;
  Style: TSketchStyle;
  Scene: TSketchScene;
  Camera: TCamera3D;
  Saved, Other, Between: TSketchCamera;
  Sun: TVector3;
  Before: Integer;
  Tag: TSketchTag;

  { The bottom is seen from above. }
  function HasNoLid: Boolean;
  var
    Ray: TRay3;
    Way: Double;
  begin
    Ray.Origin := Vector3(500, 500, 1e5);
    Ray.Direction := Vector3(0, 0, -1);
    M.FaceAt(Ray, Way);
    Result := Way > 1e5 - 1;
  end;

begin
  CurrentTest := 'Look';
  { At its highest point in Seoul, on the longest and the shortest day }
  Shadows := DefaultShadows;
  Shadows.Day := 172;
  Shadows.Minutes := 12 * 60 + 34;
  Sun := SunDirection(Shadows);
  CheckNear(1, Length3(Sun), 1e-9, 'its length');
  CheckNear(90 - 37.57 + 23.44, RadToDeg(ArcSin(Sun.Z)), 0.3, 'high in June');
  CheckNear(0, Sun.X, 0.01, 'in the south');
  Check(Sun.Y < 0, 'and not in the north');
  Shadows.Day := 355;
  Shadows.Minutes := 12 * 60 + 30;
  CheckNear(90 - 37.57 - 23.44, RadToDeg(ArcSin(SunDirection(Shadows).Z)), 0.3,
    'low in December');
  Shadows.Minutes := 9 * 60;
  Check(SunDirection(Shadows).X > 0.3, 'in the east in the morning');
  Shadows.Minutes := 0;
  Check(SunDirection(Shadows).Z < 0, 'down at midnight');
  { The sun rises there at 7:43 and sets at 17:17 on that day, with half of its size and
    the air counted as 0.83 degrees. }
  Shadows.Minutes := 7 * 60 + 43;
  CheckNear(-0.83, RadToDeg(ArcSin(SunDirection(Shadows).Z)), 0.4, 'sunrise');
  Shadows.Minutes := 17 * 60 + 17;
  CheckNear(-0.83, RadToDeg(ArcSin(SunDirection(Shadows).Z)), 0.4, 'sunset');
  Check((DayText(1) = '1월 1일') and (DayText(312) = '11월 8일') and (DayText(365) = '12월 31일'),
    'the days');
  Check((ClockText(0) = '오전 12:00') and (ClockText(810) = '오후 1:30') and
    (ClockText(720) = '오후 12:00') and (ClockText(719) = '오전 11:59'), 'the clock');

  { A camera comes back as it was, also from above, where it can be turned. }
  Camera := TCamera3D.Create;
  try
    Camera.SetViewSize(800, 600);
    Camera.LookAt(Vector3(3000, -8000, 4000), Vector3(500, 300, 200));
    Saved := TakeCamera(Camera);
    Camera.Orbit(30, -500, Vector3(0, 0, 0));
    Camera.Projection := pkParallel;
    Other := TakeCamera(Camera);
    Sun := Camera.Up;
    PutCamera(Saved, Camera);
    CheckNear(0, Length3(Sub3(Camera.Eye, Vector3(3000, -8000, 4000))), 1e-6, 'the eye');
    Check(Camera.Projection = pkPerspective, 'and how it looks');
    PutCamera(Other, Camera);
    CheckNear(0, Length3(Sub3(Camera.Up, Sun)), 1e-3, 'the same side is up');
    CheckNear(-1, Camera.Forward.Z, 1e-6, 'straight down');
    Between := CameraBetween(Saved, Other, 0);
    CheckNear(0, Length3(Sub3(Between.Eye, Saved.Eye)), 1e-6, 'it starts here');
    Between := CameraBetween(Saved, Other, 1);
    CheckNear(0, Length3(Sub3(Between.Eye, Other.Eye)), 1e-6, 'and ends there');
    Other := Saved;
    Other.Eye := Sub3(Scale3(Saved.Target, 2), Saved.Eye);
    Between := CameraBetween(Saved, Other, 0.5);
    CheckNear(Length3(Sub3(Saved.Eye, Saved.Target)),
      Length3(Sub3(Between.Eye, Between.Target)), 1e-6, 'around and not through');

    { How SketchUp goes from one to the other: around the point where both look, but
      straight when that is behind both of them }
    Saved.Eye := Vector3(0, -100, 20);
    Saved.Target := Vector3(0, -1.9419, 0.3884);
    Saved.FieldOfView := 35;
    Saved.Parallel := False;
    Other := Saved;
    Other.Eye := Vector3(100, 0, 60);
    Other.Target := Add3(Other.Eye, Vector3(99.0148, 9.9015, 9.9015));
    Other.FieldOfView := 60;
    Between := CameraBetween(Saved, Other, 0.25);
    CheckNear(0, Length3(Sub3(Between.Eye, Vector3(-13.97853, -49.46516, 20.21561))), 0.01,
      'a quarter of the way');
    Sun := Normalize3(Sub3(Between.Target, Between.Eye));
    CheckNear(0, Length3(Sub3(Sun, Vector3(0.362155, 0.921418, -0.140825))), 1e-4,
      'and where it looks');
    CheckNear(Tan(DegToRad(17.5)) * 0.75 + Tan(DegToRad(30)) * 0.25,
      Tan(DegToRad(Between.FieldOfView / 2)), 1e-9, 'and how wide');
    Between := CameraBetween(Saved, Other, 0.625);
    CheckNear(0, Length3(Sub3(Between.Eye, Vector3(25.18792, 7.62235, 31.49808))), 0.01,
      'later on the way');
    CheckNear(0, Length3(Sub3(Between.Up, Vector3(-0.035531, 0.087876, 0.995498))), 1e-3,
      'its top');
    Saved.Target := Sub3(Saved.Eye, Vector3(0, 98.0581, 19.6116));
    Other.Target := Add3(Other.Eye, Vector3(92.45, -9.245, 36.98));
    Between := CameraBetween(Saved, Other, 0.25);
    CheckNear(0, Length3(Sub3(Between.Eye, Vector3(25, -75, 30))), 1e-6,
      'straight past what is behind');
    { From a picture with perspective to one without }
    Other := Saved;
    Other.Parallel := True;
    Between := CameraBetween(Saved, Other, 0.5);
    Check(Between.Parallel, 'without perspective from the beginning');
    CheckNear(35, Between.FieldOfView, 1e-9, 'and as large as before');
    CheckNear(0.15625, EasedPart(0.25), 1e-12, 'slow at the beginning');
    Check((EasedPart(-1) = 0) and (EasedPart(2) = 1), 'from the start to the end');
    Camera.LookAt(Vector3(3000, -8000, 4000), Vector3(500, 300, 200));
    Saved := TakeCamera(Camera);

    { A rolled one is remembered, too. The way to it turns in the picture. }
    Check(Length3(Saved.Up) = 0, 'a level one says nothing');
    Camera.LookAt(Saved.Eye, Saved.Target, Vector3(0, 0, -1));
    Sun := Camera.Up;
    Other := TakeCamera(Camera);
    PutCamera(Saved, Camera);
    Check(Camera.Level, 'level again');
    CheckNear(-1, Dot3(Camera.Up, Sun), 1e-9, 'the other way up');
    PutCamera(Other, Camera);
    CheckNear(0, Length3(Sub3(Camera.Up, Sun)), 1e-9, 'upside down again');
    Between := CameraBetween(Saved, Other, 0.5);
    PutCamera(Between, Camera);
    CheckNear(1, Abs(Camera.Right.Z) / Sqrt(1 - Sqr(Camera.Forward.Z)), 1e-6,
      'on its side half way');
    Between := CameraBetween(Other, Saved, 0);
    CheckNear(0, Length3(Sub3(Between.Up, Sun)), 1e-9, 'and back from there');
    M.SetCamera(Other);
    SaveSketch(M, ParamStr(1) + '/rolled.ask');
    M.Clear;
    LoadSketch(M, ParamStr(1) + '/rolled.ask');
    CheckNear(0, Length3(Sub3(M.Camera.Up, Sun)), 1e-9, 'a file has it');
    M.SetCamera(Saved);
    SaveSketch(M, ParamStr(1) + '/rolled.ask');
    LoadSketch(M, ParamStr(1) + '/rolled.ask');
    Check(M.Camera.Known and (Length3(M.Camera.Up) = 0), 'or that it is level');
  finally
    Camera.Free;
  end;

  { Undo does not change how the model is shown. }
  NewBox;
  M.BeginChange;
  M.AddTag('A');
  M.AddTag('B');
  M.EndChange;
  Before := M.Changes;
  Style := M.Style;
  Check(SameStyle(Style, DefaultStyle), 'the default');
  Style.Faces := fsMono;
  M.Style := Style;
  Check(M.Changes <> Before, 'it is a change to be saved');
  M.Undo;
  Check((M.NumTags = 0) and (M.Style.Faces = fsMono), 'Undo leaves it');
  Check(M.Changes <> Before, 'and is not the saved state');
  M.Redo;
  Check((M.NumTags = 2) and (M.Changes <> Before), 'neither is Redo');

  { Scenes }
  Tag := M.Tags[2];
  Tag.Hidden := True;
  M.BeginChange;
  M.SelectFace(Top(500, 500), True);
  M.TagSelected(2);
  M.ChangeTag(2, Tag);
  M.AddScene(1, M.TakeScene('One', Saved));
  M.EndChange;
  Check((M.NumScenes = 1) and (Length(M.Scenes[1].HiddenTags) = 1) and
    (M.Scenes[1].HiddenTags[0] = 2), 'a scene knows what is hidden');
  Check(HasNoLid, 'the lid is hidden');
  M.Style := DefaultStyle;
  M.ShowTags([1]);
  Check(M.Tags[1].Hidden and not M.Tags[2].Hidden and not HasNoLid, 'other tags');
  Before := M.Changes;
  M.ShowScene(1);
  Check((M.Style.Faces = fsMono) and not M.Tags[1].Hidden and M.Tags[2].Hidden and
    HasNoLid, 'the scene brings all back');
  Check(M.Changes = Before, 'which is no change');
  M.BeginChange;
  M.RemoveTag(1);
  M.EndChange;
  Check((Length(M.Scenes[1].HiddenTags) = 1) and (M.Scenes[1].HiddenTags[0] = 1),
    'the tag has another number');
  M.BeginChange;
  M.RemoveTag(1);
  M.EndChange;
  Check(M.Scenes[1].HiddenTags = nil, 'and is gone');
  Scene := M.Scenes[1];
  Scene.Name := 'Two';
  M.BeginChange;
  M.AddScene(1, Scene);
  M.EndChange;
  Check((M.NumScenes = 2) and (M.Scenes[1].Name = 'Two') and (M.Scenes[2].Name = 'One'),
    'the order');
  M.BeginChange;
  M.RemoveScene(2);
  M.EndChange;
  Check((M.NumScenes = 1) and (M.Scenes[1].Name = 'Two'), 'one less');
  M.Undo;
  Check(M.NumScenes = 2, 'Undo brings it back');
  M.Clear;
  Check((M.NumScenes = 0) and SameStyle(M.Style, DefaultStyle), 'a new model');
end;

procedure TestNormals;
var
  Content: TSketchContent;
  Beside: TIndexLists;
  First: TIndexes;
  Normals: TVectors;
  Between: TVector3;

  procedure AddFace(const Corners: array of Integer; const Normal: TVector3);
  var
    I, J, A, B: Integer;
    Known: Boolean;
  begin
    SetLength(Content.Faces, Length(Content.Faces) + 1);
    Content.Faces[High(Content.Faces)].Normal := Normalize3(Normal);
    SetLength(Content.Faces[High(Content.Faces)].Loops, 1);
    for I := 0 to High(Corners) do
    begin
      A := Corners[I];
      B := Corners[(I + 1) mod Length(Corners)];
      Content.Faces[High(Content.Faces)].Loops[0] :=
        Content.Faces[High(Content.Faces)].Loops[0] + [A];
      Known := False;
      for J := 0 to High(Content.Edges) do
        Known := Known or ((Content.Edges[J].A + Content.Edges[J].B = A + B) and
          (Abs(Content.Edges[J].A - Content.Edges[J].B) = Abs(A - B)));
      if Known then Continue;
      SetLength(Content.Edges, Length(Content.Edges) + 1);
      Content.Edges[High(Content.Edges)].A := A;
      Content.Edges[High(Content.Edges)].B := B;
      Content.Edges[High(Content.Edges)].Smooth := True;
    end;
  end;

  procedure Start;
  begin
    Content := Default(TSketchContent);
    Content.Points := [Vector3(0, 0, 0), Vector3(1000, 0, 0), Vector3(1000, 1000, 0),
      Vector3(0, 1000, 0), Vector3(2000, 0, 500), Vector3(2000, 1000, 500)];
  end;

  procedure Measure;
  begin
    Beside := FacesOfEdges(Content);
    Normals := RoundNormals(Content, Beside, First);
  end;

  function IsWay(const A, B: TVector3): Boolean;
  begin
    Result := Length3(Sub3(A, B)) < 1e-6;
  end;

begin
  CurrentTest := 'Normals';
  Between := Normalize3(Add3(Vector3(0, 0, 1), Normalize3(Vector3(-500, 0, 1000))));
  Start;
  AddFace([0, 1, 2, 3], Vector3(0, 0, 1));
  AddFace([1, 4, 5, 2], Vector3(-500, 0, 1000));
  Measure;
  Check(IsWay(Vector3(0, 0, 1), Normals[First[0]]), 'far from the slope');
  Check(IsWay(Between, Normals[First[0] + 1]) and IsWay(Between, Normals[First[1]]),
    'in the middle where they meet');
  Check(not FrontMeetsBack(Content, Beside, 1), 'both look up');

  Start;
  AddFace([0, 1, 3], Vector3(0, 0, 1));
  AddFace([1, 2, 3], Vector3(0, 0, 1));
  AddFace([1, 4, 5, 2], Vector3(-500, 0, 1000));
  Measure;
  Check(IsWay(Between, Normals[First[0] + 1]) and IsWay(Between, Normals[First[2]]),
    'the same when the plane is cut into triangles');

  Start;
  AddFace([0, 1, 2, 3], Vector3(0, 0, 1));
  AddFace([2, 5, 4, 1], Vector3(500, 0, -1000));
  Measure;
  Check(FrontMeetsBack(Content, Beside, 1), 'the slope looks down');
  Check(IsWay(Between, Normals[First[0] + 1]), 'the light goes on over it');
  Check(IsWay(Scale3(Between, -1), Normals[First[1]]), 'which its back shows');
end;

procedure TestNotes;
var
  Size: TSketchSize;
  Ray: TRay3;
  Notes: TShownNotes;
  Round: TSketchRound;
  Tag: TSketchTag;
  P, Q: TVector3;
  I: Integer;

  function Measure(const A, B, Way: TVector3): TSketchSize;
  begin
    Result := Default(TSketchSize);
    Result.A := A;
    Result.B := B;
    Result.Way := Way;
  end;

  procedure Add(const Size: TSketchSize);
  begin
    M.BeginChange;
    M.AddSize(Size);
    M.EndChange;
  end;

  { From above at a place on the ground }
  procedure Above(X, Y: Double);
  begin
    Ray.Origin := Vector3(X, Y, 1e4);
    Ray.Direction := Vector3(0, 0, -1);
  end;

  procedure CheckAt(const P: TVector3; X, Y, Z: Double; const What: string);
  begin
    Check(Length3(Sub3(P, Vector3(X, Y, Z))) < 0.01, Format('%s: got %g, %g, %g',
      [What, P.X, P.Y, P.Z]));
  end;

begin
  CurrentTest := 'Notes';
  { Where the mouse is says what is measured. }
  Above(500, 300);
  Size := AimSize(Vector3(0, 0, 0), Vector3(1000, 0, 0), Ray, 0);
  CheckNear(1000, SizeValue(Size), 1e-6, 'along an axis');
  SizeLine(Size, P, Q);
  CheckAt(P, 0, 300, 0, 'the line is at the mouse');
  CheckAt(Q, 1000, 300, 0, 'and as long');
  Check(SizeText(Size, Millimeters) = '1000.0 mm', 'its text');
  Size.B := Add3(Size.B, Scale3(Sub3(Size.B, Size.A), 0.0000321));
  Check(SizeText(Size, Millimeters) = '1000.0 mm', 'its text does not say that it is rounded');
  Above(300, 700);
  Size := AimSize(Vector3(0, 0, 0), Vector3(1000, 1000, 0), Ray, 0);
  CheckNear(1000 * Sqrt(2), SizeValue(Size), 1e-6, 'aligned with a slanted line');
  Above(500, 1800);
  Size := AimSize(Vector3(0, 0, 0), Vector3(1000, 1000, 0), Ray, 0);
  CheckNear(1000, SizeValue(Size), 1e-6, 'only along X, above it');
  CheckAt(Size.Way, 0, 1800, 0, 'goes along Y');
  Above(-900, 500);
  Size := AimSize(Vector3(0, 0, 0), Vector3(1000, 700, 0), Ray, 0);
  CheckNear(700, SizeValue(Size), 1e-6, 'only along Y, at its side');
  P := Vector3(50, 400, 0);
  Size := AimSize(Vector3(0, 0, 0), Vector3(1000, 0, 0), Ray, 2, @P);
  CheckAt(Size.Way, 0, 400, 0, 'the line goes through a corner');
  Ray.Origin := Vector3(500, -1e4, 250);
  Ray.Direction := Vector3(0, 1, 0);
  Size := AimSize(Vector3(0, 0, 0), Vector3(1000, 0, 0), Ray, 0);
  CheckAt(Size.Way, 0, 0, 250, 'from the front it goes up');
  Size.Text := '약 <>';
  Check(SizeText(Size, Millimeters) = '약 1000.0 mm', 'a text around the length');

  { The ends go with the corners. }
  M.Clear;
  Rectangle(0, 0, 1000, 600, 0);
  Add(Measure(Vector3(0, 0, 0), Vector3(1000, 0, 0), Vector3(0, -200, 0)));
  Add(Measure(Vector3(1000, 0, 0), Vector3(1000, 600, 0), Vector3(200, 0, 0)));
  M.BeginChange;
  for I := 0 to M.NumEdges - 1 do
    if (M.Points[M.Edges[I].A].X > 999) and (M.Points[M.Edges[I].B].X > 999) then
      M.SelectEdge(I, True);
  M.MoveSelected(Vector3(500, 0, 0));
  M.EndChange;
  CheckNear(1500, SizeValue(M.Sizes[0]), 1e-6, 'a side has moved');
  CheckNear(600, SizeValue(M.Sizes[1]), 1e-6, 'and what is on it goes with it');
  CheckAt(M.Sizes[1].A, 1500, 0, 0, 'to its new place');
  M.Undo;
  CheckNear(1000, SizeValue(M.Sizes[0]), 1e-6, 'undone');
  { The face goes up, but the corners of the ground stay. }
  Push(0, 400);
  CheckAt(M.Sizes[0].A, 0, 0, 0, 'the ground keeps its dimension');
  Add(Measure(Vector3(0, 0, 0), Vector3(0, 0, 400), Vector3(-100, 0, 0)));
  Ray.Origin := Vector3(500, 300, 1e4);
  Ray.Direction := Vector3(0, 0, -1);
  Push(M.FaceAt(Ray, P.X), 100);
  CheckNear(500, SizeValue(M.Sizes[2]), 1e-6, 'the height follows a push');
  M.BeginChange;
  M.SelectAll;
  M.RotateSelected(Vector3(0, 0, 0), Vector3(0, 0, 1), Pi / 2);
  M.EndChange;
  CheckAt(M.Sizes[0].Way, 200, 0, 0, 'all of it turns');
  M.Undo;
  { Alone only the line moves. }
  M.BeginChange;
  M.SelectNone;
  M.SelectSize(0, True);
  M.MoveSelected(Vector3(70, -100, 0));
  M.EndChange;
  CheckAt(M.Sizes[0].Way, 0, -300, 0, 'the line of a dimension moves');
  CheckNear(1000, SizeValue(M.Sizes[0]), 1e-6, 'but not what it measures');

  { Guides }
  M.BeginChange;
  M.AddGuide(NewGuide(Vector3(0, 100, 0), Vector3(1, 100, 0), True));
  M.AddGuide(NewGuide(Vector3(0, 0, 0), Vector3(300, 0, 0), False));
  M.EndChange;
  M.BeginChange;
  M.SelectNone;
  M.SelectGuide(1, True);
  M.CopySelected(Vector3(0, 50, 0));
  M.EndChange;
  Check(M.NumGuides = 3, 'a guide is copied');
  CheckAt(M.Guides[2].B, 300, 50, 0, 'to its place');
  M.BeginChange;
  M.EraseSelected;
  M.EndChange;
  Check(M.NumGuides = 2, 'and erased');

  { They live in parts, too. }
  M.BeginChange;
  M.SelectAll;
  M.MakePart(True, 'box');
  M.EndChange;
  Check((M.NumGuides = 0) and (M.NumSizes = 0), 'they go into a part');
  M.BeginChange;
  M.MoveSelected(Vector3(100, 0, 0));
  M.EndChange;
  Notes := M.ShownNotes;
  Check((Length(Notes.Guides) = 2) and (Length(Notes.Sizes) = 3) and
    (Notes.SizeOwners[0] = -1), 'and are still seen');
  CheckAt(Notes.Sizes[0].A, 100, 0, 0, 'where the part is');
  M.OpenPart(0);
  Check((M.NumGuides = 2) and (M.NumSizes = 3), 'they are in the open part');
  CheckAt(M.Sizes[0].A, 100, 0, 0, 'at their place in the world');
  Check(Length(M.ShownNotes.Sizes) = 3, 'and there only once');
  M.ClosePart;
  { A dimension from outside follows the part. }
  Add(Measure(Vector3(100, 0, 0), Vector3(1100, 0, 0), Vector3(0, -500, 0)));
  M.BeginChange;
  M.SelectNone;
  M.SelectPlace(0, True);
  M.MoveSelected(Vector3(0, 0, 70));
  M.EndChange;
  CheckAt(M.Sizes[0].B, 1100, 0, 70, 'it goes with the part');
  M.BeginChange;
  M.ExplodeSelected;
  M.EndChange;
  Check((M.NumGuides = 2) and (M.NumSizes = 4), 'taken apart');

  { Tags and hiding }
  M.BeginChange;
  M.SelectNone;
  M.SelectSize(0, True);
  M.TagSelected(M.AddTag('dimensions'));
  Tag := M.Tags[1];
  Tag.Hidden := True;
  M.ChangeTag(1, Tag);
  M.EndChange;
  Check(Length(M.ShownNotes.Sizes) = 3, 'a hidden tag hides a dimension');
  Check(not M.Sizes[0].Selected, 'which is not selected then');
  M.BeginChange;
  M.SelectSize(1, True);
  M.HideSelected;
  M.EndChange;
  Check(Length(M.ShownNotes.Sizes) = 2, 'one is hidden');

  { The whole model gets another size. }
  M.BeginChange;
  M.Resize(2);
  M.EndChange;
  CheckNear(1000 * 600 * 500 * 8, M.Volume, 1000, 'twice as large');
  CheckNear(2000, SizeValue(M.Sizes[0]), 1e-6, 'and its dimensions say so');
  M.Undo;
  CheckNear(1000 * 600 * 500, M.Volume, 1000, 'and back');
  M.BeginChange;
  M.EraseGuides;
  M.EndChange;
  Check(M.NumGuides = 0, 'all guides go');

  { Circles }
  M.Clear;
  Circle(200, 300, 0, 500);
  Check(M.FindRound(3, Round) and Round.Whole, 'a circle is whole');
  CheckNear(500, Round.Radius, 1e-6, 'its radius');
  CheckAt(Round.Center, 200, 300, 0, 'its center');
  Size := Measure(Round.Center, Round.Corners[0], Vector3(100, 0, 0));
  Size.Kind := zkRadius;
  Check(SizeText(Size, Millimeters) = 'R 500.0 mm', 'the text of a radius');
  Add(Size);
  M.BeginChange;
  M.SelectAll;
  M.ScaleSelected(Vector3(200, 300, 0), Vector3(2, 2, 2));
  M.EndChange;
  CheckNear(1000, SizeValue(M.Sizes[0]), 1e-6, 'a radius grows with its circle');
  M.Clear;
  Rectangle(0, 0, 100, 100, 0);
  Check(not M.FindRound(0, Round), 'a side is not round');
end;

{ Section planes, and what they go through }
procedure TestSections;
var
  Style: TSketchStyle;
  Index, Second, Tag, Drawn, I: Integer;
  Plane: TCutPlane;
  Ray: TRay3;
  Way: Double;
  Scene: TSketchScene;
  Content: TSketchContent;
  Section: TSketchSection;
  Frame: TSectionFrame;
  P: TVector3;
  Camera: TCamera3D;
  Saved: TSketchCamera;

  procedure NewBox;
  begin
    M.Clear;
    Rectangle(0, 0, 1000, 600, 0);
    Push(0, 500);
  end;

  function Cut(const Origin, Normal: TVector3): TCutParts;
  begin
    Result := CutModel(M, SectionPlane(NewSection(Origin, Normal)));
  end;

  function LineLength(const Lines: TCutLines): Double;
  var
    L: Integer;
  begin
    Result := 0;
    for L := 0 to High(Lines) do
      Result := Result + Length3(Sub3(Lines[L].B, Lines[L].A));
  end;

  function FillArea(const Parts: TCutParts; const Normal: TVector3): Double;
  var
    N, T: Integer;
    Fill: TVectors;
  begin
    Result := 0;
    for N := 0 to High(Parts) do
    begin
      Fill := FillCut(Parts[N], SectionPlane(NewSection(Vector3(0, 0, 0), Normal)));
      for T := 0 to Length(Fill) div 3 - 1 do
        Result := Result + Length3(Cross3(Sub3(Fill[T * 3 + 1], Fill[T * 3]),
          Sub3(Fill[T * 3 + 2], Fill[T * 3]))) / 2;
    end;
  end;

  procedure CheckCut(const Origin, Normal: TVector3; Around, Area: Double;
    const What: string);
  var
    Parts: TCutParts;
    N: Integer;
    Sum: Double;
  begin
    Parts := Cut(Origin, Normal);
    Sum := 0;
    for N := 0 to High(Parts) do
      Sum := Sum + LineLength(Parts[N].Lines);
    CheckNear(Around, Sum, 0.5, What + ', its lines');
    CheckNear(Area, FillArea(Parts, Normal), 100, What + ', its area');
  end;

  { That goes through the point P and looks to this way or away from it }
  procedure HideSide(const P, Way: TVector3);
  var
    N: Integer;
  begin
    M.BeginChange;
    M.SelectNone;
    for N := 0 to M.NumFaces - 1 do
      if (Abs(Dot3(M.Faces[N].Normal, Way)) > 0.999) and
        (Abs(Dot3(Sub3(M.Points[M.Faces[N].Loops[0][0]], P), Way)) < 0.001) then
        M.SelectFace(N, True);
    M.HideSelected;
    M.SelectNone;
    M.EndChange;
  end;

begin
  CurrentTest := 'Sections';
  { 1000 x 600 x 500 }
  NewBox;
  CheckCut(Vector3(0, 0, 200), Vector3(0, 0, -1), 3200, 600000, 'a level cut');
  CheckCut(Vector3(300, 0, 0), Vector3(1, 0, 0), 2200, 300000, 'an upright cut');
  CheckCut(Vector3(500, 0, 0), Vector3(1, 0, 1), 2 * (600 + 500 * Sqrt(2)),
    600 * 500 * Sqrt(2), 'a slanted cut');
  CheckCut(Vector3(0, 0, 700), Vector3(0, 0, -1), 0, 0, 'above it');
  { The top is in the plane. Looking down it is cut, and from below nothing is. }
  CheckCut(Vector3(0, 0, 500), Vector3(0, 0, -1), 3200, 600000, 'just below the top');
  CheckCut(Vector3(0, 0, 500), Vector3(0, 0, 1), 0, 0, 'just above the top');

  { A hole through it, and a wall inside }
  Rectangle(200, 200, 400, 400, 500);
  Push(Top(300, 300), -500);
  CheckCut(Vector3(0, 0, 200), Vector3(0, 0, -1), 4000, 560000, 'with a hole');
  CheckCut(Vector3(0, 300, 0), Vector3(0, 1, 0), 2 * 1000 + 2 * 800, 400000,
    'through the hole');
  M.Clear;
  Rectangle(0, 0, 1000, 600, 0);
  Line(Vector3(400, 0, 0), Vector3(400, 600, 0));
  CheckCut(Vector3(0, 300, 0), Vector3(0, 1, 0), 1000, 0, 'a sheet has a line, no space');

  { Something open }
  NewBox;
  M.BeginChange;
  M.EraseFace(FaceAt(Vector3(-100, 300, 250), Vector3(1, 0, 0)));
  M.EndChange;
  CheckCut(Vector3(0, 0, 200), Vector3(0, 0, -1), 2600, 0, 'an open box');

  { A hidden side has no line, but the box is as solid as before. This is what SketchUp does. }
  NewBox;
  HideSide(Vector3(0, 0, 200), Vector3(1, 0, 0));
  CheckCut(Vector3(0, 0, 200), Vector3(0, 0, -1), 2600, 600000, 'a hidden side');
  HideSide(Vector3(0, 0, 200), Vector3(0, 1, 0));
  HideSide(Vector3(0, 600, 200), Vector3(0, -1, 0));
  CheckCut(Vector3(0, 0, 200), Vector3(0, 0, -1), 600, 600000, 'three of them');
  HideSide(Vector3(1000, 0, 200), Vector3(-1, 0, 0));
  CheckCut(Vector3(0, 0, 200), Vector3(0, 0, -1), 0, 0, 'nothing is left to be seen');
  Style := M.Style;
  Style.HiddenEdges := True;
  M.Style := Style;
  CheckCut(Vector3(0, 0, 200), Vector3(0, 0, -1), 3200, 600000, 'hidden ones are shown');
  Style.HiddenEdges := False;
  M.Style := Style;

  { A round one }
  M.Clear;
  Circle(0, 0, 0, 500);
  Push(0, 1000);
  CheckCut(Vector3(0, 0, 400), Vector3(0, 0, 1), 24 * 1000 * Sin(Pi / 24),
    12 * 500 * 500 * Sin(Pi / 12), 'a cylinder');

  { In the model }
  NewBox;
  Check(not M.FindCut(Plane), 'nothing cuts');
  M.BeginChange;
  Index := M.AddSection(NewSection(Vector3(0, 0, 200), Vector3(0, 0, -1)));
  M.EndChange;
  Check((M.NumSections = 1) and (M.ActiveSection = Index), 'a new one cuts');
  Check(M.FindCut(Plane), 'and is found');
  Check(M.IsCutAway(Vector3(0, 0, 400)) and not M.IsCutAway(Vector3(0, 0, 100)),
    'the upper part is gone');
  Ray.Origin := Vector3(500, 300, 5000);
  Ray.Direction := Vector3(0, 0, -1);
  M.FaceAt(Ray, Way);
  CheckNear(5000, Way, 1e-6, 'one looks down on the bottom');
  Ray.Origin := Vector3(500, -1000, 400);
  Ray.Direction := Vector3(0, 1, 0);
  Check(M.FaceAt(Ray, Way) < 0, 'nothing is above it');
  Ray.Origin.Z := 100;
  Check(M.FaceAt(Ray, Way) >= 0, 'and the front below');
  Frame := SectionFrame(M.Sections[Index], M.Box);
  for I := 0 to 3 do
    CheckNear(200, Frame[I].Z, 1e-6, 'the frame is in the plane');
  Check((Frame[0].X < 0) <> (Frame[2].X < 0), 'around the model');
  { The room around it is a tenth of the mean of both sides of the box, as in SketchUp. }
  with M.Box do
    CheckNear((Max.X - Min.X) + (Max.X - Min.X + Max.Y - Min.Y) / 10,
      Abs(Frame[2].X - Frame[0].X), 1e-6, 'with some room');
  M.ActivateSection(-1);
  Check(not M.FindCut(Plane), 'switched off');
  M.ActivateSection(Index);
  M.BeginChange;
  Second := M.AddSection(NewSection(Vector3(300, 0, 0), Vector3(1, 0, 0)));
  M.EndChange;
  Check(M.ActiveSection = Second, 'only one cuts');
  M.ActivateSection(Index);

  { A scene knows which one cuts. }
  Camera := TCamera3D.Create;
  Saved := TakeCamera(Camera);
  Camera.Free;
  Scene := M.TakeScene('Plan', Saved);
  M.AddScene(1, Scene);
  M.ActivateSection(Second);
  M.ShowScene(1);
  Check(M.ActiveSection = Index, 'the one of the scene');
  M.BeginChange;
  Tag := M.AddTag('Planes');
  M.SelectNone;
  M.SelectSection(Index, True);
  M.TagSelected(Tag);
  M.EndChange;
  Drawn := Length(M.ShownSections);
  M.ShowTags([Tag]);
  Check(Length(M.ShownSections) = Drawn - 1, 'its tag hides a plane');
  Check(M.ActiveSection = Index, 'which still cuts');
  M.ShowTags([]);
  Check(Length(M.ShownSections) = Drawn, 'and shows it');

  { Changes }
  M.SelectNone;
  M.SelectSection(Index, True);
  Check(M.HasSelection, 'selected');
  M.BeginChange;
  M.MoveSelected(Vector3(0, 0, 100));
  M.EndChange;
  CheckNear(300, M.Sections[Index].Origin.Z, 1e-9, 'moved');
  CheckNear(0, M.Box.Min.Z, 1e-9, 'without the box');
  M.BeginChange;
  M.ReverseSelected;
  M.EndChange;
  CheckNear(1, M.Sections[Index].Normal.Z, 1e-9, 'turned over');
  Check(M.IsCutAway(Vector3(0, 0, 100)), 'the lower part is gone');
  M.BeginChange;
  M.RotateSelected(Vector3(0, 0, 300), Vector3(1, 0, 0), Pi / 2);
  M.EndChange;
  CheckNear(1, Abs(M.Sections[Index].Normal.Y), 1e-9, 'rotated');
  M.BeginChange;
  M.CopySelected(Vector3(0, 100, 0));
  M.EndChange;
  CheckInt(3, M.NumSections, 'copied');
  Section := M.Sections[2];
  Check(Section.Number <> M.Sections[Index].Number, 'with a number of its own');
  M.BeginChange;
  M.EraseSelected;
  M.EndChange;
  CheckInt(2, M.NumSections, 'erased');
  while M.CanUndo do M.Undo;
  CheckInt(0, M.NumSections, 'nothing is left');
  while M.CanRedo do M.Redo;
  CheckInt(2, M.NumSections, 'and back');

  { A group of the cut }
  NewBox;
  Rectangle(200, 200, 400, 400, 500);
  Push(Top(300, 300), -500);
  Plane := SectionPlane(NewSection(Vector3(0, 0, 200), Vector3(0, 0, -1)));
  Content := CutContent(CutModel(M, Plane), Plane);
  CheckInt(8, Length(Content.Edges), 'the edges of the cut');
  CheckInt(1, Length(Content.Faces), 'its face');
  CheckInt(2, Length(Content.Faces[0].Loops), 'with a hole');
  for P in Content.Points do
    CheckNear(200, P.Z, 1e-6, 'in the plane');
  M.BeginChange;
  Index := M.AddGroup('Cut', Content);
  M.EndChange;
  CheckInt(1, M.NumPlaces, 'a group');
  { The parts in it are cut, too. }
  M.BeginChange;
  M.SelectAll;
  M.MakePart(True, 'All');
  M.EndChange;
  CheckCut(Vector3(300, 0, 0), Vector3(1, 0, 0), 2 * 1400 + 400, 200000,
    'groups');
end;

{ H is a square of 700, O the same with a hole, and X a cross of two bars that overlap. }
function BoxLetters(const Text: string; const Font: TLetterFont; out Line: TLetterLine;
  out LineStep: Double): Boolean;

  procedure Add(X1, Y1, X2, Y2: Double; IsHole: Boolean = False);
  begin
    SetLength(Line.Loops, Length(Line.Loops) + 1);
    if IsHole then
      Line.Loops[High(Line.Loops)] := TVectors.Create(Vector3(X1, Y1, 0), Vector3(X1, Y2, 0),
        Vector3(X2, Y2, 0), Vector3(X2, Y1, 0))
    else
      Line.Loops[High(Line.Loops)] := TVectors.Create(Vector3(X1, Y1, 0), Vector3(X2, Y1, 0),
        Vector3(X2, Y2, 0), Vector3(X1, Y2, 0));
  end;

var
  I: Integer;
  X: Double;
begin
  Line := Default(TLetterLine);
  LineStep := 1000;
  for I := 1 to Length(Text) do
  begin
    X := (I - 1) * 1000;
    case Text[I] of
      'H': Add(X, 0, X + 700, 700);
      'O':
        begin
          Add(X, 0, X + 700, 700);
          Add(X + 200, 200, X + 500, 500, True);
        end;
      'X':
        begin
          Add(X, 300, X + 700, 400);
          Add(X + 300, 0, X + 400, 700);
        end;
    end;
  end;
  Line.Width := Length(Text) * 1000;
  Result := True;
end;

{ Letters as bodies }
procedure TestLetters;
var
  Style: TLetterStyle;
  Content: TSketchContent;
  Place: TPlace3;
  Line: TLetterLine;
  Step: Double;
  I, Rounds: Integer;

  function Box: TBox3;
  var
    P: TVector3;
  begin
    Result.Clear;
    for P in Content.Points do Result.Include(P);
  end;

  { Where the second line begins }
  function LowLeft: Double;
  var
    P: TVector3;
  begin
    Result := 1e9;
    for P in Content.Points do
      if P.Y < 80 then Result := Min(Result, P.X);
  end;

  procedure CheckAt(const P: TVector3; X, Y, Z: Double; const What: string);
  begin
    CheckNear(0, Length3(Sub3(P, Vector3(X, Y, Z))), 1e-6, What);
  end;

  procedure Make(const Text: string);
  begin
    Style.Text := Text;
    Content := LetterContent(Style);
  end;

begin
  CurrentTest := 'Letters';
  OutlineFinder := BoxLetters;
  Style := DefaultLetters;
  Style.Height := 70;
  Style.Thickness := 10;
  Make('H');
  CheckNear(70 * 70 * 10, SolidVolume(Content), 0.1, 'a block');
  CheckInt(6, Length(Content.Faces), 'its faces');
  CheckInt(12, Length(Content.Edges), 'its edges');
  Make('O');
  CheckNear((4900 - 900) * 10, SolidVolume(Content), 0.1, 'with a hole');
  CheckInt(10, Length(Content.Faces), 'the faces of the hole, too');
  Make('X');
  CheckNear((2 * 700 - 100) * 10, SolidVolume(Content), 0.1, 'bars that overlap');
  CheckInt(14, Length(Content.Faces), 'are one body');
  Make('H O');
  CheckNear(270, Box.Max.X, 1e-6, 'a space between');
  { Lines }
  Style.Align := laLeft;
  Make('HHH'#10'H');
  CheckNear(170, Box.Max.Y, 1e-6, 'two lines');
  CheckNear(0, Length3(Box.Min), 1e-6, 'at the origin');
  Style.Align := laRight;
  Make('HHH'#10'H');
  CheckNear(200, LowLeft, 1e-6, 'at the right');
  Style.Align := laCenter;
  Make('HHH'#10'H');
  CheckNear(100, LowLeft, 1e-6, 'in the middle');
  Style.Align := laLeft;
  { Flat, and only the edges }
  Style.Thickness := 0;
  Make('O');
  CheckInt(1, Length(Content.Faces), 'flat');
  CheckNear(1, Content.Faces[0].Normal.Z, 1e-9, 'and seen from above');
  Style.Filled := False;
  Make('O');
  CheckInt(0, Length(Content.Faces), 'without faces');
  CheckInt(8, Length(Content.Edges), 'only edges');
  Make('  '#10);
  CheckInt(0, Length(Content.Points), 'nothing to see');
  try
    Make(StringOfChar('H', MaxLetters + 1));
    Check(False, 'too many');
  except
    on ESketchError do Check(True, 'too many');
  end;

  { In the model }
  Style.Filled := True;
  Style.Thickness := 10;
  Make('HO');
  M.Clear;
  Place.X := Vector3(1, 0, 0);
  Place.Y := Vector3(0, 0, 1);
  Place.Z := Vector3(0, -1, 0);
  Place.Origin := Vector3(500, 0, 300);
  M.BeginChange;
  I := M.AddPlaced(False, 'Sign', Content, Place);
  M.EndChange;
  Check(M.Places[I].Selected and not M.Parts[M.Places[I].Part].IsGroup, 'a component');
  CheckAt(M.PlacedBox(I).Min, 500, -10, 300, 'on a wall');
  CheckAt(M.PlacedBox(I).Max, 670, 0, 370, 'upright');
  CheckNear(89000, SolidVolume(M.PlacedContent(I)), 0.1, 'as thick as before');
  M.Undo;
  CheckInt(0, M.NumPlaces, 'undone');

  { With the fonts of this computer }
  OutlineFinder := nil;
  Style := DefaultLetters;
  if not FindOutlines('H', Style.Font, Line, Step) or (Line.Loops = nil) then
  begin
    WriteLn('Sketch tests: no fonts here');
    Exit;
  end;
  Make('H');
  CheckNear(250, Box.Max.Y, 0.01, 'the height of a capital letter');
  CheckNear(25, Box.Max.Z, 1e-6, 'the thickness');
  Make('Bo8&%@ 가나다 뷁'#10'한글 gjQ');
  Check(SolidVolume(Content) > 0, 'a body of real letters');
  Rounds := 0;
  for I := 0 to High(Content.Edges) do
    if Content.Edges[I].Soft then Inc(Rounds);
  Check(Rounds > 50, 'with round sides');
  Style.Font.Bold := True;
  Make('H');
  Check(SolidVolume(Content) > 0, 'bold');
end;

function SliceArea(const Origin, Normal: TVector3): Double;
var
  Plane: TCutPlane;
  Parts: TCutParts;
  Fill: TVectors;
  N, T: Integer;
begin
  Result := 0;
  Plane := SectionPlane(NewSection(Origin, Normal));
  Parts := CutModel(M, Plane);
  for N := 0 to High(Parts) do
  begin
    Fill := FillCut(Parts[N], Plane);
    for T := 0 to Length(Fill) div 3 - 1 do
      Result := Result + Length3(Cross3(Sub3(Fill[T * 3 + 1], Fill[T * 3]),
        Sub3(Fill[T * 3 + 2], Fill[T * 3]))) / 2;
  end;
end;

procedure TestMany;
var
  I, Face: Integer;
  X, Y, W, D, Z: Double;
  Ray: TRay3;
  Way, Expected, Height: Double;
begin
  CurrentTest := 'Many steps';
  RandSeed := 7;
  M.Clear;
  Rectangle(0, 0, 10000, 10000, 0);
  Push(0, 1000);
  Expected := 1e11;
  for I := 1 to 150 do
  begin
    X := Random(18) * 500;
    Y := Random(18) * 500;
    W := 500;
    D := 500;
    Ray.Origin := Vector3(X + 250, Y + 250, 1e5);
    Ray.Direction := Vector3(0, 0, -1);
    M.FaceAt(Ray, Way);
    Z := 1e5 - Way;
    Rectangle(X, Y, X + W, Y + D, Z);
    Face := M.FaceAt(Ray, Way);
    Height := (Random(7) - 3) * 100 + 50;
    if Z + Height < 100 then Height := 50;
    { The square can be cut by lines from before, but only along its sides. }
    CheckNear(W * D, M.FaceArea(Face), 1, Format('step %d has its square', [I]));
    Push(Face, Height);
    Expected := Expected + W * D * Height;
    CheckNear(Expected, M.Volume, 1000, Format('the space after step %d', [I]));
    CheckCounts(M.NumPoints, M.NumEdges, M.NumFaces, Format('step %d', [I]));
    if Failures > 0 then
    begin
      WriteLn(Format('A square at %g, %g, %g goes up by %g', [X, Y, Z, Height]));
      Break;
    end;
  end;
  CheckCounts(M.NumPoints, M.NumEdges, M.NumFaces, 'in the end');
  { Slices of all of it, between the heights and sides that there are }
  Height := 0;
  for I := 0 to Ceil(M.Box.Max.Z / 50) - 1 do
    Height := Height + 50 * SliceArea(Vector3(0, 0, 25 + I * 50), Vector3(0, 0, -1));
  CheckNear(Expected, Height, 1e6, 'level slices');
  Height := 0;
  for I := 0 to 19 do
    Height := Height + 500 * SliceArea(Vector3(250 + I * 500, 0, 0), Vector3(1, 0, 0));
  CheckNear(Expected, Height, 1e6, 'upright slices');
end;

{ The ground that Scene3D.Sketch.Terrain makes and changes }
procedure TestTerrain;
var
  Terrain: TTerrain;
  Lines, Content, Rest: TSketchContent;
  Outlines: TOutlines;
  Spot: TGroundSpot;
  I, J, Count, Faces: Integer;
  Z: Double;
  A, B: TVector3;
  Ray: TRay3;

  function SamePlace(const A, B: TVector3): Boolean;
  begin
    Result := Length3(Sub3(A, B)) < 0.01;
  end;

  { Seen from above }
  function PlanArea(const Content: TSketchContent): Double;
  var
    I, J, K: Integer;
    A, B: TVector3;
  begin
    Result := 0;
    for I := 0 to High(Content.Faces) do
      for J := 0 to High(Content.Faces[I].Loops) do
        for K := 0 to High(Content.Faces[I].Loops[J]) do
        begin
          A := Content.Points[Content.Faces[I].Loops[J][K]];
          B := Content.Points[Content.Faces[I].Loops[J][(K + 1) mod
            Length(Content.Faces[I].Loops[J])]];
          Result := Result + (A.X * B.Y - B.X * A.Y) / 2;
        end;
  end;

  { One sheet without gaps, all of it looking up, and each face flat }
  procedure CheckSheet(const Content: TSketchContent; Area: Double; const What: string);
  var
    Around: TIndexLists;
    I, J, K, Wrong: Integer;
    P: TVector3;
  begin
    CheckNear(Area, PlanArea(Content), Area * 1e-6, What + ': its area');
    Around := FacesOfEdges(Content);
    Wrong := 0;
    for I := 0 to High(Around) do
      if not (Length(Around[I]) in [1, 2]) then Inc(Wrong);
    Check(Wrong = 0, Format('%s: %d edges without a face or with too many', [What, Wrong]));
    Wrong := 0;
    for I := 0 to High(Content.Faces) do
      with Content.Faces[I] do
      begin
        if Normal.Z <= 0 then Inc(Wrong);
        for J := 0 to High(Loops) do
          for K := 0 to High(Loops[J]) do
          begin
            P := Sub3(Content.Points[Loops[J][K]], Content.Points[Loops[0][0]]);
            if Abs(Dot3(P, Normal)) > 0.01 then Inc(Wrong);
          end;
      end;
    Check(Wrong = 0, Format('%s: %d faces are wrong', [What, Wrong]));
  end;

  procedure Line(const A, B: TVector3);
  var
    N: Integer;
  begin
    N := Length(Lines.Points);
    SetLength(Lines.Points, N + 2);
    Lines.Points[N] := A;
    Lines.Points[N + 1] := B;
    SetLength(Lines.Edges, Length(Lines.Edges) + 1);
    Lines.Edges[High(Lines.Edges)] := Default(TSketchEdge);
    Lines.Edges[High(Lines.Edges)].A := N;
    Lines.Edges[High(Lines.Edges)].B := N + 1;
  end;

  function Ring(const Center: TVector3; Radius: Double; Sides: Integer): TVectors;
  var
    I: Integer;
  begin
    Result := nil;
    SetLength(Result, Sides);
    for I := 0 to Sides - 1 do
      Result[I] := Add3(Center, Vector3(Radius * Cos(I * 2 * Pi / Sides),
        Radius * Sin(I * 2 * Pi / Sides), 0));
  end;

  procedure Loop(const Path: TVectors);
  var
    I: Integer;
  begin
    for I := 0 to High(Path) do
      Line(Path[I], Path[(I + 1) mod Length(Path)]);
  end;

  procedure CheckHeight(X, Y, Expected, Tolerance: Double; const What: string);
  begin
    if Terrain.HeightAt(X, Y, Z) then
      CheckNear(Expected, Z, Tolerance, What)
    else
      Check(False, What + ': no ground');
  end;

begin
  { A net }
  Content := GridTerrain(10000, 8000, 1000);
  Check(Length(Content.Points) = 99, 'the points of a net');
  CheckSheet(Content, 80e6, 'a net');
  I := 0;
  try
    GridTerrain(1e6, 1e6, 100);
  except
    on ESketchError do I := 1;
  end;
  Check(I = 1, 'a net can have too many fields');

  Content := GridTerrain(4600, 2700, 1000);
  Check(Length(Content.Points) = 15, 'only whole fields');
  Check(Length(Content.Edges) = 22 + 8, 'the edges of a net');
  J := 0;
  for I := 0 to High(Content.Edges) do
    with Content.Edges[I] do
      if Soft and Smooth and (Abs(Content.Points[A].X - Content.Points[B].X) = 1000) and
        ((Content.Points[A].X > Content.Points[B].X) <>
        (Content.Points[A].Y > Content.Points[B].Y)) then Inc(J);
  Check(J = 8, 'its diagonals go the same way');

  { One more point }
  Terrain := TTerrain.Create(Content);
  Check(SamePlace(Terrain.NearPlace(Vector3(1010, 990, 0), 20), Vector3(1000, 1000, 0)),
    'the next corner');
  Check(SamePlace(Terrain.NearPlace(Vector3(1300, 1010, 0), 20), Vector3(1300, 1000, 0)),
    'the next edge');
  Check(SamePlace(Terrain.NearPlace(Vector3(1300, 1200, 0), 20), Vector3(1300, 1200, 0)),
    'nothing near');
  Terrain.Pull(Vector3(1300, 1200, 0), 100);
  Check((Length(Terrain.Content.Points) = 16) and (Length(Terrain.Content.Faces) = 18),
    'a point in a triangle');
  CheckSheet(Terrain.Content, 8e6, 'a point in a triangle');
  CheckHeight(1300, 1200, 100, 0.01, 'the new point');
  Terrain.Pull(Vector3(2300, 1000, 0), -50);
  Check((Length(Terrain.Content.Points) = 17) and (Length(Terrain.Content.Faces) = 20),
    'a point on an edge');
  CheckSheet(Terrain.Content, 8e6, 'a point on an edge');
  CheckHeight(2300, 1000, -50, 0.01, 'the point on an edge');
  Terrain.Pull(Vector3(3000, 2000, 0), 70);
  Check(Length(Terrain.Content.Points) = 17, 'a point at the border');
  CheckHeight(3000, 1999.99, 70, 0.01, 'that was there');
  CheckSheet(Terrain.Content, 8e6, 'a point at the border');
  Terrain.Free;

  { Up from more than one point }
  Content := GridTerrain(10000, 8000, 1000);
  for I := 0 to High(Content.Edges) do
    with Content.Edges[I] do
      Selected := (Content.Points[A].Y = 4000) and (Content.Points[B].Y = 4000) and
        (Min(Content.Points[A].X, Content.Points[B].X) >= 3000) and
        (Max(Content.Points[A].X, Content.Points[B].X) <= 6000);
  Terrain := TTerrain.Create(Content);
  Check(Length(Terrain.SelectedPoints) = 4, 'what is selected');
  Terrain.Lift(Terrain.SelectedPoints, 3000, 1000);
  CheckHeight(4000, 4000, 1000, 0.01, 'a ridge');
  CheckHeight(6000, 4000, 1000, 0.01, 'and its end');
  CheckHeight(4000, 6000, 250, 0.01, 'its slope');
  CheckHeight(2000, 3000, 544.9, 0.1, 'around its end');
  Terrain.Free;
  Content := GridTerrain(10000, 8000, 1000);

  { Up and down }
  Terrain := TTerrain.Create(Content);
  Terrain.Lift(Vector3(5000, 4000, 0), 3000, 1500);
  CheckSheet(Terrain.Content, 80e6, 'a hill');
  CheckHeight(5000, 4000, 1500, 0.01, 'the top');
  CheckHeight(5000, 7000, 0, 0.01, 'where the hill ends');
  CheckHeight(1000, 1000, 0, 0.01, 'beside the hill');
  Check(Terrain.HeightAt(6000, 4000, Z) and (Z > 500) and (Z < 1500), 'its slope');
  Check(not Terrain.HeightAt(11000, 4000, Z), 'nothing is out there');

  { A level place, with an inner corner }
  Outlines := nil;
  SetLength(Outlines, 1);
  Outlines[0] := TVectors.Create(Vector3(3000, 3000, 0), Vector3(6000, 3000, 0),
    Vector3(6000, 4500, 0), Vector3(4500, 4500, 0), Vector3(4500, 6000, 0),
    Vector3(3000, 6000, 0));
  Check(Terrain.Stamp(Outlines, 700, 800), 'a level place');
  CheckSheet(Terrain.Content, 80e6, 'a level place');
  CheckHeight(3100, 3100, 700, 0.01, 'one corner of it');
  CheckHeight(4400, 5900, 700, 0.01, 'and another');
  CheckHeight(9000, 7000, 0, 0.01, 'far from it');
  Content := Terrain.Content;
  Outlines[0] := Ring(Vector3(100, 100, 0), 1000, 12);
  Check(not Terrain.Stamp(Outlines, 0, 500), 'not over the border');
  Check(Length(Terrain.Content.Points) = Length(Content.Points), 'and nothing changes');

  { A road }
  Lines := Default(TSketchContent);
  Line(Vector3(-1000, 500, 0), Vector3(11000, 500, 0));
  Line(Vector3(-1000, 1700, 9000), Vector3(11000, 7300, 9000));
  Check(Terrain.Drape(Lines), 'lines on the ground');
  CheckSheet(Terrain.Content, 80e6, 'lines on the ground');
  Faces := Length(Terrain.Content.Faces);
  CheckHeight(3100, 3100, 700, 0.01, 'its height stays');
  Terrain.Drape(Lines);
  Check(Length(Terrain.Content.Faces) = Faces, 'the same lines again');
  Lines := Default(TSketchContent);
  Line(Vector3(20000, 0, 0), Vector3(20000, 9000, 0));
  Check(not Terrain.Drape(Lines), 'lines beside it');
  Terrain.Free;

  { Smaller triangles, only some of them, and the other way across }
  Terrain := TTerrain.Create(GridTerrain(4000, 4000, 1000));
  Check(Terrain.FindFlip(Vector3(520, 510, 0), A, B), 'the edge across a field');
  CheckNear(1000 * Sqrt(2), Length3(Sub3(A, B)), 0.01, 'its length');
  Check(Terrain.Flip(Vector3(520, 510, 0)), 'turned');
  CheckSheet(Terrain.Content, 16e6, 'turned');
  Terrain.Refine(False);
  CheckSheet(Terrain.Content, 16e6, 'smaller triangles');
  Check(Length(Terrain.Content.Faces) >= 64, 'there are more');
  Content := Terrain.Content;
  Terrain.Free;
  Count := Length(Content.Faces);
  for I := 0 to High(Content.Faces) do Content.Faces[I].Selected := I = 0;
  Terrain := TTerrain.Create(Content);
  Terrain.Refine(True);
  CheckSheet(Terrain.Content, 16e6, 'only one smaller');
  Check((Length(Terrain.Content.Faces) > Count) and
    (Length(Terrain.Content.Faces) < Count + 12), 'and what is around it');
  Terrain.Free;

  { Hills from their contour lines }
  Lines := Default(TSketchContent);
  for I := 0 to 4 do
    Loop(Ring(Vector3(0, 0, I * 500), 10000 - I * 2000, 36));
  Content := ContourTerrain(Lines);
  CheckSheet(Content, 18 * 1e8 * Sin(Pi / 18), 'from contour lines');
  Terrain := TTerrain.Create(Content);
  CheckHeight(0, 0, 2000, 0.01, 'the top');
  CheckHeight(9000, 0, 250, 60, 'half way to the second line');
  CheckHeight(-5000, 0, 1250, 60, 'and on the other side');
  Terrain.Free;
  Lines := Default(TSketchContent);
  Check(ContourTerrain(Lines).Faces = nil, 'no lines, no ground');

  { Many lines and places }
  RandSeed := 5;
  for J := 1 to 60 do
  begin
    Terrain := TTerrain.Create(GridTerrain(10000, 8000, 1000));
    Terrain.Lift(Vector3(5000, 4000, 0), 3000, 1500);
    Lines := Default(TSketchContent);
    for I := 1 to 20 do
      if Odd(J) then
        Line(Vector3(Random * 12000 - 1000, Random * 10000 - 1000, 0),
          Vector3(Random * 12000 - 1000, Random * 10000 - 1000, 0))
      else
        Line(Vector3(Random(20) * 500, Random(16) * 500, 0),
          Vector3(Random(20) * 500, Random(16) * 500, 0));
    Terrain.Drape(Lines);
    Outlines[0] := Ring(Vector3(5000, 4000, 0), 1000 + Random * 800, 3 + Random(20));
    Check(Terrain.Stamp(Outlines, Random * 900, 100 + Random * 900), 'a place in between');
    CheckSheet(Terrain.Content, 80e6, Format('random ground %d', [J]));
    Terrain.Free;
  end;

  { In a model: loose beside something else, and in a group that is there twice }
  M.Clear;
  M.DrawPath([Vector3(20000, 0, 0), Vector3(21000, 0, 0), Vector3(21000, 1000, 0),
    Vector3(20000, 1000, 0)], True, False);
  M.PushPull(0, 2000 * M.Faces[0].Normal.Z);
  M.SelectAll;
  Content := SelectedContent(M);
  Check((Length(Content.Points) = 8) and (Length(Content.Edges) = 12) and
    (Length(Content.Faces) = 6), 'what is selected');
  Outlines := FindFootprint(Content, False);
  Check((Length(Outlines) = 1) and (Length(Outlines[0]) = 4), 'where it stands');
  M.SelectNone;
  M.DrawPath([Vector3(0, 0, 0), Vector3(4000, 0, 0), Vector3(4000, 4000, 0),
    Vector3(0, 4000, 0)], True, False);
  M.DrawPath([Vector3(1000, 1000, 0), Vector3(2000, 1000, 0), Vector3(2000, 2000, 0),
    Vector3(1000, 2000, 0)], True, False);
  Ray.Origin := Vector3(500, 500, 10000);
  Ray.Direction := Vector3(0, 0, -1);
  Check(FindGround(M, Ray, Spot) and (Spot.Place = -1), 'loose ground');
  Terrain := TakeGround(M, Spot, Rest);
  Check((Length(Terrain.Content.Points) = 8) and (Length(Rest.Points) = 8), 'without the box');
  Terrain.Lift(Vector3(0, 0, 0), 500, 300);
  M.BeginChange;
  PutGround(M, Spot, Terrain, Rest);
  M.EndChange;
  Terrain.Free;
  CheckNear(300, M.Points[8].Z, 0.01, 'a corner is higher');
  CheckNear(2000, M.Box.Max.Z, 0.01, 'the box is still there');
  M.Undo;
  CheckNear(0, M.Points[8].Z, 0.01, 'undone');

  M.Clear;
  M.AddPlaced(True, 'Ground', GridTerrain(4000, 4000, 1000), NoPlace3);
  M.SelectNone;
  M.SelectPlace(0, True);
  M.CopySelected(Vector3(10000, 0, 0));
  Ray.Origin := Vector3(11900, 2100, 10000);
  Check(FindGround(M, Ray, Spot) and (Spot.Place = 1), 'ground in a group');
  Terrain := TakeGround(M, Spot, Rest);
  Terrain.Lift(Vector3(12000, 2000, 0), 1500, 700);
  M.BeginChange;
  PutGround(M, Spot, Terrain, Rest);
  M.EndChange;
  Terrain.Free;
  CheckNear(700, ContentBox(M.PartContent(1)).Max.Z, 0.01, 'the group has a hill');
  CheckNear(12000, ContentBox(M.PartContent(1)).Center.X, 0.01, 'at its place');
  CheckNear(0, ContentBox(M.PartContent(0)).Max.Z, 0.01, 'the other one has none');
  M.Undo;
  CheckNear(0, ContentBox(M.PartContent(1)).Max.Z, 0.01, 'undone in the group');
  M.Clear;
end;

procedure TestUnits;
var
  Own: TSketchUnits;

  function Units(Format: TUnitFormat; LengthUnit: TLengthUnit; Precision: Integer;
    Bare: Boolean = False): TSketchUnits;
  begin
    Result := Millimeters;
    Result.Format := Format;
    Result.LengthUnit := LengthUnit;
    Result.Precision := Precision;
    Result.Bare := Bare;
  end;

  procedure CheckText(const Expected, Actual: string);
  begin
    Check(Expected = Actual, 'expected ' + Expected + ', got ' + Actual);
  end;

  procedure CheckRead(const Text: string; const Used: TSketchUnits; Expected: Double);
  var
    Values: TTypedValues;
  begin
    if not ReadTyped(Text, Used, Values) then
      Check(False, 'cannot read ' + Text)
    else
      CheckNear(Expected, Values[0].Value, 1e-6, 'reads ' + Text);
  end;

  procedure Refuse(const Text: string);
  var
    Values: TTypedValues;
  begin
    Check(not ReadTyped(Text, Millimeters, Values), 'refuses ' + Text);
  end;

const
  Inch = 25.4;
var
  Feet, Parts: TSketchUnits;
  Values: TTypedValues;
begin
  CurrentTest := 'Units';
  Feet := Units(ufArchitectural, luInch, 4);
  Parts := Units(ufFractional, luInch, 3);
  CheckText('~ 1234.6 mm', LengthText(1234.56));
  CheckText('1234.6 mm', LengthText(1234.6));
  CheckText('1234.6 mm', PlainLengthText(1234.56, Millimeters));
  { A half goes up, or down when it is less than zero. }
  CheckText('~ 2500.1 mm', LengthText(2500.05));
  CheckText('~ -2500.1 mm', LengthText(-2500.05));
  { Less than a thousandth of the unit does not count. }
  CheckText('1.000 m', LengthText(1000.4, Units(ufDecimal, luMeter, 3)));
  CheckText('1.235 m', LengthText(1234.56, Units(ufDecimal, luMeter, 3)));
  CheckText('~ 123.5', LengthText(1234.56, Units(ufDecimal, luCentimeter, 1, True)));
  CheckText('5'' 3 1/2"', LengthText(63.5 * Inch, Feet));
  CheckText('5''', LengthText(60 * Inch, Feet));
  CheckText('1/16"', LengthText(Inch / 16, Feet));
  CheckText('0"', LengthText(0, Feet));
  CheckText('~ 1''', LengthText(11.99 * Inch, Feet));
  CheckText('-1'' 2"', LengthText(-14 * Inch, Feet));
  CheckText('63 1/2"', LengthText(63.5 * Inch, Parts));
  CheckText('5.25''', LengthText(63 * Inch, Units(ufEngineering, luFoot, 2)));
  CheckText('5''', LengthText(60 * Inch, Units(ufEngineering, luFoot, 2)));
  CheckText('1 1/2', LengthText(1.5 * Inch, Units(ufFractional, luInch, 3, True)));
  CheckText('500 mm²', AreaText(500, Millimeters));
  CheckText('1.5 m²', AreaText(1.5e6, Millimeters));
  CheckText('2 ft²', AreaText(2 * Sqr(12 * Inch), Feet));
  CheckText('3 in³', VolumeText(3 * Inch * Inch * Inch, Parts));
  { With units of their own they have as many digits as they need, up to the precision. }
  Own := Millimeters;
  Own.AreaUnit := suMeter;
  Own.VolumeUnit := suCentimeter;
  CheckText('0.01 m²', AreaText(12345.6789, Own));
  CheckText('1 m²', AreaText(1e6, Own));
  CheckText('0.65 cm³', VolumeText(645.16, Own));
  Own.AreaUnit := suYard;
  Own.AreaPrecision := 3;
  Own.VolumeUnit := suFoot;
  Own.VolumePrecision := 6;
  CheckText('14.765 yd²', AreaText(12345678.9, Own));
  CheckText('0.435984 ft³', VolumeText(12345678.9, Own));
  { Feet and inches decide it themselves. }
  Own.Format := ufArchitectural;
  Own.AreaPrecision := 2;
  Own.VolumePrecision := 2;
  CheckText('1.91 in²', AreaText(1234.5678, Own));
  CheckText('1 ft²', AreaText(92903.04, Own));
  CheckText('753.38 in³', VolumeText(12345678.9, Own));
  CheckText('35314.67 ft³', VolumeText(1e12, Own));
  Own.Format := ufEngineering;
  CheckText('0.01 ft²', AreaText(645.16, Own));
  Own.Format := ufFractional;
  CheckText('19135.84 in²', AreaText(12345678.9, Own));
  CheckText('30.0°', AngleText(30, Own));
  CheckText('~ 33.3°', AngleText(33.3333, Own));
  CheckText('~ 90.0°', AngleText(89.96, Own));
  Own.AnglePrecision := 0;
  CheckText('~ -46°', AngleText(-45.5, Own));
  Own.AnglePrecision := 3;
  CheckText('359.999°', AngleText(359.999, Own));

  CheckRead('1200', Millimeters, 1200);
  CheckRead('~ 1234.6 mm', Millimeters, 1234.6);
  CheckRead('1yd', Millimeters, 914.4);
  CheckRead('~ 1''', Feet, 12 * Inch);
  CheckRead('1.2m', Feet, 1200);
  CheckRead('12', Feet, 12 * Inch);
  CheckRead('2', Units(ufEngineering, luFoot, 2), 24 * Inch);
  CheckRead('3', Units(ufDecimal, luCentimeter, 1), 30);
  CheckRead('5'' 3 1/2"', Millimeters, 63.5 * Inch);
  CheckRead('5''3', Millimeters, 63 * Inch);
  CheckRead('3/4"', Millimeters, 0.75 * Inch);
  CheckRead('1 1/2', Parts, 1.5 * Inch);
  CheckRead('-1'' 6"', Millimeters, -18 * Inch);
  CheckRead('2ft', Millimeters, 24 * Inch);
  CheckRead('8in', Millimeters, 8 * Inch);
  Refuse('5'' -3"');
  Refuse('1/0');
  Refuse('1 x/2');
  Refuse('"');
  Check(ReadTyped('45', Feet, Values) and (Values[0].Plain = 45), 'an angle has no unit');
  Check(ReadTyped('12s', Feet, Values) and (Values[0].Kind = tkSides) and
    (Values[0].Value = 12), 'and sides have none');

  { Undo leaves them. }
  M.Clear;
  Check(SameUnits(M.Units, Millimeters), 'a new model has millimeters');
  Rectangle(0, 0, 1000, 600, 0);
  M.Units := Feet;
  Check(M.CanUndo, 'something to undo');
  M.Undo;
  Check((M.NumFaces = 0) and SameUnits(M.Units, Feet), 'only the rectangle is undone');
end;

{ Edges and faces that only some scenes hide }
{ Scenes that do not remember everything }
{ Parts that always face the camera }
procedure TestTurning;
var
  M: TSketchModel;
  State: TSketchState;
  Ray: TRay3;
  Place: TPlace3;
  Name: string;

  procedure CheckAt(const P: TVector3; X, Y, Z: Double; const What: string);
  begin
    Check(Length3(Sub3(P, Vector3(X, Y, Z))) < 1e-9, Format('%s: %.3f, %.3f, %.3f', [What,
      P.X, P.Y, P.Z]));
  end;

begin
  CurrentTest := 'Turning';
  M := TSketchModel.Create;
  try
    M.BeginChange;
    M.DrawPath([Vector3(0, 0, 0), Vector3(500, 0, 0), Vector3(500, 0, 2000),
      Vector3(0, 0, 2000)], True, False);
    M.SelectAll;
    M.MakePart(False, 'Tree');
    M.EndChange;
    State := M.Copy;
    State.Parts[0].Turns := True;
    { Half as wide, turned to the left and higher }
    State.Places[0].Place.X := Vector3(0, 0.5, 0);
    State.Places[0].Place.Y := Vector3(-1, 0, 0);
    State.Places[0].Place.Z := Vector3(0, 0, 3);
    M.Assign(State);
    Ray.Origin := Vector3(0, -9000, 5000);
    Ray.Ahead := Normalize3(Vector3(0, 9, -5));
    Ray.Direction := Ray.Ahead;
    Place := M.TurnedPlace(M.Places[0], Ray);
    CheckAt(Place.X, 0.5, 0, 0, 'its front is to the camera, and it stays as wide');
    CheckAt(Place.Y, 0, 1, 0, 'as deep');
    CheckAt(Place.Z, 0, 0, 3, 'and as high');
    { It is turned by a quarter inside of its place, where the other side is not half. }
    Place := M.TurnedToSun(M.Places[0], Ray);
    CheckAt(Place.X, 1, 0, 0, 'its shadow is as wide as SketchUp makes it');
    CheckAt(Place.Z, 0, 0, 3, 'and as high');
    State := M.Copy;
    State.Parts[0].OwnShadow := True;
    M.Assign(State);
    Name := IncludeTrailingPathDelimiter(GetTempDir) + 'arti-turning.ask';
    SaveSketch(M, Name);
    M.Clear;
    LoadSketch(M, Name);
    DeleteFile(Name);
    Check(M.Parts[0].Turns and M.Parts[0].OwnShadow, 'both are in the file');
  finally
    M.Free;
  end;
end;

procedure TestSceneParts;
const
  Everything = [Low(TScenePart)..High(TScenePart)];
var
  Stored: TSketchModel;
  Camera: TSketchCamera;
  Style: TSketchStyle;
  Tag: TSketchTag;
  FileName: string;
begin
  CurrentTest := 'Parts of scenes';
  M.Clear;
  Rectangle(0, 0, 1000, 600, 0);
  Camera := DefaultView.Camera;
  Camera.Known := True;
  Camera.Eye := Vector3(0, -5000, 2000);
  Camera.FieldOfView := 35;
  M.BeginChange;
  M.AddTag('Roof');
  M.AddScene(1, M.TakeScene('All', Camera));
  M.EndChange;
  Check(M.SceneParts(1) = Everything, 'a new scene remembers everything');
  M.BeginChange;
  M.SetSceneParts(1, [spCamera, spTags], Camera);
  M.EndChange;
  Check(M.SceneParts(1) = [spCamera, spTags], 'only two parts');
  Style := M.Style;
  Style.Faces := fsMono;
  M.Style := Style;
  M.SelectAll;
  M.BeginChange;
  M.HideSelected;
  Tag := M.Tags[1];
  Tag.Hidden := True;
  M.ChangeTag(1, Tag);
  M.EndChange;
  M.ShowScene(1);
  Check((M.Style.Faces = fsMono) and M.Edges[0].Hidden, 'the rest stays as it is');
  Check(not M.Tags[1].Hidden, 'the tag is shown');
  FileName := IncludeTrailingPathDelimiter(ParamStr(1)) + 'scene-parts.ask';
  Stored := TSketchModel.Create;
  try
    SaveSketch(M, FileName);
    LoadSketch(Stored, FileName);
    Check(Stored.SceneParts(1) = [spCamera, spTags], 'a file keeps it');
  finally
    Stored.Free;
  end;
  M.Undo;
  M.Undo;
  Check(M.SceneParts(1) = Everything, 'undone');
  M.Redo;
  Check(M.SceneParts(1) = [spCamera, spTags], 'and again');
  M.BeginChange;
  M.SetSceneParts(1, Everything, Camera);
  M.EndChange;
  M.ShowScene(1);
  Check((M.Style.Faces <> fsMono) and not M.Edges[0].Hidden, 'it still had the rest');
  { One that never knew of objects, as in files of others }
  M.BeginChange;
  M.RemoveScene(1);
  M.AddScene(1, Default(TSketchScene));
  M.EndChange;
  Check(M.SceneParts(1) = Everything - [spCamera, spHiding, spAxes], 'without a camera and more');
  M.SelectAll;
  M.BeginChange;
  M.HideSelected;
  M.SetSceneParts(1, Everything, Camera);
  M.EndChange;
  M.ShowScene(1);
  Check(M.Edges[0].Hidden and M.Scenes[1].View.Camera.Known, 'they are as they were then');
  M.Clear;
end;

procedure TestSceneAxes;
var
  Stored: TSketchModel;
  Place: TPlace3;
  FileName: string;
begin
  CurrentTest := 'Axes of scenes';
  M.Clear;
  Rectangle(0, 0, 1000, 600, 0);
  M.BeginChange;
  M.AddScene(1, M.TakeScene('Usual', DefaultView.Camera));
  Place := NoPlace3;
  Place.Origin := Vector3(100, 200, 300);
  Place.X := Vector3(0, 1, 0);
  Place.Y := Vector3(-1, 0, 0);
  M.SetAxes(Place);
  M.AddScene(2, M.TakeScene('Turned', DefaultView.Camera));
  M.AddScene(3, M.TakeScene('Any', DefaultView.Camera));
  M.SetSceneParts(3, M.SceneParts(3) - [spAxes], DefaultView.Camera);
  M.EndChange;
  M.ShowScene(1);
  Check((M.Axes.X.X = 1) and (Length3(M.Axes.Origin) = 0), 'the usual ones');
  M.ShowScene(3);
  Check(M.Axes.X.X = 1, 'they stay');
  M.ShowScene(2);
  Check((M.Axes.X.Y = 1) and (M.Axes.Origin.Z = 300), 'the turned ones');
  M.ShowScene(3);
  Check(M.Axes.X.Y = 1, 'they stay again');
  FileName := IncludeTrailingPathDelimiter(ParamStr(1)) + 'scene-axes.ask';
  Stored := TSketchModel.Create;
  try
    SaveSketch(M, FileName);
    LoadSketch(Stored, FileName);
    Check((Stored.Axes.X.Y = 1) and (Stored.Axes.Origin.Z = 300), 'the model in a file');
    Check((spAxes in Stored.SceneParts(1)) and not (spAxes in Stored.SceneParts(3)),
      'which scenes have them');
    Stored.ShowScene(1);
    Check((Stored.Axes.X.X = 1) and (Stored.Axes.Origin.Z = 0), 'the usual ones in a file');
    Stored.ShowScene(2);
    Check((Stored.Axes.X.Y = 1) and (Stored.Axes.Origin.Z = 300), 'the turned ones in a file');
  finally
    Stored.Free;
  end;
  M.Clear;
end;

procedure TestHiddenEdges;
var
  Stored: TSketchModel;
  FileName, Text: string;
  Lines: TStringList;
  I: Integer;

  { How many edges and faces are hidden, as 10 * edges + faces }
  function HiddenOnes(Model: TSketchModel): Integer;
  var
    N: Integer;
  begin
    Result := 0;
    for N := 0 to High(Model.Content.Edges) do
      if not Model.Content.Edges[N].Dead then
        Inc(Result, 10 * Ord(Model.Content.Edges[N].Hidden));
    for N := 0 to High(Model.Content.Faces) do
      if not Model.Content.Faces[N].Dead then
        Inc(Result, Ord(Model.Content.Faces[N].Hidden));
  end;

begin
  CurrentTest := 'Hidden edges';
  M.Clear;
  Rectangle(0, 0, 1000, 600, 0);
  M.BeginChange;
  M.AddScene(1, M.TakeScene('all', Default(TSketchCamera)));
  M.SelectAll;
  M.HideSelected;
  M.AddScene(2, M.TakeScene('none', Default(TSketchCamera)));
  M.EndChange;
  Check(HiddenOnes(M) = 41, 'all of it is hidden');
  M.ShowScene(1);
  Check(HiddenOnes(M) = 0, 'the first scene shows it');
  M.ShowScene(2);
  Check(HiddenOnes(M) = 41, 'the second one does not');
  M.ShowScene(1);
  { A new edge in two pieces of an old one }
  M.BeginChange;
  M.AddEdge(Vector3(500, 0, 0), Vector3(500, 600, 0));
  M.EndChange;
  M.ShowScene(2);
  Check(HiddenOnes(M) div 10 = 6, 'pieces are hidden as the whole was');
  FileName := IncludeTrailingPathDelimiter(ParamStr(1)) + 'hidden-edges.ask';
  I := HiddenOnes(M);
  Stored := TSketchModel.Create;
  Lines := TStringList.Create;
  try
    SaveSketch(M, FileName);
    LoadSketch(Stored, FileName);
    Check(HiddenOnes(Stored) = I, 'a file keeps it');
    Stored.ShowScene(1);
    Check(HiddenOnes(Stored) = 0, 'with the scene that shows it');
    Stored.ShowScene(2);
    Check(HiddenOnes(Stored) = I, 'and the one that does not');
    { Files from before scenes knew of edges }
    Lines.LoadFromFile(FileName);
    Text := StringReplace(Lines.Text, 'edge scenes', 'old edges', [rfReplaceAll]);
    Lines.Text := StringReplace(Text, 'face scenes', 'old faces', [rfReplaceAll]);
    Lines.SaveToFile(FileName);
    LoadSketch(Stored, FileName);
    Stored.ShowScene(1);
    Check(HiddenOnes(Stored) = I, 'in an old file it is hidden in all scenes');
  finally
    Lines.Free;
    Stored.Free;
  end;
  M.Clear;
end;

procedure TestPatterns;
var
  Tag: TSketchTag;
  Size: TSketchSize;
  Style: TSketchStyle;
  Stored: TSketchModel;
  FileName: string;
  Ends: TSizeEnds;
  I: Integer;

  function Broken(const Content: TSketchContent): Integer;
  var
    N: Integer;
  begin
    Result := 0;
    for N := 0 to High(Content.Edges) do
      Inc(Result, Ord(not Content.Edges[N].Dead and (Content.Edges[N].Pattern = lpDashDot)));
  end;

begin
  CurrentTest := 'Patterns';
  M.Clear;
  Rectangle(0, 0, 1000, 600, 0);
  M.BeginChange;
  M.AddTag('A');
  M.SelectAll;
  M.TagSelected(1);
  M.EndChange;
  Check(Broken(M.Content) = 0, 'a new tag has whole lines');
  Tag := M.Tags[1];
  Tag.Pattern := lpDashDot;
  M.BeginChange;
  M.ChangeTag(1, Tag);
  M.EndChange;
  Check(Broken(M.Content) = 4, 'the edges know the pattern of their tag');
  Push(0, 500);
  Check(Broken(M.Content) >= 4, 'and keep it');
  I := Broken(M.Content);
  M.BeginChange;
  M.SelectAll;
  M.MakePart(True, 'Box');
  M.EndChange;
  Check(Broken(M.Parts[0].Content) = I, 'also in a group');
  M.Undo;

  { What a file keeps }
  M.BeginChange;
  for Ends := Low(TSizeEnds) to High(TSizeEnds) do
  begin
    Size := Default(TSketchSize);
    Size.B := Vector3(1000, 0, 0);
    Size.Way := Vector3(0, -200, 0);
    Size.Ends := Ends;
    M.AddSize(Size);
  end;
  M.EndChange;
  Style := M.Style;
  Style.HiddenEdges := True;
  M.Style := Style;
  FileName := IncludeTrailingPathDelimiter(ParamStr(1)) + 'patterns.ask';
  Stored := TSketchModel.Create;
  try
    SaveSketch(M, FileName);
    LoadSketch(Stored, FileName);
    Check((Stored.Tags[1].Pattern = lpDashDot) and (Broken(Stored.Content) = I),
      'the pattern of a tag');
    Check(Stored.Style.HiddenEdges, 'that hidden edges are shown');
    for Ends := Low(TSizeEnds) to High(TSizeEnds) do
      Check(Stored.Sizes[Ord(Ends)].Ends = Ends, 'what a dimension ends with');
  finally
    Stored.Free;
  end;
  M.Style := DefaultStyle;

  { The bodies that are made from two know nothing of tags while they are made. }
  M.Clear;
  Rectangle(0, 0, 1000, 600, 0);
  Push(0, 500);
  M.BeginChange;
  M.AddTag('A');
  Tag.Name := 'A';
  M.ChangeTag(1, Tag);
  M.SelectAll;
  M.TagSelected(1);
  M.MakePart(True, 'One');
  M.EndChange;
  M.BeginChange;
  M.SelectNone;
  M.SelectPlace(0, True);
  M.CopySelected(Vector3(500, 300, 200));
  M.EndChange;
  M.BeginChange;
  Check(CombinePlaces(M, 0, 1, soSubtract) = saDone, 'solids with a tag');
  M.EndChange;
  Check((M.NumPlaces = 1) and (Broken(M.PlacedContent(0)) = 15) and (M.Places[0].Tag = 0),
    'only the edges that had it keep it');
  M.Clear;
end;

{ Scenes that remember which objects are hidden, and what a file keeps of all this }
procedure TestHiding;
var
  Material: TSketchMaterial;
  Stored: TSketchModel;
  Style: TSketchStyle;
  Shadows: TSketchShadows;
  Units: TSketchUnits;
  Size: TSketchSize;
  FileName: string;

  function Seen(Model: TSketchModel): string;
  begin
    Result := '';
    if not Model.Places[0].Hidden then Result := Result + 'a';
    if not Model.Places[1].Hidden then Result := Result + 'b';
    if not Model.Sizes[0].Hidden then Result := Result + 's';
  end;

  procedure Hide(Place: Integer);
  begin
    M.BeginChange;
    M.SelectNone;
    M.SelectPlace(Place, True);
    M.HideSelected;
    M.EndChange;
  end;

begin
  CurrentTest := 'Hiding';
  M.Clear;
  Rectangle(0, 0, 1000, 600, 0);
  M.BeginChange;
  M.SelectAll;
  M.MakePart(True, 'A');
  M.EndChange;
  M.BeginChange;
  M.SelectPlace(0, True);
  M.CopySelected(Vector3(3000, 0, 0));
  M.AddSize(NewLabel(Vector3(0, 0, 0), Vector3(200, 0, 300), 'one'#10'two'));
  M.EndChange;
  Check(SizeText(M.Sizes[0], Millimeters) = 'one'#10'two', 'the text of a label');
  M.BeginChange;
  M.AddScene(1, M.TakeScene('all', Default(TSketchCamera)));
  M.EndChange;
  Hide(1);
  M.BeginChange;
  M.AddScene(2, M.TakeScene('one', Default(TSketchCamera)));
  M.EndChange;
  Check(Seen(M) = 'as', 'one is hidden');
  M.BeginChange;
  M.SelectPlace(0, True);
  M.LockSelected(True);
  M.EndChange;
  Hide(0);
  Check((Seen(M) = 'as') and M.Places[0].Selected, 'what is locked stays');
  M.BeginChange;
  M.SelectPlace(0, True);
  Material := Default(TSketchMaterial);
  Material.Name := 'Locked';
  M.PaintSelected(M.AddMaterial(Material), False);
  M.TagSelected(M.AddTag('Locked'));
  M.ShadeSelected(scOff, scOff);
  Check((M.Places[0].Paint = 0) and (M.Places[0].Tag = 0) and not M.Places[0].NoCast,
    'and looks the same');
  M.EndChange;
  M.Undo;
  M.BeginChange;
  M.SelectPlace(0, True);
  M.LockSelected(False);
  M.EndChange;
  M.ShowScene(1);
  Check(Seen(M) = 'abs', 'the first scene shows all');
  M.ShowScene(2);
  Check(Seen(M) = 'as', 'the second one hides it again');
  { What is hidden later is so only in the scenes that are taken then. }
  M.ShowScene(1);
  Hide(0);
  M.ShowScene(1);
  Check(Seen(M) = 'abs', 'the first scene does not know of it');
  M.BeginChange;
  M.RemoveScene(1);
  M.EndChange;
  M.ShowScene(1);
  Check(Seen(M) = 'as', 'scenes keep what they hide when another one goes');
  M.Undo;
  Check(M.NumScenes = 2, 'undone');
  M.ShowScene(1);
  Check(Seen(M) = 'abs', 'the first one is as it was');
  { The same inside of a group }
  M.BeginChange;
  M.SelectAll;
  M.MakePart(True, 'B');
  M.EndChange;
  M.ShowScene(2);
  M.BeginChange;
  M.SelectAll;
  M.ExplodeSelected;
  M.EndChange;
  Check(Seen(M) = 'as', 'hidden inside of a group');

  Style := M.Style;
  Style.ProfileWidth := 4;
  Style.Extensions := 6;
  Style.Ends := 8;
  Style.NearWidth := 5;
  Style.EdgeColors := ecAxis;
  M.Style := Style;
  Shadows := M.Shadows;
  Shadows.North := 30;
  M.Shadows := Shadows;
  M.Units := Millimeters;
  FileName := IncludeTrailingPathDelimiter(ParamStr(1)) + 'hiding.ask';
  Stored := TSketchModel.Create;
  try
    SaveSketch(M, FileName);
    LoadSketch(Stored, FileName);
    Check(Seen(Stored) = 'as', 'a file keeps what is hidden');
    Stored.ShowScene(1);
    Check(Seen(Stored) = 'abs', 'and in which scenes');
    Stored.ShowScene(2);
    Check(Seen(Stored) = 'as', 'in both');
    Size := Stored.Sizes[0];
    Check((Size.Kind = zkLabel) and (Size.Text = 'one'#10'two') and (Size.Way.Z = 300),
      'a file keeps labels');
  finally
    Stored.Free;
  end;
  Material := Default(TSketchMaterial);
  Material.Name := 'Steel';
  Material.Opacity := 1;
  Material.Metal := 0.75;
  Material.Rough := 0.25;
  M.BeginChange;
  M.AddMaterial(Material);
  M.EndChange;
  M.Style := Style;
  M.Shadows := Shadows;
  M.Units := Millimeters;
  Stored := TSketchModel.Create;
  try
    SaveSketch(M, FileName);
    LoadSketch(Stored, FileName);
    Check(SameStyle(M.Style, Stored.Style) and (Stored.Style.Extensions = 6) and
      (Stored.Style.Ends = 8) and (Stored.Style.ProfileWidth = 4) and
      (Stored.Style.NearWidth = 5) and (Stored.Style.EdgeColors = ecAxis), 'the style of edges');
    CheckNear(30, Stored.Shadows.North, 1e-9, 'where north is');
    Check((Stored.Materials[1].Metal = 0.75) and (Stored.Materials[1].Rough = 0.25),
      'how a material shines');
    Check(SameUnits(M.Units, Stored.Units), 'and the units');
    Units := Millimeters;
    Units.LengthUnit := luYard;
    Units.AreaUnit := suMeter;
    Units.AreaPrecision := 4;
    Units.VolumeUnit := suYard;
    Units.VolumePrecision := 0;
    Units.AnglePrecision := 3;
    M.Units := Units;
    SaveSketch(M, FileName);
    LoadSketch(Stored, FileName);
    Check(SameUnits(Units, Stored.Units), 'units for each kind');
    M.Units := Millimeters;
  finally
    Stored.Free;
    DeleteFile(FileName);
  end;
end;

procedure TestTagFolders;
var
  Stored: TSketchModel;
  State: TSketchState;
  Folder: TSketchTagFolder;
  Tag: TSketchTag;
  FileName, Text: string;
  Lines: TStringList;

  function OffEdges(Model: TSketchModel): Integer;
  var
    N: Integer;
  begin
    Result := 0;
    for N := 0 to High(Model.Content.Edges) do
      Inc(Result, Ord(not Model.Content.Edges[N].Dead and Model.Content.Edges[N].Off));
  end;

begin
  CurrentTest := 'Tag folders';
  M.Clear;
  Rectangle(0, 0, 1000, 600, 0);
  M.BeginChange;
  M.AddTag('A');
  M.AddTag('B');
  M.SelectAll;
  M.TagSelected(1);
  M.AddTagFolder('Outer');
  M.AddTagFolder('Inner', 1);
  M.AddTagFolder('Other');
  Tag := M.Tags[1];
  Tag.Folder := 2;
  M.ChangeTag(1, Tag);
  M.EndChange;
  Check((M.NumTagFolders = 3) and (M.TagFolders[2].Folder = 1), 'a folder in a folder');
  Check(OffEdges(M) = 0, 'they hide nothing');
  Folder := M.TagFolders[1];
  Folder.Hidden := True;
  M.BeginChange;
  M.ChangeTagFolder(1, Folder);
  M.EndChange;
  Check((OffEdges(M) = 4) and M.IsOff(1) and not M.IsOff(2) and M.IsFolderOff(2) and
    not M.IsFolderOff(3) and not M.Tags[1].Hidden, 'the outer one hides all in it');
  M.BeginChange;
  M.AddScene(1, M.TakeScene('One', DefaultView.Camera));
  M.EndChange;
  Check((M.Scenes[1].HiddenTags = nil) and (Length(M.Scenes[1].HiddenFolders) = 1),
    'a scene knows the folder');
  M.ShowTags([], []);
  Check((OffEdges(M) = 0) and not M.TagFolders[1].Hidden, 'all shown');
  M.ShowTags([2]);
  M.ShowScene(1);
  Check((OffEdges(M) = 4) and M.TagFolders[1].Hidden and not M.Tags[2].Hidden, 'the scene');
  M.CloseTagFolder(3, True);
  M.BeginChange;
  Folder.Folder := 2;
  try
    M.ChangeTagFolder(1, Folder);
    Check(False, 'a folder in itself');
  except
    on ESketchError do Check(True, '');
  end;
  M.CancelChange;

  FileName := IncludeTrailingPathDelimiter(ParamStr(1)) + 'tagfolders.ask';
  Stored := TSketchModel.Create;
  Lines := TStringList.Create;
  try
    SaveSketch(M, FileName);
    LoadSketch(Stored, FileName);
    Check((Stored.NumTagFolders = 3) and (Stored.TagFolders[2].Folder = 1) and
      Stored.TagFolders[1].Hidden and Stored.TagFolders[3].Closed and
      (Stored.TagFolders[2].Name = 'Inner') and (Stored.Tags[1].Folder = 2), 'from a file');
    Check((OffEdges(Stored) = 4) and (Length(Stored.Scenes[1].HiddenFolders) = 1) and
      (Stored.Scenes[1].HiddenFolders[0] = 1), 'and what they hide');
    { In a circle }
    Lines.LoadFromFile(FileName);
    Text := StringReplace(Lines.Text, ' ', '', [rfReplaceAll]);
    Check(Pos('"folder":0', Text) > 0, 'the file has the folder');
    Lines.Text := StringReplace(Lines.Text, '"name" : "Outer"',
      '"name" : "Outer", "folder" : 1', []);
    Lines.SaveToFile(FileName);
    try
      LoadSketch(Stored, FileName);
      Check(False, 'folders in a circle');
    except
      on ESketchError do Check(True, '');
    end;
    { Another model has no such folders. }
    State := M.Whole;
    Stored.Clear;
    Stored.BeginChange;
    Stored.AddModel('Added', State);
    Stored.EndChange;
    Check((Stored.NumTagFolders = 0) and Stored.Tags[1].Hidden and not Stored.Tags[2].Hidden and
      (Stored.Tags[1].Folder = 0), 'added to another model');
  finally
    Lines.Free;
    Stored.Free;
  end;

  M.BeginChange;
  M.RemoveTagFolder(1);
  M.EndChange;
  Check((M.NumTagFolders = 2) and (M.TagFolders[1].Name = 'Inner') and
    (M.TagFolders[1].Folder = 0) and (M.Tags[1].Folder = 1) and (OffEdges(M) = 0) and
    (M.Scenes[1].HiddenFolders = nil), 'what was in it stays');
  M.BeginChange;
  M.RemoveTagFolder(1);
  M.EndChange;
  Check((M.NumTagFolders = 1) and (M.Tags[1].Folder = 0), 'and comes out');
  M.Undo;
  M.Undo;
  Check((M.NumTagFolders = 3) and (M.Tags[1].Folder = 2) and (OffEdges(M) = 4), 'Undo');
end;

{ Sections in a group cut only what is in it, together with those around it. }
procedure TestInnerSections;
var
  Inner, Outer, I: Integer;
  Lines, Size: Double;
  Parts: TCutParts;
  Stored: TSketchModel;
  Shown: TShownSections;
  Notes: TShownNotes;
  A, B: TVector3;
  FileName: string;

  function CutLength: Double;
  var
    N, L: Integer;
  begin
    Result := 0;
    Parts := CutAll(M);
    for N := 0 to High(Parts) do
      for L := 0 to High(Parts[N].Lines) do
        Result := Result + Length3(Sub3(Parts[N].Lines[L].B, Parts[N].Lines[L].A));
  end;

begin
  CurrentTest := 'Sections in parts';
  { Two boxes of 1000 x 1000 x 1000, one of them a group that was moved }
  M.Clear;
  Rectangle(0, 0, 1000, 1000, 0);
  Push(0, 1000);
  M.BeginChange;
  M.SelectAll;
  M.MakePart(True, 'Group');
  M.SelectNone;
  M.SelectPlace(0, True);
  M.MoveSelected(Vector3(3000, 0, 0));
  M.EndChange;
  Rectangle(0, 0, 1000, 1000, 0);
  Push(0, 1000);
  Check(M.OpenPart(0), 'opened');
  M.BeginChange;
  Inner := M.AddSection(NewSection(Vector3(3000, 0, 400), Vector3(0, 0, -1)));
  Shown := M.ShownSections;
  M.AddGuide(NewGuide(Vector3(3500, 500, 0), Vector3(3500, 500, 2000), False));
  M.EndChange;
  Check((M.NumSections = 1) and (M.ActiveSection = Inner), 'one in the group');
  CheckNear(4000, CutLength, 0.5, 'only the group is cut');
  Check(M.IsCutAway(Vector3(3500, 500, 900)) and not M.IsCutAway(Vector3(3500, 500, 100)),
    'the upper part is gone');
  M.ClosePart;
  Check((M.NumSections = 0) and (M.ActiveSection = -1), 'none of its own outside');
  CheckNear(4000, CutLength, 0.5, 'but it still cuts');
  Check(not M.IsCutAway(Vector3(500, 500, 900)), 'the other box is whole');
  Size := Shown[0].Size;
  Shown := M.ShownSections;
  Check((Length(Shown) = 1), 'its frame is seen');
  Check(Shown[0].Size > Size + 100, 'which goes around its guides');
  M.BeginChange;
  M.AddGuide(NewGuide(Vector3(0, 0, 0), Vector3(0, 0, 2000), False));
  M.EndChange;
  { A guide does not get cut faces, but the planes cut it too. }
  Notes := M.ShownNotes;
  Check((Length(Notes.Guides) = 2) and (Notes.GuideCuts[0] = nil), 'nothing cuts the one here');
  A := Notes.Guides[1].A;
  B := Notes.Guides[1].B;
  Check(CutLine(Notes.GuideCuts[1], A, B), 'a part of the other one stays');
  CheckNear(400, B.Z, 0.5, 'up to the plane');
  M.Undo;

  { Another one around it, across }
  M.BeginChange;
  Outer := M.AddSection(NewSection(Vector3(0, 250, 0), Vector3(0, 1, 0)));
  M.EndChange;
  Check((M.ActiveSection = Outer) and (Length(M.Cutting) = 2), 'both cut');
  { The other box has 4000. In the group, each plane takes a part of what the other one cuts. }
  Lines := CutLength;
  CheckNear(4000 + (1000 + 2 * 750) + (1000 + 2 * 400), Lines, 0.5, 'each without the other');
  M.ActivateSection(-1);
  CheckNear(4000, CutLength, 0.5, 'the outer one is off');
  M.ActivateSection(Outer);

  FileName := IncludeTrailingPathDelimiter(ParamStr(1)) + 'innersections.ask';
  Stored := TSketchModel.Create;
  try
    M.BeginChange;
    M.AddScene(1, M.TakeScene('Both', DefaultView.Camera));
    M.EndChange;
    M.ActivateSection(-1);
    Check(M.OpenPart(0), 'opened');
    M.ActivateSection(-1);
    M.ClosePart;
    CheckNear(0, CutLength, 0, 'nothing is cut');
    M.ShowScene(1);
    CheckNear(Lines, CutLength, 0.5, 'the scene knows both');
    SaveSketch(M, FileName);
    LoadSketch(Stored, FileName);
    Check(Length(Stored.Cutting) = 2, 'both from a file');
    Check((Stored.NumSections = 1) and (Length(Stored.Parts[0].Content.Sections) = 1),
      'where they were');
    Parts := CutAll(Stored);
    I := Length(CutAll(M));
    Check(Length(Parts) = I, 'and cut the same');
  finally
    Stored.Free;
  end;
  Check(M.OpenPart(0), 'opened');
  M.BeginChange;
  M.SelectNone;
  M.SelectSection(0, True);
  M.EraseSelected;
  M.EndChange;
  M.ClosePart;
  CheckNear(8000, CutLength, 0.5, 'without it the outer one goes on');
end;

{ What files of SketchUp have, and what came for them }
procedure TestStoredLooks;
var
  Stored: TSketchModel;
  Style: TSketchStyle;
  Shadows: TSketchShadows;
  Camera: TSketchCamera;
  Size: TSketchSize;
  Guide: TSketchGuide;
  Tag: TSketchTag;
  Mark: TSketchMark;
  Material: TSketchMaterial;
  Scene: TSketchScene;
  FileName: string;
  I: Integer;

  procedure CheckAll(Model: TSketchModel; const What: string);
  begin
    Check(Model.Style.ByTag and Model.Style.HiddenObjects, What + ': the style');
    Check((Length(Model.Style.Marks) = 1) and (Model.Style.Marks[0].Layout = mlFrame),
      What + ': a photo');
    Check((Length(Model.Style.SkyPicture) = 2) and SameValue(Model.Style.SkyTurn, 30),
      What + ': a picture all around');
    Check((Model.Style.SkyUse = suLight) and SameValue(Model.Style.SkyPower, 0.5) and
      SameValue(Model.Style.LightPower, 3) and Model.Style.SunInSky and
      SameValue(Model.Style.SunAcross, 0.25) and SameValue(Model.Style.SunUp, -0.75),
      What + ': its light');
    CheckNear(-Sin(DegToRad(67.5)), SunDirection(Model.Style, Model.Shadows).Z, 1e-9,
      What + ': the sun in it');
    Check(Model.Shadows.Shades, What + ': the sun');
    Check(Model.Materials[2].Average = $102030, What + ': what a picture counts as');
    Check((Model.Tags[1].Color = $123456) and (Model.UntaggedColor = $665544) and
      (Model.Tags[2].Color <> Model.Tags[3].Color), What + ': the colors of tags');
    Check(Model.Guides[0].Plain and Model.Guides[0].Dotted, What + ': a guide of dots');
    with Model.Sizes[0] do
    begin
      Check(Fixed and SameValue(FixedX, 0.25) and SameValue(FixedY, 0.75) and (Text = 'Plan'),
        What + ': a fixed text');
      Check((Font.Name = 'Verdana') and SameValue(Font.Points, 14) and Font.Bold and
        not Font.Italic, What + ': its font');
      Check(Paint = 1, What + ': its color');
    end;
    Check(not Model.Sizes[1].Fixed and (Model.Sizes[1].Font.Name = '') and
      SameValue(Model.Sizes[1].Font.Height, 120), What + ': one that is as high in space');
    with Model.Scenes[1].View.Camera do
      Check(SameValue(Ratio, 1.5) and SameValue(ShiftX, 0.1) and SameValue(ShiftY, -0.4) and
        SameValue(ShiftScale, 1.25) and not HasFront, What + ': two points');
    with Model.Scenes[2].View.Camera do
      Check(Parallel and HasFront and SameValue(Front, -300) and SameValue(ShiftScale, 0),
        What + ': a front');
  end;

begin
  CurrentTest := 'Stored looks';
  M.Clear;
  M.BeginChange;
  Material := Default(TSketchMaterial);
  Material.Name := 'Red';
  Material.Color := $0000FF;
  Material.Opacity := 1;
  M.AddMaterial(Material);
  Material.Name := 'Wood';
  Material.Image := [1, 2, 3];
  Material.Width := 100;
  Material.Height := 100;
  Material.Recolor := rcShift;
  Material.Average := $102030;
  M.AddMaterial(Material);
  for I := 1 to 3 do
    M.AddTag('Tag ' + IntToStr(I));
  Tag := M.Tags[1];
  Tag.Color := $123456;
  M.ChangeTag(1, Tag);
  M.UntaggedColor := $665544;
  Guide := Default(TSketchGuide);
  Guide.A := Vector3(0, 0, 0);
  Guide.B := Vector3(1000, 0, 0);
  Guide.Plain := True;
  Guide.Dotted := True;
  M.AddGuide(Guide);
  Size := NewFixedLabel(0.25, 0.75, 'Plan');
  Size.Font.Name := 'Verdana';
  Size.Font.Points := 14;
  Size.Font.Bold := True;
  I := M.AddSize(Size);
  M.PaintSize(I, 1);
  Size := NewLabel(Vector3(0, 0, 0), Vector3(100, 0, 100), 'Here');
  Size.Font.Height := 120;
  M.AddSize(Size);
  M.EndChange;
  Style := M.Style;
  Style.ByTag := True;
  Style.HiddenObjects := True;
  Mark := Default(TSketchMark);
  Mark.Name := 'Photo';
  Mark.Layout := mlFrame;
  Mark.Opacity := 1;
  Mark.Scale := 1;
  Mark.Image := TBytes.Create(1);
  Style.Marks := [Mark];
  Style.SkyPicture := TBytes.Create(1, 2);
  Style.SkyTurn := 30;
  Style.SkyUse := suLight;
  Style.SkyPower := 0.5;
  Style.LightPower := 3;
  Style.SunInSky := True;
  Style.SunAcross := 0.25;
  Style.SunUp := -0.75;
  M.Style := Style;
  Shadows := M.Shadows;
  Shadows.Shades := True;
  M.Shadows := Shadows;
  Camera := DefaultView.Camera;
  Camera.Known := True;
  Camera.Eye := Vector3(0, -5000, 1000);
  Camera.Target := Vector3(0, 0, 1000);
  Camera.FieldOfView := 35;
  Camera.Ratio := 1.5;
  Camera.ShiftX := 0.1;
  Camera.ShiftY := -0.4;
  Camera.ShiftScale := 1.25;
  M.BeginChange;
  Scene := M.TakeScene('Two points', Camera);
  M.AddScene(1, Scene);
  Camera.Ratio := 0;
  Camera.ShiftX := 0;
  Camera.ShiftY := 0;
  Camera.ShiftScale := 0;
  Camera.Parallel := True;
  Camera.HasFront := True;
  Camera.Front := -300;
  M.AddScene(2, M.TakeScene('Front', Camera));
  M.EndChange;
  CheckAll(M, 'made');
  { A text of the picture has no place in the model. }
  M.BeginChange;
  M.SelectAll;
  M.MoveSelected(Vector3(500, 0, 0));
  M.EndChange;
  CheckAll(M, 'moved');
  FileName := IncludeTrailingPathDelimiter(ParamStr(1)) + 'looks.ask';
  Stored := TSketchModel.Create;
  try
    SaveSketch(M, FileName);
    LoadSketch(Stored, FileName);
    CheckAll(Stored, 'from a file');
    { Without its material it has the usual color. }
    Stored.BeginChange;
    Stored.RemoveMaterial(1);
    Stored.EndChange;
    Check(Stored.Sizes[0].Paint = 0, 'without its material');
  finally
    Stored.Free;
  end;
end;

{ What is hidden can be seen, and is shown again one by one. }
procedure TestShowing;
var
  Style: TSketchStyle;
  Ray: TRay3;
  Way: Double;
begin
  CurrentTest := 'Showing';
  M.Clear;
  Rectangle(0, 0, 1000, 1000, 0);
  Rectangle(2000, 0, 3000, 1000, 0);
  M.BeginChange;
  M.SelectNone;
  M.SelectFace(0, True);
  M.SelectFace(1, True);
  M.HideSelected;
  M.EndChange;
  Ray.Origin := Vector3(500, 500, 100);
  Ray.Direction := Vector3(0, 0, -1);
  Ray.Ahead := Ray.Direction;
  Check(M.Faces[0].Hidden and M.Faces[1].Hidden and not M.HasSelection, 'both are hidden');
  Check((M.FaceAt(Ray, Way) < 0) and not M.IsSeen(True),
    'and cannot be found');
  Style := M.Style;
  Style.HiddenEdges := True;
  M.Style := Style;
  Check((M.FaceAt(Ray, Way) >= 0) and M.IsSeen(True),
    'but can while they are seen');
  M.BeginChange;
  M.SelectFace(0, True);
  M.ShowSelected;
  M.EndChange;
  Check(not M.Faces[0].Hidden and M.Faces[1].Hidden, 'one is shown again');
end;

{ Where faces are left behind, taken along or shared, as in SketchUp }
procedure TestPushRules;
var
  F: Integer;
  Way: TVector3;
begin
  CurrentTest := 'PushRules';
  { A wall that hangs on nothing gets another end. One that hangs on a face takes it along. }
  M.Clear;
  Rectangle(0, 0, 2000, 1000, 0);
  Line(Vector3(1000, 0, 0), Vector3(1000, 1000, 0));
  Push(Top(1500, 500), 300);
  CheckInt(6, M.NumFaces, 'half of a face leaves no bottom');
  M.Clear;
  Rectangle(0, 0, 2000, 1000, 0);
  Rectangle(400, 300, 1200, 700, 0);
  Push(Top(1700, 500), 300);
  CheckInt(11, M.NumFaces, 'a frame has one, because only its hole hangs on something');
  { The wall between two bodies belongs to both. }
  M.Clear;
  Rectangle(0, 0, 2000, 1000, 0);
  Push(Top(1000, 500), 800);
  Rectangle(2000, 0, 2600, 400, 0);
  Push(FaceAt(Vector3(2300, 200, 0), Vector3(0, 0, 1)), 500);
  CheckInt(12, M.NumFaces, 'a box beside another one');
  F := FaceAt(Vector3(2000, 200, 200), Vector3(1, 0, 0));
  Check(F >= 0, 'the wall between them stays');

  { Which faces go in }
  NewBox;
  Check(M.GoesIn(0) and M.GoesIn(1), 'all of a box do');

  { Where points can go without folding a face }
  M.Clear;
  Rectangle(0, 0, 2000, 1000, 0);
  CheckInt(2, M.WaysOf([0], Way), 'the corner of a rectangle');
  CheckNear(1, Abs(Way.Z), 1e-9, 'stays in its plane');
  Push(Top(1000, 500), 800);
  CheckInt(0, M.WaysOf([0], Way), 'a corner of a box folds in any case');
  M.SelectNone;
  M.SelectFace(Top(1000, 500), True);
  CheckInt(3, M.WaysOf(nil, Way), 'its top goes anywhere');
  M.SelectNone;
  M.SelectEdge(M.EdgeBetween(M.Faces[Top(1000, 500)].Loops[0][0],
    M.Faces[Top(1000, 500)].Loops[0][1]), True);
  CheckInt(2, M.WaysOf(nil, Way), 'an edge of it stays between the sides');
  M.SelectNone;
end;

{ Circles, polygons and arcs stay what they are when one of their points goes. }
procedure TestCurvesGo;
var
  Way: TVector3;
  I, N: Integer;
  P: TVector3;
  Path: TVectors;

  { The point there, or -1 }
  function PointAt(X, Y, Z: Double): Integer;
  begin
    for Result := 0 to M.NumPoints - 1 do
      if Length3(Sub3(M.Points[Result], Vector3(X, Y, Z))) < 0.01 then Exit;
    Result := -1;
  end;

  { The corners of a regular polygon around a point of the ground }
  function Ring(X, Y, Z, Radius: Double; Sides: Integer): TVectors;
  var
    J: Integer;
  begin
    Result := nil;
    SetLength(Result, Sides);
    for J := 0 to Sides - 1 do
      Result[J] := Vector3(X + Radius * Cos(2 * Pi * J / Sides),
        Y + Radius * Sin(2 * Pi * J / Sides), Z);
  end;

  procedure Draw(const Points: TVectors; Closed, Round: Boolean);
  begin
    M.BeginChange;
    if Round then
      M.DrawPath(Points, Closed, True)
    else
      M.DrawPolygon(Points);
    M.EndChange;
  end;

  function NumAt(Z: Double): Integer;
  var
    J: Integer;
  begin
    Result := 0;
    for J := 0 to M.NumPoints - 1 do
      Inc(Result, Ord(Abs(M.Points[J].Z - Z) < 0.01));
  end;

begin
  CurrentTest := 'CurvesGo';
  { One corner of a prism takes its end along, and that only goes along the prism. }
  M.Clear;
  Draw(Ring(500, 500, 0, 400, 6), True, False);
  CheckInt(3, M.WaysOf([0], Way), 'a flat polygon goes anywhere');
  Push(Top(500, 500), 500);
  N := PointAt(900, 500, 500);
  CheckInt(1, M.WaysOf([N], Way), 'the end of a prism goes along it');
  CheckNear(1, Abs(Way.Z), 1e-9, 'up or down');
  M.MovePoint(N, Vector3(0, 0, 200));
  CheckInt(6, NumAt(700), 'all corners go');
  CheckInt(6, NumAt(0), 'but not those of the other end');
  CheckInt(8, M.NumFaces, 'nothing folds');
  M.SelectNone;
  M.SelectFace(FaceAt(Vector3(500 + 400 * Cos(Pi / 6), 700, 300),
    Vector3(Cos(Pi / 6), 0.5, 0)), True);
  CheckInt(3, M.WaysOf(nil, Way), 'its wall goes anywhere');
  M.MoveSelected(Vector3(100, 20, 30));
  CheckInt(6, NumAt(730), 'and takes both ends along');
  CheckInt(6, NumAt(30), 'the lower one, too');
  M.RotateSelected(Vector3(600, 520, 0), Vector3(0, 0, 1), Pi / 2);
  Check(PointAt(600, 920, 730) >= 0, 'all of it turns');
  CheckInt(8, M.NumFaces, 'and stays a prism');

  { The end of a cone does not go along one line. }
  M.Clear;
  Draw(Ring(500, 500, 0, 400, 6), True, False);
  Push(Top(500, 500), 500);
  M.SelectNone;
  M.SelectFace(Top(500, 500), True);
  M.ScaleSelected(Vector3(500, 500, 500), Vector3(1.5, 1.5, 1));
  CheckInt(3, M.WaysOf(nil, Way), 'the end of a cone goes anywhere');

  { What stands on a face goes in that face. }
  NewBox;
  P := M.Points[M.Faces[Top(100, 100)].Loops[0][0]];
  M.SelectNone;
  Draw(Ring(500, 500, P.Z, 100, 12), True, True);
  Push(Top(500, 500), 300);
  N := M.NumFaces;
  CheckInt(2, M.WaysOf([PointAt(600, 500, P.Z)], Way), 'the lower end stays on the face');
  CheckNear(1, Abs(Way.Z), 1e-9, 'in its plane');
  M.MovePoint(PointAt(600, 500, P.Z), Vector3(50, 0, 0));
  CheckInt(N, M.NumFaces, 'a cylinder that leans has flat sides');
  Check(PointAt(450, 500, P.Z) >= 0, 'the other side of the circle went, too');

  { An arc turns and stretches around the end that stays. }
  M.Clear;
  Line(Vector3(1000, 600, 0), Vector3(0, 600, 0));
  Line(Vector3(0, 600, 0), Vector3(0, 0, 0));
  Line(Vector3(0, 0, 0), Vector3(1000, 0, 0));
  Path := nil;
  SetLength(Path, 13);
  for I := 0 to 12 do
    Path[I] := Vector3(1000 + 300 * Sin(Pi * I / 12), 300 - 300 * Cos(Pi * I / 12), 0);
  Draw(Path, False, True);
  CheckInt(1, M.NumFaces, 'a plate with a round end');
  M.SelectEdge(M.EdgeBetween(PointAt(0, 0, 0), PointAt(1000, 0, 0)), True);
  M.MoveSelected(Vector3(0, -100, 0));
  Check(PointAt(1350, 250, 0) >= 0, 'it stays half a circle');
  Check(PointAt(1000, 600, 0) >= 0, 'and its other end stays there');
  CheckInt(1, M.NumFaces, 'in one plane');
  M.SelectNone;
  M.MovePoint(PointAt(1350, 250, 0), Vector3(70, 0, 0));
  Check((PointAt(1070, 600, 0) >= 0) and (PointAt(1070, -100, 0) >= 0),
    'a point between the ends takes all of it along');
  CheckInt(1, M.NumFaces, 'with the lines there');
  { Half a turn }
  M.Clear;
  Draw(Path, False, True);
  M.MovePoint(PointAt(1000, 0, 0), Vector3(0, 1200, 0));
  Check(PointAt(700, 900, 0) >= 0, 'an arc can turn over');
  { Up from its plane }
  M.Clear;
  Draw(Path, False, True);
  M.MovePoint(PointAt(1000, 0, 0), Vector3(0, 600, 600));
  Check(PointAt(1300, 600, 300) >= 0, 'or stand up');
  M.SelectNone;
end;

{ What moved cuts what it lies in now. }
procedure TestSettle;

  procedure MoveAll(const Way: TVector3);
  begin
    M.BeginChange;
    M.MoveSelected(Way);
    M.Settle;
    M.EndChange;
    M.SelectNone;
  end;

var
  I: Integer;
begin
  CurrentTest := 'Settle';
  M.Clear;
  Rectangle(0, 0, 2000, 1000, 0);
  Line(Vector3(2400, 200, 0), Vector3(2400, 1400, 0));
  M.SelectEdge(M.NumEdges - 1, True);
  MoveAll(Vector3(-1000, 0, 0));
  CheckCounts(7, 7, 1, 'a line across an outline is cut there');
  M.Undo;
  CheckCounts(6, 5, 1, 'and is whole again');

  M.Clear;
  Rectangle(0, 0, 2000, 1000, 0);
  Rectangle(2500, 200, 3500, 800, 0);
  M.SelectFace(Top(3000, 500), True);
  MoveAll(Vector3(-1000, 0, 0));
  CheckInt(3, M.NumFaces, 'two faces that overlap become three');
  CheckNear(2300000, OutlineArea(M.Faces[Top(200, 500)]) + OutlineArea(M.Faces[Top(1700, 500)]) +
    OutlineArea(M.Faces[Top(2200, 500)]), 1, 'which cover the same');

  { Hidden faces stay hidden when something new is drawn into them. }
  M.Clear;
  Rectangle(0, 0, 2000, 1000, 0);
  M.BeginChange;
  M.SelectFace(0, True);
  M.HideSelected;
  M.EndChange;
  Line(Vector3(1000, 0, 0), Vector3(1000, 1000, 0));
  CheckInt(2, M.NumFaces, 'two halves');
  for I := 0 to M.NumFaces - 1 do
    if not M.Faces[I].Dead then
      Check(M.Faces[I].Hidden, 'both hidden');
end;

{ A polygon is one curve, too, but its corners are seen. }
procedure TestPolygon;
var
  I, Soft, First: Integer;
  Points: array[0..5] of TVector3;
begin
  CurrentTest := 'Polygon';
  M.Clear;
  for I := 0 to 5 do
    Points[I] := Vector3(400 * Cos(I * Pi / 3), 400 * Sin(I * Pi / 3), 0);
  M.BeginChange;
  M.DrawPolygon(Points);
  M.EndChange;
  M.SelectNone;
  M.SelectEdge(2, True);
  for I := 0 to M.NumEdges - 1 do
    Check(M.Edges[I].Selected, 'its edges are selected together');
  M.SelectNone;
  Push(Top(0, 0), 500);
  Soft := 0;
  for I := 0 to M.NumEdges - 1 do
    if not M.Edges[I].Dead and M.Edges[I].Soft then Inc(Soft);
  CheckInt(0, Soft, 'the sides have sharp edges');
  First := M.Faces[Top(0, 0)].Loops[0][0];
  I := M.Faces[Top(0, 0)].Loops[0][1];
  Check(M.Edges[M.EdgeBetween(First, I)].Curve < 0, 'the other end is a polygon as well');
  SaveSketch(M, ParamStr(1) + '/polygon.ask');
  LoadSketch(M, ParamStr(1) + '/polygon.ask');
  Check(M.Edges[M.EdgeBetween(First, I)].Curve < 0, 'also from a file');
end;

{ Pictures that go around a round face, and that go on where they were taken from }
procedure TestRoundPaint;
var
  Brick: TSketchMaterial;
  Sample: TTextureSample;
  Map: TTextureMap;
  Wall, I, J, Side: Integer;
  Low, High_, Least, Arc: Double;
  Q: TVector3;
  Around: TIndexes;
  Ray: TRay3;
  FileName: string;
  Stored: TSketchModel;

  function SpotOf(Face: Integer; const P: TVector3; Back: Boolean = False): TVector3;
  begin
    Check(M.TextureOf(Face, Back, Map), 'it has a picture');
    Result.Z := Map[8] * P.X + Map[9] * P.Y + Map[10] * P.Z + Map[11];
    Result.X := (Map[0] * P.X + Map[1] * P.Y + Map[2] * P.Z + Map[3]) / Result.Z;
    Result.Y := (Map[4] * P.X + Map[5] * P.Y + Map[6] * P.Z + Map[7]) / Result.Z;
  end;

  { At how many edges between two faces of the list the picture does not go on }
  function CountSeams(const Faces: TIndexes): Integer;
  var
    E, F, G: Integer;
    Beside, Inside: TIndexes;
    P: TVector3;
  begin
    Result := 0;
    for E := 0 to M.NumEdges - 1 do
    begin
      Beside := M.FacesAt(E);
      Inside := nil;
      for F := 0 to High(Beside) do
        for G in Faces do
          if G = Beside[F] then Inside := Inside + [G];
      if Length(Inside) <> 2 then Continue;
      P := M.Points[M.Edges[E].A];
      if Length3(Sub3(SpotOf(Inside[0], P), SpotOf(Inside[1], P))) > 1e-6 then Inc(Result);
    end;
  end;

  procedure Take(const P, Way: TVector3);
  begin
    Ray.Direction := Normalize3(Way);
    Ray.Origin := Sub3(P, Scale3(Ray.Direction, 1e5));
    Check(M.MaterialAt(Ray, Sample) = 1, 'the material there');
  end;

begin
  CurrentTest := 'Painting round faces';
  M.Clear;
  Circle(1000, 0, 100, 500);
  Push(0, 800);
  Brick := Default(TSketchMaterial);
  Brick.Name := 'Brick';
  Brick.Width := 400;
  Brick.Height := 200;
  Brick.Image := TBytes.Create(1);
  M.BeginChange;
  M.AddMaterial(Brick);
  Wall := FaceAt(Vector3(500, 10, 400), Vector3(1, 0, 0));
  Around := M.SurfaceOf(Wall);
  M.PaintFaces(Around, 1, False);
  M.EndChange;
  Check(Length(Around) = 24, 'the wall');
  Arc := 2 * Pi * 500 / 24;
  Low := 1e9;
  High_ := -1e9;
  for I in Around do
  begin
    Least := 1e9;
    for J := 0 to 3 do
    begin
      Q := SpotOf(I, M.Points[M.Faces[I].Loops[0][J]]);
      CheckNear((M.Points[M.Faces[I].Loops[0][J]].Z - 100) / 200, Q.Y, 1e-9, 'up from below');
      CheckNear(Round(Q.X * 400 / Arc), Q.X * 400 / Arc, 1e-3, 'along the arc');
      Low := Min(Low, Q.X);
      High_ := Max(High_, Q.X);
      Least := Min(Least, Q.X);
    end;
    { Seen from outside with up at the top, it goes to the right. }
    Q := Cross3(Vector3(0, 0, 1), M.Faces[I].Normal);
    Check(SpotOf(I, Add3(M.Points[M.Faces[I].Loops[0][0]], Q)).X >
      SpotOf(I, M.Points[M.Faces[I].Loops[0][0]]).X, 'not mirrored');
  end;
  CheckNear(0, Low, 1e-9, 'it begins where the circle does');
  CheckNear(2 * Pi * 500 / 400, High_, 1e-4, 'and goes once around');
  Check(CountSeams(Around) = 1, 'with one seam');

  { What is like a face and connected with it }
  I := Top(1000, 0);
  Check(Length(M.FacesLike(Wall, False, False)) = 24, 'the wall alone');
  Check(Length(M.FacesLike(I, False, False)) = 1, 'the top alone');
  Check(Length(M.FacesLike(I, False, True)) = 2, 'and with the bottom');

  { Without a map of its own nothing is taken but the material. }
  M.BeginChange;
  M.PaintFace(I, 1, False);
  M.EndChange;
  Take(Vector3(1000, 0, 0), Vector3(0, 0, -1));
  Check((Sample.Map = nil) and not Sample.Projected, 'a plain one');

  { A box whose top has a picture that was turned and moved }
  M.Clear;
  Rectangle(0, 0, 2000, 1000, 0);
  Push(0, 500);
  Rectangle(3000, 0, 4000, 1000, 0);
  M.BeginChange;
  M.AddMaterial(Brick);
  M.PaintFace(Top(100, 100), 1, False);
  M.PlaceTexture(Top(100, 100), False, TTextureMap.Create(Cos(0.3) / 400, Sin(0.3) / 400, 0, 0.7,
    -Sin(0.3) / 200, Cos(0.3) / 200, 0, 0.2, 0, 0, 0, 1));
  Take(Vector3(100, 100, 0), Vector3(0, 0, -1));
  Check((Sample.Map <> nil) and not Sample.Projected, 'taken as it was placed');
  Side := FaceAt(Vector3(0, 300, 200), Vector3(1, 0, 0));
  M.PaintFaces([Side], 1, False, Sample);
  Q := SpotOf(Top(100, 100), Vector3(-300, 300, 500));
  CheckNear(0, Length3(Sub3(Q, SpotOf(Side, Vector3(0, 300, 200)))), 1e-9, 'folded down');
  { Not beside it: the same numbers in a plane as there }
  I := Top(3500, 500);
  M.PaintFaces([I], 1, False, Sample);
  CheckNear(0, Length3(Sub3(SpotOf(Top(100, 100), Vector3(3100, 200, 500)),
    SpotOf(I, Vector3(3100, 200, 0)))), 1e-9, 'level and far away');
  J := FaceAt(Vector3(2000, 300, 200), Vector3(-1, 0, 0));
  Sample.Outline[0] := Vector3(9, 9, 500);
  Sample.Outline[1] := Vector3(8, 9, 500);
  Sample.Outline[2] := Vector3(8, 8, 500);
  Sample.Outline[3] := Vector3(9, 8, 500);
  M.PaintFaces([J], 1, False, Sample);
  CheckNear(0, Length3(Sub3(SpotOf(Top(100, 100), Vector3(300, 200, 500)),
    SpotOf(J, Vector3(2000, 300, 200)))), 1e-9, 'upright and far away');

  { A projected one goes through everything. }
  M.ProjectTexture(Top(100, 100), False, True);
  Take(Vector3(100, 100, 0), Vector3(0, 0, -1));
  Check(Sample.Projected, 'projected');
  M.PaintFaces([Side, J], 1, False, Sample);
  M.EndChange;
  Check(M.IsProjected(Side, False) and M.IsProjected(J, False), 'these are, too');
  CheckNear(0, Length3(Sub3(SpotOf(Top(100, 100), Vector3(0, 300, 200)),
    SpotOf(Side, Vector3(0, 300, 200)))), 1e-9, 'the same place in space');
  FileName := GetTempDir + 'round-paint.ask';
  SaveSketch(M, FileName);
  Stored := TSketchModel.Create;
  LoadSketch(Stored, FileName);
  Check(Stored.IsProjected(Side, False) and not Stored.IsProjected(I, False), 'and stored');
  Stored.Free;
  DeleteFile(FileName);
  M.BeginChange;
  M.SelectNone;
  M.SelectFace(Side, True);
  M.ReverseSelected;
  Check(M.IsProjected(Side, True) and not M.IsProjected(Side, False), 'turned over');
  M.ProjectTexture(Side, True, False);
  Check(not M.IsProjected(Side, True), 'no more');
  M.EndChange;

  { A cone: one face begins, and the others are unfolded from it. }
  M.Clear;
  Circle(0, 0, 0, 500);
  Push(0, 800);
  M.BeginChange;
  M.AddMaterial(Brick);
  M.SelectNone;
  M.SelectFace(Top(0, 0), True);
  M.ScaleSelected(Vector3(0, 0, 0), Vector3(0.5, 0.5, 1));
  Wall := FaceAt(Vector3(0, 10, 400), Vector3(1, 0, 0));
  Around := M.SurfaceOf(Wall);
  Check(Length(Around) = 24, 'the side of the cone');
  M.PaintFaces(Around, 1, False);
  Check(M.Faces[Wall].Paint.FrontMap = nil, 'each face as if it were alone');
  Sample := Default(TTextureSample);
  Sample.Map := TTextureMap.Create(1 / 400, 0, 0, 0.5, 0, 1 / 200, 0, 0.5, 0, 0, 0, 1);
  Sample.Normal := Vector3(0, 0, 1);
  Sample.Outline := TVectors.Create(Vector3(9000, 0, 0), Vector3(9100, 0, 0),
    Vector3(9000, 100, 0));
  M.PaintFaces(Around, 1, False, Sample, Wall);
  M.EndChange;
  Check(CountSeams(Around) = 1, 'unfolded with one seam');

end;

{ A dimension is there as a whole or not at all. }
procedure TestCutSizes;
var
  Size: TSketchSize;

  procedure CheckShown(Count: Integer; const What: string);
  begin
    Check(Length(M.ShownNotes.Sizes) = Count, What);
  end;

begin
  CurrentTest := 'Sections and dimensions';
  NewBox;
  M.BeginChange;
  Size := Default(TSketchSize);
  Size.B := Vector3(2000, 0, 0);
  Size.Way := Vector3(0, -300, 0);
  M.AddSize(Size);
  M.EndChange;
  CheckShown(1, 'no section');
  M.BeginChange;
  M.AddSection(NewSection(Vector3(1000, 0, 0), Vector3(-1, 0, 0)));
  M.EndChange;
  CheckShown(0, 'one end is cut away');
  M.BeginChange;
  M.ChangeSection(0, NewSection(Vector3(1000, -100, 0), Vector3(0, 1, 0)));
  M.EndChange;
  M.ActivateSection(0);
  CheckShown(1, 'its line may be on the other side');
  M.BeginChange;
  M.ChangeSection(0, NewSection(Vector3(2000, 0, 0), Vector3(-1, 0, 0)));
  M.EndChange;
  M.ActivateSection(0);
  CheckShown(1, 'ends on the plane are there');
  M.BeginChange;
  M.EraseSize(0);
  M.AddSize(NewLabel(Vector3(500, 0, 500), Vector3(1500, 0, 300), 'Here'));
  M.ChangeSection(0, NewSection(Vector3(1000, 0, 0), Vector3(-1, 0, 0)));
  M.EndChange;
  M.ActivateSection(0);
  CheckShown(1, 'its text may be on the other side');
  M.BeginChange;
  M.ChangeSection(0, NewSection(Vector3(1000, 0, 0), Vector3(1, 0, 0)));
  M.EndChange;
  CheckShown(0, 'but not its point');
end;

{ Copies that are put in again, also into another model }
procedure TestClips;
var
  Clip, Again: TSketchClip;
  Paint: TSketchMaterial;
  Other: TSketchModel;
  Tag, I, N: Integer;
  Parts, Materials, Tags: Integer;
begin
  CurrentTest := 'Copy and paste';
  NewBox;
  M.BeginChange;
  M.AddMaterial(Default(TSketchMaterial));
  Paint := Default(TSketchMaterial);
  Paint.Name := 'Red';
  Paint.Color := 255;
  Paint.Image := TBytes.Create(1, 2, 3);
  Paint.Width := 100;
  Paint.Height := 100;
  Paint.Opacity := 1;
  M.AddMaterial(Paint);
  M.PaintFace(Top(100, 100), 2, False);
  Tag := M.AddTag('Unused');
  Tag := M.AddTag('Boxes');
  M.SelectAll;
  M.MakePart(False, 'Box');
  M.TagSelected(Tag);
  M.EndChange;
  Clip := M.TakeSelected;
  Check(Clip.Filled and (Length(Clip.Content.Places) = 1), 'a component');
  M.SelectNone;
  Again := M.TakeSelected;
  Check(not Again.Filled, 'nothing');

  M.BeginChange;
  Check(M.AdoptClip(Clip), 'into the same model');
  M.PutClip(Clip, Vector3(5000, 0, 0));
  M.EndChange;
  Check((M.NumPlaces = 2) and (M.NumParts = 1) and (M.NumMaterials = 2), 'the same component');
  Check(M.Places[1].Selected and not M.Places[0].Selected, 'which is selected');
  CheckNear(7000, M.Box.Max.X, 0.01, 'at the other place');

  { The component has changed meanwhile, and the new one looks like the others. }
  Check(M.OpenPart(0), 'opened');
  Push(Top(100, 100), 300);
  M.BeginChange;
  Check(not M.AdoptClip(Clip), 'not into itself');
  M.CancelChange;
  M.ClosePart;
  M.BeginChange;
  Check(M.AdoptClip(Clip), 'after a change');
  M.PutClip(Clip, Vector3(0, 5000, 0));
  M.EndChange;
  Check((M.NumPlaces = 3) and (M.NumParts = 1), 'still the same');
  CheckNear(800, M.Box.Max.Z, 0.01, 'higher');

  Other := TSketchModel.Create;
  Other.BeginChange;
  Check(Other.AdoptClip(Clip), 'into another model');
  Other.PutClip(Clip, Vector3(0, 0, 0));
  Other.EndChange;
  Check((Other.NumParts = 1) and (Other.NumMaterials = 1) and (Other.NumTags = 1),
    'only with what it needs');
  Check(Other.Materials[1].Name = 'Red', 'the material');
  Check((Other.Places[0].Tag = 1) and (Other.Tags[1].Name = 'Boxes'), 'the tag');
  N := 0;
  for I := 0 to High(Other.Parts[0].Content.Faces) do
    if Other.Parts[0].Content.Faces[I].Paint.Front = 1 then Inc(N);
  Check(N = 1, 'one face is painted');
  Other.BeginChange;
  Check(Other.AdoptClip(Clip), 'once more');
  Other.PutClip(Clip, Vector3(0, 3000, 0));
  Other.EndChange;
  Check((Other.NumParts = 1) and (Other.NumPlaces = 2) and (Other.NumMaterials = 1),
    'and it is the same one again');
  { Another component with this name }
  Other.Clear;
  Other.BeginChange;
  Other.DrawPath([Vector3(0, 0, 0), Vector3(100, 0, 0), Vector3(0, 100, 0)], True, False);
  Other.SelectAll;
  Other.MakePart(False, 'Box');
  Check(Other.AdoptClip(Clip), 'beside another one');
  Other.PutClip(Clip, Vector3(0, 3000, 0));
  Other.EndChange;
  Check((Other.NumParts = 2) and (Other.Parts[1].Name = 'Box #1'), 'with a name of its own');
  Other.Free;

  { Loose things: a face takes its edges with it, and joins what is there. }
  NewBox;
  M.SelectNone;
  M.SelectFace(Top(100, 100), True);
  Clip := M.TakeSelected;
  Check((Length(Clip.Content.Edges) = 4) and (Length(Clip.Content.Points) = 4), 'a face');
  CheckNear(0, Length3(Sub3(Clip.Spot, Vector3(0, 0, 500))), 1e-6, 'by its corner');
  M.BeginChange;
  Check(M.AdoptClip(Clip), 'loose');
  M.PutClip(Clip, Vector3(2000, 0, 0));
  M.EndChange;
  CheckCounts(10, 15, 7, 'beside the box');

  CurrentTest := 'Purge';
  M.BeginChange;
  M.AddMaterial(Paint);
  Paint.Name := 'Blue';
  M.AddMaterial(Paint);
  M.PaintFace(Top(100, 100), 2, False);
  M.AddTag('A');
  M.AddTag('B');
  M.SelectNone;
  M.SelectFace(Top(100, 100), True);
  M.TagSelected(2);
  M.SelectAll;
  M.MakePart(False, 'One');
  M.ExplodeSelected;
  M.EndChange;
  M.BeginChange;
  M.Purge(Parts, Materials, Tags);
  M.EndChange;
  Check((Parts = 1) and (Materials = 1) and (Tags = 1), 'three things less');
  Check((M.NumParts = 0) and (M.Materials[1].Name = 'Blue') and (M.Tags[1].Name = 'B'),
    'the others are left');
  Check((M.Faces[Top(100, 100)].Paint.Front = 1) and (M.Faces[Top(100, 100)].Paint.Tag = 1),
    'with new numbers');
end;

{ What is locked stays as it is. }
procedure TestLocks;
var
  Stored: TSketchModel;
  FileName: string;
begin
  CurrentTest := 'Locks';
  NewBox;
  M.BeginChange;
  M.SelectAll;
  M.MakePart(True, 'Group');
  M.LockSelected(True);
  M.MoveSelected(Vector3(100, 0, 0));
  M.EraseSelected;
  M.ExplodeSelected;
  M.EndChange;
  Check((M.NumPlaces = 1) and M.Places[0].Locked, 'it is there');
  CheckNear(0, M.Box.Min.X, 1e-6, 'where it was');
  FileName := GetTempDir + 'locks.ask';
  SaveSketch(M, FileName);
  Stored := TSketchModel.Create;
  LoadSketch(Stored, FileName);
  Check(Stored.Places[0].Locked, 'stored');
  Stored.Free;
  DeleteFile(FileName);
  Rectangle(5000, 0, 6000, 1000, 0);
  M.SelectNone;
  M.SelectPlace(0, True);
  M.InvertSelection;
  Check(not M.Places[0].Selected and M.Faces[0].Selected and M.Edges[0].Selected,
    'the others are selected');
  M.InvertSelection;
  Check(M.Places[0].Selected and not M.Faces[0].Selected, 'and back');
  M.BeginChange;
  M.LockSelected(False);
  M.MoveSelected(Vector3(100, 0, 0));
  M.EndChange;
  CheckNear(100, M.Box.Min.X, 1e-6, 'now it goes');
end;

{ Turned over at a plane }
procedure TestMirror;
var
  Way: TVector3;
  I: Integer;
begin
  CurrentTest := 'Mirror';
  for I := 0 to 2 do
  begin
    { Not the same on both sides }
    NewBox;
    Rectangle(0, 0, 500, 500, 500);
    Push(Top(100, 100), 200);
    CheckNear(1.05e9, M.Volume, 1, 'a box with a step');
    Way := Vector3(Ord(I = 0), Ord(I = 1), Ord(I = 2));
    M.SelectAll;
    M.BeginChange;
    M.MirrorSelected(Vector3(1000, 500, 350), Way, False);
    M.EndChange;
    CheckCounts(14, 21, 9, 'the same things');
    CheckNear(1.05e9, M.Volume, 1, 'which look outside');
    CheckClosed('mirrored');
    M.Undo;
    M.BeginChange;
    M.MirrorSelected(Vector3(1000 + 5000 * Way.X, 500 + 5000 * Way.Y, 5000 * Way.Z), Way, True);
    M.EndChange;
    CheckCounts(28, 42, 18, 'a copy');
    CheckNear(2.1e9, M.Volume, 1, 'as large');
  end;
end;

{ Edges where faces go through each other }
procedure TestMeeting;
begin
  CurrentTest := 'Intersecting faces';
  { A post that stands through a sheet, both loose }
  M.Clear;
  Rectangle(0, 0, 2000, 2000, 0);
  M.BeginChange;
  M.SelectAll;
  M.MakePart(True, 'Sheet');
  M.EndChange;
  Rectangle(500, 500, 1000, 1000, -300);
  Push(0, 600);
  M.BeginChange;
  M.SelectNone;
  M.SelectPlace(0, True);
  M.ExplodeSelected;
  M.EndChange;
  CheckCounts(12, 16, 7, 'they only go through each other');
  M.SelectNone;
  M.SelectFace(FaceAt(Vector3(100, 100, 0), Vector3(0, 0, 1)), True);
  M.BeginChange;
  Check(MeetSelected(M, mrSelection) = 0, 'one face alone');
  M.CancelChange;
  M.SelectNone;
  M.SelectFace(FaceAt(Vector3(100, 100, 0), Vector3(0, 0, 1)), True);
  M.BeginChange;
  Check(MeetSelected(M, mrModel) > 0, 'with everything');
  M.EndChange;
  { Four corners and edges on the sheet, and each side of the post in two }
  CheckCounts(16, 24, 12, 'cut');
  CheckNear(3750000, M.FaceArea(FaceAt(Vector3(100, 100, 0), Vector3(0, 0, 1))), 1, 'a hole');

  { A group cuts what is loose, and stays as it is. }
  M.Clear;
  Rectangle(500, 500, 1000, 1000, -300);
  Push(0, 600);
  M.BeginChange;
  M.SelectAll;
  M.MakePart(True, 'Post');
  M.EndChange;
  Rectangle(0, 0, 2000, 2000, 0);
  M.SelectNone;
  M.SelectPlace(0, True);
  M.BeginChange;
  Check(MeetSelected(M, mrContext) = 4, 'four edges');
  M.EndChange;
  CheckCounts(8, 8, 2, 'the sheet is cut');
  Check(M.NumPlaces = 1, 'the group is there');
  { It only stands on it. }
  M.Undo;
  M.SelectNone;
  M.SelectPlace(0, True);
  M.BeginChange;
  M.MoveSelected(Vector3(0, 0, 300));
  Check(MeetSelected(M, mrModel) = 4, 'around its foot');
  M.EndChange;
  CheckCounts(8, 8, 2, 'also cut');
end;

{ The numbers are those of SketchUp 2027 for the same post, 2 by 1 by 5. }
procedure TestAlong;
const
  Bent: array[0..3] of TVector3 = ((X: 0; Y: 0; Z: 0), (X: 100; Y: 0; Z: 0),
    (X: 100; Y: 60; Z: 0), (X: 160; Y: 60; Z: 40));
var
  Box: TBox3;
  Style: TAlongStyle;
  Path: TSketchPath;

  function PathOf(const Points: array of TVector3; Curve: Integer = 0): TSketchPath;
  var
    I: Integer;
  begin
    Result := Default(TSketchPath);
    SetLength(Result.Points, Length(Points));
    SetLength(Result.Curves, High(Points));
    for I := 0 to High(Points) do Result.Points[I] := Points[I];
    for I := 0 to High(Result.Curves) do Result.Curves[I] := Curve;
  end;

  { Expected has the place and the X axis of each copy, one after the other. }
  procedure CheckPlaces(const Place: TPlace3; const Expected: array of Double;
    const What: string);
  var
    List: TPlaceList;
    I: Integer;
    P, X: TVector3;
  begin
    List := PlacesAlong(Path, Place, Box, Style);
    CheckInt(Length(Expected) div 6, Length(List), What);
    if Length(List) <> Length(Expected) div 6 then Exit;
    for I := 0 to High(List) do
    begin
      P := Vector3(Expected[I * 6], Expected[I * 6 + 1], Expected[I * 6 + 2]);
      X := Vector3(Expected[I * 6 + 3], Expected[I * 6 + 4], Expected[I * 6 + 5]);
      Check((Length3(Sub3(List[I].Origin, P)) < 0.002) and
        (Length3(Sub3(List[I].X, X)) < 0.002),
        Format('%s, %d: %.3f %.3f %.3f, X %.3f %.3f %.3f', [What, I, List[I].Origin.X,
        List[I].Origin.Y, List[I].Origin.Z, List[I].X.X, List[I].X.Y, List[I].X.Z]));
    end;
  end;

  function At(X, Y, Z: Double; Turned: Double = 0): TPlace3;
  begin
    Result := NoPlace3;
    Result.X := Vector3(Cos(DegToRad(Turned)), Sin(DegToRad(Turned)), 0);
    Result.Y := Vector3(-Result.X.Y, Result.X.X, 0);
    Result.Origin := Vector3(X, Y, Z);
  end;

  procedure CheckLine(Expected, Step: Double; Count: Integer; const What: string);
  var
    List: TPlaceList;
  begin
    List := PlacesAlong(Path, NoPlace3, Box, Style);
    CheckInt(Count, Length(List), What + ' count');
    if Length(List) < 2 then Exit;
    CheckNear(Step, List[1].Origin.X, 0.001, What + ' step');
    CheckNear(Expected, List[High(List)].Origin.X, 0.001, What + ' end');
  end;

var
  I, Post, Copies: Integer;
  Arc: array[0..6] of TVector3;
  Edges: TIndexes;
  Found: TSketchPath;
  Way: TEdgeWay;
  Other: TAlongStyle;
  FileName, Text: string;
begin
  CurrentTest := 'along';
  Box.Clear;
  Box.Include(Vector3(0, 0, 0));
  Box.Include(Vector3(2, 1, 5));

  { How many there are on a line of 100 }
  Path := PathOf([Bent[0], Bent[1]]);
  Style := DefaultAlong;
  Style.Gap := 12;
  CheckLine(98, 14, 8, 'gap');
  Style.Gap := 9.6;
  CheckLine(98, 12.25, 9, 'smaller gap');
  Style.Gap := 30;
  CheckLine(98, 32.6667, 4, 'large gap');
  Style.Exact := True;
  CheckLine(96, 32, 4, 'exact gap');
  Style.Gap := 120;
  CheckLine(0, 0, 1, 'gap for one');
  Style.Spacing := asDistance;
  Style.Distance := 11;
  CheckLine(99, 11, 10, 'exact distance');
  Style.Exact := False;
  CheckLine(100, 11.1111, 10, 'distance');
  Style.Distance := 120;
  CheckLine(100, 100, 2, 'long distance');
  Style.Spacing := asCount;
  Style.Count := 8;
  CheckLine(100, 14.2857, 8, 'number');
  Style.Count := 1;
  Check(PlacesAlong(Path, NoPlace3, Box, Style) = nil, 'one is no copy');
  Style.Count := MaxAlong + 1;
  Check(PlacesAlong(Path, NoPlace3, Box, Style) = nil, 'too many');

  { From the end that is nearer, with the same margin at the other one }
  Style.Count := 3;
  CheckPlaces(At(5, 3, 2), [5, 3, 2, 1, 0, 0, 50, 3, 2, 1, 0, 0, 95, 3, 2, 1, 0, 0], 'margin');
  CheckPlaces(At(60, 3, 2), [60, 3, 2, 1, 0, 0, 50, 3, 2, 1, 0, 0, 40, 3, 2, 1, 0, 0],
    'other end');
  CheckPlaces(At(-10, 0, 0), [-10, 0, 0, 1, 0, 0, 50, 0, 0, 1, 0, 0, 110, 0, 0, 1, 0, 0],
    'before the beginning');
  Style.Spacing := asGap;
  Style.Gap := 12;
  CheckLine(98, 14, 8, 'straight');
  Path := PathOf([Bent[0], Bent[1]]);
  Check(Length(PlacesAlong(Path, At(0, 0, 0, 30), Box, Style)) = 7, 'turned: wider');
  CheckNear(98.768, PlacesAlong(Path, At(0, 0, 0, 30), Box, Style)[6].Origin.X, 0.001,
    'turned: the last one');

  { Around corners and up a slope }
  Path := PathOf(Bent);
  Style := DefaultAlong;
  Style.Spacing := asCount;
  Style.Count := 6;
  CheckPlaces(NoPlace3, [0, 0, 0, 1, 0, 0, 46.422, 0, 0, 1, 0, 0, 92.844, 0, 0, 1, 0, 0,
    100, 39.267, 0, 0, 1, 0, 121.374, 60, 14.25, 1, 0, 0, 160, 60, 40, 1, 0, 0], 'whole path');
  Style.Leans := True;
  Style.Count := 4;
  CheckPlaces(At(10, 3, 2), [10, 3, 2, 1, 0, 0, 80.704, 3, 2, 1, 0, 0, 97, 51.407, 2, 0, 1, 0,
    150.57, 63, 36.117, 0.832, 0, 0.555], 'leaning');
  Style.Leans := False;
  CheckPlaces(At(98, 50, 0), [98, 50, 0, 1, 0, 0, 98, 27.37, 0, 1, 0, 0, 98, 4.741, 0, 1, 0, 0,
    82.111, 2, 0, 0, -1, 0], 'from the middle');
  Style.Placing := apParts;
  Style.Count := 2;
  CheckPlaces(At(10, 3, 2), [10, 3, 2, 1, 0, 0, 90, 3, 2, 1, 0, 0, 97, 10, 2, 0, 1, 0,
    97, 50, 2, 0, 1, 0, 108.321, 63, 7.547, 1, 0, 0, 151.679, 63, 36.453, 1, 0, 0], 'parts');
  Style.Relative := True;
  CheckPlaces(At(10, 3, 2), [10, 3, 2, 1, 0, 0, 90, 3, 2, 1, 0, 0, 97, 6, 2, 0, 1, 0,
    97, 54, 2, 0, 1, 0, 106, 63, 6, 1, 0, 0, 154, 63, 38, 1, 0, 0], 'relative margins');
  Style.Relative := False;
  CheckPlaces(At(40, 0, 0), [40, 0, 0, 1, 0, 0, 60, 0, 0, 1, 0, 0], 'no room for margins');
  Style.Placing := apCorners;
  CheckPlaces(At(10, 3, 2), [10, 3, 2, 1, 0, 0, 97, 10, 2, 0, 1, 0, 108.321, 63, 7.547, 1, 0, 0,
    168.321, 63, 47.547, 1, 0, 0], 'corners');
  Style.Smooth := True;
  Style.Leans := True;
  CheckPlaces(At(10, 3, 2), [10, 3, 2, 1, 0, 0, 97, 10, 2, 0.7071, 0.7071, 0,
    107.211, 63, 7.211, 0.532, 0.64, 0.555, 167.211, 63, 47.211, 0.832, 0, 0.555],
    'smooth corners');
  { Beginning uphill }
  Path := PathOf([Vector3(0, 0, 0), Vector3(30, 0, 40), Vector3(60, 0, 40)]);
  Style.Smooth := False;
  CheckPlaces(At(5, 3, 2), [5, 3, 2, 1, 0, 0, 34.6, 3, 37.2, 0.6, 0, -0.8,
    64.6, 3, 37.2, 0.6, 0, -0.8], 'uphill leaning');
  Style.Leans := False;
  CheckPlaces(At(5, 3, 2), [5, 3, 2, 1, 0, 0, 36.84, 3, 38.32, 1, 0, 0,
    66.84, 3, 38.32, 1, 0, 0], 'uphill');
  { Straight up }
  Path := PathOf([Vector3(0, 0, 0), Vector3(100, 0, 0), Vector3(100, 0, 50),
    Vector3(100, 80, 50)]);
  CheckPlaces(At(2, 1, 0), [2, 1, 0, 1, 0, 0, 100, 1, 2, 1, 0, 0, 99, 2, 50, 0, 1, 0,
    99, 82, 50, 0, 1, 0], 'upright');
  { An arc is one part. }
  for I := 0 to 6 do
    Arc[I] := Vector3(100 * Cos(I * Pi / 12), 100 * Sin(I * Pi / 12), 0);
  Path := PathOf(Arc, 1);
  Style.Placing := apWhole;
  Style.Spacing := asCount;
  Style.Count := 4;
  CheckPlaces(At(100, 0, 0), [100, 0, 0, 1, 0, 0, 86.603, 50, 0, 0.866, 0.5, 0,
    50, 86.603, 0, 0.5, 0.866, 0, 0, 100, 0, 0.259, 0.966, 0], 'arc');
  Style.Placing := apCorners;
  CheckInt(2, Length(PlacesAlong(Path, At(100, 0, 0), Box, Style)), 'ends of an arc');
  { A closed path }
  Path := PathOf([Vector3(0, 0, 0), Vector3(100, 0, 0), Vector3(100, 60, 0),
    Vector3(0, 60, 0)]);
  Path.Closed := True;
  Path.Curves := [0, 0, 0, 0];
  Style.Placing := apWhole;
  CheckPlaces(At(40, 2, 0), [40, 2, 0, 1, 0, 0, 98, 20, 0, 0, 1, 0, 60, 58, 0, -1, 0, 0,
    2, 40, 0, 0, -1, 0], 'closed');
  Style.Placing := apCorners;
  CheckInt(5, Length(PlacesAlong(Path, NoPlace3, Box, Style)), 'corners of a closed path');
  { What is at the beginning of the path goes along it, and not the origin. }
  Style := DefaultAlong;
  Style.FromStart := True;
  Style.Spacing := asCount;
  Style.Count := 4;
  CheckPlaces(At(-5, -5, 0), [-5, -5, 0, 1, 0, 0, 75, -5, 0, 1, 0, 0, 105, 65, 0, -1, 0, 0,
    25, 65, 0, -1, 0, 0], 'closed, from its beginning');
  Style.Placing := apCorners;
  CheckInt(4, Length(PlacesAlong(Path, At(-5, -5, 0), Box, Style)), 'one at each corner');
  Path := PathOf([Vector3(0, 0, 0), Vector3(100, 0, 0), Vector3(100, 60, 0)]);
  Style.Placing := apWhole;
  Style.Count := 3;
  CheckPlaces(At(-5, -5, 0), [-5, -5, 0, 1, 0, 0, 75, -5, 0, 1, 0, 0, 105, 55, 0, 0, 1, 0],
    'from the beginning');
  CheckPlaces(At(95, 65, 0), [95, 65, 0, 1, 0, 0, 85, 5, 0, 0, -1, 0, 5, 5, 0, 0, -1, 0],
    'from the other end');

  { In a model: a group along two edges, one of which a face needs }
  M.Clear;
  M.BeginChange;
  M.DrawPath([Vector3(0, 0, 0), Vector3(200, 0, 0), Vector3(200, 100, 0), Vector3(0, 100, 0)],
    True, False);
  M.SelectAll;
  M.PushPull(0, 50);
  M.SelectAll;
  M.MakePart(True, 'Block');
  M.CopySelected(Vector3(0, 5000, 0));
  M.EndChange;
  M.BeginChange;
  M.DrawPath([Vector3(0, 0, 0), Vector3(1000, 0, 0), Vector3(1000, 2000, 0)], False, False);
  M.DrawPath([Vector3(1000, 2000, 0), Vector3(3000, 2000, 0), Vector3(3000, 3000, 0),
    Vector3(1000, 3000, 0)], True, False);
  M.EndChange;
  Post := 0;
  CheckInt(1, M.NumFaces, 'face at the path');
  M.SelectNone;
  for I := 0 to M.NumEdges - 1 do
    if (M.Points[M.Edges[I].A].Y <= 2000) and (M.Points[M.Edges[I].B].Y <= 2000) then
      M.SelectEdge(I, True);
  Check(SelectedPath(M, Vector3(0, 0, 0), Found, Edges) = paFound, 'selected path');
  CheckInt(4, Length(Found.Points), 'its corners');
  CheckInt(3, Length(Edges), 'its edges');
  Style := DefaultAlong;
  Style.Placing := apCorners;
  M.BeginChange;
  Copies := CopyAlong(M, [Post], Found, Edges, Style, 'Row');
  Check(Copies >= 0, 'copies');
  M.EndChange;
  CheckInt(4, M.NumEdges, 'loose edges go');
  CheckInt(1, M.NumFaces, 'the face stays');
  CheckInt(2, M.NumPlaces, 'one place instead of the block');
  Copies := M.NumPlaces - 1;
  CheckInt(4, Length(M.Parts[M.Places[Copies].Part].Content.Places), 'one at each corner');
  Check(AlongOf(M, Copies, Other) and (Other.Placing = apCorners), 'known');
  Check(not AlongOf(M, 0, Other), 'the other block is no copy');
  Style.Placing := apWhole;
  Style.Spacing := asCount;
  Style.Count := 11;
  M.BeginChange;
  Check(ChangeAlong(M, Copies, Style), 'another way');
  M.EndChange;
  CheckInt(11, Length(M.Parts[M.Places[Copies].Part].Content.Places), 'eleven');
  Style.Count := 1;
  M.BeginChange;
  Check(not ChangeAlong(M, Copies, Style), 'not with one');
  M.CancelChange;

  { It is the same after reading it from a file. }
  FileName := GetTempFileName;
  Text := M.Parts[M.Places[Copies].Part].Copies;
  SaveSketch(M, FileName);
  LoadSketch(M, FileName);
  DeleteFile(FileName);
  Check((Text <> '') and (M.Parts[M.Places[Copies].Part].Copies = Text), 'in a file');

  { One of the copies is changed, and so are all of them, but not the block beside. }
  Check(M.OpenPart(Copies) and M.OpenPart(3), 'inside');
  M.BeginChange;
  M.DrawPath([Vector3(0, 0, 500), Vector3(100, 0, 500)], False, False);
  M.EndChange;
  M.ClosePart;
  M.ClosePart;
  Check(AlongOf(M, Copies, Other) and (Other.Count = 11), 'still known');
  I := M.Parts[M.Places[Copies].Part].Content.Places[3].Part;
  Check(I = M.Parts[M.Places[Copies].Part].Content.Places[7].Part, 'they stay the same');
  CheckInt(13, Length(M.Parts[I].Content.Edges), 'with one more edge');
  CheckInt(12, Length(M.Parts[M.Places[0].Part].Content.Edges), 'the other one without it');

  { Back to the block and its path }
  M.BeginChange;
  Check(UndoAlong(M, Copies), 'back');
  M.EndChange;
  CheckInt(2, M.NumPlaces, 'the block');
  Check((M.NumFaces = 1) and (M.NumEdges = 6), 'and the path');

  { One that is taken away by hand is nothing that could be spread again. }
  M.SelectNone;
  M.SelectPlace(M.NumPlaces - 1, True);
  M.BeginChange;
  M.DrawPath([Vector3(0, -500, 0), Vector3(2000, -500, 0)], False, False);
  M.EndChange;
  Way := Default(TEdgeWay);
  LeadAlong(M, M.NumEdges - 1, Way);
  M.BeginChange;
  Copies := CopyAlong(M, [M.NumPlaces - 1], WholePath(M, Way), Way.Edges, DefaultAlong, 'Row');
  M.EndChange;
  Check(Copies >= 0, 'a line that the mouse found');
  Copies := M.NumPlaces - 1;
  M.OpenPart(Copies);
  M.SelectNone;
  M.SelectPlace(1, True);
  M.BeginChange;
  M.EraseSelected;
  M.EndChange;
  M.ClosePart;
  Check(not AlongOf(M, Copies, Other), 'changed by hand');

  { The mouse on the way: from an arc on to a line, and back }
  M.Clear;
  M.DrawPath(Arc, False, True);
  M.DrawPath([Vector3(500, 0, 0), Vector3(500, 100, 0)], False, False);
  M.DrawPath([Arc[6], Vector3(-200, 100, 0), Vector3(-200, 400, 0)], False, False);
  Way := Default(TEdgeWay);
  LeadAlong(M, 2, Way);
  CheckInt(6, Length(Way.Edges), 'all of the arc');
  for I := 0 to M.NumEdges - 1 do
    if Abs(M.EdgeLength(I) - 200) < 0.01 then Post := I;
  LeadAlong(M, Post, Way);
  CheckInt(7, Length(Way.Edges), 'the line after it');
  LeadAlong(M, M.NumEdges - 1, Way);
  CheckInt(8, Length(Way.Edges), 'both');
  LeadAlong(M, Post, Way);
  CheckInt(7, Length(Way.Edges), 'back');
  for I := 0 to M.NumEdges - 1 do
    if M.Points[M.Edges[I].A].X > 400 then Post := I;
  Check(not LeadTo(M, -1, Post, Way), 'nothing leads there');
  LeadAlong(M, Post, Way);
  CheckInt(1, Length(Way.Edges), 'another path begins');
  M.Clear;
end;

{ What SketchUp 2027 did with the same steps, as measured with tests/sketchup }
procedure TestMeasured;
var
  Name: string;

  function At(X, Y, Z: Double): Integer;
  begin
    { From above for flat faces, and from the front for upright ones }
    if Y > 0 then
      Result := FaceAt(Vector3(X, Y, 1000), Vector3(0, 0, -1))
    else
      Result := FaceAt(Vector3(X, -1000, Z), Vector3(0, 1, 0));
  end;

  procedure Paint(X, Y, Z: Double; Material: Integer);
  begin
    M.BeginChange;
    M.PaintFace(At(X, Y, Z), Material, False);
    M.EndChange;
  end;

  procedure Erase(X, Y, Z: Double);
  var
    I: Integer;
  begin
    M.BeginChange;
    for I := 0 to M.NumEdges - 1 do
      if Length3(Sub3(Scale3(Add3(M.Points[M.Edges[I].A], M.Points[M.Edges[I].B]), 0.5),
        Vector3(X, Y, Z))) < 0.01 then
      begin
        M.EraseEdge(I);
        Break;
      end;
    M.EndChange;
  end;

  procedure Start(const AName: string);
  var
    Material: TSketchMaterial;
    I: Integer;
  begin
    Name := AName;
    M.Clear;
    M.BeginChange;
    for I := 1 to 2 do
    begin
      Material := Default(TSketchMaterial);
      Material.Name := IntToStr(I);
      Material.Opacity := 1;
      M.AddMaterial(Material);
    end;
    M.EndChange;
  end;

  { A sheet of 400 x 400 with the first material, and a group with one of the second }
  procedure Explode(X1, Y1, X2, Y2: Double; IsTurned: Boolean; Material: Integer);
  var
    Other: TSketchModel;
  begin
    Rectangle(0, 0, 400, 400, 0);
    Paint(200, 200, 0, 1);
    Other := TSketchModel.Create;
    try
      Other.BeginChange;
      Other.DrawPath([Vector3(X1, Y1, 0), Vector3(X2, Y1, 0), Vector3(X2, Y2, 0),
        Vector3(X1, Y2, 0)], True, False);
      Other.SelectFace(0, True);
      if IsTurned then Other.ReverseSelected;
      Other.PaintFace(0, Material, False);
      Other.EndChange;
      M.BeginChange;
      M.SelectNone;
      M.SelectPlace(M.AddGroup('', Other.Content), True);
      M.ExplodeSelected;
      M.EndChange;
    finally
      Other.Free;
    end;
  end;

  { Of each face the area, whether it looks down, and the material at its front }
  procedure Expect(const Expected: string);
  var
    List: TStringList;
    I: Integer;
    Sign: string;
  begin
    List := TStringList.Create;
    try
      for I := 0 to M.NumFaces - 1 do
      begin
        Sign := '';
        if M.Faces[I].Normal.Z < -0.5 then Sign := '-';
        List.Add(Format('%s%.0f:%d', [Sign, M.FaceArea(I), M.Faces[I].Paint.Front]));
      end;
      List.Sort;
      List.Delimiter := ' ';
      Check(List.DelimitedText = Expected, Name + ': ' + List.DelimitedText);
    finally
      List.Free;
    end;
  end;

  procedure Push(X, Y, Distance: Double);
  begin
    M.BeginChange;
    M.PushPull(At(X, Y, 0), Distance);
    M.EndChange;
  end;

  { Moves the edge with its middle there, or only the corner there }
  procedure Go(const Place, Way: TVector3);
  var
    I: Integer;
  begin
    M.BeginChange;
    M.SelectNone;
    for I := 0 to M.NumEdges - 1 do
      if Length3(Sub3(Scale3(Add3(M.Points[M.Edges[I].A], M.Points[M.Edges[I].B]), 0.5),
        Place)) < 0.01 then M.SelectEdge(I, True);
    if M.HasSelection then
      M.MoveSelected(Way)
    else
      for I := 0 to M.NumPoints - 1 do
        if Length3(Sub3(M.Points[I], Place)) < 0.01 then
        begin
          M.MovePoint(I, Way);
          Break;
        end;
    M.EndChange;
  end;

  procedure Outline(const Points: array of TVector3);
  begin
    M.BeginChange;
    M.DrawPath(Points, True, False);
    M.EndChange;
  end;

  procedure Wall(X1, Y1, X2, Y2: Double);
  begin
    M.BeginChange;
    M.DrawPath([Vector3(X1, Y1, 0), Vector3(X2, Y2, 0), Vector3(X2, Y2, 300),
      Vector3(X1, Y1, 300)], True, False);
    M.EndChange;
  end;

  procedure Follow(const Points: array of TVector3);
  var
    Path: TSketchPath;
    I: Integer;
  begin
    M.BeginChange;
    M.DrawPath([Vector3(0, 0, 0), Vector3(100, 0, 0), Vector3(100, 0, 100),
      Vector3(0, 0, 100)], True, False);
    M.EndChange;
    Paint(50, 0, 50, 1);
    Path := Default(TSketchPath);
    SetLength(Path.Points, Length(Points));
    for I := 0 to High(Points) do Path.Points[I] := Points[I];
    M.BeginChange;
    Check(M.FollowMe(At(50, 0, 50), Path), Name);
    M.EndChange;
    CheckClosed(Name);
  end;

begin
  CurrentTest := 'Measured';
  Start('a group comes apart inside of a face');
  Explode(100, 100, 200, 200, False, 2);
  Expect('10000:2 150000:1');
  Start('one that looks down');
  Explode(100, 100, 200, 200, True, 2);
  Expect('10000:2 150000:1');
  Start('one without paint');
  Explode(100, 100, 200, 200, False, 0);
  Expect('10000:1 150000:1');
  Start('one with the same outline');
  Explode(0, 0, 400, 400, True, 2);
  Expect('-160000:2');
  Start('one that covers a part');
  Explode(200, 200, 600, 600, False, 2);
  Expect('120000:1 120000:2 40000:1');
  Start('one that goes around');
  Explode(-100, -100, 500, 500, False, 2);
  Expect('160000:1 200000:2');

  Start('the larger paint stays');
  Rectangle(0, 0, 400, 400, 0);
  Line(Vector3(100, 0, 0), Vector3(100, 400, 0));
  Paint(50, 200, 0, 1);
  Paint(300, 200, 0, 2);
  Erase(100, 200, 0);
  Expect('160000:2');
  Start('any paint stays');
  Rectangle(0, 0, 400, 400, 0);
  Line(Vector3(300, 0, 0), Vector3(300, 400, 0));
  Paint(350, 200, 0, 2);
  Erase(300, 200, 0);
  Expect('160000:2');
  Start('a face around another');
  Rectangle(0, 0, 400, 400, 0);
  Paint(200, 200, 0, 1);
  Rectangle(100, 100, 200, 200, 0);
  Paint(150, 150, 0, 2);
  Erase(150, 100, 0);
  Expect('160000:1');

  Start('a hole that is open');
  Rectangle(0, 0, 400, 400, 0);
  Rectangle(100, 100, 200, 200, 0);
  M.BeginChange;
  M.EraseFace(At(150, 150, 0));
  M.EndChange;
  Expect('150000:0');
  Erase(150, 100, 0);
  Expect('160000:0');
  Start('an edge with a wall on a face');
  Rectangle(0, 0, 400, 400, 0);
  Line(Vector3(200, 0, 0), Vector3(200, 400, 0));
  M.BeginChange;
  M.DrawPath([Vector3(200, 0, 0), Vector3(200, 400, 0), Vector3(200, 400, 200),
    Vector3(200, 0, 200)], True, False);
  M.EndChange;
  Expect('80000:0 80000:0 80000:0');
  Erase(200, 200, 0);
  Expect('160000:0');

  Start('walls have the paint of the face');
  Rectangle(0, 0, 400, 400, 0);
  Paint(200, 200, 0, 1);
  Push(200, 200, 100);
  Expect('-160000:1 160000:1 40000:1 40000:1 40000:1 40000:1');
  Rectangle(100, 100, 300, 300, 100);
  Paint(200, 200, 0, 2);
  Push(200, 200, 50);
  Expect('-160000:1 10000:2 10000:2 10000:2 10000:2 120000:1 40000:1 40000:1 40000:1 ' +
    '40000:1 40000:2');

  { Upright walls at less than half of the sides leave a bottom. With more the face slides. }
  Start('a face with one wall');
  Rectangle(0, 0, 400, 400, 0);
  Wall(0, 0, 400, 0);
  Push(200, 200, 100);
  Expect('-160000:0 160000:0 40000:0 40000:0 40000:0 80000:0');
  Start('one with two walls');
  Rectangle(0, 0, 400, 400, 0);
  Wall(0, 0, 400, 0);
  Wall(0, 400, 400, 400);
  Push(200, 200, 100);
  Expect('160000:0 80000:0 80000:0');
  Start('the top of a box that is open at a side');
  Rectangle(0, 0, 400, 400, 0);
  Push(200, 200, 400);
  M.BeginChange;
  M.EraseFace(FaceAt(Vector3(1000, 200, 200), Vector3(-1, 0, 0)));
  M.EndChange;
  Push(200, 200, 100);
  Expect('-160000:0 160000:0 200000:0 200000:0 200000:0');
  CheckInt(12, M.NumEdges, Name);
  Push(200, 200, -200);
  Expect('-160000:0 120000:0 120000:0 120000:0 160000:0');
  CheckInt(12, M.NumEdges, Name);

  Start('a painted face goes around a corner');
  Follow([Vector3(0, 0, 0), Vector3(0, 500, 0), Vector3(400, 500, 0)]);
  Expect('-80000:1 10000:1 10000:1 30000:1 40000:1 40000:1 50000:1 80000:1');
  Start('one that is not at a right angle to the path');
  Follow([Vector3(0, 0, 0), Vector3(300, 300, 0), Vector3(300, 700, 0)]);
  Expect('-60355:1 40000:1 42426:1 42929:1 45355:1 60355:1 7071:1 7071:1');

  { A face folds as if its corners were still where they were. }
  Start('the corner of a hexagon goes in');
  Outline([Vector3(100, 0, 0), Vector3(300, 0, 0), Vector3(400, 200, 0), Vector3(300, 400, 0),
    Vector3(100, 400, 0), Vector3(0, 200, 0)]);
  Go(Vector3(400, 200, 0), Vector3(-300, 20, 100));
  Expect('14353:0 15684:0 20591:0 24166:0');
  Start('an edge of an angle goes aside');
  Outline([Vector3(0, 0, 0), Vector3(400, 0, 0), Vector3(400, 200, 0), Vector3(200, 200, 0),
    Vector3(200, 400, 0), Vector3(0, 400, 0)]);
  Go(Vector3(200, 300, 0), Vector3(150, -50, 100));
  Expect('109202:0 11180:0 36056:0');
  Start('a corner of a box');
  Rectangle(0, 0, 400, 400, 0);
  Push(200, 200, 400);
  Go(Vector3(400, 400, 400), Vector3(100, 50, 70));
  Expect('-160000:0 100499:0 100975:0 160000:0 160000:0 91082:0 92195:0 94530:0 96104:0');
  CheckClosed(Name);
  { Not all folds go to a corner that came with an edge. }
  Start('an edge of a box');
  Rectangle(0, 0, 400, 400, 0);
  Push(200, 200, 400);
  Go(Vector3(400, 200, 400), Vector3(50, 70, 90));
  Expect('-160000:0 109800:0 160000:0 183565:0 197018:0 80000:0 91082:0 98995:0');
  CheckClosed(Name);

  { An open hole goes with a lid. }
  Start('a lid with a hole');
  Rectangle(0, 0, 400, 400, 0);
  Push(200, 200, 400);
  Rectangle(100, 100, 300, 300, 400);
  M.BeginChange;
  M.EraseFace(At(200, 200, 0));
  M.EndChange;
  Push(50, 50, 100);
  Expect('-160000:0 120000:0 200000:0 200000:0 200000:0 200000:0');
  CheckInt(16, M.NumEdges, Name);
  Push(50, 50, -200);
  Expect('-160000:0 120000:0 120000:0 120000:0 120000:0 120000:0');
  CheckInt(16, M.NumEdges, Name);
end;

{ Where SketchUp folded faces after their corners were moved. The corners are named with one
  digit each, then with letters, and = is one that did not move. }
procedure TestFolds;

  function Numbers(const Text: string): TVector3;
  var
    List: TStringList;
    Format: TFormatSettings;
  begin
    Format := DefaultFormatSettings;
    Format.DecimalSeparator := '.';
    List := TStringList.Create;
    try
      List.CommaText := Text;
      Result := Vector3(StrToFloat(List[0], Format), StrToFloat(List[1], Format),
        StrToFloat(List[2], Format));
    finally
      List.Free;
    end;
  end;

  procedure Fold(const Name: string; const Normal: TVector3; const Corners, Expected: string);
  const
    Digits = '0123456789abcdefghijklmnopqrstuvwxyz';
  var
    Points: array of TVector3;
    Moved: array of Boolean;
    Counts: TArray<Integer>;
    Parts: TArray<TFoldLoops>;
    Loops, Loop, Found: TStringList;
    I, J, K, N: Integer;
    Part, Corner: string;
  begin
    Points := nil;
    Moved := nil;
    Counts := nil;
    Loops := TStringList.Create;
    Loop := TStringList.Create;
    Found := TStringList.Create;
    try
      Loops.StrictDelimiter := True;
      Loops.Delimiter := '/';
      Loops.DelimitedText := Corners;
      Loop.StrictDelimiter := True;
      Loop.Delimiter := ' ';
      for I := 0 to Loops.Count - 1 do
      begin
        Loop.DelimitedText := Loops[I];
        Counts := Counts + [Loop.Count];
        for J := 0 to Loop.Count - 1 do
        begin
          Corner := Loop[J];
          N := Length(Points);
          SetLength(Points, N + 1);
          SetLength(Moved, N + 1);
          Moved[N] := Corner[Length(Corner)] <> '=';
          Points[N] := Numbers(StringReplace(Corner, '=', '', []));
        end;
      end;
      Parts := FlatParts(Points, FoldTriangles(Points, Counts, Normal, Moved), 0.01);
      for I := 0 to High(Parts) do
      begin
        Part := '';
        for N := 0 to High(Points) do
          for J := 0 to High(Parts[I]) do
            for K := 0 to High(Parts[I][J]) do
              if Parts[I][J][K] = N then Part := Part + Digits[N + 1];
        Found.Add(Part);
      end;
      Found.Sort;
      Found.Delimiter := ' ';
      Check(Found.DelimitedText = Expected, Name + ': ' + Found.DelimitedText);
    finally
      Loops.Free;
      Loop.Free;
      Found.Free;
    end;
  end;

begin
  CurrentTest := 'Folds';
  Fold('mid4-one1', Vector3(0, 0, -1),
    '200,0,60 0,0,0= 0,200,0= 0,400,0= 200,400,0= 400,400,0= 400,200,0= 400,0,0=',
    '0123 0345 0567');
  Fold('bay', Vector3(0, 0, -1),
    '600,0,-39.9 0,0,-34.2 0,400,29 200,400,25.8 200,200,14.2 400,200,-38 400,400,-9.2 ' +
    '600,400,4.9',
    '014 045 057 123 134 567');
  Fold('bay-one0', Vector3(0, 0, -1),
    '600,0,0= 0,0,60 0,400,0= 200,400,0= 200,200,0= 400,200,0= 400,400,0= 600,400,0=',
    '014 04567 123 134');
  Fold('angle', Vector3(0, 0, -1),
    '400,0,14.5 0,0,-16.1 0,400,27.9 200,400,-3.1 200,200,-7.5 400,200,26.8',
    '014 045 123 134');
  Fold('angle-x', Vector3(1, 0, 0),
    '8.7,0,0 14.3,400,0 -13.5,400,200 8.7,200,200 3.8,200,400 -13.7,0,400',
    '013 035 123 345');
  Fold('zed', Vector3(0, 0, -1),
    '300,0,-10.9 0,0,-30.4 0,200,-35.2 200,200,27.2 200,500,3.2 500,500,-37.7 500,300,-12.8 ' +
    '300,300,-5.7',
    '013 037 123 347 457 567');
  Fold('zed-y', Vector3(0, -1, 0),
    '0,-34.6,0 300,-13.7,0 300,-24.6,300 500,11.3,300 500,2.9,500 200,-17,500 200,-0.1,200 ' +
    '0,-12.3,200',
    '016 067 126 234 245 256');
  Fold('stairs-y', Vector3(0, -1, 0),
    '0,20.5,0 600,9,0 600,18.2,600 400,-34.1,600 400,-31.2,400 200,10,400 200,-25.1,200 ' +
    '0,-36.2,200',
    '016 067 124 146 234 456');
  Fold('cross', Vector3(0, 0, -1),
    '400,0,-24 200,0,-35.9 200,200,-38.7 0,200,27.8 0,400,-9 200,400,21.8 200,600,-29.9 ' +
    '400,600,-19.5 400,400,-18.5 600,400,-38.6 600,200,-23 400,200,5.9',
    '017 078b 127 235 257 345 567 89b 9ab');
  Fold('comb', Vector3(0, 0, -1),
    '700,0,-28.8 0,0,38.2 0,400,-35.2 100,400,32.8 100,100,19.6 300,100,13.3 300,400,-28.8 ' +
    '400,400,29.7 400,100,-34.2 600,100,22.7 600,400,-19.9 700,400,-38.7',
    '014 045 058 089 09b 123 134 567 578 9ab');
  Fold('house-y', Vector3(0, -1, 0),
    '0,30.4,0 200,19.1,0 200,-39.7,250 400,-9.5,250 400,-30.1,0 600,33.7,0 600,-33.7,400 ' +
    '300,-1.4,600 0,2.9,400',
    '012 028 236 268 346 456 678');
  Fold('ring-5', Vector3(0, 0, -1),
    '573.1,783.1,21.4 886.9,448.9,-26.2 666.1,47.1,-6.3 215.7,133,15.1 ' +
    '158.2,587.9,-24.8/698.4,425.1,-37.5 537.5,596.5,-24.2 324.7,496.4,33.1 354.2,263.1,-14.2 ' +
    '585.2,219,14',
    '016 047 067 125 156 239 259 348 389 478');
  Fold('ring-5-other2', Vector3(0, 0, -1),
    '307.5,739.2,32.8 763.1,687.9,-20.6 855.1,238.8,3.6 456.4,12.4,-18.5 ' +
    '117.9,321.7,-36.2/640.3,519.8,-18.2 438,486.5,20.2 430.5,365.5,-2.6 628.2,324,7.6 ' +
    '757.9,419.3,-20.5',
    '016 034 037 067 129 156 159 238 289 378');
  Fold('ring-6-back', Vector3(0, 0, -1),
    '658.6,756.3,22.8 887.9,440.8,30 729.2,84.5,-26.7 341.4,43.7,29 112.1,359.2,6.9 ' +
    '270.8,715.5,12.8/418.7,217.3,-27.1 617.6,238.2,36.1 698.9,420.9,38.2 581.3,582.7,16.3 ' +
    '382.4,561.8,-0.5 301.1,379.1,30.4',
    '019 05a 09a 128 189 237 278 346 367 45b 46b 5ab');
  Fold('frame-dart', Vector3(0, 0, -1),
    '1000,0,32.5 0,0,-29.4 0,800,1.4 1000,800,5.4/500,200,-11.2 700,600,-18.5 500,350,18 ' +
    '300,600,-22.4',
    '014 035 045 127 147 237 357 567');
  Fold('frame-in-kite', Vector3(0, 0, -1),
    '1000,500,-7.1 500,0,38.4 0,300,21.9 500,900,2.9/400,300,-39.5 600,300,-13 600,500,14.6 ' +
    '400,500,33.1',
    '016 037 067 125 156 234 245 347');
  Fold('window2', Vector3(0, 0, -1),
    '1000,0,-17.9 0,0,35.3 0,800,14.8 1000,800,0.5/100,100,-4.3 400,100,-22.3 400,700,31.8 ' +
    '100,700,34/600,100,-5.4 900,100,-18.5 900,700,4 600,700,21.6',
    '014 039 045 058 089 127 147 237 367 36b 39a 3ab 56b 58b');
  Fold('window-door', Vector3(0, -1, 0),
    '0,3.9,0 200,-28.3,0 200,-10.2,500 400,0.1,500 400,13,0 1000,16.5,0 1000,7.8,800 ' +
    '0,-9.3,800/800,-36.3,200 600,14.3,200 600,25.8,600 800,-25,600',
    '012 027 23a 27a 349 39a 458 489 568 67a 68b 6ab');
end;

begin
  M := TSketchModel.Create;
  TestUnits;
  TestTagFolders;
  TestPatterns;
  TestSceneParts;
  TestSceneAxes;
  TestHiddenEdges;
  TestHiding;
  TestDrawing;
  TestErasing;
  TestPushPull;
  TestRound;
  TestFollow;
  TestAlong;
  TestSolids;
  TestMoving;
  TestParts;
  TestPaint;
  TestTurning;
  TestEdgePaint;
  TestTexturePins;
  TestTags;
  TestLook;
  TestNormals;
  TestNotes;
  TestSections;
  TestInnerSections;
  TestStoredLooks;
  TestShowing;
  TestLetters;
  TestTerrain;
  TestPushRules;
  TestCurvesGo;
  TestSettle;
  TestPolygon;
  TestRoundPaint;
  TestCutSizes;
  TestClips;
  TestLocks;
  TestMirror;
  TestMeeting;
  TestMeasured;
  TestFolds;
  TestMany;
  M.Free;
  WriteLn(Format('Sketch tests: %d checks, %d failures', [Checks, Failures]));
  if Failures > 0 then Halt(1);
end.
