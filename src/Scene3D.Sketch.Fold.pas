{ Where a face folds when some of its corners leave its plane. SketchUp cuts it into triangles
  as the tessellator of OpenGL does: a line sweeps over the face, and corners that it finds
  without a neighbor at one side are joined with the corner before. What is left are pieces
  that can be cut from one end to the other. Nothing here knows a model. }
unit Scene3D.Sketch.Fold;

{$mode delphi}{$H+}

interface

uses
  Math, Scene3D.Geometry;

{ Triangles of a flat face, with three corners each. Points has the corners of the outline and
  then those of its holes, and Counts how many of them each loop has. The triangles go around
  Normal. Without a result the loops cross each other or have a corner twice. }
function SweepTriangles(const Points: array of TVector3; const Counts: array of Integer;
  const Normal: TVector3): TArray<Integer>;

{ The same for a face with corners that have moved. Points has their places before that. When
  it is only one, and the face is convex, all folds go there. Around a hole with as many corners as the outline, each corner
  is joined with the one next to it, and the parts between them are cut once. }
function FoldTriangles(const Points: array of TVector3; const Counts: array of Integer;
  const Normal: TVector3; const Moved: array of Boolean): TArray<Integer>;

type
  TFoldLoops = array of TArray<Integer>;

{ Joins triangles with others that lie in one plane. Each part has its outline first and then its
  holes. Nothing is left of triangles without an area. }
function FlatParts(const Points: array of TVector3; const Triangles: TArray<Integer>;
  Tolerance: Double): TArray<TFoldLoops>;

implementation

type
  TNumbers = TArray<Integer>;

  { Part of the face that the line goes through just now, between two of its sides }
  TRegion = record
    { The sides, from left to right }
    LowFrom, LowTo, HighFrom, HighTo: Integer;
    { The corner before, and whether it still has no neighbor at the right }
    Last: Integer;
    Waits: Boolean;
  end;

  TSweep = class
  private
    FAlong, FUp: TArray<Double>;
    FNext, FBefore: TNumbers;
    { The corners that each one has a side or a cut to }
    FLinks: array of TNumbers;
    FRegions: array of TRegion;
    FTriangles: TNumbers;
    FFailed: Boolean;
    function IsBefore(A, B: Integer): Boolean;
    function Turn(A, B, C: Integer): Double;
    function Above(A, B, C: Integer): Double;
    function Sorted: TNumbers;
    procedure Link(A, B: Integer);
    function RegionAbove(From, Target: Integer): Integer;
    function RegionBelow(From, Target: Integer): Integer;
    function RegionAt(Corner: Integer): Integer;
    procedure AddRegion(LowFrom, LowTo, HighFrom, HighTo, Last: Integer; Waits: Boolean);
    procedure Meet(Region, Corner: Integer);
    procedure Pass(Corner: Integer);
    procedure AddTriangle(A, B, C: Integer);
    procedure CutPiece(const Piece: TNumbers);
    procedure CutPieces;
  public
    constructor Create(const Points: array of TVector3; const Counts: array of Integer;
      const Normal: TVector3);
    function Run(Expected: Integer): TNumbers;
  end;

{ The corners in the plane that the longest part of the normal looks along }
constructor TSweep.Create(const Points: array of TVector3; const Counts: array of Integer;
  const Normal: TVector3);
const
  { Corners in one line across are in one line, whatever the last digits say. }
  Grid = 1e6;
  { SketchUp counts in inches. This decides where three corners are just in one line. }
  Inch = 25.4;
var
  I, J, First, Axis: Integer;
  P, Size: array[0..2] of Double;
  Area: Double;

  procedure Take(const V: TVector3);
  begin
    P[0] := V.X;
    P[1] := V.Y;
    P[2] := V.Z;
  end;

