{ Draws section planes, and finds the one at a place in the picture. Their symbols turn
  with the camera, so all of it is made anew for each picture. }
unit Scene3D.Sketch.SectionShow;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Math, Vcl.Graphics, Scene3D.Geometry, Scene3D.Painter, Scene3D.Sketch.Model,
  Scene3D.Sketch.Section, Scene3D.Sketch.Snap;

type
  TSectionShow = class
  private
    FLines: TSceneLines;
    FArrows, FSheets: TSceneMesh;
    FTexts: TSceneText;
    procedure Add(Camera: TCamera3D; const Shown: TShownSection; Color: TColor);
  public
    constructor Create;
    destructor Destroy; override;
    { New is a plane that is just being placed, or nil. }
    procedure Draw(Painter: TScenePainter; Model: TSketchModel; New: PSketchSection);
    { By the lines around it, or -1 }
    function Find(Model: TSketchModel; Camera: TCamera3D; X, Y: Double;
      Through: Boolean): Integer;
    { As PlaceInFrame does it for parts }
    function InFrame(Model: TSketchModel; Camera: TCamera3D; Index: Integer; X1, Y1, X2,
      Y2: Double): Integer;
  end;

implementation

const
  ActiveColor = TColor($000087FF);
  RestColor = TColor($00616970);
  PickedColor = TColor($00E07818);
  SymbolFont = 'Arial';
  SheetColor = TColor($00CDCDCD);
  SheetOpacity = 0.2;
  { In pixels }
  FrameWidth = 2;
  SheetDepth = 0.7;
  { How many of them there are, and how long each one is, as a part of its side }
  Dashes = 3;
  DashPart = 1 / 40;
  { The radius of the circles as a part of how large the model is from corner to corner }
  CirclePart = 0.0175;
  { How high the letters are and where they stand, as parts of the radius }
  SymbolSize = 0.6;
  SymbolPlace = 0.11;
  { How many }
  CircleSides = 32;
  ArrowSides = 8;

constructor TSectionShow.Create;
begin
  inherited Create;
  FLines := TSceneLines.Create;
  FArrows := TSceneMesh.Create;
  FSheets := TSceneMesh.Create;
  FTexts := TSceneText.Create;
  FTexts.FontName := SymbolFont;
end;

destructor TSectionShow.Destroy;
begin
  FLines.Free;
  FArrows.Free;
  FSheets.Free;
  FTexts.Free;
  inherited Destroy;
end;

{ As SketchUp does it: a frame with a few dashes in the middle of each side, and at each
  corner a circle with the symbol, which has an arrow around it to the side that stays. The
  arrow is only filled when the plane cuts. All of it lies in space, and is smaller far away. }
