{ Where the light goes over the edges of a round surface as if they were not there }
unit Scene3D.Sketch.Normals;

{$mode delphi}{$H+}

interface

uses
  Scene3D.Geometry, Scene3D.Sketch.Model;

{ A normal for each corner of each face, in the order of the outlines. Those of face I begin
  at First[I]. Beside comes from FacesOfEdges. Nil without a smooth edge: then each corner
  has the normal of its face. }
function RoundNormals(const Content: TSketchContent; const Beside: TIndexLists;
  out First: TIndexes): TVectors;

implementation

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
  { Corners that share the light are in one tree. The root has their normal. }
  Up: TIndexes;
  Sums: TVectors;

  function Root(Corner: Integer): Integer;
  begin
    while Up[Corner] <> Corner do
    begin
      Up[Corner] := Up[Up[Corner]];
      Corner := Up[Corner];
    end;
    Result := Corner;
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

  procedure Join(Face1, Face2, Point: Integer);
  var
    A, B: Integer;
  begin
    A := CornerOf(Face1, Point);
    B := CornerOf(Face2, Point);
    if (A >= 0) and (B >= 0) then
      Up[Root(A)] := Root(B);
  end;

var
  I, J, K, N: Integer;
  Found: Boolean;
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
  SetLength(Result, N);
  for I := 0 to N - 1 do
    Up[I] := I;
  for I := 0 to High(Content.Edges) do
    if Content.Edges[I].Smooth and not Content.Edges[I].Dead and (Length(Beside[I]) = 2) and
      (Dot3(Content.Faces[Beside[I][0]].Normal, Content.Faces[Beside[I][1]].Normal) > -1e-3) then
    begin
      Join(Beside[I][0], Beside[I][1], Content.Edges[I].A);
      Join(Beside[I][0], Beside[I][1], Content.Edges[I].B);
    end;
  Sums := nil;
  SetLength(Sums, N);
  for I := 0 to High(Content.Faces) do
  begin
    K := First[I];
    for J := K to K + CornersIn(Content.Faces[I]) - 1 do
      Sums[Root(J)] := Add3(Sums[Root(J)], Content.Faces[I].Normal);
  end;
  for I := 0 to N - 1 do
    Result[I] := Normalize3(Sums[Root(I)]);
end;

end.
