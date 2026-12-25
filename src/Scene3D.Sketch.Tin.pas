{ Triangles between points and lines as they are seen from above, as few thin ones as possible
  (a constrained Delaunay triangulation).

  The places are rounded to whole numbers inside, so that every question about left and right
  has an exact answer. The heights play no part here. }
unit Scene3D.Sketch.Tin;

{$mode delphi}{$H+}

interface

uses
  Math, Scene3D.Geometry;

type
  { What an edge between two triangles is. All but lkNone stay whatever is added. }
  TTinLine = (lkNone, lkLine, lkBorder);

  TTinTriangle = record
    { Against the clock }
    Corners: array[0..2] of Integer;
    { Opposite of each corner }
    Beside: array[0..2] of Integer;
    Lines: array[0..2] of TTinLine;
  end;

  TTin = class
  private
    FX, FY: array of Int64;
    { A triangle at each point }
    FAt: array of Integer;
    FTriangles: array of TTinTriangle;
    FNumPoints, FNumTriangles, FLast: Integer;
    FLow: TVector3;
    FScale: Double;
    FStack: array of Integer;
    FNumStack: Integer;
    { The points that AddLine has made }
    FCrossings: Integer;
    FDepths: array of Integer;
    function NewPoint(X, Y: Int64): Integer;
    function NewTriangle: Integer;
    procedure SetTriangle(Index, A, B, C, BesideA, BesideB, BesideC: Integer;
      LineA, LineB, LineC: TTinLine);
    procedure Rejoin(Index, Before, After: Integer);
    function Side(A, B, C: Integer): Int64;
    function CornerOf(Index, Point: Integer): Integer;
    { Which edge of a triangle leads to the other one }
    function EdgeTo(Index, Other: Integer): Integer;
    function IsInCircle(Index, Point: Integer): Boolean;
    procedure Push(Index: Integer);
    procedure Settle(Point: Integer);
    procedure Flip(Index, Edge: Integer);
    procedure SplitTriangle(Index, Point: Integer);
    function SplitLine(Index, Edge, Point: Integer): Boolean;
    function Locate(X, Y: Int64): Integer;
    { The triangle with an edge from A to B, and the number of that edge }
    function FindEdge(A, B: Integer; out Index, Edge: Integer): Boolean;
    function GetPoint(Index: Integer): TVector3;
    function GetTriangle(Index: Integer): TTinTriangle;
    function GetDepth(Index: Integer): Integer;
    procedure FindDepths;
  public
    { All points have to be in this box. }
    constructor Create(const Box: TBox3);
    { The number of a point, which is an older one when there is one at the same place }
    function AddPoint(const P: TVector3): Integer;
    { An edge from A to B that goes through all points on its way. Where it crosses another
      line there is a new point. False when that is too close to other points. }
    function AddLine(A, B: Integer; Kind: TTinLine = lkLine): Boolean;
    { Whether the triangle is only there to begin with }
    function IsOutside(Index: Integer): Boolean;
    { How many borders are around a triangle }
    property Depths[Index: Integer]: Integer read GetDepth;
    { Without heights. The first three are not real ones. }
    property Points[Index: Integer]: TVector3 read GetPoint;
    property Triangles[Index: Integer]: TTinTriangle read GetTriangle;
    property NumPoints: Integer read FNumPoints;
    property NumTriangles: Integer read FNumTriangles;
  end;

implementation

const
  { How far the whole numbers go, and the corners of the first triangle }
  Range = 1 shl 26;
  Far = Int64(1) shl 29;

constructor TTin.Create(const Box: TBox3);
begin
  inherited Create;
  FLow := Box.Min;
  FScale := Range / Max(1e-3, Max(Box.Max.X - Box.Min.X, Box.Max.Y - Box.Min.Y));
  NewPoint(-Far, -Far);
  NewPoint(Far, -Far);
  NewPoint(0, Far);
  NewTriangle;
  SetTriangle(0, 0, 1, 2, -1, -1, -1, lkNone, lkNone, lkNone);
end;

