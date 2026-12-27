{ Tests of the camera, and of the control that shows a scene in space. What is drawn is
  looked at too when there is the library OSMesa, which draws without a screen. Build with
  VCL_HEADLESS defined; see tests/run.sh.
  Usage: Scene3DTests <directory for pictures> }
program Scene3DTests;

uses
  Types, SysUtils, Classes, Math, System.UITypes, Vcl.Backend, Vcl.Backend.Headless,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Imaging.pngimage, Scene3D.Geometry,
  Scene3D.Order, Scene3D.Painter, Scene3D.View, Scene3D.Light, Scene3D.Exr, ExrFiles, base64, OffscreenScene;

var
  Failures, Checks: Integer;
  CurrentTest: string;

procedure Check(Condition: Boolean; const What: string);
begin
  Inc(Checks);
  if Condition then Exit;
  Inc(Failures);
  WriteLn('FAILED ', CurrentTest, ': ', What);
end;

procedure CheckNear(Expected, Actual, Tolerance: Double; const What: string);
begin
  Check(Abs(Expected - Actual) <= Tolerance,
    Format('%s: expected %.6g, got %.6g', [What, Expected, Actual]));
end;

procedure CheckPoint(const Expected, Actual: TVector3; const What: string);
begin
  Check(Length3(Sub3(Expected, Actual)) < 1e-6, Format('%s: expected %.4f %.4f %.4f, got %.4f %.4f %.4f',
    [What, Expected.X, Expected.Y, Expected.Z, Actual.X, Actual.Y, Actual.Z]));
end;

{ The camera }

function NewCamera: TCamera3D;
begin
  Result := TCamera3D.Create;
  Result.SetViewSize(800, 600);
  Result.LookAt(Vector3(3000, -8000, 4000), Vector3(500, 300, 200));
end;

procedure TestProjection;
var
  Camera: TCamera3D;
  Kind: TProjectionKind;
  P: TVector3;
  Ray: TRay3;
  Matrix: TMatrix4;
  X, Y, W: Double;
begin
  CurrentTest := 'Projection';
  Camera := NewCamera;
  try
    for Kind := pkPerspective to pkParallel do
    begin
      Camera.Projection := Kind;
      Check(Camera.Project(Camera.Target, X, Y), 'the target is seen');
      CheckNear(400, X, 1e-6, 'target X');
      CheckNear(300, Y, 1e-6, 'target Y');
      P := Vector3(1200, 900, 700);
      Camera.Project(P, X, Y);
      Ray := Camera.RayAt(X, Y);
      CheckPoint(P, PointOnRay(Ray, Dot3(Sub3(P, Ray.Origin), Ray.Direction)), 'a ray leads back');
      { The graphics card gets the same place. }
      Matrix := Camera.RelativeMatrix;
      P := Sub3(P, Camera.Eye);
      W := Matrix[3] * P.X + Matrix[7] * P.Y + Matrix[11] * P.Z + Matrix[15];
      CheckNear(X, ((Matrix[0] * P.X + Matrix[4] * P.Y + Matrix[8] * P.Z + Matrix[12]) / W + 1) * 400,
        0.01, 'matrix X');
      CheckNear(Y, (1 - (Matrix[1] * P.X + Matrix[5] * P.Y + Matrix[9] * P.Z + Matrix[13]) / W) * 300,
        0.01, 'matrix Y');
    end;
    Camera.Projection := pkPerspective;
    Check(not Camera.Project(Vector3(4000, -12000, 6000), X, Y), 'nothing behind the camera');
  finally
    Camera.Free;
  end;
end;

{ Two-point perspective, a frame of its own, and a part of a larger picture }
procedure TestShift;
var
  Camera: TCamera3D;
  P: TVector3;
  X1, Y1, X2, Y2, Left, Top, Right, Bottom, Depth: Double;
begin
  CurrentTest := 'Shift';
  Camera := NewCamera;
  try
    Check(not Camera.Flat, 'nothing is moved');
    P := Camera.Target;
    Camera.Project(Vector3(500, 300, 0), X1, Y1);
    Camera.Project(Vector3(500, 300, 900), X2, Y2);
    Check(Abs(X1 - X2) < 1e-6, 'straight up in the middle');
    Camera.Project(Vector3(2500, 300, 0), X1, Y1);
    Camera.Project(Vector3(2500, 300, 900), X2, Y2);
    Check(Abs(X1 - X2) > 5, 'an upright line leans at the side');
    Camera.LookLevel;
    Check(Camera.Flat and (Abs(Camera.Forward.Z) < 1e-12), 'looks ahead');
    Camera.Project(Vector3(2500, 300, 0), X1, Y1);
    Camera.Project(Vector3(2500, 300, 900), X2, Y2);
    CheckNear(X1, X2, 1e-6, 'it stands upright');
    Camera.Project(P, X1, Y1);
    CheckNear(400, X1, 1e-6, 'the middle stays, X');
    CheckNear(300, Y1, 1e-6, 'the middle stays, Y');
    CheckPoint(P, PointOnRay(Camera.RayAt(400, 300), Length3(Sub3(P, Camera.Eye))),
      'and a ray meets it');
    { The eye stays, and with it what covers what. }
    P := Camera.Eye;
    Camera.Pan(400, 300, 500, 350, Vector3(500, 300, 200));
    Camera.Zoom(1.5, Vector3(500, 300, 200));
    CheckPoint(P, Camera.Eye, 'the eye stays');
    Camera.Project(Vector3(500, 300, 200), X1, Y1);
    CheckNear(500, X1, 1e-6, 'moved, X');
    CheckNear(350, Y1, 1e-6, 'moved, Y');
    Camera.Orbit(10, 5, Vector3(500, 300, 200));
    Check(not Camera.Flat, 'a turn ends it');
    Camera.LookLevel;
    Camera.LookStraight;
    Check(not Camera.Flat and (Camera.Forward.Z < -0.1), 'and so can the user');
    Camera.Project(Vector3(500, 300, 0), X1, Y1);
    Camera.Project(Vector3(500, 300, 900), X2, Y2);

    { A frame that is higher than wide }
    Camera.Ratio := 0.5;
    Camera.GetFrame(Left, Top, Right, Bottom);
    CheckNear(300, Right - Left, 1e-6, 'half as wide as high');
    CheckNear(600, Bottom - Top, 1e-6, 'and as high as the view');
    CheckNear(400, (Left + Right) / 2, 1e-6, 'in the middle');
    Camera.Ratio := 4;
    Camera.GetFrame(Left, Top, Right, Bottom);
    CheckNear(800, Right - Left, 1e-6, 'as wide as the view');
    CheckNear(200, Bottom - Top, 1e-6, 'and lower');
    Camera.SetShift(0.25, 0, 2);
    Camera.GetFrame(Left, Top, Right, Bottom);
    CheckNear(400, Right - Left, 1e-6, 'it moves with the picture');
    Camera.GetFrame(Left, Top, Right, Bottom, False);
    CheckNear(800, Right - Left, 1e-6, 'or not');
    CheckNear(0, Left, 1e-6, 'from the left');
    Camera.SetShift(0, 0, 1);
    Camera.Ratio := 0;

    { Without what is near in a parallel picture }
    Check(not Camera.GetFront(Depth), 'all is seen');
    Camera.SetFront(2000);
    Check(not Camera.GetFront(Depth), 'only without perspective');
    Camera.Projection := pkParallel;
    Check(Camera.GetFront(Depth), 'now it is cut off');
    CheckNear(2000, Depth, 1e-6, 'there');
    CheckNear(2000, Camera.DepthOf(Camera.RayAt(100, 100).Origin), 1e-6, 'rays begin there');
    Camera.Orbit(10, 0, Camera.Target);
    Check(not Camera.GetFront(Depth), 'until it turns');
  finally
    Camera.Free;
  end;
end;

procedure TestMoves;
var
  Camera: TCamera3D;
  P: TVector3;
  Kind: TProjectionKind;
  X, Y, X2, Y2, Far: Double;
begin
  CurrentTest := 'Moves';
  Camera := NewCamera;
  try
    P := Vector3(100, 200, 300);
    Far := Length3(Sub3(Camera.Eye, P));
    Camera.Orbit(40, 10, P);
    CheckNear(Far, Length3(Sub3(Camera.Eye, P)), 1e-6, 'turning keeps the distance');
    CheckNear(0, Camera.Right.Z, 1e-12, 'the horizon is level');
    Camera.Orbit(0, -500, P);
    CheckNear(-1, Camera.Forward.Z, 1e-9, 'the tilt ends straight down');
    Camera.Orbit(30, 0, P);
    CheckNear(1, Length3(Camera.Up), 1e-9, 'still has an upper side');
    Camera.Orbit(0, 500, P);
    CheckNear(1, Camera.Forward.Z, 1e-9, 'and straight up');

    { Around what is up and right in the picture it goes on. }
    Camera.LookAt(Vector3(0, -1000, 0), Vector3(0, 0, 0));
    Camera.Roll(0, -120, Vector3(0, 0, 0));
    CheckNear(0, Length3(Sub3(Vector3(0, 1000 * Cos(DegToRad(60)), 1000 * Sin(DegToRad(60))),
      Camera.Eye)), 1e-6, 'over the top');
    Check((Camera.Up.Z < -0.4) and not Camera.Level, 'which is upside down');
    Camera.Roll(30, 0, Vector3(0, 0, 0));
    Check(not Camera.Level, 'then the horizon tilts');
    CheckNear(1000, Length3(Camera.Eye), 1e-6, 'as far away');
    CheckNear(0, Dot3(Camera.Up, Camera.Forward), 1e-9, 'and square');
    Camera.Orbit(1, 0, Vector3(0, 0, 0));
    Check(Camera.Level and (Camera.Up.Z > 0), 'until it is turned as usual');

    { A rolled one: what is on the right goes up. }
    Camera.LookAt(Vector3(0, -1000, 0), Vector3(0, 0, 0), Vector3(2, 5, 0));
    Check(not Camera.Level, 'rolled');
    CheckNear(1, Camera.Up.X, 1e-12, 'up is square to where it looks');
    CheckNear(0, Camera.Up.Y, 1e-12, 'and nothing else');
    Camera.Project(Vector3(0, 0, 0), X, Y);
    Camera.Project(Vector3(100, 0, 0), X2, Y2);
    Check((Abs(X2 - X) < 1e-9) and (Y2 < Y), 'the picture is rolled');
    Camera.LookAt(Vector3(0, -1000, 0), Vector3(0, 0, 0), Vector3(0, 0, -1));
    Check(not Camera.Level, 'upside down');
    Camera.LookAt(Vector3(0, -1000, 0), Vector3(0, 0, 0), Vector3(0, 1, 0));
    Check(Camera.Level and (Camera.Up.Z = 1), 'a direction that says nothing');
    Camera.LookAt(Vector3(0, 0, 1000), Vector3(0, 0, 0), Vector3(1, 0, 0));
    Check(Camera.Level and (Camera.Up.X = 1), 'from above every side can be up');
    Camera.LookAt(Vector3(0, -1000, 500), Vector3(0, 0, 0), Vector3(1, 0, -1));
    Camera.Orbit(20, 5, Vector3(0, 0, 0));
    Check(Camera.Level and (Camera.Up.Z > 0), 'turning makes it level');
    CheckNear(1118.034, Camera.Distance, 1e-3, 'and stays as far away');

    for Kind := pkPerspective to pkParallel do
    begin
      Camera.LookAt(Vector3(3000, -8000, 4000), Vector3(500, 300, 200));
      Camera.Projection := Kind;
      Camera.Project(P, X, Y);
      Camera.Pan(X, Y, X + 50, Y - 30, P);
      Camera.Project(P, X2, Y2);
      CheckNear(X + 50, X2, 1e-6, 'moving follows the mouse');
      CheckNear(Y - 30, Y2, 1e-6, 'moving up follows, too');
      Camera.Zoom(2, P);
      Camera.Project(P, X, Y);
      CheckNear(X2, X, 1e-6, 'the point stays when getting closer');
      CheckNear(Y2, Y, 1e-6, 'and its height');
    end;
  finally
    Camera.Free;
  end;
