{ Writes a picture made of lines:
    .pdf  a page to be printed, with a scale or as large as the paper is
    .svg  the same for programs that draw
    .dxf  as long as everything is, for CAD programs }
unit Scene3D.Sketch.PlotFiles;

{$mode delphi}{$H+}

interface

uses
  SysUtils, StrUtils, Classes, Math, zstream, Scene3D.Geometry, Scene3D.Sketch.Model,
  Scene3D.Sketch.Plot, Scene3D.Sketch.Outlines, Scene3D.Sketch.NoteShow;

type
  TPageOptions = record
    { 100 makes a meter a centimeter long. Zero fills the paper. }
    Scale: Double;
    { In millimeters. Zeros make a page around the picture. }
    Width, Height: Double;
    Margin: Double;
  end;

const
  PlotKinds: array[0..2] of string = ('.pdf', '.svg', '.dxf');
  { A4 across, with everything on it }
  DefaultPage: TPageOptions = (Scale: 0; Width: 297; Height: 210; Margin: 10);
  { How thick lines are, in millimeters on the paper }
  PlotWidths: array[TPlotKind] of Double = (0.13, 0.25, 0.5, 0.13, 0.13);

{ The scale that makes the picture as large as the paper }
function FittingScale(const Plot: TPlot; const Page: TPageOptions): Double;
{ The next one of 1, 2, 2.5 and 5 times 1, 10, 100 and so on that is not less }
function RoundScale(Scale: Double): Double;
{ Whether all of it is on the paper }
function FitsPage(const Plot: TPlot; const Page: TPageOptions): Boolean;
{ A plot whose dimensions have letters of 2.5 mm on the paper. For a picture without
  perspective a scale of zero becomes the one that fills the paper. }
function PlotForPage(Model: TSketchModel; Camera: TCamera3D; var Page: TPageOptions): TPlot;
{ The same for what PlotSection makes. The camera only counts with AsSeen. }
function SectionForPage(Model: TSketchModel; Camera: TCamera3D; AsSeen: Boolean;
  var Page: TPageOptions): TPlot;
{ The extension tells the kind of the file. A .dxf file has no page. Raises ESketchError,
  which tells the user why it cannot be written. }
procedure SavePlot(const Plot: TPlot; const FileName: string; const Page: TPageOptions);

implementation

const
  LayerNames: array[TPlotKind] of string = ('EDGES', 'OUTLINES', 'CUT', 'HATCH',
    'DIMENSIONS');
  PointsPerMm = 72 / 25.4;
  { What programs show at the most }
  LargestPage = 5000;

var
  Dots: TFormatSettings;

function Number(Value: Double): string;
begin
  if Abs(Value) < 1e-9 then Exit('0');
  Result := FloatToStrF(Value, ffGeneral, 9, 0, Dots);
end;

function FittingScale(const Plot: TPlot; const Page: TPageOptions): Double;
begin
  Result := Max((Plot.Right - Plot.Left) / Max(Page.Width - Page.Margin * 2, 1),
    (Plot.Top - Plot.Bottom) / Max(Page.Height - Page.Margin * 2, 1));
  if Result <= 0 then Result := 1;
end;

function RoundScale(Scale: Double): Double;
const
  Steps: array[0..4] of Double = (1, 2, 2.5, 5, 10);
var
  Power_: Double;
  I: Integer;
begin
  if Scale <= 0 then Exit(1);
  Power_ := Power(10, Floor(Log10(Scale) + 1e-9));
  for I := 0 to High(Steps) do
  begin
    Result := Steps[I] * Power_;
    if Result >= Scale * (1 - 1e-6) then Exit;
  end;
end;

function FitsPage(const Plot: TPlot; const Page: TPageOptions): Boolean;
begin
  Result := (Page.Scale = 0) or (Page.Width = 0) or
    ((Plot.Right - Plot.Left) / Page.Scale <= Page.Width - Page.Margin * 2 + 0.01) and
    ((Plot.Top - Plot.Bottom) / Page.Scale <= Page.Height - Page.Margin * 2 + 0.01);
end;