function TTin.NewPoint(X, Y: Int64): Integer;
begin
  Result := FNumPoints;
  Inc(FNumPoints);
  if FNumPoints > Length(FX) then
  begin
    SetLength(FX, FNumPoints * 2);
    SetLength(FY, Length(FX));
    SetLength(FAt, Length(FX));
  end;
  FX[Result] := X;
  FY[Result] := Y;
  FAt[Result] := -1;
end;

function TTin.NewTriangle: Integer;
begin
  Result := FNumTriangles;
  Inc(FNumTriangles);
  if FNumTriangles > Length(FTriangles) then
    SetLength(FTriangles, FNumTriangles * 2);
  FDepths := nil;
end;

procedure TTin.SetTriangle(Index, A, B, C, BesideA, BesideB, BesideC: Integer;
  LineA, LineB, LineC: TTinLine);
begin
  with FTriangles[Index] do
  begin
    Corners[0] := A;
    Corners[1] := B;
    Corners[2] := C;
    Beside[0] := BesideA;
    Beside[1] := BesideB;
    Beside[2] := BesideC;
    Lines[0] := LineA;
    Lines[1] := LineB;
    Lines[2] := LineC;
  end;
  FAt[A] := Index;
  FAt[B] := Index;
  FAt[C] := Index;
end;

{ The neighbor has another triangle beside it now. }
procedure TTin.Rejoin(Index, Before, After: Integer);
var
  I: Integer;
begin
  if Index < 0 then Exit;
  for I := 0 to 2 do
    if FTriangles[Index].Beside[I] = Before then
    begin
      FTriangles[Index].Beside[I] := After;
      Exit;
    end;
end;

{ More than zero when C is at the left of the way from A to B }
function TTin.Side(A, B, C: Integer): Int64;
begin
  Result := (FX[B] - FX[A]) * (FY[C] - FY[A]) - (FY[B] - FY[A]) * (FX[C] - FX[A]);
end;

function TTin.CornerOf(Index, Point: Integer): Integer;
begin
  for Result := 0 to 2 do
    if FTriangles[Index].Corners[Result] = Point then Exit;
  Result := -1;
end;

function TTin.EdgeTo(Index, Other: Integer): Integer;
begin
  for Result := 0 to 2 do
    if FTriangles[Index].Beside[Result] = Other then Exit;
  Result := -1;
end;

function TTin.IsInCircle(Index, Point: Integer): Boolean;
var
  X, Y, Q: array[0..2] of Double;
  I: Integer;
  A, B, C: Double;
begin
  { What is close to the first corners is only a picture of far away. }
  for I := 0 to 2 do
    with FTriangles[Index] do
    begin
      X[I] := FX[Corners[I]] - FX[Point];
      Y[I] := FY[Corners[I]] - FY[Point];
      Q[I] := X[I] * X[I] + Y[I] * Y[I];
    end;
  A := Q[0] * (X[1] * Y[2] - X[2] * Y[1]);
  B := Q[1] * (X[2] * Y[0] - X[0] * Y[2]);
  C := Q[2] * (X[0] * Y[1] - X[1] * Y[0]);
  Result := A + B + C > 1e-10 * (Abs(A) + Abs(B) + Abs(C));
end;

procedure TTin.Push(Index: Integer);
begin
  if FNumStack = Length(FStack) then
    SetLength(FStack, FNumStack * 2 + 16);
  FStack[FNumStack] := Index;
  Inc(FNumStack);
end;

{ Turns the edge into the other diagonal. The triangle keeps the corner opposite of it, and
  both have the two corners that it goes between now. }
procedure TTin.Flip(Index, Edge: Integer);
var
  T, U: TTinTriangle;
  Other, E, F: Integer;
