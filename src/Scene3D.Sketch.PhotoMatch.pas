{ Builds a model in a photo: finds the camera that took it, and shows the photo behind the
  model of a TSketchModeler. The user lays four bars on edges in the photo, two along the red
  axis and two along the green one, puts the origin where it belongs, and pulls an axis until
  the lengths are right. }
unit Scene3D.Sketch.PhotoMatch;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Classes, Math, System.UITypes, Vcl.Graphics, Vcl.Controls, Scene3D.Geometry,
  Scene3D.Painter, Scene3D.View, Scene3D.Sketch.Look, Scene3D.Sketch.Model,
  Scene3D.Sketch.Images, Scene3D.Sketch.Match, Scene3D.Sketch.Project, Scene3D.Sketch.Modeler;

type
  { When one sees the grid: always, or only while something is pulled }
  TMatchGridUse = (guAlways, guPulling);
  { What the mouse can pull }
  TMatchHandle = (mhNone, mhBar, mhOrigin, mhAxis);

  { Without a Modeler it does nothing. While it is Active the tools rest, and the picture can
    only be moved and enlarged. }
  TSketchPhotoMatch = class(TSketchGuest)
  private
    FModeler: TSketchModeler;
    FActive: Boolean;
    { From 1 }
    FScene: Integer;
    FMatch: TSceneMatch;
    FView: TMatchView;
    FFits: Boolean;
    FOldCamera: TSketchCamera;
    FGridUse: TMatchGridUse;
    FShowModel, FMoving: Boolean;
    FHandle: TMatchHandle;
    { Which end of which bar, or which axis }
    FBar, FEnd, FAxis: Integer;
    FPulling: Boolean;
    { What there was before the mouse pulled, and where it holds an axis }
    FHeld: TMatchView;
    FHeldBars: TMatchBars;
    FHeldAt: Double;
    FLines: TSceneLines;
    FOnChange: TNotifyEvent;
    procedure AddGrid;
    procedure AddHandle(const Point: TMatchPoint; Color: TColor; Size: Integer);
    procedure AddLine(const A, B: TMatchPoint; Color: TColor; Width: Single;
      Pattern: TLinePattern);
    procedure Changed;
    procedure FindHandle(X, Y: Integer);
    function GetGrid: TMatchGrid;
    function GetPlanes: TMatchPlanes;
    function GetSpacing: Double;
    function InPhoto(X, Y: Double): TMatchPoint;
    procedure Leave;
    function OnScreen(const Point: TMatchPoint; out X, Y: Double): Boolean;
    procedure PutView;
    procedure SetGrid(Value: TMatchGrid);
    procedure SetGridUse(Value: TMatchGridUse);
    procedure SetModeler(Value: TSketchModeler);
    procedure SetPlanes(Value: TMatchPlanes);
    procedure SetShowModel(Value: Boolean);
    procedure SetSpacing(Value: Double);
    procedure ShowPhoto(var Style: TSketchStyle);
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { A new scene with a photo, which the user goes on to match. Raises ESketchError when the
      file cannot be read. }
    procedure New(const FileName: string); overload;
    procedure New(const Name: string; const Image: TBytes); overload;
    { With the camera at once, as one step for Undo }
    procedure New(const Name: string; const Image: TBytes; const View: TMatchView;
      const Bars: TMatchBars); overload;
    { Goes on with the photo of a scene, counted from 1. False when it has none. }
    function Edit(Index: Integer): Boolean;
    { Keeps what was done, as one step for Undo }
    procedure Finish;
    { Puts everything back to where Edit or New began. The new scene stays. }
    procedure Cancel;
    { Whether a scene has a photo that it is matched to }
    function CanEdit(Index: Integer): Boolean;
    { Puts the bars somewhere else, and the camera with them when they fit one }
    procedure SetBars(const Bars: TMatchBars);
    { Puts the camera where it is known to be. Scene3D.Sketch.Match finds a view from bars, an
      origin and a length. }
    procedure SetView(const Value: TMatchView);
    { The scene whose photo ProjectPhoto takes: the one that is matched, or else the one that is
      seen, or 0 }
    function ShownPhoto: Integer;
    { Whether ProjectPhoto would change materials }
    function CoversMaterials: Boolean;
    { Paints what is selected, or everything, with the photo from where it was taken. Tells
      how many faces that were. }
    function ProjectPhoto(Overwrites, Trims: Boolean): Integer;
    procedure Draw(Painter: TScenePainter); override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    function KeyDown(Key: Word; Shift: TShiftState): Boolean; override;
    function CanTurn: Boolean; override;
    procedure CameraMoved; override;
    procedure ModelLeaves; override;
    function Hint: string; override;
    property Active: Boolean read FActive;
    { The one that is matched, from 1, or 0 }
    property Scene: Integer read FScene;
    property Match: TSceneMatch read FMatch;
    property View: TMatchView read FView;
    { False while the bars fit no camera. Then the last one that fitted stays. }
    property Fits: Boolean read FFits;
    { What the mouse is at or pulls }
    property Handle: TMatchHandle read FHandle;
    { Of the photo that is matched. New ones begin with what the last one had. }
    property Grid: TMatchGrid read GetGrid write SetGrid;
    property Planes: TMatchPlanes read GetPlanes write SetPlanes;
    property Spacing: Double read GetSpacing write SetSpacing;
  published
    property Modeler: TSketchModeler read FModeler write SetModeler;
    property GridUse: TMatchGridUse read FGridUse write SetGridUse default guAlways;
    property ShowModel: Boolean read FShowModel write SetShowModel default True;
    { It begins or ends, or something is pulled. }
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

