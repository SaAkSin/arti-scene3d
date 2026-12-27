{ Bodies that are closed all around, and what can be made of two of them: one body, what is
  in both, or what is only in one. }
unit Scene3D.Sketch.Solid;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Math, Scene3D.Geometry, Scene3D.Sketch.Model;

type
  { soShell joins two bodies and fills what is hollow inside. soUnion leaves it hollow.
    soIntersect keeps what is in both. soSubtract takes the first one out of the second one,
    and soTrim does the same but keeps the first one. soSplit makes three: what is only in
    one, only in the other, and in both. }
  TSolidTool = (soShell, soUnion, soIntersect, soSubtract, soTrim, soSplit);

  { saApart: they have no space in common, so that nothing would be left or change.
    saFailed: their faces lie so close to each other that no closed body comes out. }
  TSolidAnswer = (saDone, saNoSolid, saApart, saFailed);

  TSketchContents = array of TSketchContent;

  { Faces that can meet others }
  TMeetFaces = record
    Content: TSketchContent;
    Boxes: array of TBox3;
    { Not looked at }
    Skip: array of Boolean;
    { An edge is also made where another face only touches the outline of one of these,
      because the outline is somewhere else, in a part. }
    Whole: Boolean;
  end;

{ Without anything to be skipped }
function FacesToMeet(const Content: TSketchContent): TMeetFaces;
{ Adds the edges where faces go through each other to a model }
procedure MeetFaces(Model: TSketchModel; const First, Second: TMeetFaces);

{ Whether something has faces all around: two at each edge, and nothing else in it }
function IsSolid(const Content: TSketchContent): Boolean;
{ The space inside. The faces can look to either side. Zero when it is no solid. }
function SolidVolume(const Content: TSketchContent): Double;
{ Both have to be at their places in the world. The results are, too. Edges keep their look, and
  those where the bodies met get the material of the one that cut, or of the second one. }
function CombineContents(const First, Second: TSketchContent; Tool: TSolidTool;
  out Results: TSketchContents; FirstPaint: Integer = 0;
  SecondPaint: Integer = 0): TSolidAnswer;
{ The same with two parts of a model, between BeginChange and EndChange. They are replaced by
  groups with the name of what was done and without a tag. When a tool leaves one for the next click that one is selected: the body that was
  made, or for soTrim the one that cut. Without saDone nothing has changed. }
function CombinePlaces(Model: TSketchModel; First, Second: Integer;
  Tool: TSolidTool): TSolidAnswer;

implementation

const
  SamePlane = 0.005;

type
  TTriangle = record
    Corner, Side1, Side2: TVector3;
    Face: Integer;
  end;

  { A line where two faces meet that lie in one plane }
  TFlatLine = record
    A, B: TVector3;
  end;

  TSolid = record
    Content: TSketchContent;
    Triangles: array of TTriangle;
    Faces: TMeetFaces;
    { 1 when the front of a face looks out of the body, or -1 }
    Outward: array of Double;
    FlatLines: array of TFlatLine;
    Volume: Double;
  end;

  { A part of a plane that belongs to a face of one body or of both. The two numbers are for
    the first and the second one. }
  TPiece = record
    Loops: TLoops;
    Normal: TVector3;
    { The face that it is a part of, or -1 }
    Sources: array[0..1] of Integer;
    { Whether the body is in front of it, where the normal goes, and behind it }
    Before, Behind: array[0..1] of Boolean;
    { Six times the space between it and the origin }
    Space: Double;
  end;

  TRule = (ruBoth, ruAny, ruSecondOnly, ruFirstOnly);

function IsSolid(const Content: TSketchContent): Boolean;
var
  Beside: TIndexLists;
  I: Integer;
begin
  Result := False;
  if (Length(Content.Faces) < 4) or (Content.Places <> nil) then Exit;
  Beside := FacesOfEdges(Content);
  for I := 0 to High(Beside) do
    if not Content.Edges[I].Dead and (Length(Beside[I]) <> 2) then Exit;
  Result := True;
end;

{ How often a ray goes through the faces. False when it comes too close to an edge. }
function CountHits(const Solid: TSolid; const Origin, Direction: TVector3; Without: Integer;
  out Count: Integer): Boolean;
const
  Close = 1e-7;
var
  I: Integer;
  P, Q, T: TVector3;
  Size, U, V, Way: Double;
begin
  Count := 0;
  Result := False;
  for I := 0 to High(Solid.Triangles) do
    with Solid.Triangles[I] do
    begin
      if Face = Without then Continue;
      P := Cross3(Direction, Side2);
      Size := Dot3(Side1, P);
      if Abs(Size) < 1e-12 then Continue;
      T := Sub3(Origin, Corner);
      U := Dot3(T, P) / Size;
      if (U < -Close) or (U > 1 + Close) then Continue;
      Q := Cross3(T, Side1);
      V := Dot3(Direction, Q) / Size;
      if (V < -Close) or (U + V > 1 + Close) then Continue;
      Way := Dot3(Side2, Q) / Size;
      if Way <= 0 then Continue;
      if (U < Close) or (V < Close) or (U + V > 1 - Close) then Exit;
      Inc(Count);
    end;
  Result := True;
