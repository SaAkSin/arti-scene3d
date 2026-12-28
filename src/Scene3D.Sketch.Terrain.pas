{ Ground: a surface that has one height at each place. It is made from contour lines or from a
  level grid, and can be raised, flattened below a house, and get roads and paths drawn on it.
  Everything here works with the contents of a model and needs no screen. }
unit Scene3D.Sketch.Terrain;

{$mode delphi}{$H+}

interface

uses
  Math, Scene3D.Geometry, Scene3D.Sketch.Model, Scene3D.Sketch.Tin;

const
  { A grid has not more fields than this. }
  MaxGridFields = 40000;

type
  TOutlines = array of TVectors;
  TFlags = array of Boolean;

  TTerrain = class
  private
    FContent: TSketchContent;
    { Which way the faces of the ground look, 1 or -1 }
    FSide: Integer;
    { For each face, whether it belongs to the ground }
    FGround: TFlags;
    { The edges at the lower one of their points: the first one and the ones after it }
    FFirst, FNext: array of Integer;
    FDead: array of Boolean;
    { For each edge the new points on it, from A to B }
    FSplits: TIndexLists;
    procedure FindEdges;
    function EdgeOf(A, B: Integer): Integer;
    function NeedEdge(A, B: Integer; Soft: Boolean): Integer;
    { An edge that is seen }
    procedure ShowEdge(A, B: Integer);
    function AddFace(const Loop: array of Integer; const Paint: TFacePaint): Integer;
    { Replaces a face with triangles }
    procedure CutUp(Face: Integer);
    { All faces of the ground }
    procedure CutAll;
    { Takes away the faces that are marked, and edges and points that nothing needs any more }
    procedure Clean;
    procedure MarkDead(Face: Integer);
    { The points that the ground has }
    function GroundPoints: TFlags;
    { Gives the points other places. Faces around a moved one become triangles. }
    procedure MovePoints(const Moved: TFlags; const Places: TVectors);
    { The point at a place, or -1 }
    function PointAt(const P: TVector3; Reach: Double): Integer;
    { The edge of the ground at a place, or -1, and how far along it the place is }
    function EdgeNear(const P: TVector3; Reach: Double; out Along: Double): Integer;
    { Gives an edge another point between its ends, or finds the one that is there }
    function SplitPoint(Edge: Integer; At: Double): Integer;
    { The outline of a face with the points that its edges have got }
    function RingOf(const Loop: TIndexes): TIndexes;
    { Makes the parts of the edges with new points, and tells the other faces about them.
      The faces of the ground have to be replaced by then. }
    procedure FinishSplits;
    { Draws lines over the ground from point to point. Passed gets the points of the ground
      on each way. False when a part of a way is beside the ground. The faces that are cut
      are marked for Clean. }
    function DrawOver(const Ways: TOutlines; out Passed: TIndexLists): Boolean;
    function FindFlipEdge(const P: TVector3; out Edge, First, Second: Integer): Boolean;
  public
    { Face is one of the ground, and tells which side of it is above. Without one it is what
      looks up. }
    constructor Create(const Content: TSketchContent; Face: Integer = -1);
    { Raises or lowers what is closer to the center than the radius, less at the rim. With more
      centers the closest one counts. }
    procedure Lift(const Center: TVector3; Radius, Height: Double); overload;
    procedure Lift(const Centers: TVectors; Radius, Height: Double); overload;
    { The points of the edges and faces of the ground that are selected }
    function SelectedPoints: TVectors;
    { The corner or the place on an edge that is not further from P than Reach, or else P }
    function NearPlace(const P: TVector3; Reach: Double): TVector3;
    { Raises or lowers only one point of the ground, which it gets when there is none }
    procedure Pull(const P: TVector3; Height: Double);
    { Makes a level place with the outlines at the height of Level, and slopes around it that
      are as wide as Margin. False when that goes beyond the ground. }
    function Stamp(const Outlines: TOutlines; Level, Margin: Double): Boolean;
    { Draws lines on the ground, straight above or below where they are. False when nothing
      of them is over the ground. }
    function Drape(const Lines: TSketchContent): Boolean;
    { Cuts the triangles of the ground into smaller ones. With OnlySelected it is only what
      is selected and what has to fit to it. }
    procedure Refine(OnlySelected: Boolean);
    { Turns the edge between two triangles that is closest to a point. False when there is
      none that can be turned. }
    function Flip(const P: TVector3): Boolean;
    { The ends of the edge that Flip would turn }
    function FindFlip(const P: TVector3; out A, B: TVector3): Boolean;
    function HeightAt(X, Y: Double; out Z: Double): Boolean;
    property Content: TSketchContent read FContent;
  end;

{ The ground between contour lines. It is empty when they are all at one place. }
function ContourTerrain(const Lines: TSketchContent): TSketchContent;
{ A level grid from the origin with as many whole fields as there is place for, at least one }
function GridTerrain(Width, Depth, Step: Double): TSketchContent;
{ Where a body stands on the ground: the outlines of its lowest faces, or of all selected
  faces. They go around against the clock, and have no holes. }
function FindFootprint(const Content: TSketchContent; OnlySelected: Boolean): TOutlines;
{ The outline further outside. One that does not fit is replaced by a simpler one. }
function GrownOutline(const Outlines: TOutlines; Margin: Double): TVectors;

implementation

const
  { Closer places are the same one. }
  Near = 0.02;

function PlanSide(const A, B, C: TVector3): Double;
begin
  Result := (B.X - A.X) * (C.Y - A.Y) - (B.Y - A.Y) * (C.X - A.X);
end;

function PlanLength(const A, B: TVector3): Double;
begin
  Result := Sqrt(Sqr(B.X - A.X) + Sqr(B.Y - A.Y));
end;

function PlanArea(const P: TVectors): Double;
var
  I: Integer;
begin
  Result := 0;
  for I := 1 to High(P) - 1 do
    Result := Result + PlanSide(P[0], P[I], P[I + 1]) / 2;
end;

function IsInPlan(const Loop: TVectors; X, Y: Double): Boolean;
var
  I, J: Integer;
begin
  Result := False;
  J := High(Loop);
  for I := 0 to High(Loop) do
  begin
    if ((Loop[I].Y > Y) <> (Loop[J].Y > Y)) and (X < (Loop[J].X - Loop[I].X) *
      (Y - Loop[I].Y) / (Loop[J].Y - Loop[I].Y) + Loop[I].X) then
      Result := not Result;
    J := I;
  end;
end;

procedure AddIndex(var List: TIndexes; Value: Integer);
begin
  SetLength(List, Length(List) + 1);
  List[High(List)] := Value;
end;

procedure AddVector(var List: TVectors; const P: TVector3);
begin
  SetLength(List, Length(List) + 1);
  List[High(List)] := P;
end;

constructor TTerrain.Create(const Content: TSketchContent; Face: Integer);
var
  I: Integer;
begin
  inherited Create;
  FContent := Content;
  FContent.Points := System.Copy(Content.Points);
  FContent.Edges := System.Copy(Content.Edges);
  FContent.Faces := System.Copy(Content.Faces);
  FSide := 1;
  if (Face >= 0) and (Content.Faces[Face].Normal.Z < 0) then FSide := -1;
  SetLength(FGround, Length(FContent.Faces));
  for I := 0 to High(FGround) do
    FGround[I] := FContent.Faces[I].Normal.Z * FSide > 1e-4;
  FindEdges;
end;

procedure TTerrain.FindEdges;
var
  I, A: Integer;
begin
  SetLength(FFirst, Length(FContent.Points));
  for I := 0 to High(FFirst) do FFirst[I] := -1;
  SetLength(FNext, Length(FContent.Edges));
  for I := 0 to High(FContent.Edges) do
  begin
    A := Min(FContent.Edges[I].A, FContent.Edges[I].B);
    FNext[I] := FFirst[A];
    FFirst[A] := I;
  end;
end;

function TTerrain.EdgeOf(A, B: Integer): Integer;
begin
  Result := -1;
  if Min(A, B) > High(FFirst) then Exit;
  Result := FFirst[Min(A, B)];
  while (Result >= 0) and
    (FContent.Edges[Result].A + FContent.Edges[Result].B <> A + B) do
    Result := FNext[Result];
end;

function TTerrain.NeedEdge(A, B: Integer; Soft: Boolean): Integer;
var
  I: Integer;