begin
  T := FTriangles[Index];
  Other := T.Beside[Edge];
  U := FTriangles[Other];
  E := Edge;
  F := EdgeTo(Other, Index);
  { T is P, A, B and U is Q, B, A. }
  SetTriangle(Index, T.Corners[E], T.Corners[(E + 1) mod 3], U.Corners[F],
    U.Beside[(F + 1) mod 3], Other, T.Beside[(E + 2) mod 3],
    U.Lines[(F + 1) mod 3], lkNone, T.Lines[(E + 2) mod 3]);
  SetTriangle(Other, U.Corners[F], U.Corners[(F + 1) mod 3], T.Corners[E],
    T.Beside[(E + 1) mod 3], Index, U.Beside[(F + 2) mod 3],
    T.Lines[(E + 1) mod 3], lkNone, U.Lines[(F + 2) mod 3]);
  Rejoin(U.Beside[(F + 1) mod 3], Other, Index);
  Rejoin(T.Beside[(E + 1) mod 3], Index, Other);
end;

{ Flips what is around a new point until all circles are empty }
procedure TTin.Settle(Point: Integer);
var
  Index, Edge, Other, Opposite: Integer;
begin
  while FNumStack > 0 do
  begin
    Dec(FNumStack);
    Index := FStack[FNumStack];
    Edge := CornerOf(Index, Point);
    if Edge < 0 then Continue;
    Other := FTriangles[Index].Beside[Edge];
    if (Other < 0) or (FTriangles[Index].Lines[Edge] <> lkNone) then Continue;
    Opposite := FTriangles[Other].Corners[EdgeTo(Other, Index)];
    if not IsInCircle(Index, Opposite) then Continue;
    { Rounding can say so for four points that are no such figure. }
    if (Side(Point, FTriangles[Index].Corners[(Edge + 1) mod 3], Opposite) <= 0) or
      (Side(Opposite, FTriangles[Index].Corners[(Edge + 2) mod 3], Point) <= 0) then Continue;
    Flip(Index, Edge);
    Push(Index);
    Push(Other);
  end;
end;

procedure TTin.SplitTriangle(Index, Point: Integer);
var
  T: TTinTriangle;
  B, C: Integer;
begin
  T := FTriangles[Index];
  B := NewTriangle;
  C := NewTriangle;
  SetTriangle(Index, Point, T.Corners[1], T.Corners[2], T.Beside[0], B, C,
    T.Lines[0], lkNone, lkNone);
  SetTriangle(B, Point, T.Corners[2], T.Corners[0], T.Beside[1], C, Index,
    T.Lines[1], lkNone, lkNone);
  SetTriangle(C, Point, T.Corners[0], T.Corners[1], T.Beside[2], Index, B,
    T.Lines[2], lkNone, lkNone);
  Rejoin(T.Beside[1], Index, B);
  Rejoin(T.Beside[2], Index, C);
  Push(Index);
  Push(B);
  Push(C);
end;

{ Both parts are what the edge was. False when the point would turn a triangle over. }
function TTin.SplitLine(Index, Edge, Point: Integer): Boolean;
var
  T, U: TTinTriangle;
  Other, F, P, Q, A, B, NewT, NewU: Integer;
  Kind: TTinLine;
begin
  Result := False;
  T := FTriangles[Index];
  Other := T.Beside[Edge];
  if Other < 0 then Exit;
  U := FTriangles[Other];
  F := EdgeTo(Other, Index);
  P := T.Corners[Edge];
  A := T.Corners[(Edge + 1) mod 3];
  B := T.Corners[(Edge + 2) mod 3];
  Q := U.Corners[F];
  if (Side(P, A, Point) <= 0) or (Side(B, P, Point) <= 0) or (Side(Q, B, Point) <= 0) or
    (Side(A, Q, Point) <= 0) then Exit;
  Kind := T.Lines[Edge];
  NewT := NewTriangle;
  NewU := NewTriangle;
  { Beside A and beside B, first on the side of P }
  SetTriangle(Index, Point, P, A, T.Beside[(Edge + 2) mod 3], Other, NewT,
    T.Lines[(Edge + 2) mod 3], Kind, lkNone);
  SetTriangle(NewT, Point, B, P, T.Beside[(Edge + 1) mod 3], Index, NewU,
    T.Lines[(Edge + 1) mod 3], lkNone, Kind);
  SetTriangle(Other, Point, A, Q, U.Beside[(F + 1) mod 3], NewU, Index,
    U.Lines[(F + 1) mod 3], lkNone, Kind);
  SetTriangle(NewU, Point, Q, B, U.Beside[(F + 2) mod 3], NewT, Other,
    U.Lines[(F + 2) mod 3], Kind, lkNone);
  Rejoin(T.Beside[(Edge + 1) mod 3], Index, NewT);
  Rejoin(U.Beside[(F + 2) mod 3], Other, NewU);
  Push(Index);
  Push(NewT);
  Push(Other);
  Push(NewU);
  Result := True;
