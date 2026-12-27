{ The pattern that fills what a section plane cuts: lines as in the .pat files of CAD programs,
  or a picture that is repeated, over a color. Nothing here draws. }
unit Scene3D.Sketch.Hatch;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Math, Scene3D.Geometry;

type
  { Lines side by side }
  THatchLine = record
    { In degrees, against the clock }
    Angle: Double;
    { A point of the first one }
    X, Y: Double;
    { From one to the next: along the lines and across them }
    Along, Across: Double;
    { How long the pieces and the gaps after them are, in turns. A piece without a length is a
      point. Nil for lines without gaps. }
    Dashes: TArray<Double>;
  end;

  { Lengths are in inches of the pattern, which Scale makes larger. One is 25.4 mm. }
  TSketchHatch = record
    Name: string;
    { Red, green and blue, from the lowest byte }
    Color: LongWord;
    Lines: array of THatchLine;
    { A picture as a file. It is one inch wide and high. }
    Image: TBytes;
    ScaleX, ScaleY: Double;
    { The pattern turns before it gets its scale. In degrees, against the clock. }
    Angle: Double;
  end;
  { Things that can have a hatch have a list with it, or an empty one. }
  TSketchHatches = array of TSketchHatch;

  THatchPoint = record
    X, Y: Double;
  end;

  { How a hatch lies in a plane. It does not move with what is cut. }
  THatchPlane = record
    Origin, U, V: TVector3;
    ScaleX, ScaleY, TurnX, TurnY: Double;
    function ToPattern(const P: TVector3): THatchPoint;
    function ToWorld(X, Y: Double): TVector3;
  end;

  THatchPiece = record
    A, B: TVector3;
  end;
  THatchPieces = array of THatchPiece;

const
  InchLength = 25.4;

function NewHatch(const Name: string; Color: LongWord): TSketchHatch;
{ Both empty, or the same in every way }
function SameHatches(const A, B: TSketchHatches): Boolean;
function SameHatch(const A, B: TSketchHatch): Boolean;
function HatchPlane(const Hatch: TSketchHatch; const Origin, Normal: TVector3): THatchPlane;
{ The pieces of the lines inside of outlines in this plane, where every second space is inside.
  Lines that would be too many for a picture are left out evenly. Outlines has two points for
  each line. }
function HatchPieces(const Hatch: TSketchHatch; const Origin, Normal: TVector3;
  const Outlines: array of TVector3): THatchPieces;

implementation

const
  { Of one kind of lines }
  MostRows = 4000;
  MostPieces = 100000;
  { How long the points of a pattern are }
  PointLength = 0.01;

type
  TCrossing = record
    Row: Integer;
    X: Double;
  end;
  TCrossings = array of TCrossing;

function NewHatch(const Name: string; Color: LongWord): TSketchHatch;
begin
  Result := Default(TSketchHatch);
  Result.Name := Name;
  Result.Color := Color;
  Result.ScaleX := 1;
  Result.ScaleY := 1;
end;

function SameHatch(const A, B: TSketchHatch): Boolean;
var
  I, J: Integer;
begin
  Result := (A.Name = B.Name) and (A.Color = B.Color) and (A.ScaleX = B.ScaleX) and
    (A.ScaleY = B.ScaleY) and (A.Angle = B.Angle) and (Length(A.Lines) = Length(B.Lines)) and
    (Length(A.Image) = Length(B.Image));
  if not Result then Exit;
  if (Pointer(A.Image) <> Pointer(B.Image)) and
    not CompareMem(Pointer(A.Image), Pointer(B.Image), Length(A.Image)) then Exit(False);
  if Pointer(A.Lines) = Pointer(B.Lines) then Exit;
  for I := 0 to High(A.Lines) do
  begin
    if (A.Lines[I].Angle <> B.Lines[I].Angle) or (A.Lines[I].X <> B.Lines[I].X) or
      (A.Lines[I].Y <> B.Lines[I].Y) or (A.Lines[I].Along <> B.Lines[I].Along) or
      (A.Lines[I].Across <> B.Lines[I].Across) or
      (Length(A.Lines[I].Dashes) <> Length(B.Lines[I].Dashes)) then Exit(False);
    for J := 0 to High(A.Lines[I].Dashes) do
      if A.Lines[I].Dashes[J] <> B.Lines[I].Dashes[J] then Exit(False);
  end;
end;

function SameHatches(const A, B: TSketchHatches): Boolean;
var
  I: Integer;
