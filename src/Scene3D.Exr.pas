{ Reads pictures of the kind OpenEXR, whose names end with .exr, for Scene3D.Light. It takes
  pictures of one part, in rows or in tiles, with all ways to make them smaller but DWA and
  JPEG 2000. }
unit Scene3D.Exr;

{$mode delphi}{$H+}
{$pointermath on}
{$Q-}{$R-}

interface

uses
  SysUtils, Classes, Math, zstream;

type
  EExrError = class(Exception);

function IsExr(const Data: TBytes): Boolean;
{ Red, green and blue from the lowest byte, and the power of two for all of them, as in a
  picture of the kind Radiance, from the top left. Raises EExrError. }
procedure ReadExr(const Data: TBytes; out Width, Height: Integer; out Pixels: TArray<LongWord>);

implementation

type
  TPacking = (paNone, paRuns, paZips, paZip, paPiz, paPxr24, paB44, paB44A, paDwaA, paDwaB,
    paJpeg);
  TNumberKind = (nkWhole, nkHalf, nkFloat);

  TChannel = record
    Name: string;
    Kind: TNumberKind;
    IsLog: Boolean;
    StepX, StepY: Integer;
    { 0 to 2 for red, green and blue, or -1. All when there is only brightness. }
    Part: Integer;
  end;

  TBox = record
    Left, Top, Right, Bottom: Integer;
    function Width: Integer;
    function Height: Integer;
  end;

  TWords = array of Word;

  TExrReader = class
  private
    FData: TBytes;
    FPlace: Integer;
    FChannels: array of TChannel;
    FPacking: TPacking;
    FInside, FAll: TBox;
    { 0 when it is in rows }
    FTileWidth, FTileHeight: Integer;
    FHasBrightness: Boolean;
    FPixels: TArray<LongWord>;
    procedure Need(Condition: Boolean);
    function NextByte: Integer;
    function NextInt: Integer;
    function NextOffset: Int64;
    function NextText: string;
    function NextBox: TBox;
    procedure ReadHeader;
    procedure ReadChannels;
    procedure ReadBlocks;
    procedure ReadBlock(const Box: TBox; Size: Integer);
    procedure PutBlock(const Box: TBox; const Block: TBytes);
    { How many numbers a channel has there, across and down }
    function CountX(const Channel: TChannel; const Box: TBox): Integer;
    function CountY(const Channel: TChannel; const Box: TBox): Integer;
    function BlockSize(const Box: TBox): Integer;
    function Unzip(Place, Size, Most: Integer): TBytes;
    function UnpackRuns(Size, Most: Integer): TBytes;
    procedure PutTogether(var Block: TBytes);
    function UnpackPxr24(const Box: TBox; Size: Integer): TBytes;
    function UnpackB44(const Box: TBox; Size: Integer): TBytes;
    function UnpackPiz(const Box: TBox; Size: Integer): TBytes;
    { From one channel after the other to rows that have them all }
    function InRows(const Box: TBox; const Words: TWords): TBytes;
  public
    constructor Create(const Data: TBytes);
    procedure Read(out Width, Height: Integer; out Pixels: TArray<LongWord>);
  end;

const
  { More pixels than these would be a damaged file. }
  MostPixels = 1 shl 27;
  NumberSizes: array[TNumberKind] of Integer = (4, 2, 4);
  RowsInBlock: array[TPacking] of Integer = (1, 1, 1, 16, 32, 16, 32, 32, 32, 256, 256);

procedure Fail;
begin
  raise EExrError.Create('빛이 담긴 그림 파일이 손상되어 읽을 수 없습니다.');
end;

function IsExr(const Data: TBytes): Boolean;
begin
  Result := (Length(Data) > 8) and (Data[0] = $76) and (Data[1] = $2F) and (Data[2] = $31) and
    (Data[3] = 1);
end;

procedure ReadExr(const Data: TBytes; out Width, Height: Integer; out Pixels: TArray<LongWord>);
var
  Reader: TExrReader;
begin
  Reader := TExrReader.Create(Data);
  try
    Reader.Read(Width, Height, Pixels);
  finally
    Reader.Free;
  end;
end;

{ Numbers with 16 bits: one for the sign, 5 for the power of two and 10 for the rest }
function HalfToFloat(Half: Word): Single;
var
  Power, Rest: Integer;
