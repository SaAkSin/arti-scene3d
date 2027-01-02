{ Light from all around: pictures with more light in them than a screen can show, and what they
  do to the things in their middle. Nothing here draws. Scene3D.Painter does that. }
unit Scene3D.Light;

{$mode delphi}{$H+}
{$pointermath on}
{ The Free Pascal of Arti Studio has ArtiParallel, which uses all cores for a loop. }
{$ifdef ARTI_FPC}
{$modeswitch functionreferences}{$modeswitch anonymousfunctions}
{$endif}

interface

uses
  SysUtils, Math, Scene3D.Geometry, Scene3D.Exr;

type
  ELightError = class(Exception);

  TLightColor = record
    R, G, B: Single;
  end;
  PLightColor = ^TLightColor;
  TLightColors = array of TLightColor;

const
  { The size of each of the pictures that ILightPicture.Layers has one after the other }
  LayerWidth = 256;
  LayerHeight = 128;
  NumLayers = 7;

type
  { A picture that goes all around: from left to right a whole turn clockwise when seen from
    above, with the red axis in the middle, and from top to bottom half of one }
  ILightPicture = interface
    function GetWidth: Integer;
    function GetHeight: Integer;
    { Each level has half of the width and height of the one before it. }
    function NumLevels: Integer;
    { How a graphics card takes one as GL_RGB9_E5 }
    procedure Pack(Level: Integer; out Width, Height: Integer; out Pixels: TArray<LongWord>);
    { The light from a direction with the length 1. Level tells how far it is smeared. }
    function From(const Way: TVector3; const Level: Double): TLightColor;
    { What a white face without any shine gets that looks to each direction. The directions
      go as those of a picture. }
    function Spread(Width, Height: Integer): TLightColors;
    { What comes back from a mirror to one who looks straight at it. Roughness goes from 0
      to 1. }
    function Mirrored(Width, Height: Integer; const Roughness: Double;
      Samples: Integer): TLightColors;
    { All that is needed to light things: Spread, MirrorTable, and what things show that are
      0.1, 0.25, 0.5, 0.75 and 1 rough. It takes about half a second the first time. }
    function Layers: TLightColors;
    property Width: Integer read GetWidth;
    property Height: Integer read GetHeight;
  end;

  TLightPicture = class(TInterfacedObject, ILightPicture)
  private
    type
      TLevel = record
        Width, Height: Integer;
        Light: TLightColors;
      end;
    var
      FWidth, FHeight: Integer;
      { Red, green and blue from the lowest byte, and the power of two for all of them }
      FPixels: TArray<LongWord>;
      { The first one is only in FPixels. }
      FLevels: array of TLevel;
      FLayers: TLightColors;
    function GetWidth: Integer;
    function GetHeight: Integer;
    procedure Read(const Data: TBytes);
    procedure Shrink;
    function At(Level, X, Y: Integer): TLightColor; inline;
    function Between(Level: Integer; const X, Y: Double): TLightColor;
    { One point of Spread and of Mirrored }
    function SpreadTo(const Way: TVector3; Level: Integer; const Ways: TArray<TVector3>;
      const Parts: TArray<Double>): TLightColor;
    function MirroredTo(const Way: TVector3; const Ways: TArray<TVector3>;
      const Levels: TArray<Double>): TLightColor;
  public
    { Reads a file of the kind Radiance or OpenEXR, whose names end with .hdr and .exr. Raises
      ELightError. }
    constructor Create(const Data: TBytes);
    class function CanRead(const Data: TBytes): Boolean;
    function NumLevels: Integer;
    procedure Pack(Level: Integer; out Width, Height: Integer; out Pixels: TArray<LongWord>);
    function From(const Way: TVector3; const Level: Double): TLightColor;
    function Spread(Width, Height: Integer): TLightColors;
    function Mirrored(Width, Height: Integer; const Roughness: Double;
      Samples: Integer): TLightColors;
    function Layers: TLightColors;
  end;

{ How much of the light around it a rough mirror gives back: Part times the color that it has
  when one looks straight at it, and More on top of that. Level is the cosine of the angle
  between the way to the eye and the normal. }
procedure MirrorParts(const Level, Roughness: Double; Samples: Integer; out Part, More: Double);
{ The same for all of them: Level goes from left to right, and Roughness from top to bottom.
  Red is Part, and green is More. }
