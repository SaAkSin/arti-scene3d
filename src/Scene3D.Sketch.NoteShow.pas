{ Draws guides and dimensions, and finds the one at a place in the picture. Texts and arrows
  have the same size however far away they are, so all of it is made anew for each picture. }
unit Scene3D.Sketch.NoteShow;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Math, Vcl.Graphics, Scene3D.Geometry, Scene3D.Painter, Scene3D.Sketch.Model,
  Scene3D.Sketch.Notes, Scene3D.Sketch.Section, Scene3D.Sketch.Snap, Scene3D.Sketch.Units;

const
  { How high a capital letter of a dimension is, in pixels }
  NoteCapHeight = 8.5;
  NoteFontName = 'Arial';

type
  TNoteLine = record
    A, B: TVector3;
    { In pixels }
    Width: Double;
  end;

  { The filled tip of a line }
  TNoteArrow = array[0..2] of TVector3;

  { One line of a text, and where it begins }
  TNoteText = record
    Text: string;
    Place: TVector3;
  end;

  { How a dimension looks from where the camera is }
  TSizeLook = record
    Lines: array of TNoteLine;
    Arrows: array of TNoteArrow;
    { Without a text it is behind the camera. Only labels have more than one line. }
    Texts: array of TNoteText;
    { As long as a capital letter is high }
    Across, Up: TVector3;
    { Around all lines, in the picture }
    Left, Top, Right, Bottom: Double;
  end;

  { The texts with one font }
  TNoteSheet = record
    Texts: TSceneText;
    { Those that are at a place of the picture }
    Front: TSceneText;
  end;

  TNoteShow = class
  private
    FLines: TSceneLines;
    FArrows: TSceneMesh;
    { The usual font is the first one. }
    FSheets: array of TNoteSheet;
    function SheetOf(const Font: TNoteFont): TNoteSheet;
    procedure AddGuide(Camera: TCamera3D; const Guide: TSketchGuide; const Cuts: TCutPlanes;
      Color: TColor);
    procedure AddSize(Camera: TCamera3D; const Size: TSketchSize; const Units: TSketchUnits;
      Color: TColor);
  public
    constructor Create;
    destructor Destroy; override;
    { Lines and text of a dimension, for something else than a painter }
    function LayOut(Camera: TCamera3D; const Size: TSketchSize;
      const Units: TSketchUnits): TSizeLook;
    { How long a text gets, when a capital letter is 1 high }
    function TextWidth(const Text: string): Double;
    { New is a dimension or label that is just being made, or nil. }
    procedure Draw(Painter: TScenePainter; const Notes: TShownNotes; New: PSketchSize);
    { The guide or dimension of what is worked on that is at a place in the picture. The one
      that there is none of is -1. OnlyTexts is for dimensions whose text is there. }
    function Find(Model: TSketchModel; Camera: TCamera3D; X, Y: Double; Through,
      OnlyTexts: Boolean; out Guide, Size: Integer): Boolean;
    { As PlaceInFrame does it for parts }
    function SizeInFrame(Camera: TCamera3D; const Size: TSketchSize;
      const Units: TSketchUnits; const Frame: TPickFrame): Integer;
  end;

implementation

const
  PaleColor = TColor($00A8A4A0);
  PickedColor = TColor($00E07818);
  { How large the letters of a font are that is 12 points high, and the capital ones among
    them }
  UsualPoints = 12;
  CapitalPart = 0.72;
  { In pixels: how long the arrows of dimensions and labels are. Half of the width is a third
    of that. }
  ArrowSize = 9;
  LabelArrow = 6;
  { Half of the width and height of a slash, how far the line goes on behind it, and half of
    a dot }
  SlashSize = 3.5;
  SlashRoom = 4;
  DotSize = 2.5;
  LineWidth = 1.1;
  { How far the lines are from the text, stay away from what is measured and go on after the
    line with the arrows }
  TextGap = 5;
  { Between the line and a text that lies beside it }
  AlongGap = 6;
  { How far a slanting line stays above or below the text }
  TextRim = 3;
  StartGap = 4;
  AfterLine = 5;
  { A line that is shorter has no arrows. }
  ShortLine = 18;
  { From one line of a label to the next, and how long its line goes level at the text }
  UsualStep = 14.5;
  LabelTail = 7;