end;

{ Whether the ray meets the faces an odd number of times. Near is the direction to go. }
function IsOdd(const Solid: TSolid; const Origin, Near: TVector3; Without: Integer): Boolean;
var
  I, Count: Integer;
  Way: TVector3;
begin
  Result := False;
  for I := 0 to 11 do
  begin
    { Another one each time, and none along an axis }
    Way := Normalize3(Add3(Near, Vector3(0.137 * Sin(1 + I * 2.4), 0.171 * Cos(2 + I * 1.7),
      0.113 * Sin(3 + I * 3.1))));
    if CountHits(Solid, Origin, Way, Without, Count) then Exit(Odd(Count));
    Result := Odd(Count);
  end;
end;

{ The middle of the largest triangle, which is surely within a face }
function MiddleOf(const Content: TSketchContent; const Corners: TIndexes): TVector3;
var
  I: Integer;
  Size, Largest: Double;
  A, B, C: TVector3;
begin
  Result := Vector3(0, 0, 0);
  Largest := -1;
  for I := 0 to Length(Corners) div 3 - 1 do
  begin
    A := Content.Points[Corners[I * 3]];
    B := Content.Points[Corners[I * 3 + 1]];
    C := Content.Points[Corners[I * 3 + 2]];
    Size := Length3(Cross3(Sub3(B, A), Sub3(C, A)));
    if Size <= Largest then Continue;
    Largest := Size;
    Result := Scale3(Add3(A, Add3(B, C)), 1 / 3);
  end;
end;

function SpaceOf(const Content: TSketchContent; const Corners: TIndexes): Double;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to Length(Corners) div 3 - 1 do
    Result := Result + Dot3(Content.Points[Corners[I * 3]], Cross3(
      Content.Points[Corners[I * 3 + 1]], Content.Points[Corners[I * 3 + 2]]));
end;

function IsFlat(const A, B: TVector3): Boolean;
begin
  Result := Length3(Cross3(A, B)) < 1e-5;
end;

function FacesToMeet(const Content: TSketchContent): TMeetFaces;
var
  I, J: Integer;
begin
  Result := Default(TMeetFaces);
  Result.Content := Content;
  SetLength(Result.Skip, Length(Content.Faces));
  SetLength(Result.Boxes, Length(Content.Faces));
  for I := 0 to High(Result.Boxes) do
  begin
    Result.Boxes[I].Clear;
    for J := 0 to High(Content.Faces[I].Loops[0]) do
      Result.Boxes[I].Include(Content.Points[Content.Faces[I].Loops[0][J]]);
  end;
end;

function ReadSolid(const Content: TSketchContent; out Solid: TSolid): Boolean;
var
  I, J, N: Integer;
  Corners: array of TIndexes;
  Beside: TIndexLists;

  { Whether an outline of the face goes from A to B }
  function Goes(Face, A, B: Integer): Boolean;
  var
    L, M: Integer;
  begin
    for L := 0 to High(Content.Faces[Face].Loops) do
      for M := 0 to High(Content.Faces[Face].Loops[L]) do
        if (Content.Faces[Face].Loops[L][M] = A) and (Content.Faces[Face].Loops[L][
          (M + 1) mod Length(Content.Faces[Face].Loops[L])] = B) then Exit(True);
    Result := False;
  end;

  { The first face of everything that is connected is looked at. The others follow: where two
    look to the same side, their outlines go along the edge in different directions. }
  procedure FindOutward;
  var
    EdgesOf: TIndexLists;
    Waiting: TIndexes;
    F, L, M, Edge, Other: Integer;
  begin
    EdgesOf := nil;
    SetLength(EdgesOf, Length(Content.Faces));
    for L := 0 to High(Beside) do
      for M := 0 to High(Beside[L]) do
        Insert(L, EdgesOf[Beside[L][M]], Length(EdgesOf[Beside[L][M]]));
    for F := 0 to High(Content.Faces) do
    begin
      if Solid.Outward[F] <> 0 then Continue;
      Solid.Outward[F] := 1;
      if IsOdd(Solid, MiddleOf(Content, Corners[F]), Content.Faces[F].Normal, F) then
        Solid.Outward[F] := -1;
      Waiting := nil;
      Insert(F, Waiting, 0);
      L := 0;
      while L < Length(Waiting) do
      begin
        for M := 0 to High(EdgesOf[Waiting[L]]) do
        begin
          Edge := EdgesOf[Waiting[L]][M];
          Other := Beside[Edge][0] + Beside[Edge][1] - Waiting[L];
          if Solid.Outward[Other] <> 0 then Continue;
          Solid.Outward[Other] := Solid.Outward[Waiting[L]];
          if Goes(Other, Content.Edges[Edge].A, Content.Edges[Edge].B) =
            Goes(Waiting[L], Content.Edges[Edge].A, Content.Edges[Edge].B) then
            Solid.Outward[Other] := -Solid.Outward[Other];
          Insert(Other, Waiting, Length(Waiting));
        end;
        Inc(L);
      end;
    end;
  end;