function MirrorTable(Width, Height: Integer): TLightColors;
{ The direction of a place in such a picture. Both numbers go from 0 to 1. }
function LightWay(const Across, Down: Double): TVector3;
{ Another size for such a picture. Without Around its left and right edge have nothing to do
  with each other. }
function ScaleLight(const Light: TLightColors; Width, Height, NewWidth, NewHeight: Integer;
  Around: Boolean = True): TLightColors;

implementation

{$ifdef ARTI_FPC}
uses
  ArtiParallel;
{$endif}

const
  { More pixels than these would be a damaged file. }
  MostPixels = 1 shl 27;

var
  { It is the same for all pictures. }
  KnownTable: TLightColors;

function LightWay(const Across, Down: Double): TVector3;
var
  Turn, Up: Double;
begin
  Turn := (0.5 - Across) * 2 * Pi;
  Up := (0.5 - Down) * Pi;
  Result := Vector3(Cos(Up) * Cos(Turn), Cos(Up) * Sin(Turn), Sin(Up));
end;

{ The direction of the pixel with this number }
function PictureWay(Index, Width, Height: Integer): TVector3;
begin
  Result := LightWay((Index mod Width + 0.5) / Width, (Index div Width + 0.5) / Height);
end;

{ Points that fill a square evenly }
procedure SpreadPoint(Index, Count: Integer; out X, Y: Double);
var
  Half: Double;
begin
  X := (Index + 0.5) / Count;
  Y := 0;
  Half := 0.5;
  while Index > 0 do
  begin
    if Odd(Index) then Y := Y + Half;
    Index := Index shr 1;
    Half := Half / 2;
  end;
end;

{ One of the small mirrors that a rough one consists of. Rough is the square of the
  roughness. }
function SmallMirror(Index, Count: Integer; const Rough: Double): TVector3;
var
  X, Y, Up, Aside: Double;
begin
  SpreadPoint(Index, Count, X, Y);
  Up := Sqrt((1 - Y) / (1 + (Rough * Rough - 1) * Y));
  Aside := Sqrt(Max(1 - Up * Up, 0));
  Result := Vector3(Aside * Cos(2 * Pi * X), Aside * Sin(2 * Pi * X), Up);
end;

procedure MirrorParts(const Level, Roughness: Double; Samples: Integer; out Part, More: Double);
var
  Eye, Half: TVector3;
  Rough, Hide, Seen, Lit, Share, Edge: Double;
  I: Integer;
begin
  Part := 0;
  More := 0;
  Rough := Max(Roughness * Roughness, 0.0001);
  Hide := Rough / 2;
  Eye := Vector3(Sqrt(Max(1 - Level * Level, 0)), 0, Level);
  for I := 0 to Samples - 1 do
  begin
    Half := SmallMirror(I, Samples, Rough);
    Seen := Dot3(Eye, Half);
    Lit := 2 * Seen * Half.Z - Eye.Z;
    if (Lit <= 0) or (Seen <= 0) then Continue;
    Share := Lit / (Lit * (1 - Hide) + Hide) * Level / (Level * (1 - Hide) + Hide) * Seen /
      (Half.Z * Level);
    Edge := Power(1 - Min(Seen, 1), 5);
    Part := Part + (1 - Edge) * Share;
    More := More + Edge * Share;
  end;
  Part := Part / Samples;
  More := More / Samples;
end;

function MirrorTable(Width, Height: Integer): TLightColors;
var
  X, Y: Integer;
  Part, More: Double;
begin
  Result := nil;
  SetLength(Result, Width * Height);
  for Y := 0 to Height - 1 do
    for X := 0 to Width - 1 do
    begin
      MirrorParts((X + 0.5) / Width, (Y + 0.5) / Height, 256, Part, More);
      Result[Y * Width + X].R := Part;
      Result[Y * Width + X].G := More;
    end;
end;

function ScaleLight(const Light: TLightColors; Width, Height, NewWidth, NewHeight: Integer;
  Around: Boolean): TLightColors;

  function Mix(const A, B: TLightColor; const Part: Double): TLightColor;
  begin
    Result.R := A.R + (B.R - A.R) * Part;
    Result.G := A.G + (B.G - A.G) * Part;
    Result.B := A.B + (B.B - A.B) * Part;
  end;

var
  X, Y, X1, X2, Y1, Y2: Integer;
  Across, Down: Double;