end;

procedure TestViews;
var
  Camera: TCamera3D;
  Box, Around: TBox3;
  Kind: TProjectionKind;
  View: TStandardView;
  Axes: TPlace3;
  P: TVector3;
  X, Y, Reach: Double;
  I: Integer;
begin
  CurrentTest := 'Views';
  Camera := NewCamera;
  try
    Camera.SetStandardView(svTop);
    CheckPoint(Vector3(0, 1, 0), Camera.Up, 'north is up from above');
    CheckPoint(Vector3(1, 0, 0), Camera.Right, 'east is right from above');
    CheckPoint(Vector3(500, 300, 200), Camera.Target, 'looks at the same point');
    Camera.SetStandardView(svFront);
    CheckPoint(Vector3(1, 0, 0), Camera.Right, 'east is right from the front');
    { As SketchUp does them }
    Camera.Projection := pkPerspective;
    Camera.SetStandardView(svIso);
    CheckPoint(Vector3(-2 / 3, 2 / 3, -1 / 3), Camera.Forward, 'the corner from the front');
    Camera.SetStandardView(svLeft);
    Camera.SetStandardView(svIso);
    CheckPoint(Vector3(2 / 3, 2 / 3, -1 / 3), Camera.Forward, 'the corner from the left');
    Camera.SetStandardView(svBottom);
    CheckPoint(Vector3(1, 0, 0), Camera.Right, 'east is right from below');
    CheckPoint(Vector3(0, -1, 0), Camera.Up, 'north is down from below');
    Camera.Projection := pkParallel;
    Camera.SetStandardView(svIso);
    CheckPoint(Normalize3(Vector3(-1, 1, 1)), Camera.Forward, 'the corner from below');
    Camera.SetStandardView(svTop);
    Camera.SetStandardView(svIso);
    CheckPoint(Normalize3(Vector3(-1, 1, -1)), Camera.Forward, 'the corner from above');
    Axes := NoPlace3;
    Axes.X := Vector3(0, 1, 0);
    Axes.Y := Vector3(-1, 0, 0);
    Camera.SetStandardView(svTop, Axes);
    CheckPoint(Vector3(-1, 0, 0), Camera.Up, 'turned axes from above');
    Camera.SetStandardView(svFront, Axes);
    CheckPoint(Vector3(-1, 0, 0), Camera.Forward, 'turned axes from the front');
    Camera.SetStandardView(svIso, Axes);
    CheckPoint(Normalize3(Vector3(-1, -1, -1)), Camera.Forward, 'a corner of turned axes');
    CheckPoint(Vector3(500, 300, 200), Camera.Target, 'and still at the same point');
    Box.Clear;
    Box.Include(Vector3(-100, 50, 0));
    Box.Include(Vector3(4000, 900, 2500));
    for Kind := pkPerspective to pkParallel do
      for View := svTop to svIso do
      begin
        Camera.Projection := Kind;
        Camera.SetStandardView(View);
        Camera.ZoomExtents(Box);
        Camera.FitDepth(Box);
        Reach := 0;
        for I := 0 to 7 do
        begin
          P := Box.Min;
          if I and 1 <> 0 then P.X := Box.Max.X;
          if I and 2 <> 0 then P.Y := Box.Max.Y;
          if I and 4 <> 0 then P.Z := Box.Max.Z;
          Check(Camera.Project(P, X, Y), 'a corner is in front');
          Reach := Max(Reach, Max(Abs(X / 400 - 1), Abs(Y / 300 - 1)));
          Check((Camera.DepthOf(P) > Camera.NearDepth) and (Camera.DepthOf(P) < Camera.FarDepth),
            'a corner is within the depth');
        end;
        Check((Reach > 0.8) and (Reach <= 1), Format('the box fills the view: %.3f', [Reach]));
      end;
    { A small box close to the eye, in the middle of nearly nothing }
    Camera.Projection := pkPerspective;
    Camera.LookAt(Vector3(-200, 0, 0), Vector3(1e6, 0, 0));
    Around := Box;
    Around.Include(Vector3(-1e7, -1e7, -1e7));
    Around.Include(Vector3(1e7, 1e7, 1e7));
    Box.Clear;
    Box.Include(Vector3(-50, -20, -20));
    Box.Include(Vector3(50, 20, 20));
    Camera.FitDepth(Around);
    Check(Camera.NearDepth > 250, 'what is far away hides what is close');
    Camera.FitDepth(Around, Box);
    Check((Camera.NearDepth < 150) and (Camera.NearDepth > 100), 'the small box is seen');
    Check(Camera.FarDepth > 1e7, 'and what is far away');
  finally
    Camera.Free;
  end;
end;

{ The control }

type
  TWatcher = class
    Mesh: TSceneMesh;
    Lines: TSceneLines;
    Changes: Integer;
    constructor Create;
    destructor Destroy; override;
    procedure Draw(Sender: TObject; Painter: TScenePainter);
    procedure Changed(Sender: TObject);
  end;

constructor TWatcher.Create;
const
  { The corners of the sides of a box, against the clock from outside }
  Sides: array[0..5, 0..3] of Byte = ((0, 2, 3, 1), (4, 5, 7, 6), (0, 1, 5, 4), (2, 6, 7, 3),
    (0, 4, 6, 2), (1, 3, 7, 5));
var
  I, J: Integer;

  function Corner(Index: Integer): TVector3;
  begin
    Result := Vector3((Index and 1) * 2000, (Index shr 1 and 1) * 1500, (Index shr 2) * 1000);
  end;

begin
  Mesh := TSceneMesh.Create;
  Lines := TSceneLines.Create;
  for I := 0 to 5 do
  begin
    Mesh.AddConvex([Corner(Sides[I, 0]), Corner(Sides[I, 1]), Corner(Sides[I, 2]),
      Corner(Sides[I, 3])], clWhite);
    for J := 0 to 3 do
      Lines.AddLine(Corner(Sides[I, J]), Corner(Sides[I, (J + 1) and 3]), clBlack, 1.5);
  end;
end;

destructor TWatcher.Destroy;
begin
  Mesh.Free;
  Lines.Free;
  inherited Destroy;
end;

procedure TWatcher.Draw(Sender: TObject; Painter: TScenePainter);
begin
  Painter.DrawMesh(Mesh, clRed);
  Painter.DrawLines(Lines);
end;

procedure TWatcher.Changed(Sender: TObject);
begin
  Inc(Changes);
end;

procedure Drag(View: TSceneView; Button: TMouseButton; Shift: TShiftState; X1, Y1, X2, Y2: Integer);
var
  Host: TWidgetHost;
begin
  Host := (View.Widget as THeadlessWidget).Host;
  Host.MouseDown(Button, Shift, X1, Y1);
  Host.MouseMove(Shift, X2, Y2);
  Host.MouseUp(Button, Shift, X2, Y2);
end;

procedure SavePicture(Bitmap: TBitmap; const Folder, Name: string);
var
  Png: TPngImage;
begin
  if Folder = '' then Exit;
  Png := TPngImage.Create;
  try
    Png.Assign(Bitmap);
    Png.SaveToFile(IncludeTrailingPathDelimiter(Folder) + Name + '.png');
  finally
    Png.Free;
  end;
end;

procedure TestControl(const Folder: string; CanDraw: Boolean);
var
  Form: TForm;
  View: TSceneView;
  Watcher: TWatcher;
  Box: TBox3;
  Bitmap: TBitmap;
  P, Before: TVector3;
  X, Y, X2, Y2: Double;

  function Pixel(AX, AY: Double): TColor;
  begin
    Result := Bitmap.Canvas.Pixels[Round(AX), Round(AY)] and $FFFFFF;
  end;

  function Grey(C: TColor): Boolean;
  begin
    Result := (Abs((C and $FF) - (C shr 8 and $FF)) < 3) and
      (Abs((C and $FF) - (C shr 16 and $FF)) < 3);
  end;