begin
  Power := (Half shr 10) and 31;
  Rest := Half and 1023;
  if Power = 0 then
    Result := Rest / (1 shl 24)
  else if Power = 31 then
    { Without end, or no number }
    Result := IfThen(Rest = 0, 65504, 0)
  else
    PLongWord(@Result)^ := LongWord(Power + 112) shl 23 or LongWord(Rest) shl 13;
  if Half and $8000 <> 0 then Result := -Result;
end;

function FloatToHalf(const Value: Double): Word;
var
  Power: Integer;
  Rest: Double;
begin
  if Value <= 0 then Exit(0);
  if Value >= 65504 then Exit($7BFF);
  Power := Max(Floor(Log2(Value)), -14);
  Rest := Value / IntPower(2, Power);
  { The next power when it is rounded up is right, too. }
  if Rest < 1 then
    Result := Round(Rest * 1024)
  else
    Result := (Power + 15) shl 10 + Round((Rest - 1) * 1024);
end;

function PackLight(const R, G, B: Single): LongWord;
var
  Most: Single;
  Power: Integer;
  Scale: Double;

  function Part(const Value: Single): LongWord;
  begin
    if Value <= 0 then
      Result := 0
    else
      Result := Min(Round(Value * Scale), 255);
  end;

begin
  Most := Max(R, Max(G, B));
  if not (Most > 1E-32) then Exit(0);
  Power := (PLongWord(@Most)^ shr 23) and 255 - 126;
  Scale := IntPower(2, 8 - Power);
  Result := Part(R) or Part(G) shl 8 or Part(B) shl 16 or LongWord(Power + 128) shl 24;
end;

{ TBox }

function TBox.Width: Integer;
begin
  Result := Right - Left + 1;
end;

function TBox.Height: Integer;
begin
  Result := Bottom - Top + 1;
end;

{ Reads bits, the highest one of each byte first }

type
  TBitReader = record
    Data: PByte;
    Left: Integer;
    Bits: QWord;
    Count: Integer;
    procedure Fill;
    function Take(Number: Integer): Integer;
  end;

{ At least 56 bits are there after it. Behind the end there are zeros. }
procedure TBitReader.Fill;
begin
  while Count <= 56 do
  begin
    Bits := Bits shl 8;
    if Left > 0 then
    begin
      Bits := Bits or Data^;
      Inc(Data);
    end;
    Dec(Left);
    Inc(Count, 8);
  end;
end;

function TBitReader.Take(Number: Integer): Integer;
begin
  if Count < Number then Fill;
  Dec(Count, Number);
  Result := (Bits shr Count) and (QWord(1) shl Number - 1);
end;

{ The words of the way that is called PIZ: often used ones have short codes. }

const
  MostLength = 58;
  FastBits = 12;

type
  TWordCodes = record
    { For each length the first code, how many there are, and where their words begin }
    First: array[1..MostLength] of QWord;
    Count, Start: array[1..MostLength] of Integer;
    Words: array of Integer;
    { For codes that begin with these bits: the word shl 6 or its length, or 0 for longer
      ones }
    Fast: array of LongWord;
    procedure Build(const Lengths: TBytes; Low, High: Integer);
    function Next(var Reader: TBitReader): Integer;
  end;

procedure TWordCodes.Build(const Lengths: TBytes; Low, High: Integer);
var
  I, J, Size: Integer;
  Code, Following: QWord;
  Used: array[1..MostLength] of Integer;
begin
  FillChar(Count, SizeOf(Count), 0);
  FillChar(Used, SizeOf(Used), 0);
  for I := Low to High do
    if Lengths[I] > 0 then Inc(Count[Lengths[I]]);
  Code := 0;
  Size := 0;
  for I := MostLength downto 1 do
  begin
    Following := (Code + QWord(Count[I])) shr 1;
    First[I] := Code;
    Code := Following;
    Start[I] := Size;
    Inc(Size, Count[I]);
  end;
  Words := nil;
  SetLength(Words, Size);
  Fast := nil;
  SetLength(Fast, 1 shl FastBits);
  for I := Low to High do
  begin
    Size := Lengths[I];
    if Size = 0 then Continue;
    Words[Start[Size] + Used[Size]] := I;
    if Size <= FastBits then
    begin
      Code := (First[Size] + QWord(Used[Size])) shl (FastBits - Size);
      if Code + QWord(1) shl (FastBits - Size) > QWord(Length(Fast)) then Fail;
      for J := 0 to 1 shl (FastBits - Size) - 1 do
        Fast[Integer(Code) + J] := LongWord(I) shl 6 or LongWord(Size);
    end;
    Inc(Used[Size]);
  end;