procedure TSectionShow.Add(Camera: TCamera3D; const Shown: TShownSection; Color: TColor);
var
  Section: TSketchSection;
  Corners, Sheet: TSectionFrame;
  I, Beside: Integer;
  Radius: Double;
  Across, Up: TVector3;
  Upright: Boolean;

  procedure AddSide(const A, B: TVector3);
  var
    J: Integer;
    First: Double;

    function At(Place: Double): TVector3;
    begin
      Result := Add3(A, Scale3(Sub3(B, A), Place));
    end;

  begin
    First := 0.5 - DashPart * (Dashes * 2 + 1) / 2;
    FLines.AddLine(A, At(First), Color, FrameWidth);
    FLines.AddLine(At(1 - First), B, Color, FrameWidth);
    for J := 0 to Dashes - 1 do
      FLines.AddLine(At(First + (J * 2 + 1) * DashPart), At(First + (J * 2 + 2) * DashPart),
        Color, FrameWidth);
  end;

  { What is between the circle and two lines that touch it }
  procedure FillArrow(const Middle, Away: TVector3);
  var
    Old, New, Tip, Edge, OldEdge: TVector3;
    Angle, Reach: Double;
    J: Integer;
  begin
    Old := Vector3(0, 0, 0);
    OldEdge := Vector3(0, 0, 0);
    for J := -ArrowSides to ArrowSides do
    begin
      Angle := J / ArrowSides * Pi / 2;
      Tip := Add3(Scale3(Section.Normal, Cos(Angle)), Scale3(Away, Sin(Angle)));
      Reach := Sqrt(2) / (Cos(Angle) + Abs(Sin(Angle)));
      New := Add3(Middle, Scale3(Tip, Radius));
      Edge := Add3(Middle, Scale3(Tip, Radius * Reach));
      if J > -ArrowSides then
      begin
        FArrows.AddTriangle(Old, OldEdge, Edge, Color);
        FArrows.AddTriangle(Old, Edge, New, Color);
      end;
      Old := New;
      OldEdge := Edge;
    end;
  end;

  procedure OutlineArrow(const Middle, Away: TVector3);
  var
    Old, New: TVector3;
    J: Integer;
  begin
    Old := Add3(Middle, Scale3(Away, -Radius));
    for J := -1 to 1 do
    begin
      New := Add3(Scale3(Section.Normal, 1 - Abs(J)), Scale3(Away, J));
      New := Add3(Middle, Scale3(New, Radius * Sqrt(2)));
      FLines.AddLine(Old, New, Color, FrameWidth);
      Old := New;
    end;
    FLines.AddLine(Old, Add3(Middle, Scale3(Away, Radius)), Color, FrameWidth);
  end;

  { Away goes away from the frame. }
  procedure AddSymbol(const Corner, Away: TVector3);
  var
    Middle, Across, Up, Old, New: TVector3;
    Angle, Reach: Double;
    J: Integer;
  begin
    Middle := Add3(Corner, Scale3(Away, Radius));
    Old := Add3(Middle, Scale3(Section.Normal, Radius));
    for J := 1 to CircleSides do
    begin
      Angle := J * 2 * Pi / CircleSides;
      New := Add3(Middle, Add3(Scale3(Section.Normal, Cos(Angle) * Radius),
        Scale3(Away, Sin(Angle) * Radius)));
      FLines.AddLine(Old, New, Color, FrameWidth);
      Old := New;
    end;
    if Shown.Cuts then
      FillArrow(Middle, Away)
    else
      OutlineArrow(Middle, Away);
    FLines.AddLine(Add3(Middle, Scale3(Section.Normal, Radius)),
      Sub3(Middle, Scale3(Section.Normal, Radius)), Color, 1);
    if Section.Symbol = '' then Exit;
    { In the upper half, and to be read from here }
    Across := Section.Normal;
    if Dot3(Across, Camera.Right) < 0 then Across := Scale3(Across, -1);
    Up := Away;
    if Dot3(Up, Camera.Up) < 0 then Up := Scale3(Up, -1);
    Reach := Radius * Min(SymbolSize, 1.5 / Max(FTexts.TextWidth(Section.Symbol), 0.5));
    FTexts.AddText(Add3(Middle, Add3(Scale3(Up, Radius * SymbolPlace),
      Scale3(Across, FTexts.TextWidth(Section.Symbol) * Reach / -2))), Scale3(Across, Reach),
      Scale3(Up, Reach), Section.Symbol, Color);
  end;

begin
  Section := Shown.Section;
  Corners := Shown.Frame;
  { Less than a pixel behind what fills the cut. In the same place some of it would shine
    through. }
  for I := 0 to 3 do
    Sheet[I] := Add3(Corners[I], Scale3(Section.Normal,
      CutRoom + SheetDepth * Max(Camera.UnitsPerPixel(Corners[I]), 0)));
  FSheets.AddTriangle(Sheet[0], Sheet[1], Sheet[2], SheetColor);
  FSheets.AddTriangle(Sheet[0], Sheet[2], Sheet[3], SheetColor);
  Radius := Shown.Size * CirclePart;
  { They go on along the sides that let one see more of them. }
  Across := Normalize3(Sub3(Corners[1], Corners[0]));
  Up := Normalize3(Sub3(Corners[3], Corners[0]));
  Upright := Abs(Dot3(Camera.Forward, Across)) > Abs(Dot3(Camera.Forward, Up)) + 1e-6;
  for I := 0 to 3 do
  begin
    AddSide(Corners[I], Corners[(I + 1) and 3]);
    { The other end of that side }
    if Upright then Beside := 3 - I else Beside := I xor 1;
    AddSymbol(Corners[I], Normalize3(Sub3(Corners[I], Corners[Beside])));
  end;
