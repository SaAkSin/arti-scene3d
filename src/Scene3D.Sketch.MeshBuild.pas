{ Makes points, edges and faces out of the triangles of a file. Triangles that lie in one plane
  beside each other become one face, and the edges of round surfaces become soft. }
unit Scene3D.Sketch.MeshBuild;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Math, Scene3D.Geometry, Scene3D.Sketch.Model, Scene3D.Sketch.Mesh;

type
  TBuildFace = record
    Loop: TIndexes;
    Normal: TVector3;
    { Twice what it really is }
    Area: Double;
    Material, Back: Integer;
    Map, BackMap: TTextureMap;
    { That of the light at each corner, or nil }
    Lights: TVectors;
    { The first face of those that become one }
    Region: Integer;
  end;

  TMeshBuilder = class
  private
    FPoints: TVectors;
    FNumPoints: Integer;
    { Points that are close are in the same cell or in one beside it. }
    FCells: TRowFinder;
    { The last entry of each cell, or -1. An entry is a point and the entry before it. }
    FHeads, FNext: TIndexes;
    FNumEntries: Integer;
    FFaces: array of TBuildFace;
    FNumFaces: Integer;
    { Those that have the same points }
    FKnown: TRowFinder;
    FKnownFaces: TIndexes;
    { For each edge the faces beside it, and whether they go along it backwards }
    FEdges: TRowFinder;
    FBeside: array of record
      Count: Integer;
      Faces: array[0..1] of Integer;
      Backwards: array[0..1] of Boolean;
    end;
    FMerge: Boolean;
    function EdgeOf(A, B: Integer): Integer;
    procedure FindEdges;
    procedure AddFlat(const Loop: TIndexes; Material: Integer; const Lights: TVectors;
      const Spots: array of Double);
    function MapOf(const Loop: TIndexes; const Normal: TVector3;
      const Spots: array of Double): TTextureMap;
    function BelongsTo(Face, Seed: Integer): Boolean;
    procedure FindRegions;
    function Outline(const Members: TIndexes): TLoops;
    procedure Straighten(var Faces: TSketchFaces);
    procedure MakeEdges(var Content: TSketchContent);
  public
    constructor Create;
    destructor Destroy; override;
    { The number of a point. One that is as good as there already is the same. }
    function AddPoint(const P: TVector3): Integer;
    { An outline against the clock when seen from the front. Lights are the normals of its
      corners, or nil. Spots has two numbers for each corner, the place in the picture of the
      material, or nothing. The material counts from 1, and 0 is none. }
    procedure AddFace(const Loop: array of Integer; Material: Integer; const Lights: TVectors;
      const Spots: array of Double);
    function Content: TSketchContent;
    { How wide and high the picture is where it is the first time, or zeros }
    procedure PictureSize(Material: Integer; out Width, Height: Double);
    { Leaves the triangles as they are when it is False }
    property Merge: Boolean read FMerge write FMerge;
    property NumFaces: Integer read FNumFaces;
  end;

implementation

const
  Cell = SamePoint * 4;
  { How far points can be from the plane of their face }
  FlatRoom = 0.005;
  { Without normals in the file edges up to 25 degrees are round. }
  RoundTurn = 0.9063;

constructor TMeshBuilder.Create;
begin
  inherited Create;
  FMerge := True;
  FCells := TRowFinder.Create(3);
  FKnown := TRowFinder.Create(4);
  FEdges := TRowFinder.Create(2);
end;

destructor TMeshBuilder.Destroy;
begin
  FEdges.Free;
  FKnown.Free;
  FCells.Free;
  inherited Destroy;
end;

{ Whole numbers of 32 bits would be too small for a town. }
function CellOf(Value: Double): Double;
begin
  Result := Int(Value / Cell);
  if Value < 0 then Result := Result - 1;
end;

{ A point is entered into every cell that it is close to. Then a search only looks into one. }
function TMeshBuilder.AddPoint(const P: TVector3): Integer;
var
  I, C, Mine: Integer;
  IsNew: Boolean;

  function FindCell(const Q: TVector3): Integer;
  var
    I: Integer;
  begin
    Result := FCells.Add([CellOf(Q.X), CellOf(Q.Y), CellOf(Q.Z)], IsNew);
    if Result < Length(FHeads) then Exit;
    I := Length(FHeads);
    SetLength(FHeads, Result * 2 + 256);
    for I := I to High(FHeads) do
      FHeads[I] := -1;
  end;

