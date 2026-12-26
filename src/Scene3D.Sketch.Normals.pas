{ Where the light goes over the edges of a round surface as if they were not there }
unit Scene3D.Sketch.Normals;

{$mode delphi}{$H+}

interface

uses
  Math, Scene3D.Geometry, Scene3D.Sketch.Model;

{ A normal for each corner of each face, in the order of the outlines. Those of face I begin
  at First[I]. Beside comes from FacesOfEdges. Nil without a smooth edge: then each corner
  has the normal of its face. }
function RoundNormals(const Content: TSketchContent; const Beside: TIndexLists;
  out First: TIndexes): TVectors;
{ Whether the front of one of the two faces beside an edge goes on as the back of the other.
  Both go along the edge the same way then. }
function FrontMeetsBack(const Content: TSketchContent; const Beside: TIndexLists;
  Edge: Integer): Boolean;

implementation

{ How much of the way around a point the face takes there }
function AngleAt(const Content: TSketchContent; const Face: TSketchFace;
  Loop, Corner: Integer): Double;
var
  Way1, Way2: TVector3;
begin
  with Face do
  begin
    Way1 := Sub3(Content.Points[Loops[Loop][(Corner + 1) mod Length(Loops[Loop])]],
      Content.Points[Loops[Loop][Corner]]);
    Way2 := Sub3(Content.Points[Loops[Loop][(Corner + High(Loops[Loop])) mod
      Length(Loops[Loop])]], Content.Points[Loops[Loop][Corner]]);
    Result := ArcTan2(Dot3(Cross3(Way1, Way2), Normal), Dot3(Way1, Way2));
  end;
  if Result < 0 then Result := Result + 2 * Pi;
end;

function FrontMeetsBack(const Content: TSketchContent; const Beside: TIndexLists;
  Edge: Integer): Boolean;

  function GoesAlong(const Face: TSketchFace): Boolean;
  var
    I, J, Last: Integer;
  begin
    for I := 0 to High(Face.Loops) do
    begin
      Last := Face.Loops[I][High(Face.Loops[I])];
      for J := 0 to High(Face.Loops[I]) do
      begin
        if (Last = Content.Edges[Edge].A) and (Face.Loops[I][J] = Content.Edges[Edge].B) then
          Exit(True);
        Last := Face.Loops[I][J];
      end;
    end;
    Result := False;
  end;

begin
  Result := (Length(Beside[Edge]) = 2) and
    (GoesAlong(Content.Faces[Beside[Edge][0]]) = GoesAlong(Content.Faces[Beside[Edge][1]]));
end;

function CornersIn(const Face: TSketchFace): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to High(Face.Loops) do
    Inc(Result, Length(Face.Loops[I]));
end;

function RoundNormals(const Content: TSketchContent; const Beside: TIndexLists;
  out First: TIndexes): TVectors;
var
  { Corners that share the light are in one tree. The root has their normal, which is
    backwards for those that are turned: their front goes on as the back of the others. }
  Up: TIndexes;
  Turned: array of Boolean;
  Sums: TVectors;

  { Afterwards the corner hangs right below its root. }
  function Root(Corner: Integer): Integer;
  var
    Next: Integer;
    Turn, Other: Boolean;
  begin
    Result := Corner;
    Turn := False;
    while Up[Result] <> Result do
    begin
      Turn := Turn xor Turned[Result];
      Result := Up[Result];
    end;
    while Up[Corner] <> Corner do
    begin
      Next := Up[Corner];
      Other := Turn xor Turned[Corner];
      Up[Corner] := Result;
      Turned[Corner] := Turn;
      Turn := Other;
      Corner := Next;
    end;
  end;

  function CornerOf(Face, Point: Integer): Integer;
  var
    I, J: Integer;
  begin
    Result := First[Face];
    with Content.Faces[Face] do
      for I := 0 to High(Loops) do
        for J := 0 to High(Loops[I]) do
        begin
          if Loops[I][J] = Point then Exit;
          Inc(Result);
        end;
    Result := -1;
  end;

  procedure Join(Face1, Face2, Point: Integer; Turn: Boolean);
  var
    A, B, Root1, Root2: Integer;
  begin
    A := CornerOf(Face1, Point);
    B := CornerOf(Face2, Point);
    if (A < 0) or (B < 0) then Exit;
    Root1 := Root(A);
    Root2 := Root(B);
    if Root1 = Root2 then Exit;
    Turn := Turn xor Turned[A] xor Turned[B];
    Up[Root1] := Root2;
    Turned[Root1] := Turn;
  end;

var
  I, J, K, L, N: Integer;
  Found, Turn: Boolean;
  Bend: Double;
begin
  Result := nil;
  First := nil;
  Found := False;
  for I := 0 to High(Content.Edges) do
    if Content.Edges[I].Smooth then
    begin
      Found := True;
      Break;
    end;
  if not Found then Exit;
  SetLength(First, Length(Content.Faces));
  N := 0;
  for I := 0 to High(Content.Faces) do
  begin
    First[I] := N;
    Inc(N, CornersIn(Content.Faces[I]));
  end;
  Up := nil;
  SetLength(Up, N);
  SetLength(Turned, N);
  SetLength(Result, N);
  for I := 0 to N - 1 do
  begin
    Up[I] := I;
    Turned[I] := False;
  end;
  for I := 0 to High(Content.Edges) do
    if Content.Edges[I].Smooth and not Content.Edges[I].Dead and (Length(Beside[I]) = 2) then
    begin
      Turn := FrontMeetsBack(Content, Beside, I);
      Bend := Dot3(Content.Faces[Beside[I][0]].Normal, Content.Faces[Beside[I][1]].Normal);
      if Turn then Bend := -Bend;
      if Bend <= -1e-3 then Continue;
      Join(Beside[I][0], Beside[I][1], Content.Edges[I].A, Turn);
      Join(Beside[I][0], Beside[I][1], Content.Edges[I].B, Turn);
    end;
  Sums := nil;
  SetLength(Sums, N);
  { Each face counts by its angle, so that it does not matter into how many a plane is cut. }
  for I := 0 to High(Content.Faces) do
  begin
    N := First[I];
    for J := 0 to High(Content.Faces[I].Loops) do
      for K := 0 to High(Content.Faces[I].Loops[J]) do
      begin
        L := Root(N);
        Bend := AngleAt(Content, Content.Faces[I], J, K);
        if Turned[N] then Bend := -Bend;
        Sums[L] := Add3(Sums[L], Scale3(Content.Faces[I].Normal, Bend));
        Inc(N);
      end;
  end;
  for I := 0 to High(Result) do
  begin
    Result[I] := Normalize3(Sums[Root(I)]);
    if Turned[I] then Result[I] := Scale3(Result[I], -1);
  end;
end;

end.