begin
  Result := EdgeOf(A, B);
  if Result >= 0 then Exit;
  I := Length(FFirst);
  if I < Length(FContent.Points) then
  begin
    SetLength(FFirst, Length(FContent.Points));
    for I := I to High(FFirst) do FFirst[I] := -1;
  end;
  Result := Length(FContent.Edges);
  SetLength(FContent.Edges, Result + 1);
  SetLength(FNext, Result + 1);
  FContent.Edges[Result] := Default(TSketchEdge);
  FContent.Edges[Result].A := A;
  FContent.Edges[Result].B := B;
  FContent.Edges[Result].Soft := Soft;
  FContent.Edges[Result].Smooth := Soft;
  FNext[Result] := FFirst[Min(A, B)];
  FFirst[Min(A, B)] := Result;
end;

procedure TTerrain.ShowEdge(A, B: Integer);
var
  Edge: Integer;
begin
  Edge := NeedEdge(A, B, False);
  FContent.Edges[Edge].Soft := False;
  FContent.Edges[Edge].Smooth := False;
end;

{ The loop goes against the clock when it is seen from above. }
function TTerrain.AddFace(const Loop: array of Integer; const Paint: TFacePaint): Integer;
var
  I: Integer;
  Points: TIndexes;
begin
  Points := nil;
  SetLength(Points, Length(Loop));
  for I := 0 to High(Loop) do
    if FSide > 0 then
      Points[I] := Loop[I]
    else
      Points[I] := Loop[High(Loop) - I];
  Result := Length(FContent.Faces);
  SetLength(FContent.Faces, Result + 1);
  SetLength(FGround, Result + 1);
  FGround[Result] := True;
  FContent.Faces[Result] := Default(TSketchFace);
  SetLength(FContent.Faces[Result].Loops, 1);
  FContent.Faces[Result].Loops[0] := Points;
  FContent.Faces[Result].Paint := Paint;
  FContent.Faces[Result].Normal := Normalize3(Cross3(
    Sub3(FContent.Points[Points[1]], FContent.Points[Points[0]]),
    Sub3(FContent.Points[Points[2]], FContent.Points[Points[0]])));
end;

procedure TTerrain.CutUp(Face: Integer);
var
  Parts: TIndexes;
  Old: TSketchFace;
  Triangle: TIndexes;
  I, K, Place: Integer;
begin
  Old := FContent.Faces[Face];
  if (Length(Old.Loops) = 1) and (Length(Old.Loops[0]) = 3) then Exit;
  Parts := CutFace(FContent, Face);
  for I := 0 to Length(Parts) div 3 - 1 do
  begin
    Triangle := nil;
    SetLength(Triangle, 3);
    for K := 0 to 2 do
      Triangle[K] := Parts[I * 3 + K];
    Place := Face;
    if I > 0 then
    begin
      Place := Length(FContent.Faces);
      SetLength(FContent.Faces, Place + 1);
      SetLength(FGround, Place + 1);
    end;
    FContent.Faces[Place] := Old;
    FContent.Faces[Place].Loops := nil;
    SetLength(FContent.Faces[Place].Loops, 1);
    FContent.Faces[Place].Loops[0] := Triangle;
    FGround[Place] := FGround[Face];
    for K := 0 to 2 do
      NeedEdge(Triangle[K], Triangle[(K + 1) mod 3], True);
  end;
end;

procedure TTerrain.CutAll;
var
  I: Integer;
begin
  for I := 0 to High(FContent.Faces) do
    if FGround[I] then CutUp(I);
end;

procedure TTerrain.Clean;
var
  Lost, Needed, Used: array of Boolean;
  Places: TIndexes;
  I, J, K, N: Integer;
  Loops: TLoops;
begin
  { Edges that only had faces that are gone }
  Lost := nil;
  Needed := nil;
  SetLength(Lost, Length(FContent.Edges));
  SetLength(Needed, Length(FContent.Edges));
  for I := 0 to High(FContent.Faces) do
    for J := 0 to High(FContent.Faces[I].Loops) do
      with FContent.Faces[I] do
        for K := 0 to High(Loops[J]) do
        begin
          N := EdgeOf(Loops[J][K], Loops[J][(K + 1) mod Length(Loops[J])]);
          if N < 0 then Continue;
          if (I <= High(FDead)) and FDead[I] then
            Lost[N] := True
          else
            Needed[N] := True;
        end;
  N := 0;
  for I := 0 to High(FContent.Faces) do
    if (I > High(FDead)) or not FDead[I] then
    begin
      FContent.Faces[N] := FContent.Faces[I];
      FGround[N] := FGround[I];
      Inc(N);
    end;
  SetLength(FContent.Faces, N);
  SetLength(FGround, N);
  Used := nil;
  SetLength(Used, Length(FContent.Points));
  N := 0;
  for I := 0 to High(FContent.Edges) do
    if not FContent.Edges[I].Dead and (not Lost[I] or Needed[I]) then
    begin
      FContent.Edges[N] := FContent.Edges[I];
      Used[FContent.Edges[N].A] := True;
      Used[FContent.Edges[N].B] := True;
      Inc(N);
    end;
  SetLength(FContent.Edges, N);
  Places := nil;
  SetLength(Places, Length(FContent.Points));
  N := 0;
  for I := 0 to High(FContent.Points) do
    if Used[I] then
    begin
      FContent.Points[N] := FContent.Points[I];
      Places[I] := N;
      Inc(N);
    end;
  SetLength(FContent.Points, N);
  for I := 0 to High(FContent.Edges) do
  begin
    FContent.Edges[I].A := Places[FContent.Edges[I].A];
    FContent.Edges[I].B := Places[FContent.Edges[I].B];
  end;
  for I := 0 to High(FContent.Faces) do
  begin
    Loops := nil;
    SetLength(Loops, Length(FContent.Faces[I].Loops));
    for J := 0 to High(Loops) do
    begin
      SetLength(Loops[J], Length(FContent.Faces[I].Loops[J]));
      for K := 0 to High(Loops[J]) do
        Loops[J][K] := Places[FContent.Faces[I].Loops[J][K]];
    end;
    FContent.Faces[I].Loops := Loops;
  end;
  FDead := nil;
  FSplits := nil;
  FindEdges;
end;

procedure TTerrain.MarkDead(Face: Integer);
begin
  if Length(FDead) < Length(FContent.Faces) then
    SetLength(FDead, Length(FContent.Faces));
  FDead[Face] := True;
end;

function TTerrain.HeightAt(X, Y: Double; out Z: Double): Boolean;
var
  Ray: TRay3;
  Way: Double;
  Box: TBox3;
  I: Integer;
  P, Q: TVector3;
  Size, Along: Double;
begin
  Box := ContentBox(FContent);
  Ray.Origin := Vector3(X, Y, Box.Max.Z + 1);
  Ray.Direction := Vector3(0, 0, -1);
  Ray.Ahead := Ray.Direction;
  Result := ContentFaceAt(FContent, Ray, Way) >= 0;
  Z := Ray.Origin.Z - Way;
  if Result then Exit;
  { Between two faces neither of them may be hit. }
  for I := 0 to High(FContent.Edges) do
  begin
    P := FContent.Points[FContent.Edges[I].A];
    Q := FContent.Points[FContent.Edges[I].B];
    Size := PlanLength(P, Q);
    if (Size <= Near) or (Abs(PlanSide(P, Q, Ray.Origin)) > Near * Size) then Continue;
    Along := ((X - P.X) * (Q.X - P.X) + (Y - P.Y) * (Q.Y - P.Y)) / Sqr(Size);
    if (Along < -Near / Size) or (Along > 1 + Near / Size) then Continue;
    Z := P.Z + (Q.Z - P.Z) * Along;
    Exit(True);
  end;
end;

function TTerrain.GroundPoints: TFlags;
var
  I, J, K: Integer;
begin
  Result := nil;
  SetLength(Result, Length(FContent.Points));
  for I := 0 to High(FContent.Faces) do
    if FGround[I] then
      with FContent.Faces[I] do
        for J := 0 to High(Loops) do
          for K := 0 to High(Loops[J]) do
            Result[Loops[J][K]] := True;
end;

procedure TTerrain.MovePoints(const Moved: TFlags; const Places: TVectors);
var
  I: Integer;

  function IsMoved(const Face: TSketchFace): Boolean;
  var
    L, M: Integer;
  begin
    Result := True;
    for L := 0 to High(Face.Loops) do
      for M := 0 to High(Face.Loops[L]) do
        if Moved[Face.Loops[L][M]] then Exit;
    Result := False;
  end;