begin
  Mine := FindCell(P);
  I := FHeads[Mine];
  while I >= 0 do
  begin
    if Length3(Sub3(FPoints[FNext[I * 2 + 1]], P)) < SamePoint then
      Exit(FNext[I * 2 + 1]);
    I := FNext[I * 2];
  end;
  Result := FNumPoints;
  if FNumPoints = Length(FPoints) then
    SetLength(FPoints, FNumPoints * 2 + 256);
  FPoints[Result] := P;
  Inc(FNumPoints);
  { Most corners of a small box around the point are in the same cell. }
  for C := 0 to 7 do
  begin
    Mine := FindCell(Vector3(P.X + SamePoint * ((C and 1) * 2 - 1),
      P.Y + SamePoint * ((C shr 1 and 1) * 2 - 1), P.Z + SamePoint * ((C shr 2) * 2 - 1)));
    if (FHeads[Mine] >= 0) and (FNext[FHeads[Mine] * 2 + 1] = Result) then Continue;
    if FNumEntries * 2 = Length(FNext) then
      SetLength(FNext, FNumEntries * 4 + 512);
    FNext[FNumEntries * 2] := FHeads[Mine];
    FNext[FNumEntries * 2 + 1] := Result;
    FHeads[Mine] := FNumEntries;
    Inc(FNumEntries);
  end;
end;

{ The picture lies on the plane as it does on the largest triangle between the corners. }
function TMeshBuilder.MapOf(const Loop: TIndexes; const Normal: TVector3;
  const Spots: array of Double): TTextureMap;
var
  I, J, K, L: Integer;
  Size, Best: Double;
  P, Q, Across, Up: TVector3;
  Row: TVector3;
begin
  Result := nil;
  if Length(Spots) < Length(Loop) * 2 then Exit;
  Best := 0;
  K := 0;
  L := 0;
  for I := 1 to High(Loop) - 1 do
    for J := I + 1 to Min(High(Loop), I + 8) do
    begin
      Size := Abs(Dot3(Normal, Cross3(Sub3(FPoints[Loop[I]], FPoints[Loop[0]]),
        Sub3(FPoints[Loop[J]], FPoints[Loop[0]]))));
      if Size <= Best then Continue;
      Best := Size;
      K := I;
      L := J;
    end;
  if Best < 1e-9 then Exit;
  P := Sub3(FPoints[Loop[K]], FPoints[Loop[0]]);
  Q := Sub3(FPoints[Loop[L]], FPoints[Loop[0]]);
  Size := Dot3(Normal, Cross3(P, Q));
  { These are 1 along one of the two and 0 along the other. }
  Across := Scale3(Cross3(Q, Normal), 1 / Size);
  Up := Scale3(Cross3(Normal, P), 1 / Size);
  SetLength(Result, 12);
  for I := 0 to 1 do
  begin
    Row := Add3(Scale3(Across, Spots[K * 2 + I] - Spots[I]),
      Scale3(Up, Spots[L * 2 + I] - Spots[I]));
    Result[I * 4] := Row.X;
    Result[I * 4 + 1] := Row.Y;
    Result[I * 4 + 2] := Row.Z;
    Result[I * 4 + 3] := Spots[I] - Dot3(Row, FPoints[Loop[0]]);
  end;
  Result[11] := 1;
end;

procedure TMeshBuilder.AddFlat(const Loop: TIndexes; Material: Integer;
  const Lights: TVectors; const Spots: array of Double);
var
  Face: TBuildFace;
  Sorted: array[0..3] of Double;
  I, J, Known: Integer;
  Swap: Double;
  IsNew: Boolean;
