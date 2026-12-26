unit Scene3D.Sketch.Texture;

{ The picture of a material on a flat face, held by four pins at the corners of one copy of
  the picture. Moving the pins moves, turns, stretches, slants and distorts the picture, and
  the map of the face follows from them. It needs no window. }

{$mode delphi}{$H+}

interface

uses
  Scene3D.Geometry, Scene3D.Sketch.Model;

type
  { What a pin does: the lower left corner moves all, the lower right one turns and scales,
    the upper left one stretches and slants, and the upper right one distorts. }
  TTexturePin = (tpMove, tpTurn, tpStretch, tpDistort);
  TTexturePins = record
    Points: array[TTexturePin] of TVector3;
    { Which copy of the picture this is, counted across and up }
    Column, Row: Integer;
  end;

{ The copy of the picture at Spot. False when the map does not lie on the plane, or when the
  point is behind the horizon of a distorted one. }
function PinsOf(const Map: TTextureMap; const Normal, Spot: TVector3;
  out Pins: TTexturePins): Boolean;
{ False when the corners make no picture: three on one line, or one inside of the others }
function MapOfPins(const Pins: TTexturePins; const Normal: TVector3;
  out Map: TTextureMap): Boolean;
{ What happens to the others when one pin is moved. With OnlyTurn, tpTurn keeps the size. }
procedure MovePin(var Pins: TTexturePins; Pin: TTexturePin; const Point, Normal: TVector3;
  OnlyTurn: Boolean = False);
procedure MovePins(var Pins: TTexturePins; const Way: TVector3);
{ Against the clock when seen from the side that the normal points to }
procedure TurnPins(var Pins: TTexturePins; const Center, Normal: TVector3; Angle: Double);
{ Mirrors the picture in its place, from left to right or else upside down }
procedure FlipPins(var Pins: TTexturePins; Across: Boolean);
{ Another size for a copy of the picture. Zero keeps a length. The first corner stays, and
  so do the directions. A distorted picture gets parallel sides again. }
procedure SizePins(var Pins: TTexturePins; Width, Height: Double);
function PinsWidth(const Pins: TTexturePins): Double;
function PinsHeight(const Pins: TTexturePins): Double;
function PinsCenter(const Pins: TTexturePins): TVector3;

implementation

uses
  Math;

type
  TMatrix = array[0..2, 0..2] of Double;

const
  { Lengths in millimeters }
  Smallest = 1e-3;

function Determinant(const M: TMatrix): Double;
begin
  Result := M[0, 0] * (M[1, 1] * M[2, 2] - M[1, 2] * M[2, 1]) -
    M[0, 1] * (M[1, 0] * M[2, 2] - M[1, 2] * M[2, 0]) +
    M[0, 2] * (M[1, 0] * M[2, 1] - M[1, 1] * M[2, 0]);
end;

function Inverted(const M: TMatrix; out Back: TMatrix): Boolean;
var
  Size: Double;
  I, J, A, B, C, D: Integer;
begin
  Size := Determinant(M);
  Result := (Size <> 0) and not IsNan(Size) and not IsInfinite(Size);
  if not Result then Exit;
  for I := 0 to 2 do
    for J := 0 to 2 do
    begin
      A := (J + 1) mod 3;
      B := (J + 2) mod 3;
      C := (I + 1) mod 3;
      D := (I + 2) mod 3;
      Back[I, J] := (M[A, C] * M[B, D] - M[A, D] * M[B, C]) / Size;
    end;
end;

function PinsOf(const Map: TTextureMap; const Normal, Spot: TVector3;
  out Pins: TTexturePins): Boolean;
var
  U, V, Row: TVector3;
  M, Back: TMatrix;
  I: Integer;
  X, Y, W: Double;
  Pin: TTexturePin;