begin
  Solid := Default(TSolid);
  Result := IsSolid(Content);
  if not Result then Exit;
  Solid.Content := Content;
  Corners := nil;
  SetLength(Corners, Length(Content.Faces));
  Solid.Faces := FacesToMeet(Content);
  SetLength(Solid.Outward, Length(Content.Faces));
  for I := 0 to High(Content.Faces) do
  begin
    Corners[I] := CutFace(Content, I);
    for J := 0 to Length(Corners[I]) div 3 - 1 do
    begin
      N := Length(Solid.Triangles);
      SetLength(Solid.Triangles, N + 1);
      Solid.Triangles[N].Corner := Content.Points[Corners[I][J * 3]];
      Solid.Triangles[N].Side1 := Sub3(Content.Points[Corners[I][J * 3 + 1]],
        Solid.Triangles[N].Corner);
      Solid.Triangles[N].Side2 := Sub3(Content.Points[Corners[I][J * 3 + 2]],
        Solid.Triangles[N].Corner);
      Solid.Triangles[N].Face := I;
    end;
  end;
  Beside := FacesOfEdges(Content);
  FindOutward;
  for I := 0 to High(Content.Faces) do
    Solid.Volume := Solid.Volume + Solid.Outward[I] * SpaceOf(Content, Corners[I]) / 6;
  for I := 0 to High(Beside) do
    if (Length(Beside[I]) = 2) and IsFlat(Content.Faces[Beside[I][0]].Normal,
      Content.Faces[Beside[I][1]].Normal) then
    begin
      N := Length(Solid.FlatLines);
      SetLength(Solid.FlatLines, N + 1);
      Solid.FlatLines[N].A := Content.Points[Content.Edges[I].A];
      Solid.FlatLines[N].B := Content.Points[Content.Edges[I].B];
    end;
  Result := Solid.Volume > 0;
end;

function SolidVolume(const Content: TSketchContent): Double;
var
  Solid: TSolid;
begin
  Result := 0;
  if ReadSolid(Content, Solid) then Result := Solid.Volume;
end;

function DistanceToLine(const P, A, B: TVector3): Double;
var
  Way: TVector3;
begin
  Way := Sub3(B, A);
  Result := Length3(Sub3(P, Add3(A, Scale3(Way,
    EnsureRange(Dot3(Sub3(P, A), Way) / Max(Dot3(Way, Way), 1e-30), 0, 1)))));
end;

{ Whether a point in the plane of a face is within it, and farther than Reach from its edges }
function IsWithin(const Content: TSketchContent; Face: Integer; const P: TVector3;
  Reach: Double): Boolean;
var
  I, J: Integer;
  U, V, A, B: TVector3;
  X1, Y1, X2, Y2: Double;
begin
  Result := False;
  with Content.Faces[Face] do
  begin
    PlaneAxes(Normal, U, V);
    for I := 0 to High(Loops) do
    begin
      B := Content.Points[Loops[I][High(Loops[I])]];
      for J := 0 to High(Loops[I]) do
      begin
        A := B;
        B := Content.Points[Loops[I][J]];
        if (Reach > 0) and (DistanceToLine(P, A, B) <= Reach) then Exit(False);
        X1 := Dot3(Sub3(A, P), U);
        Y1 := Dot3(Sub3(A, P), V);
        X2 := Dot3(Sub3(B, P), U);
        Y2 := Dot3(Sub3(B, P), V);
        if ((Y1 > 0) <> (Y2 > 0)) and (X1 - Y1 * (X2 - X1) / (Y2 - Y1) > 0) then
          Result := not Result;
      end;
    end;
  end;
end;

function DoBoxesMeet(const A, B: TBox3): Boolean;
begin
  Result := (A.Min.X <= B.Max.X + SamePlane) and (B.Min.X <= A.Max.X + SamePlane) and
    (A.Min.Y <= B.Max.Y + SamePlane) and (B.Min.Y <= A.Max.Y + SamePlane) and
    (A.Min.Z <= B.Max.Z + SamePlane) and (B.Min.Z <= A.Max.Z + SamePlane);
end;

{ Whether a new edge at this point would be on the face }
function CanMeet(const Faces: TMeetFaces; Face: Integer; const P: TVector3): Boolean;
var
  I, J: Integer;
begin
  { Along an edge there is one already. }
  Result := IsWithin(Faces.Content, Face, P, SamePoint);
  if Result or not Faces.Whole then Exit;
  with Faces.Content.Faces[Face] do
    for I := 0 to High(Loops) do
      for J := 0 to High(Loops[I]) do
        if DistanceToLine(P, Faces.Content.Points[Loops[I][J]],
          Faces.Content.Points[Loops[I][(J + 1) mod Length(Loops[I])]]) <= SamePoint then
          Exit(True);
end;