begin
  inherited Create;
  Take(Normal);
  Size := P;
  Axis := 0;
  if Abs(Size[1]) > Abs(Size[0]) + 1e-9 then Axis := 1;
  if Abs(Size[2]) > Abs(Size[Axis]) + 1e-9 then Axis := 2;
  SetLength(FAlong, Length(Points));
  SetLength(FUp, Length(Points));
  for I := 0 to High(Points) do
  begin
    Take(Points[I]);
    FAlong[I] := Round(P[(Axis + 1) mod 3] * Grid) / Grid / Inch;
    FUp[I] := Round(P[(Axis + 2) mod 3] * Grid) / Grid / Inch;
    if Size[Axis] < 0 then FUp[I] := -FUp[I];
  end;
  SetLength(FNext, Length(Points));
  SetLength(FBefore, Length(Points));
  SetLength(FLinks, Length(Points));
  First := 0;
  for I := 0 to High(Counts) do
  begin
    Area := 0;
    for J := 1 to Counts[I] - 2 do
      Area := Area + Turn(First, First + J, First + J + 1);
    for J := 0 to Counts[I] - 1 do
      { The face is at the left of all its sides. }
      if (Area > 0) = (I = 0) then
      begin
        FNext[First + J] := First + (J + 1) mod Counts[I];
        FBefore[First + J] := First + (J + Counts[I] - 1) mod Counts[I];
      end
      else
      begin
        FNext[First + J] := First + (J + Counts[I] - 1) mod Counts[I];
        FBefore[First + J] := First + (J + 1) mod Counts[I];
      end;
    Inc(First, Counts[I]);
  end;
  for I := 0 to High(FNext) do
    FLinks[I] := [FNext[I], FBefore[I]];
end;

function TSweep.IsBefore(A, B: Integer): Boolean;
begin
  Result := (FAlong[A] < FAlong[B]) or (FAlong[A] = FAlong[B]) and (FUp[A] <= FUp[B]);
end;

{ More than 0 when C is at the left of the way from A to B }
function TSweep.Turn(A, B, C: Integer): Double;
begin
  Result := (FAlong[B] - FAlong[A]) * (FUp[C] - FUp[A]) -
    (FUp[B] - FUp[A]) * (FAlong[C] - FAlong[A]);
end;

{ More than 0 when B is above the way from A to C, which are at its left and its right }
function TSweep.Above(A, B, C: Integer): Double;
begin
  Result := (FUp[B] - FUp[C]) * (FAlong[B] - FAlong[A]) +
    (FUp[B] - FUp[A]) * (FAlong[C] - FAlong[B]);
end;

function TSweep.Sorted: TNumbers;
var
  Spare: TNumbers;

  procedure Sort(First, Last: Integer);
  var
    Middle, A, B, C: Integer;
  begin
    if First >= Last then Exit;
    Middle := (First + Last) div 2;
    Sort(First, Middle);
    Sort(Middle + 1, Last);
    A := First;
    B := Middle + 1;
    for C := First to Last do
      if (B > Last) or (A <= Middle) and IsBefore(Result[A], Result[B]) then
      begin
        Spare[C] := Result[A];
        Inc(A);
      end
      else
      begin
        Spare[C] := Result[B];
        Inc(B);
      end;
    for C := First to Last do Result[C] := Spare[C];
  end;

var
  I: Integer;
begin
  Result := nil;
  SetLength(Result, Length(FNext));
  Spare := nil;
  SetLength(Spare, Length(FNext));
  for I := 0 to High(Result) do Result[I] := I;
  Sort(0, High(Result));
end;

procedure TSweep.Link(A, B: Integer);
begin
  FLinks[A] := FLinks[A] + [B];
  FLinks[B] := FLinks[B] + [A];
end;

function TSweep.RegionAbove(From, Target: Integer): Integer;
begin
  for Result := 0 to High(FRegions) do
    if (FRegions[Result].LowFrom = From) and (FRegions[Result].LowTo = Target) then Exit;
  Result := -1;
end;

function TSweep.RegionBelow(From, Target: Integer): Integer;
begin
  for Result := 0 to High(FRegions) do
    if (FRegions[Result].HighFrom = From) and (FRegions[Result].HighTo = Target) then Exit;
  Result := -1;
end;

function TSweep.RegionAt(Corner: Integer): Integer;
begin
  for Result := 0 to High(FRegions) do
    with FRegions[Result] do
      if (Turn(LowFrom, LowTo, Corner) > 0) and (Turn(HighFrom, HighTo, Corner) < 0) then Exit;
  Result := -1;
