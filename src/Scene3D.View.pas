{ A control that shows a scene in space, with a sky, the ground and the three axes. The user
  turns, moves and enlarges the picture with the mouse, and the program draws what is in it. }
unit Scene3D.View;

{$mode delphi}{$H+}

interface

uses
  Types, SysUtils, Classes, Math, System.UITypes, Vcl.Backend, Vcl.Graphics, Vcl.Controls,
  Scene3D.Geometry, Scene3D.Painter;

type
  { What dragging with the left button does. The middle button always turns, and moves
    together with Shift. }
  TSceneNavigation = (snNone, snOrbit, snPan, snZoom);

  TSceneDrawEvent = procedure(Sender: TObject; Painter: TScenePainter) of object;
  { Finds what is seen at a place, for the point that the picture turns around or gets
    closer to }
  TScenePickEvent = procedure(Sender: TObject; const Ray: TRay3; var Point: TVector3;
    var Found: Boolean) of object;

  TSceneView = class(TCustomControl)
  private
    FAnchor: TVector3;
    FAxes: TSceneLines;
    FBounds: TBox3;
    FCamera: TCamera3D;
    FDragging: TSceneNavigation;
    FDragButton: TMouseButton;
    FError: string;
    FGeneration: Integer;
    FGroundColor, FHorizonColor, FSkyColor: TColor;
    FLastX, FLastY: Integer;
    FNavigation: TSceneNavigation;
    FPainter: TScenePainter;
    FShowAxes, FShowSky: Boolean;
    FGroundHaze: Integer;
    FOnCameraChange: TNotifyEvent;
    FOnDrawScene: TSceneDrawEvent;
    FOnPick: TScenePickEvent;
    function GetFieldOfView: Double;
    function GetProjection: TProjectionKind;
    function IsFieldOfViewStored: Boolean;
    procedure SetBackColor(Index: Integer; Value: TColor);
    procedure SetFieldOfView(Value: Double);
    procedure SetNavigation(Value: TSceneNavigation);
    procedure SetProjection(Value: TProjectionKind);
    procedure SetShowAxes(Value: Boolean);
    procedure SetShowSky(Value: Boolean);
    procedure SetGroundHaze(Value: Integer);
    { Without a size it is that of the control. }
    function Draw(Bitmap: TBitmap; Width: Integer = 0; Height: Integer = 0): Boolean;
    procedure DrawAxes;
    procedure DropPainter;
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
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Call this after changing Camera, which does not tell the view. }
    procedure CameraChanged;
    { What is seen at a place: what OnPick finds, else the ground, else a point that is as
      far away as the target of the camera }
    function PickPoint(X, Y: Integer): TVector3;
    { Shows everything in Bounds }
    procedure ZoomExtents;
    procedure SetStandardView(View: TStandardView);
    { Draws the scene once more into a bitmap. Returns False when it cannot be drawn. }
    function CopyTo(Bitmap: TBitmap): Boolean; overload;
    { The same with another size, up to MaxPictureSide pixels wide and high }
    function CopyTo(Bitmap: TBitmap; Width, Height: Integer): Boolean; overload;
    property Camera: TCamera3D read FCamera;
    { The space that the scene takes. Things outside of it can be cut off. }
    property Bounds: TBox3 read FBounds write FBounds;
    { Whether the user is turning, moving or enlarging the picture right now }
    property Dragging: TSceneNavigation read FDragging;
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
    property OnPick: TScenePickEvent read FOnPick write FOnPick;
    property OnResize;
  end;

implementation

const
  DefaultFieldOfView = 35;
  { Degrees that the picture turns by for each pixel }
  TurnSpeed = 0.35;
  RedAxis = TColor($002828C8);
  GreenAxis = TColor($0028A028);
  BlueAxis = TColor($00C83C28);

constructor TSceneView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FCamera := TCamera3D.Create;
  FAxes := TSceneLines.Create;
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
  Result := FCamera.Distance * 100 + Length3(FCamera.Target);
  if FCamera.Projection = pkPerspective then
    Result := Min(Result, Max(Length3(FCamera.Eye), 1) * 100);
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
  Box.Include(Vector3(-Reach, -Reach, -Reach));
  Box.Include(Vector3(Reach, Reach, Reach));
  FCamera.FitDepth(Box, FBounds);
end;

procedure TSceneView.DrawAxes;
var
  Reach: Double;

  procedure Axis(const Way: TVector3; Color: TColor);
  begin
    FAxes.AddLine(Vector3(0, 0, 0), Scale3(Way, Reach), Color, 1.2);
    FAxes.AddLine(Vector3(0, 0, 0), Scale3(Way, -Reach), Color, 1.2, lpDotted);
  end;

begin
  Reach := AxesReach;
  FAxes.Clear;
  Axis(Vector3(1, 0, 0), RedAxis);
  Axis(Vector3(0, 1, 0), GreenAxis);
  Axis(Vector3(0, 0, 1), BlueAxis);
  FPainter.DrawLines(FAxes);
end;

function TSceneView.Draw(Bitmap: TBitmap; Width, Height: Integer): Boolean;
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
    PixelScale := H / Max(1, ClientHeight);
    FCamera.SetViewSize(Round(W / PixelScale), ClientHeight);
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
  Result := (Width > 0) and (Height > 0) and Draw(Bitmap, Width, Height);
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

procedure TSceneView.CameraChanged;
begin
  Invalidate;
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

procedure TSceneView.ZoomExtents;
begin
  FCamera.SetViewSize(ClientWidth, ClientHeight);
  FCamera.ZoomExtents(FBounds);
  CameraChanged;
end;

procedure TSceneView.SetStandardView(View: TStandardView);
begin
  FCamera.SetStandardView(View);
  if FBounds.Filled then
    ZoomExtents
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
  if CanFocus then SetFocus;
  if (Kind <> snNone) and (FDragging = snNone) then
  begin
    FDragging := Kind;
    FDragButton := Button;
    FLastX := X;
    FLastY := Y;
    FAnchor := PickPoint(X, Y);
    { Around a place of the scene, or else around all of it. Around the ground far behind
      it the scene would soon be out of the picture. }
    if (Kind = snOrbit) and FBounds.Filled and not PickScene(X, Y, Point) then
      FAnchor := FBounds.Center;
  end;
  inherited MouseDown(Button, Shift, X, Y);
end;

procedure TSceneView.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  if (FDragging <> snNone) and ((X <> FLastX) or (Y <> FLastY)) then
  begin
    case FDragging of
      snOrbit: FCamera.Orbit((FLastX - X) * TurnSpeed, (FLastY - Y) * TurnSpeed, FAnchor);
      snPan: FCamera.Pan(FLastX, FLastY, X, Y, FAnchor);
      snZoom: FCamera.Zoom(Power(1.01, FLastY - Y), FCamera.Target);
    end;
    FLastX := X;
    FLastY := Y;
    CameraChanged;
  end;
  inherited MouseMove(Shift, X, Y);
end;

procedure TSceneView.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if Button = FDragButton then
    FDragging := snNone;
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
