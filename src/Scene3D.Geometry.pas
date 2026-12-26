{ Points in space and the camera that looks at them. Nothing here draws. Z goes up, and
  lengths have whatever unit the program chooses. }
unit Scene3D.Geometry;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Math;

type
  TVector3 = record
    X, Y, Z: Double;
  end;

  { A half line. Direction has the length 1. }
  TRay3 = record
    Origin, Direction: TVector3;
  end;

  { Where something is put: the vectors that its axes become, and the place of its origin.
    It can be turned, larger or smaller, slanted and mirrored there. }
  TPlace3 = record
    X, Y, Z, Origin: TVector3;
  end;

  { In columns, as OpenGL reads it }
  TMatrix4 = array[0..15] of Single;

  { The smallest box around some points. A new one is empty. }
  TBox3 = record
    Min, Max: TVector3;
    Filled: Boolean;
    procedure Clear;
    procedure Include(const P: TVector3);
    function Center: TVector3;
    { Half of the diagonal }
    function Radius: Double;
  end;

  { How a line is broken. From lpShortDash on they are the ones of SketchUp. }
  TLinePattern = (lpSolid, lpDotted, lpDashed, lpShortDash, lpDash, lpDot, lpDashDot,
    lpDashDoubleDot, lpDashTripleDot, lpDoubleDashDot, lpDoubleDashDoubleDot,
    lpDoubleDashTripleDot, lpLongDashDash, lpLongDashDoubleDash);

  { One long dash, then some shorter ones and some dots, with a gap after each of them. A dot
    is as long as the line is thick. The unit is a pixel of the usual size. }
  TPatternShape = record
    Long, Dash, Gap: Single;
    Dashes, Dots: Integer;
  end;

  TProjectionKind = (pkPerspective, pkParallel);

  TStandardView = (svTop, svBottom, svFront, svBack, svLeft, svRight, svIso);

  { Where the picture is taken from. The horizon stays level: the camera turns around the
    Z axis and tilts. It is only rolled when LookAt is told so, until it turns the next
    time. Places in the picture are in the same unit as ViewWidth and ViewHeight, from the
    top left. }
  TCamera3D = class
  private
    FEye, FForward, FUp: TVector3;
    FDistance: Double;
    FFieldOfView: Double;
    FProjection: TProjectionKind;
    FViewWidth, FViewHeight: Integer;
    FNear, FFar: Double;
    function GetRight: TVector3;
    function GetTarget: TVector3;
    function GetLevel: Boolean;
    procedure SetDistance(Value: Double);
    procedure SetFieldOfView(Value: Double);
    function HalfHeight: Double;
    function HalfWidth: Double;
  public
    constructor Create;
    procedure Assign(Source: TCamera3D);
    procedure SetViewSize(Width, Height: Integer);
    procedure LookAt(const Eye, Target: TVector3); overload;
    { Up is the direction that goes up in the picture, as nearly as it can. }
    procedure LookAt(const Eye, Target, Up: TVector3); overload;
    { Looks along Direction, and leaves the target where it is }
    procedure SetDirection(const Direction: TVector3);
    procedure SetStandardView(View: TStandardView);
    { Turns around a point by angles in degrees. The tilt ends when the camera looks
      straight up or down. A rolled camera becomes level first. }
    procedure Orbit(Turn, Tilt: Double; const Pivot: TVector3);
    { Moves the camera so that Point, which was seen at X1, Y1, is seen at X2, Y2 }
    procedure Pan(X1, Y1, X2, Y2: Double; const Point: TVector3);
    { Goes closer to a point, which stays at its place in the picture. A Factor of 2 shows
      things around it twice as large. }
    procedure Zoom(Factor: Double; const Point: TVector3);
    { Shows the whole box as large as possible, from the same side }
    procedure ZoomExtents(const Box: TBox3);
    { Chooses the depth so that everything in the box is seen }
    procedure FitDepth(const Box: TBox3);
    function RayAt(X, Y: Double): TRay3;
    { False when the point is behind the camera }
    function Project(const P: TVector3; out X, Y: Double): Boolean;
    { How far a point is in front of the camera }
    function DepthOf(const P: TVector3): Double;
    { The length of one unit of the picture at a point }
    function UnitsPerPixel(const P: TVector3): Double;
    { Whether some of a ball is in the picture. Pixels is how large it looks across. }
    function Shows(const Center: TVector3; Radius: Double; out Pixels: Double): Boolean;
    { From space to the clip space of OpenGL. The first one takes positions relative to
      the eye, which keeps them exact far away from the origin. }
    function RelativeMatrix: TMatrix4;
    { Where the picture ends: added to Forward they lead to the middle of its right and
      upper edges. The size is that at distance 1 with perspective, and else the real one. }
    procedure GetEdges(out ToRight, ToTop: TVector3);
    property Eye: TVector3 read FEye;
    property Forward: TVector3 read FForward;
    property Up: TVector3 read FUp;
    property Right: TVector3 read GetRight;
    { False when the picture is tilted to a side or upside down }
    property Level: Boolean read GetLevel;
    { What the camera looks at, and how far away that is }
    property Target: TVector3 read GetTarget;
    property Distance: Double read FDistance write SetDistance;
    { The angle between the lower and the upper edge, in degrees }
    property FieldOfView: Double read FFieldOfView write SetFieldOfView;
    property Projection: TProjectionKind read FProjection write FProjection;
    property ViewWidth: Integer read FViewWidth;
    property ViewHeight: Integer read FViewHeight;
    property NearDepth: Double read FNear;
    property FarDepth: Double read FFar;
  end;