end;

function TTin.Locate(X, Y: Int64): Integer;
var
  I, J, Steps, A, B: Integer;

  function IsRight(Index, Edge: Integer): Boolean;
  begin
    A := FTriangles[Index].Corners[(Edge + 1) mod 3];
    B := FTriangles[Index].Corners[(Edge + 2) mod 3];
    Result := (FX[B] - FX[A]) * (Y - FY[A]) - (FY[B] - FY[A]) * (X - FX[A]) < 0;
  end;

begin
  Result := Min(FLast, FNumTriangles - 1);
  { Not always the same edge first, or the walk could go around in a circle. }
  for Steps := 0 to FNumTriangles do
  begin
    J := -1;
    for I := 0 to 2 do
      if (FTriangles[Result].Beside[(I + Steps) mod 3] >= 0) and
        IsRight(Result, (I + Steps) mod 3) then
      begin
        J := (I + Steps) mod 3;
        Break;
      end;
    if J < 0 then Exit;
    Result := FTriangles[Result].Beside[J];
  end;
  for Result := 0 to FNumTriangles - 1 do
    if not IsRight(Result, 0) and not IsRight(Result, 1) and not IsRight(Result, 2) then Exit;
  Result := 0;
end;

function TTin.AddPoint(const P: TVector3): Integer;
var
  X, Y: Int64;
  Index, I: Integer;
begin
  X := EnsureRange(Round((P.X - FLow.X) * FScale), 0, Range);
  Y := EnsureRange(Round((P.Y - FLow.Y) * FScale), 0, Range);
  Index := Locate(X, Y);
  for I := 0 to 2 do
  begin
    Result := FTriangles[Index].Corners[I];
    if (FX[Result] = X) and (FY[Result] = Y) then Exit;
  end;
  Result := NewPoint(X, Y);
  for I := 0 to 2 do
    if Side(FTriangles[Index].Corners[(I + 1) mod 3], FTriangles[Index].Corners[(I + 2) mod 3],
      Result) = 0 then
    begin
      SplitLine(Index, I, Result);
      Settle(Result);
      FLast := FAt[Result];
      Exit;
    end;
  SplitTriangle(Index, Result);
  Settle(Result);
  FLast := FAt[Result];
end;

function TTin.FindEdge(A, B: Integer; out Index, Edge: Integer): Boolean;
var
  Start, Corner: Integer;
begin
  Start := FAt[A];
  Index := Start;
  repeat
    Corner := CornerOf(Index, A);
    if FTriangles[Index].Corners[(Corner + 1) mod 3] = B then
    begin
      Edge := (Corner + 2) mod 3;
      Exit(True);
    end;
    { Around the point against the clock }
    Index := FTriangles[Index].Beside[(Corner + 1) mod 3];
  until (Index < 0) or (Index = Start);
  Result := False;
  if Index >= 0 then Exit;
  { The triangles do not go all around the first corners, so the other way, too }
  Index := Start;
  repeat
    Corner := CornerOf(Index, A);
    if FTriangles[Index].Corners[(Corner + 1) mod 3] = B then
    begin
      Edge := (Corner + 2) mod 3;
      Exit(True);
    end;
    Index := FTriangles[Index].Beside[(Corner + 2) mod 3];
  until Index < 0;
end;

