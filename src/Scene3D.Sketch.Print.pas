{ Prints what a TSketchModeler shows: as a picture, or as lines like SavePlot. Without
  perspective it has a scale, and what is larger than the paper goes on several sheets. }
unit Scene3D.Sketch.Print;

{$mode delphi}{$H+}

interface

uses
  Types, SysUtils, Classes, Math, Vcl.Backend, Vcl.Graphics, Vcl.Printers, Scene3D.Geometry,
  Scene3D.Sketch.Model, Scene3D.Sketch.Plot, Scene3D.Sketch.PlotFiles, Scene3D.Sketch.NoteShow,
  Scene3D.Sketch.Modeler;

type
  TPrintContents = (pcPicture, pcLines);

  { The paper and how it lies are those of Printer, see TPrinterSetupDialog. Prepare looks at
    the model, the camera and the paper. After it the program can show the sheets with DrawPage
    before it calls Print. }
  TSketchPrinter = class(TComponent)
  private
    FModeler: TSketchModeler;
    FContents: TPrintContents;
    FScale, FUsedScale, FFittingScale: Double;
    FTitle: string;
    FShowDialog: Boolean;
    FColumns, FRows: Integer;
    FPageWidth, FPageHeight: Double;
    { The upper left corner of the first sheet and the size of a sheet, in the units of the
      plot or, for a picture, of the view }
    FLeft, FTop, FUnitsPerMm: Double;
    FPlot: TPlot;
    FPicture: TBitmap;
    FViewWidth, FViewHeight: Integer;
    procedure SetModeler(Value: TSketchModeler);
    procedure TakePicture(Longest: Integer);
    procedure PutSheets(Left, Bottom, Right, Top: Double);
    procedure DrawLines(Context: TGraphicsContext; const R: TRect; X0, Y0, Size: Double);
    procedure DrawPicture(Canvas: TCanvas; const R: TRect; X0, Y0, Size: Double);
    function GetPageCount: Integer;
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Raises ESketchError when there is nothing to be printed }
    procedure Prepare;
    { Draws one of the sheets, which count from 0. R is for the part of the paper that can be
      printed, PageWidth x PageHeight millimeters. }
    procedure DrawPage(Canvas: TCanvas; Page: Integer; const R: TRect);
    { Prepares and prints. False when the user cancels. }
    function Print: Boolean;
    { A view with perspective has no scale. }
    function HasScale: Boolean;
    { These are known after Prepare. The sheets go to the right first. }
    property Columns: Integer read FColumns;
    property Rows: Integer read FRows;
    property PageCount: Integer read GetPageCount;
    property PageWidth: Double read FPageWidth;
    property PageHeight: Double read FPageHeight;
    { Zero without a scale }
    property UsedScale: Double read FUsedScale;
    { The one with which everything is as large as a single sheet }
    property FittingScale: Double read FFittingScale;
  published
    property Modeler: TSketchModeler read FModeler write SetModeler;
    property Contents: TPrintContents read FContents write FContents default pcPicture;
    { 100 makes a meter a centimeter long. Zero fills one sheet. }
    property Scale: Double read FScale write FScale;
    { The name of the document }
    property Title: string read FTitle write FTitle;
    { The user sees the sheets in the dialog of the system first, and can save them as PDF. }
    property ShowDialog: Boolean read FShowDialog write FShowDialog default True;
  end;

const
  { More are a mistake in the scale. }
  MostPages = 200;

implementation

const
  MmPerInch = 25.4;
  { Room for half of a thick line, in millimeters }
  LineRoom = 1;
  { The longer side of a picture, on the screen and on paper }
  ShownSide = 1600;
  PrintedSide = 6000;
  { Of the size of the font }
  CapitalPart = 0.716;

constructor TSketchPrinter.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FShowDialog := True;
  FPicture := TBitmap.Create;
end;

destructor TSketchPrinter.Destroy;
begin
  FPicture.Free;
  inherited Destroy;
