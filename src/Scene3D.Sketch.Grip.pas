{ Circles, polygons and arcs change as a whole when one of their points moves: a circle gets
  another radius, an arc another end or another height. }
unit Scene3D.Sketch.Grip;

{$mode delphi}{$H+}

interface

uses
  Math, Scene3D.Geometry, Scene3D.Sketch.Model, Scene3D.Sketch.Snap;

type
  { gkEnd turns and stretches an arc around its other end. gkHeight leaves both ends. }
  TGripKind = (gkRadius, gkEnd, gkHeight);

  TCurveGrip = record
    Kind: TGripKind;
    { The points of the curve, one after the other, and where they were }
    Points: TIndexes;
    Old: TVectors;
    { What the mouse holds }
    Spot: TVector3;
    { The middle of a circle, the other end of an arc }
    Fixed: TVector3;
    Normal: TVector3;
    { What the mouse holds goes along this line. Zero when it can go anywhere in the plane. }
    Way: TVector3;
  end;
  TCurveGrips = TArray<TCurveGrip>;

{ What the mouse holds of the curve that Edge belongs to, or of the ones that end where it
  does. Between the ends of a prism, these are the polygons at both. Held is the point that the
  mouse is at. Nil when it only holds the curve as it is. }
function FindGrips(Model: TSketchModel; Camera: TCamera3D; Edge: Integer; X, Y: Double;
  out Held: TVector3): TCurveGrips;
{ The same for the side of a cylinder or a cone, where the edges between its ends are soft }
function FindSideGrips(Model: TSketchModel; Camera: TCamera3D; Face: Integer; X, Y: Double;
  out Held: TVector3): TCurveGrips;
{ The new places of the points when what the mouse holds goes to Target }
function GripPlaces(const Grip: TCurveGrip; const Target: TVector3): TVectors;
{ From A to B, over a point that is so high above the middle between them in the direction of
  Side }
function ArcBetween(const A, B, Side: TVector3; Height: Double; Sides: Integer): TVectors;

implementation

type
  TChain = record
    Points: TIndexes;
    Closed: Boolean;
    Center, Normal: TVector3;
    Radius: Double;
  end;

{ The points of a curve in their order. False when it is not one line, or not round. }
function FindChain(Model: TSketchModel; Curve: Integer; out Chain: TChain): Boolean;
var
  Edges: TIndexes;
  Used: array of Boolean;
  I, J, Start, Point, Count, N: Integer;
  P: TVector3;
begin
  Result := False;
  Chain := Default(TChain);
  Edges := nil;
  for I := 0 to Model.NumEdges - 1 do
    if not Model.Edges[I].Dead and (Model.Edges[I].Curve = Curve) then
      Edges := Edges + [I];
  if Length(Edges) < 2 then Exit;
  Start := Model.Edges[Edges[0]].A;
  Chain.Closed := True;
  for I := 0 to High(Edges) do
    for J := 0 to 1 do
    begin
      Point := Model.Edges[Edges[I]].A;
      if J = 1 then Point := Model.Edges[Edges[I]].B;
      Count := 0;
      for N := 0 to High(Edges) do
        if (Model.Edges[Edges[N]].A = Point) or (Model.Edges[Edges[N]].B = Point) then
          Inc(Count);
      if Count > 2 then Exit;
      if (Count = 1) and Chain.Closed then
      begin
        Chain.Closed := False;
        Start := Point;
      end;
    end;
  Used := nil;
  SetLength(Used, Length(Edges));
  Point := Start;
  Chain.Points := [Start];
  repeat
    N := -1;
    for I := 0 to High(Edges) do
      if not Used[I] and
        ((Model.Edges[Edges[I]].A = Point) or (Model.Edges[Edges[I]].B = Point)) then
      begin
        N := I;
        Break;
      end;
    if N < 0 then Break;
    Used[N] := True;
    if Model.Edges[Edges[N]].A = Point then
      Point := Model.Edges[Edges[N]].B
    else
      Point := Model.Edges[Edges[N]].A;
    if Point <> Start then
      Chain.Points := Chain.Points + [Point];
  until Point = Start;
  Count := Length(Chain.Points);
  if (Count < 3) or (Count <> Length(Edges) + Ord(not Chain.Closed)) then Exit;
  if not CircleThrough(Model.Points[Chain.Points[0]], Model.Points[Chain.Points[Count div 3]],
    Model.Points[Chain.Points[Count * 2 div 3]], Chain.Center, Chain.Normal) then Exit;
  Chain.Radius := Length3(Sub3(Model.Points[Start], Chain.Center));
  for I := 0 to Count - 1 do
  begin
    P := Sub3(Model.Points[Chain.Points[I]], Chain.Center);
    if (Abs(Length3(P) - Chain.Radius) > Chain.Radius * 1e-3) or
      (Abs(Dot3(P, Chain.Normal)) > Chain.Radius * 1e-3) then Exit;
  end;
  Result := True;
