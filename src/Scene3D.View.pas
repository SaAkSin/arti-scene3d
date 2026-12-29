{ A control that shows a scene in space, with a sky, the ground and the three axes. The user
  turns, moves and enlarges the picture with the mouse, and the program draws what is in it. }
unit Scene3D.View;

{$mode delphi}{$H+}

interface

uses
  Types, SysUtils, Classes, Math, System.UITypes, Vcl.Backend, Vcl.Graphics, Vcl.Controls,
  Vcl.ExtCtrls, Scene3D.Geometry, Scene3D.Painter, Scene3D.Walk;

type
  { What dragging with the left button does. The middle button always turns, and moves
    together with Shift.

    snZoom    Closer and farther away. With Shift it changes the field of view.
    snWindow  Shows as large as possible what is in the box that is drawn.
    snLook    Turns the head: the eye stays where it is.
    snWalk    Goes faster the farther the mouse is from where it was pressed. With Shift it
              goes up, down and to the sides, with Option or Ctrl it runs, and with Command it
              goes through walls.
    snStand   Puts the eye above the point that is clicked. The point where the mouse is let go
              is what it looks at. The view goes on with snLook then. }
  TSceneNavigation = (snNone, snOrbit, snPan, snZoom, snWindow, snLook, snWalk, snStand);

  TSceneDrawEvent = procedure(Sender: TObject; Painter: TScenePainter) of object;
  { Finds what is seen at a place, for the point that the picture turns around or gets
    closer to }
  TScenePickEvent = procedure(Sender: TObject; const Ray: TRay3; var Point: TVector3;
    var Found: Boolean) of object;

  TKeptCameras = array of TCamera3D;
  { Where the camera is and was, for a scene that waits while another one is shown }
  TSceneCameras = class
  private
    { Nil as long as there is none }
    FCamera: TCamera3D;
    FKept: TKeptCameras;
    FKeptAt: Integer;
  public
    destructor Destroy; override;
    { Where it was when it began to wait }
    property Camera: TCamera3D read FCamera;
  end;

  TSceneView = class(TCustomControl)
  private
    FAnchor: TVector3;
    FAxes: TSceneLines;
    FAxesPlace: TPlace3;
    FBounds: TBox3;
    FCamera: TCamera3D;
    FDownX, FDownY: Integer;
    FDragging: TSceneNavigation;
    FDragButton: TMouseButton;
    FError: string;
    FGeneration: Integer;
    FGroundColor, FHorizonColor, FSkyColor: TColor;
    FLastX, FLastY: Integer;
    FNavigation: TSceneNavigation;
    FPainter: TScenePainter;
    { Where the camera was before, and the one of them that it shows now }
    FKept: TKeptCameras;
    FKeptAt: Integer;
    FLastWheel, FLastStep: QWord;
    FShift: TShiftState;
    FTimer: TTimer;
    FWalker: TWalker;
    FShowAxes, FShowSky: Boolean;
    FGroundHaze: Integer;
    FOnCameraChange: TNotifyEvent;
    FOnDrawScene: TSceneDrawEvent;
    FOnNavigationChange: TNotifyEvent;
    FOnPick: TScenePickEvent;
    function GetEyeHeight: Double;
    function GetFieldOfView: Double;
    function GetProjection: TProjectionKind;
    function IsFieldOfViewStored: Boolean;
    procedure SetBackColor(Index: Integer; Value: TColor);
    procedure SetAxesPlace(const Value: TPlace3);
    procedure SetEyeHeight(Value: Double);
    procedure SetFieldOfView(Value: Double);
    procedure SetNavigation(Value: TSceneNavigation);
    procedure SetProjection(Value: TProjectionKind);
    procedure SetShowAxes(Value: Boolean);
    procedure SetShowSky(Value: Boolean);
    procedure SetGroundHaze(Value: Integer);
    { Without a size it is that of the control. }
    function Draw(Bitmap: TBitmap; Width: Integer = 0; Height: Integer = 0;
      LineScale: Double = 1): Boolean;
    procedure DrawAxes;
    { What is being dragged }
    procedure DrawDrag;
    procedure DropPainter;
    procedure DropKept(From: Integer);
    procedure ShowKept(Index: Integer);
    procedure TimerTick(Sender: TObject);
    procedure StopDragging;
    function MeetScene(const Ray: TRay3; out Way: Double): Boolean;
    function AxesReach: Double;
    procedure PrepareCamera;
    { What OnPick finds at a place }
    function PickScene(X, Y: Integer; out Point: TVector3): Boolean;
  protected
    function WidgetKind: TWidgetKind; override;
    procedure DestroyWidget; override;
    procedure Paint; override;
    procedure PaintOn(Context: TGraphicsContext); override;
    procedure Resize; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    { What is behind everything, but before the sky and the ground }
    procedure DrawBehind(Painter: TScenePainter); virtual;
    procedure DrawScene(Painter: TScenePainter); virtual;
    { False keeps the eye where it is. Then the picture can only be moved and enlarged. }
    function CanTurn: Boolean; virtual;
    { After every change of the camera, before OnCameraChange }
    procedure CameraMoved; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Call this after changing Camera, which does not tell the view. }
    procedure CameraChanged;
    { What is seen at a place: what OnPick finds, else the ground, else a point that is as
      far away as the target of the camera }
    function PickPoint(X, Y: Integer): TVector3;
    { Shows as large as possible what is in a part of the picture }
    procedure ZoomWindow(X1, Y1, X2, Y2: Integer);
    { Goes on with the walk of the mouse, as the timer does }
    procedure WalkFor(Seconds: Double);
    { Remembers where the camera is for PreviousCamera. The mouse and the methods of the view do
      this themselves, so it is only for a program that moves Camera. Call it before. }
    procedure KeepCamera;
    procedure ForgetCameras;
    { Puts the camera where it is in Cameras, with what was seen before, and keeps there where
      it was here. New Cameras leave it, and nothing was seen before then. }
    procedure ExchangeCameras(Cameras: TSceneCameras);
    { Back to what was seen before, and forward again. They return False when there is nothing. }
    function PreviousCamera: Boolean;
    function NextCamera: Boolean;
    function HasPreviousCamera: Boolean;
    function HasNextCamera: Boolean;
    { Shows everything in Bounds }
    procedure ZoomExtents;
    { The same as a part of a larger change, after KeepCamera }
    procedure FitBounds;
    { Along the axes at AxesPlace }
    procedure SetStandardView(View: TStandardView);
    { Draws the scene once more into a bitmap. Returns False when it cannot be drawn. }
    function CopyTo(Bitmap: TBitmap): Boolean; overload;
    { The same with another size, up to MaxPictureSide pixels wide and high }
    function CopyTo(Bitmap: TBitmap; Width, Height: Integer): Boolean; overload;
    { Lines and letters are LineScale times as thick and as large as in the view then. }
    function CopyTo(Bitmap: TBitmap; Width, Height: Integer; LineScale: Double): Boolean;
      overload;
    property Camera: TCamera3D read FCamera;
    { Where the axes are. X, Y and Z have the length 1. }
    property AxesPlace: TPlace3 read FAxesPlace write SetAxesPlace;
    { The space that the scene takes. Things outside of it can be cut off. }
    property Bounds: TBox3 read FBounds write FBounds;
    { Whether the user is turning, moving or enlarging the picture right now }
    property Dragging: TSceneNavigation read FDragging;
    { How high the eye is above the floor for snStand. Changing it also lifts the eye now while
      the user looks around or walks. }
    property EyeHeight: Double read GetEyeHeight write SetEyeHeight;
    { Why nothing is drawn }
    property Error: string read FError;
  published
    property Align;
    property Anchors;
    property Enabled;
    property FieldOfView: Double read GetFieldOfView write SetFieldOfView stored IsFieldOfViewStored;
    property GroundColor: TColor index 0 read FGroundColor write SetBackColor default $00C9C1BF;
    { In percent: how much of the horizon is in the ground where it ends }
    property GroundHaze: Integer read FGroundHaze write SetGroundHaze default 0;
    property HorizonColor: TColor index 1 read FHorizonColor write SetBackColor default $00F8EADC;
    property Navigation: TSceneNavigation read FNavigation write SetNavigation default snNone;
    property ParentShowHint;
    property Projection: TProjectionKind read GetProjection write SetProjection default pkPerspective;
    property ShowAxes: Boolean read FShowAxes write SetShowAxes default True;
    property ShowHint;
    property ShowSky: Boolean read FShowSky write SetShowSky default True;
    property SkyColor: TColor index 2 read FSkyColor write SetBackColor default $00DDA868;
    property TabOrder;
    property TabStop default True;
    property Visible;
    property OnCameraChange: TNotifyEvent read FOnCameraChange write FOnCameraChange;
    property OnClick;
    property OnDblClick;
    property OnDrawScene: TSceneDrawEvent read FOnDrawScene write FOnDrawScene;
    property OnEnter;
    property OnExit;
    property OnKeyDown;
    property OnKeyPress;
    property OnKeyUp;
    property OnMouseDown;
    property OnMouseEnter;
    property OnMouseLeave;
    property OnMouseMove;
    property OnMouseUp;
    property OnMouseWheel;
    { After the view itself went on with another navigation }
    property OnNavigationChange: TNotifyEvent read FOnNavigationChange write FOnNavigationChange;
    property OnPick: TScenePickEvent read FOnPick write FOnPick;
    property OnResize;
  end;