end;

function TWordCodes.Next(var Reader: TBitReader): Integer;
var
  Size: Integer;
  Code: QWord;
  Known: LongWord;
begin
  if Reader.Count < MostLength then Reader.Fill;
  Known := Fast[(Reader.Bits shr (Reader.Count - FastBits)) and (1 shl FastBits - 1)];
  if Known <> 0 then
  begin
    Dec(Reader.Count, Known and 63);
    Exit(Known shr 6);
  end;
  Result := 0;
  for Size := FastBits + 1 to Min(MostLength, Reader.Count) do
  begin
    if Count[Size] = 0 then Continue;
    Code := (Reader.Bits shr (Reader.Count - Size)) and (QWord(1) shl Size - 1);
    if (Code >= First[Size]) and (Code - First[Size] < QWord(Count[Size])) then
    begin
      Dec(Reader.Count, Size);
      Exit(Words[Start[Size] + Integer(Code - First[Size])]);
    end;
  end;
  Fail;
end;

{ Each number is there as the middle of two of them and how far they are apart, and then the
  middles again, across and down. IsSmall is for numbers below 2 to the power of 14, which have
  a more exact way. }
procedure Unfold(Words: PWord; CountX, StepX, CountY, StepY: Integer; IsSmall: Boolean);

  procedure Split(Middle, Apart: Word; out A, B: Word); inline;
  var
    M, D: Integer;
  begin
    if IsSmall then
    begin
      D := SmallInt(Apart);
      M := SmallInt(Middle) + (D and 1) + SarLongint(D, 1);
      A := Word(M);
      B := Word(M - D);
    end
    else
    begin
      M := Middle;
      D := Apart;
      M := (M - D shr 1) and $FFFF;
      B := M;
      A := (D + M - $8000) and $FFFF;
    end;
  end;

var
  Size, Half, X, Y: Integer;
  Corner, Right, Below, Both: PWord;
  A, B, C, D: Word;
begin
  Size := 1;
  while Size <= Min(CountX, CountY) do Size := Size * 2;
  Size := Size div 2;
  while Size > 1 do
  begin
    Half := Size div 2;
    Y := 0;
    while Y <= CountY - Size do
    begin
      X := 0;
      while X <= CountX - Size do
      begin
        Corner := Words + Y * StepY + X * StepX;
        Right := Corner + Half * StepX;
        Below := Corner + Half * StepY;
        Both := Below + Half * StepX;
        Split(Corner^, Below^, A, C);
        Split(Right^, Both^, B, D);
        Split(A, B, Corner^, Right^);
        Split(C, D, Below^, Both^);
        Inc(X, Size);
      end;
      if CountX and Half <> 0 then
      begin
        Corner := Words + Y * StepY + X * StepX;
        Below := Corner + Half * StepY;
        Split(Corner^, Below^, A, C);
        Corner^ := A;
        Below^ := C;
      end;
      Inc(Y, Size);
    end;
    if CountY and Half <> 0 then
    begin
      X := 0;
      while X <= CountX - Size do
      begin
        Corner := Words + Y * StepY + X * StepX;
        Right := Corner + Half * StepX;
        Split(Corner^, Right^, A, B);
        Corner^ := A;
        Right^ := B;
        Inc(X, Size);
      end;
    end;
    Size := Half;
  end;
end;

{ TExrReader }

constructor TExrReader.Create(const Data: TBytes);
begin
  inherited Create;
  FData := Data;
end;

procedure TExrReader.Need(Condition: Boolean);
begin
  if not Condition then Fail;
end;

function TExrReader.NextByte: Integer;
begin
  Need(FPlace < Length(FData));
  Result := FData[FPlace];
  Inc(FPlace);
end;

function TExrReader.NextInt: Integer;
begin
  Need(FPlace <= Length(FData) - 4);
  Result := LEtoN(PLongint(@FData[FPlace])^);
  Inc(FPlace, 4);
end;

function TExrReader.NextOffset: Int64;
begin
  Need(FPlace <= Length(FData) - 8);
  Result := LEtoN(PInt64(@FData[FPlace])^);
  Inc(FPlace, 8);
end;

function TExrReader.NextText: string;
var
  Start: Integer;
