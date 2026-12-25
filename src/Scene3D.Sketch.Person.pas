{ A person made of paper, 1.7 m tall, who shows how large things are. The figure always
  turns to the camera. Lengths are in millimeters. }
unit Scene3D.Sketch.Person;

interface

uses
  Types, SysUtils, Math, System.UITypes, Vcl.Graphics, Scene3D.Geometry, Scene3D.Painter;

type
  TPersonFigure = class
  private
    FMesh: TSceneMesh;
    FLines: TSceneLines;
    FPlace: TVector3;
    FFacing: TVector3;
    FBuilt: Boolean;
    procedure Build(const Side: TVector3);
    procedure TurnTo(const Side: TVector3);
  public
    constructor Create(const Place: TVector3);
    destructor Destroy; override;
    procedure Draw(Painter: TScenePainter);
    { Only what throws the shadow, turned to the sun }
    procedure Cast(Painter: TScenePainter; const Sun: TVector3);
    { The space that the figure takes, whichever way it turns }
    procedure AddTo(var Box: TBox3);
  end;

implementation

const
  Skin = TColor($0094B4DC);
  Hair = TColor($002E3A4A);
  Shirt = TColor($008C7A2E);
  Trousers = TColor($00604A3C);
  Shoes = TColor($00302A28);
  Outline = TColor($00201C1A);
  PersonWidth = 250;
  PersonHeight = 1700;

constructor TPersonFigure.Create(const Place: TVector3);
begin
  inherited Create;
  FPlace := Place;
  FMesh := TSceneMesh.Create;
  FLines := TSceneLines.Create;
end;

destructor TPersonFigure.Destroy;
begin
  FMesh.Free;
  FLines.Free;
  inherited Destroy;
end;

procedure TPersonFigure.AddTo(var Box: TBox3);
begin
  Box.Include(Add3(FPlace, Vector3(-PersonWidth, -PersonWidth, 0)));
  Box.Include(Add3(FPlace, Vector3(PersonWidth, PersonWidth, PersonHeight)));
end;

procedure TPersonFigure.Build(const Side: TVector3);
var
  Layer: Integer;
  Front: TVector3;

  { Points are pairs of what is to the right and what is above. A later part lies a little
    in front of the ones before. }
  procedure Part(const Points: array of Double; Color: TColor);
  var
    P: array of TVector3;
    I, Next: Integer;
  begin
    P := nil;
    SetLength(P, Length(Points) div 2);
    for I := 0 to High(P) do
      P[I] := Add3(FPlace, Add3(Add3(Scale3(Side, Points[I * 2]),
        Vector3(0, 0, Points[I * 2 + 1])), Scale3(Front, Layer * 1.5)));
    FMesh.AddConvex(P, Color);
    for I := 0 to High(P) do
    begin
      Next := (I + 1) mod Length(P);
      FLines.AddLine(P[I], P[Next], Outline, 1.2);
    end;
    Inc(Layer);
  end;

  procedure Oval(X, Z, RadiusX, RadiusZ: Double; Color: TColor; First: Integer = 0;
    Last: Integer = 23);
  var
    Points: array of Double;
    I: Integer;
  begin
    Points := nil;
    SetLength(Points, (Last - First + 1) * 2);
    for I := First to Last do
    begin
      Points[(I - First) * 2] := X + RadiusX * Cos(I * Pi / 12);
      Points[(I - First) * 2 + 1] := Z + RadiusZ * Sin(I * Pi / 12);
    end;
    Part(Points, Color);
  end;

begin
  FMesh.Clear;
  FLines.Clear;
  FMesh.SetOrigin(FPlace);
  FLines.SetOrigin(FPlace);
  Layer := 0;
  Front := Vector3(Side.Y, -Side.X, 0);
  { Shoes }
  Part([-150, 0, -30, 0, -30, 60, -120, 60], Shoes);
  Part([30, 0, 150, 0, 120, 60, 30, 60], Shoes);
  { Legs }
  Part([-125, 50, -35, 50, 0, 820, -150, 820], Trousers);
  Part([35, 50, 125, 50, 150, 820, 0, 820], Trousers);
  { Hands and arms }
  Oval(-225, 790, 32, 48, Skin);
  Oval(225, 790, 32, 48, Skin);
  Part([-255, 820, -195, 820, -140, 1380, -205, 1370, -225, 1320], Shirt);
  Part([195, 820, 255, 820, 225, 1320, 205, 1370, 140, 1380], Shirt);
  { Neck and body }
  Part([-45, 1380, 45, 1380, 45, 1480, -45, 1480], Skin);
  Part([-155, 790, 155, 790, 165, 1100, 205, 1370, 70, 1430, -70, 1430, -205, 1370,
    -165, 1100], Shirt);
  { Head and hair }
  Oval(0, 1570, 88, 118, Skin);
  Oval(0, 1590, 96, 110, Hair, 1, 11);
end;

procedure TPersonFigure.TurnTo(const Side: TVector3);
begin
  if not FBuilt or (Length3(Sub3(Side, FFacing)) > 1e-4) then
  begin
    Build(Side);
    FFacing := Side;
    FBuilt := True;
  end;
end;

procedure TPersonFigure.Draw(Painter: TScenePainter);
begin
  TurnTo(Painter.Camera.Right);
  Painter.DrawMesh(FMesh);
  Painter.DrawLines(FLines);
end;

procedure TPersonFigure.Cast(Painter: TScenePainter; const Sun: TVector3);
var
  Side: TVector3;
begin
  Side := Vector3(-Sun.Y, Sun.X, 0);
  if Length3(Side) < 1e-6 then Side := Vector3(1, 0, 0);
  TurnTo(Normalize3(Side));
  Painter.DrawMesh(FMesh);
end;

end.