{ With the patterns of lines still in one piece }
function WholePlot(Model: TSketchModel; Camera: TCamera3D; var Page: TPageOptions): TPlot;
const
  LetterSize = 2.5;
var
  Step: Integer;
begin
  if Camera.Projection = pkPerspective then
  begin
    { It has no scale, whatever the page says. }
    Page.Scale := 0;
    Exit(PlotModel(Model, Camera));
  end;
  if Page.Scale > 0 then Exit(PlotModel(Model, Camera, LetterSize * Page.Scale));
  if (Page.Width <= 0) or (Page.Height <= 0) then
  begin
    Page.Scale := 100;
    Exit(PlotModel(Model, Camera, LetterSize * Page.Scale));
  end;
  { Letters outside of the walls need some room, too. }
  Result := PlotModel(Model, Camera);
  for Step := 1 to 2 do
    Result := PlotModel(Model, Camera, LetterSize * FittingScale(Result, Page));
  Page.Scale := FittingScale(Result, Page);
end;

function PlotForPage(Model: TSketchModel; Camera: TCamera3D; var Page: TPageOptions): TPlot;
const
  { How long a pixel of a line pattern is on the paper }
  PatternSize = 0.25;
var
  Scale: Double;
begin
  Result := WholePlot(Model, Camera, Page);
  Scale := Page.Scale;
  if Scale <= 0 then Scale := 100;
  if (Page.Scale <= 0) and (Page.Width > 0) and (Page.Height > 0) then
    Scale := FittingScale(Result, Page);
  BreakLines(Result, PatternSize * Scale);
end;

function SectionForPage(Model: TSketchModel; Camera: TCamera3D; AsSeen: Boolean;
  var Page: TPageOptions): TPlot;
begin
  Result := PlotSection(Model, Camera, AsSeen);
  if not Result.IsTrue then
    Page.Scale := 0
  else if Page.Scale <= 0 then
    if (Page.Width > 0) and (Page.Height > 0) then
      Page.Scale := FittingScale(Result, Page)
    else
      Page.Scale := 100;
end;

procedure SaveText(const FileName, Text: string);
var
  Stream: TFileStream;
begin
  try
    Stream := TFileStream.Create(FileName, fmCreate);
    try
      Stream.WriteBuffer(Text[1], Length(Text));
    finally
      Stream.Free;
    end;
  except
    raise ESketchError.CreateFmt('%s 파일을 쓸 수 없습니다.', [FileName]);
  end;
end;

{ The paper, and where the picture is on it }
type
  TSheet = record
    Width, Height, Scale: Double;
    { What to add to the lengths of the plot before they are divided by Scale }
    Left, Bottom: Double;
    { How high a capital letter of a font with the size 1000 is }
    Capital: Double;
  end;

function NoteFont: TLetterFont;
begin
  Result := Default(TLetterFont);
  Result.Name := NoteFontName;
end;

function FindSheet(const Plot: TPlot; const Page: TPageOptions): TSheet;
var
  Line: TLetterLine;
  Step: Double;
  I, J: Integer;
begin
  Result.Scale := Page.Scale;
  Result.Width := Page.Width;
  Result.Height := Page.Height;
  if (Page.Width <= 0) or (Page.Height <= 0) then
  begin
    if Result.Scale <= 0 then Result.Scale := 100;
    Result.Width := (Plot.Right - Plot.Left) / Result.Scale + Page.Margin * 2;
    Result.Height := (Plot.Top - Plot.Bottom) / Result.Scale + Page.Margin * 2;
  end;
  if Result.Scale <= 0 then Result.Scale := FittingScale(Plot, Page);
  if Max(Result.Width, Result.Height) > LargestPage then
    raise ESketchError.Create('종이가 5미터보다 커집니다. 더 작은 축척을 골라 주세요.');
  { In the middle }
  Result.Left := Result.Width * Result.Scale / 2 - (Plot.Left + Plot.Right) / 2;
  Result.Bottom := Result.Height * Result.Scale / 2 - (Plot.Bottom + Plot.Top) / 2;
  Result.Capital := 0;
  if (Plot.Texts <> nil) and FindOutlines('H', NoteFont, Line, Step) then
    for I := 0 to High(Line.Loops) do
      for J := 0 to High(Line.Loops[I]) do
        Result.Capital := Max(Result.Capital, Line.Loops[I][J].Y);