begin
  Start := FPlace;
  while NextByte <> 0 do;
  SetString(Result, PAnsiChar(@FData[Start]), FPlace - Start - 1);
end;

function TExrReader.NextBox: TBox;
const
  { More would be a damaged file. }
  Farthest = 1 shl 26;
begin
  Result.Left := NextInt;
  Result.Top := NextInt;
  Result.Right := NextInt;
  Result.Bottom := NextInt;
  Need((Abs(Int64(Result.Left)) < Farthest) and (Abs(Int64(Result.Top)) < Farthest) and
    (Abs(Int64(Result.Right)) < Farthest) and (Abs(Int64(Result.Bottom)) < Farthest));
  Need((Result.Right >= Result.Left) and (Result.Bottom >= Result.Top) and
    (Int64(Result.Width) * Result.Height <= MostPixels));
end;

procedure TExrReader.Read(out Width, Height: Integer; out Pixels: TArray<LongWord>);
begin
  Need(IsExr(FData));
  FPlace := 4;
  ReadHeader;
  SetLength(FPixels, FAll.Width * FAll.Height);
  ReadBlocks;
  Width := FAll.Width;
  Height := FAll.Height;
  Pixels := FPixels;
end;

procedure TExrReader.ReadHeader;
const
  Tiled = $200;
  { Several parts, or pixels that are deep }
  Unknown = $1800;
var
  Flags, Size, After: Integer;
  Name, Kind: string;
  HasInside, HasAll: Boolean;
begin
  Flags := NextInt;
  if Flags and Unknown <> 0 then
    raise EExrError.Create('여러 그림이 든 .exr 파일은 읽을 수 없습니다.');
  HasInside := False;
  HasAll := False;
  FPacking := paNone;
  repeat
    Name := NextText;
    if Name = '' then Break;
    Kind := NextText;
    Size := NextInt;
    Need((Size >= 0) and (Size <= Length(FData) - FPlace));
    After := FPlace + Size;
    if (Name = 'channels') and (Kind = 'chlist') then
      ReadChannels
    else if Name = 'compression' then
    begin
      Size := NextByte;
      if Size > Ord(High(TPacking)) then Size := Ord(High(TPacking));
      FPacking := TPacking(Size);
    end
    else if Name = 'dataWindow' then
    begin
      FInside := NextBox;
      HasInside := True;
    end
    else if Name = 'displayWindow' then
    begin
      FAll := NextBox;
      HasAll := True;
    end
    else if (Name = 'tiles') and (Flags and Tiled <> 0) then
    begin
      FTileWidth := NextInt;
      FTileHeight := NextInt;
    end;
    FPlace := After;
  until False;
  Need(HasInside and (FChannels <> nil));
  if not HasAll then FAll := FInside;
  if Flags and Tiled <> 0 then
    Need((FTileWidth > 0) and (FTileHeight > 0) and
      (Int64(FTileWidth) * FTileHeight <= MostPixels));
  if FPacking >= paDwaA then
    raise EExrError.Create('이 .exr 파일의 압축 방식(DWA)은 읽을 수 없습니다. ZIP이나 PIZ로 ' +
      '저장한 파일을 쓰세요.');
end;

procedure TExrReader.ReadChannels;
const
  Names: array[0..2] of string = ('R', 'G', 'B');
var
  Channel: TChannel;
  I, Found, Number: Integer;
begin
  Found := 0;
  repeat
    Channel := Default(TChannel);
    Channel.Name := NextText;
    if Channel.Name = '' then Break;
    Number := NextInt;
    Need(InRange(Number, 0, 2));
    Channel.Kind := TNumberKind(Number);
    Channel.IsLog := NextByte <> 0;
    Inc(FPlace, 3);
    Channel.StepX := NextInt;
    Channel.StepY := NextInt;
    Need(InRange(Channel.StepX, 1, 256) and InRange(Channel.StepY, 1, 256));
    Channel.Part := -1;
    for I := 0 to 2 do
      if Channel.Name = Names[I] then
      begin
        Channel.Part := I;
        Inc(Found);
      end;
    Need(Length(FChannels) < 256);
    Insert(Channel, FChannels, Length(FChannels));
  until False;
  if Found > 0 then Exit;
  for I := 0 to High(FChannels) do
    if FChannels[I].Name = 'Y' then
    begin
      FChannels[I].Part := 0;
      FHasBrightness := True;
    end;
  if not FHasBrightness then
    raise EExrError.Create('이 .exr 파일에는 색이 없습니다.');