function Vector3(X, Y, Z: Double): TVector3;
function Add3(const A, B: TVector3): TVector3;
function Sub3(const A, B: TVector3): TVector3;
function Scale3(const A: TVector3; Factor: Double): TVector3;
function Dot3(const A, B: TVector3): Double;
function Cross3(const A, B: TVector3): TVector3;
function Length3(const A: TVector3): Double;
{ A vector without a length stays as it is. }
function Normalize3(const A: TVector3): TVector3;
{ Turns A around an axis of the length 1, by an angle in radians }
function Rotate3(const A, Axis: TVector3; Angle: Double): TVector3;
function PointOnRay(const Ray: TRay3; Distance: Double): TVector3;
{ False when the ray does not meet the plane }
function RayMeetsPlane(const Ray: TRay3; const Point, Normal: TVector3;
  out Distance: Double): Boolean;

{ Where a point of the thing that is put there comes to, and a direction }
function PlacePoint(const Place: TPlace3; const P: TVector3): TVector3;
function PlaceVector(const Place: TPlace3; const V: TVector3): TVector3;
{ The direction that a face gets which looks along Normal. It has the length 1. }
function PlaceNormal(const Place: TPlace3; const Normal: TVector3): TVector3;
{ Inner is put into something that is put at Outer. }
function PlaceInside(const Outer, Inner: TPlace3): TPlace3;
{ The way back. False when the place is flat, so that there is none. }
function InvertPlace(const Place: TPlace3; out Back: TPlace3): Boolean;
{ How many times larger the space inside gets. Less than zero when it is mirrored. }
function PlaceSize(const Place: TPlace3): Double;
function PlaceBox(const Place: TPlace3; const Box: TBox3): TBox3;