implementation

const
  { In pixels }
  HandleSize = 9;
  HandleReach = 8;
  AxisReach = 6;
  AxisColors: array[0..2] of TColor = (TColor($002828C8), TColor($0028A028), TColor($00C83C28));
  Yellow = TColor($0000D7FF);
  Gray = TColor($00909090);

constructor TSketchPhotoMatch.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FLines := TSceneLines.Create;
  FMatch := DefaultMatch;
  FShowModel := True;
end;

destructor TSketchPhotoMatch.Destroy;
begin
  Leave;
  FLines.Free;
  inherited Destroy;
end;

procedure TSketchPhotoMatch.SetModeler(Value: TSketchModeler);
begin
  if Value = FModeler then Exit;
  Cancel;
  if FModeler <> nil then FModeler.RemoveFreeNotification(Self);
  FModeler := Value;
  if FModeler <> nil then FModeler.FreeNotification(Self);
end;

procedure TSketchPhotoMatch.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation <> opRemove) or (AComponent <> FModeler) then Exit;
  FModeler := nil;
  FActive := False;
  FScene := 0;
end;

procedure TSketchPhotoMatch.Changed;
begin
  if FModeler <> nil then FModeler.Invalidate;
  if Assigned(FOnChange) and not (csDestroying in ComponentState) then FOnChange(Self);
end;

{ Beginning and ending }

{ Lets one see the photo with a style }
procedure TSketchPhotoMatch.ShowPhoto(var Style: TSketchStyle);
var
  I: Integer;
  Mark: TSketchMark;
begin
  for I := 0 to High(Style.Marks) do
    if (Style.Marks[I].Layout = mlFrame) and Style.Marks[I].Behind and
      (Pointer(Style.Marks[I].Image) = Pointer(FMatch.Image)) then Exit;
  Style.Marks := System.Copy(Style.Marks);
  { That of another photo }
  for I := High(Style.Marks) downto 0 do
    if Style.Marks[I].Layout = mlFrame then Delete(Style.Marks, I, 1);
  Mark := NewMark(FMatch.Name, FMatch.Image);
  Mark.Layout := mlFrame;
  Insert(Mark, Style.Marks, 0);
end;

procedure TSketchPhotoMatch.New(const FileName: string);
begin
  New(ChangeFileExt(ExtractFileName(FileName), ''), ReadFile(FileName));
end;

procedure TSketchPhotoMatch.New(const Name: string; const Image: TBytes);
var
  Bitmap: TBitmap;
  First: TMatchView;
begin
  Bitmap := DecodeImage(Image);
  try
    First := UsualView(Bitmap.Width / Bitmap.Height);
  finally
    Bitmap.Free;
  end;
  New(Name, Image, First, BarsOf(First));
end;