implementation

const
  DefaultFieldOfView = 35;
  { Degrees that the picture turns by for each pixel }
  TurnSpeed = 0.35;
  { The same for turning the head }
  LookSpeed = 0.15;
  { For each pixel and second: parts of the eye height, and degrees }
  WalkSpeed = 0.008;
  WalkTurn = 0.2;
  RunFactor = 3;
{$ifdef WINDOWS}
  { Without a Command key }
  RunKeys = [ssAlt];
  WallKey = ssCtrl;
{$else}
  RunKeys = [ssAlt, ssCtrl];
  WallKey = ssCommand;
{$endif}
  { Pixels around the place that was pressed where nobody walks }
  StillReach = 4;
  { The mouse has to go farther than this for a box or a look. }
  BoxReach = 4;
  MostKept = 100;
  { Milliseconds between two turns of the wheel that belong together }
  WheelPause = 1000;
  RedAxis = TColor($002828C8);
  GreenAxis = TColor($0028A028);
  BlueAxis = TColor($00C83C28);

constructor TSceneView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FCamera := TCamera3D.Create;
  FAxes := TSceneLines.Create;
  FAxesPlace := NoPlace3;
  FWalker := TWalker.Create(FCamera, MeetScene);
  FKeptAt := -1;
  FGroundColor := $00C9C1BF;
  FHorizonColor := $00F8EADC;
  FSkyColor := $00DDA868;
  FShowAxes := True;
  FShowSky := True;
  TabStop := True;
  SetBounds(Left, Top, 320, 240);