begin
  Result := nil;
  SetLength(Result, NewWidth * NewHeight);
  for Y := 0 to NewHeight - 1 do
  begin
    Down := (Y + 0.5) * Height / NewHeight - 0.5;
    Y1 := EnsureRange(Floor(Down), 0, Height - 1);
    Y2 := EnsureRange(Floor(Down) + 1, 0, Height - 1);
    for X := 0 to NewWidth - 1 do
    begin
      Across := (X + 0.5) * Width / NewWidth - 0.5;
      X1 := Floor(Across);
      X2 := X1 + 1;
      if Around then
      begin
        X1 := (X1 + Width) mod Width;
        X2 := X2 mod Width;
      end
      else
      begin
        X1 := Max(X1, 0);
        X2 := Min(X2, Width - 1);
      end;
      Result[Y * NewWidth + X] := Mix(
        Mix(Light[Y1 * Width + X1], Light[Y1 * Width + X2], Across - Floor(Across)),
        Mix(Light[Y2 * Width + X1], Light[Y2 * Width + X2], Across - Floor(Across)),
        Down - Floor(Down));
    end;
  end;
end;

{ TLightPicture }

constructor TLightPicture.Create(const Data: TBytes);
begin
  inherited Create;
  Read(Data);
  Shrink;
end;

class function TLightPicture.CanRead(const Data: TBytes): Boolean;
begin
  Result := (Length(Data) > 10) and ((Data[0] = Ord('#')) and
    (Data[1] = Ord('?')) or IsExr(Data));
end;

procedure TLightPicture.Read(const Data: TBytes);
var
  Place: Integer;

  procedure Fail;
  begin
    raise ELightError.Create('빛이 담긴 그림 파일이 손상되어 읽을 수 없습니다.');
  end;

  function Next: Integer;
  begin
    if Place >= Length(Data) then Fail;
    Result := Data[Place];
    Inc(Place);
  end;

  function NextLine: string;
  var
    Start: Integer;
  begin
    Start := Place;
    while Next <> 10 do;
    SetString(Result, PAnsiChar(@Data[Start]), Place - Start - 1);
    Result := Trim(Result);
  end;

  { Each of the four parts has its own runs. }
  procedure ReadRuns(Row: PLongWord);
  var
    Part, X, Count, Value: Integer;
    IsSame: Boolean;
  begin
    for Part := 0 to 3 do
    begin
      X := 0;
      while X < FWidth do
      begin
        Count := Next;
        IsSame := Count > 128;
        if IsSame then Dec(Count, 128);
        if (Count = 0) or (X + Count > FWidth) then Fail;
        Value := 0;
        if IsSame then Value := Next;
        while Count > 0 do
        begin
          if not IsSame then Value := Next;
          PByte(Row + X)[Part] := Value;
          Inc(X);
          Dec(Count);
        end;
      end;
    end;
  end;

var
  Size: TArray<string>;
  X, Y: Integer;
begin
  if not CanRead(Data) then Fail;
  if IsExr(Data) then
    try
      ReadExr(Data, FWidth, FHeight, FPixels);
      Exit;
    except
      on E: EExrError do raise ELightError.Create(E.Message);
    end;
  Place := 0;
  while NextLine <> '' do;
  Size := NextLine.Split([' ']);
  if (Length(Size) <> 4) or (Size[0] <> '-Y') or (Size[2] <> '+X') or
    not TryStrToInt(Size[1], FHeight) or not TryStrToInt(Size[3], FWidth) or
    (FWidth <= 0) or (FHeight <= 0) or (Int64(FWidth) * FHeight > MostPixels) then Fail;
  SetLength(FPixels, FWidth * FHeight);
  for Y := 0 to FHeight - 1 do
    if (Place + 4 <= Length(Data)) and (Data[Place] = 2) and (Data[Place + 1] = 2) and
      (Data[Place + 2] < 128) then
    begin
      Inc(Place, 4);
      ReadRuns(@FPixels[Y * FWidth]);
    end
    else
    begin
      X := FWidth * 4;
      if Place + X > Length(Data) then Fail;
      Move(Data[Place], FPixels[Y * FWidth], X);
      Inc(Place, X);
    end;
end;

procedure TLightPicture.Shrink;
var
  Level, X, Y, X2, Y2, Wide, High: Integer;
  A, B, C, D: TLightColor;