const
  PatternShapes: array[TLinePattern] of TPatternShape = (
    (Long: 0; Dash: 1; Gap: 0; Dashes: 1; Dots: 0),
    (Long: 0; Dash: 1.5; Gap: 2.5; Dashes: 1; Dots: 0),
    (Long: 0; Dash: 6; Gap: 3; Dashes: 1; Dots: 0),
    (Long: 0; Dash: 6; Gap: 6; Dashes: 1; Dots: 0),
    (Long: 0; Dash: 12; Gap: 6; Dashes: 1; Dots: 0),
    (Long: 0; Dash: 0; Gap: 6; Dashes: 0; Dots: 1),
    (Long: 0; Dash: 12; Gap: 6; Dashes: 1; Dots: 1),
    (Long: 0; Dash: 12; Gap: 6; Dashes: 1; Dots: 2),
    (Long: 0; Dash: 12; Gap: 6; Dashes: 1; Dots: 3),
    (Long: 0; Dash: 12; Gap: 6; Dashes: 2; Dots: 1),
    (Long: 0; Dash: 12; Gap: 6; Dashes: 2; Dots: 2),
    (Long: 0; Dash: 12; Gap: 6; Dashes: 2; Dots: 3),
    (Long: 36; Dash: 12; Gap: 10; Dashes: 1; Dots: 0),
    (Long: 36; Dash: 12; Gap: 10; Dashes: 2; Dots: 0));

  { Leaves everything as it is }
  NoPlace3: TPlace3 = (X: (X: 1; Y: 0; Z: 0); Y: (X: 0; Y: 1; Z: 0); Z: (X: 0; Y: 0; Z: 1);
    Origin: (X: 0; Y: 0; Z: 0));

implementation

const
  MinDistance = 1e-3;
  MaxDistance = 1e9;

function Vector3(X, Y, Z: Double): TVector3;
begin
  Result.X := X;
  Result.Y := Y;
  Result.Z := Z;
end;

function Add3(const A, B: TVector3): TVector3;
begin
  Result.X := A.X + B.X;
  Result.Y := A.Y + B.Y;
  Result.Z := A.Z + B.Z;
end;

function Sub3(const A, B: TVector3): TVector3;
begin
  Result.X := A.X - B.X;
  Result.Y := A.Y - B.Y;
  Result.Z := A.Z - B.Z;
end;

function Scale3(const A: TVector3; Factor: Double): TVector3;
begin
  Result.X := A.X * Factor;
  Result.Y := A.Y * Factor;
  Result.Z := A.Z * Factor;
end;

function Dot3(const A, B: TVector3): Double;
begin
  Result := A.X * B.X + A.Y * B.Y + A.Z * B.Z;
end;

function Cross3(const A, B: TVector3): TVector3;
begin
  Result := Vector3(A.Y * B.Z - A.Z * B.Y, A.Z * B.X - A.X * B.Z, A.X * B.Y - A.Y * B.X);
end;

function Length3(const A: TVector3): Double;
begin
  Result := Sqrt(Dot3(A, A));
end;

function Normalize3(const A: TVector3): TVector3;
var
  L: Double;
begin
  L := Length3(A);
  if L < 1e-30 then Exit(A);
  Result := Scale3(A, 1 / L);
end;

function Rotate3(const A, Axis: TVector3; Angle: Double): TVector3;
var
  S, C: Double;
begin
  S := Sin(Angle);
  C := Cos(Angle);
  Result := Add3(Add3(Scale3(A, C), Scale3(Cross3(Axis, A), S)),
    Scale3(Axis, Dot3(Axis, A) * (1 - C)));
end;

function PointOnRay(const Ray: TRay3; Distance: Double): TVector3;
begin
  Result := Add3(Ray.Origin, Scale3(Ray.Direction, Distance));
end;

function RayMeetsPlane(const Ray: TRay3; const Point, Normal: TVector3;
  out Distance: Double): Boolean;
var
  Slope: Double;
begin
  Distance := 0;
  Slope := Dot3(Ray.Direction, Normal);
  if Abs(Slope) < 1e-12 then Exit(False);
  Distance := Dot3(Sub3(Point, Ray.Origin), Normal) / Slope;
  Result := Distance >= 0;
end;

{ Places }

function PlaceVector(const Place: TPlace3; const V: TVector3): TVector3;
begin
  Result := Vector3(Place.X.X * V.X + Place.Y.X * V.Y + Place.Z.X * V.Z,
    Place.X.Y * V.X + Place.Y.Y * V.Y + Place.Z.Y * V.Z,
    Place.X.Z * V.X + Place.Y.Z * V.Y + Place.Z.Z * V.Z);