end;

destructor TSceneView.Destroy;
begin
  { The widget goes first, because the painter needs its context. }
  DestroyWidget;
  DropKept(0);
  FWalker.Free;
  FAxes.Free;
  FCamera.Free;
  inherited Destroy;
end;

{ The designer draws the controls of a form itself, so it gets an ordinary one. }
function TSceneView.WidgetKind: TWidgetKind;
begin
  if csDesigning in ComponentState then
    Result := wkCustom
  else
    Result := wkScene;
end;

procedure TSceneView.DestroyWidget;
begin
  if HandleAllocated then
    DropPainter;
  inherited DestroyWidget;
end;

procedure TSceneView.DropPainter;
var
  W, H, Generation: Integer;
begin
  if FPainter = nil then Exit;
  if not Widget.BeginScene(W, H, Generation) or (Generation <> FGeneration) then
    FPainter.Abandon;
  FreeAndNil(FPainter);
end;

function TSceneView.AxesReach: Double;
begin
  { They go on to where they cannot be told from the horizon. Some cameras look at a point that
    is kilometers behind everything, but what is seen of the axes depends on the eye. }
  Result := FCamera.Distance * 100 + Length3(Sub3(FCamera.Target, FAxesPlace.Origin));
  if FCamera.Projection = pkPerspective then
    Result := Min(Result, Max(Length3(Sub3(FCamera.Eye, FAxesPlace.Origin)), 1) * 100);
end;

{ With perspective most steps of the depth buffer are near the eye. Without it they are all of
  the same size, and too large if they had to reach to the ends of the axes. }
procedure TSceneView.PrepareCamera;
const
  { In radii of the model, for what is around it }
  Around = 4;
var
  Box: TBox3;
  Reach: Double;
begin
  FCamera.SetViewSize(ClientWidth, ClientHeight);
  Reach := AxesReach;
  Box := FBounds;
  if Box.Filled and (FCamera.Projection = pkParallel) then
    Reach := Min(Reach, Length3(Box.Center) + Box.Radius * Around);
  Box.Include(Sub3(FAxesPlace.Origin, Vector3(Reach, Reach, Reach)));
  Box.Include(Add3(FAxesPlace.Origin, Vector3(Reach, Reach, Reach)));
  FCamera.FitDepth(Box, FBounds);