end;

procedure TSweep.AddRegion(LowFrom, LowTo, HighFrom, HighTo, Last: Integer; Waits: Boolean);
var
  Region: TRegion;
begin
  Region.LowFrom := LowFrom;
  Region.LowTo := LowTo;
  Region.HighFrom := HighFrom;
  Region.HighTo := HighTo;
  Region.Last := Last;
  Region.Waits := Waits;
  FRegions := FRegions + [Region];
end;

{ The line finds a corner at the border of a region. }
procedure TSweep.Meet(Region, Corner: Integer);
begin
  if Region < 0 then
  begin
    FFailed := True;
    Exit;
  end;
  if FRegions[Region].Waits then Link(Corner, FRegions[Region].Last);
  FRegions[Region].Last := Corner;
  FRegions[Region].Waits := False;
end;

procedure TSweep.Pass(Corner: Integer);
var
  A, B, Region, Other: Integer;
  Old: TRegion;
  IsWide: Boolean;
begin
  A := FBefore[Corner];
  B := FNext[Corner];
  IsWide := Turn(A, Corner, B) <= 0;
  if IsBefore(Corner, A) and IsBefore(Corner, B) then
  begin
    if not IsWide then
    begin
      AddRegion(Corner, B, Corner, A, Corner, False);
      Exit;
    end;
    { It splits a region. }
    Region := RegionAt(Corner);
    if Region < 0 then
    begin
      FFailed := True;
      Exit;
    end;
    Old := FRegions[Region];
    Link(Corner, Old.Last);
    FRegions[Region].HighFrom := Corner;
    FRegions[Region].HighTo := A;
    FRegions[Region].Last := Corner;
    FRegions[Region].Waits := False;
    AddRegion(Corner, B, Old.HighFrom, Old.HighTo, Corner, False);
  end
  else if IsBefore(Corner, A) then
  begin
    { The upper border goes on. }
    Region := RegionBelow(B, Corner);
    Meet(Region, Corner);
    if FFailed then Exit;
    FRegions[Region].HighFrom := Corner;
    FRegions[Region].HighTo := A;
  end
  else if IsBefore(Corner, B) then
  begin
    Region := RegionAbove(A, Corner);
    Meet(Region, Corner);
    if FFailed then Exit;
    FRegions[Region].LowFrom := Corner;
    FRegions[Region].LowTo := B;
  end
  else if not IsWide then
  begin
    Region := RegionAbove(A, Corner);
    Meet(Region, Corner);
    if not FFailed then Delete(FRegions, Region, 1);
  end
  else
  begin
    { Two regions become one. The next corner of it is joined with this one. }
    Region := RegionBelow(B, Corner);
    Other := RegionAbove(A, Corner);
    Meet(Region, Corner);
    Meet(Other, Corner);
    if FFailed then Exit;
    FRegions[Region].HighFrom := FRegions[Other].HighFrom;
    FRegions[Region].HighTo := FRegions[Other].HighTo;
    FRegions[Region].Waits := True;
    Delete(FRegions, Other, 1);
  end;
end;

procedure TSweep.AddTriangle(A, B, C: Integer);
begin
  FTriangles := FTriangles + [A, B, C];
end;

{ From the right to the left. Low is the side after which the piece has its last corner, and
  High the one before it. Where one of them is ahead, the other one can cut off triangles. }
procedure TSweep.CutPiece(const Piece: TNumbers);
var
  Next, Before: TNumbers;
  I, N, Right: Integer;
  LowFrom, LowTo, HighFrom, HighTo, C: Integer;

  { A side from A to C goes past B. }
  procedure Cut(A, B, C: Integer);
  begin
    AddTriangle(Piece[A], Piece[B], Piece[C]);
    Next[A] := C;
    Before[C] := A;
  end;