end;

procedure TExrReader.ReadBlocks;
var
  Across, Down, I, Rows, Size, X, Y: Integer;
  Places: array of Int64;
  Box: TBox;
begin
  if FTileWidth > 0 then
  begin
    Across := (FInside.Width - 1) div FTileWidth + 1;
    Down := (FInside.Height - 1) div FTileHeight + 1;
    Rows := FTileHeight;
  end
  else
  begin
    Across := 1;
    Rows := RowsInBlock[FPacking];
    Down := (FInside.Height - 1) div Rows + 1;
  end;
  Need(Int64(Across) * Down <= (Length(FData) - FPlace) div 8);
  { Those of smaller pictures come after the ones of the whole one. }
  Places := nil;
  SetLength(Places, Across * Down);
  for I := 0 to High(Places) do
    Places[I] := NextOffset;
  for I := 0 to High(Places) do
  begin
    Need((Places[I] > 0) and (Places[I] < Length(FData)));
    FPlace := Places[I];
    Box := FInside;
    if FTileWidth > 0 then
    begin
      X := NextInt;
      Y := NextInt;
      Need((NextInt = 0) and (NextInt = 0) and InRange(X, 0, Across - 1) and
        InRange(Y, 0, Down - 1));
      Inc(Box.Left, X * FTileWidth);
      Box.Right := Min(Box.Left + FTileWidth - 1, FInside.Right);
      Inc(Box.Top, Y * FTileHeight);
    end
    else
    begin
      Box.Top := NextInt;
      Need(InRange(Box.Top, FInside.Top, FInside.Bottom));
    end;
    Box.Bottom := Min(Box.Top + Rows - 1, FInside.Bottom);
    Size := NextInt;
    Need((Size >= 0) and (Size <= Length(FData) - FPlace));
    ReadBlock(Box, Size);
  end;
end;

{ How many of these go without a rest, from the first to the last one }
function CountSteps(First, Last, Step: Integer): Integer;

  function Whole(Value: Integer): Integer;
  begin
    Result := Value div Step;
    if Value < Result * Step then Dec(Result);
  end;

begin
  Result := Whole(Last) - Whole(First - 1);
end;

function TExrReader.CountX(const Channel: TChannel; const Box: TBox): Integer;
begin
  Result := CountSteps(Box.Left, Box.Right, Channel.StepX);
end;

function TExrReader.CountY(const Channel: TChannel; const Box: TBox): Integer;
begin
  Result := CountSteps(Box.Top, Box.Bottom, Channel.StepY);
end;

function TExrReader.BlockSize(const Box: TBox): Integer;
var
  I: Integer;
  Size: Int64;
begin
  Size := 0;
  for I := 0 to High(FChannels) do
    Inc(Size, Int64(CountX(FChannels[I], Box)) * CountY(FChannels[I], Box) *
      NumberSizes[FChannels[I].Kind]);
  Need(Size <= MaxInt div 2);
  Result := Size;
end;

procedure TExrReader.ReadBlock(const Box: TBox; Size: Integer);
var
  Most: Integer;
  Block: TBytes;
begin
  Most := BlockSize(Box);
  { What does not get smaller is there as it is. }
  if (FPacking = paNone) or (Size >= Most) then
  begin
    Need(Size >= Most);
    Block := Copy(FData, FPlace, Most);
  end
  else
    case FPacking of
      paRuns:
        begin
          Block := UnpackRuns(Size, Most);
          PutTogether(Block);
        end;
      paZips, paZip:
        begin
          Block := Unzip(FPlace, Size, Most);
          PutTogether(Block);
        end;
      paPiz: Block := UnpackPiz(Box, Size);
      paPxr24: Block := UnpackPxr24(Box, Size);
    else
      Block := UnpackB44(Box, Size);
    end;
  PutBlock(Box, Block);
end;

procedure TExrReader.PutBlock(const Box: TBox; const Block: TBytes);
var
  Row: array[0..2] of array of Single;
  I, X, Y, Place, Count, At: Integer;
  Value: Single;