end;

procedure TSketchPrinter.SetModeler(Value: TSketchModeler);
begin
  if Value = FModeler then Exit;
  FModeler := Value;
  if Value <> nil then Value.FreeNotification(Self);
end;

procedure TSketchPrinter.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FModeler) then FModeler := nil;
end;

function TSketchPrinter.GetPageCount: Integer;
begin
  Result := FColumns * FRows;
end;

function TSketchPrinter.HasScale: Boolean;
begin
  Result := (FModeler <> nil) and (FModeler.Camera.Projection = pkParallel);
end;

procedure TSketchPrinter.TakePicture(Longest: Integer);
var
  Part: Double;
begin
  Part := Longest / Max(FViewWidth, FViewHeight);
  if not FModeler.Editor.TakePicture(FPicture, Max(1, Round(FViewWidth * Part)),
    Max(1, Round(FViewHeight * Part))) then
    raise ESketchError.Create('화면의 그림을 만들 수 없습니다.');
end;

{ What is printed is in the middle of all sheets together. }
procedure TSketchPrinter.PutSheets(Left, Bottom, Right, Top: Double);

  function Sheets(Size, Page: Double): Integer;
  begin
    { A hundredth of a millimeter is no reason for another one. }
    Result := Max(1, Ceil(Min((Size / FUnitsPerMm - 0.01) / Page, 1e6)));
  end;

begin
  FColumns := Sheets(Right - Left, FPageWidth);
  FRows := Sheets(Top - Bottom, FPageHeight);
  FLeft := (Left + Right - FColumns * FPageWidth * FUnitsPerMm) / 2;
  FTop := (Bottom + Top + FRows * FPageHeight * FUnitsPerMm) / 2;
end;

procedure TSketchPrinter.Prepare;
var
  Page: TPageOptions;
  Wanted, Unit_: Double;
begin
  if FModeler = nil then raise ESketchError.Create('인쇄할 모델이 없습니다.');
  FModeler.Editor.Cancel;
  FViewWidth := Max(1, FModeler.ClientWidth);
  FViewHeight := Max(1, FModeler.ClientHeight);
  FModeler.Camera.SetViewSize(FViewWidth, FViewHeight);
  FPageWidth := Printer.PageWidth / Printer.PixelsPerInch * MmPerInch;
  FPageHeight := Printer.PageHeight / Printer.PixelsPerInch * MmPerInch;
  Wanted := 0;
  if HasScale then Wanted := Max(FScale, 0);
  FPlot := Default(TPlot);
  if FContents = pcLines then
  begin
    Page.Width := FPageWidth;
    Page.Height := FPageHeight;
    Page.Margin := LineRoom;
    Page.Scale := 0;
    FPlot := PlotForPage(FModeler.Model, FModeler.Camera, Page);
    if not HasScale then Page.Scale := Scene3D.Sketch.PlotFiles.FittingScale(FPlot, Page);
    FFittingScale := Page.Scale;
    if Wanted > 0 then
    begin
      Page.Scale := Wanted;
      FPlot := PlotForPage(FModeler.Model, FModeler.Camera, Page);
    end;
    FUnitsPerMm := Page.Scale;
    Unit_ := LineRoom * FUnitsPerMm;
    PutSheets(FPlot.Left - Unit_, FPlot.Bottom - Unit_, FPlot.Right + Unit_, FPlot.Top + Unit_);
  end
  else
  begin
    Unit_ := 1;
    if HasScale then Unit_ := FModeler.Camera.UnitsPerPixel(FModeler.Camera.Target);
    FFittingScale := Max(FViewWidth / FPageWidth, FViewHeight / FPageHeight) * Unit_;
    FUnitsPerMm := IfThen(Wanted > 0, Wanted, FFittingScale) / Unit_;
    PutSheets(0, -FViewHeight, FViewWidth, 0);
    TakePicture(ShownSide);
  end;
  FUsedScale := 0;
  if HasScale then
    FUsedScale := IfThen(Wanted > 0, Wanted, FFittingScale)
  else
    FFittingScale := 0;