procedure TSketchPhotoMatch.New(const Name: string; const Image: TBytes; const View: TMatchView;
  const Bars: TMatchBars);
var
  Fresh: TSketchScene;
  Title: string;
  Number, I: Integer;
  Taken: Boolean;
begin
  if FModeler = nil then Exit;
  Finish;
  FView := View;
  FMatch.Name := Name;
  FMatch.Image := Image;
  FMatch.HasBars := True;
  FMatch.Bars := Bars;
  Title := Name;
  Number := 1;
  repeat
    Taken := Title = '';
    for I := 1 to FModeler.Model.NumScenes do
      Taken := Taken or (FModeler.Model.Scenes[I].Name = Title);
    if not Taken then Break;
    Inc(Number);
    Title := Trim(Name + ' ' + IntToStr(Number));
  until False;
  Fresh := FModeler.Model.TakeScene(Title, CameraOf(FView, FModeler.Model.Axes));
  Fresh.Match := FMatch;
  ShowPhoto(Fresh.View.Style);
  FModeler.Editor.BeginStep;
  FModeler.Model.AddScene(FModeler.Model.NumScenes + 1, Fresh);
  FModeler.Editor.EndStep;
  Edit(FModeler.Model.NumScenes);
end;

function TSketchPhotoMatch.CanEdit(Index: Integer): Boolean;
var
  I: Integer;
begin
  Result := False;
  if (FModeler = nil) or (Index < 1) or (Index > FModeler.Model.NumScenes) then Exit;
  with FModeler.Model.Scenes[Index] do
  begin
    if not View.Camera.Known or View.Camera.Parallel then Exit;
    Result := Match.Image <> nil;
    { Of a file that does not tell more }
    for I := 0 to High(View.Style.Marks) do
      Result := Result or (View.Style.Marks[I].Layout = mlFrame);
  end;
end;

function TSketchPhotoMatch.Edit(Index: Integer): Boolean;
var
  Shown: TSketchScene;
  Style: TSketchStyle;
  Bitmap: TBitmap;
  I: Integer;
begin
  Result := CanEdit(Index);
  if not Result then Exit;
  Finish;
  Shown := FModeler.Model.Scenes[Index];
  if Shown.Match.Image = nil then
    for I := 0 to High(Shown.View.Style.Marks) do
      if Shown.View.Style.Marks[I].Layout = mlFrame then
      begin
        Shown.Match := DefaultMatch;
        Shown.Match.Name := Shown.View.Style.Marks[I].Name;
        Shown.Match.Image := Shown.View.Style.Marks[I].Image;
      end;
  Bitmap := DecodeImage(Shown.Match.Image);
  try
    FView.Ratio := Bitmap.Width / Bitmap.Height;
  finally
    Bitmap.Free;
  end;
  FMatch := Shown.Match;
  FView := ViewOf(Shown.View.Camera, FModeler.Model.Axes, FView.Ratio);
  if not FMatch.HasBars or not BarsFit(FView, FMatch.Bars) then
  begin
    FMatch.HasBars := True;
    FMatch.Bars := BarsOf(FView);
  end;
  FFits := True;
  FHandle := mhNone;
  FPulling := False;
  FOldCamera := TakeCamera(FModeler.Camera);
  FModeler.KeepCamera;
  FModeler.Editor.Cancel;
  FModeler.Model.ShowScene(Index);
  Style := FModeler.Model.Style;
  ShowPhoto(Style);
  FModeler.Model.Style := Style;
  FModeler.Editor.Show.HoldsPhoto := True;
  FModeler.Editor.HidesModel := not FShowModel;
  FModeler.Navigation := snNone;
  FScene := Index;
  FActive := True;
  FModeler.Editor.FollowStyle;
  FModeler.Guest := Self;
  PutView;
  Changed;
end;

{ Gives the mouse back }
procedure TSketchPhotoMatch.Leave;
begin
  if not FActive then Exit;
  FActive := False;
  FScene := 0;
  FPulling := False;
  FHandle := mhNone;
  if (FModeler = nil) or (csDestroying in FModeler.ComponentState) then Exit;
  FModeler.Editor.Show.HoldsPhoto := False;
  FModeler.Editor.HidesModel := False;
  if FModeler.Guest = Self then FModeler.Guest := nil;