begin
  for I := 0 to 2 do
  begin
    Row[I] := nil;
    SetLength(Row[I], Box.Width);
  end;
  Place := 0;
  for Y := Box.Top to Box.Bottom do
  begin
    for I := 0 to High(FChannels) do
    begin
      if CountSteps(Y, Y, FChannels[I].StepY) = 0 then Continue;
      Count := CountX(FChannels[I], Box);
      if (FChannels[I].Part >= 0) and (Count > 0) then
        for X := 0 to Box.Width - 1 do
        begin
          At := Place + Min(X div FChannels[I].StepX, Count - 1) * NumberSizes[FChannels[I].Kind];
          case FChannels[I].Kind of
            nkWhole: Value := LEtoN(PLongWord(@Block[At])^);
            nkHalf: Value := HalfToFloat(LEtoN(PWord(@Block[At])^));
          else
            PLongWord(@Value)^ := LEtoN(PLongWord(@Block[At])^);
            if IsNan(Value) then
              Value := 0
            else if Value > 1E30 then
              Value := 1E30;
          end;
          Row[FChannels[I].Part][X] := Value;
        end;
      Inc(Place, Count * NumberSizes[FChannels[I].Kind]);
    end;
    if not InRange(Y, FAll.Top, FAll.Bottom) then Continue;
    At := (Y - FAll.Top) * FAll.Width - FAll.Left;
    for X := Max(Box.Left, FAll.Left) to Min(Box.Right, FAll.Right) do
    begin
      I := X - Box.Left;
      if FHasBrightness then
        FPixels[At + X] := PackLight(Row[0][I], Row[0][I], Row[0][I])
      else
        FPixels[At + X] := PackLight(Row[0][I], Row[1][I], Row[2][I]);
    end;
  end;
end;

function TExrReader.Unzip(Place, Size, Most: Integer): TBytes;
var
  Source: TMemoryStream;
  Stream: TDecompressionStream;
begin
  Result := nil;
  SetLength(Result, Most);
  Source := TMemoryStream.Create;
  Stream := nil;
  try
    Source.WriteBuffer(FData[Place], Size);
    Source.Position := 0;
    Stream := TDecompressionStream.Create(Source);
    try
      if Most > 0 then Stream.ReadBuffer(Result[0], Most);
    except
      on EStreamError do Fail;
    end;
  finally
    Stream.Free;
    Source.Free;
  end;
end;

function TExrReader.UnpackRuns(Size, Most: Integer): TBytes;
var
  Last, At, Count: Integer;
begin
  Result := nil;
  SetLength(Result, Most);
  Last := FPlace + Size;
  At := 0;
  while FPlace < Last do
  begin
    Count := ShortInt(NextByte);
    if Count < 0 then
    begin
      Count := -Count;
      Need((At + Count <= Most) and (FPlace + Count <= Last));
      Move(FData[FPlace], Result[At], Count);
      Inc(FPlace, Count);
    end
    else
    begin
      Inc(Count);
      Need(At + Count <= Most);
      FillChar(Result[At], Count, NextByte);
    end;
    Inc(At, Count);
  end;
  Need(At = Most);
end;

{ Each byte is there as how much it differs from the one before it, and first come all bytes
  with even places. }
procedure TExrReader.PutTogether(var Block: TBytes);
var
  I, Half: Integer;
  Apart: TBytes;
begin
  for I := 1 to High(Block) do
    Block[I] := Byte(Block[I - 1] + Block[I] - 128);
  Apart := Block;
  Block := nil;
  SetLength(Block, Length(Apart));
  Half := (Length(Apart) + 1) div 2;
  for I := 0 to High(Block) do
    if Odd(I) then
      Block[I] := Apart[Half + I div 2]
    else
      Block[I] := Apart[I div 2];
end;

{ Numbers of 32 bits have lost their lowest 8, and each row has first the highest bytes. }
function TExrReader.UnpackPxr24(const Box: TBox; Size: Integer): TBytes;
const
  Bytes: array[TNumberKind] of Integer = (4, 2, 3);
var
  Block: TBytes;
  I, J, X, Y, Count, From, At, Most: Integer;
  Value, Apart: LongWord;