end;

function NewGrip(Model: TSketchModel; const Chain: TChain; Kind: TGripKind): TCurveGrip;
var
  I: Integer;
begin
  Result := Default(TCurveGrip);
  Result.Kind := Kind;
  Result.Points := Chain.Points;
  Result.Normal := Chain.Normal;
  SetLength(Result.Old, Length(Chain.Points));
  for I := 0 to High(Result.Old) do
    Result.Old[I] := Model.Points[Chain.Points[I]];
end;

{ A circle is held at four points: where it was begun, and at each quarter from there. When it
  has corners on the axes, these are the ones. }
function HoldsRadius(Model: TSketchModel; Camera: TCamera3D; const Chain: TChain;
  X, Y: Double; out Grip: TCurveGrip): Boolean;
const
  Axes: array[0..2] of TVector3 = ((X: 1; Y: 0; Z: 0), (X: 0; Y: 1; Z: 0), (X: 0; Y: 0; Z: 1));
var
  U, V, Way, Side, P, Spot: TVector3;
  I, J, Quarter: Integer;
  D1, D2, Best, Pixels: Double;
begin
  Result := False;
  Grip := NewGrip(Model, Chain, gkRadius);
  Grip.Fixed := Chain.Center;
  U := Normalize3(Sub3(Grip.Old[0], Chain.Center));
  for I := 0 to High(Grip.Old) do
  begin
    P := Normalize3(Sub3(Grip.Old[I], Chain.Center));
    for J := 0 to 2 do
      if Length3(Cross3(P, Axes[J])) < 1e-4 then U := P;
  end;
  V := Cross3(Chain.Normal, U);
  Best := PointReach;
  for Quarter := 0 to 3 do
  begin
    case Quarter of
      0: Way := U;
      1: Way := V;
      2: Way := Scale3(U, -1);
    else
      Way := Scale3(V, -1);
    end;
    Side := Cross3(Chain.Normal, Way);
    for I := 0 to High(Grip.Old) do
    begin
      P := Sub3(Grip.Old[I], Chain.Center);
      Spot := Sub3(Grip.Old[(I + 1) mod Length(Grip.Old)], Chain.Center);
      D1 := Dot3(P, Side);
      D2 := Dot3(Spot, Side);
      if (Dot3(Add3(P, Spot), Way) <= 0) or (D1 * D2 > 0) or (Abs(D1 - D2) < 1e-12) then
        Continue;
      Spot := Add3(Grip.Old[I], Scale3(Sub3(Spot, P), D1 / (D1 - D2)));
      Pixels := PixelsFrom(Camera, Spot, X, Y);
      if Pixels >= Best then Continue;
      Best := Pixels;
      Grip.Spot := Spot;
      Grip.Way := Way;
      Result := True;
    end;
  end;
end;

function HoldsEnd(Model: TSketchModel; const Chain: TChain; Point: Integer;
  out Grip: TCurveGrip): Boolean;
begin
  Grip := NewGrip(Model, Chain, gkEnd);
  Result := not Chain.Closed and
    ((Point = Chain.Points[0]) or (Point = Chain.Points[High(Chain.Points)]));
  if not Result then Exit;
  Grip.Spot := Model.Points[Point];
  if Point = Chain.Points[0] then
    Grip.Fixed := Grip.Old[High(Grip.Old)]
  else
    Grip.Fixed := Grip.Old[0];
end;

function HoldsHeight(Model: TSketchModel; Camera: TCamera3D; const Chain: TChain;
  X, Y: Double; out Grip: TCurveGrip): Boolean;
var
  Middle: TVector3;
  N: Integer;
begin
  Grip := NewGrip(Model, Chain, gkHeight);
  N := Length(Grip.Old);
  Grip.Spot := Scale3(Add3(Grip.Old[(N - 1) div 2], Grip.Old[N div 2]), 0.5);
  Middle := Scale3(Add3(Grip.Old[0], Grip.Old[N - 1]), 0.5);
  Grip.Way := Sub3(Grip.Spot, Middle);
  Result := (Length3(Grip.Way) > SamePoint) and
    (PixelsFrom(Camera, Grip.Spot, X, Y) < PointReach);
  if Result then
    Grip.Way := Normalize3(Grip.Way);
end;

{ The curves at both ends of an edge, when it is between two points where these are held.
  Pixels is how far away the mouse is from it. }
function HoldsSide(Model: TSketchModel; Camera: TCamera3D; Edge: Integer; X, Y: Double;
  out Held: TVector3; out Pixels: Double): TCurveGrips;