end;

function SameMatch(const A, B: TSceneMatch): Boolean;
var
  I, J: Integer;
begin
  Result := (Pointer(A.Image) = Pointer(B.Image)) and (A.HasBars = B.HasBars) and
    (A.Grid = B.Grid) and (A.Planes = B.Planes) and (A.Spacing = B.Spacing);
  for I := 0 to 3 do
    for J := 0 to 1 do
      Result := Result and (A.Bars[I][J].X = B.Bars[I][J].X) and
        (A.Bars[I][J].Y = B.Bars[I][J].Y);
end;

procedure TSketchPhotoMatch.Finish;
var
  Done: TSketchScene;
  Camera: TSketchCamera;
begin
  if not FActive then Exit;
  if FScene > FModeler.Model.NumScenes then
  begin
    Leave;
    Changed;
    Exit;
  end;
  Done := FModeler.Model.Scenes[FScene];
  Camera := CameraOf(FView, FModeler.Model.Axes);
  { The bars that fitted no camera are gone with the next Edit. }
  if not SameMatch(Done.Match, FMatch) or
    (Length3(Sub3(Done.View.Camera.Eye, Camera.Eye)) > 1e-6) or
    (Length3(Sub3(Done.View.Camera.Target, Camera.Target)) > 1e-6) or
    (Abs(Done.View.Camera.FieldOfView - Camera.FieldOfView) > 1e-9) then
  begin
    Done.Match := FMatch;
    Done.View.Camera := Camera;
    ShowPhoto(Done.View.Style);
    Done.Leaves := Done.Leaves - [spCamera, spStyle];
    FModeler.Editor.BeginStep;
    FModeler.Model.ChangeScene(FScene, Done);
    FModeler.Editor.EndStep;
  end;
  Leave;
  Changed;
end;

procedure TSketchPhotoMatch.Cancel;
begin
  if not FActive then Exit;
  Leave;
  if FModeler <> nil then
  begin
    PutCamera(FOldCamera, FModeler.Camera);
    FModeler.CameraChanged;
  end;
  Changed;
end;

{ Something else has put the camera where the photo was not taken. }
procedure TSketchPhotoMatch.CameraMoved;
var
  Now, Mine: TSketchCamera;
begin
  if not FActive or FMoving then Exit;
  Now := TakeCamera(FModeler.Camera);
  Mine := CameraOf(FView, FModeler.Model.Axes);
  if (Length3(Sub3(Now.Eye, Mine.Eye)) < 1e-3 * Max(1, Abs(FView.Size))) and
    (Abs(Now.FieldOfView - Mine.FieldOfView) < 1e-6) and
    (Length3(Sub3(Normalize3(Sub3(Now.Target, Now.Eye)),
    Normalize3(Sub3(Mine.Target, Mine.Eye)))) < 1e-6) and not Now.Parallel then Exit;
  FMoving := True;
  try
    Finish;
  finally
    FMoving := False;
  end;
end;

procedure TSketchPhotoMatch.ModelLeaves;
begin
  Finish;
end;

function TSketchPhotoMatch.CanTurn: Boolean;
begin
  Result := False;
end;

procedure TSketchPhotoMatch.PutView;
var
  X, Y, Scale: Double;
begin
  FMoving := True;
  try
    { The photo stays where the user has moved it. }
    X := FModeler.Camera.ShiftX;
    Y := FModeler.Camera.ShiftY;
    Scale := FModeler.Camera.ShiftScale;
    if not FPulling then
    begin
      { A small rest shows ends of bars beside the photo. It also lets the mouse move the
        photo instead of the eye. }
      X := 0;
      Y := 0;
      Scale := 1.02;
    end;
    PutCamera(CameraOf(FView, FModeler.Model.Axes), FModeler.Camera);
    FModeler.Camera.SetShift(X, Y, Scale);
    FModeler.CameraChanged;
  finally
    FMoving := False;
  end;
end;

{ Settings }

function TSketchPhotoMatch.GetGrid: TMatchGrid;
begin
  Result := FMatch.Grid;
end;

function TSketchPhotoMatch.GetPlanes: TMatchPlanes;
begin
  Result := FMatch.Planes;