begin
  N := Length(Piece);
  if N < 3 then Exit;
  Next := nil;
  Before := nil;
  SetLength(Next, N);
  SetLength(Before, N);
  Right := 0;
  for I := 0 to N - 1 do
  begin
    Next[I] := (I + 1) mod N;
    Before[I] := (I + N - 1) mod N;
    if IsBefore(Piece[Right], Piece[I]) then Right := I;
  end;
  HighFrom := Right;
  HighTo := Next[Right];
  LowFrom := Before[Right];
  LowTo := Right;
  while HighTo <> LowFrom do
    if IsBefore(Piece[HighTo], Piece[LowFrom]) then
    begin
      while LowTo <> HighFrom do
      begin
        C := Next[LowTo];
        if not IsBefore(Piece[C], Piece[LowTo]) and
          (Above(Piece[LowFrom], Piece[LowTo], Piece[C]) > 0) then Break;
        Cut(LowFrom, LowTo, C);
        LowTo := C;
      end;
      LowTo := LowFrom;
      LowFrom := Before[LowFrom];
    end
    else
    begin
      while HighFrom <> LowTo do
      begin
        C := Before[HighFrom];
        if IsBefore(Piece[HighFrom], Piece[C]) and
          (Above(Piece[HighTo], Piece[HighFrom], Piece[C]) <= 0) then Break;
        Cut(C, HighFrom, HighTo);
        HighFrom := C;
      end;
      HighFrom := HighTo;
      HighTo := Next[HighTo];
    end;
  { The rest goes around its first corner. }
  while Next[Next[LowTo]] <> LowFrom do
  begin
    C := Next[LowTo];
    Cut(LowFrom, LowTo, C);
    LowTo := C;
  end;
  if (LowTo <> LowFrom) and (Next[LowTo] <> LowFrom) then
    AddTriangle(Piece[LowFrom], Piece[LowTo], Piece[Next[LowTo]]);
end;

{ Goes around the pieces between the sides and the cuts }
procedure TSweep.CutPieces;
var
  Taken: array of TArray<Boolean>;
  Piece: TNumbers;
  I, J, A, B, K, At, Best, Steps: Integer;
  Back, Angle, Least: Double;

  function AngleTo(From, Target: Integer): Double;
  begin
    Result := ArcTan2(FUp[Target] - FUp[From], FAlong[Target] - FAlong[From]);
  end;

begin
  Taken := nil;
  SetLength(Taken, Length(FLinks));
  for I := 0 to High(FLinks) do
  begin
    SetLength(Taken[I], Length(FLinks[I]));
    { Behind the first link, to the corner before, is not the face. }
    Taken[I][1] := True;
  end;
  for I := 0 to High(FLinks) do
    for J := 0 to High(FLinks[I]) do
    begin
      if Taken[I][J] then Continue;
      Piece := nil;
      A := I;
      At := J;
      Steps := 0;
      repeat
        if Taken[A][At] or (Steps > Length(FLinks) * 2) then
        begin
          FFailed := True;
          Exit;
        end;
        Inc(Steps);
        Taken[A][At] := True;
        Piece := Piece + [A];
        B := FLinks[A][At];
        { The first one that comes clockwise from the way back }
        Back := AngleTo(B, A);
        Best := -1;
        Least := 0;
        for K := 0 to High(FLinks[B]) do
        begin
          if FLinks[B][K] = A then Continue;
          Angle := Back - AngleTo(B, FLinks[B][K]);
          while Angle <= 0 do Angle := Angle + 2 * Pi;
          if (Best < 0) or (Angle < Least) then
          begin
            Best := K;
            Least := Angle;
          end;
        end;
        if Best < 0 then
        begin
          FFailed := True;
          Exit;
        end;
        A := B;
        At := Best;
      until (A = I) and (At = J);
      CutPiece(Piece);
    end;
end;

function TSweep.Run(Expected: Integer): TNumbers;
var
  Corner: Integer;
begin
  Result := nil;
  for Corner in Sorted do
  begin
    Pass(Corner);
    if FFailed then Exit;
  end;
  CutPieces;
  if not FFailed and (Length(FTriangles) = Expected * 3) then
    Result := FTriangles;
end;

function SweepTriangles(const Points: array of TVector3; const Counts: array of Integer;
  const Normal: TVector3): TArray<Integer>;
var
  Sweep: TSweep;