begin
  if Pointer(A) = Pointer(B) then Exit(True);
  if Length(A) <> Length(B) then Exit(False);
  for I := 0 to High(A) do
    if not SameHatch(A[I], B[I]) then Exit(False);
  Result := True;
end;

function HatchPlane(const Hatch: TSketchHatch; const Origin, Normal: TVector3): THatchPlane;
var
  N: TVector3;
  Level: Double;
begin
  N := Normal;
  { As one sees it when one looks along the arrows of the plane }
  if (Abs(N.X) < 1e-6) and (Abs(N.Y) < 1e-6) then
    Result.U := Normalize3(Cross3(N, Vector3(0, 1, 0)))
  else
    Result.U := Normalize3(Cross3(N, Vector3(0, 0, 1)));
  Result.V := Cross3(Result.U, N);
  { It begins where one of the axes of the model goes through the plane. }
  Level := Dot3(Origin, N);
  Result.Origin := Vector3(0, 0, 0);
  if (Abs(N.Y) >= Abs(N.X)) and (Abs(N.Y) >= Abs(N.Z)) then
    Result.Origin.Y := Level / N.Y
  else if Abs(N.X) >= Abs(N.Z) then
    Result.Origin.X := Level / N.X
  else
    Result.Origin.Z := Level / N.Z;
  Result.ScaleX := Max(Abs(Hatch.ScaleX), 1e-6) * InchLength;
  Result.ScaleY := Max(Abs(Hatch.ScaleY), 1e-6) * InchLength;
  Result.TurnX := Cos(DegToRad(Hatch.Angle));
  Result.TurnY := Sin(DegToRad(Hatch.Angle));
end;

function THatchPlane.ToPattern(const P: TVector3): THatchPoint;
var
  Way: TVector3;
  X, Y: Double;
begin
  Way := Sub3(P, Origin);
  X := Dot3(Way, U) / ScaleX;
  Y := Dot3(Way, V) / ScaleY;
  Result.X := X * TurnX + Y * TurnY;
  Result.Y := Y * TurnX - X * TurnY;
end;

function THatchPlane.ToWorld(X, Y: Double): TVector3;
begin
  Result := Add3(Origin, Add3(Scale3(U, (X * TurnX - Y * TurnY) * ScaleX),
    Scale3(V, (X * TurnY + Y * TurnX) * ScaleY)));
end;

function Before(const A, B: TCrossing): Boolean;
begin
  if A.Row <> B.Row then Exit(A.Row < B.Row);
  Result := A.X < B.X;
end;

procedure SortCrossings(var Items: TCrossings; First, Last: Integer);
var
  I, J: Integer;
  Middle, Swap: TCrossing;
begin
  while First < Last do
  begin
    I := First;
    J := Last;
    Middle := Items[(First + Last) div 2];
    repeat
      while Before(Items[I], Middle) do Inc(I);
      while Before(Middle, Items[J]) do Dec(J);
      if I <= J then
      begin
        Swap := Items[I];
        Items[I] := Items[J];
        Items[J] := Swap;
        Inc(I);
        Dec(J);
      end;
    until I > J;
    { The shorter part first, so that this does not go deep }
    if J - First < Last - I then
    begin
      SortCrossings(Items, First, J);
      First := I;
    end
    else
    begin
      SortCrossings(Items, I, Last);
      Last := J;
    end;
  end;
end;

function HatchPieces(const Hatch: TSketchHatch; const Origin, Normal: TVector3;
  const Outlines: array of TVector3): THatchPieces;
