{ Draws section planes, and finds the one at a place in the picture. Their arrows and
  symbols have the same size however far away they are, so all of it is made anew for each
  picture. }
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
    procedure Add(Camera: TCamera3D; const Section: TSketchSection; const Box: TBox3;
      Color: TColor);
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
  ActiveColor = TColor($002080E8);
  RestColor = TColor($00888480);
  PickedColor = TColor($00E07818);
  SymbolFont = 'Arial';
  { In pixels }
  ArrowSize = 13;
  SymbolSize = 9;
  SheetDepth = 0.7;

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

procedure TSectionShow.Add(Camera: TCamera3D; const Section: TSketchSection;
  const Box: TBox3; Color: TColor);
var
  Corners, Sheet: TSectionFrame;
  I: Integer;
  Inside, Tip, Side: TVector3;
  Pixel: Double;
begin
  Corners := SectionFrame(Section, Box);
  { Less than a pixel behind what fills the cut. In the same place some of it would shine
    through. }
  for I := 0 to 3 do
    Sheet[I] := Add3(Corners[I], Scale3(Section.Normal,
      CutRoom + SheetDepth * Max(Camera.UnitsPerPixel(Corners[I]), 0)));
  FSheets.AddTriangle(Sheet[0], Sheet[1], Sheet[2], Color);
  FSheets.AddTriangle(Sheet[0], Sheet[2], Sheet[3], Color);
  for I := 0 to 3 do
  begin
    FLines.AddLine(Corners[I], Corners[(I + 1) and 3], Color, 2);
    Pixel := Camera.UnitsPerPixel(Corners[I]);
    if Pixel <= 0 then Continue;
    { A triangle that stands on the plane and points to what stays }
    Side := Normalize3(Sub3(Corners[(I + 1) and 3], Corners[I]));
    Inside := Scale3(Side, ArrowSize * Pixel);
    Tip := Add3(Add3(Corners[I], Scale3(Inside, 0.5)),
      Scale3(Section.Normal, ArrowSize * 1.4 * Pixel));
    FArrows.AddTriangle(Corners[I], Add3(Corners[I], Inside), Tip, Color);
    if Section.Symbol <> '' then
      FTexts.AddText(Add3(Corners[I], Add3(Scale3(Camera.Right, 6 * Pixel),
        Scale3(Camera.Up, 6 * Pixel))), Scale3(Camera.Right, SymbolSize * Pixel),
        Scale3(Camera.Up, SymbolSize * Pixel), Section.Symbol, Color);
  end;
end;

procedure TSectionShow.Draw(Painter: TScenePainter; Model: TSketchModel;
  New: PSketchSection);
var
  I: Integer;
  Color: TColor;
  Box: TBox3;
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
  Box := Model.Box;
  if Model.Style.Sections then
    for I := 0 to Model.NumSections - 1 do
    begin
      if Model.Sections[I].Hidden or Model.Sections[I].Dead then Continue;
      Color := RestColor;
      if I = Model.ActiveSection then Color := ActiveColor;
      if Model.Sections[I].Selected then Color := PickedColor;
      Add(Painter.Camera, Model.Sections[I], Box, Color);
    end;
  if New <> nil then
    Add(Painter.Camera, New^, Box, ActiveColor);
  if FLines.Count = 0 then Exit;
  Painter.DrawLines(FLines);
  Look := NewLook;
  Look.Shaded := False;
  Look.InSun := False;
  Painter.DrawMesh(FArrows, Look);
  Painter.DrawText(FTexts);
  Look.Opacity := 0.08;
  Look.Hides := False;
  Painter.DrawMesh(FSheets, Look);
end;

function TSectionShow.Find(Model: TSketchModel; Camera: TCamera3D; X, Y: Double;
  Through: Boolean): Integer;
var
  I, J: Integer;
  Corners: TSectionFrame;
  Best, Pixels: Double;
  Ray: TRay3;
  P: TVector3;
  Box: TBox3;
begin
  Result := -1;
  if not Model.Style.Sections or (Model.NumSections = 0) then Exit;
  Best := EdgeReach;
  Ray := Camera.RayAt(X, Y);
  Box := Model.Box;
  for I := 0 to Model.NumSections - 1 do
  begin
    if Model.Sections[I].Hidden or Model.Sections[I].Dead then Continue;
    Corners := SectionFrame(Model.Sections[I], Box);
    for J := 0 to 3 do
    begin
      P := NearestSpot(Corners[J], Corners[(J + 1) and 3], Ray);
      Pixels := PixelsFrom(Camera, P, X, Y);
      if (Pixels >= Best) or not (Through or IsSeen(Model, Camera, P)) then Continue;
      Best := Pixels;
      Result := I;
    end;
  end;
end;

function TSectionShow.InFrame(Model: TSketchModel; Camera: TCamera3D; Index: Integer;
  X1, Y1, X2, Y2: Double): Integer;
var
  Corners: TSectionFrame;
  I, Inside, Touching: Integer;
begin
  Result := 0;
  if not Model.Style.Sections or Model.Sections[Index].Hidden then Exit;
  Corners := SectionFrame(Model.Sections[Index], Model.Box);
  Inside := 0;
  Touching := 0;
  for I := 0 to 3 do
    case LineInFrame(Camera, Corners[I], Corners[(I + 1) and 3], X1, Y1, X2, Y2) of
      1: Inc(Touching);
      2: Inc(Inside);
    end;
  if Inside = 4 then
    Result := 2
  else if Inside + Touching > 0 then
    Result := 1;
end;

end.