function TTin.AddLine(A, B: Integer; Kind: TTinLine): Boolean;
var
  Index, Edge, Start, Corner, P, Q, S, N, First, Tries, I: Integer;
  { The edges in the way, from right to left, and those that came instead }
  Crossed, Fresh: array of Integer;
  SP, SQ: Int64;
  T: Double;
  Again: Boolean;

  procedure Mark(Index, Edge: Integer);
  var
    Other: Integer;
  begin
    if FTriangles[Index].Lines[Edge] < Kind then
      FTriangles[Index].Lines[Edge] := Kind;
    Other := FTriangles[Index].Beside[Edge];
    if Other >= 0 then
      FTriangles[Other].Lines[EdgeTo(Other, Index)] := FTriangles[Index].Lines[Edge];
    FDepths := nil;
  end;

  procedure Keep(P, Q: Integer);
  begin
    SetLength(Crossed, Length(Crossed) + 2);
    Crossed[High(Crossed) - 1] := P;
    Crossed[High(Crossed)] := Q;
  end;

begin
  if A = B then Exit(True);
  if FindEdge(A, B, Index, Edge) then
  begin
    Mark(Index, Edge);
    Exit(True);
  end;

  { Where the way leaves the triangles around A }
  Start := FAt[A];
  Index := Start;
  repeat
    Corner := CornerOf(Index, A);
    P := FTriangles[Index].Corners[(Corner + 1) mod 3];
    Q := FTriangles[Index].Corners[(Corner + 2) mod 3];
    SP := Side(A, B, P);
    SQ := Side(A, B, Q);
    if (SP = 0) and ((FX[P] - FX[A]) * (FX[B] - FX[A]) + (FY[P] - FY[A]) * (FY[B] - FY[A]) > 0)
    then
    begin
      { A point on the way }
      Mark(Index, (Corner + 2) mod 3);
      Exit(AddLine(P, B, Kind));
    end;
    if (SP < 0) and (SQ > 0) then Break;
    Index := FTriangles[Index].Beside[(Corner + 1) mod 3];
    if (Index < 0) or (Index = Start) then Exit(False);
  until False;

  Crossed := nil;
  Edge := Corner;
  repeat
    if FTriangles[Index].Lines[Edge] <> lkNone then
    begin
      { Two lines cross. }
      if FCrossings > 1000000 then Exit(False);
      Inc(FCrossings);
      SP := Side(A, B, P);
      SQ := Side(A, B, Q);
      T := SP / (SP - SQ);
      N := NewPoint(Round(FX[P] + (FX[Q] - FX[P]) * T), Round(FY[P] + (FY[Q] - FY[P]) * T));
      if ((FX[N] = FX[P]) and (FY[N] = FY[P])) or ((FX[N] = FX[Q]) and (FY[N] = FY[Q])) or
        not SplitLine(Index, Edge, N) then
      begin
        { The end of the other line is as good. }
        Dec(FNumPoints);
        if T < 0.5 then N := P else N := Q;
        if (Abs(FX[P] + (FX[Q] - FX[P]) * T - FX[N]) > 4) or
          (Abs(FY[P] + (FY[Q] - FY[P]) * T - FY[N]) > 4) then Exit(False);
      end
      else
        Settle(N);
      if (N = A) or (N = B) then Exit(False);
      Result := AddLine(A, N, Kind);
      Exit(AddLine(N, B, Kind) and Result);
    end;
    Keep(P, Q);
    Start := FTriangles[Index].Beside[Edge];
    if Start < 0 then Exit(False);
    Corner := EdgeTo(Start, Index);
    Index := Start;
    S := FTriangles[Index].Corners[Corner];
    if S = B then Break;
    if Side(A, B, S) = 0 then
    begin
      Result := AddLine(A, S, Kind);
      Exit(AddLine(S, B, Kind) and Result);
    end;
    { P and Q are at both sides of the way again. }
    if Side(A, B, S) < 0 then
    begin
      Edge := CornerOf(Index, P);
      P := S;
    end
    else
    begin
      Edge := CornerOf(Index, Q);
      Q := S;
    end;
  until False;

  { Flips them until none is in the way }
  Fresh := nil;
  First := 0;
  Tries := 0;
  while First < Length(Crossed) do
  begin
    Inc(Tries);
    if Tries > 1000 + 40 * Length(Crossed) then Exit(False);
    P := Crossed[First];
    Q := Crossed[First + 1];
    Inc(First, 2);
    if not FindEdge(P, Q, Index, Edge) then Continue;
    Start := FTriangles[Index].Beside[Edge];
    S := FTriangles[Index].Corners[Edge];
    N := FTriangles[Start].Corners[EdgeTo(Start, Index)];
    if (Side(S, N, P) = 0) or (Side(S, N, Q) = 0) or
      ((Side(S, N, P) > 0) = (Side(S, N, Q) > 0)) then
    begin
      Keep(P, Q);
      Continue;
    end;
    Flip(Index, Edge);
    if (S <> A) and (S <> B) and (N <> A) and (N <> B) and
      ((Side(A, B, S) > 0) <> (Side(A, B, N) > 0)) then
      Keep(S, N)
    else
    begin
      SetLength(Fresh, Length(Fresh) + 2);
      Fresh[High(Fresh) - 1] := S;
      Fresh[High(Fresh)] := N;
    end;
  end;
  if not FindEdge(A, B, Index, Edge) then Exit(False);
  Mark(Index, Edge);

  Tries := 0;
  repeat
    Again := False;
    Inc(Tries);
    for I := 0 to Length(Fresh) div 2 - 1 do
    begin
      if not FindEdge(Fresh[I * 2], Fresh[I * 2 + 1], Index, Edge) then Continue;
      if FTriangles[Index].Lines[Edge] <> lkNone then Continue;
      Start := FTriangles[Index].Beside[Edge];
      S := FTriangles[Index].Corners[Edge];
      N := FTriangles[Start].Corners[EdgeTo(Start, Index)];
      if not IsInCircle(Index, N) or (Side(S, N, Fresh[I * 2]) = 0) or
        (Side(S, N, Fresh[I * 2 + 1]) = 0) or
        ((Side(S, N, Fresh[I * 2]) > 0) = (Side(S, N, Fresh[I * 2 + 1]) > 0)) then Continue;
      Flip(Index, Edge);
      Fresh[I * 2] := S;
      Fresh[I * 2 + 1] := N;
      Again := True;
    end;
  until not Again or (Tries > 50);
  Result := True;