var
  Space: THatchPlane;
  Points, Turned: array of THatchPoint;
  Crossings: TCrossings;
  Count, NumCrossings, I, L, Step: Integer;
  C, S, LowY, HighY, Height, Shift, Period, Long: Double;

  { From one end to the other one, in the directions of these lines }
  procedure Add(X1, X2, Y: Double);
  begin
    if Count = Length(Result) then SetLength(Result, Count * 2 + 64);
    Result[Count].A := Space.ToWorld(Hatch.Lines[L].X + X1 * C - Y * S,
      Hatch.Lines[L].Y + X1 * S + Y * C);
    Result[Count].B := Space.ToWorld(Hatch.Lines[L].X + X2 * C - Y * S,
      Hatch.Lines[L].Y + X2 * S + Y * C);
    Inc(Count);
  end;

  procedure AddDashes(X1, X2, Y, Start: Double);
  var
    Place, Last: Double;
    K: Integer;
  begin
    Place := Start + Floor((X1 - Start) / Period) * Period;
    K := 0;
    while Place < X2 do
    begin
      Last := Place + Hatch.Lines[L].Dashes[K];
      if not Odd(K) then
      begin
        if Last - Place < PointLength then Last := Place + PointLength;
        if Last > X1 then Add(Max(Place, X1), Min(Last, X2), Y);
        Last := Place + Hatch.Lines[L].Dashes[K];
      end;
      Place := Last;
      K := (K + 1) mod Length(Hatch.Lines[L].Dashes);
    end;
  end;

  { Where the lines go through a line of an outline }
  procedure Cross(const P, Q: THatchPoint);
  var
    Row, Last: Integer;
    Y: Double;
  begin
    if P.Y > Q.Y then
    begin
      Cross(Q, P);
      Exit;
    end;
    Row := 0;
    Last := 0;
    if Height > 0 then
    begin
      Row := Ceil(P.Y / Height / Step) * Step;
      Last := Ceil(Q.Y / Height / Step) * Step - Step;
    end
    else if (P.Y > 0) or (Q.Y <= 0) then
      Last := -1;
    while Row <= Last do
    begin
      if NumCrossings = Length(Crossings) then
        SetLength(Crossings, NumCrossings * 2 + 64);
      Y := Row * Height;
      Crossings[NumCrossings].Row := Row;
      Crossings[NumCrossings].X := P.X + (Q.X - P.X) * (Y - P.Y) / (Q.Y - P.Y);
      Inc(NumCrossings);
      Inc(Row, Step);
    end;
  end;

begin
  Result := nil;
  Count := 0;
  if (Hatch.Lines = nil) or (Length(Outlines) = 0) then Exit;
  Space := HatchPlane(Hatch, Origin, Normal);
  Points := nil;
  Turned := nil;
  Crossings := nil;
  SetLength(Points, Length(Outlines));
  SetLength(Turned, Length(Outlines));
  for I := 0 to High(Outlines) do
    Points[I] := Space.ToPattern(Outlines[I]);
  for L := 0 to High(Hatch.Lines) do
  begin
    C := Cos(DegToRad(Hatch.Lines[L].Angle));
    S := Sin(DegToRad(Hatch.Lines[L].Angle));
    Height := Abs(Hatch.Lines[L].Across);
    Shift := Hatch.Lines[L].Along;
    if Hatch.Lines[L].Across < 0 then Shift := -Shift;
    LowY := MaxDouble;
    HighY := -MaxDouble;
    for I := 0 to High(Points) do
    begin
      Turned[I].X := (Points[I].X - Hatch.Lines[L].X) * C + (Points[I].Y - Hatch.Lines[L].Y) * S;
      Turned[I].Y := (Points[I].Y - Hatch.Lines[L].Y) * C - (Points[I].X - Hatch.Lines[L].X) * S;
      LowY := Min(LowY, Turned[I].Y);
      HighY := Max(HighY, Turned[I].Y);
    end;
    Step := 1;
    if Height > 0 then
    begin
      { Such a pattern is not made for something so large. }
      if Max(Abs(LowY), Abs(HighY)) / Height > MaxInt / 4 then Continue;
      Step := Max(1, Ceil((HighY - LowY) / Height / MostRows));
    end;
    NumCrossings := 0;
    for I := 0 to High(Turned) div 2 do
      Cross(Turned[I * 2], Turned[I * 2 + 1]);
    SortCrossings(Crossings, 0, NumCrossings - 1);
    Period := 0;
    for I := 0 to High(Hatch.Lines[L].Dashes) do
      Period := Period + Hatch.Lines[L].Dashes[I];
    Long := 0;
    I := 0;
    while I < NumCrossings - 1 do
    begin
      if Crossings[I].Row <> Crossings[I + 1].Row then
      begin
        Inc(I);
        Continue;
      end;
      Long := Long + Crossings[I + 1].X - Crossings[I].X;
      Inc(I, 2);
    end;
    if (Period <= 0) or (Long / Period * Length(Hatch.Lines[L].Dashes) > MostPieces) then
      Period := 0;
    I := 0;
    while I < NumCrossings - 1 do
    begin
      if Crossings[I].Row <> Crossings[I + 1].Row then
      begin
        Inc(I);
        Continue;
      end;
      if Period > 0 then
        AddDashes(Crossings[I].X, Crossings[I + 1].X, Crossings[I].Row * Height,
          Crossings[I].Row * Shift)
      else if Crossings[I + 1].X > Crossings[I].X then
        Add(Crossings[I].X, Crossings[I + 1].X, Crossings[I].Row * Height);
      Inc(I, 2);
    end;
  end;
  SetLength(Result, Count);
end;

end.