end;

procedure TSceneView.DrawAxes;
var
  Reach: Double;

  procedure Axis(const Way: TVector3; Color: TColor);
  begin
    FAxes.AddLine(FAxesPlace.Origin, Add3(FAxesPlace.Origin, Scale3(Way, Reach)), Color, 1.2);
    FAxes.AddLine(FAxesPlace.Origin, Sub3(FAxesPlace.Origin, Scale3(Way, Reach)), Color, 1.2,
      lpDotted);
  end;

begin
  Reach := AxesReach;
  FAxes.Clear;
  Axis(FAxesPlace.X, RedAxis);
  Axis(FAxesPlace.Y, GreenAxis);
  Axis(FAxesPlace.Z, BlueAxis);
  FPainter.DrawLines(FAxes);
end;

procedure TSceneView.DrawDrag;
const
  Ink = TColor($00202020);
  Arm = 8;

  procedure Line(X1, Y1, X2, Y2: Double);
  begin
    FAxes.AddLine(FCamera.OnGlass(X1, Y1), FCamera.OnGlass(X2, Y2), Ink, 1);
  end;

begin
  FAxes.Clear;
  case FDragging of
    snWindow:
      begin
        Line(FDownX, FDownY, FLastX, FDownY);
        Line(FLastX, FDownY, FLastX, FLastY);
        Line(FLastX, FLastY, FDownX, FLastY);
        Line(FDownX, FLastY, FDownX, FDownY);
      end;
    snWalk:
      begin
        Line(FDownX - Arm, FDownY, FDownX + Arm, FDownY);
        Line(FDownX, FDownY - Arm, FDownX, FDownY + Arm);
      end;
    snStand: Line(FDownX, FDownY, FLastX, FLastY);
  end;
  FPainter.DrawLines(FAxes);
end;

function TSceneView.Draw(Bitmap: TBitmap; Width, Height: Integer;
  LineScale: Double): Boolean;
var
  W, H, Generation: Integer;
  PixelScale: Double;
  Background: TSceneBackground;
begin
  Result := False;
  if (FError <> '') or not HandleAllocated or
    not Widget.BeginScene(W, H, Generation) then Exit;
  try
    if (FPainter <> nil) and (Generation <> FGeneration) then
    begin
      FPainter.Abandon;
      FreeAndNil(FPainter);
    end;
    if FPainter = nil then
    begin
      FPainter := TScenePainter.Create;
      FGeneration := Generation;
    end;
  except
    { It would fail each time again. }
    on E: ESceneError do
    begin
      FError := E.Message;
      Exit;
    end;
  end;
  PrepareCamera;
  PixelScale := W / Max(1, ClientWidth);
  if Width > 0 then
  begin
    if not FPainter.BeginCanvas(Width, Height) then
    begin
      Widget.EndScene;
      Exit;
    end;
    { As high as the view is, with more or less at the sides. Lines and letters stay as
      large as they look there. }
    W := Width;
    H := Height;
    PixelScale := H / Max(1, ClientHeight) * LineScale;
    FCamera.SetViewSize(Round(W / PixelScale), Round(H / PixelScale));
  end;
  FPainter.BeginPicture(FCamera, W, H, PixelScale);
  try
    Background.SkyColor := FSkyColor;
    Background.HorizonColor := FHorizonColor;
    Background.GroundColor := FGroundColor;
    Background.GroundHaze := FGroundHaze / 100;
    Background.ShowSky := FShowSky;
    FPainter.DrawBackground(Background);
    DrawBehind(FPainter);
    if FShowAxes then
      DrawAxes;
    DrawScene(FPainter);
    if (Width = 0) and (FDragging in [snWindow, snWalk, snStand]) then
      DrawDrag;
    if (Bitmap <> nil) and (Width = 0) then
      FPainter.CopyTo(Bitmap);
  finally
    if Width > 0 then
    begin
      FPainter.EndCanvas(Bitmap);
      FCamera.SetViewSize(ClientWidth, ClientHeight);
      { Nothing was drawn into the window. }
      Invalidate;
    end;
    FPainter.EndPicture;
    Widget.EndScene;
  end;
  Result := True;
end;