end;

function TSketchPhotoMatch.GetSpacing: Double;
begin
  Result := FMatch.Spacing;
end;

procedure TSketchPhotoMatch.SetGrid(Value: TMatchGrid);
begin
  if Value = FMatch.Grid then Exit;
  FMatch.Grid := Value;
  Changed;
end;

procedure TSketchPhotoMatch.SetPlanes(Value: TMatchPlanes);
begin
  if Value = FMatch.Planes then Exit;
  FMatch.Planes := Value;
  Changed;
end;

procedure TSketchPhotoMatch.SetSpacing(Value: Double);
begin
  if (Value <= 0) or (Value = FMatch.Spacing) then Exit;
  FMatch.Spacing := Value;
  Changed;
end;

procedure TSketchPhotoMatch.SetGridUse(Value: TMatchGridUse);
begin
  if Value = FGridUse then Exit;
  FGridUse := Value;
  Changed;
end;

procedure TSketchPhotoMatch.SetShowModel(Value: Boolean);
begin
  if Value = FShowModel then Exit;
  FShowModel := Value;
  if FActive then FModeler.Editor.HidesModel := not Value;
  Changed;
end;

procedure TSketchPhotoMatch.SetBars(const Bars: TMatchBars);
begin
  if not FActive then Exit;
  FMatch.Bars := Bars;
  FMatch.HasBars := True;
  FFits := TurnToBars(FView, Bars);
  PutView;
  Changed;
end;

procedure TSketchPhotoMatch.SetView(const Value: TMatchView);
var
  Ratio: Double;
begin
  if not FActive then Exit;
  Ratio := FView.Ratio;
  FView := Value;
  FView.Ratio := Ratio;
  if not BarsFit(FView, FMatch.Bars) then FMatch.Bars := BarsOf(FView);
  FFits := True;
  PutView;
  Changed;
end;

{ The mouse }

function TSketchPhotoMatch.InPhoto(X, Y: Double): TMatchPoint;
var
  Left, Top, Right, Bottom: Double;
begin
  FModeler.Camera.GetFrame(Left, Top, Right, Bottom);
  Result := MatchPoint((X - Left) / (Bottom - Top), (Bottom - Y) / (Bottom - Top));
end;

{ False when it is too far away from the photo to be drawn }
function TSketchPhotoMatch.OnScreen(const Point: TMatchPoint; out X, Y: Double): Boolean;
var
  Left, Top, Right, Bottom: Double;
begin
  FModeler.Camera.GetFrame(Left, Top, Right, Bottom);
  X := Left + Point.X * (Bottom - Top);
  Y := Bottom - Point.Y * (Bottom - Top);
  Result := (Abs(X) < 1e5) and (Abs(Y) < 1e5);
end;

procedure TSketchPhotoMatch.FindHandle(X, Y: Integer);
var
  I, J: Integer;
  PX, PY, Best, Far: Double;
  Point: TMatchPoint;
begin
  FHandle := mhNone;
  FModeler.Camera.SetViewSize(FModeler.ClientWidth, FModeler.ClientHeight);
  Best := HandleReach;
  if (FView.Size > 0) and OnScreen(FView.Origin, PX, PY) and
    (Max(Abs(PX - X), Abs(PY - Y)) < Best) then
  begin
    Best := Max(Abs(PX - X), Abs(PY - Y));
    FHandle := mhOrigin;
  end;
  for I := 0 to 3 do
    for J := 0 to 1 do
      if OnScreen(FMatch.Bars[I][J], PX, PY) and
        (Max(Abs(PX - X), Abs(PY - Y)) < Best) then
      begin
        Best := Max(Abs(PX - X), Abs(PY - Y));
        FHandle := mhBar;
        FBar := I;
        FEnd := J;
      end;
  if FHandle <> mhNone then Exit;
  Best := AxisReach;
  for I := 0 to 2 do
  begin
    if not AlongAxis(FView, I, InPhoto(X, Y), Far) or
      not PlaceOnAxis(FView, I, Far, Point) or not OnScreen(Point, PX, PY) or
      (Hypot(PX - X, PY - Y) >= Best) then Continue;
    Best := Hypot(PX - X, PY - Y);
    FHandle := mhAxis;
    FAxis := I;
  end;
