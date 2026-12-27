{ Hatches from files, and some that are always there. }
unit Scene3D.Sketch.HatchFiles;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Classes, Math, Types, base64, zipper, DOM, XMLRead, Vcl.Graphics,
  Scene3D.Geometry, Scene3D.Sketch.Model, Scene3D.Sketch.Hatch, Scene3D.Sketch.Images;

{ The patterns of a .pat file, the hatch of a .skh file, or a .png or .jpg picture as one. Raises
  ESketchError, which tells the user why the file cannot be read }
function ReadHatches(const FileName: string): TSketchHatches;
{ The text of a .pat file. What cannot be read in it is left out. }
function ReadPattern(const Text: string): TSketchHatches;
{ Patterns for the usual materials, and plain colors }
function UsualHatches: TSketchHatches;
{ A sample of it with black lines, a few of them whatever its scale is }
procedure DrawHatch(const Hatch: TSketchHatch; Bitmap: TBitmap; Width, Height: Integer);

implementation

const
  { Patterns are drawn for paper, where they are about ten times smaller. }
  UsualScale = 10;
  MostFileSize = 64 * 1024 * 1024;

  UsualPatterns: array[0..15] of string = (
    '*사선'#10'45, 0,0, 0,0.2',
    '*반대 사선'#10'135, 0,0, 0,0.2',
    '*촘촘한 사선'#10'45, 0,0, 0,0.08',
    '*그물'#10'45, 0,0, 0,0.2'#10'135, 0,0, 0,0.2',
    '*격자'#10'0, 0,0, 0,0.4'#10'90, 0,0, 0,0.4',
    '*금속'#10'45, 0,0, 0,0.25'#10'45, 0.07,0, 0,0.25',
    '*벽돌'#10'0, 0,0, 0,0.25'#10'90, 0,0, 0.25,0.4, 0.25,-0.25',
    { Two kinds of small triangles, and points between them }
    '*콘크리트'#10'0, 0.2,0.3, 0.45,0.779423, 0.13,-0.77'#10 +
      '60, 0.2,0.3, 0.45,0.779423, 0.13,-0.77'#10'120, 0.33,0.3, 0.45,0.779423, 0.13,-0.77'#10 +
      '0, 0.6,0.62, 0.45,0.779423, 0.08,-0.82'#10'60, 0.64,0.550718, 0.45,0.779423, 0.08,-0.82' +
      #10'120, 0.64,0.550718, 0.45,0.779423, 0.08,-0.82'#10 +
      '37, 0,0, 0.31,0.23, 0,-0.61,0,-0.47,0,-0.73'#10'121, 0.1,0.05, 0.37,0.29, 0,-0.53,0,-0.81',
    '*모래'#10'37, 0,0, 0.31,0.11, 0,-0.31,0,-0.27,0,-0.43'#10 +
      '121, 0.1,0.05, 0.17,0.13, 0,-0.23,0,-0.41',
    { Steep lines up and down between two level ones }
    '*단열재'#10'0, 0,0, 0,0.6'#10'0, 0,0.3, 0,0.6'#10 +
      '71.565051, 0,0, -0.0632456,0.1897367, 0.3162278,-0.3162278'#10 +
      '108.434949, 0.2,0, 0.0632456,0.1897367, 0.3162278,-0.3162278',
    { Squares with three lines, in turns level and upright }
    '*흙'#10'45, 0,0, 0.4,0.4, 0.4,-0.4'#10'45, -0.0989949,0.0989949, 0.4,0.4, 0.4,-0.4'#10 +
      '45, -0.1979899,0.1979899, 0.4,0.4, 0.4,-0.4'#10 +
      '135, 0.3323402,0.3323402, 0.4,0.4, 0.4,-0.4'#10 +
      '135, 0.4313351,0.4313351, 0.4,0.4, 0.4,-0.4'#10 +
      '135, 0.5303301,0.5303301, 0.4,0.4, 0.4,-0.4',
    '*나무'#10'0, 0,0, 0.35,0.09, 1.1,-0.07,0.6,-0.05'#10'0, 0.2,0.04, 0.5,0.27, 0.5,-0.9',
    '*물'#10'0, 0,0, 0.25,0.15, 0.3,-0.2',
    '*벌집'#10'0, 0,0, 0.3,0.1732051, 0.2,-0.4'#10'120, 0,0, 0.3,0.1732051, 0.2,-0.4'#10 +
      '240, 0,0, 0.3,0.1732051, 0.2,-0.4',
    '*가로줄'#10'0, 0,0, 0,0.2',
    '*세로줄'#10'90, 0,0, 0,0.2');

function SplitNumbers(const Line: string; out Values: TDoubleDynArray): Boolean;
var
  Parts: TStringArray;
  I: Integer;
begin
  Result := False;
  Parts := Line.Split([',']);
  Values := nil;
  SetLength(Values, Length(Parts));
  for I := 0 to High(Parts) do
    if not TryStrToFloat(Trim(Parts[I]), Values[I], TFormatSettings.Invariant) or
      (Abs(Values[I]) > 1e9) then Exit;
  Result := Length(Values) >= 5;
end;

{ Pieces and gaps in turns, beginning with a piece }
procedure SetDashes(var Line: THatchLine; const Values: TDoubleDynArray; First: Integer);
var
  I: Integer;
  Before, Sum: Double;
begin
  Line.Dashes := nil;
  Before := 0;
  for I := First to High(Values) do
    if Values[I] >= 0 then
    begin
      if Odd(Length(Line.Dashes)) then
        Line.Dashes[High(Line.Dashes)] := Line.Dashes[High(Line.Dashes)] + Values[I]
      else
        Line.Dashes := Line.Dashes + [Values[I]];
    end
    else if Line.Dashes = nil then
      Before := Before - Values[I]
    else if Odd(Length(Line.Dashes)) then
      Line.Dashes := Line.Dashes + [-Values[I]]
    else
      Line.Dashes[High(Line.Dashes)] := Line.Dashes[High(Line.Dashes)] - Values[I];
  if Line.Dashes = nil then Exit;
  if Odd(Length(Line.Dashes)) then Line.Dashes := Line.Dashes + [0.0];
  { A gap at the beginning goes to the end, and the first piece is that much later. }
  if Before > 0 then
  begin
    Line.Dashes[High(Line.Dashes)] := Line.Dashes[High(Line.Dashes)] + Before;
    Line.X := Line.X + Cos(DegToRad(Line.Angle)) * Before;
    Line.Y := Line.Y + Sin(DegToRad(Line.Angle)) * Before;
  end;
  Sum := 0;
  Before := 0;
  for I := 0 to High(Line.Dashes) do
  begin
    Sum := Sum + Line.Dashes[I];
    if Odd(I) then Before := Before + Line.Dashes[I];
  end;
  if (Before = 0) or (Sum < 1e-6) then Line.Dashes := nil;
end;

function ReadPattern(const Text: string): TSketchHatches;
var
  Lines: TStringList;
  I, Cut: Integer;
  Line: string;
  Values: TDoubleDynArray;
  New: THatchLine;
  Scale: Double;
begin
  Result := nil;
  Scale := 1;
  Lines := TStringList.Create;
  try
    Lines.Text := Text;
    for I := 0 to Lines.Count - 1 do
    begin
      Line := Trim(Lines[I]);
      if SameText(StringReplace(Line, ' ', '', [rfReplaceAll]), ';%UNITS=MM') then
        Scale := 1 / InchLength;
      Cut := Pos(';', Line);
      if Cut > 0 then Line := Trim(Copy(Line, 1, Cut - 1));
      if Line = '' then Continue;
      if Line[1] = '*' then
      begin
        Cut := Pos(',', Line);
        if Cut = 0 then Cut := Length(Line) + 1;
        Result := Result + [NewHatch(Trim(Copy(Line, 2, Cut - 2)), $FFFFFF)];
        Continue;
      end;
      if (Result = nil) or not SplitNumbers(Line, Values) then Continue;
      for Cut := 1 to High(Values) do
        Values[Cut] := Values[Cut] * Scale;
      New.Angle := Values[0];
      New.X := Values[1];
      New.Y := Values[2];
      New.Along := Values[3];
      New.Across := Values[4];
      SetDashes(New, Values, 5);
      with Result[High(Result)] do
        Insert([New], Lines, Length(Lines));
    end;
  finally
    Lines.Free;
  end;
  { Names without lines }
  Cut := 0;
  for I := 0 to High(Result) do
    if Result[I].Lines <> nil then
    begin
      Result[Cut] := Result[I];
      Inc(Cut);
    end;
  SetLength(Result, Cut);
end;

{ The numbers of SketchUp for the lines: angle, x, y, along, across, how many pieces, and
  for each one how long it and the gap are }
procedure TakeLines(var Hatch: TSketchHatch; const Text: string);
var
  Data: string;
  I, K, Count, Pieces: Integer;
  New: THatchLine;

  function Take: Double;
  var
    Bits: LongWord;
    Value: Single absolute Bits;
  begin
    Result := 0;
    if I >= Count then Exit;
    Move(Data[I * 4 + 1], Bits, 4);
    Bits := LEtoN(Bits);
    Inc(I);
    if (Bits shr 23) and $FF = $FF then Exit;
    Result := EnsureRange(Value, -1e9, 1e9);
  end;

begin
  Data := DecodeStringBase64(Text);
  Count := Length(Data) div 4;
  I := 0;
  while I + 6 <= Count do
  begin
    New.Angle := Take;
    New.X := Take;
    New.Y := Take;
    New.Along := Take;
    New.Across := Take;
    Pieces := Round(EnsureRange(Take, 0, (Count - I) div 2));
    New.Dashes := nil;
    SetLength(New.Dashes, Pieces * 2);
    for K := 0 to High(New.Dashes) do
      New.Dashes[K] := Max(Take, 0);
    { One piece without a gap }
    if (Pieces = 1) and (New.Dashes[1] = 0) then New.Dashes := nil;
    Insert([New], Hatch.Lines, Length(Hatch.Lines));
  end;
end;

type
  { Takes the files of a .skh out of it without writing them }
  TFileTaker = class
    Text, Image: TMemoryStream;
    procedure Make(Sender: TObject; var Stream: TStream; Item: TFullZipFileEntry);
    procedure Done(Sender: TObject; var Stream: TStream; Item: TFullZipFileEntry);
    destructor Destroy; override;
  end;

destructor TFileTaker.Destroy;
begin
  Text.Free;
  Image.Free;
  inherited Destroy;
end;

procedure TFileTaker.Make(Sender: TObject; var Stream: TStream; Item: TFullZipFileEntry);
begin
  if Item.Size > MostFileSize then
    raise ESketchError.Create('파일이 너무 큽니다.');
  Stream := TMemoryStream.Create;
end;

procedure TFileTaker.Done(Sender: TObject; var Stream: TStream; Item: TFullZipFileEntry);
var
  Name, Ending: string;
begin
  Stream.Position := 0;
  Name := LowerCase(ExtractFileName(Item.ArchiveFileName));
  Ending := ExtractFileExt(Name);
  if (Name = 'document.xml') and (Text = nil) then
    Text := Stream as TMemoryStream
  else if (Pos('thumbnail', Name) = 0) and (Image = nil) and ((Ending = '.png') or
    (Ending = '.jpg') or (Ending = '.jpeg') or (Ending = '.bmp')) then
    Image := Stream as TMemoryStream
  else
    Stream.Free;
  Stream := nil;
end;

function FindPattern(Node: TDOMNode): TDOMElement;
var
  Name: string;
begin
  Result := nil;
  while (Node <> nil) and (Result = nil) do
  begin
    if Node is TDOMElement then
    begin
      Name := string(Node.NodeName);
      if SameText(Copy(Name, Pos(':', Name) + 1, MaxInt), 'hatchpattern') then
        Exit(TDOMElement(Node));
      Result := FindPattern(Node.FirstChild);
    end;
    Node := Node.NextSibling;
  end;
end;

function ReadPackedHatch(const FileName: string): TSketchHatch;
var
  Taker: TFileTaker;
  Zip: TUnZipper;
  Document: TXMLDocument;
  Item: TDOMElement;

  function NumberOf(const Name: string; Usual: Double): Double;
  begin
    Result := StrToFloatDef(string(Item.GetAttribute(DOMString(Name))), Usual, TFormatSettings.Invariant);
    if Abs(Result) > 1e6 then Result := Usual;
  end;

  function ColorOf(const Name: string): LongWord;
  begin
    Result := EnsureRange(StrToIntDef(string(Item.GetAttribute(DOMString(Name))), 255), 0, 255);
  end;

begin
  Taker := TFileTaker.Create;
  Zip := TUnZipper.Create;
  Document := nil;
  try
    Zip.FileName := FileName;
    Zip.OnCreateStream := Taker.Make;
    Zip.OnDoneStream := Taker.Done;
    Zip.UnZipAllFiles;
    Item := nil;
    if Taker.Text <> nil then
    begin
      ReadXMLFile(Document, Taker.Text);
      Item := FindPattern(Document.DocumentElement);
    end;
    if Item = nil then raise ESketchError.Create('파일에 해치가 없습니다.');
    Result := NewHatch(string(UTF8Encode(Item.GetAttribute('name'))),
      ColorOf('colorRed') or ColorOf('colorGreen') shl 8 or ColorOf('colorBlue') shl 16);
    Result.ScaleX := NumberOf('xScale', 1);
    Result.ScaleY := NumberOf('yScale', 1);
    Result.Angle := NumberOf('rotationAngle', 0);
    if Item.GetAttribute('hasPat') = '1' then
      TakeLines(Result, string(Item.GetAttribute('patData')));
    if (Item.GetAttribute('hasTexture') = '1') and (Taker.Image <> nil) then
    begin
      SetLength(Result.Image, Taker.Image.Size);
      if Result.Image <> nil then Taker.Image.ReadBuffer(Result.Image[0], Length(Result.Image));
      { SketchUp does not turn pictures. }
      Result.Angle := 0;
    end;
  finally
    Document.Free;
    Zip.Free;
    Taker.Free;
  end;
end;

function ReadHatches(const FileName: string): TSketchHatches;
var
  Ending, Name, Text: string;
  Data: TBytes;
  I: Integer;
begin
  Ending := LowerCase(ExtractFileExt(FileName));
  Name := ChangeFileExt(ExtractFileName(FileName), '');
  Result := nil;
  try
    if Ending = '.skh' then
      Result := [ReadPackedHatch(FileName)]
    else
    begin
      Data := ReadFile(FileName);
      if Ending = '.pat' then
      begin
        SetString(Text, PAnsiChar(Pointer(Data)), Length(Data));
        Result := ReadPattern(Text);
        if Result = nil then raise ESketchError.Create('파일에 해치 무늬가 없습니다.');
        for I := 0 to High(Result) do
        begin
          Result[I].ScaleX := UsualScale;
          Result[I].ScaleY := UsualScale;
        end;
      end
      else
      begin
        { Raises when this is no picture }
        DecodeImage(Data).Free;
        Result := [NewHatch(Name, $FFFFFF)];
        Result[0].Image := Data;
        Result[0].ScaleX := UsualScale;
        Result[0].ScaleY := UsualScale;
      end;
    end;
  except
    on ESketchError do raise;
    on E: Exception do
      raise ESketchError.CreateFmt('%s 파일을 읽을 수 없습니다.', [ExtractFileName(FileName)]);
  end;
  for I := 0 to High(Result) do
    if Result[I].Name = '' then Result[I].Name := Name;
end;

function UsualHatches: TSketchHatches;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to High(UsualPatterns) do
    Result := Result + ReadPattern(UsualPatterns[I]);
  for I := 0 to High(Result) do
  begin
    Result[I].ScaleX := UsualScale;
    Result[I].ScaleY := UsualScale;
  end;
  Result := Result + [NewHatch('검은색', $000000), NewHatch('회색', $808080),
    NewHatch('밝은 회색', $C8C8C8), NewHatch('흰색', $FFFFFF)];
end;

procedure DrawHatch(const Hatch: TSketchHatch; Bitmap: TBitmap; Width, Height: Integer);
const
  { How many lines, or how many of the picture }
  LinesShown = 4.5;
  { So that close lines are closer here, too }
  LeastShown = 0.7;
  PicturesShown = 1.5;
var
  Shown: TSketchHatch;
  Size, Largest, Closest, Space: Double;
  Corners: array[0..7] of TVector3;
  Pieces: THatchPieces;
  Picture: TBitmap;
  I, Side, X, Y: Integer;

  { Part is how much of the pixel is black. }
  procedure Darken(X, Y: Integer; Part: Double);
  var
    Pixel: PByte;
    I: Integer;
  begin
    if not InRange(X, 0, Width - 1) or not InRange(Y, 0, Height - 1) then Exit;
    Pixel := PByte(Bitmap.ScanLine[Y]) + X * 4;
    for I := 0 to 2 do
      Pixel[I] := Round(Pixel[I] * (1 - Part));
  end;

  { Each step along the longer side has two pixels, which share the line. }
  procedure DrawLine(const A, B: TVector3);
  var
    X1, Y1, X2, Y2, Part, Place: Double;
    I, Steps: Integer;
  begin
    X1 := A.X / Size;
    Y1 := Height - 1 - A.Z / Size;
    X2 := B.X / Size;
    Y2 := Height - 1 - B.Z / Size;
    Steps := Min(Round(Max(Abs(X2 - X1), Abs(Y2 - Y1))), Width + Height);
    for I := 0 to Steps do
    begin
      Part := I / Max(1, Steps);
      if Abs(X2 - X1) >= Abs(Y2 - Y1) then
      begin
        Place := Y1 + (Y2 - Y1) * Part;
        Darken(Round(X1 + (X2 - X1) * Part), Floor(Place), 1 - Place + Floor(Place));
        Darken(Round(X1 + (X2 - X1) * Part), Floor(Place) + 1, Place - Floor(Place));
      end
      else
      begin
        Place := X1 + (X2 - X1) * Part;
        Darken(Floor(Place), Round(Y1 + (Y2 - Y1) * Part), 1 - Place + Floor(Place));
        Darken(Floor(Place) + 1, Round(Y1 + (Y2 - Y1) * Part), Place - Floor(Place));
      end;
    end;
  end;

begin
  Bitmap.PixelFormat := pf32bit;
  Bitmap.SetSize(Width, Height);
  Bitmap.Canvas.Brush.Style := bsSolid;
  Bitmap.Canvas.Brush.Color := TColor(Hatch.Color);
  Bitmap.Canvas.FillRect(Rect(0, 0, Width, Height));
  if Hatch.Image <> nil then
  try
    Picture := DecodeImage(Hatch.Image);
    try
      Side := Max(1, Round(Min(Width, Height) / PicturesShown));
      for Y := 1 to Height div Side + 1 do
        for X := 0 to Width div Side do
          Bitmap.Canvas.StretchDraw(Bounds(X * Side, Height - Y * Side, Side, Side), Picture);
    finally
      Picture.Free;
    end;
  except
    { Then there is only the color. }
    on ESketchError do;
  end;
  if Hatch.Lines = nil then Exit;
  Shown := Hatch;
  Largest := Max(Max(Abs(Hatch.ScaleX), Abs(Hatch.ScaleY)), 1e-6);
  Shown.ScaleX := Hatch.ScaleX / Largest;
  Shown.ScaleY := Hatch.ScaleY / Largest;
  { Between the closest lines and those that are furthest from each other }
  Size := 0;
  Closest := MaxDouble;
  for I := 0 to High(Hatch.Lines) do
  begin
    Space := Abs(Hatch.Lines[I].Across);
    if Space = 0 then Continue;
    Size := Max(Size, Space);
    Closest := Min(Closest, Space);
  end;
  if Size = 0 then
    Size := 1
  else
    Size := Sqrt(Size) * Sqrt(Closest);
  { Millimeters for a pixel }
  Size := Max(Size * LinesShown, LeastShown) * InchLength / Max(1, Min(Width, Height));
  Corners[0] := Vector3(0, 0, 0);
  Corners[1] := Vector3(Width * Size, 0, 0);
  Corners[2] := Corners[1];
  Corners[3] := Vector3(Width * Size, 0, Height * Size);
  Corners[4] := Corners[3];
  Corners[5] := Vector3(0, 0, Height * Size);
  Corners[6] := Corners[5];
  Corners[7] := Corners[0];
  Pieces := HatchPieces(Shown, Corners[0], Vector3(0, 1, 0), Corners);
  for I := 0 to High(Pieces) do
    DrawLine(Pieces[I].A, Pieces[I].B);
end;

end.