end;

{ X0 and Y0 are the upper left corner of the sheet, and Size is how many pixels a unit has. }
procedure TSketchPrinter.DrawLines(Context: TGraphicsContext; const R: TRect; X0, Y0,
  Size: Double);
var
  Steps: TPathSteps;
  Count: Integer;
  Stroke: TStrokeSpec;
  Brush: TBrushSpec;
  Font: TFontSpec;
  Kind: TPlotKind;
  I, J: Integer;
  X1, Y1, X2, Y2, LastX, LastY, Room, PerMm: Double;

  procedure Add(const X, Y: Double; IsFirst: Boolean);
  begin
    if Count = Length(Steps) then SetLength(Steps, Count * 2 + 64);
    if IsFirst then
      Steps[Count].Kind := psMove
    else
      Steps[Count].Kind := psLine;
    Steps[Count].X := X;
    Steps[Count].Y := Y;
    Inc(Count);
  end;

  { Of three points, or a line twice }
  function IsAway(const AX, AY, BX, BY, CX, CY: Double): Boolean;
  begin
    Result := (Max(AX, Max(BX, CX)) < R.Left - Room) or
      (Min(AX, Min(BX, CX)) > R.Right + Room) or
      (Max(AY, Max(BY, CY)) < R.Top - Room) or (Min(AY, Min(BY, CY)) > R.Bottom + Room);
  end;

  function OutX(X: Double): Double;
  begin
    Result := R.Left + (X - X0) * Size;
  end;

  function OutY(Y: Double): Double;
  begin
    Result := R.Top + (Y0 - Y) * Size;
  end;

begin
  PerMm := Size * FUnitsPerMm;
  Room := PerMm;
  Stroke := Default(TStrokeSpec);
  Brush.Clear := False;
  Count := 0;
  { All with the same color are one shape, without gaps between the triangles. }
  for I := 0 to High(FPlot.FillColors) do
  begin
    if (I > 0) and (FPlot.FillColors[I] <> FPlot.FillColors[I - 1]) then
    begin
      if Count > 0 then Context.DrawSteps(Copy(Steps, 0, Count), Stroke, Brush);
      Count := 0;
    end;
    Brush.Color := TColor(FPlot.FillColors[I]);
    J := I * 3;
    if IsAway(OutX(FPlot.Fill[J].X), OutY(FPlot.Fill[J].Y), OutX(FPlot.Fill[J + 1].X),
      OutY(FPlot.Fill[J + 1].Y), OutX(FPlot.Fill[J + 2].X), OutY(FPlot.Fill[J + 2].Y)) then
      Continue;
    for J := I * 3 to I * 3 + 2 do
      Add(OutX(FPlot.Fill[J].X), OutY(FPlot.Fill[J].Y), J = I * 3);
    Add(OutX(FPlot.Fill[I * 3].X), OutY(FPlot.Fill[I * 3].Y), False);
  end;
  if Count > 0 then Context.DrawSteps(Copy(Steps, 0, Count), Stroke, Brush);
  Brush.Clear := True;
  Stroke.Color := clBlack;
  for Kind := Low(TPlotKind) to High(TPlotKind) do
  begin
    Count := 0;
    LastX := NaN;
    LastY := NaN;
    for I := 0 to High(FPlot.Lines) do
      if FPlot.Lines[I].Kind = Kind then
      begin
        X1 := OutX(FPlot.Lines[I].X1);
        Y1 := OutY(FPlot.Lines[I].Y1);
        X2 := OutX(FPlot.Lines[I].X2);
        Y2 := OutY(FPlot.Lines[I].Y2);
        if IsAway(X1, Y1, X2, Y2, X2, Y2) then Continue;
        if IsNan(LastX) or (Abs(X1 - LastX) > 1e-3) or (Abs(Y1 - LastY) > 1e-3) then
          Add(X1, Y1, True);
        Add(X2, Y2, False);
        LastX := X2;
        LastY := Y2;
      end;
    { On the screen thinner lines would hardly be seen. }
    Stroke.Width := Max(PlotWidths[Kind] * PerMm, 0.5);
    if Count > 0 then Context.DrawSteps(Copy(Steps, 0, Count), Stroke, Brush);
  end;
  Font.Name := NoteFontName;
  Font.Height := -12;
  Font.Color := clBlack;
  Font.Style := [];
  for I := 0 to High(FPlot.Texts) do
    with FPlot.Texts[I] do
      if not IsAway(OutX(X), OutY(Y), OutX(X + Width), OutY(Y + Height), OutX(X), OutY(Y)) then
        Context.DrawTextAt(OutX(X), OutY(Y), Text, Font, Height * Size / CapitalPart);