begin
  CurrentTest := 'Control';
  Form := TForm.CreateNew(nil);
  Watcher := TWatcher.Create;
  Bitmap := TBitmap.Create;
  try
    Form.SetBounds(0, 0, 900, 700);
    View := TSceneView.Create(Form);
    View.Parent := Form;
    View.SetBounds(0, 0, 800, 600);
    View.OnDrawScene := Watcher.Draw;
    View.OnCameraChange := Watcher.Changed;
    Box.Clear;
    Box.Include(Vector3(0, 0, 0));
    Box.Include(Vector3(2000, 1500, 1000));
    View.Bounds := Box;
    Form.Show;
    View.Camera.SetDirection(Vector3(1.5, 2, -1));
    View.ZoomExtents;
    Check(Watcher.Changes = 1, 'tells that the camera changed');

    if CanDraw then
    begin
      Check(View.CopyTo(Bitmap), 'draws: ' + View.Error);
      SavePicture(Bitmap, Folder, 'box');
      Check(Bitmap.Width = 800, 'has the size of the control');
      Check(Pixel(5, 595) = ColorToRGB(View.GroundColor), 'the ground is below');
      View.Camera.Project(Vector3(1000, 0, 500), X, Y);
      Check(Grey(Pixel(X, Y)), 'the front of a side is white with a shade');
      Check(Pixel(X, Y) <> Pixel(X, 595), 'and not the ground');
      View.Camera.Project(Vector3(1000, 0, 1000), X, Y);
      Check(Pixel(X, Y) and $FF < 100, 'an edge is dark');
      View.Camera.Project(Vector3(4000, 0, 0), X, Y);
      if (X < 799) and (Y < 599) then
        Check(Pixel(X, Y) and $FF > Pixel(X, Y) shr 16 + 60, 'the X axis is red');

      { From the front the horizon is in the middle. }
      View.Camera.LookAt(Vector3(500, -9000, 1500), Vector3(500, 0, 1500));
      View.CopyTo(Bitmap);
      SavePicture(Bitmap, Folder, 'front');
      Check(Pixel(5, 310) = ColorToRGB(View.GroundColor), 'the ground ends');
      Check(Pixel(5, 290) <> ColorToRGB(View.GroundColor), 'at the horizon');
      { A camera can look at a point that is far behind everything. }
      View.Camera.LookAt(Vector3(500, -3000, 500), Vector3(500, 5E6, 500));
      View.CopyTo(Bitmap);
      Check(View.Camera.NearDepth < 1000, 'and still sees what is close');
      View.Camera.Project(Vector3(700, 0, 400), X, Y);
      Check(Grey(Pixel(X, Y)), 'such as a side');
      Check(Pixel(X, Y) <> ColorToRGB(View.GroundColor), 'and not the ground behind it');
      View.Projection := pkParallel;
      View.SetStandardView(svTop);
      View.CopyTo(Bitmap);
      SavePicture(Bitmap, Folder, 'top');
      View.Camera.Project(Vector3(1000, 750, 1000), X, Y);
      Check(Pixel(X, Y) = Pixel(X + 20, Y + 20), 'the top is of one color');
      Check(Pixel(5, 5) = ColorToRGB(View.GroundColor), 'no sky when looking down');
      View.Projection := pkPerspective;

      { From inside, the back of the sides }
      View.Camera.LookAt(Vector3(1000, 200, 500), Vector3(1000, 1500, 500));
      View.CopyTo(Bitmap);
      SavePicture(Bitmap, Folder, 'inside');
      Check(Pixel(300, 200) and $FFFF00 = 0, 'the back has its own color');
      View.Camera.SetDirection(Vector3(1.5, 2, -1));
      View.ZoomExtents;

      { Another widget has another context. }
      View.Parent := nil;
      View.Parent := Form;
      Check(View.CopyTo(Bitmap), 'draws again after a move to another window');
    end;

    P := View.PickPoint(400, 580);
    CheckNear(0, P.Z, 1e-6, 'the ground is found');
    Before := View.Camera.Eye;
    Drag(View, mbLeft, [ssLeft], 400, 300, 450, 300);
    CheckPoint(Before, View.Camera.Eye, 'the left button does nothing without a tool');
    Drag(View, mbMiddle, [ssMiddle], 400, 300, 450, 320);
    Check(Length3(Sub3(Before, View.Camera.Eye)) > 1, 'the middle button turns');
    Check(View.Dragging = snNone, 'and stops');
    P := View.PickPoint(400, 580);
    View.Camera.Project(P, X, Y);
    View.Navigation := snPan;
    Drag(View, mbLeft, [ssLeft], 400, 580, 430, 540);
    View.Camera.Project(P, X2, Y2);
    CheckNear(X + 30, X2, 1e-6, 'the hand holds a point');
    CheckNear(Y - 40, Y2, 1e-6, 'in both directions');
    P := View.PickPoint(200, 500);
    Before := View.Camera.Eye;
    (View.Widget as THeadlessWidget).Host.MouseWheel([], 120, 200, 500);
    View.Camera.Project(P, X, Y);
    CheckNear(200, X, 1e-6, 'the wheel goes to the mouse');
    CheckNear(500, Y, 1e-6, 'in both directions, too');
    Check(Length3(Sub3(P, View.Camera.Eye)) < Length3(Sub3(P, Before)), 'and closer');
  finally
    { The form frees the view while the watcher still has what it drew. }
    Form.Free;
    Watcher.Free;
    Bitmap.Free;
  end;
end;

type
  TPlanWatcher = class
    Picture: TScenePicture;
    Mesh, Below: TSceneMesh;
    Hides: Boolean;
    Opacity: Single;
    procedure Draw(Sender: TObject; Painter: TScenePainter);
  end;

procedure TPlanWatcher.Draw(Sender: TObject; Painter: TScenePainter);
begin
  Painter.DrawPicture(Picture, Opacity);
  Painter.DrawMesh(Mesh, clNone, Hides);
  Painter.DrawMesh(Below);
end;

function QuarterBitmap(Width, Height: Integer): TBitmap;
begin
  Result := TBitmap.Create;
  Result.PixelFormat := pf32bit;
  Result.SetSize(Width, Height);
  Result.Canvas.Brush.Color := clRed;
  Result.Canvas.FillRect(Rect(0, 0, Width div 2, Height div 2));
  Result.Canvas.Brush.Color := clLime;
  Result.Canvas.FillRect(Rect(Width div 2, 0, Width, Height div 2));
  Result.Canvas.Brush.Color := clBlue;
  Result.Canvas.FillRect(Rect(0, Height div 2, Width div 2, Height));
  Result.Canvas.Brush.Color := clYellow;
  Result.Canvas.FillRect(Rect(Width div 2, Height div 2, Width, Height));
end;

type
  TTextWatcher = class
    Text: TSceneText;
    Mesh: TSceneMesh;
    procedure Draw(Sender: TObject; Painter: TScenePainter);
  end;

procedure TTextWatcher.Draw(Sender: TObject; Painter: TScenePainter);
begin
  Painter.DrawText(Text);
  Painter.DrawMesh(Mesh);
end;

{ Every letter is a black box from the base line up, half as wide as the letters are high.
  A capital is 32 high. The one for the left half of a box has only that. }
procedure DrawBox(Bitmap: TBitmap; X, Baseline, Size: Double; const Letter: string);
var
  Width: Integer;
begin
  Width := Round(Size / 2);
  if Letter = 'L' then Width := Width div 2;
  Bitmap.Canvas.Brush.Color := clBlack;
  Bitmap.Canvas.FillRect(Rect(Round(X), Round(Baseline - Size / 2), Round(X) + Width,
    Round(Baseline)));
end;

procedure TestText(const Folder: string; CanDraw: Boolean);
var
  Form: TForm;
  View: TSceneView;
  Watcher: TTextWatcher;
  Bitmap: TBitmap;
  Box: TBox3;
  I: Integer;
  Many: UnicodeString;

  procedure CheckDark(X, Y: Double; Dark: Boolean; const What: string);
  var
    PX, PY: Double;
    Color: TColor;
  begin
    View.Camera.Project(Vector3(X, Y, 0), PX, PY);
    Color := Bitmap.Canvas.Pixels[Round(PX), Round(PY)];
    Check((Color = clRed) = Dark, Format('%s: %.6x', [What, Color]));
  end;