begin
  Face := Default(TBuildFace);
  Face.Loop := Loop;
  Face.Lights := Lights;
  Face.Material := Material;
  for I := 1 to High(Loop) - 1 do
    Face.Normal := Add3(Face.Normal, Cross3(Sub3(FPoints[Loop[I]], FPoints[Loop[0]]),
      Sub3(FPoints[Loop[I + 1]], FPoints[Loop[0]])));
  Face.Area := Length3(Face.Normal);
  { A triangle that is only a line would never get a direction. }
  if Face.Area < 1e-6 then Exit;
  Face.Normal := Scale3(Face.Normal, 1 / Face.Area);
  Face.Map := MapOf(Loop, Face.Normal, Spots);
  if Length(Loop) <= 4 then
  begin
    Sorted[3] := -1;
    for I := 0 to High(Loop) do
      Sorted[I] := Loop[I];
    for I := 0 to 2 do
      for J := I + 1 to 3 do
        if Sorted[J] < Sorted[I] then
        begin
          Swap := Sorted[I];
          Sorted[I] := Sorted[J];
          Sorted[J] := Swap;
        end;
    Known := FKnown.Add(Sorted, IsNew);
    if not IsNew then
    begin
      { Some programs write the back of a face as another one. }
      I := FKnownFaces[Known];
      if (Dot3(FFaces[I].Normal, Face.Normal) < 0) and (FFaces[I].Back = 0) then
      begin
        FFaces[I].Back := Material;
        FFaces[I].BackMap := Face.Map;
      end;
      Exit;
    end;
    if Known >= Length(FKnownFaces) then
      SetLength(FKnownFaces, Known * 2 + 256);
    FKnownFaces[Known] := FNumFaces;
  end;
  if FNumFaces = Length(FFaces) then
    SetLength(FFaces, FNumFaces * 2 + 256);
  Face.Region := FNumFaces;
  FFaces[FNumFaces] := Face;
  Inc(FNumFaces);
end;

procedure TMeshBuilder.AddFace(const Loop: array of Integer; Material: Integer;
  const Lights: TVectors; const Spots: array of Double);
var
  Mine: TIndexes;
  { Which corner each one of Mine was }
  From: TIndexes;
  HasSpots: Boolean;

  procedure Add(const Corners: TIndexes);
  var
    I: Integer;
    Points: TIndexes;
    MyLights: TVectors;
    MySpots: array of Double;
  begin
    Points := nil;
    MyLights := nil;
    MySpots := nil;
    SetLength(Points, Length(Corners));
    if Length(Lights) = Length(Loop) then SetLength(MyLights, Length(Corners));
    if HasSpots then SetLength(MySpots, Length(Corners) * 2);
    for I := 0 to High(Corners) do
    begin
      Points[I] := Mine[Corners[I]];
      if MyLights <> nil then MyLights[I] := Lights[From[Corners[I]]];
      if not HasSpots then Continue;
      MySpots[I * 2] := Spots[From[Corners[I]] * 2];
      MySpots[I * 2 + 1] := Spots[From[Corners[I]] * 2 + 1];
    end;
    AddFlat(Points, Material, MyLights, MySpots);
  end;

var
  I, J: Integer;
  Normal: TVector3;
  All, T: TIndexes;
  One: TSketchContent;
  IsFlat, Twice: Boolean;
begin
  HasSpots := Length(Spots) = Length(Loop) * 2;
  Mine := nil;
  From := nil;
  for I := 0 to High(Loop) do
    if (Mine = nil) or ((Loop[I] <> Mine[High(Mine)]) and
      ((I < High(Loop)) or (Loop[I] <> Mine[0]))) then
    begin
      Mine := Concat(Mine, TIndexes.Create(Loop[I]));
      From := Concat(From, TIndexes.Create(I));
    end;
  if Length(Mine) < 3 then Exit;
  All := nil;
  SetLength(All, Length(Mine));
  for I := 0 to High(All) do
    All[I] := I;
  if Length(Mine) = 3 then
  begin
    if (Mine[0] <> Mine[1]) and (Mine[1] <> Mine[2]) and (Mine[2] <> Mine[0]) then Add(All);
    Exit;
  end;
  Normal := Vector3(0, 0, 0);
  for I := 1 to High(Mine) - 1 do
    Normal := Add3(Normal, Cross3(Sub3(FPoints[Mine[I]], FPoints[Mine[0]]),
      Sub3(FPoints[Mine[I + 1]], FPoints[Mine[0]])));
  if Length3(Normal) < 1e-6 then Exit;
  Normal := Normalize3(Normal);
  IsFlat := True;
  Twice := False;
  for I := 1 to High(Mine) do
  begin
    if Abs(Dot3(Normal, Sub3(FPoints[Mine[I]], FPoints[Mine[0]]))) > FlatRoom / 2 then
      IsFlat := False;
    if Length(Mine) < 64 then
      for J := 0 to I - 1 do
        if Mine[I] = Mine[J] then Twice := True;
  end;
  if IsFlat and not Twice then
  begin
    Add(All);
    Exit;
  end;
  { The triangles of a face that is bent, or that has a hole which a line leads to }
  One := Default(TSketchContent);
  SetLength(One.Points, Length(Mine));
  for I := 0 to High(Mine) do
    One.Points[I] := FPoints[Mine[I]];
  SetLength(One.Faces, 1);
  SetLength(One.Faces[0].Loops, 1);
  One.Faces[0].Loops[0] := All;
  One.Faces[0].Normal := Normal;
  T := CutFace(One, 0);
  for I := 0 to Length(T) div 3 - 1 do
    Add(TIndexes.Create(T[I * 3], T[I * 3 + 1], T[I * 3 + 2]));