begin
  SetLength(FLevels, 1);
  FLevels[0].Width := FWidth;
  FLevels[0].Height := FHeight;
  Wide := FWidth;
  High := FHeight;
  while (Wide > 1) or (High > 1) do
  begin
    Level := Length(FLevels);
    SetLength(FLevels, Level + 1);
    X2 := Ord(Wide > 1);
    Y2 := Ord(High > 1);
    Wide := Max(Wide div 2, 1);
    High := Max(High div 2, 1);
    FLevels[Level].Width := Wide;
    FLevels[Level].Height := High;
    SetLength(FLevels[Level].Light, Wide * High);
    for Y := 0 to High - 1 do
      for X := 0 to Wide - 1 do
      begin
        A := At(Level - 1, X * (1 + X2), Y * (1 + Y2));
        B := At(Level - 1, X * (1 + X2) + X2, Y * (1 + Y2));
        C := At(Level - 1, X * (1 + X2), Y * (1 + Y2) + Y2);
        D := At(Level - 1, X * (1 + X2) + X2, Y * (1 + Y2) + Y2);
        FLevels[Level].Light[Y * Wide + X].R := (A.R + B.R + C.R + D.R) / 4;
        FLevels[Level].Light[Y * Wide + X].G := (A.G + B.G + C.G + D.G) / 4;
        FLevels[Level].Light[Y * Wide + X].B := (A.B + B.B + C.B + D.B) / 4;
      end;
  end;
end;

function TLightPicture.GetWidth: Integer;
begin
  Result := FWidth;
end;

function TLightPicture.GetHeight: Integer;
begin
  Result := FHeight;
end;

function TLightPicture.NumLevels: Integer;
begin
  Result := Length(FLevels);
end;

function TLightPicture.At(Level, X, Y: Integer): TLightColor;
var
  Pixel: LongWord;
  Factor: Single;
begin
  if Level > 0 then Exit(FLevels[Level].Light[Y * FLevels[Level].Width + X]);
  Pixel := FPixels[Y * FWidth + X];
  Factor := 0;
  if Pixel shr 24 > 0 then Factor := Ldexp(1.0, Integer(Pixel shr 24) - 136);
  Result.R := (Pixel and $FF) * Factor;
  Result.G := (Pixel shr 8 and $FF) * Factor;
  Result.B := (Pixel shr 16 and $FF) * Factor;
end;

procedure TLightPicture.Pack(Level: Integer; out Width, Height: Integer;
  out Pixels: TArray<LongWord>);
const
  MostLight = 65408;
var
  I, Exponent: Integer;
  Factor: Double;
  C: TLightColor;

  function Part(const Value: Single; Place: Integer): LongWord;
  begin
    Result := LongWord(Min(Round(EnsureRange(Value, 0, MostLight) * Factor), 511)) shl Place;
  end;

begin
  Width := FLevels[Level].Width;
  Height := FLevels[Level].Height;
  Pixels := nil;
  SetLength(Pixels, Width * Height);
  for I := 0 to High(Pixels) do
  begin
    C := At(Level, I mod Width, I div Width);
    Exponent := 0;
    Factor := Min(Max(C.R, Max(C.G, C.B)), MostLight);
    if Factor > 0 then Exponent := EnsureRange(Floor(Log2(Factor)) + 16, 0, 31);
    { Each number has nine bits for what is left of it. }
    Factor := Power(2, 24 - Exponent);
    Pixels[I] := Part(C.R, 0) or Part(C.G, 9) or Part(C.B, 18) or
      LongWord(Exponent) shl 27;
  end;
end;

function TLightPicture.Between(Level: Integer; const X, Y: Double): TLightColor;
var
  X1, X2, Y1, Y2, Wide: Integer;
  PartX, PartY, W1, W2, W3, W4: Double;
  A, B, C, D: TLightColor;