procedure MeetFaces(Model: TSketchModel; const First, Second: TMeetFaces);
var
  Stops: array of Double;
  Origin, Way: TVector3;
  I, J, K: Integer;
  Place: Double;
  Middle: TVector3;

  { Where the outline of a face goes through the plane of the other one }
  procedure FindStops(const Content: TSketchContent; Face: Integer; const Other: TVector3;
    const OtherNormal: TVector3);
  var
    L, M: Integer;
    A, B: TVector3;
    Before, After: Double;
  begin
    with Content.Faces[Face] do
      for L := 0 to High(Loops) do
      begin
        B := Content.Points[Loops[L][High(Loops[L])]];
        After := Dot3(Sub3(B, Other), OtherNormal);
        for M := 0 to High(Loops[L]) do
        begin
          A := B;
          Before := After;
          B := Content.Points[Loops[L][M]];
          After := Dot3(Sub3(B, Other), OtherNormal);
          if Abs(After) <= SamePoint then
            Insert(Dot3(Sub3(B, Origin), Way), Stops, Length(Stops))
          else if (Abs(Before) > SamePoint) and ((Before > 0) <> (After > 0)) then
            Insert(Dot3(Sub3(Add3(A, Scale3(Sub3(B, A), Before / (Before - After))), Origin),
              Way), Stops, Length(Stops));
        end;
      end;
  end;

  procedure Sort;
  var
    L, M: Integer;
    Swap: Double;
  begin
    for L := 1 to High(Stops) do
    begin
      Swap := Stops[L];
      M := L - 1;
      while (M >= 0) and (Stops[M] > Swap) do
      begin
        Stops[M + 1] := Stops[M];
        Dec(M);
      end;
      Stops[M + 1] := Swap;
    end;
  end;

  { A point in both planes }
  procedure FindLine(const P, N, Q, M: TVector3);
  var
    Size: Double;
  begin
    Way := Cross3(N, M);
    Size := Dot3(Way, Way);
    Origin := Scale3(Add3(Scale3(Cross3(M, Way), Dot3(P, N)),
      Scale3(Cross3(Way, N), Dot3(Q, M))), 1 / Size);
    Way := Normalize3(Way);
  end;

begin
  for I := 0 to High(First.Content.Faces) do
    for J := 0 to High(Second.Content.Faces) do
    begin
      if First.Skip[I] or Second.Skip[J] or
        not DoBoxesMeet(First.Boxes[I], Second.Boxes[J]) or
        IsFlat(First.Content.Faces[I].Normal, Second.Content.Faces[J].Normal) then Continue;
      with First.Content do
        FindLine(Points[Faces[I].Loops[0][0]], Faces[I].Normal,
          Second.Content.Points[Second.Content.Faces[J].Loops[0][0]],
          Second.Content.Faces[J].Normal);
      Stops := nil;
      FindStops(First.Content, I, Second.Content.Points[Second.Content.Faces[J].Loops[0][0]],
        Second.Content.Faces[J].Normal);
      if Length(Stops) < 2 then Continue;
      FindStops(Second.Content, J, First.Content.Points[First.Content.Faces[I].Loops[0][0]],
        First.Content.Faces[I].Normal);
      Sort;
      Place := 0;
      for K := 0 to High(Stops) do
      begin
        if (K > 0) and (Stops[K] - Place > SamePoint) then
        begin
          Middle := Add3(Origin, Scale3(Way, (Place + Stops[K]) / 2));
          if CanMeet(First, I, Middle) and CanMeet(Second, J, Middle) then
            Model.AddEdge(Add3(Origin, Scale3(Way, Place)),
              Add3(Origin, Scale3(Way, Stops[K])));
        end;
        Place := Stops[K];
      end;
    end;
end;

{ Cuts the planes of all faces along all edges of both, and finds out for each piece where the
  bodies are }
function CutPieces(Model: TSketchModel; const Solids: array of TSolid): TArray<TPiece>;
var
  Origins, Normals: TVectors;
  I, J, K, N: Integer;
  Content: TSketchContent;
  Corners: TIndexes;
  Middle: TVector3;
  Piece: TPiece;
  IsNew, IsUp: Boolean;

  function SourceOf(const Solid: TSolid): Integer;
  begin
    for Result := 0 to High(Solid.Content.Faces) do
      if (Middle.X >= Solid.Faces.Boxes[Result].Min.X - SamePlane) and
        (Middle.X <= Solid.Faces.Boxes[Result].Max.X + SamePlane) and
        (Middle.Y >= Solid.Faces.Boxes[Result].Min.Y - SamePlane) and
        (Middle.Y <= Solid.Faces.Boxes[Result].Max.Y + SamePlane) and
        (Middle.Z >= Solid.Faces.Boxes[Result].Min.Z - SamePlane) and
        (Middle.Z <= Solid.Faces.Boxes[Result].Max.Z + SamePlane) and
        IsFlat(Solid.Content.Faces[Result].Normal, Piece.Normal) and
        (Abs(Dot3(Sub3(Middle, Solid.Content.Points[Solid.Content.Faces[Result].Loops[0][0]]),
        Piece.Normal)) <= SamePlane) and
        IsWithin(Solid.Content, Result, Middle, 0) then Exit;
    Result := -1;
  end;