begin
  CurrentTest := 'Text';
  SceneLetterDrawer := DrawBox;
  Form := TForm.CreateNew(nil);
  Watcher := TTextWatcher.Create;
  Watcher.Text := TSceneText.Create;
  Watcher.Mesh := TSceneMesh.Create;
  Bitmap := TBitmap.Create;
  try
    { The VCL without a screen has letters that are half as wide as high. }
    CheckNear(3, Watcher.Text.TextWidth('A 가'), 1e-9, 'the width');
    CheckNear(0, Watcher.Text.TextWidth(''), 1e-9, 'nothing');
    Watcher.Text.AddText(Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(0, 1, 0),
      #$F0#$9F#$8F#$A0, clRed);
    Check(Watcher.Text.Count = 6, 'a letter of two parts');
    Watcher.Text.Clear;
    Watcher.Text.SetOrigin(Vector3(1000000, 0, 0));
    Watcher.Text.AddText(Vector3(1000500, 500, 0), Vector3(500, 0, 0), Vector3(0, 500, 0),
      'A L가', clRed);
    Check(Watcher.Text.Count = 18, 'a space draws nothing');
    { Up along Y, with the letters to the left }
    Watcher.Text.AddText(Vector3(1003500, 500, 0), Vector3(0, 500, 0), Vector3(-500, 0, 0),
      'L', clRed);
    if not CanDraw then Exit;
    Form.SetBounds(0, 0, 800, 600);
    View := TSceneView.Create(Form);
    View.Parent := Form;
    View.Align := alClient;
    View.OnDrawScene := Watcher.Draw;
    Form.Show;
    Box.Clear;
    Box.Include(Vector3(1000000, 0, 0));
    Box.Include(Vector3(1004000, 3000, 0));
    View.Bounds := Box;
    View.Camera.LookAt(Vector3(1002000, 1499, 6000), Vector3(1002000, 1500, 0));
    Check(View.CopyTo(Bitmap), 'draws');
    SavePicture(Bitmap, Folder, 'text');
    CheckDark(1000750, 750, True, 'the first letter');
    CheckDark(1000750, 450, False, 'below the line');
    CheckDark(1000750, 1050, False, 'above the letter');
    CheckDark(1001250, 750, False, 'the space');
    CheckDark(1001600, 750, True, 'the left of the third');
    CheckDark(1001900, 750, False, 'not its right');
    CheckDark(1002250, 750, True, 'the last one');
    CheckDark(1003250, 600, True, 'the beginning of the turned one');
    CheckDark(1003250, 900, False, 'not its end');
    { A face in the same plane covers it. }
    Watcher.Mesh.AddConvex([Vector3(1000500, 500, 0), Vector3(1001000, 500, 0),
      Vector3(1001000, 1000, 0), Vector3(1000500, 1000, 0)], clWhite);
    Check(View.CopyTo(Bitmap), 'draws with a face');
    CheckDark(1000750, 750, False, 'covered');
    { More letters than fit into the sheet that is there }
    Watcher.Text.Clear;
    Many := '';
    for I := 0 to 2999 do
      Many := Many + WideChar($AC00 + I);
    Watcher.Text.AddText(Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(0, 1, 0),
      UTF8Encode(Many), clRed);
    Check(Watcher.Text.Count > 2000 * 6, Format('%d corners', [Watcher.Text.Count]));
    Watcher.Text.Clear;
    Watcher.Text.AddText(Vector3(1000500, 1500, 0), Vector3(500, 0, 0), Vector3(0, 500, 0),
      'AL', clRed);
    Check(View.CopyTo(Bitmap), 'draws other letters');
    CheckDark(1000750, 1750, True, 'the new first');
    CheckDark(1001100, 1750, True, 'the new second');
    CheckDark(1001400, 1750, False, 'and its right');
    FreeAndNil(Watcher.Text);
    Watcher.Text := TSceneText.Create;
    Check(View.CopyTo(Bitmap), 'draws after the text is gone');
  finally
    SceneLetterDrawer := nil;
    Form.Free;
    Watcher.Text.Free;
    Watcher.Mesh.Free;
    Watcher.Free;
    Bitmap.Free;
  end;
end;

procedure TestPicture(const Folder: string; CanDraw: Boolean);
var
  Form: TForm;
  View: TSceneView;
  Plan: TPlanWatcher;
  Bitmap, Quarters: TBitmap;
  Box: TBox3;

  function ColorAt(X, Y: Double): TColor;
  var
    PX, PY: Double;
  begin
    View.Camera.Project(Vector3(X, Y, 0), PX, PY);
    Result := Bitmap.Canvas.Pixels[Round(PX), Round(PY)];
  end;

  procedure CheckColor(X, Y: Double; Color: TColor; const What: string);
  begin
    Check(ColorAt(X, Y) = Color, Format('%s: %.6x instead of %.6x', [What, ColorAt(X, Y), Color]));
  end;

begin
  CurrentTest := 'Picture';
  Form := TForm.CreateNew(nil);
  Plan := TPlanWatcher.Create;
  Plan.Picture := TScenePicture.Create;
  Plan.Mesh := TSceneMesh.Create;
  Plan.Below := TSceneMesh.Create;
  Plan.Hides := True;
  Plan.Opacity := 1;
  Bitmap := TBitmap.Create;
  Quarters := QuarterBitmap(MaxPictureSide * 2 + 4, 6);
  try
    Plan.Picture.SetBitmap(Quarters);
    Check((Plan.Picture.PixelWidth = MaxPictureSide div 2 + 1) and (Plan.Picture.PixelHeight = 1),
      Format('a long picture gets smaller: %d x %d', [Plan.Picture.PixelWidth,
        Plan.Picture.PixelHeight]));
    Plan.Picture.SetBitmap(nil);
    Check(Plan.Picture.PixelWidth = 0, 'no picture');
    Quarters.Free;
    Quarters := QuarterBitmap(400, 300);
    Plan.Picture.SetBitmap(Quarters);
    { Far away from the middle of the world }
    Plan.Picture.SetCorners(Vector3(1000000, 0, 0), Vector3(1004000, 0, 0),
      Vector3(1000000, 3000, 0));
    if not CanDraw then Exit;
    Form.SetBounds(0, 0, 800, 600);
    View := TSceneView.Create(Form);
    View.Parent := Form;
    View.Align := alClient;
    View.OnDrawScene := Plan.Draw;
    Form.Show;
    Box.Clear;
    Box.Include(Vector3(1000000, 0, 0));
    Box.Include(Vector3(1004000, 3000, 0));
    View.Bounds := Box;
    View.Camera.LookAt(Vector3(1002000, 1499, 9000), Vector3(1002000, 1500, 0));
    Check(View.CopyTo(Bitmap), 'draws');
    CheckColor(1001000, 2300, clRed, 'top left');
    CheckColor(1003000, 2300, clLime, 'top right');
    CheckColor(1001000, 700, clBlue, 'bottom left');
    CheckColor(1003000, 700, clYellow, 'bottom right');
    { A face in the same plane }
    Plan.Mesh.AddConvex([Vector3(1000500, 200, 0), Vector3(1001500, 200, 0),
      Vector3(1001500, 1200, 0), Vector3(1000500, 1200, 0)], clBlack);
    Check(View.CopyTo(Bitmap), 'draws a face');
    CheckColor(1001000, 700, clBlack, 'the face covers the picture');
    { Another bitmap in place of the first one }
    Quarters.Canvas.Brush.Color := clAqua;
    Quarters.Canvas.FillRect(Rect(0, 0, 400, 300));
    Plan.Picture.SetBitmap(Quarters);
    Check(View.CopyTo(Bitmap), 'draws the other bitmap');
    CheckColor(1003000, 700, clAqua, 'the other bitmap');
    Plan.Opacity := 0;
    Check(View.CopyTo(Bitmap), 'draws nothing');
    Check(ColorAt(1003000, 700) <> clAqua, 'cannot be seen');
    { A face in front of another one that is drawn later }
    Plan.Mesh.Clear;
    Plan.Mesh.AddConvex([Vector3(1000500, 200, 100), Vector3(1001500, 200, 100),
      Vector3(1001500, 1200, 100), Vector3(1000500, 1200, 100)], clBlack, 128);
    Plan.Below.AddConvex([Vector3(1000500, 200, 50), Vector3(1001500, 200, 50),
      Vector3(1001500, 1200, 50), Vector3(1000500, 1200, 50)], clWhite);
    Check(View.CopyTo(Bitmap), 'draws two faces');
    Check(ColorAt(1001000, 700) and $FF < 200, 'the first face hides the second');
    Plan.Hides := False;
    Check(View.CopyTo(Bitmap), 'draws them again');
    Check(ColorAt(1001000, 700) and $FF > 200, 'or lets it show');
    Plan.Below.Clear;
    { From a low place the pattern shall still look right. }
    Plan.Opacity := 1;
    Plan.Mesh.Clear;
    Quarters.Free;
    Quarters := QuarterBitmap(400, 300);
    Plan.Picture.SetBitmap(Quarters);
    View.Camera.LookAt(Vector3(999000, -4000, 2000), Vector3(1002000, 1500, 0));
    Check(View.CopyTo(Bitmap), 'draws from the side');
    SavePicture(Bitmap, Folder, 'picture');
    FreeAndNil(Plan.Picture);
    Plan.Picture := TScenePicture.Create;
    Check(View.CopyTo(Bitmap), 'draws after the picture is gone');
  finally
    Form.Free;
    Plan.Picture.Free;
    Plan.Mesh.Free;
    Plan.Below.Free;
    Plan.Free;
    Quarters.Free;
    Bitmap.Free;
  end;
end;

type
  TLookWatcher = class
    Mesh: TSceneMesh;
    Lines: TSceneLines;
    Profiles: TSceneProfiles;
    Look: TSceneLook;
    procedure Draw(Sender: TObject; Painter: TScenePainter);
  end;

procedure TLookWatcher.Draw(Sender: TObject; Painter: TScenePainter);
begin
  Painter.DrawMesh(Mesh, Look);
  Painter.DrawLines(Lines, Look.Place);
  if Profiles <> nil then
    Painter.DrawProfiles(Profiles, Look.Place);
end;

procedure TestPlaces;
var
  Place, Back, Both: TPlace3;
  Box: TBox3;
  Camera: TCamera3D;
  Pixels: Double;
begin
  CurrentTest := 'Places';
  { A quarter turn around Z, three times as high, and to the side }
  Place := NoPlace3;
  Place.X := Vector3(0, 1, 0);
  Place.Y := Vector3(-1, 0, 0);
  Place.Z := Vector3(0, 0, 3);
  Place.Origin := Vector3(100, 0, 0);
  CheckPoint(Vector3(98, 1, 9), PlacePoint(Place, Vector3(1, 2, 3)), 'a point');
  CheckPoint(Vector3(-2, 1, 9), PlaceVector(Place, Vector3(1, 2, 3)), 'a vector');
  CheckNear(3, PlaceSize(Place), 1e-12, 'three times as large');
  Check(InvertPlace(Place, Back), 'has a way back');
  CheckPoint(Vector3(1, 2, 3), PlacePoint(Back, Vector3(98, 1, 9)), 'the way back');
  Both := PlaceInside(Place, Back);
  CheckPoint(Vector3(5, 6, 7), PlacePoint(Both, Vector3(5, 6, 7)), 'there and back');
  { The slope of a roof changes with its height. }
  CheckPoint(Normalize3(Vector3(-3, 0, 1)), PlaceNormal(Place, Normalize3(Vector3(0, 1, 1))),
    'a normal');
  Box.Clear;
  Box.Include(Vector3(0, 0, 0));
  Box.Include(Vector3(1, 2, 3));
  Box := PlaceBox(Place, Box);
  CheckPoint(Vector3(98, 0, 0), Box.Min, 'the box from');
  CheckPoint(Vector3(100, 1, 9), Box.Max, 'the box to');
  Place.X := Vector3(-1, 0, 0);
  Place.Y := Vector3(0, 1, 0);
  Check(PlaceSize(Place) < 0, 'mirrored');
  CheckPoint(Vector3(0, 0, 1), PlaceNormal(Place, Vector3(0, 0, 1)), 'up stays up');
  Place.Z := Vector3(0, 0, 0);
  Check(not InvertPlace(Place, Back), 'flat');

  Camera := TCamera3D.Create;
  try
    Camera.SetViewSize(800, 600);
    Camera.LookAt(Vector3(0, -1000, 0), Vector3(0, 0, 0));
    Check(Camera.Shows(Vector3(0, 0, 0), 10, Pixels), 'in the middle');
    CheckNear(10 / (1000 * Tan(DegToRad(17.5))) * 600, Pixels, 1e-6, 'as large as it looks');
    Check(not Camera.Shows(Vector3(0, -2000, 0), 10, Pixels), 'behind');
    Check(not Camera.Shows(Vector3(450, 0, 0), 10, Pixels), 'at the side');
    Check(Camera.Shows(Vector3(425, 0, 0), 10, Pixels), 'a part of it');
    Check(Camera.Shows(Vector3(0, -1005, 0), 10, Pixels), 'around the eye');
    Camera.Projection := pkParallel;
    Check(not Camera.Shows(Vector3(450, 0, 0), 10, Pixels), 'at the side, parallel');
    Check(Camera.Shows(Vector3(425, 5000, 0), 10, Pixels), 'a part of it, parallel');
  finally
    Camera.Free;
  end;
end;

{ A square of 1000 with a texture of four colors, seen from above }
{ In which order faces that one can see through are drawn }
procedure TestOrder;

  { A rectangle across the view, or turned around its left side by Slope }
  function Plate(Left, Bottom, Right, Top, Depth: Double; Slope: Double = 0): TCorners;
  begin
    Result := [Vector3(Left, Bottom, Depth), Vector3(Right, Bottom, Depth + (Right - Left) * Slope),
      Vector3(Right, Top, Depth + (Right - Left) * Slope), Vector3(Left, Top, Depth)];
  end;

  function TextOf(const Order: TArray<Integer>): string;
  var
    I: Integer;
  begin
    Result := '';
    for I := 0 to High(Order) do
      Result := Result + IntToStr(Order[I]);
  end;

  procedure CheckOrder(const Wanted: string; const Faces: array of TCorners;
    const What: string);
  var
    Found: string;
    I: Integer;
  begin
    for I := 0 to 1 do
    begin
      Found := TextOf(OrderOfFaces(Faces, I = 1));
      Check(Found = Wanted, Format('%s: expected %s, got %s', [What, Wanted, Found]));
    end;
  end;

var
  Corners: TCorners;
  Many: array of TCorners;
  Order: TArray<Integer>;
  I: Integer;
  Good: Boolean;
begin
  CurrentTest := 'the order of faces';
  { The corners around a face, of two triangles with one more on a side and one inside }
  Corners := [Vector3(0, 0, 5), Vector3(4, 0, 5), Vector3(4, 4, 5), Vector3(0, 0, 5),
    Vector3(4, 4, 5), Vector3(0, 4, 5), Vector3(2, 0, 5), Vector3(1, 2, 5)];
  Corners := OuterCorners(Corners, Vector3(0, 0, 1));
  Check(Length(Corners) = 4, 'only the outer ones');
  Corners := OuterCorners([Vector3(5, 0, 0), Vector3(5, 4, 0), Vector3(5, 4, 4), Vector3(5, 0, 4),
    Vector3(5, 1, 1)], Vector3(1, 0, 0));
  Check((Length(Corners) = 4) and (Corners[0].X = 5), 'upright');
  Check(Length(OuterCorners([Vector3(1, 1, 1)], Vector3(0, 0, 1))) = 1, 'nearly nothing');

  Check(OrderOfFaces([], False) = nil, 'no face');
  CheckOrder('102', [Plate(0, 0, 100, 100, 500), Plate(0, 0, 100, 100, 600),
    Plate(0, 0, 100, 100, 400)], 'the farthest one first');
  { The large one ends much nearer and farther than the small one before it. }
  CheckOrder('10', [Plate(400, 0, 500, 100, 795, 0.5), Plate(0, 0, 1000, 100, 600, 0.5)],
    'a small one just before a large one');
  CheckOrder('01', [Plate(400, 0, 500, 100, 805, 0.5), Plate(0, 0, 1000, 100, 600, 0.5)],
    'and just behind it');
  { Both go through the same place, so that none is behind the other. }
  CheckOrder('10', [Plate(0, 0, 100, 100, 500), Plate(0, 0, 100, 100, 450, 1)],
    'through each other');
  { Three that lie on each other in a circle }
  CheckOrder('012', [Plate(0, 0, 300, 50, 500, 0.3), Plate(0, 0, 50, 300, 495),
    Plate(0, 0, 60, 60, 400)], 'on each other');

  { A stack in any order, seen along the slope }
  SetLength(Many, 500);
  for I := 0 to High(Many) do
    Many[I] := Plate(0, 0, 1000, 1000, 1000 + I * 137 mod 500, 0.8);
  Order := OrderOfFaces(Many, True);
  Good := Length(Order) = Length(Many);
  for I := 1 to High(Order) do
    Good := Good and (Many[Order[I]][0].Z < Many[Order[I - 1]][0].Z);
  Check(Good, 'a stack');
end;

procedure TestLook(const Folder: string; CanDraw: Boolean);
var
  Form: TForm;
  View: TSceneView;
  Watcher: TLookWatcher;
  Bitmap, Quarters: TBitmap;
  Texture: TSceneTexture;
  Box: TBox3;
  I, J, Level: Integer;
  Row: PLongWord;

  function ColorAt(X, Y: Double): TColor;
  var
    PX, PY: Double;
  begin
    View.Camera.Project(Vector3(X, Y, 0), PX, PY);
    Result := Bitmap.Canvas.Pixels[Round(PX), Round(PY)];
  end;

  { The light makes colors darker, so only which parts there are counts. }
  procedure CheckColor(X, Y: Double; Color: TColor; const What: string);
  var
    Found, Part: TColor;
    J: Integer;
  begin
    Found := ColorAt(X, Y);
    Part := 0;
    for J := 0 to 2 do
      if Found shr (J * 8) and $FF > 100 then Part := Part or $FF shl (J * 8);
    Check(Part = Color, Format('%s: %.6x instead of %.6x', [What, Found, Color]));
  end;

  procedure Take(const Name: string);
  begin
    View.Invalidate;
    Check(View.CopyTo(Bitmap), 'draws ' + Name);
    SavePicture(Bitmap, Folder, 'look-' + Name);
  end;

const
  Tilts: array[0..3] of Double = (5, 1, -1, -5);
  Corners: array[0..5, 0..1] of Double = ((0, 0), (1, 0), (1, 1), (0, 0), (1, 1), (0, 1));
begin
  CurrentTest := 'Look';
  Form := TForm.CreateNew(nil);
  Watcher := TLookWatcher.Create;
  Watcher.Mesh := TSceneMesh.Create;
  Watcher.Lines := TSceneLines.Create;
  Watcher.Look := NewLook;
  Texture := TSceneTexture.Create;
  Bitmap := TBitmap.Create;
  Quarters := QuarterBitmap(64, 64);
  try
    Texture.SetBitmap(Quarters);
    Check((Texture.PixelWidth = 64) and not Texture.HasHoles, 'the texture');
    for I := 0 to 5 do
      Watcher.Mesh.AddCorner(Vector3(Corners[I, 0] * 1000, Corners[I, 1] * 1000, 0),
        Vector3(0, 0, 1), Vector3(Corners[I, 0], Corners[I, 1], 1), clRed);
    Check(Watcher.Mesh.Count = 6, 'six corners');
    if not CanDraw then Exit;
    Form.SetBounds(0, 0, 800, 600);
    View := TSceneView.Create(Form);
    View.Parent := Form;
    View.Align := alClient;
    View.OnDrawScene := Watcher.Draw;
    Form.Show;
    Box.Clear;
    Box.Include(Vector3(-3000, -3000, -10));
    Box.Include(Vector3(3000, 3000, 10));
    View.Bounds := Box;
    View.Camera.LookAt(Vector3(0, 0, 9000), Vector3(0, 0, 0));
    View.ShowSky := False;
    View.GroundColor := clBlack;
    Take('plain');
    CheckColor(300, 700, clRed, 'its own color');
    Watcher.Look.Color := clLime;
    Take('color');
    CheckColor(300, 700, clLime, 'another color');
    Watcher.Look.Texture := Texture;
    Take('texture');
    CheckColor(250, 750, clRed, 'top left');
    CheckColor(750, 750, clLime, 'top right');
    CheckColor(250, 250, clBlue, 'bottom left');

    { Turned by a quarter, half as large, to the left }
    Watcher.Look.Place.X := Vector3(0, 0.5, 0);
    Watcher.Look.Place.Y := Vector3(-0.5, 0, 0);
    Watcher.Look.Place.Z := Vector3(0, 0, 0.5);
    Watcher.Look.Place.Origin := Vector3(-1000, 0, 0);
    Take('turned');
    CheckColor(-1375, 125, clRed, 'top left goes to the bottom left');
    CheckColor(-1375, 375, clLime, 'top right goes to the top left');
    CheckColor(-1125, 125, clBlue, 'bottom left goes to the bottom right');
    CheckColor(300, 700, clBlack, 'it is gone from here');

    { Only the front, also in a mirror }
    Watcher.Look.Texture := nil;
    Watcher.Look.HasBack := False;
    Watcher.Look.Place := NoPlace3;
    Watcher.Look.Place.X := Vector3(-1, 0, 0);
    Take('mirrored');
    CheckColor(-300, 700, clLime, 'the front is seen');
    Watcher.Look.Place := NoPlace3;
    Watcher.Look.Place.Y := Vector3(0, -1, 0);
    Watcher.Look.Place.Z := Vector3(0, 0, -1);
    Take('back');
    CheckColor(300, -700, clBlack, 'the back is not');
    Watcher.Look.HasBack := True;
    Watcher.Look.BackColor := clBlue;
    Take('back color');
    CheckColor(300, -700, clBlue, 'but it has a color');
    Watcher.Look.Place := NoPlace3;
    Watcher.Look.Place.X := Vector3(-1, 0, 0);
    Take('mirrored front');
    CheckColor(-300, 700, clLime, 'the front keeps its own in a mirror');

    { What is not there, and what one can see through }
    Watcher.Look := NewLook;
    Quarters.PixelFormat := pf32bit;
    for I := 0 to 63 do
    begin
      Row := Quarters.ScanLine[I];
      if I < 32 then FillDWord(Row^, 32, $00FFFFFF);
      if I < 32 then FillDWord(Row[32], 32, $FF00FF00);
      if I >= 32 then FillDWord(Row^, 64, $FF0000FF);
    end;
    Texture.SetBitmap(Quarters, True);
    Check(Texture.HasHoles, 'has a hole');
    Watcher.Look.Texture := Texture;
    Take('hole');
    CheckColor(250, 750, clBlack, 'nothing there');
    CheckColor(750, 750, clLime, 'something there');
    Watcher.Look.Texture := nil;
    Watcher.Look.Opacity := 0.25;
    Take('opacity');
    Check((ColorAt(300, 700) and $FF > 40) and (ColorAt(300, 700) and $FF < 90), 'a quarter');
    Watcher.Look.Opacity := 1;
    Watcher.Look.Color := $00646464;
    Watcher.Look.Shaded := False;
    Take('unshaded');
    CheckNear($64, ColorAt(300, 700) and $FF, 1, 'just its color');
    { Seen from straight above, as measured in pictures of SketchUp }
    Watcher.Look.Shaded := True;
    Watcher.Look.Real := True;
    Watcher.Look.Color := $00808080;
    Take('real');
    CheckNear(128, ColorAt(300, 700) and $FF, 2, 'softer light keeps the color');
    Watcher.Look.Color := clWhite;
    Take('real white');
    CheckNear(253, ColorAt(300, 700) and $FF, 2, 'and white');
    { Metal is darker where nothing shines in it, and has a bright spot when it is rough. }
    Watcher.Look.Color := $00808080;
    Watcher.Look.Metal := 1;
    Take('metal');
    CheckNear(62, ColorAt(300, 700) and $FF, 3, 'metal');
    Watcher.Look.Rough := 0.5;
    Take('rough metal');
    Check(ColorAt(300, 700) and $FF > 75, 'which shines');
    Watcher.Look.Real := False;
    Take('not real');
    I := ColorAt(300, 700) and $FF;
    Watcher.Look.Metal := 0;
    Watcher.Look.Rough := 0;
    Take('no metal');
    CheckNear(I, ColorAt(300, 700) and $FF, 0.5, 'only with softer light');
    Watcher.Look.Real := False;
    Watcher.Look.Color := clNone;
    Watcher.Look.Shaded := True;
    Watcher.Look.Fade := 0.5;
    Take('fade');
    Check(ColorAt(300, 700) shr 8 and $FF > 100, 'pale');

    { A corner of a round face can look away from the light although the face is seen. }
    Watcher.Look := NewLook;
    Level := 255;
    for I := 0 to 3 do
    begin
      Watcher.Mesh.Clear;
      for J := 0 to 5 do
        Watcher.Mesh.AddCorner(Vector3(Corners[J, 0] * 1000, Corners[J, 1] * 1000, 0),
          Normalize3(Vector3(1, 0, Tilts[I])), Vector3(0, 0, 1), clWhite);
      Take('away');
      Check(ColorAt(500, 500) and $FF <= Level, Format('tilt %d is not brighter', [I]));
      Level := ColorAt(500, 500) and $FF;
    end;
  finally
    Quarters.Free;
    Bitmap.Free;
    Form.Free;
    Texture.Free;
    Watcher.Mesh.Free;
    Watcher.Lines.Free;
    Watcher.Free;
  end;
end;

{ An edge of a tube along Y whose sides go down to the left and to the right }
procedure TestProfiles(const Folder: string; CanDraw: Boolean);
var
  Form: TForm;
  View: TSceneView;
  Watcher: TLookWatcher;
  Bitmap: TBitmap;
  Box: TBox3;

  Pattern: TLinePattern;
  X, Filled: Integer;
  X1, X2, Y: Double;

  function Seen(X: Double): Boolean;
  var
    PX, PY: Double;
  begin
    View.Invalidate;
    Check(View.CopyTo(Bitmap), 'draws');
    View.Camera.Project(Vector3(X, 500, 0), PX, PY);
    Result := Bitmap.Canvas.Pixels[Round(PX), Round(PY)] and $FF > 150;
  end;

begin
  CurrentTest := 'Profiles';
  Form := TForm.CreateNew(nil);
  Watcher := TLookWatcher.Create;
  Watcher.Mesh := TSceneMesh.Create;
  Watcher.Lines := TSceneLines.Create;
  Watcher.Profiles := TSceneProfiles.Create;
  Watcher.Look := NewLook;
  Bitmap := TBitmap.Create;
  try
    Watcher.Profiles.AddLine(Vector3(0, 0, 0), Vector3(0, 1000, 0), Vector3(-1, 0, 1),
      Vector3(1, 0, 1), clRed, 5);
    Check(Watcher.Profiles.Count = 6, 'six corners');
    if not CanDraw then Exit;
    Form.SetBounds(0, 0, 800, 600);
    View := TSceneView.Create(Form);
    View.Parent := Form;
    View.Align := alClient;
    View.OnDrawScene := Watcher.Draw;
    Form.Show;
    Box.Clear;
    Box.Include(Vector3(-3000, -3000, -10));
    Box.Include(Vector3(3000, 3000, 10));
    View.Bounds := Box;
    View.ShowSky := False;
    View.ShowAxes := False;
    View.GroundColor := clBlack;
    View.Camera.LookAt(Vector3(0, 500, 5000), Vector3(0, 500, 0));
    Check(not Seen(0), 'both sides are seen from above');
    View.Camera.LookAt(Vector3(5000, 500, 1000), Vector3(0, 500, 0));
    Check(Seen(0), 'one side is seen from the right');
    View.Camera.Projection := pkParallel;
    Check(Seen(0), 'also parallel');
    View.Camera.LookAt(Vector3(0, 500, 5000), Vector3(0, 500, 0));
    Check(not Seen(0), 'both sides parallel');
    Watcher.Profiles.Clear;
    Watcher.Profiles.AddLine(Vector3(0, 0, 0), Vector3(0, 1000, 0), Vector3(1, 0, 0),
      Vector3(0, 0, 1), clRed, 5);
    Check(Seen(0), 'one side is seen from its edge');
    Watcher.Profiles.Clear;
    Watcher.Profiles.AddLine(Vector3(0, 0, 0), Vector3(0, 1000, 0), Vector3(1, 0, 0),
      Vector3(-1, 0, 0), clRed, 5);
    Check(not Seen(0), 'both sides are seen from their edges');
    Watcher.Profiles.Clear;
    Watcher.Profiles.AddLine(Vector3(0, 0, 0), Vector3(0, 1000, 0), Vector3(-1, 0, 1),
      Vector3(1, 0, 1), clRed, 5);
    { Twenty times as high, the sides are almost upright. }
    Watcher.Look.Place.Z := Vector3(0, 0, 20);
    View.Camera.LookAt(Vector3(1000, 500, 5000), Vector3(0, 500, 0));
    Check(Seen(0), 'a slanted place turns the sides');
    Watcher.Look.Place.X := Vector3(-1, 0, 0);
    Check(Seen(0), 'also in a mirror');

    { Lines with a pattern, seen from above }
    Watcher.Look := NewLook;
    Watcher.Profiles.Clear;
    View.Camera.LookAt(Vector3(0, 500, 5000), Vector3(0, 500, 0));
    for Pattern := Low(TLinePattern) to High(TLinePattern) do
    begin
      Watcher.Lines.Clear;
      Watcher.Lines.AddLine(Vector3(-1500, 500, 0), Vector3(1500, 500, 0), clRed, 3, Pattern);
      Seen(0);
      View.Camera.Project(Vector3(-1500, 500, 0), X1, Y);
      View.Camera.Project(Vector3(1500, 500, 0), X2, Y);
      Filled := 0;
      for X := Ceil(X1) to Floor(X2) - 1 do
        Inc(Filled, Ord(Bitmap.Canvas.Pixels[X, Round(Y)] and $FF > 150));
      with PatternShapes[Pattern] do
        CheckNear((Long + Dash * Dashes + Dots) / (Long + Ord(Long > 0) * Gap + (Dash + Gap) *
          Dashes + (1 + Gap) * Dots), Filled / (Floor(X2) - Ceil(X1)),
          IfThen(Pattern = lpDotted, 0.2, 0.06), Format('how full pattern %d is', [Ord(Pattern)]));
    end;
  finally
    Bitmap.Free;
    Form.Free;
    Watcher.Mesh.Free;
    Watcher.Lines.Free;
    Watcher.Profiles.Free;
    Watcher.Free;
  end;
end;

type
  TSunWatcher = class
    Board, Shelf: TSceneMesh;
    BoardLook, ShelfLook: TSceneLook;
    Sun: TSceneSun;
    Box: TBox3;
    Version, Filled, FilledNear: Integer;
    CastsNear, CastsFar: Boolean;
    procedure Draw(Sender: TObject; Painter: TScenePainter);
  end;

procedure TSunWatcher.Draw(Sender: TObject; Painter: TScenePainter);
begin
  if Painter.BeginShadows(Sun, Box, Version) then
  begin
    Inc(Filled);
    Painter.DrawMesh(Board, BoardLook);
    Painter.DrawMesh(Shelf);
    Painter.EndShadows;
  end;
  while Painter.BeginNearShadows do
  begin
    Inc(FilledNear);
    CastsNear := CastsNear or Painter.CanCast(Vector3(0, 500, 0), 100);
    CastsFar := CastsFar or Painter.CanCast(Vector3(-1.9E6, -1.9E6, 0), 100);
    Painter.DrawMesh(Board, BoardLook);
    Painter.DrawMesh(Shelf);
    Painter.EndShadows;
  end;
  Painter.DrawGroundShadows;
  Painter.DrawMesh(Shelf, ShelfLook);
end;

{ A board of 1000 that floats 1000 above the ground, and a shelf at half of that height to
  its left. The sun is at the right, and halfway up. The board itself is not shown. }
procedure TestShadows(const Folder: string; CanDraw: Boolean);
var
  Form: TForm;
  View: TSceneView;
  Watcher: TSunWatcher;
  Bitmap: TBitmap;
  Texture: TSceneTexture;
  Holes: TBitmap;
  Lit: Integer;
  I: Integer;

  function LightAt(X, Y, Z: Double): Integer;
  var
    PX, PY: Double;
  begin
    View.Camera.Project(Vector3(X, Y, Z), PX, PY);
    Result := Bitmap.Canvas.Pixels[Round(PX), Round(PY)] shr 8 and $FF;
  end;

  procedure Take(const Name: string);
  begin
    View.Invalidate;
    Check(View.CopyTo(Bitmap), 'draws ' + Name + ' ' + View.Error);
    SavePicture(Bitmap, Folder, 'sun-' + Name);
  end;

const
  Corners: array[0..5, 0..1] of Double = ((0, 0), (1, 0), (1, 1), (0, 0), (1, 1), (0, 1));
begin
  CurrentTest := 'Shadows';
  if not CanDraw then Exit;
  Form := TForm.CreateNew(nil);
  Watcher := TSunWatcher.Create;
  Watcher.Board := TSceneMesh.Create;
  Watcher.Shelf := TSceneMesh.Create;
  Watcher.BoardLook := NewLook;
  Watcher.ShelfLook := NewLook;
  Texture := TSceneTexture.Create;
  Bitmap := TBitmap.Create;
  Holes := TBitmap.Create;
  try
    for I := 0 to 5 do
    begin
      Watcher.Board.AddCorner(Vector3(Corners[I, 0] * 1000, Corners[I, 1] * 1000, 1000),
        Vector3(0, 0, 1), Vector3(Corners[I, 0], Corners[I, 1], 1), clWhite);
      Watcher.Shelf.AddCorner(Vector3(Corners[I, 0] * 1500 - 1500, Corners[I, 1] * 400, 500),
        Vector3(0, 0, 1), Vector3(0, 0, 1), $00A0A0A0);
    end;
    Watcher.Box.Clear;
    Watcher.Box.Include(Vector3(-1500, 0, 500));
    Watcher.Box.Include(Vector3(1000, 1000, 1000));
    Watcher.Sun.Direction := Normalize3(Vector3(1, 0, 1));
    Watcher.Sun.Light := 0.8;
    Watcher.Sun.Dark := 0.45;
    Watcher.Sun.OnFaces := True;
    Form.SetBounds(0, 0, 800, 600);
    View := TSceneView.Create(Form);
    View.Parent := Form;
    View.Align := alClient;
    View.ShowAxes := False;
    View.OnDrawScene := Watcher.Draw;
    Form.Show;
    View.Bounds := Watcher.Box;
    View.Camera.LookAt(Vector3(0, 500, 9000), Vector3(0, 500, 0));
    View.ShowSky := False;
    View.GroundColor := clWhite;
    Take('high');
    { On the ground the shadow begins below the left side of the board. }
    CheckNear(255, LightAt(500, 700, 0), 1, 'no shadow right below the board');
    Check(LightAt(-500, 700, 0) < 180, 'but beside it');
    CheckNear(255, LightAt(-1100, 700, 0), 1, 'and only as large as the board');
    Check((LightAt(20, 700, 0) > 250) and (LightAt(-20, 700, 0) < 180), 'at the right place');
    { On the shelf it is moved half as far. }
    Lit := LightAt(-1000, 200, 500);
    Check(Lit > 140, 'the sun is on the shelf');
    Check(LightAt(-250, 200, 500) < Lit div 2 + 10, 'where the board leaves it');
    CheckNear(Lit, LightAt(-530, 200, 500), 1, 'up to here');
    CheckNear(LightAt(-250, 200, 500), LightAt(-470, 200, 500), 1, 'and from here not');
    Check(Watcher.Filled = 1, 'the sun has looked once');
    View.Camera.LookAt(Vector3(4000, -6000, 5000), Vector3(0, 500, 300));
    Take('side');
    Check(LightAt(-500, 700, 0) < 180, 'the same place from the side');
    Check(LightAt(500, 700, 0) > 250, 'and no shadow');
    Check(Watcher.Filled = 1, 'which needs no other look');
    View.Projection := pkParallel;
    Take('parallel');
    Check((LightAt(-500, 700, 0) < 180) and (LightAt(500, 700, 0) > 250), 'parallel');
    View.Projection := pkPerspective;

    { Only on the ground }
    Watcher.Sun.OnFaces := False;
    View.Camera.LookAt(Vector3(0, 500, 9000), Vector3(0, 500, 0));
    Take('ground');
    CheckNear(Lit, LightAt(-250, 200, 500), 2, 'faces keep their light');
    Check(LightAt(-500, 700, 0) < 180, 'the ground does not');
    Watcher.Sun.OnFaces := True;
    Watcher.ShelfLook.InSun := False;
    Take('camera');
    CheckNear(LightAt(-1000, 200, 500), LightAt(-250, 200, 500), 1, 'light from the camera');
    Watcher.ShelfLook.InSun := True;
    Watcher.ShelfLook.Receives := False;
    Take('not received');
    CheckNear(Lit, LightAt(-250, 200, 500), 2, 'the light of the sun, but no shadow');
    Watcher.ShelfLook.Receives := True;
    { Bright colors get less from the sun. The part in the shadow does not change. }
    Watcher.Sun.Dark := 1;
    Watcher.ShelfLook.Color := $00808080;
    Take('usual');
    CheckNear(226, LightAt(-1000, 200, 500), 2, 'much brighter than its color');
    I := LightAt(-250, 200, 500);
    Watcher.ShelfLook.Real := True;
    Take('real');
    CheckNear(144, LightAt(-1000, 200, 500), 2, 'softer light of the sun');
    CheckNear(I, LightAt(-250, 200, 500), 1, 'the same shadow');
    Watcher.ShelfLook.Real := False;
    Watcher.ShelfLook.Color := clNone;
    Watcher.Sun.Dark := 0.45;
    Check(Watcher.FilledNear = 0, 'a small scene needs only one look');
    { In a scene of 4 km one pixel of the only map would be as large as the shelf. }
    Watcher.Box.Include(Vector3(2E6, 2E6, 1000));
    Watcher.Box.Include(Vector3(-2E6, -2E6, 0));
    Take('large scene');
    Check(Watcher.FilledNear = 1, 'a second look at what is near');
    CheckNear(255, LightAt(500, 700, 0), 1, 'as sharp as before');
    Check((LightAt(100, 700, 0) > 250) and (LightAt(-100, 700, 0) < 180), 'at the same place');
    View.Camera.LookAt(Vector3(100, 500, 9000), Vector3(100, 500, 0));
    Take('large scene again');
    Check(Watcher.FilledNear = 1, 'a small step needs no other one');
    { From very near there are several looks, each one at what is farther away. }
    Watcher.FilledNear := 0;
    Watcher.CastsNear := False;
    View.Camera.LookAt(Vector3(-100, 100, 400), Vector3(0, 700, 0));
    Take('large scene from near');
    Check(Watcher.FilledNear = NearMaps, 'as many looks as there can be');
    Check(Watcher.CastsNear and not Watcher.CastsFar, 'they leave out what is elsewhere');
    Check((LightAt(4, 700, 0) > 250) and (LightAt(-4, 700, 0) < 180), 'and a sharp edge');
    I := Watcher.FilledNear;
    View.Camera.LookAt(Vector3(-90, 110, 400), Vector3(10, 700, 0));
    Take('large scene from near again');
    Check(Watcher.FilledNear = I, 'which a small step does not change');
    View.Camera.LookAt(Vector3(0, 500, 9000), Vector3(0, 500, 0));
    Watcher.Box.Clear;
    Watcher.Box.Include(Vector3(-1500, 0, 500));
    Watcher.Box.Include(Vector3(1000, 1000, 1000));
    Watcher.Filled := 1;
    { On glass falls no shadow. The one behind it, on the ground, is as dark at both places. }
    Watcher.ShelfLook.Opacity := 0.5;
    Take('through glass');
    CheckNear(LightAt(-700, 200, 500), LightAt(-250, 200, 500), 1, 'no shadow on glass');
    Watcher.ShelfLook.Opacity := 1;

    { What one can see through, wholly or at some places }
    Watcher.BoardLook.Opacity := 0.5;
    Inc(Watcher.Version);
    Take('glass');
    Check(LightAt(-500, 700, 0) > 250, 'glass throws no shadow');
    Check(Watcher.Filled = 3, 'another version, another look');
    Watcher.BoardLook.Opacity := 1;
    Holes.PixelFormat := pf32bit;
    Holes.SetSize(64, 64);
    for I := 0 to 63 do
    begin
      FillDWord(Holes.ScanLine[I]^, 32, $00FFFFFF);
      FillDWord(PLongWord(Holes.ScanLine[I])[32], 32, $FFFFFFFF);
    end;
    Texture.SetBitmap(Holes, True);
    Watcher.BoardLook.Texture := Texture;
    Inc(Watcher.Version);
    Take('holes');
    Check((LightAt(-700, 700, 0) > 250) and (LightAt(-300, 700, 0) < 180), 'a hole');

    { Without its back, the sun sees it only from the front. }
    Watcher.BoardLook := NewLook;
    Watcher.BoardLook.HasBack := False;
    Inc(Watcher.Version);
    Take('front');
    Check(LightAt(-500, 700, 0) < 180, 'the front throws a shadow');
    Watcher.BoardLook.Place.Z := Vector3(0, 0, -1);
    Watcher.BoardLook.Place.X := Vector3(-1, 0, 0);
    Watcher.BoardLook.Place.Origin := Vector3(1000, 0, 2000);
    Inc(Watcher.Version);
    Take('turned over');
    Check(LightAt(-500, 700, 0) > 250, 'the back does not');

    { At night }
    Watcher.Sun.Direction := Normalize3(Vector3(1, 0, -1));
    Take('night');
    Check(LightAt(-300, 700, 0) > 250, 'no shadow without a sun');
    Check(LightAt(-1000, 200, 500) < Lit div 2 + 10, 'and no light');
  finally
    Holes.Free;
    Bitmap.Free;
    Form.Free;
    Texture.Free;
    Watcher.Board.Free;
    Watcher.Shelf.Free;
    Watcher.Free;
  end;
end;

{ Light }

type
  TLightRow = array[0..63] of LongWord;

const
  { One of each color, and only red }
  OneLight = $81808080;
  RedLight = $81000080;

{ A picture that is 64 wide and 32 high, whose lower half has another row than the upper one }
function LightFile(const Upper, Lower: TLightRow; InRuns: Boolean): TBytes;
const
  Head = '#?RADIANCE'#10'FORMAT=32-bit_rle_rgbe'#10#10'-Y 32 +X 64'#10;
var
  X, Y, Part, Count: Integer;
  Row: TLightRow;

  procedure Add(Value: Byte);
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := Value;
  end;

begin
  Result := nil;
  for X := 1 to Length(Head) do Add(Ord(Head[X]));
  for Y := 0 to 31 do
  begin
    if Y < 16 then Row := Upper else Row := Lower;
    if not InRuns then
    begin
      for X := 0 to 63 do
        for Part := 0 to 3 do Add(Row[X] shr (Part * 8) and $FF);
      Continue;
    end;
    Add(2);
    Add(2);
    Add(0);
    Add(64);
    for Part := 0 to 3 do
    begin
      { The first ones as they are, and the others as runs }
      Add(3);
      for X := 0 to 2 do Add(Row[X] shr (Part * 8) and $FF);
      X := 3;
      while X < 64 do
      begin
        Count := 1;
        while (X + Count < 64) and (Row[X + Count] = Row[X]) do Inc(Count);
        Add(128 + Count);
        Add(Row[X] shr (Part * 8) and $FF);
        Inc(X, Count);
      end;
    end;
  end;
end;

procedure TestLight;
var
  Light: ILightPicture;
  Dark, Bright, Half: TLightRow;
  I, Wide, Tall: Integer;
  Pixels: TArray<LongWord>;
  Data: TBytes;
  Spread: TLightColors;
  Part, More: Double;
  InRuns, Failed: Boolean;
begin
  CurrentTest := 'Light';
  for I := 0 to 63 do
  begin
    Dark[I] := 0;
    Bright[I] := OneLight;
    Half[I] := 0;
    if I >= 32 then Half[I] := RedLight;
  end;
  for InRuns := False to True do
  begin
    Light := TLightPicture.Create(LightFile(Half, Half, InRuns));
    Check((Light.Width = 64) and (Light.Height = 32) and (Light.NumLevels = 7), 'the size');
    { The red axis goes to the middle, and the right half is clockwise from there. }
    CheckNear(1, Light.From(Vector3(0, -1, 0), 0).R, 1e-6, 'red at the right');
    CheckNear(0, Light.From(Vector3(0, -1, 0), 0).G, 1e-6, 'and only red');
    CheckNear(0, Light.From(Vector3(0, 1, 0), 0).R, 1e-6, 'dark at the left');
    CheckNear(0.5, Light.From(Vector3(0, 1, 0), 6).R, 1e-6, 'all of it is half as bright');
    CheckNear(0.5, Light.From(Vector3(1, 0, 0), 0).R, 1e-6, 'between both');
    CheckNear(0.5, Light.From(Vector3(-1, 0, 0), 0).R, 1e-6, 'also where it begins');
  end;
  Light.Pack(0, Wide, Tall, Pixels);
  Check((Wide = 64) and (Tall = 32) and (Length(Pixels) = 64 * 32) and (Pixels[0] = 0) and
    (Pixels[63] = LongWord(16) shl 27 or 256), 'for the card');
  CheckPoint(Vector3(0, -1, 0), LightWay(0.75, 0.5), 'the way to a place');

  Light := TLightPicture.Create(LightFile(Bright, Dark, False));
  Spread := Light.Spread(4, 33);
  CheckNear(1, Spread[0].R, 0.02, 'a face that looks up');
  CheckNear(0.5, Spread[16 * 4].R, 0.01, 'one that looks to the side');
  CheckNear(0, Spread[32 * 4].R, 0.02, 'one that looks down');
  Spread := Light.Mirrored(4, 32, 0.2, 64);
  CheckNear(1, Spread[0].G, 0.01, 'the sky in a mirror');
  CheckNear(0, Spread[31 * 4].G, 0.01, 'the ground in a mirror');
  Check(Length(Light.Layers) = LayerWidth * LayerHeight * NumLayers, 'all layers');
  { As measured in pictures of SketchUp }
  MirrorParts(1, 0.75, 1024, Part, More);
  CheckNear(0.604, Part + More, 0.005, 'a rough mirror');
  MirrorParts(1, 1, 1024, Part, More);
  CheckNear(0.311, Part + More, 0.006, 'a very rough one');
  MirrorParts(0.3, 0.05, 1024, Part, More);
  CheckNear(1, Part + More, 0.01, 'a smooth one gives all back');

  Data := LightFile(Half, Half, True);
  for I := 0 to 3 do
  begin
    Failed := False;
    try
      case I of
        0: TLightPicture.Create(Copy(Data, 0, Length(Data) - 1)).Free;
        1: TLightPicture.Create(Copy(Data, 0, 20)).Free;
        2: TLightPicture.Create(nil).Free;
        3:
          begin
            { A run that is longer than the row }
            Data[Length(Data) - 2] := 255;
            TLightPicture.Create(Data).Free;
          end;
      end;
    except
      on ELightError do Failed := True;
    end;
    Check(Failed, Format('damaged file %d', [I]));
  end;
end;

procedure TestExr;
const
  Files: array[0..5] of string = (ExrPlain, ExrRuns, ExrTiles, ExrPiz, ExrPxr24, ExrB44);
var
  Data, Damaged: TBytes;
  Pixels: TArray<LongWord>;
  Light: ILightPicture;
  Text: string;
  I, X, Y, Wide, Tall, Wrong: Integer;
  Read: LongWord;
  Scale: Double;
begin
  CurrentTest := 'Exr';
  RandSeed := 7;
  for I := 0 to High(Files) do
  begin
    Text := DecodeStringBase64(Files[I]);
    Data := nil;
    SetLength(Data, Length(Text));
    Move(Text[1], Data[0], Length(Text));
    ReadExr(Data, Wide, Tall, Pixels);
    Check((Wide = 24) and (Tall = 12) and (Length(Pixels) = 24 * 12),
      Format('the size of picture %d', [I]));
    Wrong := 0;
    for Y := 0 to Tall - 1 do
      for X := 0 to Wide - 1 do
      begin
        Scale := Power(2, Integer(Pixels[Y * Wide + X] shr 24) - 136);
        Read := Pixels[Y * Wide + X];
        if I = High(Files) then
        begin
          if (Read and 255 * Scale <> 1) or (Read shr 8 and 255 * Scale <> 2) or
            (Read shr 16 and 255 * Scale <> 0.5) then Inc(Wrong);
        end
        else if (Abs(Read and 255 * Scale - X / 8) > Scale) or
          (Abs(Read shr 8 and 255 * Scale - Y / 4) > Scale) or
          (Abs(Read shr 16 and 255 * Scale - (X xor Y) / 16) > Scale) then Inc(Wrong);
      end;
    Check(Wrong = 0, Format('%d pixels of picture %d', [Wrong, I]));
    { A damaged file is refused or gives another picture, and nothing else. }
    for X := 1 to 60 do
    begin
      Damaged := Copy(Data);
      if Odd(X) then
        Damaged[Random(Length(Data))] := Random(256)
      else
        SetLength(Damaged, Random(Length(Data)));
      try
        ReadExr(Damaged, Wide, Tall, Pixels);
      except
        on EExrError do;
      end;
    end;
    { For all that is around a model }
    Check(TLightPicture.CanRead(Data), 'a picture with light in it');
    Light := TLightPicture.Create(Data);
    Check((Light.Width = 24) and (Light.Height = 12), 'it is one');
    { Its compression: DWA }
    X := Pos('compression'#0'compression'#0, Text) + 27;
    Data[X] := 8;
    try
      TLightPicture.Create(Data).Free;
      Check(False, 'DWA');
    except
      on E: ELightError do Check(Pos('DWA', E.Message) > 0, E.Message);
    end;
  end;
end;

procedure TestWithoutOpenGL;
var
  Form: TForm;
  View: TSceneView;
  Bitmap: TBitmap;
begin
  CurrentTest := 'Without OpenGL';
  Form := TForm.CreateNew(nil);
  Bitmap := TBitmap.Create;
  try
    View := TSceneView.Create(Form);
    View.Parent := Form;
    Form.Show;
    Check(not View.CopyTo(Bitmap), 'tells that it cannot draw');
  finally
    Bitmap.Free;
    Form.Free;
  end;
end;

var
  CanDraw: Boolean;
begin
  Application.Initialize;
  TestProjection;
  TestShift;
  TestMoves;
  TestViews;
  TestPlaces;
  TestOrder;
  TestLight;
  TestExr;
  TestWithoutOpenGL;
  CanDraw := StartOffscreenScenes;
  if not CanDraw then
    WriteLn('Scene tests: nothing is drawn without OSMesa.');
  TestControl(ParamStr(1), CanDraw);
  TestPicture(ParamStr(1), CanDraw);
  TestText(ParamStr(1), CanDraw);
  TestLook(ParamStr(1), CanDraw);
  TestProfiles(ParamStr(1), CanDraw);
  TestShadows(ParamStr(1), CanDraw);
  WriteLn(Format('Scene tests: %d checks, %d failures', [Checks, Failures]));
  if Failures > 0 then Halt(1);
end.