var
  A, B, Along: TVector3;
  AX, AY, BX, BY, Place: Double;

  { The curve that a point belongs to, held there }
  function HeldAt(Point: Integer; PX, PY: Double; out Grip: TCurveGrip): Boolean;
  var
    I: Integer;
    Chain: TChain;
  begin
    for I := 0 to Model.NumEdges - 1 do
      if not Model.Edges[I].Dead and (Model.Edges[I].Curve <> 0) and
        ((Model.Edges[I].A = Point) or (Model.Edges[I].B = Point)) then
        Exit(FindChain(Model, Model.Edges[I].Curve, Chain) and Chain.Closed and
          HoldsRadius(Model, Camera, Chain, PX, PY, Grip) and
          (Length3(Sub3(Grip.Spot, Model.Points[Point])) <= SamePoint));
    Result := False;
  end;

begin
  Result := nil;
  Pixels := MaxDouble;
  A := Model.Points[Model.Edges[Edge].A];
  B := Model.Points[Model.Edges[Edge].B];
  if (Model.Edges[Edge].Curve <> 0) or not Camera.Project(A, AX, AY) or
    not Camera.Project(B, BX, BY) then Exit;
  Place := Sqr(BX - AX) + Sqr(BY - AY);
  if Place < 1 then Exit;
  Place := EnsureRange(((X - AX) * (BX - AX) + (Y - AY) * (BY - AY)) / Place, 0, 1);
  Pixels := Sqrt(Sqr(AX + (BX - AX) * Place - X) + Sqr(AY + (BY - AY) * Place - Y));
  if Pixels >= EdgeReach then Exit;
  SetLength(Result, 2);
  if not HeldAt(Model.Edges[Edge].A, AX, AY, Result[0]) or
    not HeldAt(Model.Edges[Edge].B, BX, BY, Result[1]) or
    (Length3(Sub3(Result[0].Way, Result[1].Way)) > 1e-4) then Exit(nil);
  Along := Normalize3(Sub3(B, A));
  if not NearestOnLine(A, Along, Camera.RayAt(X, Y), Place) then Place := 0;
  Held := Add3(A, Scale3(Along, EnsureRange(Place, 0, Length3(Sub3(B, A)))));
end;

function FindGrips(Model: TSketchModel; Camera: TCamera3D; Edge: Integer; X, Y: Double;
  out Held: TVector3): TCurveGrips;
var
  Chain: TChain;
  Grip: TCurveGrip;
  Point, I: Integer;
  Pixels: Double;
  Done: TIndexes;

  function IsDone(Curve: Integer): Boolean;
  var
    J: Integer;
  begin
    for J := 0 to High(Done) do
      if Done[J] = Curve then Exit(True);
    Result := False;
  end;

begin
  Result := nil;
  if Edge < 0 then Exit;
  Point := -1;
  if PixelsFrom(Camera, Model.Points[Model.Edges[Edge].A], X, Y) < PointReach then
    Point := Model.Edges[Edge].A;
  if (PixelsFrom(Camera, Model.Points[Model.Edges[Edge].B], X, Y) < PointReach) and
    ((Point < 0) or (PixelsFrom(Camera, Model.Points[Model.Edges[Edge].B], X, Y) <
    PixelsFrom(Camera, Model.Points[Point], X, Y))) then
    Point := Model.Edges[Edge].B;
  Done := nil;
  if Point >= 0 then
    for I := 0 to Model.NumEdges - 1 do
    begin
      if Model.Edges[I].Dead or (Model.Edges[I].Curve = 0) or
        ((Model.Edges[I].A <> Point) and (Model.Edges[I].B <> Point)) or
        IsDone(Model.Edges[I].Curve) then Continue;
      Done := Done + [Model.Edges[I].Curve];
      if not FindChain(Model, Model.Edges[I].Curve, Chain) then Continue;
      { At the corner of a prism, the edge can be the one between its ends. }
      if HoldsEnd(Model, Chain, Point, Grip) or (Chain.Closed and (Model.Edges[Edge].Curve = 0) and
        HoldsRadius(Model, Camera, Chain, X, Y, Grip) and
        (Length3(Sub3(Grip.Spot, Model.Points[Point])) <= SamePoint)) then
        Result := Result + [Grip];
    end;
  if (Result = nil) and (Point < 0) and (Model.Edges[Edge].Curve = 0) then
    Exit(HoldsSide(Model, Camera, Edge, X, Y, Held, Pixels));
  if Result <> nil then Held := Result[0].Spot;
  if (Result <> nil) or (Model.Edges[Edge].Curve = 0) or
    not FindChain(Model, Model.Edges[Edge].Curve, Chain) then Exit;
  if Chain.Closed then
  begin
    if HoldsRadius(Model, Camera, Chain, X, Y, Grip) then Result := [Grip];
  end
  else if HoldsHeight(Model, Camera, Chain, X, Y, Grip) then
    Result := [Grip];
  if Result <> nil then Held := Grip.Spot;