begin
  Result := nil;
  Origins := nil;
  Normals := nil;
  for I := 0 to High(Solids) do
    for J := 0 to High(Solids[I].Content.Faces) do
      with Solids[I].Content.Faces[J] do
      begin
        if Solids[I].Faces.Skip[J] then Continue;
        Middle := Solids[I].Content.Points[Loops[0][0]];
        IsNew := True;
        for K := 0 to High(Origins) do
          if IsFlat(Normals[K], Normal) and
            (Abs(Dot3(Sub3(Middle, Origins[K]), Normal)) <= SamePlane) then
          begin
            IsNew := False;
            Break;
          end;
        if not IsNew then Continue;
        Insert(Middle, Origins, Length(Origins));
        Insert(Normal, Normals, Length(Normals));
      end;
  for I := 0 to High(Origins) do
    Model.FillPlane(Origins[I], Normals[I]);
  Content := Model.Content;
  for I := 0 to High(Content.Faces) do
  begin
    if Content.Faces[I].Dead then Continue;
    Piece := Default(TPiece);
    Piece.Loops := Content.Faces[I].Loops;
    Piece.Normal := Content.Faces[I].Normal;
    Corners := CutFace(Content, I);
    Middle := MiddleOf(Content, Corners);
    Piece.Space := SpaceOf(Content, Corners);
    N := 0;
    for J := 0 to 1 do
    begin
      K := SourceOf(Solids[J]);
      Piece.Sources[J] := K;
      if K < 0 then Continue;
      Inc(N);
      IsUp := Dot3(Solids[J].Content.Faces[K].Normal, Piece.Normal) *
        Solids[J].Outward[K] > 0;
      Piece.Before[J] := not IsUp;
      Piece.Behind[J] := IsUp;
    end;
    { The edges also close parts of a plane where no body has a face, or a far one. }
    if (N = 0) or (Piece.Sources[0] >= 0) and Solids[0].Faces.Skip[Piece.Sources[0]] or
      (Piece.Sources[1] >= 0) and Solids[1].Faces.Skip[Piece.Sources[1]] then Continue;
    for J := 0 to 1 do
      if Piece.Sources[J] < 0 then
      begin
        Piece.Before[J] := IsOdd(Solids[J], Middle, Piece.Normal, -1);
        Piece.Behind[J] := Piece.Before[J];
      end;
    Insert(Piece, Result, Length(Result));
  end;
end;

{ Most of a large body is often far from the other one. It is left out where the edges are cut,
  because that takes the more time the more there are. }
procedure FindFar(var Solid: TSolid; const Other: TSolid);
var
  Box: TBox3;
  I: Integer;
begin
  Box := ContentBox(Other.Content);
  for I := 0 to High(Solid.Faces.Skip) do
    Solid.Faces.Skip[I] := not DoBoxesMeet(Solid.Faces.Boxes[I], Box);
end;

{ The body without what is far, only to add its edges }
function NearPart(const Solid: TSolid): TSketchContent;
var
  Beside: TIndexLists;
  I, J: Integer;
  IsNear: Boolean;
begin
  Result := Solid.Content;
  Result.Edges := Copy(Solid.Content.Edges);
  Beside := FacesOfEdges(Solid.Content);
  for I := 0 to High(Beside) do
  begin
    IsNear := False;
    for J := 0 to High(Beside[I]) do
      if not Solid.Faces.Skip[Beside[I][J]] then IsNear := True;
    if not IsNear then Result.Edges[I].Dead := True;
  end;
end;

{ Adds the far faces of a body as they are, with those of their edges that are not there yet }
procedure AddFar(var Edges: TSketchContent; var Pieces: TArray<TPiece>; const Solid: TSolid;
  Which: Integer);
var
  Places: TIndexes;
  Near: TSketchContent;
  Piece: TPiece;
  I, J, K, N, Count, Last: Integer;

  function PlaceOf(Point: Integer): Integer;
  begin
    if Places[Point] = -1 then
    begin
      Places[Point] := Length(Edges.Points);
      Insert(Solid.Content.Points[Point], Edges.Points, Length(Edges.Points));
    end;
    Result := Places[Point];
  end;