begin
  { What is upright stays flat. }
  for I := 0 to High(FContent.Faces) do
    if (Abs(FContent.Faces[I].Normal.Z) > 1e-6) and IsMoved(FContent.Faces[I]) then
      CutUp(I);
  FContent.Points := Places;
  for I := 0 to High(FContent.Faces) do
    with FContent.Faces[I] do
      if (Abs(Normal.Z) > 1e-6) and IsMoved(FContent.Faces[I]) then
        Normal := Normalize3(Cross3(
          Sub3(FContent.Points[Loops[0][1]], FContent.Points[Loops[0][0]]),
          Sub3(FContent.Points[Loops[0][2]], FContent.Points[Loops[0][0]])));
end;

procedure TTerrain.Lift(const Center: TVector3; Radius, Height: Double);
begin
  Lift([Center], Radius, Height);
end;

procedure TTerrain.Lift(const Centers: TVectors; Radius, Height: Double);
var
  Raised, Moved: TFlags;
  I, J: Integer;
  Way: Double;
  Lifted: TVectors;
begin
  if Radius <= 0 then Exit;
  Raised := GroundPoints;
  Moved := nil;
  SetLength(Moved, Length(FContent.Points));
  Lifted := System.Copy(FContent.Points);
  for I := 0 to High(Raised) do
  begin
    if not Raised[I] then Continue;
    Way := Radius;
    for J := 0 to High(Centers) do
      Way := Min(Way, PlanLength(FContent.Points[I], Centers[J]));
    if Way >= Radius then Continue;
    Moved[I] := True;
    Lifted[I].Z := Lifted[I].Z + Height * (1 + Cos(Pi * Way / Radius)) / 2;
  end;
  MovePoints(Moved, Lifted);
end;

function TTerrain.SelectedPoints: TVectors;
var
  Ground, Taken: TFlags;
  I, J, K: Integer;
begin
  Result := nil;
  Ground := GroundPoints;
  Taken := nil;
  SetLength(Taken, Length(Ground));
  for I := 0 to High(FContent.Faces) do
    if FContent.Faces[I].Selected then
      for J := 0 to High(FContent.Faces[I].Loops) do
        for K := 0 to High(FContent.Faces[I].Loops[J]) do
          Taken[FContent.Faces[I].Loops[J][K]] := True;
  for I := 0 to High(FContent.Edges) do
    if FContent.Edges[I].Selected then
    begin
      Taken[FContent.Edges[I].A] := True;
      Taken[FContent.Edges[I].B] := True;
    end;
  for I := 0 to High(Taken) do
    if Taken[I] and Ground[I] then AddVector(Result, FContent.Points[I]);
end;

function TTerrain.PointAt(const P: TVector3; Reach: Double): Integer;
var
  Ground: TFlags;
  I: Integer;
  Way: Double;
begin
  Result := -1;
  Ground := GroundPoints;
  for I := 0 to High(Ground) do
  begin
    if not Ground[I] then Continue;
    Way := Length3(Sub3(FContent.Points[I], P));
    if Way > Reach then Continue;
    Reach := Way;
    Result := I;
  end;
end;

function TTerrain.EdgeNear(const P: TVector3; Reach: Double; out Along: Double): Integer;
var
  I, J, K, Edge: Integer;
  A, B: TVector3;
  Way, At: Double;
begin
  Result := -1;
  Along := 0;
  for I := 0 to High(FContent.Faces) do
  begin
    if not FGround[I] then Continue;
    for J := 0 to High(FContent.Faces[I].Loops) do
      for K := 0 to High(FContent.Faces[I].Loops[J]) do
      begin
        with FContent.Faces[I] do
          Edge := EdgeOf(Loops[J][K], Loops[J][(K + 1) mod Length(Loops[J])]);
        if Edge < 0 then Continue;
        A := FContent.Points[FContent.Edges[Edge].A];
        B := Sub3(FContent.Points[FContent.Edges[Edge].B], A);
        At := EnsureRange(Dot3(Sub3(P, A), B) / Max(1e-9, Dot3(B, B)), 0, 1);
        Way := Length3(Sub3(Add3(A, Scale3(B, At)), P));
        if Way > Reach then Continue;
        Reach := Way;
        Result := Edge;
        Along := At;
      end;
  end;
end;

function TTerrain.NearPlace(const P: TVector3; Reach: Double): TVector3;
var
  I: Integer;
  Along: Double;
begin
  Result := P;
  I := PointAt(P, Reach);
  if I >= 0 then Exit(FContent.Points[I]);
  I := EdgeNear(P, Reach, Along);
  if I < 0 then Exit;
  Result := Add3(FContent.Points[FContent.Edges[I].A],
    Scale3(Sub3(FContent.Points[FContent.Edges[I].B], FContent.Points[FContent.Edges[I].A]),
    Along));
end;

function TTerrain.SplitPoint(Edge: Integer; At: Double): Integer;
var
  I, J: Integer;
  A, B, P: TVector3;
begin
  if Length(FSplits) < Length(FContent.Edges) then
    SetLength(FSplits, Length(FContent.Edges));
  A := FContent.Points[FContent.Edges[Edge].A];
  B := FContent.Points[FContent.Edges[Edge].B];
  P := Add3(A, Scale3(Sub3(B, A), At));
  I := 0;
  while I < Length(FSplits[Edge]) do
  begin
    if PlanLength(FContent.Points[FSplits[Edge][I]], P) <= Near then
      Exit(FSplits[Edge][I]);
    if PlanLength(FContent.Points[FSplits[Edge][I]], A) > PlanLength(P, A) then Break;
    Inc(I);
  end;
  Result := Length(FContent.Points);
  AddVector(FContent.Points, P);
  AddIndex(FSplits[Edge], Result);
  for J := High(FSplits[Edge]) downto I + 1 do
    FSplits[Edge][J] := FSplits[Edge][J - 1];
  FSplits[Edge][I] := Result;
end;

function TTerrain.RingOf(const Loop: TIndexes): TIndexes;
var
  I, J, Edge: Integer;
begin
  Result := nil;
  for I := 0 to High(Loop) do
  begin
    AddIndex(Result, Loop[I]);
    Edge := EdgeOf(Loop[I], Loop[(I + 1) mod Length(Loop)]);
    if (Edge < 0) or (Edge > High(FSplits)) then Continue;
    if FContent.Edges[Edge].A = Loop[I] then
      for J := 0 to High(FSplits[Edge]) do
        AddIndex(Result, FSplits[Edge][J])
    else
      for J := High(FSplits[Edge]) downto 0 do
        AddIndex(Result, FSplits[Edge][J]);
  end;
end;

procedure TTerrain.FinishSplits;
var
  I, J, New, Last, Part: Integer;
  Loops: TLoops;
  Old: TSketchEdge;
begin
  for I := 0 to High(FContent.Faces) do
  begin
    if (I <= High(FDead)) and FDead[I] then Continue;
    Loops := nil;
    SetLength(Loops, Length(FContent.Faces[I].Loops));
    for J := 0 to High(Loops) do
      Loops[J] := RingOf(FContent.Faces[I].Loops[J]);
    FContent.Faces[I].Loops := Loops;
  end;
  for I := 0 to High(FSplits) do
  begin
    if FSplits[I] = nil then Continue;
    Old := FContent.Edges[I];
    Last := Old.A;
    for J := 0 to Length(FSplits[I]) do
    begin
      if J < Length(FSplits[I]) then New := FSplits[I][J] else New := Old.B;
      Part := NeedEdge(Last, New, Old.Soft);
      with FContent.Edges[Part] do
      begin
        { It can have become a line that is seen. }
        Soft := Soft and Old.Soft;
        Smooth := Smooth and Old.Smooth;
        Hidden := Old.Hidden;
        Tag := Old.Tag;
        Off := Old.Off;
        Pattern := Old.Pattern;
        Paint := Old.Paint;
        Curve := Old.Curve;
      end;
      Last := New;
    end;
    { The whole one has no faces any more, or was only a line. }
    FContent.Edges[I].Dead := True;
  end;
  FSplits := nil;
end;

function TTerrain.DrawOver(const Ways: TOutlines; out Passed: TIndexLists): Boolean;
type
  THit = record
    At: Double;
    Point: Integer;
  end;