procedure TSceneView.DrawBehind(Painter: TScenePainter);
begin
end;

procedure TSceneView.DrawScene(Painter: TScenePainter);
begin
  if Assigned(FOnDrawScene) then
    FOnDrawScene(Self, Painter);
end;

function TSceneView.CopyTo(Bitmap: TBitmap): Boolean;
begin
  Result := Draw(Bitmap);
end;

function TSceneView.CopyTo(Bitmap: TBitmap; Width, Height: Integer): Boolean;
begin
  Result := CopyTo(Bitmap, Width, Height, 1);
end;

function TSceneView.CopyTo(Bitmap: TBitmap; Width, Height: Integer;
  LineScale: Double): Boolean;
begin
  Result := (Width > 0) and (Height > 0) and (LineScale > 0) and
    Draw(Bitmap, Width, Height, LineScale);
end;

procedure TSceneView.PaintOn(Context: TGraphicsContext);
begin
  if (csDesigning in ComponentState) or not Draw(nil) then
    inherited PaintOn(Context);
end;

{ In the designer, and when there is no OpenGL }
procedure TSceneView.Paint;
var
  R: TRect;
  Y: Integer;
begin
  R := ClientRect;
  Y := R.Bottom div 3;
  Canvas.Brush.Color := FGroundColor;
  Canvas.FillRect(R);
  if FShowSky then
  begin
    Canvas.Brush.Color := FHorizonColor;
    Canvas.FillRect(Rect(0, 0, R.Right, Y));
  end;
  if FShowAxes then
  begin
    Canvas.Pen.Color := BlueAxis;
    Canvas.MoveTo(R.Right div 3, Y * 2);
    Canvas.LineTo(R.Right div 3, 0);
    Canvas.Pen.Color := RedAxis;
    Canvas.MoveTo(R.Right div 3, Y * 2);
    Canvas.LineTo(R.Right, Y * 2 + R.Bottom div 6);
    Canvas.Pen.Color := GreenAxis;
    Canvas.MoveTo(R.Right div 3, Y * 2);
    Canvas.LineTo(R.Right, Y);
  end;
  if FError <> '' then
  begin
    Canvas.Brush.Style := bsClear;
    Canvas.TextOut(8, 8, FError);
  end;
end;

procedure TSceneView.Resize;
begin
  FCamera.SetViewSize(ClientWidth, ClientHeight);
  inherited Resize;
end;

function TSceneView.CanTurn: Boolean;
begin
  Result := True;
end;

procedure TSceneView.CameraMoved;
begin
end;

procedure TSceneView.CameraChanged;
begin
  Invalidate;
  CameraMoved;
  if Assigned(FOnCameraChange) then
    FOnCameraChange(Self);
end;

function TSceneView.PickScene(X, Y: Integer; out Point: TVector3): Boolean;
begin
  FCamera.SetViewSize(ClientWidth, ClientHeight);
  Point := Vector3(0, 0, 0);
  Result := False;
  if Assigned(FOnPick) then
    FOnPick(Self, FCamera.RayAt(X, Y), Point, Result);
end;

function TSceneView.PickPoint(X, Y: Integer): TVector3;
var
  Ray: TRay3;
  Way: Double;
begin
  if PickScene(X, Y, Result) then Exit;
  Ray := FCamera.RayAt(X, Y);
  { Not the ground near the horizon, which is much too far away }
  if RayMeetsPlane(Ray, Vector3(0, 0, 0), Vector3(0, 0, 1), Way) and
    (Way < FCamera.Distance * 5) then
    Exit(PointOnRay(Ray, Way));
  Result := PointOnRay(Ray, FCamera.Distance / Max(0.1, Dot3(Ray.Direction, FCamera.Forward)));
end;

function TSceneView.MeetScene(const Ray: TRay3; out Way: Double): Boolean;
var
  P: TVector3;
begin
  Result := False;
  Way := 0;
  P := Ray.Origin;
  if Assigned(FOnPick) then
    FOnPick(Self, Ray, P, Result);
  if Result then
    Way := Dot3(Sub3(P, Ray.Origin), Ray.Direction);
end;

procedure TSceneView.ZoomWindow(X1, Y1, X2, Y2: Integer);
const
  Steps = 4;
var
  I, J: Integer;
  X, Y: Double;
  P, Point: TVector3;