begin
  Near := NearPart(Solid);
  Places := nil;
  SetLength(Places, Length(Near.Points));
  for I := 0 to High(Places) do
    Places[I] := -1;
  Count := Length(Edges.Points);
  { The corners that near and far faces have in common are there. }
  for I := 0 to High(Near.Edges) do
    if not Near.Edges[I].Dead then
      for J := 0 to 1 do
      begin
        N := Near.Edges[I].A;
        if J = 1 then N := Near.Edges[I].B;
        if Places[N] >= 0 then Continue;
        for K := 0 to Count - 1 do
          if (Abs(Edges.Points[K].X - Near.Points[N].X) <= SamePoint) and
            (Abs(Edges.Points[K].Y - Near.Points[N].Y) <= SamePoint) and
            (Abs(Edges.Points[K].Z - Near.Points[N].Z) <= SamePoint) then
          begin
            Places[N] := K;
            Break;
          end;
      end;
  Last := 0;
  for I := 0 to High(Edges.Edges) do
    Last := Max(Last, Abs(Edges.Edges[I].Curve));
  for I := 0 to High(Near.Edges) do
    if Near.Edges[I].Dead and not Solid.Content.Edges[I].Dead then
    begin
      N := Length(Edges.Edges);
      SetLength(Edges.Edges, N + 1);
      Edges.Edges[N] := Solid.Content.Edges[I];
      Edges.Edges[N].A := PlaceOf(Solid.Content.Edges[I].A);
      Edges.Edges[N].B := PlaceOf(Solid.Content.Edges[I].B);
      Inc(Edges.Edges[N].Curve, Last * Sign(Edges.Edges[N].Curve));
    end;
  for I := 0 to High(Solid.Faces.Skip) do
  begin
    if not Solid.Faces.Skip[I] then Continue;
    Piece := Default(TPiece);
    Piece.Normal := Solid.Content.Faces[I].Normal;
    SetLength(Piece.Loops, Length(Solid.Content.Faces[I].Loops));
    for J := 0 to High(Piece.Loops) do
    begin
      SetLength(Piece.Loops[J], Length(Solid.Content.Faces[I].Loops[J]));
      for K := 0 to High(Piece.Loops[J]) do
        Piece.Loops[J][K] := PlaceOf(Solid.Content.Faces[I].Loops[J][K]);
    end;
    Piece.Space := SpaceOf(Solid.Content, CutFace(Solid.Content, I));
    Piece.Sources[Which] := I;
    Piece.Sources[1 - Which] := -1;
    Piece.Before[Which] := Solid.Outward[I] < 0;
    Piece.Behind[Which] := Solid.Outward[I] > 0;
    Insert(Piece, Pieces, Length(Pieces));
  end;
end;

function Belongs(Rule: TRule; const Sides: array of Boolean): Boolean;
begin
  case Rule of
    ruBoth: Result := Sides[0] and Sides[1];
    ruAny: Result := Sides[0] or Sides[1];
    ruSecondOnly: Result := Sides[1] and not Sides[0];
  else
    Result := Sides[0] and not Sides[1];
  end;
end;

function VolumeOf(const Pieces: array of TPiece; Rule: TRule): Double;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to High(Pieces) do
    if Belongs(Rule, Pieces[I].Before) <> Belongs(Rule, Pieces[I].Behind) then
      if Belongs(Rule, Pieces[I].Behind) then
        Result := Result + Pieces[I].Space / 6
      else
        Result := Result - Pieces[I].Space / 6;
end;

{ Leaves out the faces around hollow spaces: those that enclose less than nothing }
procedure FillHollows(var Content: TSketchContent);
var
  Groups: TIndexes;
  Spaces: array of Double;
  Beside: TIndexLists;
  I, J: Integer;

  function GroupOf(Face: Integer): Integer;
  begin
    while Groups[Face] <> Face do
      Face := Groups[Face];
    Result := Face;
  end;

begin
  Groups := nil;
  Spaces := nil;
  SetLength(Groups, Length(Content.Faces));
  SetLength(Spaces, Length(Content.Faces));
  for I := 0 to High(Groups) do
  begin
    Groups[I] := I;
    Spaces[I] := 0;
  end;
  Beside := FacesOfEdges(Content);
  for I := 0 to High(Beside) do
    for J := 1 to High(Beside[I]) do
      Groups[GroupOf(Beside[I][J])] := GroupOf(Beside[I][0]);
  for I := 0 to High(Groups) do
    Spaces[GroupOf(I)] := Spaces[GroupOf(I)] + SpaceOf(Content, CutFace(Content, I));
  for I := High(Groups) downto 0 do
    if Spaces[GroupOf(I)] < 0 then
      Content.Faces[I].Dead := True;
end;

{ The body that a rule leaves. The first Count points are those that can be of no use now. }
function BuildBody(const Edges: TSketchContent; Count: Integer; const Pieces: array of TPiece;
  const Solids: array of TSolid; Rule: TRule; Fills: Boolean; EdgePaint: Integer;
  out Body: TSketchContent): Boolean;
var
  Model: TSketchModel;
  State: TSketchState;
  { For each face the body that it comes from }
  Origins: TIndexes;
  Beside: TIndexLists;
  Useless: TIndexes;
  I, N, Which, Source: Integer;
  IsBehind: Boolean;
  Outside: Double;
  Paint: TFacePaint;

  function Reversed(const Loops: TLoops): TLoops;
  var
    L, M: Integer;
  begin
    Result := nil;
    SetLength(Result, Length(Loops));
    for L := 0 to High(Loops) do
    begin
      SetLength(Result[L], Length(Loops[L]));
      for M := 0 to High(Loops[L]) do
        Result[L][M] := Loops[L][High(Loops[L]) - M];
    end;
  end;

  { A line that was drawn on a flat side stays there. }
  function WasThere(const P: TVector3): Boolean;
  var
    L, M: Integer;
  begin
    for L := 0 to High(Solids) do
      for M := 0 to High(Solids[L].FlatLines) do
        if DistanceToLine(P, Solids[L].FlatLines[M].A, Solids[L].FlatLines[M].B) <=
          SamePoint * 2 then Exit(True);
    Result := False;
  end;