end;

function TTin.GetPoint(Index: Integer): TVector3;
begin
  Result := Vector3(FLow.X + FX[Index] / FScale, FLow.Y + FY[Index] / FScale, 0);
end;

function TTin.GetTriangle(Index: Integer): TTinTriangle;
begin
  Result := FTriangles[Index];
end;

function TTin.IsOutside(Index: Integer): Boolean;
begin
  with FTriangles[Index] do
    Result := (Corners[0] < 3) or (Corners[1] < 3) or (Corners[2] < 3);
end;

procedure TTin.FindDepths;
var
  Level, Next: array of Integer;
  NumLevel, NumNext, I, J, Other, Depth: Integer;
begin
  SetLength(FDepths, FNumTriangles);
  for I := 0 to FNumTriangles - 1 do
    FDepths[I] := -1;
  Level := nil;
  Next := nil;
  SetLength(Level, FNumTriangles * 6 + 1);
  SetLength(Next, Length(Level));
  Level[0] := FAt[0];
  NumLevel := 1;
  Depth := 0;
  while NumLevel > 0 do
  begin
    NumNext := 0;
    I := 0;
    while I < NumLevel do
    begin
      if FDepths[Level[I]] < 0 then
      begin
        FDepths[Level[I]] := Depth;
        for J := 0 to 2 do
        begin
          Other := FTriangles[Level[I]].Beside[J];
          if (Other < 0) or (FDepths[Other] >= 0) then Continue;
          if FTriangles[Level[I]].Lines[J] = lkBorder then
          begin
            Next[NumNext] := Other;
            Inc(NumNext);
          end
          else
          begin
            Level[NumLevel] := Other;
            Inc(NumLevel);
          end;
        end;
      end;
      Inc(I);
    end;
    for I := 0 to NumNext - 1 do
      Level[I] := Next[I];
    NumLevel := NumNext;
    Inc(Depth);
  end;
end;

function TTin.GetDepth(Index: Integer): Integer;
begin
  if FDepths = nil then FindDepths;
  Result := FDepths[Index];
end;

end.