var
  Low, High_: TVector3;
  { The edges and corners of the ground there }
  Ground, GroundEdges, Corners: TIndexes;
  { The new points inside of each triangle, and the ends of lines in it }
  Inner, Lines: TIndexLists;
  Hits: array of THit;
  I, J, K, N, Edge, P, Count: Integer;
  Seen: array of Boolean;

  procedure Hit(At: Double; Point: Integer);
  var
    M: Integer;
  begin
    for M := 0 to High(Hits) do
      if Hits[M].Point = Point then Exit;
    SetLength(Hits, Length(Hits) + 1);
    M := High(Hits);
    while (M > 0) and (Hits[M - 1].At > At) do
    begin
      Hits[M] := Hits[M - 1];
      Dec(M);
    end;
    Hits[M].At := At;
    Hits[M].Point := Point;
  end;

  { The place of a point along a way, and how far it is beside it }
  procedure Measure(const Q, A, B: TVector3; out Along, Aside: Double);
  var
    Size: Double;
  begin
    Size := Max(1e-9, PlanLength(A, B));
    Along := ((Q.X - A.X) * (B.X - A.X) + (Q.Y - A.Y) * (B.Y - A.Y)) / Size;
    Aside := PlanSide(A, B, Q) / Size;
  end;

  { The end of a way: at a corner, on an edge or inside of a triangle }
  function EndPoint(const Q: TVector3): Integer;
  var
    M, L, T: Integer;
    Along, Aside, Size: Double;
    A, B, C, S: TVector3;
  begin
    for M := 0 to High(Corners) do
      if PlanLength(FContent.Points[Corners[M]], Q) <= Near then Exit(Corners[M]);
    for M := 0 to High(GroundEdges) do
      with FContent.Edges[GroundEdges[M]] do
      begin
        Measure(Q, FContent.Points[A], FContent.Points[B], Along, Aside);
        Size := PlanLength(FContent.Points[A], FContent.Points[B]);
        if (Abs(Aside) <= Near) and (Along > 0) and (Along < Size) then
          Exit(SplitPoint(GroundEdges[M], Along / Size));
      end;
    for M := 0 to High(Ground) do
    begin
      T := Ground[M];
      A := FContent.Points[FContent.Faces[T].Loops[0][0]];
      B := FContent.Points[FContent.Faces[T].Loops[0][1]];
      C := FContent.Points[FContent.Faces[T].Loops[0][2]];
      if (PlanSide(A, B, Q) * FSide <= 0) or (PlanSide(B, C, Q) * FSide <= 0) or
        (PlanSide(C, A, Q) * FSide <= 0) then Continue;
      for L := 0 to High(Inner[T]) do
        if PlanLength(FContent.Points[Inner[T][L]], Q) <= Near then Exit(Inner[T][L]);
      S := Q;
      S.Z := A.Z - ((Q.X - A.X) * FContent.Faces[T].Normal.X +
        (Q.Y - A.Y) * FContent.Faces[T].Normal.Y) / FContent.Faces[T].Normal.Z;
      Result := Length(FContent.Points);
      AddVector(FContent.Points, S);
      AddIndex(Inner[T], Result);
      Exit;
    end;
    Result := -1;
  end;

  function HasPoint(Face, Point: Integer): Boolean;
  var
    Ring: TIndexes;
    M: Integer;
  begin
    Result := True;
    for M := 0 to High(Inner[Face]) do
      if Inner[Face][M] = Point then Exit;
    Ring := RingOf(FContent.Faces[Face].Loops[0]);
    for M := 0 to High(Ring) do
      if Ring[M] = Point then Exit;
    Result := False;
  end;

  { A line from one point to the next one, when a triangle has both }
  function Join(A, B: Integer; const Q: TVector3): Boolean;
  var
    M: Integer;
    Box: TBox3;
  begin
    Result := False;
    for M := 0 to High(Ground) do
    begin
      Box.Clear;
      with FContent.Faces[Ground[M]] do
      begin
        Box.Include(FContent.Points[Loops[0][0]]);
        Box.Include(FContent.Points[Loops[0][1]]);
        Box.Include(FContent.Points[Loops[0][2]]);
      end;
      if (Q.X < Box.Min.X - 1) or (Q.X > Box.Max.X + 1) or (Q.Y < Box.Min.Y - 1) or
        (Q.Y > Box.Max.Y + 1) then Continue;
      if not HasPoint(Ground[M], A) or not HasPoint(Ground[M], B) then Continue;
      AddIndex(Lines[Ground[M]], A);
      AddIndex(Lines[Ground[M]], B);
      Result := True;
      { Both triangles beside an edge get it, which does no harm. }
    end;
  end;

  procedure Follow(const A, B: TVector3; var Way: TIndexes);
  var
    M, L, First, Second: Integer;
    Along, Aside, Along2, Aside2, Size, At: Double;
  begin
    Hits := nil;
    Size := PlanLength(A, B);
    if Size <= Near then Exit;
    First := EndPoint(A);
    Second := EndPoint(B);
    if First >= 0 then Hit(0, First);
    for M := 0 to High(Corners) do
    begin
      Measure(FContent.Points[Corners[M]], A, B, Along, Aside);
      if (Abs(Aside) <= Near) and (Along > 0) and (Along < Size) then
        Hit(Along, Corners[M]);
    end;
    for M := 0 to High(GroundEdges) do
    begin
      L := GroundEdges[M];
      Measure(FContent.Points[FContent.Edges[L].A], A, B, Along, Aside);
      Measure(FContent.Points[FContent.Edges[L].B], A, B, Along2, Aside2);
      if (Abs(Aside) <= Near) or (Abs(Aside2) <= Near) or ((Aside > 0) = (Aside2 > 0)) then
        Continue;
      At := Aside / (Aside - Aside2);
      Along := Along + (Along2 - Along) * At;
      { What is at the ends is there already. }
      if (Along > Near) and (Along < Size - Near) then
        Hit(Along, SplitPoint(L, At));
    end;
    if Second >= 0 then Hit(Size, Second);
    if (First < 0) or (Second < 0) then Result := False;
    for M := 0 to High(Hits) do
    begin
      if (Way = nil) or (Way[High(Way)] <> Hits[M].Point) then
        AddIndex(Way, Hits[M].Point);
      if M = 0 then Continue;
      if not Join(Hits[M - 1].Point, Hits[M].Point,
        Scale3(Add3(FContent.Points[Hits[M - 1].Point], FContent.Points[Hits[M].Point]), 0.5))
      then
        Result := False
      else
        Inc(Count);
    end;
  end;

  procedure Rebuild(Face: Integer);
  var
    Ring, Numbers, Of_: TIndexes;
    Tin: TTin;
    Box: TBox3;
    M, L, A, B, C: Integer;
    Q, Start, Normal: TVector3;
    Paint: TFacePaint;
    Corner: array[0..2] of Integer;

    function Number(Point: Integer): Integer;
    begin
      Result := Tin.AddPoint(FContent.Points[Point]);
      while Length(Of_) <= Result do AddIndex(Of_, -1);
      if Of_[Result] < 0 then Of_[Result] := Point;
    end;

  begin
    Ring := RingOf(FContent.Faces[Face].Loops[0]);
    if (Length(Ring) = 3) and (Inner[Face] = nil) then
    begin
      for M := 0 to Length(Lines[Face]) div 2 - 1 do
        ShowEdge(Lines[Face][M * 2], Lines[Face][M * 2 + 1]);
      Exit;
    end;
    Box.Clear;
    for M := 0 to High(Ring) do Box.Include(FContent.Points[Ring[M]]);
    Paint := FContent.Faces[Face].Paint;
    Normal := FContent.Faces[Face].Normal;
    Start := FContent.Points[Ring[0]];
    Tin := TTin.Create(Box);
    try
      Of_ := nil;
      Numbers := nil;
      for M := 0 to High(Ring) do AddIndex(Numbers, Number(Ring[M]));
      for M := 0 to High(Inner[Face]) do Number(Inner[Face][M]);
      for M := 0 to High(Ring) do
        Tin.AddLine(Numbers[M], Numbers[(M + 1) mod Length(Ring)], lkBorder);
      for M := 0 to Length(Lines[Face]) div 2 - 1 do
        Tin.AddLine(Number(Lines[Face][M * 2]), Number(Lines[Face][M * 2 + 1]), lkLine);
      for M := Length(Of_) to Tin.NumPoints - 1 do AddIndex(Of_, -1);
      MarkDead(Face);
      for M := 0 to Tin.NumTriangles - 1 do
      begin
        if Tin.IsOutside(M) or (Tin.Depths[M] <> 1) then Continue;
        for L := 0 to 2 do
        begin
          C := Tin.Triangles[M].Corners[L];
          if Of_[C] < 0 then
          begin
            { Where two lines cross }
            Q := Tin.Points[C];
            Q.Z := Start.Z - ((Q.X - Start.X) * Normal.X + (Q.Y - Start.Y) * Normal.Y) /
              Normal.Z;
            Of_[C] := Length(FContent.Points);
            AddVector(FContent.Points, Q);
          end;
          Corner[L] := Of_[C];
        end;
        if (Corner[0] = Corner[1]) or (Corner[1] = Corner[2]) or (Corner[0] = Corner[2]) then
          Continue;
        L := AddFace(Corner, Paint);
        { The plane is the same as before, and more exact than that of a thin triangle. }
        FContent.Faces[L].Normal := Normal;
        for L := 0 to 2 do
        begin
          A := Corner[(L + 1) mod 3];
          B := Corner[(L + 2) mod 3];
          case Tin.Triangles[M].Lines[L] of
            lkNone: NeedEdge(A, B, True);
            lkLine: NeedEdge(A, B, False);
          end;
        end;
      end;
      { Lines along the rim are still a border there. }
      for M := 0 to Length(Lines[Face]) div 2 - 1 do
        for L := 0 to High(Ring) do
        begin
          A := Ring[L];
          B := Ring[(L + 1) mod Length(Ring)];
          if ((A = Lines[Face][M * 2]) and (B = Lines[Face][M * 2 + 1])) or
            ((B = Lines[Face][M * 2]) and (A = Lines[Face][M * 2 + 1])) then
            ShowEdge(A, B);
        end;
    finally
      Tin.Free;
    end;
  end;

  function IsNear(const Loop: TIndexes): Boolean;
  var
    M: Integer;
    Box: TBox3;
  begin
    Box.Clear;
    for M := 0 to High(Loop) do Box.Include(FContent.Points[Loop[M]]);
    Result := (Box.Min.X <= High_.X) and (Box.Max.X >= Low.X) and (Box.Min.Y <= High_.Y) and
      (Box.Max.Y >= Low.Y);
  end;