begin
  Most := 0;
  for I := 0 to High(FChannels) do
    Inc(Most, CountX(FChannels[I], Box) * CountY(FChannels[I], Box) * Bytes[FChannels[I].Kind]);
  Block := Unzip(FPlace, Size, Most);
  Result := nil;
  SetLength(Result, BlockSize(Box));
  From := 0;
  At := 0;
  for Y := Box.Top to Box.Bottom do
    for I := 0 to High(FChannels) do
    begin
      if CountSteps(Y, Y, FChannels[I].StepY) = 0 then Continue;
      Count := CountX(FChannels[I], Box);
      Value := 0;
      for X := 0 to Count - 1 do
      begin
        Apart := 0;
        for J := 0 to Bytes[FChannels[I].Kind] - 1 do
          Apart := Apart shl 8 or Block[From + J * Count + X];
        if FChannels[I].Kind = nkFloat then Apart := Apart shl 8;
        Value := LongWord(Value + Apart);
        if FChannels[I].Kind = nkHalf then
          PWord(@Result[At])^ := NtoLE(Word(Value))
        else
          PLongWord(@Result[At])^ := NtoLE(Value);
        Inc(At, NumberSizes[FChannels[I].Kind]);
      end;
      Inc(From, Count * Bytes[FChannels[I].Kind]);
    end;
end;

{ Each 4 times 4 numbers of 16 bits have 14 bytes, or 3 when all of them are the same. Others
  are there as they are. }
function TExrReader.UnpackB44(const Box: TBox; Size: Integer): TBytes;
var
  Last: Integer;

  { The next 6 bits that count }
  procedure ReadSquare(out Square: array of Word);
  const
    { From which one each of them goes on, in the order of the file }
    Order: array[1..15] of Integer = (4, 8, 12, 1, 5, 9, 13, 2, 6, 10, 14, 3, 7, 11, 15);
  var
    I, Shift, Bits, Count, Before: Integer;
  begin
    Need(FPlace + 3 <= Last);
    Square[0] := FData[FPlace] shl 8 or FData[FPlace + 1];
    Shift := FData[FPlace + 2] shr 2;
    if Shift >= 13 then
    begin
      Inc(FPlace, 3);
      for I := 1 to 15 do
        Square[I] := Square[0];
    end
    else
    begin
      Need(FPlace + 14 <= Last);
      Bits := FData[FPlace + 2] and 3;
      Count := 2;
      Inc(FPlace, 3);
      for I := 1 to 15 do
      begin
        if Count < 6 then
        begin
          Bits := Bits shl 8 or FData[FPlace];
          Inc(FPlace);
          Inc(Count, 8);
        end;
        Dec(Count, 6);
        if Order[I] >= 4 then
          Before := Order[I] - 4
        else
          Before := 0;
        { The first column goes down, and the others go on from the one at their left. }
        if I > 3 then Before := Order[I] - 1;
        Square[Order[I]] := Word(Square[Before] + (((Bits shr Count) and 63) shl Shift) -
          32 shl Shift);
        Bits := Bits and (1 shl Count - 1);
      end;
    end;
    for I := 0 to 15 do
      if Square[I] and $8000 <> 0 then
        Square[I] := Square[I] and $7FFF
      else
        Square[I] := not Square[I];
  end;

var
  Words: TWords;
  Square: array[0..15] of Word;
  I, X, Y, J, Wide, Down, At, Count: Integer;
begin
  Last := FPlace + Size;
  Words := nil;
  SetLength(Words, BlockSize(Box) div 2);
  At := 0;
  for I := 0 to High(FChannels) do
  begin
    Wide := CountX(FChannels[I], Box);
    Down := CountY(FChannels[I], Box);
    if FChannels[I].Kind <> nkHalf then
    begin
      Count := Wide * Down * 4;
      Need(FPlace + Count <= Last);
      if Count > 0 then Move(FData[FPlace], Words[At], Count);
      Inc(FPlace, Count);
      Inc(At, Count div 2);
      Continue;
    end;
    for Y := 0 to (Down + 3) div 4 - 1 do
      for X := 0 to (Wide + 3) div 4 - 1 do
      begin
        ReadSquare(Square);
        for J := 0 to 15 do
          if (X * 4 + J mod 4 < Wide) and (Y * 4 + J div 4 < Down) then
          begin
            if FChannels[I].IsLog then
              Square[J] := FloatToHalf(Exp(HalfToFloat(Square[J]) / 8));
            Words[At + (Y * 4 + J div 4) * Wide + X * 4 + J mod 4] := NtoLE(Square[J]);
          end;
      end;
    Inc(At, Wide * Down);
  end;
  Result := InRows(Box, Words);
end;

function TExrReader.UnpackPiz(const Box: TBox; Size: Integer): TBytes;
var
  Known: TWords;
  Words: TWords;
  Lengths: TBytes;
  Reader: TBitReader;
  Codes: TWordCodes;
  First, Last, I, J, Count, Low, Highest, Bits, Found, Before, Wide, Down, Parts, Ending: Integer;
  Used: Byte;
