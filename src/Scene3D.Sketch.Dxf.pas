{ Reads the lines and texts of CAD files in the text format DXF. Hatches and solids in space
  are left out, and so is what the file itself hides. }
unit Scene3D.Sketch.Dxf;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Classes, Math, Scene3D.Geometry, Scene3D.Sketch.Model, Scene3D.Sketch.Drawing;

{ Lays the drawing on the ground in its real size. A file without a unit is in millimeters.
  Raises ESketchError when there is nothing to show. }
function ReadDxf(Stream: TStream): TSketchDrawing;

implementation

const
  MaxLines = 2000000;
  MaxDepth = 24;
  { Sides of a whole circle }
  CircleSides = 48;

type
  { X' = A * X + C * Y + E, Y' = B * X + D * Y + F }
  TPlacement = record
    A, B, C, D, E, F: Double;
  end;

  TDxfPair = record
    Code: Integer;
    Value: string;
  end;

  TDxfReader = class
  private
    FPairs: array of TDxfPair;
    FCount: Integer;
    { Names of blocks and the pair that each one begins with }
    FBlocks: TStringList;
    FHidden: TStringList;
    FLines: TDrawingLines;
    FLineCount: Integer;
    FCenters: TDrawingPoints;
    FTexts: TDrawingTexts;
    FTextCount: Integer;
    { What texts are written in, or 0 for UTF-8 }
    FCodePage: TSystemCodePage;
    { Styles of texts, and how wide their letters are in thousandths }
    FStyles: TStringList;
    FUnit: Double;
    procedure AddCenter(const M: TPlacement; X, Y: Double);
    procedure AddLine(const M: TPlacement; X1, Y1, X2, Y2: Double; Round: Boolean);
    { Angles in radians, against the clock from Start to Start + Turn }
    procedure AddArc(const M: TPlacement; X, Y, Radius, Start, Turn: Double);
    procedure AddBulge(const M: TPlacement; X1, Y1, X2, Y2, Bulge: Double);
    procedure DrawEllipse(First, Last: Integer; const M: TPlacement);
    procedure DrawInsert(First, Last: Integer; const M: TPlacement; Depth: Integer);
    procedure DrawLight(First, Last: Integer; const M: TPlacement);
    { Lines side by side, such as walls }
    procedure DrawMultiple(First, Last: Integer; const M: TPlacement);
    { The text inside of a frame with a line to something }
    procedure DrawNote(First, Last: Integer; const M: TPlacement);
    procedure DrawTable(First, Last: Integer; const M: TPlacement; Depth: Integer);
    procedure DrawText(First, Last: Integer; const M: TPlacement);
    procedure DrawLongText(First, Last: Integer; const M: TPlacement);
    { Height and direction in units of the file }
    procedure AddText(const M: TPlacement; const Text: string; X, Y, Height, Angle, Wide,
      Wrap, Spacing: Double; Align: TTextAlign; Stand: TTextStand);
    function StyleWidth(const Name: string): Double;
    { In UTF-8 }
    function Readable(const Text: string): string;
    procedure DrawSpline(First, Last: Integer; const M: TPlacement);
    { Everything from one pair to the end of its block or section }
    procedure DrawAll(Index: Integer; const M: TPlacement; Depth: Integer);
    function DrawPolyline(Index: Integer; const M: TPlacement): Integer;
    function EndOf(Index: Integer): Integer;
    function IsShown(First, Last: Integer): Boolean;
    function Number(First, Last, Code: Integer; Default: Double = 0): Double;
    function Text(First, Last, Code: Integer): string;
    procedure ReadPairs(Stream: TStream);
    procedure ReadSections;
  public
    constructor Create;
    destructor Destroy; override;
    function Read(Stream: TStream): TSketchDrawing;
  end;

const
  Unmoved: TPlacement = (A: 1; B: 0; C: 0; D: 1; E: 0; F: 0);

function ToNumber(const Text: string; Default: Double): Double;
var
  Settings: TFormatSettings;
begin
  Settings := DefaultFormatSettings;
  Settings.DecimalSeparator := '.';
  Settings.ThousandSeparator := #0;
  if not TryStrToFloat(Trim(Text), Result, Settings) or IsNan(Result) or
    IsInfinite(Result) then
    Result := Default;
end;

{ What is done first is Inner. }
function Combine(const Outer, Inner: TPlacement): TPlacement;
begin
  Result.A := Outer.A * Inner.A + Outer.C * Inner.B;
  Result.B := Outer.B * Inner.A + Outer.D * Inner.B;
  Result.C := Outer.A * Inner.C + Outer.C * Inner.D;
  Result.D := Outer.B * Inner.C + Outer.D * Inner.D;
  Result.E := Outer.A * Inner.E + Outer.C * Inner.F + Outer.E;
  Result.F := Outer.B * Inner.E + Outer.D * Inner.F + Outer.F;
end;

function Shifted(X, Y: Double): TPlacement;
begin
  Result := Unmoved;
  Result.E := X;
  Result.F := Y;
end;

constructor TDxfReader.Create;
begin
  inherited Create;
  FBlocks := TStringList.Create;
  FBlocks.CaseSensitive := False;
  FHidden := TStringList.Create;
  FHidden.CaseSensitive := False;
  FStyles := TStringList.Create;
  FStyles.CaseSensitive := False;
  FUnit := 1;
end;

destructor TDxfReader.Destroy;
begin
  FBlocks.Free;
  FHidden.Free;
  FStyles.Free;
  inherited Destroy;
end;