begin
  Result := True;
  Count := 0;
  Passed := nil;
  SetLength(Passed, Length(Ways));
  Low := Vector3(1e30, 1e30, 0);
  High_ := Vector3(-1e30, -1e30, 0);
  for I := 0 to High(Ways) do
    for J := 0 to High(Ways[I]) do
    begin
      Low.X := Min(Low.X, Ways[I][J].X - 1);
      Low.Y := Min(Low.Y, Ways[I][J].Y - 1);
      High_.X := Max(High_.X, Ways[I][J].X + 1);
      High_.Y := Max(High_.Y, Ways[I][J].Y + 1);
    end;
  for I := 0 to High(FContent.Faces) do
    if FGround[I] and IsNear(FContent.Faces[I].Loops[0]) then CutUp(I);
  Ground := nil;
  GroundEdges := nil;
  Corners := nil;
  Seen := nil;
  SetLength(Seen, Length(FContent.Edges));
  for I := 0 to High(FContent.Faces) do
  begin
    if not FGround[I] or not IsNear(FContent.Faces[I].Loops[0]) then Continue;
    AddIndex(Ground, I);
    for K := 0 to 2 do
    begin
      Edge := EdgeOf(FContent.Faces[I].Loops[0][K], FContent.Faces[I].Loops[0][(K + 1) mod 3]);
      if (Edge < 0) or Seen[Edge] then Continue;
      Seen[Edge] := True;
      AddIndex(GroundEdges, Edge);
    end;
  end;
  Seen := nil;
  SetLength(Seen, Length(FContent.Points));
  for I := 0 to High(Ground) do
    for K := 0 to 2 do
    begin
      P := FContent.Faces[Ground[I]].Loops[0][K];
      if Seen[P] then Continue;
      Seen[P] := True;
      AddIndex(Corners, P);
    end;
  Inner := nil;
  Lines := nil;
  SetLength(Inner, Length(FContent.Faces));
  SetLength(Lines, Length(FContent.Faces));
  SetLength(FSplits, Length(FContent.Edges));
  for I := 0 to High(Ways) do
    for J := 0 to High(Ways[I]) - 1 do
      Follow(Ways[I][J], Ways[I][J + 1], Passed[I]);
  N := High(FContent.Faces);
  for I := 0 to N do
    if FGround[I] and (I <= High(Inner)) and IsNear(FContent.Faces[I].Loops[0]) then
      Rebuild(I);
  FinishSplits;
  if Count = 0 then Result := False;
end;

function TTerrain.Drape(const Lines: TSketchContent): Boolean;
var
  Ways: TOutlines;
  Passed: TIndexLists;
  I, Before: Integer;
begin
  Ways := nil;
  for I := 0 to High(Lines.Edges) do
  begin
    if Lines.Edges[I].Dead or Lines.Edges[I].Soft or Lines.Edges[I].Hidden then Continue;
    SetLength(Ways, Length(Ways) + 1);
    AddVector(Ways[High(Ways)], Lines.Points[Lines.Edges[I].A]);
    AddVector(Ways[High(Ways)], Lines.Points[Lines.Edges[I].B]);
  end;
  Before := 0;
  DrawOver(Ways, Passed);
  for I := 0 to High(Passed) do
    if Length(Passed[I]) > 1 then Inc(Before);
  Clean;
  Result := Before > 0;
end;

function TTerrain.Stamp(const Outlines: TOutlines; Level, Margin: Double): Boolean;
var
  Ways: TOutlines;
  Passed: TIndexLists;
  Tin: TTin;
  Box: TBox3;
  I, J, K, C, First: Integer;
  Of_, Numbers, Pad: TIndexes;
  Corner: array[0..2] of Integer;
  P, Q, R: TVector3;
  Paint: TFacePaint;
  Low: TVector3;
  Before: TSketchContent;
  BeforeGround: TFlags;

  procedure AddLoop(const Loop: TIndexes);
  var
    M, L: Integer;
  begin
    Numbers := nil;
    for M := 0 to High(Loop) do
    begin
      L := Tin.AddPoint(FContent.Points[Loop[M]]);
      while Length(Of_) <= L do AddIndex(Of_, -1);
      if Of_[L] < 0 then Of_[L] := Loop[M];
      AddIndex(Numbers, L);
    end;
  end;

  procedure AddBorder;
  var
    M: Integer;
  begin
    for M := 0 to High(Numbers) do
      Tin.AddLine(Numbers[M], Numbers[(M + 1) mod Length(Numbers)], lkBorder);
  end;

begin
  Result := False;
  if Outlines = nil then Exit;
  SetLength(Ways, 1);
  Ways[0] := GrownOutline(Outlines, Max(1, Margin));
  if Length(Ways[0]) < 3 then Exit;
  { Closed, with a little more care at the end: the first point comes again. }
  AddVector(Ways[0], Ways[0][0]);
  Before := FContent;
  Before.Points := System.Copy(FContent.Points);
  Before.Edges := System.Copy(FContent.Edges);
  Before.Faces := System.Copy(FContent.Faces);
  BeforeGround := System.Copy(FGround);
  if not DrawOver(Ways, Passed) or (Length(Passed[0]) < 4) then
  begin
    { Nothing of it stays. }
    FContent := Before;
    FGround := BeforeGround;
    FDead := nil;
    FSplits := nil;
    FindEdges;
    Exit;
  end;
  Pad := Passed[0];
  if Pad[High(Pad)] = Pad[0] then SetLength(Pad, High(Pad));

  { What was there goes. The ground can have moved the outline a little. }
  Ways[0] := nil;
  for I := 0 to High(Pad) do AddVector(Ways[0], FContent.Points[Pad[I]]);
  Paint := NoPaint;
  First := Length(FContent.Faces);
  for I := 0 to First - 1 do
  begin
    if not FGround[I] or ((I <= High(FDead)) and FDead[I]) then Continue;
    if Length(FContent.Faces[I].Loops[0]) <> 3 then Continue;
    P := FContent.Points[FContent.Faces[I].Loops[0][0]];
    Q := FContent.Points[FContent.Faces[I].Loops[0][1]];
    R := FContent.Points[FContent.Faces[I].Loops[0][2]];
    P := Scale3(Add3(Add3(P, Q), R), 1 / 3);
    if not IsInPlan(Ways[0], P.X, P.Y) then Continue;
    Paint := FContent.Faces[I].Paint;
    MarkDead(I);
  end;

  Box.Clear;
  for I := 0 to High(Pad) do Box.Include(FContent.Points[Pad[I]]);
  Tin := TTin.Create(Box);
  try
    Of_ := nil;
    AddLoop(Pad);
    AddBorder;
    for I := 0 to High(Outlines) do
    begin
      Pad := nil;
      for J := 0 to High(Outlines[I]) do
      begin
        Low := Outlines[I][J];
        Low.Z := Level;
        AddIndex(Pad, Length(FContent.Points));
        AddVector(FContent.Points, Low);
      end;
      AddLoop(Pad);
      AddBorder;
      K := AddFace(Pad, Paint);
      FContent.Faces[K].Normal := Vector3(0, 0, FSide);
      for J := 0 to High(Pad) do
        NeedEdge(Pad[J], Pad[(J + 1) mod Length(Pad)], False);
    end;
    for I := Length(Of_) to Tin.NumPoints - 1 do AddIndex(Of_, -1);
    for I := 0 to Tin.NumTriangles - 1 do
    begin
      if Tin.IsOutside(I) or (Tin.Depths[I] <> 1) then Continue;
      C := 0;
      for K := 0 to 2 do
      begin
        Corner[K] := Of_[Tin.Triangles[I].Corners[K]];
        if Corner[K] < 0 then Inc(C);
      end;
      if C > 0 then Continue;
      AddFace(Corner, Paint);
      for K := 0 to 2 do
        NeedEdge(Corner[K], Corner[(K + 1) mod 3], True);
    end;
  finally
    Tin.Free;
  end;
  Clean;
  Result := True;