begin
  Sweep := TSweep.Create(Points, Counts, Normal);
  try
    Result := Sweep.Run(Length(Points) + High(Counts) * 2 - 2);
  finally
    Sweep.Free;
  end;
end;

{ For a face with one hole of N corners. The order must be the same for all of the corners. }
function RingTriangles(const Points: array of TVector3; N: Integer;
  const Normal: TVector3): TArray<Integer>;
var
  I, J, Best, Shift: Integer;

  { As seen on the face, so not how far a corner was lifted }
  function Away(A, B: Integer): Double;
  var
    Way: TVector3;
  begin
    Way := Sub3(Points[B], Points[A]);
    Result := Length3(Sub3(Way, Scale3(Normal, Dot3(Way, Normal))));
  end;

begin
  Result := nil;
  Shift := 0;
  for I := 0 to N - 1 do
  begin
    Best := 0;
    { A hole goes around the other way. }
    for J := 1 to N - 1 do
      if Away(I, N + J) <= Away(I, N + Best) then Best := J;
    if I = 0 then
      Shift := Best
    else if (Best + I) mod N <> Shift then
      Exit;
  end;
  for I := 0 to N - 1 do
  begin
    J := N + (Shift - I + N) mod N;
    Best := N + (Shift - I - 1 + N) mod N;
    Result := Result + [I, (I + 1) mod N, J, (I + 1) mod N, Best, J];
  end;
end;

function FoldTriangles(const Points: array of TVector3; const Counts: array of Integer;
  const Normal: TVector3; const Moved: array of Boolean): TArray<Integer>;
var
  I, N, Corner, Turns: Integer;
  IsConvex: Boolean;
begin
  N := Counts[0];
  Corner := -1;
  Turns := 0;
  for I := 0 to High(Moved) do
    if Moved[I] then
    begin
      Corner := I;
      Inc(Turns);
    end;
  if (Turns = 1) and (Length(Counts) = 1) then
  begin
    IsConvex := True;
    for I := 0 to N - 1 do
      if Dot3(Cross3(Sub3(Points[(I + 1) mod N], Points[I]),
        Sub3(Points[(I + 2) mod N], Points[(I + 1) mod N])), Normal) < -1e-6 then
        IsConvex := False;
    if IsConvex then
    begin
      Result := nil;
      for I := 1 to N - 2 do
        Result := Result + [Corner, (Corner + I) mod N, (Corner + I + 1) mod N];
      Exit;
    end;
  end;
  Result := nil;
  if (Length(Counts) = 2) and (Counts[1] = N) then
    Result := RingTriangles(Points, N, Normal);
  if Result = nil then
    Result := SweepTriangles(Points, Counts, Normal);
end;

function FlatParts(const Points: array of TVector3; const Triangles: TArray<Integer>;
  Tolerance: Double): TArray<TFoldLoops>;