begin
  Result := False;
  Body := Default(TSketchContent);
  Body.Points := Edges.Points;
  Body.Edges := Copy(Edges.Edges);
  for I := 0 to High(Body.Edges) do
    if Body.Edges[I].Paint = 0 then
      Body.Edges[I].Paint := EdgePaint
    else
      Dec(Body.Edges[I].Paint);
  Origins := nil;
  for I := 0 to High(Pieces) do
  begin
    IsBehind := Belongs(Rule, Pieces[I].Behind);
    if IsBehind = Belongs(Rule, Pieces[I].Before) then Continue;
    { What is cut keeps its look where both have a face. }
    Which := Ord(Rule = ruSecondOnly);
    if Pieces[I].Sources[Which] < 0 then Which := 1 - Which;
    Source := Pieces[I].Sources[Which];
    Outside := Solids[Which].Outward[Source];
    N := Length(Body.Faces);
    SetLength(Body.Faces, N + 1);
    Body.Faces[N] := Default(TSketchFace);
    Body.Faces[N].Normal := Pieces[I].Normal;
    Body.Faces[N].Loops := Pieces[I].Loops;
    if not IsBehind then
    begin
      Body.Faces[N].Normal := Scale3(Pieces[I].Normal, -1);
      Body.Faces[N].Loops := Reversed(Pieces[I].Loops);
    end;
    { Outside it looks as the body did outside, also in a hole that it leaves. }
    Paint := Solids[Which].Content.Faces[Source].Paint;
    Body.Faces[N].Paint := Paint;
    if Outside < 0 then
    begin
      Body.Faces[N].Paint.Front := Paint.Back;
      Body.Faces[N].Paint.FrontMap := Paint.BackMap;
      Body.Faces[N].Paint.Back := Paint.Front;
      Body.Faces[N].Paint.BackMap := Paint.FrontMap;
      Body.Faces[N].Paint.FrontProjected := Paint.BackProjected;
      Body.Faces[N].Paint.BackProjected := Paint.FrontProjected;
    end;
    Body.Faces[N].Hidden := Solids[Which].Content.Faces[Source].Hidden;
    Body.Faces[N].HiddenIn := Solids[Which].Content.Faces[Source].HiddenIn;
    Insert(Which, Origins, N);
  end;
  if Body.Faces = nil then Exit;
  if Fills then FillHollows(Body);

  Beside := FacesOfEdges(Body);
  Useless := nil;
  for I := 0 to High(Body.Edges) do
  begin
    N := Length(Beside[I]);
    { Where two parts of the body only touch there are four. }
    if Odd(N) then Exit;
    if N = 0 then Body.Edges[I].Dead := True;
    if Body.Edges[I].Dead then Continue;
    if (N > 2) or (Origins[Beside[I][0]] <> Origins[Beside[I][1]]) then
    begin
      Body.Edges[I].Soft := False;
      Body.Edges[I].Smooth := False;
    end;
    if N > 2 then Continue;
    if (Dot3(Body.Faces[Beside[I][0]].Normal, Body.Faces[Beside[I][1]].Normal) > 0) and
      IsFlat(Body.Faces[Beside[I][0]].Normal, Body.Faces[Beside[I][1]].Normal) and
      (Body.Faces[Beside[I][0]].Paint.Front = Body.Faces[Beside[I][1]].Paint.Front) and
      (Body.Faces[Beside[I][0]].Paint.Back = Body.Faces[Beside[I][1]].Paint.Back) and
      (Body.Faces[Beside[I][0]].Paint.Tag = Body.Faces[Beside[I][1]].Paint.Tag) and
      not WasThere(Scale3(Add3(Body.Points[Body.Edges[I].A],
      Body.Points[Body.Edges[I].B]), 0.5)) then
      Insert(I, Useless, Length(Useless));
  end;

  State := Default(TSketchState);
  State.Points := Body.Points;
  State.Edges := Body.Edges;
  State.Faces := Body.Faces;
  for I := 0 to High(Body.Edges) do
    State.LastCurve := Max(State.LastCurve, Abs(Body.Edges[I].Curve));
  Model := TSketchModel.Create;
  try
    Model.Assign(State);
    Model.BeginChange;
    for I := 0 to High(Useless) do
      Model.EraseEdge(Useless[I]);
    Model.JoinEdges(Count);
    Model.EndChange;
    Body := Model.Content;
  finally
    Model.Free;
  end;
  Beside := FacesOfEdges(Body);
  for I := 0 to High(Beside) do
    if Odd(Length(Beside[I])) or (Beside[I] = nil) then Exit;
  Result := True;
end;