end;

{ One kind of lines after the other, and connected lines without a new beginning }
function LineText(const Plot: TPlot; const Sheet: TSheet; Kind: TPlotKind; Unit_: Double;
  Turned: Boolean; const MoveSign, LineSign: string): string;
var
  Parts: TStringList;
  I: Integer;
  LastX, LastY, X1, Y1, X2, Y2: Double;

  function Down(Y: Double): Double;
  begin
    Result := Y;
    if Turned then Result := Sheet.Height * Unit_ - Y;
  end;

  function Pair(X, Y: Double): string;
  begin
    Result := Number(RoundTo(X, -3)) + ' ' + Number(RoundTo(Down(Y), -3));
  end;

begin
  Parts := TStringList.Create;
  try
    Parts.LineBreak := #10;
    LastX := NaN;
    LastY := NaN;
    for I := 0 to High(Plot.Lines) do
      if Plot.Lines[I].Kind = Kind then
      begin
        X1 := (Plot.Lines[I].X1 + Sheet.Left) / Sheet.Scale * Unit_;
        Y1 := (Plot.Lines[I].Y1 + Sheet.Bottom) / Sheet.Scale * Unit_;
        X2 := (Plot.Lines[I].X2 + Sheet.Left) / Sheet.Scale * Unit_;
        Y2 := (Plot.Lines[I].Y2 + Sheet.Bottom) / Sheet.Scale * Unit_;
        if IsNan(LastX) or (Abs(X1 - LastX) > 1e-4) or (Abs(Y1 - LastY) > 1e-4) then
          Parts.Add(Format(MoveSign, [Pair(X1, Y1)]));
        Parts.Add(Format(LineSign, [Pair(X2, Y2)]));
        LastX := X2;
        LastY := Y2;
      end;
    Result := Parts.Text;
  finally
    Parts.Free;
  end;
end;

