{ In which order faces that one can see through are drawn. Each one covers a part of what was
  drawn before it, so what is behind another one has to be drawn earlier. How far away the
  middles are does not tell that for a small face just before a large one, so that the plane
  of one of the two decides. }
unit Scene3D.Order;

interface

uses
  Math, Scene3D.Geometry;

type
  TCorners = TArray<TVector3>;

{ Those of the corners of a flat face that are around all others }
function OuterCorners(const Corners: TCorners; const Normal: TVector3): TCorners;
{ The numbers of the faces, with the one to draw first at the start. They are flat and without
  dents, and so as the camera sees them: X goes to the right, Y up and Z away from it, with
  the eye at zero. In a parallel picture the eye is very far away. Faces that go through each
  other or lie in the same plane go by their farthest corners. }
function OrderOfFaces(const Faces: array of TCorners; Parallel: Boolean): TArray<Integer>;

implementation

function OuterCorners(const Corners: TCorners; const Normal: TVector3): TCorners;
var
  Flat: array of record
    X, Y: Double;
    Index: Integer;
  end;
  N, I, First: Integer;

  function IsBefore(A, B: Integer): Boolean;
  begin
    Result := (Flat[A].X < Flat[B].X) or
      ((Flat[A].X = Flat[B].X) and (Flat[A].Y < Flat[B].Y));
  end;

  procedure Swap(A, B: Integer);
  var
    X, Y: Double;
    Index: Integer;
  begin
    X := Flat[A].X;
    Y := Flat[A].Y;
    Index := Flat[A].Index;
    Flat[A] := Flat[B];
    Flat[B].X := X;
    Flat[B].Y := Y;
    Flat[B].Index := Index;
  end;

  { Moves a corner down in a heap whose largest one is at the top }
  procedure Sink(At, Last: Integer);
  var
    Next: Integer;
  begin
    while At * 2 + 1 <= Last do
    begin
      Next := At * 2 + 1;
      if (Next < Last) and IsBefore(Next, Next + 1) then Inc(Next);
      if not IsBefore(At, Next) then Exit;
      Swap(At, Next);
      At := Next;
    end;
  end;

  { Whether the way over B, the last one so far, goes to the left }
  function TurnsLeft(const A, B: TVector3; X, Y: Double): Boolean;
  begin
    Result := (B.X - A.X) * (Y - A.Y) - (B.Y - A.Y) * (X - A.X) > 0;
  end;

var
  Way: array of TVector3;

  procedure Take(Index: Integer);
  begin
    while (N - First >= 2) and
      not TurnsLeft(Way[N - 2], Way[N - 1], Flat[Index].X, Flat[Index].Y) do Dec(N);
    Way[N] := Vector3(Flat[Index].X, Flat[Index].Y, Flat[Index].Index);
    Inc(N);
  end;

begin
  if Length(Corners) <= 3 then Exit(Corners);
  SetLength(Flat, Length(Corners));
  for I := 0 to High(Corners) do
  begin
    Flat[I].Index := I;
    if (Abs(Normal.Z) >= Abs(Normal.X)) and (Abs(Normal.Z) >= Abs(Normal.Y)) then
    begin
      Flat[I].X := Corners[I].X;
      Flat[I].Y := Corners[I].Y;
    end
    else
    begin
      Flat[I].X := Corners[I].Z;
      if Abs(Normal.X) >= Abs(Normal.Y) then
        Flat[I].Y := Corners[I].Y
      else
        Flat[I].Y := Corners[I].X;
    end;
  end;
  for I := High(Flat) div 2 downto 0 do
    Sink(I, High(Flat));
  for I := High(Flat) downto 1 do
  begin
    Swap(0, I);
    Sink(0, I - 1);
  end;
  { There along one side and back along the other }
  SetLength(Way, Length(Flat) * 2 + 2);
  N := 0;
  First := 0;
  for I := 0 to High(Flat) do
    Take(I);
  First := N - 1;
  for I := High(Flat) - 1 downto 0 do
    Take(I);
  { The last one is the first one again. }
  Result := nil;
  SetLength(Result, Max(N - 1, 1));
  for I := 0 to High(Result) do
    Result[I] := Corners[Round(Way[I].Z)];
end;

type
  TSeen = record
    Index: Integer;
    { How far away it begins and ends }
    First, Last: Double;
    Left, Right, Bottom, Top: Double;
    { Its plane, with the eye on the side to which Normal goes. HasPlane is False when one
      looks along it. }
    HasPlane, Done: Boolean;
    Normal: TVector3;
    Height: Double;
  end;

function OrderOfFaces(const Faces: array of TCorners; Parallel: Boolean): TArray<Integer>;
const
  { In millimeters: planes that are so close to each other are the same. }
  Same = 0.005;
  { It has to be fast enough to turn the picture. }
  MostTests = 300000;
  { How many faces wait for others }
  Deepest = 2000;
  Endless = 1e30;