constructor TNoteShow.Create;
begin
  inherited Create;
  FLines := TSceneLines.Create;
  FArrows := TSceneMesh.Create;
  SheetOf(Default(TNoteFont));
end;

destructor TNoteShow.Destroy;
var
  I: Integer;
begin
  FLines.Free;
  FArrows.Free;
  for I := 0 to High(FSheets) do
  begin
    FSheets[I].Texts.Free;
    FSheets[I].Front.Free;
  end;
  inherited Destroy;
end;

function TNoteShow.SheetOf(const Font: TNoteFont): TNoteSheet;
var
  I: Integer;
  Name: string;
  Style: TFontStyles;

  function NewText: TSceneText;
  begin
    Result := TSceneText.Create;
    Result.FontName := Name;
    Result.FontStyle := Style;
  end;

begin
  Name := Font.Name;
  if Name = '' then Name := NoteFontName;
  Style := [];
  if Font.Bold then Include(Style, fsBold);
  if Font.Italic then Include(Style, fsItalic);
  for I := 0 to High(FSheets) do
    if (FSheets[I].Texts.FontName = Name) and (FSheets[I].Texts.FontStyle = Style) then
      Exit(FSheets[I]);
  Result.Texts := NewText;
  Result.Front := NewText;
  SetLength(FSheets, Length(FSheets) + 1);
  FSheets[High(FSheets)] := Result;
end;

function TNoteShow.TextWidth(const Text: string): Double;
begin
  Result := FSheets[0].Texts.TextWidth(Text);
end;

{ In the middle of all that the camera sees, so that nothing cuts it off }
function FixedSpot(Camera: TCamera3D; X, Y: Double): TVector3;
var
  Ray: TRay3;
begin
  Ray := Camera.RayAt(X, Y);
  Result := PointOnRay(Ray, ((Camera.NearDepth + Camera.FarDepth) / 2 -
    Camera.DepthOf(Ray.Origin)) / Dot3(Ray.Direction, Camera.Forward));
end;

function TNoteShow.LayOut(Camera: TCamera3D; const Size: TSketchSize;
  const Units: TSketchUnits): TSizeLook;