end;

function TMeshBuilder.EdgeOf(A, B: Integer): Integer;
var
  IsNew: Boolean;
begin
  Result := FEdges.Add([Min(A, B), Max(A, B)], IsNew);
  if Result >= Length(FBeside) then
    SetLength(FBeside, Result * 2 + 256);
end;

procedure TMeshBuilder.FindEdges;
var
  I, J, Edge: Integer;
begin
  for I := 0 to FNumFaces - 1 do
    for J := 0 to High(FFaces[I].Loop) do
    begin
      Edge := EdgeOf(FFaces[I].Loop[J], FFaces[I].Loop[(J + 1) mod Length(FFaces[I].Loop)]);
      with FBeside[Edge] do
      begin
        if Count < 2 then
        begin
          Faces[Count] := I;
          Backwards[Count] := FFaces[I].Loop[J] >
            FFaces[I].Loop[(J + 1) mod Length(FFaces[I].Loop)];
        end;
        Inc(Count);
      end;
    end;
end;

{ Whether a picture goes on from one face to the other. It can begin again there. }
function SameMap(const A, B: TTextureMap; const Points: TVectors;
  const Loop: TIndexes): Boolean;
var
  I, J: Integer;
  Way, First: Double;
begin
  if (A = nil) or (B = nil) then Exit((A = nil) and (B = nil));
  for J := 0 to 1 do
  begin
    First := 0;
    for I := 0 to High(Loop) do
    begin
      with Points[Loop[I]] do
        Way := (A[J * 4] - B[J * 4]) * X + (A[J * 4 + 1] - B[J * 4 + 1]) * Y +
          (A[J * 4 + 2] - B[J * 4 + 2]) * Z + A[J * 4 + 3] - B[J * 4 + 3];
      if I = 0 then First := Way;
      if (Abs(Way - First) > 0.002) or (Abs(First - Round(First)) > 0.002) then Exit(False);
    end;
  end;
  Result := True;
end;

function TMeshBuilder.BelongsTo(Face, Seed: Integer): Boolean;
var
  I: Integer;
begin
  Result := False;
  if (FFaces[Face].Material <> FFaces[Seed].Material) or
    (FFaces[Face].Back <> FFaces[Seed].Back) or
    (Dot3(FFaces[Face].Normal, FFaces[Seed].Normal) < 0.999) then Exit;
  for I := 0 to High(FFaces[Face].Loop) do
    if Abs(Dot3(FFaces[Seed].Normal, Sub3(FPoints[FFaces[Face].Loop[I]],
      FPoints[FFaces[Seed].Loop[0]]))) > FlatRoom / 2 then Exit;
  Result := SameMap(FFaces[Face].Map, FFaces[Seed].Map, FPoints, FFaces[Face].Loop) and
    SameMap(FFaces[Face].BackMap, FFaces[Seed].BackMap, FPoints, FFaces[Face].Loop);
end;

{ The large ones first, because their planes are the most exact }
procedure TMeshBuilder.FindRegions;
var
  Order, Buffer, Waiting: TIndexes;
  Done: array of Boolean;

  procedure Sort(Low_, High_: Integer);
  var
    Middle, I, J, K: Integer;
  begin
    if Low_ >= High_ then Exit;
    Middle := (Low_ + High_) div 2;
    Sort(Low_, Middle);
    Sort(Middle + 1, High_);
    for I := Low_ to High_ do
      Buffer[I] := Order[I];
    I := Low_;
    J := Middle + 1;
    for K := Low_ to High_ do
      if (J > High_) or ((I <= Middle) and
        (FFaces[Buffer[I]].Area >= FFaces[Buffer[J]].Area)) then
      begin
        Order[K] := Buffer[I];
        Inc(I);
      end
      else
      begin
        Order[K] := Buffer[J];
        Inc(J);
      end;
  end;