end;

function FindSideGrips(Model: TSketchModel; Camera: TCamera3D; Face: Integer; X, Y: Double;
  out Held: TVector3): TCurveGrips;
var
  Loop: TIndexes;
  I, Edge: Integer;
  Pixels, Best: Double;
  Spot: TVector3;
  Found: TCurveGrips;
begin
  Result := nil;
  if Face < 0 then Exit;
  Best := EdgeReach;
  Loop := Model.Faces[Face].Loops[0];
  for I := 0 to High(Loop) do
  begin
    Edge := Model.EdgeBetween(Loop[I], Loop[(I + 1) mod Length(Loop)]);
    if (Edge < 0) or not Model.Edges[Edge].Soft then Continue;
    Found := HoldsSide(Model, Camera, Edge, X, Y, Spot, Pixels);
    if (Found = nil) or (Pixels >= Best) then Continue;
    Best := Pixels;
    Held := Spot;
    Result := Found;
  end;
end;

function ArcBetween(const A, B, Side: TVector3; Height: Double; Sides: Integer): TVectors;
var
  Half, Radius, Start, Turn: Double;
  Middle, U, V, Center: TVector3;
  I: Integer;
begin
  Result := nil;
  SetLength(Result, Sides + 1);
  Middle := Scale3(Add3(A, B), 0.5);
  Half := Length3(Sub3(B, A)) / 2;
  Result[0] := A;
  Result[Sides] := B;
  if (Abs(Height) <= SamePoint) or (Half <= SamePoint) then
  begin
    for I := 1 to Sides - 1 do
      Result[I] := Add3(A, Scale3(Sub3(B, A), I / Sides));
    Exit;
  end;
  U := Normalize3(Sub3(B, A));
  V := Scale3(Side, Sign(Height));
  Height := Abs(Height);
  Radius := (Half * Half + Height * Height) / (2 * Height);
  Center := Add3(Middle, Scale3(V, Height - Radius));
  Start := ArcTan2(Radius - Height, -Half);
  Turn := ArcTan2(Radius - Height, Half) - Start;
  { Over the highest point, which is at a quarter turn }
  if Turn > 0 then Turn := Turn - 2 * Pi;
  for I := 1 to Sides - 1 do
    Result[I] := Add3(Center, Add3(Scale3(U, Radius * Cos(Start + Turn * I / Sides)),
      Scale3(V, Radius * Sin(Start + Turn * I / Sides))));
end;

function GripPlaces(const Grip: TCurveGrip; const Target: TVector3): TVectors;
var
  I, N: Integer;
  U, V, U2, V2, P: TVector3;
  Factor, A, B, Size: Double;
begin
  Result := nil;
  N := Length(Grip.Old);
  SetLength(Result, N);
  case Grip.Kind of
    gkRadius:
      begin
        Size := Dot3(Sub3(Grip.Spot, Grip.Fixed), Grip.Way);
        Factor := Max(SamePoint * 10 / Size, Dot3(Sub3(Target, Grip.Fixed), Grip.Way) / Size);
        for I := 0 to N - 1 do
          Result[I] := Add3(Grip.Fixed, Scale3(Sub3(Grip.Old[I], Grip.Fixed), Factor));
      end;
    gkEnd:
      begin
        U := Sub3(Grip.Spot, Grip.Fixed);
        V := Cross3(Grip.Normal, U);
        Size := Dot3(U, U);
        P := Sub3(Target, Grip.Fixed);
        A := Dot3(P, U) / Size;
        B := Dot3(P, V) / Size;
        { Not to nothing }
        if A * A + B * B < 1e-6 then
        begin
          A := 1e-3;
          B := 0;
        end;
        U2 := Add3(Scale3(U, A), Scale3(V, B));
        V2 := Sub3(Scale3(V, A), Scale3(U, B));
        for I := 0 to N - 1 do
        begin
          P := Sub3(Grip.Old[I], Grip.Fixed);
          Result[I] := Add3(Grip.Fixed, Add3(Scale3(U2, Dot3(P, U) / Size),
            Scale3(V2, Dot3(P, V) / Size)));
        end;
      end;
    gkHeight:
      begin
        P := Scale3(Add3(Grip.Old[0], Grip.Old[N - 1]), 0.5);
        Result := ArcBetween(Grip.Old[0], Grip.Old[N - 1], Grip.Way,
          Dot3(Sub3(Target, P), Grip.Way), N - 1);
      end;
  end;
end;

end.