begin
  if (X1 = X2) or (Y1 = Y2) then Exit;
  KeepCamera;
  X := (X1 + X2) / 2;
  Y := (Y1 + Y2) / 2;
  if not PickScene(Round(X), Round(Y), Point) then
  begin
    { The middle can be a hole. Then it is about what is nearest around it. }
    Point := PickPoint(Round(X), Round(Y));
    for I := 0 to Steps do
      for J := 0 to Steps do
        if PickScene(X1 + (X2 - X1) * I div Steps, Y1 + (Y2 - Y1) * J div Steps, P) and
          (FCamera.DepthOf(P) < FCamera.DepthOf(Point)) then
          Point := P;
    Point := PointOnRay(FCamera.RayAt(X, Y), FCamera.DepthOf(Point) /
      Max(0.1, Dot3(FCamera.RayAt(X, Y).Direction, FCamera.Forward)));
  end;
  FCamera.Pan(X, Y, ClientWidth / 2, ClientHeight / 2, Point);
  FCamera.Zoom(Min(ClientWidth / Abs(X2 - X1), ClientHeight / Abs(Y2 - Y1)), Point);
  CameraChanged;
end;

{ What was seen before }

procedure TSceneView.DropKept(From: Integer);
var
  I: Integer;
begin
  for I := From to High(FKept) do FKept[I].Free;
  if From < Length(FKept) then SetLength(FKept, From);
end;

procedure TSceneView.KeepCamera;
begin
  if (FKeptAt >= 0) and FKept[FKeptAt].SameAs(FCamera) then Exit;
  DropKept(FKeptAt + 1);
  if Length(FKept) = MostKept then
  begin
    FKept[0].Free;
    Delete(FKept, 0, 1);
  end;
  SetLength(FKept, Length(FKept) + 1);
  FKeptAt := High(FKept);
  FKept[FKeptAt] := TCamera3D.Create;
  FKept[FKeptAt].Assign(FCamera);
end;

procedure TSceneView.ForgetCameras;
begin
  DropKept(0);
  FKeptAt := -1;
end;

destructor TSceneCameras.Destroy;
var
  I: Integer;
begin
  for I := 0 to High(FKept) do FKept[I].Free;
  FCamera.Free;
  inherited Destroy;
end;

procedure TSceneView.ExchangeCameras(Cameras: TSceneCameras);
var
  Old: TCamera3D;
  Kept: TKeptCameras;
  At: Integer;
begin
  StopDragging;
  Old := TCamera3D.Create;
  Old.Assign(FCamera);
  Kept := FKept;
  At := FKeptAt;
  FKept := Cameras.FKept;
  FKeptAt := Cameras.FKeptAt;
  if Cameras.FCamera = nil then
    FKeptAt := -1
  else
    FCamera.Assign(Cameras.FCamera);
  Cameras.FCamera.Free;
  Cameras.FCamera := Old;
  Cameras.FKept := Kept;
  Cameras.FKeptAt := At;
  FCamera.SetViewSize(ClientWidth, ClientHeight);
  CameraChanged;
end;

procedure TSceneView.ShowKept(Index: Integer);
begin
  StopDragging;
  FKeptAt := Index;
  FCamera.Assign(FKept[Index]);
  FCamera.SetViewSize(ClientWidth, ClientHeight);
  CameraChanged;
end;

function TSceneView.HasPreviousCamera: Boolean;
begin
  Result := (FKeptAt > 0) or (FKeptAt = 0) and not FKept[0].SameAs(FCamera);
end;

function TSceneView.HasNextCamera: Boolean;
begin
  Result := (FKeptAt < High(FKept)) and FKept[FKeptAt].SameAs(FCamera);
end;

function TSceneView.PreviousCamera: Boolean;
begin
  Result := HasPreviousCamera;
  if not Result then Exit;
  KeepCamera;
  ShowKept(FKeptAt - 1);
end;

function TSceneView.NextCamera: Boolean;
begin
  Result := HasNextCamera;
  if Result then
    ShowKept(FKeptAt + 1);
end;

{ Walking }

function TSceneView.GetEyeHeight: Double;
begin
  Result := FWalker.EyeHeight;
end;

procedure TSceneView.SetAxesPlace(const Value: TPlace3);
begin
  FAxesPlace := Value;
  if FShowAxes then Invalidate;
end;