var
  I, J, K, N, Seed, Face, Edge, Other: Integer;
begin
  SetLength(Order, FNumFaces);
  SetLength(Buffer, FNumFaces);
  SetLength(Waiting, FNumFaces);
  Done := nil;
  SetLength(Done, FNumFaces);
  for I := 0 to FNumFaces - 1 do
    Order[I] := I;
  Sort(0, FNumFaces - 1);
  for I := 0 to FNumFaces - 1 do
  begin
    Seed := Order[I];
    if Done[Seed] then Continue;
    Done[Seed] := True;
    Waiting[0] := Seed;
    N := 1;
    while N > 0 do
    begin
      Dec(N);
      Face := Waiting[N];
      for J := 0 to High(FFaces[Face].Loop) do
      begin
        Edge := EdgeOf(FFaces[Face].Loop[J],
          FFaces[Face].Loop[(J + 1) mod Length(FFaces[Face].Loop)]);
        if (FBeside[Edge].Count <> 2) or
          (FBeside[Edge].Backwards[0] = FBeside[Edge].Backwards[1]) then Continue;
        for K := 0 to 1 do
        begin
          Other := FBeside[Edge].Faces[K];
          if Done[Other] or not BelongsTo(Other, Seed) then Continue;
          Done[Other] := True;
          FFaces[Other].Region := Seed;
          Waiting[N] := Other;
          Inc(N);
        end;
      end;
    end;
  end;
end;

{ The outline around some faces of one region and then the holes, or nil when that is not
  a simple one }
function TMeshBuilder.Outline(const Members: TIndexes): TLoops;
type
  TSide = record
    From, Goal: Integer;
    Angle: Double;
    Used: Boolean;
  end;
var
  Sides: array of TSide;
  Starts: TRowFinder;
  { The first side at each point, and the next one there }
  Heads, Next: TIndexes;
  Normal, U, V: TVector3;

  function AngleOf(A, B: Integer): Double;
  var
    Way: TVector3;
  begin
    Way := Sub3(FPoints[B], FPoints[A]);
    Result := ArcTan2(Dot3(Way, V), Dot3(Way, U));
  end;

  function SizeOf_(const Loop: TIndexes): Double;
  var
    I: Integer;
    Sum: TVector3;
  begin
    Sum := Vector3(0, 0, 0);
    for I := 1 to High(Loop) - 1 do
      Sum := Add3(Sum, Cross3(Sub3(FPoints[Loop[I]], FPoints[Loop[0]]),
        Sub3(FPoints[Loop[I + 1]], FPoints[Loop[0]])));
    Result := Dot3(Sum, Normal);
  end;

var
  I, J, K, N, Region, Edge, Spot, Best, Side, Count: Integer;
  IsNew: Boolean;
  Back, Turn, BestTurn, Size, Whole: Double;
  Path: TIndexes;
  Loop: TIndexes;
  Outer: Integer;