end;

procedure TSketchPhotoMatch.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if not FActive or (Button <> mbLeft) then Exit;
  FindHandle(X, Y);
  if FHandle = mhNone then Exit;
  FHeld := FView;
  FHeldBars := FMatch.Bars;
  if (FHandle = mhAxis) and (not AlongAxis(FView, FAxis, InPhoto(X, Y), FHeldAt) or
    (Abs(FHeldAt) < 1e-6 * FView.Size)) then Exit;
  FPulling := True;
  Changed;
end;

procedure TSketchPhotoMatch.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  Old: TMatchHandle;
  OldAxis: Integer;
  Point: TMatchPoint;
  Now: Double;
begin
  if not FActive or (FModeler.Dragging <> snNone) then Exit;
  if not FPulling then
  begin
    Old := FHandle;
    OldAxis := FAxis;
    FindHandle(X, Y);
    if (Old <> FHandle) or (OldAxis <> FAxis) then
    begin
      if FHandle = mhNone then
        FModeler.Cursor := crDefault
      else
        FModeler.Cursor := crSizeAll;
      Changed;
    end;
    Exit;
  end;
  Point := InPhoto(X, Y);
  case FHandle of
    mhBar:
      begin
        FMatch.Bars[FBar][FEnd] := Point;
        FFits := TurnToBars(FView, FMatch.Bars);
      end;
    mhOrigin: FView.Origin := Point;
    mhAxis:
      { What was held stays below the mouse. }
      if AlongAxis(FHeld, FAxis, Point, Now) and (Now * FHeldAt > 0) then
        FView.Size := EnsureRange(FHeld.Size * FHeldAt / Now, 1e-2, 1e9);
  end;
  PutView;
  Changed;
end;

procedure TSketchPhotoMatch.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if not FPulling or (Button <> mbLeft) then Exit;
  FPulling := False;
  Changed;
end;

function TSketchPhotoMatch.KeyDown(Key: Word; Shift: TShiftState): Boolean;
begin
  { Takes back what is pulled just now, and nothing else. }
  Result := FActive and (Key = vkEscape);
  if not Result or not FPulling then Exit;
  FPulling := False;
  FView := FHeld;
  FMatch.Bars := FHeldBars;
  FFits := BarsFit(FView, FHeldBars);
  PutView;
  Changed;
end;

function TSketchPhotoMatch.Hint: string;
begin
  if not FActive then Exit('');
  case FHandle of
    mhOrigin: Result := '원점을 사진에서 세 축이 만나는 곳으로 옮깁니다.';
    mhAxis: Result := '축을 끌어 크기를 맞춥니다.';
  else
    Result := '손잡이를 옮겨 소실점을 찾습니다. 빨간 막대와 초록 막대를 사진의 모서리에 ' +
      '맞춥니다.';
  end;
  if not FFits then
    Result := '이 막대들에 맞는 카메라가 없습니다. 같은 색 막대는 나란한 모서리에 놓습니다.';
end;

{ Painting }

function TSketchPhotoMatch.ShownPhoto: Integer;
var
  Now, Camera: TSketchCamera;
begin
  if FActive then Exit(FScene);
  Result := 0;
  if FModeler = nil then Exit;
  Now := TakeCamera(FModeler.Camera);
  for Result := 1 to FModeler.Model.NumScenes do
  begin
    if not CanEdit(Result) then Continue;
    Camera := FModeler.Model.Scenes[Result].View.Camera;
    if (Length3(Sub3(Camera.Eye, Now.Eye)) < 1e-4 * Length3(Sub3(Camera.Target, Camera.Eye)))
      and (Length3(Sub3(Normalize3(Sub3(Camera.Target, Camera.Eye)),
      FModeler.Camera.Forward)) < 1e-4) then Exit;
  end;
  Result := 0;
end;

function TSketchPhotoMatch.CoversMaterials: Boolean;
var
  Index: Integer;
begin
  Index := ShownPhoto;
  if Index = 0 then Exit(False);
  if FActive then
    Result := HasPaintBefore(FModeler.Model, CameraOf(FView, FModeler.Model.Axes))
  else
    Result := HasPaintBefore(FModeler.Model, FModeler.Model.Scenes[Index].View.Camera);