end;

procedure TTerrain.Refine(OnlySelected: Boolean);
var
  Marked: array of Boolean;
  I, K, N, Edge, First, Place: Integer;
  Loop: TIndexes;
  Middle: array[0..2] of Integer;
  Paint: TFacePaint;

  procedure Add(A, B, C: Integer);
  var
    Corner: array[0..2] of Integer;
    M: Integer;
  begin
    { AddFace takes them as seen from above. }
    Corner[0] := A;
    if FSide > 0 then
    begin
      Corner[1] := B;
      Corner[2] := C;
    end
    else
    begin
      Corner[1] := C;
      Corner[2] := B;
    end;
    AddFace(Corner, Paint);
    for M := 0 to 2 do
      NeedEdge(Corner[M], Corner[(M + 1) mod 3], True);
  end;

begin
  Marked := nil;
  CutAll;
  SetLength(Marked, Length(FContent.Faces));
  for I := 0 to High(Marked) do
    Marked[I] := FGround[I] and (not OnlySelected or FContent.Faces[I].Selected);
  SetLength(FSplits, Length(FContent.Edges));
  for I := 0 to High(Marked) do
    if Marked[I] then
      for K := 0 to 2 do
      begin
        Edge := EdgeOf(FContent.Faces[I].Loops[0][K], FContent.Faces[I].Loops[0][(K + 1) mod 3]);
        SplitPoint(Edge, 0.5);
      end;
  N := High(FContent.Faces);
  for I := 0 to N do
  begin
    if not FGround[I] then Continue;
    Loop := FContent.Faces[I].Loops[0];
    Paint := FContent.Faces[I].Paint;
    Place := 0;
    First := 0;
    for K := 0 to 2 do
    begin
      Middle[K] := -1;
      Edge := EdgeOf(Loop[K], Loop[(K + 1) mod 3]);
      if FSplits[Edge] = nil then Continue;
      Middle[K] := FSplits[Edge][0];
      Inc(Place);
      First := First + K;
    end;
    if Place = 0 then Continue;
    MarkDead(I);
    case Place of
      1:
        begin
          Add(Middle[First], Loop[(First + 1) mod 3], Loop[(First + 2) mod 3]);
          Add(Middle[First], Loop[(First + 2) mod 3], Loop[First]);
        end;
      2:
        begin
          { The side without a new point }
          K := 3 - First;
          Add(Middle[(K + 1) mod 3], Loop[(K + 2) mod 3], Middle[(K + 2) mod 3]);
          Add(Loop[K], Loop[(K + 1) mod 3], Middle[(K + 1) mod 3]);
          Add(Loop[K], Middle[(K + 1) mod 3], Middle[(K + 2) mod 3]);
        end;
      3:
        begin
          Add(Loop[0], Middle[0], Middle[2]);
          Add(Middle[0], Loop[1], Middle[1]);
          Add(Middle[2], Middle[1], Loop[2]);
          Add(Middle[0], Middle[1], Middle[2]);
        end;
    end;
  end;
  FinishSplits;
  Clean;
end;

procedure TTerrain.Pull(const P: TVector3; Height: Double);
const
  { What was found by NearPlace }
  Here = 0.05;
var
  Point, Edge, Face, I, K, N: Integer;
  Along, Way, Best: Double;
  Loop: TIndexes;
  Paint: TFacePaint;
  Moved: TFlags;
  Places: TVectors;

  { As seen from above }
  procedure Add(A, B, C: Integer);
  var
    Corner: array[0..2] of Integer;
    M: Integer;
  begin
    Corner[0] := A;
    Corner[1] := B;
    Corner[2] := C;
    if PlanSide(FContent.Points[A], FContent.Points[B], FContent.Points[C]) < 0 then
    begin
      Corner[1] := C;
      Corner[2] := B;
    end;
    AddFace(Corner, Paint);
    for M := 0 to 2 do
      NeedEdge(Corner[M], Corner[(M + 1) mod 3], True);
  end;

  function InFace(I: Integer): Boolean;
  var
    M: Integer;
    Ring: TVectors;
  begin
    Ring := nil;
    for M := 0 to High(FContent.Faces[I].Loops[0]) do
      AddVector(Ring, FContent.Points[FContent.Faces[I].Loops[0][M]]);
    Result := IsInPlan(Ring, P.X, P.Y);
  end;

begin
  Point := PointAt(P, Here);
  if Point < 0 then
  begin
    { The face at this place, or the ones beside this edge, as triangles }
    Edge := EdgeNear(P, Here, Along);
    Face := -1;
    Best := MaxDouble;
    if Edge < 0 then
      for I := 0 to High(FContent.Faces) do
        if FGround[I] and InFace(I) then
        begin
          Way := Abs(Dot3(Sub3(P, FContent.Points[FContent.Faces[I].Loops[0][0]]),
            FContent.Faces[I].Normal));
          if Way >= Best then Continue;
          Best := Way;
          Face := I;
        end;
    if (Edge < 0) and (Face < 0) then Exit;
    if Face >= 0 then
    begin
      CutUp(Face);
      { It can be on an edge that has only now come. }
      Edge := EdgeNear(P, Here, Along);
    end;
    N := High(FContent.Faces);
    if Edge >= 0 then
      for I := 0 to N do
        if FGround[I] and (FContent.Faces[I].Loops <> nil) then
          for K := 0 to High(FContent.Faces[I].Loops[0]) do
            with FContent.Faces[I] do
              if EdgeOf(Loops[0][K], Loops[0][(K + 1) mod Length(Loops[0])]) = Edge then
              begin
                CutUp(I);
                Break;
              end;
    N := High(FContent.Faces);
    if Edge >= 0 then
    begin
      Point := SplitPoint(Edge, Along);
      for I := 0 to N do
      begin
        if not FGround[I] or (Length(FContent.Faces[I].Loops[0]) <> 3) then Continue;
        Loop := FContent.Faces[I].Loops[0];
        for K := 0 to 2 do
        begin
          if EdgeOf(Loop[K], Loop[(K + 1) mod 3]) <> Edge then Continue;
          Paint := FContent.Faces[I].Paint;
          MarkDead(I);
          Add(Loop[K], Point, Loop[(K + 2) mod 3]);
          Add(Point, Loop[(K + 1) mod 3], Loop[(K + 2) mod 3]);
          Break;
        end;
      end;
      FinishSplits;
    end
    else
    begin
      for I := 0 to N do
      begin
        { Only the parts of the face }
        if not FGround[I] or (Length(FContent.Faces[I].Loops[0]) <> 3) or
          not InFace(I) or (Abs(Dot3(Sub3(P, FContent.Points[FContent.Faces[I].Loops[0][0]]),
          FContent.Faces[I].Normal)) > Best + Here) then Continue;
        Loop := FContent.Faces[I].Loops[0];
        Paint := FContent.Faces[I].Paint;
        Point := Length(FContent.Points);
        AddVector(FContent.Points, P);
        MarkDead(I);
        for K := 0 to 2 do Add(Loop[K], Loop[(K + 1) mod 3], Point);
        Break;
      end;
      if Point < 0 then Exit;
    end;
    Clean;
    Point := PointAt(P, Here);
    if Point < 0 then Exit;
  end;
  if Height = 0 then Exit;
  Moved := nil;
  SetLength(Moved, Length(FContent.Points));
  Moved[Point] := True;
  Places := System.Copy(FContent.Points);
  Places[Point].Z := Places[Point].Z + Height;
  MovePoints(Moved, Places);
end;