end;

function PlacePoint(const Place: TPlace3; const P: TVector3): TVector3;
begin
  Result := Add3(PlaceVector(Place, P), Place.Origin);
end;

function PlaceSize(const Place: TPlace3): Double;
begin
  Result := Dot3(Place.X, Cross3(Place.Y, Place.Z));
end;

function PlaceNormal(const Place: TPlace3; const Normal: TVector3): TVector3;
begin
  Result := Add3(Add3(Scale3(Cross3(Place.Y, Place.Z), Normal.X),
    Scale3(Cross3(Place.Z, Place.X), Normal.Y)), Scale3(Cross3(Place.X, Place.Y), Normal.Z));
  if PlaceSize(Place) < 0 then
    Result := Scale3(Result, -1);
  Result := Normalize3(Result);
end;

function PlaceInside(const Outer, Inner: TPlace3): TPlace3;
begin
  Result.X := PlaceVector(Outer, Inner.X);
  Result.Y := PlaceVector(Outer, Inner.Y);
  Result.Z := PlaceVector(Outer, Inner.Z);
  Result.Origin := PlacePoint(Outer, Inner.Origin);
end;

function InvertPlace(const Place: TPlace3; out Back: TPlace3): Boolean;
var
  A, B, C: TVector3;
  Size: Double;
begin
  Back := NoPlace3;
  Size := PlaceSize(Place);
  Result := Abs(Size) > 1e-12 * Length3(Place.X) * Length3(Place.Y) * Length3(Place.Z);
  if not Result then Exit;
  A := Scale3(Cross3(Place.Y, Place.Z), 1 / Size);
  B := Scale3(Cross3(Place.Z, Place.X), 1 / Size);
  C := Scale3(Cross3(Place.X, Place.Y), 1 / Size);
  Back.X := Vector3(A.X, B.X, C.X);
  Back.Y := Vector3(A.Y, B.Y, C.Y);
  Back.Z := Vector3(A.Z, B.Z, C.Z);
  Back.Origin := Scale3(PlaceVector(Back, Place.Origin), -1);
end;

function PlaceBox(const Place: TPlace3; const Box: TBox3): TBox3;
var
  I: Integer;
  P: TVector3;
begin
  Result.Clear;
  if not Box.Filled then Exit;
  for I := 0 to 7 do
  begin
    P := Box.Min;
    if I and 1 <> 0 then P.X := Box.Max.X;
    if I and 2 <> 0 then P.Y := Box.Max.Y;
    if I and 4 <> 0 then P.Z := Box.Max.Z;
    Result.Include(PlacePoint(Place, P));
  end;
end;

{ TBox3 }

procedure TBox3.Clear;
begin
  Filled := False;
  Min := Vector3(0, 0, 0);
  Max := Min;
end;

procedure TBox3.Include(const P: TVector3);
begin
  if not Filled then
  begin
    Filled := True;
    Min := P;
    Max := P;
    Exit;
  end;
  Min := Vector3(Math.Min(Min.X, P.X), Math.Min(Min.Y, P.Y), Math.Min(Min.Z, P.Z));
  Max := Vector3(Math.Max(Max.X, P.X), Math.Max(Max.Y, P.Y), Math.Max(Max.Z, P.Z));
end;

function TBox3.Center: TVector3;
begin
  Result := Scale3(Add3(Min, Max), 0.5);
end;

function TBox3.Radius: Double;
begin
  Result := Length3(Sub3(Max, Min)) / 2;
end;

{ TCamera3D }

constructor TCamera3D.Create;
begin
  inherited Create;
  FFieldOfView := 35;
  FViewWidth := 1;
  FViewHeight := 1;
  FNear := 1;
  FFar := 1000;
  LookAt(Vector3(-5, -10, 5), Vector3(0, 0, 0));
end;