begin
  Ending := FPlace + Size;
  { Which words there are, a bit for each of them. Zero always is. }
  Need(Size >= 4);
  First := NextByte;
  First := First or NextByte shl 8;
  Last := NextByte;
  Last := Last or NextByte shl 8;
  Need(Last < 8192);
  Known := nil;
  SetLength(Known, 65536);
  Count := 1;
  for I := First to Last do
  begin
    Used := NextByte;
    for J := 0 to 7 do
      if (Used and (1 shl J) <> 0) and (I * 8 + J > 0) then
      begin
        Known[Count] := I * 8 + J;
        Inc(Count);
      end;
  end;

  Words := nil;
  SetLength(Words, BlockSize(Box) div 2);
  I := NextInt;
  Need((I >= 0) and (I <= Ending - FPlace));
  if I > 0 then
  begin
    Low := NextInt;
    Highest := NextInt;
    NextInt;
    Bits := NextInt;
    NextInt;
    Need(InRange(Low, 0, 65536) and InRange(Highest, Low, 65536) and (Bits >= 0));
    { How long the code of each word is, with short ways to say that many are not there }
    Lengths := nil;
    SetLength(Lengths, 65537);
    Reader := Default(TBitReader);
    Reader.Data := @FData[FPlace];
    Reader.Left := Ending - FPlace;
    I := Low;
    while I <= Highest do
    begin
      J := Reader.Take(6);
      if J = 63 then
        Inc(I, Reader.Take(8) + 6)
      else if J >= 59 then
        Inc(I, J - 57)
      else
      begin
        Lengths[I] := J;
        Inc(I);
      end;
    end;
    Need(I = Highest + 1);
    { The words begin at the next whole byte. }
    I := Reader.Left + Reader.Count div 8;
    Need((I >= 0) and ((Bits + 7) div 8 <= I));
    Codes.Build(Lengths, Low, Highest);
    Reader := Default(TBitReader);
    Reader.Data := @FData[Ending - I];
    Reader.Left := I;
    Before := 0;
    I := 0;
    while I < Length(Words) do
    begin
      Found := Codes.Next(Reader);
      if Found = Highest then
      begin
        { The one before it again as many times as this }
        J := Reader.Take(8);
        Need((I > 0) and (I + J <= Length(Words)));
        while J > 0 do
        begin
          Words[I] := Before;
          Inc(I);
          Dec(J);
        end;
      end
      else
      begin
        Words[I] := Found;
        Before := Found;
        Inc(I);
      end;
      { It would go on with zeros for ever. }
      Need(Reader.Left >= -9);
    end;
  end;

  I := 0;
  for J := 0 to High(FChannels) do
  begin
    Wide := CountX(FChannels[J], Box);
    Down := CountY(FChannels[J], Box);
    Parts := NumberSizes[FChannels[J].Kind] div 2;
    if (Wide > 0) and (Down > 0) then
      for Found := 0 to Parts - 1 do
        Unfold(@Words[I + Found], Wide, Parts, Down, Wide * Parts, Count - 1 < 1 shl 14);
    Inc(I, Wide * Down * Parts);
  end;
  for I := 0 to High(Words) do
    Words[I] := NtoLE(Known[Words[I]]);
  Result := InRows(Box, Words);
end;

function TExrReader.InRows(const Box: TBox; const Words: TWords): TBytes;
var
  Places: array of Integer;
  I, Y, At, Count: Integer;
begin
  Result := nil;
  SetLength(Result, Length(Words) * 2);
  Places := nil;
  SetLength(Places, Length(FChannels));
  At := 0;
  for I := 0 to High(FChannels) do
  begin
    Places[I] := At;
    Inc(At, CountX(FChannels[I], Box) * CountY(FChannels[I], Box) *
      NumberSizes[FChannels[I].Kind] div 2);
  end;
  At := 0;
  for Y := Box.Top to Box.Bottom do
    for I := 0 to High(FChannels) do
    begin
      if CountSteps(Y, Y, FChannels[I].StepY) = 0 then Continue;
      Count := CountX(FChannels[I], Box) * NumberSizes[FChannels[I].Kind];
      if Count > 0 then Move(Words[Places[I]], Result[At], Count);
      Inc(At, Count);
      Inc(Places[I], Count div 2);
    end;
end;

end.