function TTerrain.FindFlipEdge(const P: TVector3; out Edge, First, Second: Integer): Boolean;
var
  Beside: TIndexLists;
  I, A, B, C, D: Integer;
  Best, Way, Along: Double;
  Side: TVector3;

  function Third(Face: Integer): Integer;
  begin
    with FContent.Faces[Face] do
      Result := Loops[0][0] + Loops[0][1] + Loops[0][2] - A - B;
  end;

begin
  Result := False;
  Beside := FacesOfEdges(FContent);
  Best := MaxDouble;
  for I := 0 to High(FContent.Edges) do
  begin
    if (Length(Beside[I]) <> 2) or not FGround[Beside[I][0]] or not FGround[Beside[I][1]] or
      (Length(FContent.Faces[Beside[I][0]].Loops[0]) <> 3) or
      (Length(FContent.Faces[Beside[I][1]].Loops[0]) <> 3) then Continue;
    A := FContent.Edges[I].A;
    B := FContent.Edges[I].B;
    Side := Sub3(FContent.Points[B], FContent.Points[A]);
    Along := EnsureRange(Dot3(Sub3(P, FContent.Points[A]), Side) / Max(1e-9, Dot3(Side, Side)),
      0, 1);
    Way := Length3(Sub3(P, Add3(FContent.Points[A], Scale3(Side, Along))));
    if Way >= Best then Continue;
    C := Third(Beside[I][0]);
    D := Third(Beside[I][1]);
    { The other diagonal has to go through both triangles. }
    if PlanSide(FContent.Points[C], FContent.Points[D], FContent.Points[A]) *
      PlanSide(FContent.Points[C], FContent.Points[D], FContent.Points[B]) >= -1e-6 then Continue;
    Best := Way;
    Edge := I;
    First := Beside[I][0];
    Second := Beside[I][1];
    Result := True;
  end;
end;

function TTerrain.FindFlip(const P: TVector3; out A, B: TVector3): Boolean;
var
  Edge, First, Second: Integer;
begin
  Result := FindFlipEdge(P, Edge, First, Second);
  if not Result then Exit;
  A := FContent.Points[FContent.Edges[Edge].A];
  B := FContent.Points[FContent.Edges[Edge].B];
end;

function TTerrain.Flip(const P: TVector3): Boolean;
var
  Edge, First, Second, A, B, C, D: Integer;
  Old: TSketchEdge;
  Paints: array[0..1] of TFacePaint;

  procedure Add(X, Y, Z: Integer; const Paint: TFacePaint);
  begin
    if PlanSide(FContent.Points[X], FContent.Points[Y], FContent.Points[Z]) > 0 then
      AddFace([X, Y, Z], Paint)
    else
      AddFace([X, Z, Y], Paint);
  end;

begin
  Result := FindFlipEdge(P, Edge, First, Second);
  if not Result then Exit;
  Old := FContent.Edges[Edge];
  A := Old.A;
  B := Old.B;
  with FContent.Faces[First] do
    C := Loops[0][0] + Loops[0][1] + Loops[0][2] - A - B;
  with FContent.Faces[Second] do
    D := Loops[0][0] + Loops[0][1] + Loops[0][2] - A - B;
  Paints[0] := FContent.Faces[First].Paint;
  Paints[1] := FContent.Faces[Second].Paint;
  MarkDead(First);
  MarkDead(Second);
  Add(C, D, A, Paints[0]);
  Add(C, D, B, Paints[1]);
  Edge := NeedEdge(C, D, Old.Soft);
  with FContent.Edges[Edge] do
  begin
    Smooth := Old.Smooth;
    Hidden := Old.Hidden;
    Tag := Old.Tag;
    Off := Old.Off;
    Pattern := Old.Pattern;
    Paint := Old.Paint;
  end;
  Clean;
end;

{ What terrain is made from }

function ContourTerrain(const Lines: TSketchContent): TSketchContent;
var
  Tin: TTin;
  Box: TBox3;
  I, J, K, M: Integer;
  Of_, Group: TIndexes;
  Gone: array of Boolean;
  Again: Boolean;
  Terrain: TTerrain;
  Empty: TSketchContent;
  Corner: array[0..2] of Integer;

  function GroupOf(Point: Integer): Integer;
  begin
    Result := Point;
    while Group[Result] <> Result do
    begin
      Group[Result] := Group[Group[Result]];
      Result := Group[Result];
    end;
  end;

  function Number(Point: Integer): Integer;
  begin
    Result := Tin.AddPoint(Lines.Points[Point]);
    while Length(Of_) <= Result do AddIndex(Of_, -1);
    if Of_[Result] >= 0 then Exit;
    Of_[Result] := Length(Empty.Points);
    AddVector(Empty.Points, Lines.Points[Point]);
    AddIndex(Group, High(Empty.Points));
  end;

  { The height of the closest line }
  function HeightOf(const P: TVector3): Double;
  var
    L: Integer;
    A, B: TVector3;
    Best, Way, Along: Double;
  begin
    Result := 0;
    Best := MaxDouble;
    for L := 0 to High(Lines.Edges) do
    begin
      A := Lines.Points[Lines.Edges[L].A];
      B := Lines.Points[Lines.Edges[L].B];
      Along := EnsureRange(((P.X - A.X) * (B.X - A.X) + (P.Y - A.Y) * (B.Y - A.Y)) /
        Max(1e-9, Sqr(PlanLength(A, B))), 0, 1);
      A := Add3(A, Scale3(Sub3(B, A), Along));
      Way := PlanLength(A, P);
      if Way >= Best then Continue;
      Best := Way;
      Result := A.Z;
    end;
  end;

  { Between points of only one line there is nothing that says how the ground goes on. }
  function IsLevel(Index: Integer): Boolean;
  var
    A, B, C: Integer;
  begin
    A := Of_[Tin.Triangles[Index].Corners[0]];
    B := Of_[Tin.Triangles[Index].Corners[1]];
    C := Of_[Tin.Triangles[Index].Corners[2]];
    Result := (GroupOf(A) = GroupOf(B)) and (GroupOf(A) = GroupOf(C)) and
      (Abs(Empty.Points[A].Z - Empty.Points[B].Z) < 0.01) and
      (Abs(Empty.Points[A].Z - Empty.Points[C].Z) < 0.01);
  end;

begin
  Result := Default(TSketchContent);
  Empty := Default(TSketchContent);
  Box.Clear;
  for I := 0 to High(Lines.Edges) do
  begin
    Box.Include(Lines.Points[Lines.Edges[I].A]);
    Box.Include(Lines.Points[Lines.Edges[I].B]);
  end;
  if Lines.Edges = nil then Exit;
  Of_ := nil;
  Group := nil;
  Tin := TTin.Create(Box);
  try
    { First all points, so that few lines are in the way of new ones }
    for I := 0 to High(Lines.Edges) do
    begin
      { Number can move the array. }
      J := Number(Lines.Edges[I].A);
      K := Number(Lines.Edges[I].B);
      J := Of_[J];
      K := Of_[K];
      Group[GroupOf(J)] := GroupOf(K);
    end;
    for I := 0 to High(Lines.Edges) do
      Tin.AddLine(Number(Lines.Edges[I].A), Number(Lines.Edges[I].B));
    for I := Length(Of_) to Tin.NumPoints - 1 do AddIndex(Of_, -1);
    for I := 3 to Tin.NumPoints - 1 do
      if Of_[I] < 0 then
      begin
        Of_[I] := Length(Empty.Points);
        AddVector(Empty.Points, Tin.Points[I]);
        Empty.Points[Of_[I]].Z := HeightOf(Tin.Points[I]);
        AddIndex(Group, Of_[I]);
      end;

    Gone := nil;
    SetLength(Gone, Tin.NumTriangles);
    for I := 0 to High(Gone) do Gone[I] := Tin.IsOutside(I);
    repeat
      Again := False;
      for I := 0 to High(Gone) do
      begin
        if Gone[I] or not IsLevel(I) then Continue;
        for K := 0 to 2 do
        begin
          M := Tin.Triangles[I].Beside[K];
          if (Tin.Triangles[I].Lines[K] = lkNone) and ((M < 0) or Gone[M]) then
          begin
            Gone[I] := True;
            Again := True;
            Break;
          end;
        end;
      end;
    until not Again;

    Terrain := TTerrain.Create(Empty);
    try
      for I := 0 to High(Gone) do
      begin
        if Gone[I] then Continue;
        for K := 0 to 2 do Corner[K] := Of_[Tin.Triangles[I].Corners[K]];
        Terrain.AddFace(Corner, NoPaint);
        for K := 0 to 2 do
        begin
          M := Tin.Triangles[I].Beside[K];
          Terrain.NeedEdge(Corner[(K + 1) mod 3], Corner[(K + 2) mod 3],
            (M >= 0) and not Gone[M]);
        end;
      end;
      Terrain.Clean;
      Result := Terrain.Content;
    finally
      Terrain.Free;
    end;
  finally
    Tin.Free;
  end;