end;

{ Only the pixels that are on the sheet, so that every sheet has its own part }
procedure TSketchPrinter.DrawPicture(Canvas: TCanvas; const R: TRect; X0, Y0, Size: Double);
var
  Source, Dest: TRect;
  PartX, PartY: Double;
begin
  { Pixels of the picture to a unit }
  PartX := FPicture.Width / FViewWidth;
  PartY := FPicture.Height / FViewHeight;
  Source.Left := Max(0, Floor(X0 * PartX));
  Source.Top := Max(0, Floor(-Y0 * PartY));
  Source.Right := Min(FPicture.Width, Ceil((X0 + (R.Right - R.Left) / Size) * PartX));
  Source.Bottom := Min(FPicture.Height, Ceil((-Y0 + (R.Bottom - R.Top) / Size) * PartY));
  if (Source.Left >= Source.Right) or (Source.Top >= Source.Bottom) then Exit;
  Dest.Left := R.Left + Round((Source.Left / PartX - X0) * Size);
  Dest.Top := R.Top + Round((Source.Top / PartY + Y0) * Size);
  Dest.Right := R.Left + Round((Source.Right / PartX - X0) * Size);
  Dest.Bottom := R.Top + Round((Source.Bottom / PartY + Y0) * Size);
  Canvas.CopyRect(Dest, FPicture.Canvas, Source);
end;

procedure TSketchPrinter.DrawPage(Canvas: TCanvas; Page: Integer; const R: TRect);
var
  X0, Y0, Size: Double;
begin
  if (Page < 0) or (Page >= PageCount) or (R.Right <= R.Left) then Exit;
  X0 := FLeft + Page mod FColumns * FPageWidth * FUnitsPerMm;
  Y0 := FTop - Page div FColumns * FPageHeight * FUnitsPerMm;
  Size := (R.Right - R.Left) / (FPageWidth * FUnitsPerMm);
  Canvas.Context.SaveState;
  try
    Canvas.Context.ClipRect(R);
    if FContents = pcLines then
      DrawLines(Canvas.Context, R, X0, Y0, Size)
    else
      DrawPicture(Canvas, R, X0, Y0, Size);
  finally
    Canvas.Context.RestoreState;
  end;
end;

function TSketchPrinter.Print: Boolean;
var
  I: Integer;
begin
  Prepare;
  if PageCount > MostPages then
    raise ESketchError.CreateFmt('종이가 %d장이나 필요합니다. 축척을 바꿔 주세요.', [PageCount]);
  if FContents = pcPicture then TakePicture(PrintedSide);
  Printer.Title := FTitle;
  Printer.ShowDialog := FShowDialog;
  Printer.BeginDoc;
  try
    for I := 0 to PageCount - 1 do
    begin
      if I > 0 then Printer.NewPage;
      DrawPage(Printer.Canvas, I, Rect(0, 0, Printer.PageWidth, Printer.PageHeight));
    end;
  except
    Printer.Abort;
    raise;
  end;
  Printer.EndDoc;
  Result := Printer.Printed;
end;

end.