procedure TCamera3D.Assign(Source: TCamera3D);
begin
  FEye := Source.FEye;
  FForward := Source.FForward;
  FUp := Source.FUp;
  FDistance := Source.FDistance;
  FFieldOfView := Source.FFieldOfView;
  FProjection := Source.FProjection;
  FNear := Source.FNear;
  FFar := Source.FFar;
end;

procedure TCamera3D.SetViewSize(Width, Height: Integer);
begin
  FViewWidth := Max(1, Width);
  FViewHeight := Max(1, Height);
end;

function TCamera3D.GetRight: TVector3;
begin
  Result := Cross3(FForward, FUp);
end;

function TCamera3D.GetTarget: TVector3;
begin
  Result := Add3(FEye, Scale3(FForward, FDistance));
end;

procedure TCamera3D.SetDistance(Value: Double);
var
  Old: TVector3;
begin
  Old := Target;
  FDistance := EnsureRange(Value, MinDistance, MaxDistance);
  FEye := Sub3(Old, Scale3(FForward, FDistance));
end;

procedure TCamera3D.SetFieldOfView(Value: Double);
begin
  FFieldOfView := EnsureRange(Value, 1, 120);
end;

function TCamera3D.HalfHeight: Double;
begin
  Result := Tan(DegToRad(FFieldOfView) / 2);
end;

function TCamera3D.HalfWidth: Double;
begin
  Result := HalfHeight * FViewWidth / FViewHeight;
end;

procedure TCamera3D.LookAt(const Eye, Target: TVector3);
var
  Way: TVector3;
begin
  Way := Sub3(Target, Eye);
  if Length3(Way) < MinDistance then Exit;
  FDistance := Length3(Way);
  FEye := Eye;
  FForward := Normalize3(Way);
  { Straight down or up, the Y axis goes up in the picture. }
  if Abs(FForward.Z) > 1 - 1e-12 then
  begin
    FForward := Vector3(0, 0, Sign(FForward.Z));
    FUp := Vector3(0, 1, 0);
    Exit;
  end;
  FUp := Normalize3(Sub3(Vector3(0, 0, 1), Scale3(FForward, FForward.Z)));
end;

procedure TCamera3D.LookAt(const Eye, Target, Up: TVector3);
var
  Way: TVector3;
begin
  LookAt(Eye, Target);
  Way := Sub3(Up, Scale3(FForward, Dot3(Up, FForward)));
  if Length3(Way) > 1e-9 * Length3(Up) then
    FUp := Normalize3(Way);
end;

function TCamera3D.GetLevel: Boolean;
const
  Rounding = 1e-6;
begin
  Result := (Abs(Right.Z) < Rounding) and (FUp.Z > -Rounding);
end;

procedure TCamera3D.SetDirection(const Direction: TVector3);
var
  Old: TVector3;
begin
  if Length3(Direction) < 1e-12 then Exit;
  Old := Target;
  LookAt(Sub3(Old, Scale3(Normalize3(Direction), FDistance)), Old);
end;

procedure TCamera3D.SetStandardView(View: TStandardView);
var
  X, Y: Double;
begin
  case View of
    svTop: SetDirection(Vector3(0, 0, -1));
    svBottom: SetDirection(Vector3(0, 0, 1));
    svFront: SetDirection(Vector3(0, 1, 0));
    svBack: SetDirection(Vector3(0, -1, 0));
    svLeft: SetDirection(Vector3(1, 0, 0));
    svRight: SetDirection(Vector3(-1, 0, 0));
    svIso:
      begin
        { From the corner that is nearest to where the camera is now }
        X := 1;
        Y := 1;
        if FForward.X + FUp.X * Ord(FForward.Z < -0.999) < -1e-9 then X := -1;
        if FForward.Y + FUp.Y * Ord(FForward.Z < -0.999) < -1e-9 then Y := -1;
        SetDirection(Vector3(X, Y, -1));
      end;
  end;
end;

procedure TCamera3D.Orbit(Turn, Tilt: Double; const Pivot: TVector3);
var
  Angle, Pitch: Double;
  Axis, Way: TVector3;

  procedure Rotate(const Around: TVector3; By: Double);
  begin
    Way := Rotate3(Way, Around, By);
    FForward := Normalize3(Rotate3(FForward, Around, By));
    FUp := Rotate3(FUp, Around, By);
  end;