end;

function GridTerrain(Width, Depth, Step: Double): TSketchContent;
var
  X, Y, Across, Up, A: Integer;
  Terrain: TTerrain;
  Empty: TSketchContent;
begin
  Result := Default(TSketchContent);
  if (Step <= SamePoint) or (Width <= SamePoint) or (Depth <= SamePoint) then Exit;
  if (Width / Step + 1) * (Depth / Step + 1) > MaxGridFields then
    raise ESketchError.Create('격자가 너무 촘촘합니다. 눈금 간격을 넓히세요.');
  Across := Max(1, Trunc(Width / Step + 1e-6));
  Up := Max(1, Trunc(Depth / Step + 1e-6));
  Empty := Default(TSketchContent);
  SetLength(Empty.Points, (Across + 1) * (Up + 1));
  for Y := 0 to Up do
    for X := 0 to Across do
      Empty.Points[Y * (Across + 1) + X] := Vector3(X * Step, Y * Step, 0);
  Terrain := TTerrain.Create(Empty);
  try
    for Y := 0 to Up - 1 do
      for X := 0 to Across - 1 do
      begin
        { All diagonals go the same way, as in SketchUp. }
        A := Y * (Across + 1) + X;
        Terrain.AddFace([A, A + 1, A + Across + 1], NoPaint);
        Terrain.AddFace([A + 1, A + Across + 2, A + Across + 1], NoPaint);
        Terrain.NeedEdge(A + 1, A + Across + 1, True);
      end;
    for Y := 0 to Up do
      for X := 0 to Across do
      begin
        A := Y * (Across + 1) + X;
        if X < Across then
          Terrain.NeedEdge(A, A + 1, False);
        if Y < Up then
          Terrain.NeedEdge(A, A + Across + 1, False);
      end;
    Result := Terrain.Content;
  finally
    Terrain.Free;
  end;
end;

function FindFootprint(const Content: TSketchContent; OnlySelected: Boolean): TOutlines;
var
  Box: TBox3;
  Starts, Ends: TIndexes;
  Used: array of Boolean;
  I, J, K, L, A, B, Pass: Integer;
  Loop: TVectors;
  Taken, Found: Boolean;
begin
  Result := nil;
  Starts := nil;
  Ends := nil;
  Box := ContentBox(Content);
  for Pass := 0 to 1 do
  begin
    for I := 0 to High(Content.Faces) do
      with Content.Faces[I] do
      begin
        if Dead then Continue;
        if OnlySelected then
          Taken := Selected and (Abs(Normal.Z) > 0.05)
        else
          { What looks down there, or else a plate that has only one side }
          Taken := (Content.Points[Loops[0][0]].Z < Box.Min.Z + 1) and
            ((Normal.Z < -0.999) or ((Pass = 1) and (Normal.Z > 0.999)));
        if not Taken then Continue;
        for J := 0 to High(Loops) do
          for K := 0 to High(Loops[J]) do
          begin
            A := Loops[J][K];
            B := Loops[J][(K + 1) mod Length(Loops[J])];
            if Normal.Z < 0 then
            begin
              L := A;
              A := B;
              B := L;
            end;
            AddIndex(Starts, A);
            AddIndex(Ends, B);
          end;
      end;
    if Starts <> nil then Break;
  end;
  { Between two faces the edge goes both ways, and does not count. }
  Used := nil;
  SetLength(Used, Length(Starts));
  for I := 0 to High(Starts) do
    if not Used[I] then
      for J := I + 1 to High(Starts) do
        if not Used[J] and (Starts[I] = Ends[J]) and (Ends[I] = Starts[J]) then
        begin
          Used[I] := True;
          Used[J] := True;
          Break;
        end;
  for I := 0 to High(Starts) do
  begin
    if Used[I] then Continue;
    Loop := nil;
    J := I;
    repeat
      Used[J] := True;
      AddVector(Loop, Content.Points[Starts[J]]);
      Found := False;
      for K := 0 to High(Starts) do
        if not Used[K] and (Starts[K] = Ends[J]) then
        begin
          J := K;
          Found := True;
          Break;
        end;
    until not Found;
    { Those that go with the clock are holes. }
    if (Length(Loop) < 3) or (PlanArea(Loop) <= 1) then Continue;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := Loop;
  end;
end;

{ The points of a convex outline around all points }
function Hull(const Outlines: TOutlines): TVectors;
var
  All: TVectors;
  I, J, Start: Integer;
  P: TVector3;

  function Comes(const A, B: TVector3): Boolean;
  begin
    Result := (A.X < B.X) or ((A.X = B.X) and (A.Y < B.Y));
  end;

  procedure Add(const Q: TVector3);
  begin
    while (Length(Result) >= Start + 2) and
      (PlanSide(Result[High(Result) - 1], Result[High(Result)], Q) <= 1e-6) do
      SetLength(Result, High(Result));
    AddVector(Result, Q);
  end;

begin
  Result := nil;
  All := nil;
  for I := 0 to High(Outlines) do
    for J := 0 to High(Outlines[I]) do AddVector(All, Outlines[I][J]);
  for I := 1 to High(All) do
  begin
    P := All[I];
    J := I;
    while (J > 0) and Comes(P, All[J - 1]) do
    begin
      All[J] := All[J - 1];
      Dec(J);
    end;
    All[J] := P;
  end;
  Start := 0;
  for I := 0 to High(All) do Add(All[I]);
  Start := High(Result);
  for I := High(All) - 1 downto 0 do Add(All[I]);
  SetLength(Result, Max(0, High(Result)));
end;

function GrownOutline(const Outlines: TOutlines; Margin: Double): TVectors;
var
  Fits: Boolean;

  function Cross(const A, B, C, D: TVector3): Boolean;
  begin
    Result := ((PlanSide(A, B, C) > 0) <> (PlanSide(A, B, D) > 0)) and
      ((PlanSide(C, D, A) > 0) <> (PlanSide(C, D, B) > 0));
  end;

  function Grow(const Loop: TVectors): TVectors;
  var
    P: TVectors;
    I, J, N: Integer;
    Before, After, Both: TVector3;
    Size: Double;
  begin
    { Without points on straight sides }
    P := nil;
    N := Length(Loop);
    for I := 0 to N - 1 do
      if Abs(PlanSide(Loop[(I + N - 1) mod N], Loop[I], Loop[(I + 1) mod N])) >
        0.01 * PlanLength(Loop[(I + N - 1) mod N], Loop[(I + 1) mod N]) then
        AddVector(P, Loop[I]);
    N := Length(P);
    Result := nil;
    Fits := N >= 3;
    if not Fits then Exit;
    for I := 0 to N - 1 do
    begin
      Before := Normalize3(Vector3(P[I].Y - P[(I + N - 1) mod N].Y,
        P[(I + N - 1) mod N].X - P[I].X, 0));
      After := Normalize3(Vector3(P[(I + 1) mod N].Y - P[I].Y,
        P[I].X - P[(I + 1) mod N].X, 0));
      Both := Add3(Before, After);
      Size := Dot3(Both, Both);
      if (Size < 1) and (PlanSide(P[(I + N - 1) mod N], P[I], P[(I + 1) mod N]) > 0) then
      begin
        { A sharp corner is cut off. }
        AddVector(Result, Add3(P[I], Scale3(Before, Margin)));
        AddVector(Result, Add3(P[I], Scale3(After, Margin)));
      end
      else
        AddVector(Result, Add3(P[I], Scale3(Both, 2 * Margin / Max(Size, 0.01))));
    end;
    N := Length(Result);
    for I := 0 to N - 1 do
      for J := I + 2 to N - 1 do
        if ((I > 0) or (J < N - 1)) and Cross(Result[I], Result[I + 1], Result[J],
          Result[(J + 1) mod N]) then
        begin
          Fits := False;
          Exit;
        end;
    for I := 0 to High(Loop) do
      if not IsInPlan(Result, Loop[I].X, Loop[I].Y) then Fits := False;
  end;

begin
  Result := nil;
  if Outlines = nil then Exit;
  Fits := False;
  if Length(Outlines) = 1 then Result := Grow(Outlines[0]);
  if not Fits then Result := Grow(Hull(Outlines));
end;

end.