begin
  Pins := Default(TTexturePins);
  Result := False;
  if Length(Map) < 12 then Exit;
  PlaneAxes(Normal, U, V);
  { From places on the plane, seen from Spot, to places in the picture }
  for I := 0 to 2 do
  begin
    Row := Vector3(Map[I * 4], Map[I * 4 + 1], Map[I * 4 + 2]);
    M[I, 0] := Dot3(Row, U);
    M[I, 1] := Dot3(Row, V);
    M[I, 2] := Dot3(Row, Spot) + Map[I * 4 + 3];
  end;
  if (Abs(M[2, 2]) < 1e-12) or not Inverted(M, Back) then Exit;
  X := M[0, 2] / M[2, 2];
  Y := M[1, 2] / M[2, 2];
  if (Abs(X) > 1e8) or (Abs(Y) > 1e8) then Exit;
  Pins.Column := Floor(X + 1e-9);
  Pins.Row := Floor(Y + 1e-9);
  for Pin := Low(TTexturePin) to High(TTexturePin) do
  begin
    X := Pins.Column + Ord(Pin) mod 2;
    Y := Pins.Row + Ord(Pin) div 2;
    W := Back[2, 0] * X + Back[2, 1] * Y + Back[2, 2];
    { The same sign as at Spot, where it is 1 / M[2, 2] }
    if W * M[2, 2] < 1e-9 then Exit;
    Pins.Points[Pin] := Add3(Spot, Add3(
      Scale3(U, (Back[0, 0] * X + Back[0, 1] * Y + Back[0, 2]) / W),
      Scale3(V, (Back[1, 0] * X + Back[1, 1] * Y + Back[1, 2]) / W)));
  end;
  Result := True;
end;

function MapOfPins(const Pins: TTexturePins; const Normal: TVector3;
  out Map: TTextureMap): Boolean;
var
  U, V, P: TVector3;
  X, Y: array[TTexturePin] of Double;
  M, Back: TMatrix;
  Pin: TTexturePin;
  Skew, G, H, Size, DX1, DY1, DX2, DY2, SX, SY, Reach: Double;
  I: Integer;
begin
  Map := nil;
  Result := False;
  PlaneAxes(Normal, U, V);
  Reach := 0;
  for Pin := Low(TTexturePin) to High(TTexturePin) do
  begin
    P := Sub3(Pins.Points[Pin], Pins.Points[tpMove]);
    X[Pin] := Dot3(P, U);
    Y[Pin] := Dot3(P, V);
    Reach := Max(Reach, Length3(P));
  end;
  if Reach < Smallest then Exit;
  { From the picture to the plane, where the first corner is the origin of both }
  DX1 := X[tpTurn] - X[tpDistort];
  DY1 := Y[tpTurn] - Y[tpDistort];
  DX2 := X[tpStretch] - X[tpDistort];
  DY2 := Y[tpStretch] - Y[tpDistort];
  SX := X[tpDistort] - X[tpTurn] - X[tpStretch];
  SY := Y[tpDistort] - Y[tpTurn] - Y[tpStretch];
  Size := DX1 * DY2 - DX2 * DY1;
  if Abs(Size) < Sqr(Reach) * 1e-6 then Exit;
  G := (SX * DY2 - DX2 * SY) / Size;
  H := (DX1 * SY - SX * DY1) / Size;
  { Parallel sides stay exactly so. }
  if Abs(G) < 1e-9 then G := 0;
  if Abs(H) < 1e-9 then H := 0;
  { Otherwise the horizon goes through the picture. }
  if (1 + G < 1e-3) or (1 + H < 1e-3) or (1 + G + H < 1e-3) then Exit;
  M[0, 0] := X[tpTurn] * (1 + G);
  M[0, 1] := X[tpStretch] * (1 + H);
  M[0, 2] := 0;
  M[1, 0] := Y[tpTurn] * (1 + G);
  M[1, 1] := Y[tpStretch] * (1 + H);
  M[1, 2] := 0;
  M[2, 0] := G;
  M[2, 1] := H;
  M[2, 2] := 1;
  Skew := M[0, 0] * M[1, 1] - M[0, 1] * M[1, 0];
  if (Abs(Skew) < Sqr(Reach) * 1e-6) or not Inverted(M, Back) then Exit;
  if (G = 0) and (H = 0) then
  begin
    Back[2, 0] := 0;
    Back[2, 1] := 0;
    Back[2, 2] := 1;
  end;
  for I := 0 to 2 do
  begin
    Back[0, I] := Back[0, I] + Pins.Column * Back[2, I];
    Back[1, I] := Back[1, I] + Pins.Row * Back[2, I];
  end;
  SetLength(Map, 12);
  for I := 0 to 2 do
  begin
    P := Add3(Scale3(U, Back[I, 0]), Scale3(V, Back[I, 1]));
    Map[I * 4] := P.X;
    Map[I * 4 + 1] := P.Y;
    Map[I * 4 + 2] := P.Z;
    Map[I * 4 + 3] := Back[I, 2] - Dot3(P, Pins.Points[tpMove]);
  end;
  Result := True;
