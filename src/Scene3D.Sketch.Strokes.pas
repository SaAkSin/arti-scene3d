{ Ready made strokes, for a style whose edges look as if somebody drew them by hand. The
  pictures come from numbers, and are the same on every computer. }
unit Scene3D.Sketch.Strokes;

{$mode delphi}{$H+}

interface

uses
  Scene3D.Sketch.Look;

{ How many there are }
function NumHandStrokes: Integer;
function HandStrokeName(Index: Integer): string;
{ The pictures are made when they are asked for first, and are shared after that. }
function HandStrokes(Index: Integer): TSketchStrokes;
{ The one with this name, or -1 }
function FindHandStrokes(const Name: string): Integer;

implementation

uses
  SysUtils, Classes, Math, Vcl.Graphics, Vcl.Imaging.pngimage;

type
  TPenKind = record
    Name: string;
    { How high the picture is, and how thick the line in it, in pixels }
    Width: Integer;
    Thick: Double;
    { How far the line leaves the straight way }
    Sway: Double;
    { How much thinner it becomes at its ends, from 0 to 1 }
    Taper: Double;
    { How much of the paper is seen through it, and how dark the rest is }
    Grain, Dark: Double;
    { Lines beside each other }
    Lines: Integer;
  end;

const
  Kinds: array[0..4] of TPenKind = (
    (Name: '연필'; Width: 6; Thick: 1.4; Sway: 0.9; Taper: 0.4; Grain: 0.5; Dark: 0.85; Lines: 1),
    (Name: '겹쳐 그은 연필'; Width: 9; Thick: 1.2; Sway: 1.2; Taper: 0.5; Grain: 0.4; Dark: 0.8;
      Lines: 2),
    (Name: '잉크 펜'; Width: 6; Thick: 1.8; Sway: 0.7; Taper: 0.8; Grain: 0; Dark: 1; Lines: 1),
    (Name: '크레용'; Width: 11; Thick: 4.5; Sway: 1.4; Taper: 0.3; Grain: 0.8; Dark: 0.9; Lines: 1),
    (Name: '굵은 마커'; Width: 10; Thick: 5.5; Sway: 0.7; Taper: 0.1; Grain: 0.06; Dark: 0.95;
      Lines: 1));
  Lengths: array[0..4] of Integer = (32, 64, 128, 256, 512);
  Variants = 3;
  { Shorter edges would only be dots. }
  Least = 0.003;
  Full = 0.005;

var
  Made: array[0..High(Kinds)] of TSketchStrokes;

{ From 0 to 1, and always the same for the same numbers }
function Chance(Seed, At: Integer): Double;
var
  X: LongWord;
begin
  {$push}{$Q-}{$R-}
  X := LongWord(Seed) * 374761393 + LongWord(At) * 668265263;
  X := (X xor (X shr 13)) * 1274126177;
  X := X xor (X shr 16);
  {$pop}
  Result := (X and $FFFFFF) / $1000000;
end;

{ Goes smoothly from one chance to the next, between -1 and 1 }
function Wave(Seed: Integer; At: Double): Double;
var
  Step: Integer;
  Part: Double;
begin
  Step := Floor(At);
  Part := At - Step;
  Part := Part * Part * (3 - 2 * Part);
  Result := 2 * (Chance(Seed, Step) * (1 - Part) + Chance(Seed, Step + 1) * Part) - 1;
end;

function DrawStroke(const Kind: TPenKind; Long, Seed: Integer): TBytes;
var
  Bitmap: TBitmap;
  Png: TPngImage;
  Stream: TBytesStream;
  X, Y, I, Value: Integer;
  Row: PByte;
  Middle, Thick, Cover, Dark, Grain, Edge, Room: Double;
begin
  Bitmap := TBitmap.Create;
  Png := TPngImage.Create;
  Stream := TBytesStream.Create(nil);
  try
    Bitmap.PixelFormat := pf32bit;
    Bitmap.SetSize(Long, Kind.Width);
    for Y := 0 to Kind.Width - 1 do
    begin
      Row := Bitmap.ScanLine[Y];
      for X := 0 to Long - 1 do
      begin
        Cover := 0;
        for I := 0 to Kind.Lines - 1 do
        begin
          { The hand has a slow sway and a fast one. }
          Middle := Wave(Seed + 7 * I, X / Max(Long / 3, 24)) * 0.8 +
            Wave(Seed + 7 * I + 1, X / 13) * 0.2;
          Middle := Middle * Kind.Sway + (I - (Kind.Lines - 1) / 2) * Kind.Thick * 1.6;
          Edge := Min(X + 0.5, Long - X - 0.5) / Min(Long / 2, 40);
          Thick := Kind.Thick * (1 - Kind.Taper * Sqr(1 - Min(Edge, 1))) *
            (1 + 0.2 * Wave(Seed + 7 * I + 2, X / 17));
          { The whole line stays inside of its picture. }
          Room := Max((Kind.Width - 1 - Thick) / 2, 0);
          Middle := Kind.Width / 2 + EnsureRange(Middle, -Room, Room);
          Cover := Max(Cover, EnsureRange(Thick / 2 + 0.5 - Abs(Y + 0.5 - Middle), 0, 1));
        end;
        { The paper is rough in little spots, which are longer where the pen goes. }
        Grain := (Wave(Seed + 100 + Y * 31, X / 2.3) + Chance(Seed + 200 + Y, X)) / 2 + 0.25;
        Dark := Kind.Dark * (1 - Kind.Grain * EnsureRange(Grain, 0, 1));
        Value := Round(255 * (1 - EnsureRange(Cover * Dark, 0, 1)));
        Row[0] := Value;
        Row[1] := Value;
        Row[2] := Value;
        Row[3] := 255;
        Inc(Row, 4);
      end;
    end;
    Bitmap.PixelFormat := pf24bit;
    Png.Assign(Bitmap);
    Png.SaveToStream(Stream);
    Result := Copy(Stream.Bytes, 0, Stream.Size);
  finally
    Stream.Free;
    Png.Free;
    Bitmap.Free;
  end;
end;

function NumHandStrokes: Integer;
begin
  Result := Length(Kinds);
end;

function HandStrokeName(Index: Integer): string;
begin
  Result := Kinds[Index].Name;
end;

function FindHandStrokes(const Name: string): Integer;
begin
  for Result := 0 to High(Kinds) do
    if Kinds[Result].Name = Name then Exit;
  Result := -1;
end;

function HandStrokes(Index: Integer): TSketchStrokes;
var
  I, J: Integer;
begin
  if Made[Index].Items = nil then
  begin
    Made[Index].Name := Kinds[Index].Name;
    Made[Index].Width := Kinds[Index].Width;
    Made[Index].Least := Least;
    Made[Index].Full := Full;
    SetLength(Made[Index].Items, Length(Lengths) * Variants);
    for I := 0 to High(Lengths) do
      for J := 0 to Variants - 1 do
      begin
        Made[Index].Items[I * Variants + J].Long := Lengths[I];
        Made[Index].Items[I * Variants + J].Image :=
          DrawStroke(Kinds[Index], Lengths[I], 1000 * (Index + 1) + 100 * I + 17 * J);
      end;
  end;
  Result := Made[Index];
end;

end.