procedure TDxfReader.ReadPairs(Stream: TStream);
var
  Data: AnsiString;
  Place, Code: Integer;

  function NextLine(out Line: string): Boolean;
  var
    Start: Integer;
  begin
    Result := Place <= Length(Data);
    Start := Place;
    while (Place <= Length(Data)) and not (Data[Place] in [#10, #13]) do
      Inc(Place);
    Line := Copy(Data, Start, Place - Start);
    if (Place < Length(Data)) and (Data[Place] = #13) and (Data[Place + 1] = #10) then
      Inc(Place);
    Inc(Place);
  end;

var
  Line, Value: string;
begin
  Data := '';
  SetLength(Data, Stream.Size - Stream.Position);
  if Data <> '' then
    Stream.ReadBuffer(Data[1], Length(Data));
  if Copy(Data, 1, 18) = 'AutoCAD Binary DXF' then
    raise ESketchError.Create('이진 형식의 DXF 파일은 읽을 수 없습니다. CAD 프로그램에서 ' +
      '텍스트(ASCII) 형식의 DXF로 저장해 주세요.');
  Place := 1;
  if Copy(Data, 1, 3) = #$EF#$BB#$BF then
    Place := 4;
  while NextLine(Line) do
  begin
    if not TryStrToInt(Trim(Line), Code) then
    begin
      if Trim(Line) = '' then Continue;
      raise ESketchError.Create('DXF 파일이 아니거나 손상되었습니다.');
    end;
    if not NextLine(Value) then Break;
    if FCount = Length(FPairs) then
      SetLength(FPairs, Max(1024, FCount * 2));
    FPairs[FCount].Code := Code;
    { A long text comes in parts, which can begin and end with a space. }
    if (Code <> 1) and (Code <> 3) and (Code <> 304) then
      Value := Trim(Value);
    FPairs[FCount].Value := Value;
    Inc(FCount);
  end;
end;

{ The last pair of the thing that begins at Index }
function TDxfReader.EndOf(Index: Integer): Integer;
begin
  Result := Index;
  while (Result + 1 < FCount) and (FPairs[Result + 1].Code <> 0) do
    Inc(Result);
end;

function TDxfReader.Text(First, Last, Code: Integer): string;
var
  I: Integer;
begin
  for I := First + 1 to Last do
    if FPairs[I].Code = Code then Exit(FPairs[I].Value);
  Result := '';
end;

function TDxfReader.Number(First, Last, Code: Integer; Default: Double): Double;
begin
  Result := ToNumber(Text(First, Last, Code), Default);
end;

procedure TDxfReader.ReadSections;
const
  { In millimeters, by the numbers of $INSUNITS }
  Units: array[1..14] of Double = (25.4, 304.8, 1609344, 1, 10, 1000, 1e6, 25.4e-6, 0.0254,
    914.4, 1e-7, 1e-6, 1e-3, 100);
var
  I, Last, Entities: Integer;
  Section, Kind: string;
  Modern: Boolean;
begin
  Modern := False;
  Section := '';
  Entities := -1;
  I := 0;
  while I < FCount do
  begin
    if (FPairs[I].Code = 9) and (FPairs[I].Value = '$INSUNITS') and (I + 1 < FCount) then
    begin
      Last := Round(EnsureRange(ToNumber(FPairs[I + 1].Value, 0), 0, 1000));
      if Last in [1..14] then
        FUnit := Units[Last];
    end;
    if (FPairs[I].Code = 9) and (I + 1 < FCount) then
    begin
      Kind := Trim(FPairs[I + 1].Value);
      if (FPairs[I].Value = '$ACADVER') and (CompareStr(Kind, 'AC1021') >= 0) then
        Modern := True;
      if (FPairs[I].Value = '$DWGCODEPAGE') and SameText(Copy(Kind, 1, 5), 'ANSI_') then
        FCodePage := StrToIntDef(Copy(Kind, 6, 5), 1252);
    end;
    if FPairs[I].Code <> 0 then
    begin
      Inc(I);
      Continue;
    end;
    Last := EndOf(I);
    Kind := FPairs[I].Value;
    if Kind = 'SECTION' then
    begin
      Section := Text(I, Last, 2);
      if Section = 'ENTITIES' then
        Entities := Last + 1;
      { The header has only one long record. }
      if Section = 'HEADER' then
      begin
        Inc(I);
        Continue;
      end;
    end
    else if (Kind = 'LAYER') and (Section = 'TABLES') then
    begin
      { Frozen or off }
      if (Round(Number(I, Last, 70)) and 1 <> 0) or (Number(I, Last, 62, 7) < 0) then
        FHidden.Add(Text(I, Last, 2));
    end
    else if (Kind = 'STYLE') and (Section = 'TABLES') then
      FStyles.AddObject(Text(I, Last, 2), TObject(PtrInt(Round(1000 *
        EnsureRange(Number(I, Last, 41, 1), 0.01, 100)))))
    else if (Kind = 'BLOCK') and (Section = 'BLOCKS') then
      FBlocks.AddObject(Text(I, Last, 2), TObject(PtrInt(I)));
    I := Last + 1;
  end;
  if Modern then FCodePage := 0;
  if Entities >= 0 then
    DrawAll(Entities, Unmoved, 0);
end;

function TDxfReader.IsShown(First, Last: Integer): Boolean;
begin
  { 67 is for the sheet of paper, and 60 hides one thing alone. }
  Result := (Number(First, Last, 67) = 0) and (Number(First, Last, 60) = 0) and
    (FHidden.IndexOf(Text(First, Last, 8)) < 0);
end;

procedure TDxfReader.DrawAll(Index: Integer; const M: TPlacement; Depth: Integer);
var
  Last, I: Integer;
  Kind: string;
  Own: TPlacement;
  X, Y: array[0..3] of Double;
  Start, Turn: Double;
begin
  while Index < FCount do
  begin
    Last := EndOf(Index);
    Kind := FPairs[Index].Value;
    if (Kind = 'ENDSEC') or (Kind = 'ENDBLK') or (Kind = 'EOF') then Exit;
    if not IsShown(Index, Last) then
    begin
      Index := Last + 1;
      { Its corners can be on another layer. }
      if Kind = 'POLYLINE' then
        while (Index < FCount) and ((FPairs[Index].Value = 'VERTEX') or
          (FPairs[Index].Value = 'SEQEND')) do
          Index := EndOf(Index) + 1;
      Continue;
    end;
    { Flat things that look down are mirrored. Lines always tell their real place. }
    Own := M;
    if (Number(Index, Last, 230, 1) < 0) and (Kind <> 'LINE') and (Kind <> 'ELLIPSE') and
      (Kind <> 'SPLINE') and (Kind <> '3DFACE') and (Kind <> 'LEADER') and (Kind <> 'MLINE') and
      (Kind <> 'MTEXT') and (Kind <> 'MULTILEADER') and (Kind <> 'MLEADER') and
      (Kind <> 'DIMENSION') then
    begin
      Own.A := -Own.A;
      Own.B := -Own.B;
    end;
    if Kind = 'LINE' then
      AddLine(M, Number(Index, Last, 10), Number(Index, Last, 20), Number(Index, Last, 11),
        Number(Index, Last, 21), False)
    else if (Kind = 'LWPOLYLINE') or (Kind = 'LEADER') then
      DrawLight(Index, Last, Own)
    else if Kind = 'POLYLINE' then
    begin
      Index := DrawPolyline(Index, Own);
      Continue;
    end
    else if Kind = 'CIRCLE' then
      AddArc(Own, Number(Index, Last, 10), Number(Index, Last, 20), Number(Index, Last, 40),
        0, 2 * Pi)
    else if Kind = 'ARC' then
    begin
      Start := DegToRad(Number(Index, Last, 50));
      Turn := DegToRad(Number(Index, Last, 51)) - Start;
      Turn := Turn - Floor(Turn / (2 * Pi)) * 2 * Pi;
      if Turn < 1e-9 then Turn := 2 * Pi;
      AddArc(Own, Number(Index, Last, 10), Number(Index, Last, 20), Number(Index, Last, 40),
        Start, Turn);
    end
    else if (Kind = 'TEXT') or (Kind = 'ATTRIB') then
      DrawText(Index, Last, Own)
    else if Kind = 'MTEXT' then
      DrawLongText(Index, Last, M)
    else if (Kind = 'MULTILEADER') or (Kind = 'MLEADER') then
      DrawNote(Index, Last, M)
    else if Kind = 'ACAD_TABLE' then
      DrawTable(Index, Last, M, Depth)
    else if Kind = 'MLINE' then
      DrawMultiple(Index, Last, M)
    else if Kind = 'ELLIPSE' then
      DrawEllipse(Index, Last, M)
    else if Kind = 'SPLINE' then
      DrawSpline(Index, Last, M)
    else if (Kind = 'SOLID') or (Kind = 'TRACE') or (Kind = '3DFACE') then
    begin
      X[0] := 0;
      Y[0] := 0;
      for I := 0 to 3 do
      begin
        { A triangle can do without the last one. }
        X[I] := Number(Index, Last, 10 + I, X[Max(0, I - 1)]);
        Y[I] := Number(Index, Last, 20 + I, Y[Max(0, I - 1)]);
      end;
      { A solid goes from side to side. }
      if Kind <> '3DFACE' then
      begin
        Start := X[2];
        X[2] := X[3];
        X[3] := Start;
        Start := Y[2];
        Y[2] := Y[3];
        Y[3] := Start;
      end;
      for I := 0 to 3 do
        AddLine(Own, X[I], Y[I], X[(I + 1) mod 4], Y[(I + 1) mod 4], False);
    end
    else if (Kind = 'INSERT') or (Kind = 'DIMENSION') then
      DrawInsert(Index, Last, Own, Depth);
    Index := Last + 1;
  end;
end;

procedure TDxfReader.DrawInsert(First, Last: Integer; const M: TPlacement; Depth: Integer);
var
  Block, Start, Column, Row, Columns, Rows: Integer;
  Place, Inner: TPlacement;
  Angle, ScaleX, ScaleY: Double;
begin
  Block := FBlocks.IndexOf(Text(First, Last, 2));
  if (Block < 0) or (Depth >= MaxDepth) then Exit;
  Start := PtrInt(FBlocks.Objects[Block]);
  Inner := Shifted(-Number(Start, EndOf(Start), 10), -Number(Start, EndOf(Start), 20));
  if FPairs[First].Value = 'DIMENSION' then
  begin
    { Its block has the picture of it at the real place already. }
    DrawAll(EndOf(Start) + 1, Combine(M, Inner), Depth + 1);
    Exit;
  end;
  Angle := DegToRad(Number(First, Last, 50));
  ScaleX := Number(First, Last, 41, 1);
  ScaleY := Number(First, Last, 42, 1);
  Columns := Round(EnsureRange(Number(First, Last, 70, 1), 1, 1000));
  Rows := Round(EnsureRange(Number(First, Last, 71, 1), 1, 1000));
  for Row := 0 to Rows - 1 do
    for Column := 0 to Columns - 1 do
    begin
      Place.A := Cos(Angle) * ScaleX;
      Place.B := Sin(Angle) * ScaleX;
      Place.C := -Sin(Angle) * ScaleY;
      Place.D := Cos(Angle) * ScaleY;
      Place.E := Number(First, Last, 10) + Cos(Angle) * Column * Number(First, Last, 44) -
        Sin(Angle) * Row * Number(First, Last, 45);
      Place.F := Number(First, Last, 20) + Sin(Angle) * Column * Number(First, Last, 44) +
        Cos(Angle) * Row * Number(First, Last, 45);
      DrawAll(EndOf(Start) + 1, Combine(M, Combine(Place, Inner)), Depth + 1);
    end;
end;

procedure TDxfReader.DrawLight(First, Last: Integer; const M: TPlacement);
var
  X, Y, Bulge: array of Double;
  I, N: Integer;
begin
  X := nil;
  Y := nil;
  Bulge := nil;
  N := 0;
  for I := First + 1 to Last do
    case FPairs[I].Code of
      10:
        begin
          Inc(N);
          if N > Length(X) then
          begin
            SetLength(X, N * 2);
            SetLength(Y, N * 2);
            SetLength(Bulge, N * 2);
          end;
          X[N - 1] := ToNumber(FPairs[I].Value, 0);
          Y[N - 1] := 0;
          Bulge[N - 1] := 0;
        end;
      20: if N > 0 then Y[N - 1] := ToNumber(FPairs[I].Value, 0);
      42: if N > 0 then Bulge[N - 1] := ToNumber(FPairs[I].Value, 0);
    end;
  for I := 0 to N - 2 do
    AddBulge(M, X[I], Y[I], X[I + 1], Y[I + 1], Bulge[I]);
  if (N > 1) and (FPairs[First].Value = 'LWPOLYLINE') and
    (Round(Number(First, Last, 70)) and 1 <> 0) then
    AddBulge(M, X[N - 1], Y[N - 1], X[0], Y[0], Bulge[N - 1]);
end;

{ The older kind, where each corner is a thing of its own. Returns where the next one is. }
function TDxfReader.DrawPolyline(Index: Integer; const M: TPlacement): Integer;
var
  Flags, Last: Integer;
  Started: Boolean;
  X, Y, Bulge, NextX, NextY, FirstX, FirstY: Double;
begin
  Flags := Round(Number(Index, EndOf(Index), 70));
  Result := EndOf(Index) + 1;
  Started := False;
  X := 0;
  Y := 0;
  Bulge := 0;
  FirstX := 0;
  FirstY := 0;
  while (Result < FCount) and (FPairs[Result].Value = 'VERTEX') do
  begin
    Last := EndOf(Result);
    { 16 only guides a spline. Nets in space, 16 and 64 of the whole, are left out. }
    if (Round(Number(Result, Last, 70)) and 16 = 0) and (Flags and (16 or 64) = 0) then
    begin
      NextX := Number(Result, Last, 10);
      NextY := Number(Result, Last, 20);
      if Started then
        AddBulge(M, X, Y, NextX, NextY, Bulge)
      else
      begin
        FirstX := NextX;
        FirstY := NextY;
      end;
      Started := True;
      X := NextX;
      Y := NextY;
      Bulge := Number(Result, Last, 42);
    end;
    Result := Last + 1;
  end;
  if Started and (Flags and 1 <> 0) then
    AddBulge(M, X, Y, FirstX, FirstY, Bulge);
  if (Result < FCount) and (FPairs[Result].Value = 'SEQEND') then
    Result := EndOf(Result) + 1;
end;

procedure TDxfReader.DrawEllipse(First, Last: Integer; const M: TPlacement);
var
  Place: TPlacement;
  Start, Turn, Ratio: Double;
begin
  Ratio := Number(First, Last, 40, 1);
  if Number(First, Last, 230, 1) < 0 then Ratio := -Ratio;
  Place.A := Number(First, Last, 11);
  Place.B := Number(First, Last, 21);
  Place.C := -Place.B * Ratio;
  Place.D := Place.A * Ratio;
  Place.E := Number(First, Last, 10);
  Place.F := Number(First, Last, 20);
  Start := Number(First, Last, 41);
  Turn := Number(First, Last, 42, 2 * Pi) - Start;
  Turn := Turn - Floor(Turn / (2 * Pi)) * 2 * Pi;
  if Turn < 1e-6 then Turn := 2 * Pi;
  AddArc(Combine(M, Place), 0, 0, 1, Start, Turn);
end;

{ Texts }

function TDxfReader.Readable(const Text: string): string;
var
  Raw: RawByteString;
  I, Code: Integer;
begin
  Result := Text;
  { Some programs write UTF-8 whatever they say, so what is right as UTF-8 stays. }
  if (FCodePage <> 0) and (UTF8Encode(UTF8Decode(Text)) <> Text) then
  begin
    Raw := Text;
    SetCodePage(Raw, FCodePage, False);
    Result := UTF8Encode(UnicodeString(Raw));
  end;
  I := Pos('\U+', Result);
  while I > 0 do
  begin
    if TryStrToInt('$' + Copy(Result, I + 3, 4), Code) and (Code >= 32) then
      Result := Copy(Result, 1, I - 1) + UTF8Encode(UnicodeString(WideChar(Code))) +
        Copy(Result, I + 7, MaxInt)
    else
      Delete(Result, I, 3);
    I := Pos('\U+', Result);
  end;
end;

{ %%c and the like, which both kinds of texts have }
function WithSigns(const Text: string): string;
var
  I: Integer;
begin
  Result := '';
  I := 1;
  while I <= Length(Text) do
    if (Copy(Text, I, 2) = '%%') and (I + 2 <= Length(Text)) then
    begin
      case Text[I + 2] of
        'c', 'C': Result := Result + '⌀';
        'd', 'D': Result := Result + '°';
        'p', 'P': Result := Result + '±';
        '%': Result := Result + '%';
        { Lines above, below and through the text are left out. }
        'o', 'O', 'u', 'U', 'k', 'K': ;
        '0'..'9':
          begin
            if StrToIntDef(Copy(Text, I + 2, 3), 0) >= 32 then
              Result := Result + UTF8Encode(UnicodeString(WideChar(StrToInt(Copy(Text, I + 2, 3)))));
            Inc(I, 2);
          end;
      end;
      Inc(I, 3);
    end
    else
    begin
      { A control character would be taken for a sign of LayText. }
      if Text[I] >= ' ' then
        Result := Result + Text[I]
      else if Text[I] in [#9, #10] then
        Result := Result + ' ';
      Inc(I);
    end;
end;

function TDxfReader.StyleWidth(const Name: string): Double;
var
  I: Integer;
begin
  I := FStyles.IndexOf(Name);
  if I < 0 then Exit(1);
  Result := PtrInt(FStyles.Objects[I]) / 1000;
end;

procedure TDxfReader.AddText(const M: TPlacement; const Text: string; X, Y, Height, Angle, Wide,
  Wrap, Spacing: Double; Align: TTextAlign; Stand: TTextStand);
var
  Item: TDrawingText;
begin
  if (Trim(Text) = '') or (Height <= 0) then Exit;
  Item.Text := Text;
  Item.X := M.A * X + M.C * Y + M.E;
  Item.Y := M.B * X + M.D * Y + M.F;
  X := Cos(Angle) * Height;
  Y := Sin(Angle) * Height;
  Item.AcrossX := (M.A * X + M.C * Y) * Wide;
  Item.AcrossY := (M.B * X + M.D * Y) * Wide;
  Item.UpX := -M.A * Y + M.C * X;
  Item.UpY := -M.B * Y + M.D * X;
  { Where not even one letter fits, the lines are not broken at all. }
  if Wrap < Height then Wrap := 0;
  Item.Wrap := Wrap / (Height * Abs(Wide));
  { From one line to the next, as CAD programs do it }
  Item.Spacing := Spacing * 5 / 3;
  Item.Align := Align;
  Item.Stand := Stand;
  if FTextCount = Length(FTexts) then
    SetLength(FTexts, Max(64, FTextCount * 2));
  FTexts[FTextCount] := Item;
  Inc(FTextCount);
end;

procedure TDxfReader.DrawText(First, Last: Integer; const M: TPlacement);
var
  X, Y, Angle, Wide: Double;
  Across, Above, Flags: Integer;
  Align: TTextAlign;
  Stand: TTextStand;
begin
  Above := Round(Number(First, Last, 73));
  if FPairs[First].Value = 'ATTRIB' then
  begin
    { 1 is invisible. }
    if Round(Number(First, Last, 70)) and 1 <> 0 then Exit;
    Above := Round(Number(First, Last, 74));
  end;
  Across := Round(Number(First, Last, 72));
  Angle := DegToRad(Number(First, Last, 50));
  X := Number(First, Last, 10);
  Y := Number(First, Last, 20);
  Align := taStart;
  Stand := tsBaseline;
  if Across in [3, 5] then
  begin
    { Between two points }
    Align := taMiddle;
    if (Number(First, Last, 11) <> X) or (Number(First, Last, 21) <> Y) then
      Angle := ArcTan2(Number(First, Last, 21) - Y, Number(First, Last, 11) - X);
    X := (X + Number(First, Last, 11)) / 2;
    Y := (Y + Number(First, Last, 21)) / 2;
  end
  else if (Across <> 0) or (Above <> 0) then
  begin
    X := Number(First, Last, 11, X);
    Y := Number(First, Last, 21, Y);
    case Across of
      1, 4: Align := taMiddle;
      2: Align := taEnd;
    end;
    case Above of
      1: Stand := tsBottom;
      2: Stand := tsCenter;
      3: Stand := tsTop;
    end;
    if Across = 4 then Stand := tsCenter;
  end;
  Wide := Number(First, Last, 41, 1);
  if Wide <= 0 then Wide := 1;
  { 2 is mirrored, and 4 upside down. }
  Flags := Round(Number(First, Last, 71));
  if Flags and 2 <> 0 then Wide := -Wide;
  if Flags and 4 <> 0 then
  begin
    Angle := Angle + Pi;
    Wide := -Wide;
  end;
  AddText(M, WithSigns(Readable(Text(First, Last, 1))), X, Y, Number(First, Last, 40), Angle,
    Wide, 0, 1, Align, Stand);
end;

{ Takes the commands out of a text of many lines. See TDrawingText for what is left. }
function WithoutCommands(const Text: string; Height: Double): string;
var
  { The sizes outside of the braces that are open }
  Sizes: array of Double;
  Size: Double;
  I: Integer;

  function Argument: string;
  var
    Stop: Integer;
  begin
    Stop := Pos(';', Text, I);
    if Stop = 0 then Stop := Length(Text) + 1;
    Result := Copy(Text, I, Stop - I);
    I := Stop + 1;
  end;

  procedure SetSize(Value: Double);
  var
    Settings: TFormatSettings;
  begin
    Value := EnsureRange(Value, 0.01, 100);
    if Abs(Value - Size) < 1e-6 then Exit;
    Size := Value;
    Settings := DefaultFormatSettings;
    Settings.DecimalSeparator := '.';
    Result := Result + #2 + FloatToStrF(Size, ffGeneral, 6, 0, Settings) + #3;
  end;

  { Such as a half, or a small number above the line }
  function Stacked(Part: string): string;
  var
    J: Integer;
    Above, Below: string;
  begin
    for J := 1 to Length(Part) do
      if Part[J] in ['^', '/', '#'] then
      begin
        Above := Trim(Copy(Part, 1, J - 1));
        Below := Trim(Copy(Part, J + 1, MaxInt));
        if (Below = '') and (Above = '2') then Exit('²');
        if (Below = '') and (Above = '3') then Exit('³');
        if (Above = '') or (Below = '') then Exit(Above + Below);
        Exit(Above + '/' + Below);
      end;
    Result := Part;
  end;

var
  Part: string;
  Value: Double;
begin
  Result := '';
  Sizes := nil;
  Size := 1;
  I := 1;
  while I <= Length(Text) do
  begin
    case Text[I] of
      '{':
        begin
          SetLength(Sizes, Length(Sizes) + 1);
          Sizes[High(Sizes)] := Size;
        end;
      '}':
        if Sizes <> nil then
        begin
          SetSize(Sizes[High(Sizes)]);
          SetLength(Sizes, High(Sizes));
        end;
      '^':
        begin
          Inc(I);
          if I <= Length(Text) then
            case Text[I] of
              'J': Result := Result + #10;
              'I': Result := Result + '    ';
              ' ': Result := Result + '^';
            end;
        end;
      '\':
        begin
          Inc(I);
          if I > Length(Text) then Break;
          case Text[I] of
            'P', 'N', 'X': Result := Result + #10;
            '~': Result := Result + #$C2#$A0;
            '\', '{', '}': Result := Result + Text[I];
            'L', 'l', 'O', 'o', 'K', 'k': ;
            'S':
              begin
                Inc(I);
                Part := Stacked(Argument);
                { 5 1/2, and not 51/2 }
                if (Result <> '') and (Result[Length(Result)] in ['0'..'9']) and
                  (Pos('/', Part) > 0) then
                  Result := Result + ' ';
                Result := Result + Part;
                Continue;
              end;
            'H':
              begin
                Inc(I);
                Part := Argument;
                if (Part <> '') and (Part[Length(Part)] in ['x', 'X']) then
                  SetSize(Size * ToNumber(Copy(Part, 1, Length(Part) - 1), 1))
                else
                begin
                  Value := ToNumber(Part, 0);
                  if (Value > 0) and (Height > 0) then SetSize(Value / Height);
                end;
                Continue;
              end;
            'A', 'C', 'c', 'F', 'f', 'p', 'Q', 'T', 'W':
              begin
                Inc(I);
                Argument;
                Continue;
              end;
          else
            Result := Result + '\' + Text[I];
          end;
        end;
      #9: Result := Result + '    ';
      #0..#8, #10..#31: ;
    else
      Result := Result + Text[I];
    end;
    Inc(I);
  end;
end;

{ WithSigns for each line. It would drop the signs between them. }
function LinesWithSigns(const Text: string): string;
var
  I: Integer;
  Part: string;
begin
  Result := '';
  Part := '';
  for I := 1 to Length(Text) do
    if Text[I] in [#2, #3, #10] then
    begin
      Result := Result + WithSigns(Part) + Text[I];
      Part := '';
    end
    else
      Part := Part + Text[I];
  Result := Result + WithSigns(Part);
end;

{ Attachments count from 1: left, middle and right of the top, then of the middle and the
  bottom. }
procedure FindPlace(Attachment: Integer; out Align: TTextAlign; out Stand: TTextStand);
begin
  Attachment := EnsureRange(Attachment, 1, 9) - 1;
  Align := TTextAlign(Attachment mod 3);
  case Attachment div 3 of
    0: Stand := tsTop;
    1: Stand := tsCenter;
  else
    Stand := tsBottom;
  end;
end;

procedure TDxfReader.DrawLongText(First, Last: Integer; const M: TPlacement);
var
  Content: string;
  I: Integer;
  Height, Angle: Double;
  Align: TTextAlign;
  Stand: TTextStand;
begin
  Content := '';
  for I := First + 1 to Last do
    if FPairs[I].Code in [1, 3] then
      Content := Content + FPairs[I].Value;
  Height := Number(First, Last, 40);
  Angle := DegToRad(Number(First, Last, 50));
  if (Number(First, Last, 11) <> 0) or (Number(First, Last, 21) <> 0) then
    Angle := ArcTan2(Number(First, Last, 21), Number(First, Last, 11));
  FindPlace(Round(EnsureRange(Number(First, Last, 71, 1), 1, 9)), Align, Stand);
  AddText(M, LinesWithSigns(WithoutCommands(Readable(Content), Height)),
    Number(First, Last, 10), Number(First, Last, 20), Height, Angle,
    StyleWidth(Text(First, Last, 7)), Number(First, Last, 41),
    EnsureRange(Number(First, Last, 44, 1), 0.25, 4), Align, Stand);
end;

procedure TDxfReader.DrawNote(First, Last: Integer; const M: TPlacement);
type
  TPart = (ptOther, ptContext, ptLeader, ptLine);
var
  Part: TPart;
  Content: string;
  I, Attachment: Integer;
  { The end of a leader and how it goes on to the text, the corner before, and the text }
  EndX, EndY, WayX, WayY, OldX, OldY, NewX, X, Y, AcrossX, AcrossY, Height, Wrap: Double;
  { Corners of the line so far }
  Corners: Integer;
  Pair: TDxfPair;
begin
  Part := ptOther;
  Content := '';
  Attachment := 1;
  EndX := 0;
  EndY := 0;
  WayX := 0;
  WayY := 0;
  OldX := 0;
  OldY := 0;
  NewX := 0;
  X := 0;
  Y := 0;
  AcrossX := 1;
  AcrossY := 0;
  Height := 0;
  Wrap := 0;
  Corners := 0;
  for I := First + 1 to Last do
  begin
    Pair := FPairs[I];
    case Part of
      ptOther:
        if Pair.Code = 300 then Part := ptContext;
      ptContext:
        case Pair.Code of
          301: Break;
          302: Part := ptLeader;
          304: Content := Pair.Value;
          12: X := ToNumber(Pair.Value, 0);
          22: Y := ToNumber(Pair.Value, 0);
          13: AcrossX := ToNumber(Pair.Value, 1);
          23: AcrossY := ToNumber(Pair.Value, 0);
          41: Height := ToNumber(Pair.Value, 0);
          43: Wrap := ToNumber(Pair.Value, 0);
          171: Attachment := Round(EnsureRange(ToNumber(Pair.Value, 1), 1, 3));
        end;
      ptLeader:
        case Pair.Code of
          303: Part := ptContext;
          304:
            begin
              Part := ptLine;
              Corners := 0;
            end;
          10: EndX := ToNumber(Pair.Value, 0);
          20: EndY := ToNumber(Pair.Value, 0);
          11: WayX := ToNumber(Pair.Value, 0);
          21: WayY := ToNumber(Pair.Value, 0);
          40: AddLine(M, EndX, EndY, EndX + WayX * ToNumber(Pair.Value, 0),
            EndY + WayY * ToNumber(Pair.Value, 0), False);
        end;
      ptLine:
        case Pair.Code of
          10: NewX := ToNumber(Pair.Value, 0);
          20:
            begin
              if Corners > 0 then
                AddLine(M, OldX, OldY, NewX, ToNumber(Pair.Value, 0), False);
              OldX := NewX;
              OldY := ToNumber(Pair.Value, 0);
              Inc(Corners);
            end;
          305:
            begin
              if Corners > 0 then
                AddLine(M, OldX, OldY, EndX, EndY, False);
              Part := ptLeader;
            end;
        end;
    end;
  end;
  AddText(M, LinesWithSigns(WithoutCommands(Readable(Content), Height)), X, Y, Height,
    ArcTan2(AcrossY, AcrossX), 1, Wrap, 1, TTextAlign(Attachment - 1), tsTop);
end;

{ A block has the picture of a table, too. }
procedure TDxfReader.DrawTable(First, Last: Integer; const M: TPlacement; Depth: Integer);
var
  Block, Start: Integer;
begin
  Block := FBlocks.IndexOf(Text(First, Last, 2));
  if (Block < 0) or (Depth >= MaxDepth) then Exit;
  Start := PtrInt(FBlocks.Objects[Block]);
  DrawAll(EndOf(Start) + 1, Combine(M, Shifted(Number(First, Last, 10),
    Number(First, Last, 20))), Depth + 1);
end;

procedure TDxfReader.DrawMultiple(First, Last: Integer; const M: TPlacement);
var
  { The corner before and the first corner of each line }
  OldX, OldY, FirstX, FirstY: array of Double;
  I, Line, Corners: Integer;
  X, Y, AcrossX, AcrossY, Way, NewX, NewY: Double;
  IsFirst: Boolean;
begin
  OldX := nil;
  OldY := nil;
  FirstX := nil;
  FirstY := nil;
  X := 0;
  Y := 0;
  AcrossX := 0;
  AcrossY := 0;
  Line := 0;
  Corners := 0;
  IsFirst := False;
  for I := First + 1 to Last do
    case FPairs[I].Code of
      11:
        begin
          X := ToNumber(FPairs[I].Value, 0);
          Inc(Corners);
          Line := 0;
        end;
      21: Y := ToNumber(FPairs[I].Value, 0);
      13: AcrossX := ToNumber(FPairs[I].Value, 0);
      23: AcrossY := ToNumber(FPairs[I].Value, 0);
      { How many numbers a line has here. The first is its way from the corner, and the others
        are where it is broken. }
      74:
        begin
          IsFirst := True;
          Inc(Line);
        end;
      41:
        if IsFirst and (Corners > 0) then
        begin
          IsFirst := False;
          Way := ToNumber(FPairs[I].Value, 0);
          NewX := X + AcrossX * Way;
          NewY := Y + AcrossY * Way;
          if Corners = 1 then
          begin
            SetLength(OldX, Line);
            SetLength(OldY, Line);
            SetLength(FirstX, Line);
            SetLength(FirstY, Line);
            FirstX[Line - 1] := NewX;
            FirstY[Line - 1] := NewY;
          end
          else if Line <= Length(OldX) then
            AddLine(M, OldX[Line - 1], OldY[Line - 1], NewX, NewY, False);
          if Line <= Length(OldX) then
          begin
            OldX[Line - 1] := NewX;
            OldY[Line - 1] := NewY;
          end;
        end;
    end;
  { 2 is closed. }
  if (Corners > 2) and (Round(Number(First, Last, 71)) and 2 <> 0) then
    for I := 0 to High(OldX) do
      AddLine(M, OldX[I], OldY[I], FirstX[I], FirstY[I], False);
end;

procedure TDxfReader.DrawSpline(First, Last: Integer; const M: TPlacement);
var
  { X, Y and weight of each control point }
  Control, Work: array of array[0..2] of Double;
  Knots, Fit: array of Double;
  I, J, K, N, Degree, Steps, Weights: Integer;
  T, Part, X, Y, OldX, OldY: Double;

begin
  Control := nil;
  Knots := nil;
  Fit := nil;
  Weights := 0;
  Degree := Round(EnsureRange(Number(First, Last, 71, 3), 1, 20));
  for I := First + 1 to Last do
    case FPairs[I].Code of
      10:
        begin
          SetLength(Control, Length(Control) + 1);
          Control[High(Control)][0] := ToNumber(FPairs[I].Value, 0);
          Control[High(Control)][1] := 0;
          Control[High(Control)][2] := 1;
        end;
      20: if Control <> nil then Control[High(Control)][1] := ToNumber(FPairs[I].Value, 0);
      11, 21:
        begin
          SetLength(Fit, Length(Fit) + 1);
          Fit[High(Fit)] := ToNumber(FPairs[I].Value, 0);
        end;
      40:
        begin
          SetLength(Knots, Length(Knots) + 1);
          Knots[High(Knots)] := ToNumber(FPairs[I].Value, 0);
        end;
    end;
  { The weights can stand before the points. }
  for I := First + 1 to Last do
    if (FPairs[I].Code = 41) and (Weights < Length(Control)) then
    begin
      Control[Weights][2] := Max(1e-9, ToNumber(FPairs[I].Value, 1));
      Inc(Weights);
    end;
  N := Length(Control);
  if N = 0 then
  begin
    for I := 1 to Length(Fit) div 2 - 1 do
      AddLine(M, Fit[I * 2 - 2], Fit[I * 2 - 1], Fit[I * 2], Fit[I * 2 + 1], True);
    Exit;
  end;
  if (N <= Degree) or (Length(Knots) <> N + Degree + 1) then
  begin
    for I := 1 to N - 1 do
      AddLine(M, Control[I - 1][0], Control[I - 1][1], Control[I][0], Control[I][1], True);
    Exit;
  end;
  Work := nil;
  SetLength(Work, Degree + 1);
  OldX := 0;
  OldY := 0;
  { Each piece between two knots alone, so that corners stay sharp }
  for K := Degree to N - 1 do
  begin
    if Knots[K + 1] <= Knots[K] then Continue;
    Steps := 8;
    if Degree = 1 then Steps := 1;
    for I := 0 to Steps do
    begin
      T := Knots[K] + (Knots[K + 1] - Knots[K]) * I / Steps;
      for J := 0 to Degree do
      begin
        Work[J][2] := Control[K - Degree + J][2];
        Work[J][0] := Control[K - Degree + J][0] * Work[J][2];
        Work[J][1] := Control[K - Degree + J][1] * Work[J][2];
      end;
      for Weights := 1 to Degree do
        for J := Degree downto Weights do
        begin
          Part := Knots[J + 1 + K - Weights] - Knots[J + K - Degree];
          if Part > 0 then
            Part := (T - Knots[J + K - Degree]) / Part;
          Work[J][0] := Work[J - 1][0] * (1 - Part) + Work[J][0] * Part;
          Work[J][1] := Work[J - 1][1] * (1 - Part) + Work[J][1] * Part;
          Work[J][2] := Work[J - 1][2] * (1 - Part) + Work[J][2] * Part;
        end;
      X := Work[Degree][0] / Work[Degree][2];
      Y := Work[Degree][1] / Work[Degree][2];
      if I > 0 then
        AddLine(M, OldX, OldY, X, Y, Degree > 1);
      OldX := X;
      OldY := Y;
    end;
  end;
end;

procedure TDxfReader.AddBulge(const M: TPlacement; X1, Y1, X2, Y2, Bulge: Double);
var
  Turn, Radius, Size, Height, X, Y: Double;
begin
  Size := Hypot(X2 - X1, Y2 - Y1);
  if (Abs(Bulge) < 1e-6) or (Size = 0) then
  begin
    AddLine(M, X1, Y1, X2, Y2, False);
    Exit;
  end;
  { The bulge is the tangent of a quarter of the angle. To the left when it is positive. }
  Turn := 4 * ArcTan(Bulge);
  Radius := Size * (1 + Bulge * Bulge) / (4 * Abs(Bulge));
  Height := Size * (1 - Bulge * Bulge) / (4 * Bulge);
  X := (X1 + X2) / 2 - (Y2 - Y1) / Size * Height;
  Y := (Y1 + Y2) / 2 + (X2 - X1) / Size * Height;
  AddArc(M, X, Y, Radius, ArcTan2(Y1 - Y, X1 - X), Turn);
end;

procedure TDxfReader.AddArc(const M: TPlacement; X, Y, Radius, Start, Turn: Double);
var
  I, Sides: Integer;
  X1, Y1, X2, Y2: Double;
begin
  if Radius <= 0 then Exit;
  Sides := Max(2, Ceil(Abs(Turn) / (2 * Pi) * CircleSides - 1e-9));
  X1 := X + Radius * Cos(Start);
  Y1 := Y + Radius * Sin(Start);
  for I := 1 to Sides do
  begin
    X2 := X + Radius * Cos(Start + Turn * I / Sides);
    Y2 := Y + Radius * Sin(Start + Turn * I / Sides);
    AddLine(M, X1, Y1, X2, Y2, True);
    X1 := X2;
    Y1 := Y2;
  end;
  AddCenter(M, X, Y);
end;

procedure TDxfReader.AddCenter(const M: TPlacement; X, Y: Double);
begin
  SetLength(FCenters, Length(FCenters) + 1);
  FCenters[High(FCenters)].X := M.A * X + M.C * Y + M.E;
  FCenters[High(FCenters)].Y := M.B * X + M.D * Y + M.F;
end;

procedure TDxfReader.AddLine(const M: TPlacement; X1, Y1, X2, Y2: Double; Round: Boolean);
var
  Line: TDrawingLine;
begin
  Line.X1 := M.A * X1 + M.C * Y1 + M.E;
  Line.Y1 := M.B * X1 + M.D * Y1 + M.F;
  Line.X2 := M.A * X2 + M.C * Y2 + M.E;
  Line.Y2 := M.B * X2 + M.D * Y2 + M.F;
  Line.Round := Round;
  if (Line.X1 = Line.X2) and (Line.Y1 = Line.Y2) then Exit;
  if FLineCount >= MaxLines then
    raise ESketchError.Create('DXF 파일에 선이 너무 많습니다.');
  if FLineCount = Length(FLines) then
    SetLength(FLines, Max(256, FLineCount * 2));
  FLines[FLineCount] := Line;
  Inc(FLineCount);
end;

function TDxfReader.Read(Stream: TStream): TSketchDrawing;
var
  I: Integer;
  Left, Bottom, Right, Top: Double;
begin
  ReadPairs(Stream);
  ReadSections;
  if FLineCount = 0 then
    raise ESketchError.Create('DXF 파일에 보여 줄 선이 없습니다.');
  SetLength(FLines, FLineCount);
  Left := MaxDouble;
  Bottom := MaxDouble;
  Right := -MaxDouble;
  Top := -MaxDouble;
  for I := 0 to High(FLines) do
  begin
    Left := Min(Left, Min(FLines[I].X1, FLines[I].X2));
    Right := Max(Right, Max(FLines[I].X1, FLines[I].X2));
    Bottom := Min(Bottom, Min(FLines[I].Y1, FLines[I].Y2));
    Top := Max(Top, Max(FLines[I].Y1, FLines[I].Y2));
  end;
  { Plans can be far away from the origin. }
  for I := 0 to High(FLines) do
  begin
    FLines[I].X1 := (FLines[I].X1 - Left) * FUnit;
    FLines[I].Y1 := (FLines[I].Y1 - Bottom) * FUnit;
    FLines[I].X2 := (FLines[I].X2 - Left) * FUnit;
    FLines[I].Y2 := (FLines[I].Y2 - Bottom) * FUnit;
  end;
  for I := 0 to High(FCenters) do
  begin
    FCenters[I].X := (FCenters[I].X - Left) * FUnit;
    FCenters[I].Y := (FCenters[I].Y - Bottom) * FUnit;
  end;
  SetLength(FTexts, FTextCount);
  for I := 0 to High(FTexts) do
    with FTexts[I] do
    begin
      X := (X - Left) * FUnit;
      Y := (Y - Bottom) * FUnit;
      AcrossX := AcrossX * FUnit;
      AcrossY := AcrossY * FUnit;
      UpX := UpX * FUnit;
      UpY := UpY * FUnit;
    end;
  Result.Name := '';
  Result.Image := nil;
  Result.Lines := FLines;
  Result.Centers := FCenters;
  Result.Texts := FTexts;
  Result.Width := (Right - Left) * FUnit;
  Result.Height := (Top - Bottom) * FUnit;
  Result.Hidden := False;
  Result.Selected := False;
  LayDown(Result, 1);
end;

function ReadDxf(Stream: TStream): TSketchDrawing;
var
  Reader: TDxfReader;
begin
  Reader := TDxfReader.Create;
  try
    Result := Reader.Read(Stream);
  finally
    Reader.Free;
  end;
end;

end.