begin
  if not Level then
    LookAt(FEye, Target);
  Way := Sub3(FEye, Pivot);
  Rotate(Vector3(0, 0, 1), DegToRad(Turn));
  Pitch := ArcSin(EnsureRange(FForward.Z, -1, 1));
  Angle := EnsureRange(Pitch + DegToRad(Tilt), -Pi / 2, Pi / 2) - Pitch;
  Axis := Normalize3(GetRight);
  { The right side stays level, whatever the rounding does. }
  Axis.Z := 0;
  Axis := Normalize3(Axis);
  Rotate(Axis, Angle);
  FUp := Normalize3(Cross3(Axis, FForward));
  FEye := Add3(Pivot, Way);
end;

function TCamera3D.Shows(const Center: TVector3; Radius: Double; out Pixels: Double): Boolean;
var
  Way: TVector3;
  Depth, Wide, High: Double;
begin
  Way := Sub3(Center, FEye);
  Depth := Dot3(Way, FForward);
  High := HalfHeight;
  Wide := HalfWidth;
  if FProjection = pkParallel then
  begin
    High := High * FDistance;
    Wide := Wide * FDistance;
    Pixels := Radius / High * FViewHeight;
    Exit((Abs(Dot3(Way, Right)) <= Wide + Radius) and (Abs(Dot3(Way, FUp)) <= High + Radius));
  end;
  Pixels := MaxDouble;
  if Depth > Radius then
    Pixels := Radius / (Depth * High) * FViewHeight;
  { How far outside of the planes at the four sides it is }
  Result := (Depth > -Radius) and
    ((Abs(Dot3(Way, Right)) - Depth * Wide) / Sqrt(1 + Sqr(Wide)) <= Radius) and
    ((Abs(Dot3(Way, FUp)) - Depth * High) / Sqrt(1 + Sqr(High)) <= Radius);
end;

function TCamera3D.DepthOf(const P: TVector3): Double;
begin
  Result := Dot3(Sub3(P, FEye), FForward);
end;

function TCamera3D.UnitsPerPixel(const P: TVector3): Double;
begin
  Result := 2 * HalfHeight / FViewHeight;
  if FProjection = pkParallel then
    Result := Result * FDistance
  else
    Result := Result * Max(DepthOf(P), MinDistance);
end;

procedure TCamera3D.Pan(X1, Y1, X2, Y2: Double; const Point: TVector3);
var
  Size: Double;
begin
  Size := UnitsPerPixel(Point);
  FEye := Add3(FEye, Add3(Scale3(GetRight, (X1 - X2) * Size), Scale3(FUp, (Y2 - Y1) * Size)));
end;

procedure TCamera3D.Zoom(Factor: Double; const Point: TVector3);
var
  NewDistance: Double;
begin
  if Factor <= 0 then Exit;
  NewDistance := EnsureRange(FDistance / Factor, MinDistance, MaxDistance);
  Factor := NewDistance / FDistance;
  FEye := Add3(Point, Scale3(Sub3(FEye, Point), Factor));
  FDistance := NewDistance;
end;

procedure TCamera3D.ZoomExtents(const Box: TBox3);
var
  Center, P, Side: TVector3;
  X, Y, Z, Needed: Double;
  I: Integer;
begin
  if not Box.Filled then Exit;
  Center := Box.Center;
  Side := GetRight;
  Needed := 0;
  for I := 0 to 7 do
  begin
    P := Box.Min;
    if I and 1 <> 0 then P.X := Box.Max.X;
    if I and 2 <> 0 then P.Y := Box.Max.Y;
    if I and 4 <> 0 then P.Z := Box.Max.Z;
    P := Sub3(P, Center);
    X := Abs(Dot3(P, Side)) / HalfWidth;
    Y := Abs(Dot3(P, FUp)) / HalfHeight;
    Z := 0;
    if FProjection = pkPerspective then
      Z := Dot3(P, FForward);
    Needed := Max(Needed, Max(X, Y) - Z);
  end;
  if Needed < MinDistance then
    Needed := FDistance;
  { A small margin }
  FDistance := EnsureRange(Needed * 1.08, MinDistance, MaxDistance);
  FEye := Sub3(Center, Scale3(FForward, FDistance));