procedure TSceneView.SetEyeHeight(Value: Double);
begin
  if Value <= 0 then Exit;
  FWalker.EyeHeight := Value;
  if not (FNavigation in [snLook, snWalk]) then Exit;
  FWalker.Start;
  KeepCamera;
  FCamera.MoveBy(Vector3(0, 0, Value - FWalker.Above));
  FWalker.Start;
  CameraChanged;
end;

procedure TSceneView.TimerTick(Sender: TObject);
var
  Now: QWord;
begin
  Now := GetTickCount64;
  { After a pause of the program it does not jump. }
  WalkFor(Min(Now - FLastStep, 100) / 1000);
  FLastStep := Now;
end;

procedure TSceneView.WalkFor(Seconds: Double);
var
  X, Y, Length: Double;

  function Far(Pixels: Integer): Double;
  begin
    Result := Sign(Pixels) * Max(0, Abs(Pixels) - StillReach);
  end;

begin
  if FDragging <> snWalk then Exit;
  X := Far(FLastX - FDownX) * Seconds;
  Y := Far(FDownY - FLastY) * Seconds;
  if (X = 0) and (Y = 0) then Exit;
  Length := WalkSpeed * FWalker.EyeHeight;
  if FShift * RunKeys <> [] then Length := Length * RunFactor;
  if ssShift in FShift then
    FWalker.Float(X * Length, Y * Length)
  else
  begin
    if X <> 0 then FCamera.Orbit(-X * WalkTurn, 0, FCamera.Eye);
    if Y <> 0 then FWalker.Go(Y * Length, WallKey in FShift);
  end;
  CameraChanged;
end;

procedure TSceneView.StopDragging;
begin
  FDragging := snNone;
  if FTimer <> nil then FTimer.Enabled := False;
end;

procedure TSceneView.ZoomExtents;
begin
  KeepCamera;
  FitBounds;
end;

procedure TSceneView.FitBounds;
begin
  FCamera.SetViewSize(ClientWidth, ClientHeight);
  FCamera.ZoomExtents(FBounds);
  CameraChanged;
end;

procedure TSceneView.SetStandardView(View: TStandardView);
begin
  KeepCamera;
  FCamera.SetStandardView(View, FAxesPlace);
  if FBounds.Filled then
    FitBounds
  else
    CameraChanged;
end;

procedure TSceneView.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  Kind: TSceneNavigation;
  Point: TVector3;
begin
  Kind := snNone;
  if Button = mbMiddle then
  begin
    Kind := snOrbit;
    if ssShift in Shift then Kind := snPan;
  end
  else if Button = mbLeft then
  begin
    Kind := FNavigation;
    if (Kind = snOrbit) and (ssShift in Shift) then Kind := snPan;
  end;
  if not CanTurn then
    if Kind = snOrbit then
      Kind := snPan
    else if Kind in [snLook, snWalk, snStand] then
      Kind := snNone;
  if CanFocus then SetFocus;
  if (Kind <> snNone) and (FDragging = snNone) then
  begin
    { The box and the point to stand on only change something at the end. }
    if not (Kind in [snWindow, snStand]) then KeepCamera;
    FDragging := Kind;
    FDragButton := Button;
    FShift := Shift;
    FDownX := X;
    FDownY := Y;
    FLastX := X;
    FLastY := Y;
    FAnchor := PickPoint(X, Y);
    { Around a place of the scene, or else around all of it. Around the ground far behind
      it the scene would soon be out of the picture. }
    if (Kind = snOrbit) and FBounds.Filled and not PickScene(X, Y, Point) then
      FAnchor := FBounds.Center;
    { With two clicks the point goes to the middle. }
    if (Kind in [snOrbit, snPan]) and (ssDouble in Shift) then
    begin
      FCamera.Pan(X, Y, ClientWidth / 2, ClientHeight / 2, PickPoint(X, Y));
      CameraChanged;
    end;
    { There is no walking in a picture without perspective. }
    if Kind in [snLook, snWalk] then FCamera.Projection := pkPerspective;
    if Kind = snWalk then
    begin
      FWalker.Start;
      if FTimer = nil then
      begin
        FTimer := TTimer.Create(Self);
        FTimer.Enabled := False;
        FTimer.Interval := 16;
        FTimer.OnTimer := TimerTick;
      end;
      FLastStep := GetTickCount64;
      FTimer.Enabled := True;
    end;
  end;
  inherited MouseDown(Button, Shift, X, Y);
end;