end;

function TSketchPhotoMatch.ProjectPhoto(Overwrites, Trims: Boolean): Integer;
var
  Index, Number, I: Integer;
  Camera: TSketchCamera;
  Photo: TSceneMatch;
  Bitmap: TBitmap;
  Material: TSketchMaterial;
  Options: TProjectOptions;
begin
  Result := 0;
  Index := ShownPhoto;
  if Index = 0 then Exit;
  Camera := FModeler.Model.Scenes[Index].View.Camera;
  Photo := FModeler.Model.Scenes[Index].Match;
  if FActive then
  begin
    Camera := CameraOf(FView, FModeler.Model.Axes);
    Photo := FMatch;
  end;
  if Photo.Image = nil then
    with FModeler.Model.Scenes[Index].View.Style do
      for I := 0 to High(Marks) do
        if Marks[I].Layout = mlFrame then
        begin
          Photo.Image := Marks[I].Image;
          Photo.Name := Marks[I].Name;
        end;
  Bitmap := DecodeImage(Photo.Image);
  try
    Camera.Ratio := Bitmap.Width / Bitmap.Height;
    Material := Default(TSketchMaterial);
    Material.Color := $FFFFFF;
    Material.Rough := 1;
    Material.Opacity := 1;
    Material.Name := Photo.Name;
    Material.Image := Photo.Image;
    { By itself it is as large as what is in the middle of the photo. }
    Material.Height := 2 * Length3(Sub3(Camera.Target, Camera.Eye)) *
      Tan(DegToRad(Camera.FieldOfView) / 2);
    Material.Width := Material.Height * Camera.Ratio;
  finally
    Bitmap.Free;
  end;
  Options.Overwrites := Overwrites;
  Options.Trims := Trims;
  FModeler.Editor.BeginStep;
  { The same photo again }
  Number := 0;
  for I := 1 to FModeler.Model.NumMaterials do
    if Pointer(FModeler.Model.Materials[I].Image) = Pointer(Photo.Image) then Number := I;
  if Number = 0 then Number := FModeler.Model.AddMaterial(Material);
  Result := ProjectMaterial(FModeler.Model, Camera, Number, Options);
  if Result = 0 then
    FModeler.Editor.Cancel
  else
    FModeler.Editor.EndStep;
  Changed;
end;

{ Drawing }

procedure TSketchPhotoMatch.AddLine(const A, B: TMatchPoint; Color: TColor; Width: Single;
  Pattern: TLinePattern);
var
  X1, Y1, X2, Y2: Double;
begin
  if OnScreen(A, X1, Y1) and OnScreen(B, X2, Y2) then
    FLines.AddLine(FModeler.Camera.OnGlass(X1, Y1), FModeler.Camera.OnGlass(X2, Y2), Color,
      Width, Pattern);
end;

procedure TSketchPhotoMatch.AddHandle(const Point: TMatchPoint; Color: TColor; Size: Integer);
var
  X, Y: Double;
begin
  if not OnScreen(Point, X, Y) then Exit;
  { A thick line is a filled box. }
  FLines.AddLine(FModeler.Camera.OnGlass(X - Size / 2, Y),
    FModeler.Camera.OnGlass(X + Size / 2, Y), Color, Size);
end;

{ Lighter, as on white paper }
function Faded(Color: TColor): TColor;
var
  Value: LongWord;
begin
  Value := LongWord(Color);
  Result := TColor(((Value and $FEFEFE) shr 1) + $7F7F7F);
end;

procedure TSketchPhotoMatch.AddGrid;
var
  Axes: TPlace3;
  Ways: array[0..2] of TVector3;
  Count: Integer;

  { The lines in one quarter of a plane, in the directions of two axes }
  procedure Quarter(A, B: Integer; Side, Up: Double);
  var
    I: Integer;
    P, Q, Along, Across: TVector3;
  begin
    Along := Scale3(Ways[A], Side * FMatch.Spacing);
    Across := Scale3(Ways[B], Up * FMatch.Spacing);
    for I := 1 to Count do
    begin
      P := Add3(Axes.Origin, Scale3(Across, I));
      Q := Add3(Axes.Origin, Scale3(Along, I));
      FLines.AddLine(P, Add3(P, Scale3(Along, Count)), Faded(AxisColors[A]), 1, lpDotted);
      FLines.AddLine(Q, Add3(Q, Scale3(Across, Count)), Faded(AxisColors[B]), 1, lpDotted);
    end;
  end;

  { What is on the side of the viewer for the inside of a room, and else on the other one }
  function Wall: Double;
  begin
    if FMatch.Grid = mgInside then Result := -1 else Result := 1;
  end;

  function Height: Double;
  begin
    if FMatch.Grid = mgAbove then Result := -1 else Result := 1;
  end;