{ With one more than the number of the material at each edge. So those that are new have zero. }
function Counted(const Content: TSketchContent): TSketchContent;
var
  I: Integer;
begin
  Result := Content;
  Result.Edges := Copy(Content.Edges);
  for I := 0 to High(Result.Edges) do Inc(Result.Edges[I].Paint);
end;

function CombineContents(const First, Second: TSketchContent; Tool: TSolidTool;
  out Results: TSketchContents; FirstPaint, SecondPaint: Integer): TSolidAnswer;
var
  Solids: array[0..1] of TSolid;
  Model: TSketchModel;
  Pieces: TArray<TPiece>;
  Edges: TSketchContent;
  Common, All: Double;
  Count: Integer;

  function Add(Rule: TRule; Fills: Boolean = False): Boolean;
  var
    Body: TSketchContent;
    Paint: Integer;
  begin
    Paint := SecondPaint;
    if Rule = ruSecondOnly then Paint := FirstPaint;
    Result := BuildBody(Edges, Count, Pieces, Solids, Rule, Fills, Paint, Body);
    if Result then
      Insert(Body, Results, Length(Results));
  end;

  { Whether so much is left that it is a body }
  function Leaves(Rule: TRule): Boolean;
  begin
    Result := VolumeOf(Pieces, Rule) > All * 1e-9;
  end;

begin
  Results := nil;
  if not ReadSolid(Counted(First), Solids[0]) or
    not ReadSolid(Counted(Second), Solids[1]) then
    Exit(saNoSolid);
  FindFar(Solids[0], Solids[1]);
  FindFar(Solids[1], Solids[0]);
  Model := TSketchModel.Create;
  try
    Model.BeginChange;
    Model.AddEdges(NearPart(Solids[0]));
    Model.AddEdges(NearPart(Solids[1]));
    MeetFaces(Model, Solids[0].Faces, Solids[1].Faces);
    Pieces := CutPieces(Model, Solids);
    Edges := Model.Content;
    Model.EndChange;
  finally
    Model.Free;
  end;
  Count := Length(Edges.Points);
  AddFar(Edges, Pieces, Solids[0], 0);
  AddFar(Edges, Pieces, Solids[1], 1);
  All := Solids[0].Volume + Solids[1].Volume;
  Common := VolumeOf(Pieces, ruBoth);
  { What is in both counts twice in the two bodies. If not, a face was lost. }
  if Abs(VolumeOf(Pieces, ruAny) + Common - All) > All * 1e-6 then Exit(saFailed);
  if (Common <= All * 1e-9) and not (Tool in [soShell, soUnion]) then Exit(saApart);
  Result := saFailed;
  case Tool of
    soShell: if not Add(ruAny, True) then Exit;
    soUnion: if not Add(ruAny) then Exit;
    soIntersect: if not Add(ruBoth) then Exit;
    { Nothing can be left of it. }
    soSubtract, soTrim: if Leaves(ruSecondOnly) and not Add(ruSecondOnly) then Exit;
  else
    if Leaves(ruFirstOnly) and not Add(ruFirstOnly) then Exit;
    if Leaves(ruSecondOnly) and not Add(ruSecondOnly) then Exit;
    if not Add(ruBoth) then Exit;
  end;
  Result := saDone;
end;

function CombinePlaces(Model: TSketchModel; First, Second: Integer;
  Tool: TSolidTool): TSolidAnswer;
const
  Names: array[TSolidTool] of string = ('외부 셸', '결합', '교차', '차이', '차이', '');
  SplitNames: array[0..2] of string = ('차이1', '차이2', '교차');
var
  Contents: array[0..1] of TSketchContent;
  Results: TSketchContents;
  Name: string;
  I, Place: Integer;

  procedure AddNotes(const Content: TSketchContent);
  begin
    Results[0].Guides := Concat(Results[0].Guides, Content.Guides);
    Results[0].Sizes := Concat(Results[0].Sizes, Content.Sizes);
  end;

begin
  Contents[0] := Model.PlacedContent(First, False);
  Contents[1] := Model.PlacedContent(Second, False);
  Result := CombineContents(Contents[0], Contents[1], Tool, Results, Model.Places[First].Paint,
    Model.Places[Second].Paint);
  if Result <> saDone then Exit;
  if Results <> nil then
  begin
    if Tool <> soTrim then AddNotes(Contents[0]);
    AddNotes(Contents[1]);
  end;
  Model.SelectNone;
  Place := -1;
  for I := 0 to High(Results) do
  begin
    Name := Names[Tool];
    if (Tool = soSplit) and (Length(Results) = 3) then
      Name := SplitNames[I]
    else if Tool = soSplit then
      Name := '분할';
    Place := Model.AddGroup(Name, Results[I]);
    Model.NamePlace(Place, Name);
  end;
  Model.SelectNone;
  Model.ErasePlace(Second);
  if Tool <> soTrim then
    Model.ErasePlace(First);
  if Tool = soTrim then
    Model.SelectPlace(First, True)
  else if Tool in [soShell, soUnion, soIntersect] then
    Model.SelectPlace(Place, True);
end;

end.