var
  { The part of each triangle, or -1 }
  Parts: TNumbers;
  Normals: array of TVector3;
  Sizes: array of Double;
  { The sides of the part that are only once in it }
  Froms, Targets: TNumbers;

  { The corner of the triangle that is on the other end of this side, or -1 }
  function Across(T, From, Target: Integer): Integer;
  var
    K: Integer;
  begin
    for K := 0 to 2 do
      if (Triangles[T * 3 + K] = Target) and (Triangles[T * 3 + (K + 1) mod 3] = From) then
        Exit(Triangles[T * 3 + (K + 2) mod 3]);
    Result := -1;
  end;

  procedure Grow(T, Part, Seed: Integer);
  var
    K, Other, Corner: Integer;
  begin
    Parts[T] := Part;
    for K := 0 to 2 do
      for Other := 0 to High(Parts) do
      begin
        if (Parts[Other] >= 0) or (Sizes[Other] <= 0) then Continue;
        Corner := Across(Other, Triangles[T * 3 + K], Triangles[T * 3 + (K + 1) mod 3]);
        if (Corner < 0) or (Dot3(Normals[Other], Normals[Seed]) <= 0) or
          (Abs(Dot3(Sub3(Points[Corner], Points[Triangles[Seed * 3]]), Normals[Seed])) >
          Tolerance) then Continue;
        Grow(Other, Part, Seed);
      end;
  end;

  procedure FindSides(Part: Integer);
  var
    T, K, Other, From, Target: Integer;
    IsInner: Boolean;
  begin
    Froms := nil;
    Targets := nil;
    for T := 0 to High(Parts) do
    begin
      if Parts[T] <> Part then Continue;
      for K := 0 to 2 do
      begin
        From := Triangles[T * 3 + K];
        Target := Triangles[T * 3 + (K + 1) mod 3];
        IsInner := False;
        for Other := 0 to High(Parts) do
          if (Parts[Other] = Part) and (Across(Other, From, Target) >= 0) then IsInner := True;
        if IsInner then Continue;
        Froms := Froms + [From];
        Targets := Targets + [Target];
      end;
    end;
  end;

  { From one side to the next, and where there are several to the first one clockwise }
  function TakeLoop(const Normal: TVector3): TNumbers;
  var
    K, Best, Corner, Start: Integer;
    Back, Way: TVector3;
    Angle, Least: Double;
  begin
    Result := [Froms[0]];
    Start := Froms[0];
    Best := 0;
    repeat
      Corner := Targets[Best];
      Back := Sub3(Points[Froms[Best]], Points[Corner]);
      Delete(Froms, Best, 1);
      Delete(Targets, Best, 1);
      if Corner = Start then Break;
      Result := Result + [Corner];
      Best := -1;
      Least := 0;
      for K := 0 to High(Froms) do
      begin
        if Froms[K] <> Corner then Continue;
        Way := Sub3(Points[Targets[K]], Points[Corner]);
        Angle := -ArcTan2(Dot3(Cross3(Back, Way), Normal), Dot3(Back, Way));
        if Angle <= 0 then Angle := Angle + 2 * Pi;
        if (Best >= 0) and (Angle >= Least) then Continue;
        Best := K;
        Least := Angle;
      end;
    until Best < 0;
  end;

  function LoopSize(const Loop: TNumbers): Double;
  var
    K: Integer;
    Sum: TVector3;
  begin
    Sum := Vector3(0, 0, 0);
    for K := 1 to High(Loop) - 1 do
      Sum := Add3(Sum, Cross3(Sub3(Points[Loop[K]], Points[Loop[0]]),
        Sub3(Points[Loop[K + 1]], Points[Loop[0]])));
    Result := Length3(Sum);
  end;

var
  T, Best: Integer;
  Way: TVector3;
  Loops: TFoldLoops;
  Loop: TNumbers;
begin
  Result := nil;
  Parts := nil;
  Normals := nil;
  Sizes := nil;
  SetLength(Parts, Length(Triangles) div 3);
  SetLength(Normals, Length(Parts));
  SetLength(Sizes, Length(Parts));
  for T := 0 to High(Parts) do
  begin
    Parts[T] := -1;
    Way := Cross3(Sub3(Points[Triangles[T * 3 + 1]], Points[Triangles[T * 3]]),
      Sub3(Points[Triangles[T * 3 + 2]], Points[Triangles[T * 3]]));
    Sizes[T] := Length3(Way);
    if Sizes[T] <= Tolerance * Tolerance then
      Sizes[T] := 0
    else
      Normals[T] := Normalize3(Way);
  end;
  repeat
    { The largest one says best how a part lies. }
    Best := -1;
    for T := 0 to High(Parts) do
      if (Parts[T] < 0) and (Sizes[T] > 0) and ((Best < 0) or (Sizes[T] > Sizes[Best])) then
        Best := T;
    if Best < 0 then Break;
    Grow(Best, Length(Result), Best);
    FindSides(Length(Result));
    Loops := nil;
    while Froms <> nil do
    begin
      Loop := TakeLoop(Normals[Best]);
      SetLength(Loops, Length(Loops) + 1);
      Loops[High(Loops)] := Loop;
      if LoopSize(Loop) <= LoopSize(Loops[0]) then Continue;
      Loops[High(Loops)] := Loops[0];
      Loops[0] := Loop;
    end;
    Result := Result + [Loops];
  until False;
end;

end.