procedure SavePdf(const Plot: TPlot; const FileName: string; const Page: TPageOptions);
var
  Sheet: TSheet;
  Body: TStringList;
  Kind: TPlotKind;
  Text, Lines, Packed_: string;
  I: Integer;
  Places: array[1..5] of Integer;

  function Pair(X, Y: Double): string;
  begin
    Result := Number(RoundTo((X + Sheet.Left) / Sheet.Scale * PointsPerMm, -3)) + ' ' +
      Number(RoundTo((Y + Sheet.Bottom) / Sheet.Scale * PointsPerMm, -3));
  end;

  { The letters as outlines, so that every program shows the same ones }
  procedure AddText(const T: TPlotText);
  var
    Line: TLetterLine;
    Step, Size, Across, Up: Double;
    I, J: Integer;
    Plain: string;
  begin
    SinCos(DegToRad(T.Turn), Up, Across);
    if (Sheet.Capital > 0) and FindOutlines(T.Text, NoteFont, Line, Step) then
    begin
      Size := T.Height / Sheet.Capital;
      for I := 0 to High(Line.Loops) do
      begin
        for J := 0 to High(Line.Loops[I]) do
          Body.Add(Pair(T.X + (Line.Loops[I][J].X * Across - Line.Loops[I][J].Y * Up) * Size,
            T.Y + (Line.Loops[I][J].X * Up + Line.Loops[I][J].Y * Across) * Size) + Copy(' m l', 1 + Ord(J > 0) * 2, 2));
        Body.Add('h');
      end;
      Body.Add('f');
      Exit;
    end;
    { Without fonts only letters that every program has itself }
    Plain := '';
    for I := 1 to Length(T.Text) do
      if T.Text[I] in [' '..'~'] then
      begin
        if T.Text[I] in ['(', ')', '\'] then Plain := Plain + '\';
        Plain := Plain + T.Text[I];
      end;
    Body.Add('BT /F1 ' + Number(T.Height / 0.718 / Sheet.Scale * PointsPerMm) + ' Tf ' +
      Number(Across) + ' ' + Number(Up) + ' ' + Number(-Up) + ' ' + Number(Across) + ' ' +
      Pair(T.X, T.Y) + ' Tm (' + Plain + ') Tj ET');
  end;

  function Pack(const S: string): string;
  var
    Target: TStringStream;
    Packer: TCompressionStream;
  begin
    Target := TStringStream.Create('');
    try
      Packer := TCompressionStream.Create(clDefault, Target);
      try
        Packer.WriteBuffer(S[1], Length(S));
      finally
        Packer.Free;
      end;
      Result := Target.DataString;
    finally
      Target.Free;
    end;
  end;

  { Red, green or blue as PDF writes it }
  function Part(Color: LongWord; Index: Integer): string;
  begin
    Result := Number(RoundTo((Color shr (Index * 8) and $FF) / 255, -3));
  end;

  procedure AddObject(Index: Integer; const S: string);
  begin
    Places[Index] := Length(Text);
    Text := Text + Format('%d 0 obj'#10, [Index]) + S + #10'endobj'#10;
  end;

begin
  Sheet := FindSheet(Plot, Page);
  Body := TStringList.Create;
  try
    Body.LineBreak := #10;
    if Plot.Fill <> nil then
    begin
      for I := 0 to High(Plot.FillColors) do
      begin
        if (I = 0) or (Plot.FillColors[I] <> Plot.FillColors[I - 1]) then
        begin
          if I > 0 then Body.Add('f');
          Body.Add(Part(Plot.FillColors[I], 0) + ' ' + Part(Plot.FillColors[I], 1) + ' ' +
            Part(Plot.FillColors[I], 2) + ' rg');
        end;
        Body.Add(Pair(Plot.Fill[I * 3].X, Plot.Fill[I * 3].Y) + ' m ' +
          Pair(Plot.Fill[I * 3 + 1].X, Plot.Fill[I * 3 + 1].Y) + ' l ' +
          Pair(Plot.Fill[I * 3 + 2].X, Plot.Fill[I * 3 + 2].Y) + ' l h');
      end;
      Body.Add('f');
    end;
    Body.Add('0 g 0 G 1 J 1 j');
    for Kind := Low(TPlotKind) to High(TPlotKind) do
    begin
      Lines := LineText(Plot, Sheet, Kind, PointsPerMm, False, '%s m', '%s l');
      if Lines = '' then Continue;
      Body.Add(Number(PlotWidths[Kind] * PointsPerMm) + ' w');
      Body.Add(Lines + 'S');
    end;
    for I := 0 to High(Plot.Texts) do
      AddText(Plot.Texts[I]);
    Packed_ := Pack(Body.Text);
  finally
    Body.Free;
  end;
  Text := '%PDF-1.4'#10'%'#$C3#$A4#$C3#$B6#10;
  AddObject(1, '<</Type/Catalog/Pages 2 0 R>>');
  AddObject(2, '<</Type/Pages/Kids[3 0 R]/Count 1>>');
  AddObject(3, Format('<</Type/Page/Parent 2 0 R/MediaBox[0 0 %s %s]/Contents 4 0 R' +
    '/Resources<</Font<</F1 5 0 R>>>>>>', [Number(RoundTo(Sheet.Width * PointsPerMm, -3)),
    Number(RoundTo(Sheet.Height * PointsPerMm, -3))]));
  AddObject(4, Format('<</Length %d/Filter/FlateDecode>>'#10'stream'#10, [Length(Packed_)]) +
    Packed_ + #10'endstream');
  AddObject(5, '<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>');
  I := Length(Text);
  Text := Text + 'xref'#10'0 6'#10'0000000000 65535 f '#10;
  Text := Text + Format('%.10d 00000 n '#10'%.10d 00000 n '#10'%.10d 00000 n '#10 +
    '%.10d 00000 n '#10'%.10d 00000 n '#10, [Places[1], Places[2], Places[3], Places[4],
    Places[5]]);
  Text := Text + Format('trailer'#10'<</Size 6/Root 1 0 R>>'#10'startxref'#10'%d'#10'%%%%EOF'#10,
    [I]);
  SaveText(FileName, Text);
end;

procedure SaveSvg(const Plot: TPlot; const FileName: string; const Page: TPageOptions);
var
  Sheet: TSheet;
  Text, Lines: TStringList;
  Kind: TPlotKind;
  Path: string;
  I: Integer;

  function Pair(X, Y: Double): string;
  begin
    Result := Number(RoundTo((X + Sheet.Left) / Sheet.Scale, -3)) + ' ' +
      Number(RoundTo(Sheet.Height - (Y + Sheet.Bottom) / Sheet.Scale, -3));
  end;

  procedure PutFill(Color: LongWord);
  begin
    Text.Add(Format('<path class="FILL" fill="#%.2x%.2x%.2x" d="', [Color and $FF,
      Color shr 8 and $FF, Color shr 16 and $FF]) + Lines.Text + '"/>');
    Lines.Clear;
  end;

begin
  Sheet := FindSheet(Plot, Page);
  Text := TStringList.Create;
  Lines := TStringList.Create;
  try
    Text.LineBreak := #10;
    Text.Add(Format('<svg xmlns="http://www.w3.org/2000/svg" width="%smm" height="%smm" ' +
      'viewBox="0 0 %0:s %1:s">', [Number(RoundTo(Sheet.Width, -3)),
      Number(RoundTo(Sheet.Height, -3))]));
    if Plot.Fill <> nil then
    begin
      Lines.LineBreak := #10;
      for I := 0 to High(Plot.FillColors) do
      begin
        if (I > 0) and (Plot.FillColors[I] <> Plot.FillColors[I - 1]) then
          PutFill(Plot.FillColors[I - 1]);
        Lines.Add('M' + Pair(Plot.Fill[I * 3].X, Plot.Fill[I * 3].Y) + 'L' +
          Pair(Plot.Fill[I * 3 + 1].X, Plot.Fill[I * 3 + 1].Y) + 'L' +
          Pair(Plot.Fill[I * 3 + 2].X, Plot.Fill[I * 3 + 2].Y) + 'Z');
      end;
      PutFill(Plot.FillColors[High(Plot.FillColors)]);
    end;
    for Kind := Low(TPlotKind) to High(TPlotKind) do
    begin
      Path := LineText(Plot, Sheet, Kind, 1, True, 'M%s', 'L%s');
      if Path <> '' then
        Text.Add(Format('<path id="%s" fill="none" stroke="#000" stroke-width="%s" ' +
          'stroke-linecap="round" stroke-linejoin="round" d="', [LayerNames[Kind],
          Number(PlotWidths[Kind])]) + Path + '"/>');
    end;
    for I := 0 to High(Plot.Texts) do
      Text.Add(Format('<text transform="translate(%s)%s" font-family="Arial, Helvetica, ' +
        'sans-serif" font-size="%s">%s</text>', [Pair(Plot.Texts[I].X, Plot.Texts[I].Y),
        IfThen(Plot.Texts[I].Turn <> 0, ' rotate(' + Number(-Plot.Texts[I].Turn) + ')'),
        Number(Plot.Texts[I].Height / 0.716 / Sheet.Scale),
        StringReplace(StringReplace(Plot.Texts[I].Text, '&', '&amp;', [rfReplaceAll]), '<',
        '&lt;', [rfReplaceAll])]));
    Text.Add('</svg>');
    SaveText(FileName, Text.Text);
  finally
    Lines.Free;
    Text.Free;
  end;
end;

{ Letters that are not in the old alphabet are written as numbers there. }
function DxfText(const S: string): string;
var
  I: Integer;
  Wide: UnicodeString;
begin
  Result := '';
  Wide := UTF8Decode(S);
  for I := 1 to Length(Wide) do
    if (Wide[I] >= ' ') and (Wide[I] < #127) then
      Result := Result + AnsiChar(Ord(Wide[I]))
    else
      Result := Result + '\U+' + IntToHex(Ord(Wide[I]), 4);
end;

procedure SaveDxf(const Plot: TPlot; const FileName: string);
const
  { Black or white, and gray for hatches and dimensions }
  Colors: array[TPlotKind] of Integer = (7, 7, 1, 8, 8);
var
  Text: TStringList;
  Kind: TPlotKind;
  I, J: Integer;

  procedure Pair(Code: Integer; const Value: string);
  begin
    Text.Add(IntToStr(Code));
    Text.Add(Value);
  end;

  procedure AddPoint(Code: Integer; X, Y: Double);
  begin
    Pair(Code, Number(X));
    Pair(Code + 10, Number(Y));
    Pair(Code + 20, '0');
  end;

  procedure AddLayer(const Name: string; Color: Integer);
  begin
    Pair(0, 'LAYER');
    Pair(2, Name);
    Pair(70, '0');
    Pair(62, IntToStr(Color));
    Pair(6, 'CONTINUOUS');
  end;

begin
  Text := TStringList.Create;
  try
    Text.LineBreak := #10;
    Pair(0, 'SECTION');
    Pair(2, 'HEADER');
    Pair(9, '$ACADVER');
    Pair(1, 'AC1009');
    Pair(9, '$INSUNITS');
    Pair(70, '4');
    Pair(9, '$EXTMIN');
    AddPoint(10, Plot.Left, Plot.Bottom);
    Pair(9, '$EXTMAX');
    AddPoint(10, Plot.Right, Plot.Top);
    Pair(0, 'ENDSEC');
    Pair(0, 'SECTION');
    Pair(2, 'TABLES');
    Pair(0, 'TABLE');
    Pair(2, 'LAYER');
    Pair(70, '6');
    for Kind := Low(TPlotKind) to High(TPlotKind) do
      AddLayer(LayerNames[Kind], Colors[Kind]);
    AddLayer('FILL', 9);
    Pair(0, 'ENDTAB');
    Pair(0, 'ENDSEC');
    Pair(0, 'SECTION');
    Pair(2, 'ENTITIES');
    for I := 0 to Length(Plot.Fill) div 3 - 1 do
    begin
      Pair(0, 'SOLID');
      Pair(8, 'FILL');
      for J := 0 to 3 do
        AddPoint(10 + J, Plot.Fill[I * 3 + Min(J, 2)].X, Plot.Fill[I * 3 + Min(J, 2)].Y);
    end;
    for I := 0 to High(Plot.Lines) do
    begin
      Pair(0, 'LINE');
      Pair(8, LayerNames[Plot.Lines[I].Kind]);
      AddPoint(10, Plot.Lines[I].X1, Plot.Lines[I].Y1);
      AddPoint(11, Plot.Lines[I].X2, Plot.Lines[I].Y2);
    end;
    for I := 0 to High(Plot.Texts) do
    begin
      Pair(0, 'TEXT');
      Pair(8, LayerNames[pkNote]);
      AddPoint(10, Plot.Texts[I].X, Plot.Texts[I].Y);
      Pair(40, Number(Plot.Texts[I].Height));
      if Plot.Texts[I].Turn <> 0 then Pair(50, Number(Plot.Texts[I].Turn));
      Pair(1, DxfText(Plot.Texts[I].Text));
    end;
    Pair(0, 'ENDSEC');
    Pair(0, 'EOF');
    SaveText(FileName, Text.Text);
  finally
    Text.Free;
  end;
end;

procedure SavePlot(const Plot: TPlot; const FileName: string; const Page: TPageOptions);
var
  Kind: string;
begin
  Kind := LowerCase(ExtractFileExt(FileName));
  if Kind = '.pdf' then
    SavePdf(Plot, FileName, Page)
  else if Kind = '.svg' then
    SaveSvg(Plot, FileName, Page)
  else if Kind = '.dxf' then
    SaveDxf(Plot, FileName)
  else
    raise ESketchError.Create('PDF, SVG, DXF 파일로만 내보낼 수 있습니다.');
end;

initialization
  Dots := DefaultFormatSettings;
  Dots.DecimalSeparator := '.';
  Dots.ThousandSeparator := #0;
end.