procedure TSceneView.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  FShift := Shift;
  if (FDragging <> snNone) and ((X <> FLastX) or (Y <> FLastY)) then
  begin
    case FDragging of
      snOrbit:
        if ssAlt in Shift then
          FCamera.Roll((FLastX - X) * TurnSpeed, (FLastY - Y) * TurnSpeed, FAnchor)
        else
          FCamera.Orbit((FLastX - X) * TurnSpeed, (FLastY - Y) * TurnSpeed, FAnchor);
      snPan: FCamera.Pan(FLastX, FLastY, X, Y, FAnchor);
      snZoom:
        if (ssShift in Shift) and CanTurn then
          FCamera.FieldOfView := FCamera.FieldOfView * Power(1.005, Y - FLastY)
        else
          FCamera.Zoom(Power(1.01, FLastY - Y), FCamera.Target);
      snLook: FCamera.Orbit((FLastX - X) * LookSpeed, (FLastY - Y) * LookSpeed, FCamera.Eye);
    end;
    FLastX := X;
    FLastY := Y;
    if FDragging in [snOrbit..snZoom, snLook] then
      CameraChanged
    else
      Invalidate;
  end;
  inherited MouseMove(Shift, X, Y);
end;

procedure TSceneView.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  Kind: TSceneNavigation;
  Moved: Boolean;
  Target: TVector3;
begin
  if Button = FDragButton then
  begin
    Kind := FDragging;
    StopDragging;
    Moved := (Abs(X - FDownX) > BoxReach) or (Abs(Y - FDownY) > BoxReach);
    if (Kind = snWindow) and Moved then
      ZoomWindow(FDownX, FDownY, X, Y);
    if Kind = snStand then
    begin
      Target := PickPoint(X, Y);
      KeepCamera;
      FCamera.Projection := pkPerspective;
      if Moved then
        FWalker.StandAndLook(FAnchor, Target)
      else
        FWalker.Stand(FAnchor);
      FNavigation := snLook;
      CameraChanged;
      if Assigned(FOnNavigationChange) then FOnNavigationChange(Self);
    end;
    if Kind in [snWindow, snWalk] then Invalidate;
  end;
  inherited MouseUp(Button, Shift, X, Y);
end;

function TSceneView.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
  MousePos: TPoint): Boolean;
begin
  Result := inherited DoMouseWheel(Shift, WheelDelta, MousePos);
  if Result then Exit;
  Result := True;
  { The wheel to the side. Without a wheel that is only the fingers not going straight. }
  if (ssShift in Shift) and not (ssCtrl in Shift) then Exit;
  MousePos := ScreenToClient(MousePos);
  if GetTickCount64 - FLastWheel > WheelPause then KeepCamera;
  FLastWheel := GetTickCount64;
  FCamera.Zoom(Power(1.15, WheelDelta / 120), PickPoint(MousePos.X, MousePos.Y));
  CameraChanged;
end;

function TSceneView.GetFieldOfView: Double;
begin
  Result := FCamera.FieldOfView;
end;

function TSceneView.IsFieldOfViewStored: Boolean;
begin
  Result := FCamera.FieldOfView <> DefaultFieldOfView;
end;

procedure TSceneView.SetFieldOfView(Value: Double);
begin
  if not (csLoading in ComponentState) then KeepCamera;
  FCamera.FieldOfView := Value;
  CameraChanged;
end;

function TSceneView.GetProjection: TProjectionKind;
begin
  Result := FCamera.Projection;
end;

procedure TSceneView.SetProjection(Value: TProjectionKind);
begin
  if Value = FCamera.Projection then Exit;
  FCamera.Projection := Value;
  CameraChanged;
end;

procedure TSceneView.SetNavigation(Value: TSceneNavigation);
begin
  FNavigation := Value;
end;

procedure TSceneView.SetShowAxes(Value: Boolean);
begin
  FShowAxes := Value;
  Invalidate;
end;

procedure TSceneView.SetGroundHaze(Value: Integer);
begin
  FGroundHaze := EnsureRange(Value, 0, 100);
  Invalidate;
end;

procedure TSceneView.SetShowSky(Value: Boolean);
begin
  FShowSky := Value;
  Invalidate;
end;

procedure TSceneView.SetBackColor(Index: Integer; Value: TColor);
begin
  case Index of
    0: FGroundColor := Value;
    1: FHorizonColor := Value;
    2: FSkyColor := Value;
  end;
  Invalidate;
end;

initialization
  RegisterClasses([TSceneView]);
end.