end;

procedure TSectionShow.Draw(Painter: TScenePainter; Model: TSketchModel;
  New: PSketchSection);
var
  I: Integer;
  Color: TColor;
  All: TShownSections;
  One: TShownSection;
  Look: TSceneLook;
begin
  FLines.Clear;
  FArrows.Clear;
  FSheets.Clear;
  FTexts.Clear;
  { Far from the origin a single has too few digits. }
  FLines.SetOrigin(Painter.Camera.Target);
  FArrows.SetOrigin(Painter.Camera.Target);
  FSheets.SetOrigin(Painter.Camera.Target);
  FTexts.SetOrigin(Painter.Camera.Target);
  All := Model.ShownSections;
  for I := 0 to High(All) do
  begin
    Color := RestColor;
    if All[I].Cuts then Color := ActiveColor;
    if All[I].Section.Selected then Color := PickedColor;
    Add(Painter.Camera, All[I], Color);
  end;
  if New <> nil then
  begin
    One := Default(TShownSection);
    One.Section := New^;
    One.Cuts := True;
    One.Frame := SectionFrame(New^, Model.Box);
    One.Size := Length3(Sub3(Model.Box.Max, Model.Box.Min));
    if not Model.Box.Filled then One.Size := Length3(Sub3(One.Frame[2], One.Frame[0]));
    Add(Painter.Camera, One, ActiveColor);
  end;
  if FLines.Count = 0 then Exit;
  Painter.DrawLines(FLines);
  Look := NewLook;
  Look.Shaded := False;
  Look.InSun := False;
  Painter.DrawMesh(FArrows, Look);
  Painter.DrawText(FTexts);
  Look.Opacity := SheetOpacity;
  Look.Hides := False;
  Painter.DrawMesh(FSheets, Look);
end;

function TSectionShow.Find(Model: TSketchModel; Camera: TCamera3D; X, Y: Double;
  Through: Boolean): Integer;
var
  I, J: Integer;
  All: TShownSections;
  Best, Pixels: Double;
  Ray: TRay3;
  P: TVector3;
begin
  Result := -1;
  if Model.NumSections = 0 then Exit;
  Best := EdgeReach;
  Ray := Camera.RayAt(X, Y);
  All := Model.ShownSections;
  for I := 0 to High(All) do
  begin
    if All[I].Index < 0 then Continue;
    for J := 0 to 3 do
    begin
      P := NearestSpot(All[I].Frame[J], All[I].Frame[(J + 1) and 3], Ray);
      Pixels := PixelsFrom(Camera, P, X, Y);
      if (Pixels >= Best) or not (Through or IsSeen(Model, Camera, P)) then Continue;
      Best := Pixels;
      Result := All[I].Index;
    end;
  end;
end;

function TSectionShow.InFrame(Model: TSketchModel; Camera: TCamera3D; Index: Integer;
  X1, Y1, X2, Y2: Double): Integer;
var
  All: TShownSections;
  I, J, Inside, Touching: Integer;
begin
  Result := 0;
  All := Model.ShownSections;
  Inside := 0;
  Touching := 0;
  for I := 0 to High(All) do
    if All[I].Index = Index then
      for J := 0 to 3 do
        case LineInFrame(Camera, All[I].Frame[J], All[I].Frame[(J + 1) and 3], X1, Y1, X2,
          Y2) of
          1: Inc(Touching);
          2: Inc(Inside);
        end;
  if Inside = 4 then
    Result := 2
  else if Inside + Touching > 0 then
    Result := 1;
end;

end.