begin
  Result := nil;
  Region := FFaces[Members[0]].Region;
  Normal := FFaces[Region].Normal;
  PlaneAxes(Normal, U, V);
  Sides := nil;
  Heads := nil;
  Next := nil;
  N := 0;
  Whole := 0;
  Starts := TRowFinder.Create(1);
  try
    for I := 0 to High(Members) do
      with FFaces[Members[I]] do
      begin
        Whole := Whole + Area;
        for J := 0 to High(Loop) do
        begin
          K := Loop[(J + 1) mod Length(Loop)];
          Edge := EdgeOf(Loop[J], K);
          if (FBeside[Edge].Count = 2) and
            (FBeside[Edge].Backwards[0] <> FBeside[Edge].Backwards[1]) and
            (FFaces[FBeside[Edge].Faces[0]].Region = FFaces[FBeside[Edge].Faces[1]].Region)
            then Continue;
          if N = Length(Sides) then
          begin
            SetLength(Sides, N * 2 + 8);
            SetLength(Next, Length(Sides));
            SetLength(Heads, Length(Sides));
          end;
          Sides[N].From := Loop[J];
          Sides[N].Goal := K;
          Sides[N].Angle := AngleOf(Loop[J], K);
          Spot := Starts.Add([Loop[J]], IsNew);
          if IsNew then Heads[Spot] := -1;
          Next[N] := Heads[Spot];
          Heads[Spot] := N;
          Inc(N);
        end;
      end;
    for I := 0 to N - 1 do
    begin
      if Sides[I].Used then Continue;
      Path := nil;
      SetLength(Path, N + 1);
      Count := 0;
      Side := I;
      repeat
        Sides[Side].Used := True;
        { Where it comes to a point again, a loop is complete. }
        Path[Count] := Sides[Side].From;
        Inc(Count);
        for K := Count - 1 downto 0 do
          if Path[K] = Sides[Side].Goal then
          begin
            if Count - K < 3 then Exit(nil);
            SetLength(Result, Length(Result) + 1);
            Result[High(Result)] := Copy(Path, K, Count - K);
            Count := K;
            Break;
          end;
        if Count = 0 then Break;
        { The next one along the same inside: the first one with the clock }
        Back := AngleOf(Sides[Side].Goal, Sides[Side].From);
        Best := -1;
        BestTurn := 0;
        Spot := Starts.Add([Sides[Side].Goal], IsNew);
        if IsNew then Exit(nil);
        J := Heads[Spot];
        while J >= 0 do
        begin
          if not Sides[J].Used then
          begin
            Turn := Back - Sides[J].Angle;
            while Turn <= 1e-9 do
              Turn := Turn + 2 * Pi;
            if (Best < 0) or (Turn < BestTurn) then
            begin
              Best := J;
              BestTurn := Turn;
            end;
          end;
          J := Next[J];
        end;
        if Best < 0 then Exit(nil);
        Side := Best;
      until False;
    end;
  finally
    Starts.Free;
  end;
  { One outline, and the rest are holes. }
  Outer := -1;
  Size := 0;
  for I := 0 to High(Result) do
  begin
    Size := Size + SizeOf_(Result[I]);
    if SizeOf_(Result[I]) <= 0 then Continue;
    if Outer >= 0 then Exit(nil);
    Outer := I;
  end;
  if (Outer < 0) or (Abs(Size - Whole) > Whole * 1e-3 + 1) then Exit(nil);
  Loop := Result[0];
  Result[0] := Result[Outer];
  Result[Outer] := Loop;
end;

{ Points in the middle of a straight side that nothing else has are not needed. }
procedure TMeshBuilder.Straighten(var Faces: TSketchFaces);
var
  { The two points beside each one, or -2 when there are more }
  Before, After: TIndexes;
  Needed: array of Boolean;

  procedure Note(Point, A, B: Integer);
  begin
    if Before[Point] = -1 then
    begin
      Before[Point] := A;
      After[Point] := B;
    end
    else if not (((Before[Point] = A) and (After[Point] = B)) or
      ((Before[Point] = B) and (After[Point] = A))) then
      Needed[Point] := True;
  end;

var
  I, J, K, N, M: Integer;
  Loop: TIndexes;
begin
  SetLength(Before, FNumPoints);
  SetLength(After, FNumPoints);
  Needed := nil;
  SetLength(Needed, FNumPoints);
  for I := 0 to FNumPoints - 1 do
    Before[I] := -1;
  for I := 0 to High(Faces) do
    for J := 0 to High(Faces[I].Loops) do
    begin
      Loop := Faces[I].Loops[J];
      N := Length(Loop);
      for K := 0 to N - 1 do
        Note(Loop[K], Loop[(K + N - 1) mod N], Loop[(K + 1) mod N]);
    end;
  for I := 0 to FNumPoints - 1 do
    if (Before[I] >= 0) and not Needed[I] then
      Needed[I] := (Dot3(Normalize3(Sub3(FPoints[I], FPoints[Before[I]])),
        Normalize3(Sub3(FPoints[After[I]], FPoints[I]))) < 0) or
        (Length3(Cross3(Normalize3(Sub3(FPoints[After[I]], FPoints[Before[I]])),
        Sub3(FPoints[I], FPoints[Before[I]]))) > SamePoint);
  for I := 0 to High(Faces) do
    for J := 0 to High(Faces[I].Loops) do
    begin
      Loop := Copy(Faces[I].Loops[J]);
      M := 0;
      for K := 0 to High(Loop) do
        if Needed[Loop[K]] then
        begin
          Loop[M] := Loop[K];
          Inc(M);
        end;
      if M = Length(Loop) then Continue;
      { It cannot be less for an outline with an area. }
      if M < 3 then Continue;
      SetLength(Loop, M);
      Faces[I].Loops[J] := Loop;
    end;