var
  Look: TSizeLook;
  Texts: TSceneText;
  { For the font of this one }
  CapHeight, LineStep: Double;

  procedure Add(const A, B: TVector3; Width: Double = LineWidth);
  begin
    SetLength(Look.Lines, Length(Look.Lines) + 1);
    Look.Lines[High(Look.Lines)].A := A;
    Look.Lines[High(Look.Lines)].B := B;
    Look.Lines[High(Look.Lines)].Width := Width;
  end;

  { From what is measured to a little behind the line, or to the line when its ends have
    slashes }
  procedure AddSide(const Start, Stop: TVector3);
  var
    Way: TVector3;
    Long, Pixel: Double;
  begin
    Way := Sub3(Stop, Start);
    Long := Length3(Way);
    Pixel := Camera.UnitsPerPixel(Stop);
    if Long <= Pixel * StartGap then Exit;
    Way := Scale3(Way, 1 / Long);
    Add(Add3(Start, Scale3(Way, Pixel * StartGap)), Add3(Stop, Scale3(Way,
      Pixel * IfThen(Size.Ends = seSlash, 0, AfterLine))));
  end;

  { What the line ends with. Way goes from the tip into the line, and Aside across. Both have
    the length 1. }
  procedure AddEnd(const Tip, Way, Aside: TVector3);
  var
    Pixel, Long, X, Y, WayX, WayY, AsideX, AsideY: Double;
    IsFalling: Boolean;

    function Spot(Along, Across: Double): TVector3;
    begin
      Result := Add3(Tip, Add3(Scale3(Way, Along * Pixel), Scale3(Aside, Across * Pixel)));
    end;

  begin
    Pixel := Camera.UnitsPerPixel(Tip);
    case Size.Ends of
      seArrow, seOpenArrow:
        begin
          Long := IfThen(Size.Kind = zkLabel, LabelArrow, ArrowSize);
          if Size.Ends = seOpenArrow then
          begin
            Add(Tip, Spot(Long, Long / 3));
            Add(Tip, Spot(Long, -Long / 3));
            Exit;
          end;
          SetLength(Look.Arrows, Length(Look.Arrows) + 1);
          Look.Arrows[High(Look.Arrows)][0] := Tip;
          Look.Arrows[High(Look.Arrows)][1] := Spot(Long, Long / 3);
          Look.Arrows[High(Look.Arrows)][2] := Spot(Long, -Long / 3);
        end;
      seSlash:
        begin
          Add(Spot(-SlashRoom, 0), Tip);
          { It rises to the right for someone who reads along the line, from the left or from
            below. So it leans the same way at both ends. }
          IsFalling := Camera.Project(Tip, X, Y) and Camera.Project(Spot(1, 0), WayX, WayY) and
            Camera.Project(Spot(0, 1), AsideX, AsideY) and
            ((WayX - X) * (AsideY - Y) > (WayY - Y) * (AsideX - X));
          if IsFalling then
            Add(Spot(SlashSize, -SlashSize), Spot(-SlashSize, SlashSize), 2)
          else
            Add(Spot(-SlashSize, -SlashSize), Spot(SlashSize, SlashSize), 2);
        end;
      seDot:
        begin
          Add(Spot(-DotSize, 0), Spot(DotSize, 0), DotSize);
          Add(Spot(-DotSize / 2, 0), Spot(DotSize / 2, 0), DotSize * 2);
        end;
    end;
  end;

  { The lines of a text in the picture, of which the first one begins at X. Y is in the
    middle of its letters. }
  procedure AddTexts(const At: TVector3; Lines: TStringArray; X, Y: Double);
  var
    Middle, First: TVector3;
    Pixel, AtX, AtY, Long: Double;
    I: Integer;
  begin
    if not Camera.Project(At, AtX, AtY) then Exit;
    Long := 0;
    for I := 0 to High(Lines) do
      Long := Max(Long, Texts.TextWidth(Lines[I]) * CapHeight);
    { A little closer, so that a face through the text does not cut it }
    Pixel := Camera.UnitsPerPixel(At);
    Middle := Sub3(At, Scale3(Camera.RayAt(AtX, AtY).Direction, Min(Pixel * Long / 2,
      Camera.DepthOf(At) / 4)));
    Pixel := Camera.UnitsPerPixel(Middle);
    Look.Across := Scale3(Camera.Right, Pixel * CapHeight);
    Look.Up := Scale3(Camera.Up, Pixel * CapHeight);
    First := Add3(Middle, Add3(Scale3(Camera.Right, Pixel * (X - AtX)),
      Scale3(Camera.Up, Pixel * (AtY - Y - CapHeight / 2))));
    for I := 0 to High(Lines) do
    begin
      if Trim(Lines[I]) = '' then Continue;
      SetLength(Look.Texts, Length(Look.Texts) + 1);
      Look.Texts[High(Look.Texts)].Text := Lines[I];
      Look.Texts[High(Look.Texts)].Place := Sub3(First, Scale3(Camera.Up,
        Pixel * LineStep * I));
    end;
    Look.Left := X - 3;
    Look.Right := X + Long + 3;
    Look.Top := Y - CapHeight / 2 - 4;
    Look.Bottom := Y + CapHeight / 2 + LineStep * High(Lines) + 4;
  end;

  { A text beside the line from P to Q, on the side that Aside goes to. It reads from the left
    or from below. }
  procedure AddAlong(const P, Q, Aside: TVector3; const Text: string);
  var
    Middle, Across, Up, First: TVector3;
    Pixel, Half, X, Y, AX, AY, UX, UY, Turn: Double;
    I: Integer;
  begin
    Middle := Scale3(Add3(P, Q), 0.5);
    Pixel := Camera.UnitsPerPixel(Middle);
    Across := Normalize3(Sub3(Q, P));
    Up := Normalize3(Sub3(Aside, Scale3(Across, Dot3(Aside, Across))));
    Middle := Add3(Middle, Scale3(Up, Pixel * (AlongGap + CapHeight / 2)));
    if not (Camera.Project(Middle, X, Y) and
      Camera.Project(Add3(Middle, Scale3(Across, Pixel)), AX, AY) and
      Camera.Project(Add3(Middle, Scale3(Up, Pixel)), UX, UY)) then Exit;
    AX := AX - X;
    AY := AY - Y;
    if (AX < -0.001) or ((AX < 0.001) and (AY > 0)) then
    begin
      Across := Scale3(Across, -1);
      AX := -AX;
      AY := -AY;
    end;
    Turn := AX * (UY - Y) - AY * (UX - X);
    { Nobody can read what is seen from its edge. }
    if Abs(Turn) < 0.02 then Exit;
    if Turn > 0 then Up := Scale3(Up, -1);
    Half := Texts.TextWidth(Text) / 2;
    Look.Across := Scale3(Across, Pixel * CapHeight);
    Look.Up := Scale3(Up, Pixel * CapHeight);
    { A little closer, so that a face in the same plane does not hide it }
    First := Sub3(Middle, Scale3(Camera.RayAt(X, Y).Direction, Min(Pixel * 2,
      Camera.DepthOf(Middle) / 4)));
    First := Sub3(First, Add3(Scale3(Look.Across, Half), Scale3(Look.Up, 0.5)));
    SetLength(Look.Texts, 1);
    Look.Texts[0].Text := Text;
    Look.Texts[0].Place := First;
    Look.Left := X;
    Look.Right := X;
    Look.Top := Y;
    Look.Bottom := Y;
    for I := 0 to 3 do
      if Camera.Project(Add3(First, Add3(Scale3(Look.Across, Half * 2 * (I mod 2)),
        Scale3(Look.Up, I div 2))), AX, AY) then
      begin
        Look.Left := Min(Look.Left, AX - 3);
        Look.Right := Max(Look.Right, AX + 3);
        Look.Top := Min(Look.Top, AY - 3);
        Look.Bottom := Max(Look.Bottom, AY + 3);
      end;
  end;

  { An arrow at the point, and a line to the text that goes level at its end }
  procedure AddLabel;
  var
    Lines: TStringArray;
    Corner, Tail, Way: TVector3;
    X, Y, PX, PY, Long: Double;
    I: Integer;
  begin
    Lines := StringReplace(Size.Text, #13, '', [rfReplaceAll]).Split([#10]);
    if Size.Fixed then
    begin
      { Where SketchUp puts it for the same numbers }
      X := Size.FixedX * Camera.ViewWidth - 2;
      Y := Size.FixedY * Camera.ViewHeight - 2;
      AddTexts(FixedSpot(Camera, X, Y), Lines, X, Y);
      Exit;
    end;
    Corner := Add3(Size.B, Size.Way);
    if not Camera.Project(Corner, X, Y) then Exit;
    Long := 0;
    for I := 0 to High(Lines) do
      Long := Max(Long, Texts.TextWidth(Lines[I]) * CapHeight);
    if Length3(Size.Way) < 1e-9 then
    begin
      AddTexts(Corner, Lines, X, Y);
      Exit;
    end;
    { The text is on the side that the line goes to. }
    Tail := Scale3(Camera.Right, Camera.UnitsPerPixel(Corner) * LabelTail);
    if Camera.Project(Size.B, PX, PY) and (PX > X) then
    begin
      Tail := Scale3(Tail, -1);
      AddTexts(Corner, Lines, X - LabelTail - 3 - Long, Y);
    end
    else
      AddTexts(Corner, Lines, X + LabelTail + 3, Y);
    Add(Size.B, Corner);
    Add(Corner, Add3(Corner, Tail));
    Way := Normalize3(Size.Way);
    AddEnd(Size.B, Way, Normalize3(Cross3(Camera.Forward, Way)));
  end;

var
  P, Q, Middle, Way, Aside, Start: TVector3;
  PX, PY, QX, QY, X, Y, Long, Half, Gap: Double;
  Text: string;
  Seen: Boolean;
begin
  Look := Default(TSizeLook);
  Texts := SheetOf(Size.Font).Texts;
  CapHeight := NoteCapHeight;
  if Size.Font.Height > 0 then
    CapHeight := Size.Font.Height * CapitalPart / Camera.UnitsPerPixel(Add3(Size.B, Size.Way))
  else if Size.Font.Points > 0 then
    CapHeight := NoteCapHeight * Size.Font.Points / UsualPoints;
  LineStep := UsualStep * CapHeight / NoteCapHeight;
  if Size.Kind = zkLabel then
  begin
    AddLabel;
    Exit(Look);
  end;
  SizeLine(Size, P, Q);
  Way := Normalize3(Sub3(Q, P));
  Seen := Camera.Project(P, PX, PY) and Camera.Project(Q, QX, QY);
  if not Seen then
  begin
    { One end is behind the camera, but the line can still be seen. }
    Add(P, Q);
    Exit(Look);
  end;
  Long := Sqrt(Sqr(QX - PX) + Sqr(QY - PY));
  Text := SizeText(Size, Units);
  if (Size.Kind = zkLength) and (Long < 0.5) then
  begin
    { Someone who looks along the line sees no length. }
    if Size.Along then Exit(Look);
    Text := '';
  end;
  Half := Texts.TextWidth(Text) * CapHeight / 2;
  Aside := Size.Way;
  if (Size.Kind <> zkLength) or (Length3(Aside) < 1e-9) then
    Aside := Cross3(Camera.Forward, Way);
  Aside := Normalize3(Aside);
  if Size.Kind = zkLength then
  begin
    Middle := Scale3(Add3(P, Q), 0.5);
    AddSide(Size.A, P);
    { When only a part of the way to B is measured, B can be beside the plane of the lines. }
    AddSide(Add3(Q, Scale3(Aside, Dot3(Sub3(Size.B, Q), Aside))), Q);
    { The text is in a gap of the line, which is as long as the way through the text. }
    Gap := 1e30;
    if Size.Along then
      Add(P, Q)
    else if Long > 1e-6 then
      Gap := Min(Half / Max(Abs(QX - PX) / Long, 1e-6),
        (CapHeight / 2 + TextRim) / Max(Abs(QY - PY) / Long, 1e-6)) + TextGap;
    if Gap * 2 + ArrowSize * 2 < Long then
    begin
      Gap := Gap / Long;
      Add(P, Add3(P, Scale3(Sub3(Q, P), 0.5 - Gap)));
      Add(Add3(P, Scale3(Sub3(Q, P), 0.5 + Gap)), Q);
    end
    else if not Size.Along then
    begin
      { Without room for it, the text is beside the line, away from what is measured. }
      Add(P, Q);
      Middle := Add3(Middle, Scale3(Aside, Camera.UnitsPerPixel(Middle) *
        (CapHeight + TextGap * 2)));
    end;
    if Long > ShortLine then
    begin
      AddEnd(P, Way, Aside);
      AddEnd(Q, Scale3(Way, -1), Aside);
    end;
  end
  else
  begin
    Middle := Add3(Size.B, Size.Way);
    if not Camera.Project(Middle, X, Y) then Exit(Look);
    Start := Size.B;
    if Size.Kind = zkDiameter then
    begin
      Add(P, Q);
      AddEnd(P, Way, Aside);
      AddEnd(Q, Scale3(Way, -1), Aside);
    end
    else
    begin
      Way := Normalize3(Size.Way);
      Aside := Normalize3(Cross3(Camera.Forward, Way));
      AddEnd(Start, Way, Aside);
    end;
    Long := Sqrt(Sqr(X - QX) + Sqr(Y - QY));
    if Long > 1e-6 then
    begin
      Gap := Min(Half / Max(Abs(X - QX) / Long, 1e-6),
        (CapHeight / 2 + TextRim) / Max(Abs(Y - QY) / Long, 1e-6)) + TextGap;
      if Gap < Long then
        Add(Start, Add3(Start, Scale3(Size.Way, 1 - Gap / Long)));
    end;
  end;
  if Text = '' then Exit(Look);
  if Size.Along then
    AddAlong(P, Q, Aside, Text)
  else if Camera.Project(Middle, X, Y) then
    AddTexts(Middle, [Text], X - Half, Y);
  Result := Look;
end;

procedure TNoteShow.AddSize(Camera: TCamera3D; const Size: TSketchSize;
  const Units: TSketchUnits; Color: TColor);
var
  Look: TSizeLook;
  Texts: TSceneText;
  I: Integer;
begin
  Look := LayOut(Camera, Size, Units);
  for I := 0 to High(Look.Lines) do
    FLines.AddLine(Look.Lines[I].A, Look.Lines[I].B, Color, Look.Lines[I].Width);
  for I := 0 to High(Look.Arrows) do
    FArrows.AddTriangle(Look.Arrows[I][0], Look.Arrows[I][1], Look.Arrows[I][2], Color);
  Texts := SheetOf(Size.Font).Texts;
  if Size.Fixed then
  begin
    Texts := SheetOf(Size.Font).Front;
    if (Texts.Count = 0) and (Look.Texts <> nil) then Texts.SetOrigin(Look.Texts[0].Place);
  end;
  for I := 0 to High(Look.Texts) do
    Texts.AddText(Look.Texts[I].Place, Look.Across, Look.Up, Look.Texts[I].Text, Color);
end;

procedure TNoteShow.AddGuide(Camera: TCamera3D; const Guide: TSketchGuide;
  const Cuts: TCutPlanes; Color: TColor);
const
  Patterns: array[Boolean] of TLinePattern = (lpDashed, lpDotted);
var
  A, B, U, V: TVector3;
  Size: Double;
begin
  if GuideEnds(Camera, Guide, A, B) and CutLine(Cuts, A, B) then
    FLines.AddLine(A, B, Color, 1, Patterns[Guide.Dotted]);
  if Guide.Endless or Guide.Plain then Exit;
  A := Guide.B;
  B := A;
  if not CutLine(Cuts, A, B) then Exit;
  { A cross at the point that was measured }
  Size := Camera.UnitsPerPixel(Guide.B) * 4;
  U := Scale3(Camera.Right, Size);
  V := Scale3(Camera.Up, Size);
  FLines.AddLine(Sub3(Guide.B, U), Add3(Guide.B, U), Color, 1.4);
  FLines.AddLine(Sub3(Guide.B, V), Add3(Guide.B, V), Color, 1.4);
end;

procedure TNoteShow.Draw(Painter: TScenePainter; const Notes: TShownNotes; New: PSketchSize);
var
  I: Integer;
  Camera: TCamera3D;
  Flat: TSceneLook;

  function ColorOf(Selected: Boolean; Owner: Integer; Color: TColor): TColor;
  begin
    if Owner = -2 then
      Result := PaleColor
    else if Selected then
      Result := PickedColor
    else
      Result := Color;
  end;

begin
  if (Notes.Guides = nil) and (Notes.Sizes = nil) and (New = nil) then Exit;
  Camera := Painter.Camera;
  FLines.Clear;
  FLines.SetOrigin(Camera.Target);
  FArrows.Clear;
  FArrows.SetOrigin(Camera.Target);
  for I := 0 to High(FSheets) do
  begin
    FSheets[I].Texts.Clear;
    FSheets[I].Front.Clear;
    FSheets[I].Texts.SetOrigin(Camera.Target);
  end;
  for I := 0 to High(Notes.Guides) do
    AddGuide(Camera, Notes.Guides[I], Notes.GuideCuts[I], ColorOf(Notes.Guides[I].Selected,
      Notes.GuideOwners[I], TColor(Notes.GuideColors[I])));
  for I := 0 to High(Notes.Sizes) do
    AddSize(Camera, Notes.Sizes[I], Notes.Units, ColorOf(Notes.Sizes[I].Selected,
      Notes.SizeOwners[I], TColor(Notes.SizeColors[I])));
  if New <> nil then
    AddSize(Camera, New^, Notes.Units, TColor(SizeInk));
  Painter.DrawLines(FLines);
  Flat := NewLook;
  Flat.Shaded := False;
  Flat.InSun := False;
  Painter.DrawMesh(FArrows, Flat);
  for I := 0 to High(FSheets) do
    if FSheets[I].Texts.Count > 0 then
      Painter.DrawText(FSheets[I].Texts);
  for I := 0 to High(FSheets) do
    if FSheets[I].Front.Count > 0 then
      Painter.DrawText(FSheets[I].Front, True);
end;

function TNoteShow.Find(Model: TSketchModel; Camera: TCamera3D; X, Y: Double; Through,
  OnlyTexts: Boolean; out Guide, Size: Integer): Boolean;
var
  Notes: TShownNotes;
  I, J: Integer;
  Look: TSizeLook;
  Best: Double;
  A, B: TVector3;
  Ray: TRay3;

  function IsNearer(const A, B: TVector3): Boolean;
  var
    P: TVector3;
    Pixels: Double;
  begin
    P := NearestSpot(A, B, Ray);
    Pixels := PixelsFrom(Camera, P, X, Y);
    Result := (Pixels < Best) and (Through or IsSeen(Model, Camera, P));
    if Result then Best := Pixels;
  end;

begin
  Guide := -1;
  Size := -1;
  Best := EdgeReach;
  Ray := Camera.RayAt(X, Y);
  Notes := Model.ShownNotes;
  for I := 0 to High(Notes.Sizes) do
  begin
    if Notes.SizeOwners[I] < 0 then Continue;
    Look := LayOut(Camera, Notes.Sizes[I], Notes.Units);
    if (Look.Texts <> nil) and (X >= Look.Left) and (X <= Look.Right) and (Y >= Look.Top) and
      (Y <= Look.Bottom) and (Through or Notes.Sizes[I].Fixed or
      IsSeen(Model, Camera, Look.Texts[0].Place)) then
    begin
      Size := Notes.SizeOwners[I];
      Best := 0;
    end
    else if not OnlyTexts then
      for J := 0 to High(Look.Lines) do
        if IsNearer(Look.Lines[J].A, Look.Lines[J].B) then Size := Notes.SizeOwners[I];
  end;
  if not OnlyTexts then
    for I := 0 to High(Notes.Guides) do
    begin
      if Notes.GuideOwners[I] < 0 then Continue;
      A := Notes.Guides[I].B;
      B := A;
      GuideEnds(Camera, Notes.Guides[I], A, B);
      if CutLine(Notes.GuideCuts[I], A, B) and IsNearer(A, B) then
      begin
        Guide := Notes.GuideOwners[I];
        Size := -1;
      end;
    end;
  Result := (Guide >= 0) or (Size >= 0);
end;

function TNoteShow.SizeInFrame(Camera: TCamera3D; const Size: TSketchSize;
  const Units: TSketchUnits; const Frame: TPickFrame): Integer;
var
  Look: TSizeLook;
  I, N, Inside, Touching: Integer;
begin
  Look := LayOut(Camera, Size, Units);
  Inside := 0;
  Touching := 0;
  for I := 0 to High(Look.Lines) do
  begin
    N := LineInFrame(Camera, Look.Lines[I].A, Look.Lines[I].B, Frame);
    if N = 2 then Inc(Inside);
    if N > 0 then Inc(Touching);
  end;
  Result := 0;
  if Touching > 0 then Result := 1;
  if (Inside > 0) and (Inside = Length(Look.Lines)) then Result := 2;
  if (Look.Texts <> nil) and (Look.Left <= Frame.X2) and (Look.Right >= Frame.X1) and
    (Look.Top <= Frame.Y2) and (Look.Bottom >= Frame.Y1) then
    Result := Max(Result, 1)
  else if Look.Texts <> nil then
    Result := Min(Result, 1);
end;

end.