var
  Seen: array of TSeen;
  Close: Double;
  N, Tests: Integer;

  procedure Look(var Face: TSeen; const Corners: TCorners);
  var
    I: Integer;
    Side, X, Y: Double;
    P: TVector3;
  begin
    Face.First := MaxDouble;
    Face.Last := -MaxDouble;
    Face.Normal := Vector3(0, 0, 0);
    for I := 0 to High(Corners) do
    begin
      Face.First := Min(Face.First, Corners[I].Z);
      Face.Last := Max(Face.Last, Corners[I].Z);
      if I >= 2 then
        Face.Normal := Add3(Face.Normal, Cross3(Sub3(Corners[I - 1], Corners[0]),
          Sub3(Corners[I], Corners[0])));
    end;
    Face.Left := MaxDouble;
    Face.Right := -MaxDouble;
    Face.Bottom := MaxDouble;
    Face.Top := -MaxDouble;
    if not Parallel and (Face.First <= 1e-3) then
    begin
      { Some of it is behind the eye. }
      Face.Left := -Endless;
      Face.Right := Endless;
      Face.Bottom := -Endless;
      Face.Top := Endless;
    end
    else
      for I := 0 to High(Corners) do
      begin
        P := Corners[I];
        X := P.X;
        Y := P.Y;
        if not Parallel then
        begin
          X := X / P.Z;
          Y := Y / P.Z;
        end;
        Face.Left := Min(Face.Left, X);
        Face.Right := Max(Face.Right, X);
        Face.Bottom := Min(Face.Bottom, Y);
        Face.Top := Max(Face.Top, Y);
      end;
    Face.HasPlane := False;
    if Length3(Face.Normal) < 1e-9 then Exit;
    Face.Normal := Normalize3(Face.Normal);
    Face.Height := Dot3(Face.Normal, Corners[0]);
    if Parallel then
      Side := -Face.Normal.Z
    else
      Side := -Face.Height / Max(Abs(Face.Last), 1e-3);
    if Abs(Side) < 1e-6 then Exit;
    Face.HasPlane := True;
    if Side > 0 then Exit;
    Face.Normal := Scale3(Face.Normal, -1);
    Face.Height := -Face.Height;
  end;

  { Whether all corners are on one side of a plane, or in it but not all of them }
  function IsBeside(const Corners: TCorners; const Plane: TSeen; Side: Integer): Boolean;
  var
    I: Integer;
    Way: Double;
  begin
    Result := False;
    for I := 0 to High(Corners) do
    begin
      Way := (Dot3(Plane.Normal, Corners[I]) - Plane.Height) * Side;
      if Way < -Close then Exit(False);
      if Way > Close then Result := True;
    end;
  end;

  { Whether A, as far as it is in the same place of the picture, is behind B }
  function IsBehind(const A, B: TSeen): Boolean;
  begin
    Result := (B.HasPlane and IsBeside(Faces[A.Index], B, -1)) or
      (A.HasPlane and IsBeside(Faces[B.Index], A, 1));
  end;

  procedure Sort(First, Last: Integer);
  var
    I, J: Integer;
    Middle: Double;
    Swap: TSeen;
  begin
    while First < Last do
    begin
      I := First;
      J := Last;
      Middle := Seen[(First + Last) div 2].Last;
      repeat
        while Seen[I].Last > Middle do Inc(I);
        while Seen[J].Last < Middle do Dec(J);
        if I <= J then
        begin
          Swap := Seen[I];
          Seen[I] := Seen[J];
          Seen[J] := Swap;
          Inc(I);
          Dec(J);
        end;
      until I > J;
      { The longer part goes on here, so that this does not go too deep. }
      if J - First < Last - I then
      begin
        Sort(First, J);
        First := I;
      end
      else
      begin
        Sort(I, Last);
        Last := J;
      end;
    end;
  end;

  { Before a face come all that are behind it. When some of them wait for each other, the
    farthest one of them begins. }
  procedure Take(At, Depth: Integer);
  var
    I: Integer;
  begin
    Seen[At].Done := True;
    if Depth < Deepest then
      for I := At + 1 to High(Seen) do
      begin
        if (Seen[I].Last <= Seen[At].First) or (Tests >= MostTests) then Break;
        if Seen[I].Done or (Seen[I].Left >= Seen[At].Right) or
          (Seen[I].Right <= Seen[At].Left) or (Seen[I].Bottom >= Seen[At].Top) or
          (Seen[I].Top <= Seen[At].Bottom) then Continue;
        Inc(Tests);
        if IsBehind(Seen[I], Seen[At]) and not IsBehind(Seen[At], Seen[I]) then
          Take(I, Depth + 1);
      end;
    Result[N] := Seen[At].Index;
    Inc(N);
  end;

var
  I: Integer;
begin
  Seen := nil;
  SetLength(Seen, Length(Faces));
  Close := 0;
  for I := 0 to High(Faces) do
  begin
    Seen[I].Index := I;
    Look(Seen[I], Faces[I]);
    Close := Max(Close, Max(Abs(Seen[I].First), Abs(Seen[I].Last)));
  end;
  { Far away the numbers are less exact. }
  Close := Same + Close * 1e-7;
  if Length(Seen) > 1 then Sort(0, High(Seen));
  Result := nil;
  SetLength(Result, Length(Faces));
  N := 0;
  Tests := 0;
  for I := 0 to High(Seen) do
    if not Seen[I].Done then Take(I, 0);
end;

end.