end;

procedure MovePins(var Pins: TTexturePins; const Way: TVector3);
var
  Pin: TTexturePin;
begin
  for Pin := Low(TTexturePin) to High(TTexturePin) do
    Pins.Points[Pin] := Add3(Pins.Points[Pin], Way);
end;

procedure TurnPins(var Pins: TTexturePins; const Center, Normal: TVector3; Angle: Double);
var
  Pin: TTexturePin;
begin
  for Pin := Low(TTexturePin) to High(TTexturePin) do
    Pins.Points[Pin] := Add3(Center, Rotate3(Sub3(Pins.Points[Pin], Center), Normal, Angle));
end;

procedure MovePin(var Pins: TTexturePins; Pin: TTexturePin; const Point, Normal: TVector3;
  OnlyTurn: Boolean);
var
  First, Old, New: TVector3;
  Size: Double;
  I: TTexturePin;
begin
  First := Pins.Points[tpMove];
  Old := Sub3(Pins.Points[Pin], First);
  New := Sub3(Point, First);
  case Pin of
    tpMove: MovePins(Pins, New);
    tpTurn:
      begin
        if (Length3(Old) < Smallest) or (Length3(New) < Smallest) then Exit;
        TurnPins(Pins, First, Normal, ArcTan2(Dot3(Normal, Cross3(Old, New)), Dot3(Old, New)));
        if OnlyTurn then Exit;
        Size := Length3(New) / Length3(Old);
        for I := tpTurn to High(TTexturePin) do
          Pins.Points[I] := Add3(First, Scale3(Sub3(Pins.Points[I], First), Size));
      end;
    tpStretch:
      begin
        { The upper side goes along. }
        Pins.Points[tpDistort] := Add3(Pins.Points[tpDistort], Sub3(New, Old));
        Pins.Points[tpStretch] := Point;
      end;
    tpDistort: Pins.Points[tpDistort] := Point;
  end;
end;

procedure FlipPins(var Pins: TTexturePins; Across: Boolean);
var
  Old: TTexturePins;
  Pin: TTexturePin;
begin
  Old := Pins;
  for Pin := Low(TTexturePin) to High(TTexturePin) do
    if Across then
      Pins.Points[Pin] := Old.Points[TTexturePin(Ord(Pin) xor 1)]
    else
      Pins.Points[Pin] := Old.Points[TTexturePin(Ord(Pin) xor 2)];
end;

procedure SizePins(var Pins: TTexturePins; Width, Height: Double);
var
  First, Across, Up: TVector3;
begin
  First := Pins.Points[tpMove];
  Across := Sub3(Pins.Points[tpTurn], First);
  Up := Sub3(Pins.Points[tpStretch], First);
  if Width > 0 then Across := Scale3(Normalize3(Across), Width);
  if Height > 0 then Up := Scale3(Normalize3(Up), Height);
  Pins.Points[tpTurn] := Add3(First, Across);
  Pins.Points[tpStretch] := Add3(First, Up);
  Pins.Points[tpDistort] := Add3(Pins.Points[tpTurn], Up);
end;

function PinsWidth(const Pins: TTexturePins): Double;
begin
  Result := Length3(Sub3(Pins.Points[tpTurn], Pins.Points[tpMove]));
end;

function PinsHeight(const Pins: TTexturePins): Double;
begin
  Result := Length3(Sub3(Pins.Points[tpStretch], Pins.Points[tpMove]));
end;

function PinsCenter(const Pins: TTexturePins): TVector3;
var
  Pin: TTexturePin;
begin
  Result := Vector3(0, 0, 0);
  for Pin := Low(TTexturePin) to High(TTexturePin) do
    Result := Add3(Result, Scale3(Pins.Points[Pin], 0.25));
end;

end.