begin
  Wide := FLevels[Level].Width;
  PartX := X * Wide - 0.5;
  PartY := Y * FLevels[Level].Height - 0.5;
  X1 := Floor(PartX);
  Y1 := Floor(PartY);
  PartX := PartX - X1;
  PartY := PartY - Y1;
  X1 := (X1 + Wide) mod Wide;
  X2 := (X1 + 1) mod Wide;
  Y2 := Min(Y1 + 1, FLevels[Level].Height - 1);
  Y1 := Max(Y1, 0);
  A := At(Level, X1, Y1);
  B := At(Level, X2, Y1);
  C := At(Level, X1, Y2);
  D := At(Level, X2, Y2);
  W1 := (1 - PartX) * (1 - PartY);
  W2 := PartX * (1 - PartY);
  W3 := (1 - PartX) * PartY;
  W4 := PartX * PartY;
  Result.R := A.R * W1 + B.R * W2 + C.R * W3 + D.R * W4;
  Result.G := A.G * W1 + B.G * W2 + C.G * W3 + D.G * W4;
  Result.B := A.B * W1 + B.B * W2 + C.B * W3 + D.B * W4;
end;

function TLightPicture.From(const Way: TVector3; const Level: Double): TLightColor;
var
  X, Y, Part: Double;
  First: Integer;
  Next: TLightColor;
begin
  X := EnsureRange(0.5 - ArcTan2(Way.Y, Way.X) / (2 * Pi), 0, 1);
  Y := ArcCos(EnsureRange(Way.Z, -1, 1)) / Pi;
  Part := EnsureRange(Level, 0, High(FLevels));
  First := Trunc(Part);
  Part := Part - First;
  Result := Between(First, X, Y);
  if Part = 0 then Exit;
  Next := Between(First + 1, X, Y);
  Result.R := Result.R + (Next.R - Result.R) * Part;
  Result.G := Result.G + (Next.G - Result.G) * Part;
  Result.B := Result.B + (Next.B - Result.B) * Part;
end;

function TLightPicture.SpreadTo(const Way: TVector3; Level: Integer;
  const Ways: TArray<TVector3>; const Parts: TArray<Double>): TLightColor;
var
  J, Wide: Integer;
  Part, Sum: Double;
  C: TLightColor;
begin
  Result := Default(TLightColor);
  Wide := FLevels[Level].Width;
  Sum := 0;
  for J := 0 to High(Ways) do
  begin
    Part := Dot3(Way, Ways[J]) * Parts[J];
    if Part <= 0 then Continue;
    Sum := Sum + Part;
    C := At(Level, J mod Wide, J div Wide);
    Result.R := Result.R + C.R * Part;
    Result.G := Result.G + C.G * Part;
    Result.B := Result.B + C.B * Part;
  end;
  if Sum <= 0 then Exit;
  Result.R := Result.R / Sum;
  Result.G := Result.G / Sum;
  Result.B := Result.B / Sum;
end;

function TLightPicture.Spread(Width, Height: Integer): TLightColors;
var
  Ways: TArray<TVector3>;
  Parts: TArray<Double>;
  Level, Wide, I: Integer;
{$ifdef ARTI_FPC}
  Light: PLightColor;
{$endif}
begin
  { More detail would change nothing. }
  Level := 0;
  while (FLevels[Level].Width > 64) and (Level < High(FLevels)) do Inc(Level);
  Wide := FLevels[Level].Width;
  Ways := nil;
  Parts := nil;
  SetLength(Ways, Wide * FLevels[Level].Height);
  SetLength(Parts, Length(Ways));
  for I := 0 to High(Ways) do
  begin
    Ways[I] := LightWay((I mod Wide + 0.5) / Wide,
      (I div Wide + 0.5) / FLevels[Level].Height);
    Parts[I] := Sqrt(Sqr(Ways[I].X) + Sqr(Ways[I].Y));
  end;
  Result := nil;
  SetLength(Result, Width * Height);
{$ifdef ARTI_FPC}
  Light := PLightColor(Result);
  ParallelRange(Length(Result), 64,
    procedure(First, Last, Worker: NativeInt)
    var
      I: NativeInt;
    begin
      for I := First to Last do
        Light[I] := SpreadTo(PictureWay(I, Width, Height), Level, Ways, Parts);
    end);
{$else}
  for I := 0 to High(Result) do
    Result[I] := SpreadTo(PictureWay(I, Width, Height), Level, Ways, Parts);
{$endif}
end;

function TLightPicture.MirroredTo(const Way: TVector3; const Ways: TArray<TVector3>;
  const Levels: TArray<Double>): TLightColor;
var
  Side, Other: TVector3;
  Sum: Double;
  J: Integer;
  C: TLightColor;
