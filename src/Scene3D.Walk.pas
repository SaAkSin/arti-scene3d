{ Walking through a scene: a camera at the height of eyes, which goes up and down stairs and
  does not go through walls. }
unit Scene3D.Walk;

{$mode delphi}{$H+}

interface

uses
  Math, Scene3D.Geometry;

type
  { What a ray meets first, as the distance along it }
  TMeetRay = function(const Ray: TRay3; out Way: Double): Boolean of object;

  TWalker = class
  private
    FCamera: TCamera3D;
    FMeets: TMeetRay;
    FEyeHeight, FAbove: Double;
    FFollows: Boolean;
    function FloorUnder(const P: TVector3; out Z: Double): Boolean;
    function Blocked(const P, Way: TVector3; Length: Double): Boolean;
  public
    { Meets can be nil for a scene without walls. }
    constructor Create(Camera: TCamera3D; const Meets: TMeetRay);
    { Remembers how high the eye is above the floor, which Go keeps. Call this before the first
      step, and after the camera went somewhere else. }
    procedure Start;
    { Goes ahead, or back when it is less than zero. Returns False when a wall is in the way.
      With Through nothing is. }
    function Go(Length: Double; Through: Boolean = False): Boolean;
    { Goes up and to the right without a look at walls and floors }
    procedure Float(Right, Up: Double);
    { Puts the eye above a point and looks ahead, as level as somebody who stands there }
    procedure Stand(const Floor: TVector3);
    { The same with a look to a point }
    procedure StandAndLook(const Floor, Target: TVector3);
    { Of the one who walks. The parts of the body are measured with it. }
    property EyeHeight: Double read FEyeHeight write FEyeHeight;
    { How high the eye is now }
    property Above: Double read FAbove;
  end;

const
  { 5'6" in millimeters }
  UsualEyeHeight = 1676.4;

implementation

const
  { Parts of the eye height: what one can step onto, and how close one gets to a wall }
  StepPart = 0.35;
  WallPart = 0.15;
  { Who is higher above the floor than this many eyes flies, and does not follow it. }
  FlyingFrom = 2.5;

constructor TWalker.Create(Camera: TCamera3D; const Meets: TMeetRay);
begin
  inherited Create;
  FCamera := Camera;
  FMeets := Meets;
  FEyeHeight := UsualEyeHeight;
end;

{ Without anything below it is the ground. }
function TWalker.FloorUnder(const P: TVector3; out Z: Double): Boolean;
var
  Ray: TRay3;
  Way: Double;
begin
  Ray.Origin := P;
  Ray.Direction := Vector3(0, 0, -1);
  Result := Assigned(FMeets) and FMeets(Ray, Way);
  if Result then
    Z := P.Z - Way
  else
  begin
    Z := 0;
    Result := P.Z > 0;
  end;
end;

{ Looks at the height of the eyes and just above what one can step onto. }
function TWalker.Blocked(const P, Way: TVector3; Length: Double): Boolean;
var
  Ray: TRay3;
  Distance, Reach: Double;
  I: Integer;
begin
  Result := False;
  if not Assigned(FMeets) then Exit;
  Reach := Length + FEyeHeight * WallPart;
  Ray.Direction := Way;
  for I := 0 to 1 do
  begin
    Ray.Origin := P;
    if I = 1 then
    begin
      if not FFollows then Break;
      Ray.Origin.Z := P.Z - FAbove + FEyeHeight * StepPart;
    end;
    if FMeets(Ray, Distance) and (Distance < Reach) then Exit(True);
  end;
end;

procedure TWalker.Start;
var
  Z: Double;
begin
  FFollows := FloorUnder(FCamera.Eye, Z);
  FAbove := FEyeHeight;
  if not FFollows then Exit;
  FAbove := FCamera.Eye.Z - Z;
  FFollows := FAbove <= FEyeHeight * FlyingFrom;
end;

function TWalker.Go(Length: Double; Through: Boolean): Boolean;
var
  Way, P: TVector3;
  Z: Double;
begin
  Result := False;
  Way := FCamera.Forward;
  { Who looks straight down goes to where the picture is up. }
  if Sqr(Way.X) + Sqr(Way.Y) < 1e-6 then
    Way := Scale3(FCamera.Up, -Sign(Way.Z));
  Way.Z := 0;
  Way := Normalize3(Way);
  if Length < 0 then Way := Scale3(Way, -1);
  Length := Abs(Length);
  P := FCamera.Eye;
  if not Through and Blocked(P, Way, Length) then Exit;
  P := Add3(P, Scale3(Way, Length));
  if FFollows and FloorUnder(P, Z) then
  begin
    { A table is not a step. }
    if not Through and (Z > P.Z - FAbove + FEyeHeight * StepPart) then Exit;
    P.Z := Z + FAbove;
  end;
  FCamera.MoveBy(Sub3(P, FCamera.Eye));
  Result := True;
end;

procedure TWalker.Float(Right, Up: Double);
begin
  FCamera.MoveBy(Add3(Scale3(FCamera.Right, Right), Vector3(0, 0, Up)));
  Start;
end;

procedure TWalker.Stand(const Floor: TVector3);
var
  Eye, Way: TVector3;
begin
  Way := FCamera.Forward;
  if Sqr(Way.X) + Sqr(Way.Y) < 1e-6 then
    Way := Scale3(FCamera.Up, -Sign(Way.Z));
  Way.Z := 0;
  Eye := Vector3(Floor.X, Floor.Y, Floor.Z + FEyeHeight);
  FCamera.LookAt(Eye, Add3(Eye, Scale3(Normalize3(Way), Min(FCamera.Distance, FEyeHeight * 5))));
  Start;
end;

procedure TWalker.StandAndLook(const Floor, Target: TVector3);
var
  Eye: TVector3;
begin
  Eye := Vector3(Floor.X, Floor.Y, Floor.Z + FEyeHeight);
  if Length3(Sub3(Target, Eye)) < FEyeHeight * 1e-3 then
    Stand(Floor)
  else
    FCamera.LookAt(Eye, Target);
  Start;
end;

end.