end;

procedure TMeshBuilder.MakeEdges(var Content: TSketchContent);
var
  Finder: TRowFinder;
  { Up to two faces for each edge, and how many there are }
  Beside: array of array[0..1] of Integer;
  Counts: TIndexes;
  { Those of the file, for each region and point }
  Lit: TRowFinder;
  Lights: TVectors;
  NumLights: Integer;

  { The light at a point of a face that was made. The faces that became one have the same. }
  function LightAt(Face, Point: Integer; out Known: Boolean): TVector3;
  var
    I: Integer;
    IsNew: Boolean;
  begin
    I := Lit.Add([Content.Faces[Face].Paint.Tag, Point], IsNew);
    Known := I < NumLights;
    if Known then
      Result := Lights[I]
    else
      Result := Content.Faces[Face].Normal;
  end;

  function IsRound(const Edge: TSketchEdge; Face1, Face2: Integer): Boolean;
  var
    Known1, Known2: Boolean;
    A, B: TVector3;
    Turn: Double;
  begin
    Turn := Dot3(Content.Faces[Face1].Normal, Content.Faces[Face2].Normal);
    A := LightAt(Face1, Edge.A, Known1);
    B := LightAt(Face2, Edge.A, Known2);
    if not (Known1 and Known2) then Exit(Turn > RoundTurn);
    if Dot3(A, B) < 0.999 then Exit(False);
    A := LightAt(Face1, Edge.B, Known1);
    B := LightAt(Face2, Edge.B, Known2);
    Result := Known1 and Known2 and (Dot3(A, B) >= 0.999);
  end;

var
  I, J, K, N, A, B: Integer;
  IsNew: Boolean;
begin
  Beside := nil;
  Counts := nil;
  Finder := TRowFinder.Create(2);
  try
    for I := 0 to High(Content.Faces) do
      for J := 0 to High(Content.Faces[I].Loops) do
        for K := 0 to High(Content.Faces[I].Loops[J]) do
        begin
          A := Content.Faces[I].Loops[J][K];
          B := Content.Faces[I].Loops[J][(K + 1) mod Length(Content.Faces[I].Loops[J])];
          N := Finder.Add([Min(A, B), Max(A, B)], IsNew);
          if N >= Length(Content.Edges) then
          begin
            SetLength(Content.Edges, N * 2 + 64);
            SetLength(Beside, Length(Content.Edges));
            SetLength(Counts, Length(Content.Edges));
          end;
          Content.Edges[N].A := A;
          Content.Edges[N].B := B;
          if Counts[N] < 2 then Beside[N][Counts[N]] := I;
          Inc(Counts[N]);
        end;
    SetLength(Content.Edges, Finder.Count);
  finally
    Finder.Free;
  end;
  Lit := TRowFinder.Create(2);
  try
    Lights := nil;
    for I := 0 to FNumFaces - 1 do
      for J := 0 to High(FFaces[I].Lights) do
      begin
        N := Lit.Add([FFaces[I].Region + 1, FFaces[I].Loop[J]], IsNew);
        if not IsNew then Continue;
        if N >= Length(Lights) then
          SetLength(Lights, N * 2 + 256);
        Lights[N] := FFaces[I].Lights[J];
      end;
    NumLights := Lit.Count;
    for I := 0 to High(Content.Edges) do
      if (Counts[I] = 2) and (Beside[I][0] <> Beside[I][1]) and
        { A line between two materials stays, but not in the middle of a round surface. }
        ((Content.Faces[Beside[I][0]].Paint.Front = Content.Faces[Beside[I][1]].Paint.Front) or
        (Dot3(Content.Faces[Beside[I][0]].Normal,
        Content.Faces[Beside[I][1]].Normal) < 0.99999)) and
        IsRound(Content.Edges[I], Beside[I][0], Beside[I][1]) then
      begin
        Content.Edges[I].Soft := True;
        Content.Edges[I].Smooth := True;
      end;
  finally
    Lit.Free;
  end;
end;