end;

procedure TCamera3D.FitDepth(const Box: TBox3);
var
  Middle, Size: Double;
begin
  Middle := FDistance;
  Size := FDistance;
  if Box.Filled then
  begin
    Middle := DepthOf(Box.Center);
    Size := Max(Box.Radius, 1e-3) * 1.01;
  end;
  if FProjection = pkParallel then
  begin
    { There is no eye that anything could be behind. }
    FNear := Middle - Size;
    FFar := Middle + Size;
    Exit;
  end;
  FFar := Max(Middle + Size, FDistance * 0.01);
  { More would leave too few steps of the depth buffer for what is far away. }
  FNear := Max(Middle - Size, FFar / 20000);
end;

function TCamera3D.RayAt(X, Y: Double): TRay3;
var
  Side, Height: TVector3;
begin
  Side := Scale3(GetRight, (2 * X / FViewWidth - 1) * HalfWidth);
  Height := Scale3(FUp, (1 - 2 * Y / FViewHeight) * HalfHeight);
  if FProjection = pkParallel then
  begin
    Result.Origin := Add3(FEye, Scale3(Add3(Side, Height), FDistance));
    Result.Direction := FForward;
  end
  else
  begin
    Result.Origin := FEye;
    Result.Direction := Normalize3(Add3(FForward, Add3(Side, Height)));
  end;
end;

function TCamera3D.Project(const P: TVector3; out X, Y: Double): Boolean;
var
  Way: TVector3;
  Depth: Double;
begin
  X := 0;
  Y := 0;
  Way := Sub3(P, FEye);
  Depth := FDistance;
  if FProjection = pkPerspective then
  begin
    Depth := Dot3(Way, FForward);
    if Depth <= 0 then Exit(False);
  end;
  X := (Dot3(Way, GetRight) / (Depth * HalfWidth) + 1) * FViewWidth / 2;
  Y := (1 - Dot3(Way, FUp) / (Depth * HalfHeight)) * FViewHeight / 2;
  Result := True;
end;

function TCamera3D.RelativeMatrix: TMatrix4;
var
  Side: TVector3;
  A, B, ScaleX, ScaleY: Double;

  procedure Row(Index: Integer; const V: TVector3; Factor, Last: Double);
  begin
    Result[Index] := V.X * Factor;
    Result[4 + Index] := V.Y * Factor;
    Result[8 + Index] := V.Z * Factor;
    Result[12 + Index] := Last;
  end;

begin
  Side := GetRight;
  ScaleX := 1 / HalfWidth;
  ScaleY := 1 / HalfHeight;
  if FProjection = pkParallel then
  begin
    Row(0, Side, ScaleX / FDistance, 0);
    Row(1, FUp, ScaleY / FDistance, 0);
    Row(2, FForward, 2 / (FFar - FNear), -(FFar + FNear) / (FFar - FNear));
    Row(3, FForward, 0, 1);
    Exit;
  end;
  A := (FFar + FNear) / (FFar - FNear);
  B := -2 * FFar * FNear / (FFar - FNear);
  Row(0, Side, ScaleX, 0);
  Row(1, FUp, ScaleY, 0);
  Row(2, FForward, A, B);
  Row(3, FForward, 1, 0);
end;

procedure TCamera3D.GetEdges(out ToRight, ToTop: TVector3);
var
  Size: Double;
begin
  Size := 1;
  if FProjection = pkParallel then
    Size := FDistance;
  ToRight := Scale3(GetRight, HalfWidth * Size);
  ToTop := Scale3(FUp, HalfHeight * Size);
end;

end.