begin
  Result := Default(TLightColor);
  if Abs(Way.Z) < 0.99 then
    Side := Normalize3(Cross3(Vector3(0, 0, 1), Way))
  else
    Side := Normalize3(Cross3(Vector3(1, 0, 0), Way));
  Other := Cross3(Way, Side);
  Sum := 0;
  for J := 0 to High(Ways) do
  begin
    C := From(Add3(Scale3(Way, Ways[J].Z),
      Add3(Scale3(Side, Ways[J].X), Scale3(Other, Ways[J].Y))), Levels[J]);
    Sum := Sum + Ways[J].Z;
    Result.R := Result.R + C.R * Ways[J].Z;
    Result.G := Result.G + C.G * Ways[J].Z;
    Result.B := Result.B + C.B * Ways[J].Z;
  end;
  Result.R := Result.R / Sum;
  Result.G := Result.G / Sum;
  Result.B := Result.B / Sum;
end;

function TLightPicture.Mirrored(Width, Height: Integer; const Roughness: Double;
  Samples: Integer): TLightColors;
var
  Ways: TArray<TVector3>;
  Levels: TArray<Double>;
  Way, Half: TVector3;
  Rough, Thick: Double;
  I, Count: Integer;
{$ifdef ARTI_FPC}
  Light: PLightColor;
{$endif}
begin
  Rough := Max(Roughness * Roughness, 0.0001);
  { The directions around the one that a smooth mirror would show. Where there are few of
    them, each one stands for more of the picture. }
  Ways := nil;
  Levels := nil;
  SetLength(Ways, Samples);
  SetLength(Levels, Samples);
  Count := 0;
  for I := 0 to Samples - 1 do
  begin
    Half := SmallMirror(I, Samples, Rough);
    Way := Sub3(Scale3(Half, 2 * Half.Z), Vector3(0, 0, 1));
    if Way.Z <= 0 then Continue;
    Thick := Sqr(Rough) / (Pi * Sqr(Sqr(Half.Z) * (Sqr(Rough) - 1) + 1)) / 4;
    Ways[Count] := Way;
    Levels[Count] := Max(Log2(1 / (Samples * Thick) / Sqr(Pi / FHeight)) / 2 + 0.5, 0);
    Inc(Count);
  end;
  SetLength(Ways, Count);
  Result := nil;
  SetLength(Result, Width * Height);
{$ifdef ARTI_FPC}
  Light := PLightColor(Result);
  ParallelRange(Length(Result), 64,
    procedure(First, Last, Worker: NativeInt)
    var
      I: NativeInt;
    begin
      for I := First to Last do
        Light[I] := MirroredTo(PictureWay(I, Width, Height), Ways, Levels);
    end);
{$else}
  for I := 0 to High(Result) do
    Result[I] := MirroredTo(PictureWay(I, Width, Height), Ways, Levels);
{$endif}
end;

function TLightPicture.Layers: TLightColors;
const
  { Things that are 0.1, 0.25, 0.5, 0.75 and 1 rough look this rough in SketchUp when they
    mirror light from all around. }
  Rough: array[0..4] of Double = (0.11, 0.15, 0.295, 0.44, 0.59);
  Shrunk: array[0..4] of Integer = (1, 1, 2, 2, 4);
  Samples: array[0..4] of Integer = (48, 64, 96, 128, 256);

  procedure Put(Layer: Integer; const Light: TLightColors; Width, Height: Integer);
  var
    Scaled: TLightColors;
  begin
    Scaled := Light;
    if Width <> LayerWidth then
      Scaled := ScaleLight(Light, Width, Height, LayerWidth, LayerHeight, Layer <> 1);
    Move(Scaled[0], FLayers[Layer * LayerWidth * LayerHeight],
      Length(Scaled) * SizeOf(TLightColor));
  end;

var
  I, Wide, Tall: Integer;
begin
  if FLayers = nil then
  begin
    SetLength(FLayers, LayerWidth * LayerHeight * NumLayers);
    if KnownTable = nil then KnownTable := MirrorTable(32, 32);
    Put(0, Spread(64, 32), 64, 32);
    Put(1, KnownTable, 32, 32);
    for I := 0 to High(Rough) do
    begin
      Wide := LayerWidth div Shrunk[I];
      Tall := LayerHeight div Shrunk[I];
      Put(2 + I, Mirrored(Wide, Tall, Rough[I], Samples[I]), Wide, Tall);
    end;
  end;
  Result := FLayers;
end;

end.