begin
  Axes := FModeler.Model.Axes;
  Ways[0] := Axes.X;
  Ways[1] := Axes.Y;
  Ways[2] := Axes.Z;
  { As far as the photo is about }
  Count := Round(EnsureRange(Abs(FView.Size) * 4 / FMatch.Spacing, 8, 60));
  if mpRedGreen in FMatch.Planes then
    case FMatch.Grid of
      mgAbove: Quarter(0, 1, 1, 1);
      mgInside: Quarter(0, 1, -1, -1);
      mgOutside:
        begin
          Quarter(0, 1, -1, -1);
          Quarter(0, 1, 1, -1);
          Quarter(0, 1, -1, 1);
        end;
    end;
  if mpRedBlue in FMatch.Planes then Quarter(0, 2, Wall, Height);
  if mpGreenBlue in FMatch.Planes then Quarter(1, 2, Wall, Height);
end;

procedure TSketchPhotoMatch.Draw(Painter: TScenePainter);
const
  { So far to the sides of the photo }
  Far = 20;
var
  I: Integer;
  Way: TVector3;
  Point: TMatchPoint;
  Reach: Double;

  { How high the horizon is there }
  function Horizon(X: Double): TMatchPoint;
  begin
    Result := MatchPoint(X, 0.5 + (FView.Focal * FView.Ways[2].Z -
      (X - FView.Ratio / 2) * FView.Ways[2].X) / FView.Ways[2].Y);
  end;

begin
  if not FActive then Exit;
  FLines.Clear;
  if (FGridUse = guAlways) or FPulling then AddGrid;
  Painter.DrawLines(FLines);
  FLines.Clear;
  if (FHandle = mhAxis) and (FView.Size > 0) then
  begin
    case FAxis of
      0: Way := FModeler.Model.Axes.X;
      1: Way := FModeler.Model.Axes.Y;
    else
      Way := FModeler.Model.Axes.Z;
    end;
    Reach := FView.Size * 100;
    FLines.AddLine(FModeler.Model.Axes.Origin,
      Add3(FModeler.Model.Axes.Origin, Scale3(Way, Reach)), AxisColors[FAxis], 3);
  end;
  if Abs(FView.Ways[2].Y) > 1e-3 then
    AddLine(Horizon(-Far), Horizon(Far), Yellow, 1, lpSolid);
  for I := 0 to 3 do
  begin
    if VanishingOf(FView, I div 2, Point) and FFits then
      AddLine(FMatch.Bars[I][Ord(Hypot(FMatch.Bars[I][1].X - Point.X,
        FMatch.Bars[I][1].Y - Point.Y) < Hypot(FMatch.Bars[I][0].X - Point.X,
        FMatch.Bars[I][0].Y - Point.Y))], Point, Gray, 1, lpDotted);
    AddLine(FMatch.Bars[I][0], FMatch.Bars[I][1], AxisColors[I div 2], 2, lpDashed);
  end;
  for I := 0 to 7 do
    if (FHandle = mhBar) and (FBar = I div 2) and (FEnd = I mod 2) then
      AddHandle(FMatch.Bars[I div 2][I mod 2], AxisColors[I div 4], HandleSize + 4)
    else
      AddHandle(FMatch.Bars[I div 2][I mod 2], AxisColors[I div 4], HandleSize);
  if FView.Size > 0 then
    AddHandle(FView.Origin, Yellow, HandleSize + 4 * Ord(FHandle = mhOrigin));
  Painter.DrawLines(FLines, True);
end;

initialization
  RegisterClasses([TSketchPhotoMatch]);
end.