function TMeshBuilder.Content: TSketchContent;
var
  Members: array of TIndexes;
  Sizes, NewPoints: TIndexes;
  I, J, K, N: Integer;
  Loops: TLoops;

  procedure Add(Face: Integer; const Loops: TLoops);
  begin
    if N = Length(Result.Faces) then
      SetLength(Result.Faces, N * 2 + 64);
    Result.Faces[N].Loops := Loops;
    Result.Faces[N].Normal := FFaces[Face].Normal;
    Result.Faces[N].Paint.Front := FFaces[Face].Material;
    Result.Faces[N].Paint.FrontMap := FFaces[Face].Map;
    Result.Faces[N].Paint.Back := FFaces[Face].Back;
    Result.Faces[N].Paint.BackMap := FFaces[Face].BackMap;
    { Only until the edges are made }
    Result.Faces[N].Paint.Tag := FFaces[Face].Region + 1;
    Inc(N);
  end;

begin
  Result := Default(TSketchContent);
  if FNumFaces = 0 then Exit;
  if FMerge then
  begin
    FindEdges;
    FindRegions;
  end;
  Members := nil;
  SetLength(Members, FNumFaces);
  Sizes := nil;
  SetLength(Sizes, FNumFaces);
  for I := 0 to FNumFaces - 1 do
    Inc(Sizes[FFaces[I].Region]);
  for I := 0 to FNumFaces - 1 do
  begin
    K := FFaces[I].Region;
    if Members[K] = nil then
    begin
      SetLength(Members[K], Sizes[K]);
      Sizes[K] := 0;
    end;
    Members[K][Sizes[K]] := I;
    Inc(Sizes[K]);
  end;
  N := 0;
  for I := 0 to FNumFaces - 1 do
  begin
    if Members[I] = nil then Continue;
    Loops := nil;
    if Length(Members[I]) > 1 then Loops := Outline(Members[I]);
    if Loops <> nil then
      Add(I, Loops)
    else
      for J := 0 to High(Members[I]) do
      begin
        SetLength(Loops, 0);
        SetLength(Loops, 1);
        Loops[0] := FFaces[Members[I][J]].Loop;
        Add(Members[I][J], Loops);
      end;
  end;
  SetLength(Result.Faces, N);
  if FMerge then Straighten(Result.Faces);
  MakeEdges(Result);
  { Only the points that are left }
  NewPoints := nil;
  SetLength(NewPoints, FNumPoints);
  SetLength(Result.Points, FNumPoints);
  N := 0;
  for I := 0 to High(Result.Edges) do
    with Result.Edges[I] do
    begin
      if NewPoints[A] = 0 then
      begin
        Result.Points[N] := FPoints[A];
        Inc(N);
        NewPoints[A] := N;
      end;
      A := NewPoints[A] - 1;
      if NewPoints[B] = 0 then
      begin
        Result.Points[N] := FPoints[B];
        Inc(N);
        NewPoints[B] := N;
      end;
      B := NewPoints[B] - 1;
    end;
  SetLength(Result.Points, N);
  for I := 0 to High(Result.Faces) do
  begin
    Result.Faces[I].Paint.Tag := 0;
    SetLength(Loops, 0);
    SetLength(Loops, Length(Result.Faces[I].Loops));
    for J := 0 to High(Loops) do
    begin
      Loops[J] := Copy(Result.Faces[I].Loops[J]);
      for K := 0 to High(Loops[J]) do
        Loops[J][K] := NewPoints[Loops[J][K]] - 1;
    end;
    Result.Faces[I].Loops := Loops;
    Loops := nil;
  end;
end;

procedure TMeshBuilder.PictureSize(Material: Integer; out Width, Height: Double);
var
  I: Integer;
begin
  Width := 0;
  Height := 0;
  for I := 0 to FNumFaces - 1 do
    if (FFaces[I].Material = Material) and (FFaces[I].Map <> nil) then
    begin
      Width := Length3(Vector3(FFaces[I].Map[0], FFaces[I].Map[1], FFaces[I].Map[2]));
      Height := Length3(Vector3(FFaces[I].Map[4], FFaces[I].Map[5], FFaces[I].Map[6]));
      if (Width < 1e-9) or (Height < 1e-9) then
      begin
        Width := 0;
        Height := 0;
        Continue;
      end;
      Width := 1 / Width;
      Height := 1 / Height;
      Exit;
    end;
end;

end.
