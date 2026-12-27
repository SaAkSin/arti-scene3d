{ How the model is shown: the style, the sun with its shadows, and the scenes that remember
  both together with a camera. Nothing here draws. }
unit Scene3D.Sketch.Look;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Math, Scene3D.Geometry, Scene3D.Light, Scene3D.Sketch.Hatch;

type
  { Only the edges, faces that hide what is behind them, faces with their colors, with the
    pictures of their materials, or all faces with the same two colors }
  TFaceStyle = (fsWire, fsHidden, fsShaded, fsTextured, fsMono, fsReal);

  { Faces are darker where others are near them, such as in the corners of a room. }
  TSketchCorners = record
    Shown: Boolean;
    { How near, in millimeters }
    Distance: Double;
    { From 0 to 1 }
    Strength: Double;
  end;

  { What is far away goes over into one color. }
  TSketchFog = record
    Shown: Boolean;
    { Without its own color it has that of the ground. }
    OwnColor: Boolean;
    Color: LongWord;
    { How far from the eye it begins and ends, in millimeters. Less than zero is where the
      model begins and ends. }
    First, Last: Double;
  end;

  { Over the whole picture, side by side until it is full, once at one place, or in the frame
    of the camera. The last one is for a photo that the camera of a scene is matched to: it is
    only seen from there, and before the model it covers the faces but not the edges. }
  TMarkLayout = (mlStretch, mlTile, mlPlace, mlFrame);

  { A picture on the screen, behind the model or before it }
  TSketchMark = record
    Name: string;
    { A file of the usual kinds }
    Image: TBytes;
    Behind: Boolean;
    Layout: TMarkLayout;
    { Without it a picture over the whole screen has the shape of the screen. }
    KeepShape: Boolean;
    { From 0 to 8: left, middle and right at the top, and so on }
    Position: Integer;
    { From 0 to 1. With 1 as much of the screen is covered as the shape allows. }
    Scale, Opacity: Double;
  end;
  TSketchMarks = array of TSketchMark;

  { A line that is drawn by hand, black on white, from the left to the right }
  TSketchStroke = record
    { For edges that are about so long on the screen, in pixels }
    Long: Integer;
    { A file of the usual kinds }
    Image: TBytes;
  end;

  { Without items the edges are plain lines. }
  TSketchStrokes = record
    Name: string;
    { How high the pictures are on the screen, in pixels }
    Width: Integer;
    { Shorter edges are left out, and those shorter than Full are lighter. Both are parts of
      the diagonal of the screen. }
    Least, Full: Double;
    { Several for the same length take turns. }
    Items: array of TSketchStroke;
  end;

  { All have the color of the style, or each the one of its material, or those along an axis the
    one of the axis }
  TEdgeColors = (ecSame, ecMaterial, ecAxis);

  { What the picture all around is for: it lights the model, or one sees it, or both. Only a
    picture with light in it can do the first, and only faces with fsReal take it. }
  TSkyUse = (suBoth, suPicture, suLight);

  { Colors are red, green and blue from the lowest byte. }
  TSketchStyle = record
    Faces: TFaceStyle;
    { Faces that one can see through }
    XRay: Boolean;
    { Everything has the color of its tag instead of its material. }
    ByTag: Boolean;
    Edges: Boolean;
    { Edges where a surface ends in the picture are thicker. }
    Profiles: Boolean;
    { In pixels: how thick those are, how far edges go on after their ends, and how long the
      thick part at each end is. Zero is none. }
    ProfileWidth, Extensions, Ends: Integer;
    { With them the first of these three only tells that outlines are a bit thicker, and the
      last one has no use. }
    Strokes: TSketchStrokes;
    { Edges that are near are thicker, up to so many pixels. Up to 1 is none. }
    NearWidth: Integer;
    EdgeColors: TEdgeColors;
    { Hidden edges, and those inside of round surfaces, are dotted. }
    HiddenEdges: Boolean;
    { Hidden groups and components, too }
    HiddenObjects: Boolean;
    { While a part is open: whether the rest of the model is hidden, and whether the other
      places of the same component are. What is not hidden keeps so much of its color, from 0
      for white to 1. }
    HideRest, HideAlike: Boolean;
    RestColor, AlikeColor: Double;
    Sky, Axes: Boolean;
    { A picture that goes all around instead of sky and ground, twice as wide as high, and how
      far it is turned, in degrees against the clock. The file is of the usual kinds, or a
      .hdr or .exr with light in it, or nil. }
    SkyPicture: TBytes;
    SkyTurn: Double;
    SkyUse: TSkyUse;
    { For a picture with light in it: how bright one sees it, and how much it lights the
      model. 1 leaves it as it is. }
    SkyPower, LightPower: Double;
    { The sun is at a place of the picture instead of where the clock puts it: from 0 at the
      left to 1 at the right, and from -1 at the lower edge to 1 at the upper one. It turns
      with the picture. }
    SunInSky: Boolean;
    SunAcross, SunUp: Double;
    { The ground hides what is below it. Without it there is only its color, and the shadows
      that fall on it. }
    Ground: Boolean;
    { Lines that only help with drawing }
    Guides: Boolean;
    { The section planes themselves, whether the active one cuts, and whether what is solid
      there is filled }
    Sections, Cuts, CutFill: Boolean;
    { In pixels: the lines around it }
    CutWidth: Integer;
    { What fills it where nothing else has a hatch, on CutColor instead of its own color }
    Hatch: TSketchHatches;
    { Everything has the hatch of the style. }
    OnlyHatch: Boolean;
    { In percent: how much of the horizon is in the ground far away }
    GroundHaze: Integer;
    FrontColor, BackColor, EdgeColor, SkyColor, GroundColor, CutColor: LongWord;
    { Of the lines where something is cut }
    CutLineColor: LongWord;
    GuideColor: LongWord;
    Fog: TSketchFog;
    Corners: TSketchCorners;
    { Those that come later cover the others. }
    Marks: TSketchMarks;
  end;

  TSketchShadows = record
    Shown, OnFaces, OnGround: Boolean;
    { The clock of the place. Day counts from 1 to 365, and there is no leap year. }
    Day, Minutes: Integer;
    { Hours ahead of UTC }
    Zone: Double;
    { In degrees. North and east are positive. }
    Latitude, Longitude: Double;
    { Where north is, clockwise from the green axis }
    North: Double;
    { From 0 to 1 }
    Light, Dark: Double;
    { Whether the sun lights the faces without shadows, too }
    Shades: Boolean;
  end;

  TSketchCamera = record
    { Without it there is no camera. }
    Known: Boolean;
    Eye, Target: TVector3;
    { What goes up in a picture that is rolled. Without a length the picture is level. }
    Up: TVector3;
    { The angle between the lower and the upper edge. It counts for a parallel picture, too:
      at the target both are equally high. }
    FieldOfView: Double;
    Parallel: Boolean;
    { As in TCamera3D. A scale of zero is that of a picture that is not moved. }
    Ratio, ShiftX, ShiftY, ShiftScale: Double;
    { Of a parallel picture that begins somewhere: how far before the target }
    HasFront: Boolean;
    Front: Double;
  end;

  TSketchView = record
    Style: TSketchStyle;
    Shadows: TSketchShadows;
    Camera: TSketchCamera;
    { The numbers of the section planes that cut: at most one of those of the model, and of
      those of each part }
    Cutting: TArray<Integer>;
  end;

  { What a scene can remember: the camera, which objects are hidden, which tags are, which
    section planes cut, the style, the shadows and where the axes are }
  TScenePart = (spCamera, spHiding, spTags, spSections, spStyle, spShadows, spAxes);
  TSceneParts = set of TScenePart;

  { How the scenes follow each other. See Scene3D.Sketch.Tour. }
  TTourStyle = record
    { The camera moves to the next scene. Without this it is there at once. }
    Moves: Boolean;
    { After the last scene comes the first one. }
    Loops: Boolean;
    { In seconds }
    MoveTime, StayTime: Double;
  end;

  { What is different for one scene }
  TSceneTour = record
    { The tour leaves it out. }
    Skipped: Boolean;
    { Whether the way to it and the stay at it take their own time, and how many seconds }
    OwnMove, OwnStay: Boolean;
    MoveTime, StayTime: Double;
  end;

  { What a model tells about itself }
  TSketchAbout = record
    Title, Text: string;
  end;

  { A place in a photo, from its lower left corner, in heights of the photo }
  TMatchPoint = record
    X, Y: Double;
  end;
  TMatchBar = array[0..1] of TMatchPoint;
  { On edges that go along the red axis, two of them, and then along the green one }
  TMatchBars = array[0..3] of TMatchBar;
  { What the origin is in the photo: the corner of a room, the upper one of a house that is
    seen from above, or the lower one of a house. The grid lies where its walls are. }
  TMatchGrid = (mgInside, mgAbove, mgOutside);
  TMatchPlane = (mpRedGreen, mpRedBlue, mpGreenBlue);
  TMatchPlanes = set of TMatchPlane;

  { The photo that the camera of a scene is matched to, and how that was done. See
    Scene3D.Sketch.Match. }
  TSceneMatch = record
    Name: string;
    { A file of the usual kinds. Without it there is no photo. }
    Image: TBytes;
    { Without them they follow from the camera. }
    HasBars: Boolean;
    Bars: TMatchBars;
    Grid: TMatchGrid;
    Planes: TMatchPlanes;
    { From one line of the grid to the next }
    Spacing: Double;
  end;

  TSketchScene = record
    Name: string;
    { Another one for each scene of a model, which gives it. Objects tell with it where they
      are hidden. }
    Number: Integer;
    { It remembers which objects are hidden. }
    Hides: Boolean;
    { It remembers where the axes are. With only zeros they are the usual ones. }
    HasAxes: Boolean;
    Axes: TPlace3;
    { What it leaves as it is when it is shown, also when it has something for it }
    Leaves: TSceneParts;
    View: TSketchView;
    { The numbers of the tags and of the folders that are hidden, from 1 }
    HiddenTags, HiddenFolders: TArray<Integer>;
    Tour: TSceneTour;
    Match: TSceneMatch;
  end;
  TSketchScenes = array of TSketchScene;

const
  { For the three numbers in pixels }
  MostPixels = 50;
  DefaultStyle: TSketchStyle = (Faces: fsTextured; XRay: False; ByTag: False; Edges: True;
    Profiles: False; ProfileWidth: 2; Extensions: 0; Ends: 0;
    Strokes: (Name: ''; Width: 0; Least: 0; Full: 0; Items: nil); NearWidth: 0;
    EdgeColors: ecSame; HiddenEdges: False; HiddenObjects: False; HideRest: False;
    HideAlike: False; RestColor: 0.25; AlikeColor: 0.5; Sky: True; Axes: True;
    SkyPicture: nil; SkyTurn: 0; SkyUse: suBoth; SkyPower: 1; LightPower: 1; SunInSky: False;
    SunAcross: 0; SunUp: 0; Ground: True;
    Guides: True; Sections: True; Cuts: True; CutFill: True;
    CutWidth: 3; Hatch: nil; OnlyHatch: False; GroundHaze: 0;
    FrontColor: $FFFFFF; BackColor: $C8AE9C; EdgeColor: $242120; SkyColor: $DDA868;
    GroundColor: $C9C1BF; CutColor: $4A4644; CutLineColor: $242120;
    GuideColor: $242120;
    Fog: (Shown: False; OwnColor: False; Color: $FFFFFF; First: -1; Last: -1);
    Corners: (Shown: False; Distance: 254; Strength: 1); Marks: nil);
  { The lines are five feet apart, as in SketchUp. }
  DefaultMatch: TSceneMatch = (Name: ''; Image: nil; HasBars: False;
    Bars: (((X: 0; Y: 0), (X: 0; Y: 0)), ((X: 0; Y: 0), (X: 0; Y: 0)),
      ((X: 0; Y: 0), (X: 0; Y: 0)), ((X: 0; Y: 0), (X: 0; Y: 0)));
    Grid: mgOutside; Planes: [mpRedBlue, mpGreenBlue]; Spacing: 1524);
  DefaultTour: TTourStyle = (Moves: True; Loops: True; MoveTime: 2; StayTime: 1);
  { The longest way or stay in a tour, in seconds }
  MostTourTime = 3600;
  { Half past one in November, as in SketchUp, but in Seoul }
  DefaultShadows: TSketchShadows = (Shown: False; OnFaces: True; OnGround: True; Day: 312;
    Minutes: 810; Zone: 9; Latitude: 37.57; Longitude: 126.98; North: 0; Light: 0.8;
    Dark: 0.45; Shades: False);

function DefaultView: TSketchView;
function SameStyle(const A, B: TSketchStyle): Boolean;
function SameStrokes(const A, B: TSketchStrokes): Boolean;
function SameShadows(const A, B: TSketchShadows): Boolean;
function NewMark(const Name: string; const Image: TBytes): TSketchMark;
{ Where the sun is, with the length 1 }
function SunDirection(const Shadows: TSketchShadows): TVector3; overload;
{ The same when the picture all around can have it }
function SunDirection(const Style: TSketchStyle;
  const Shadows: TSketchShadows): TVector3; overload;
{ What everything is in far away }
function FogColor(const Style: TSketchStyle): LongWord;
{ The color above the ground, where the sky begins }
function HorizonColor(Sky: LongWord): LongWord;
{ Such as "11월 8일" and "오후 1:30" }
function DayText(Day: Integer): string;
function ClockText(Minutes: Integer): string;

{ The camera as it is now, and back }
function TakeCamera(Camera: TCamera3D): TSketchCamera;
procedure PutCamera(const Saved: TSketchCamera; Camera: TCamera3D);
{ For a move that starts and ends slowly: how much of the way is done after a part of the
  time, both from 0 to 1 }
function EasedPart(Part: Double): Double;
{ A camera on the way from one to the other. Part goes from 0 to 1. }
function CameraBetween(const A, B: TSketchCamera; Part: Double): TSketchCamera;

implementation

function DefaultView: TSketchView;
begin
  Result := Default(TSketchView);
  Result.Style := DefaultStyle;
  Result.Shadows := DefaultShadows;
end;

function NewMark(const Name: string; const Image: TBytes): TSketchMark;
begin
  Result := Default(TSketchMark);
  Result.Name := Name;
  Result.Image := Image;
  Result.Behind := True;
  Result.Position := 4;
  Result.Scale := 1;
  Result.Opacity := 1;
end;

function SameStrokes(const A, B: TSketchStrokes): Boolean;
var
  I: Integer;
begin
  Result := (Length(A.Items) = Length(B.Items)) and (A.Name = B.Name) and
    (A.Width = B.Width) and (A.Least = B.Least) and (A.Full = B.Full);
  if not Result then Exit;
  for I := 0 to High(A.Items) do
    Result := Result and (A.Items[I].Long = B.Items[I].Long) and
      (Pointer(A.Items[I].Image) = Pointer(B.Items[I].Image));
end;

function SameMarks(const A, B: TSketchMarks): Boolean;
var
  I: Integer;
begin
  Result := Length(A) = Length(B);
  for I := 0 to High(A) do
    Result := Result and (A[I].Name = B[I].Name) and
      (Pointer(A[I].Image) = Pointer(B[I].Image)) and (A[I].Behind = B[I].Behind) and
      (A[I].Layout = B[I].Layout) and (A[I].KeepShape = B[I].KeepShape) and
      (A[I].Position = B[I].Position) and (A[I].Scale = B[I].Scale) and
      (A[I].Opacity = B[I].Opacity);
end;

function SameStyle(const A, B: TSketchStyle): Boolean;
begin
  Result := (A.Faces = B.Faces) and (A.XRay = B.XRay) and (A.ByTag = B.ByTag) and
    (A.Edges = B.Edges) and
    (A.Profiles = B.Profiles) and (A.ProfileWidth = B.ProfileWidth) and
    (A.Extensions = B.Extensions) and (A.Ends = B.Ends) and
    SameStrokes(A.Strokes, B.Strokes) and
    (A.Corners.Shown = B.Corners.Shown) and (A.Corners.Distance = B.Corners.Distance) and
    (A.Corners.Strength = B.Corners.Strength) and (A.NearWidth = B.NearWidth) and
    (A.EdgeColors = B.EdgeColors) and (A.HiddenEdges = B.HiddenEdges) and
    (A.HiddenObjects = B.HiddenObjects) and (A.HideRest = B.HideRest) and
    (A.HideAlike = B.HideAlike) and (A.RestColor = B.RestColor) and
    (A.AlikeColor = B.AlikeColor) and
    (Pointer(A.SkyPicture) = Pointer(B.SkyPicture)) and (A.SkyTurn = B.SkyTurn) and
    (A.SkyUse = B.SkyUse) and (A.SkyPower = B.SkyPower) and
    (A.LightPower = B.LightPower) and (A.SunInSky = B.SunInSky) and
    (A.SunAcross = B.SunAcross) and (A.SunUp = B.SunUp) and
    (A.Sky = B.Sky) and (A.Axes = B.Axes) and (A.Ground = B.Ground) and
    (A.Guides = B.Guides) and (A.FrontColor = B.FrontColor) and (A.BackColor = B.BackColor) and
    (A.EdgeColor = B.EdgeColor) and (A.SkyColor = B.SkyColor) and
    (A.GroundColor = B.GroundColor) and (A.Sections = B.Sections) and (A.Cuts = B.Cuts) and
    (A.CutFill = B.CutFill) and (A.CutColor = B.CutColor) and
    (A.CutLineColor = B.CutLineColor) and (A.GuideColor = B.GuideColor) and
    (A.CutWidth = B.CutWidth) and SameHatches(A.Hatch, B.Hatch) and
    (A.OnlyHatch = B.OnlyHatch) and (A.GroundHaze = B.GroundHaze) and
    (A.Fog.Shown = B.Fog.Shown) and (A.Fog.OwnColor = B.Fog.OwnColor) and
    (A.Fog.Color = B.Fog.Color) and (A.Fog.First = B.Fog.First) and
    (A.Fog.Last = B.Fog.Last) and SameMarks(A.Marks, B.Marks);
end;

function SameShadows(const A, B: TSketchShadows): Boolean;
begin
  Result := (A.Shown = B.Shown) and (A.OnFaces = B.OnFaces) and (A.OnGround = B.OnGround) and
    (A.Day = B.Day) and (A.Minutes = B.Minutes) and (A.Zone = B.Zone) and
    (A.Latitude = B.Latitude) and (A.Longitude = B.Longitude) and (A.Light = B.Light) and
    (A.Dark = B.Dark) and (A.North = B.North) and (A.Shades = B.Shades);
end;

function SunDirection(const Style: TSketchStyle; const Shadows: TSketchShadows): TVector3;
begin
  if (Style.SkyPicture = nil) or not Style.SunInSky then Exit(SunDirection(Shadows));
  Result := LightWay(Style.SunAcross - Style.SkyTurn / 360, (1 - Style.SunUp) / 2);
end;

{ The usual series for the slope of the sun and for how much it is ahead of the clock, which
  are right to about a quarter of a degree }
function SunDirection(const Shadows: TSketchShadows): TVector3;
var
  Year, Slope, Ahead, Noon, Turn, Up, East, North: Double;
begin
  Year := 2 * Pi / 365 * (Shadows.Day - 1 + (Shadows.Minutes / 60 - Shadows.Zone - 12) / 24);
  Slope := 0.006918 - 0.399912 * Cos(Year) + 0.070257 * Sin(Year) -
    0.006758 * Cos(2 * Year) + 0.000907 * Sin(2 * Year) - 0.002697 * Cos(3 * Year) +
    0.00148 * Sin(3 * Year);
  Ahead := 229.18 * (0.000075 + 0.001868 * Cos(Year) - 0.032077 * Sin(Year) -
    0.014615 * Cos(2 * Year) - 0.040849 * Sin(2 * Year));
  { Minutes since the sun was at its highest point }
  Noon := Shadows.Minutes + Ahead + 4 * Shadows.Longitude - 60 * Shadows.Zone - 720;
  Turn := DegToRad(Noon / 4);
  Up := DegToRad(Shadows.Latitude);
  East := -Cos(Slope) * Sin(Turn);
  North := Cos(Up) * Sin(Slope) - Sin(Up) * Cos(Slope) * Cos(Turn);
  Result.Z := Sin(Up) * Sin(Slope) + Cos(Up) * Cos(Slope) * Cos(Turn);
  Turn := DegToRad(Shadows.North);
  Result.X := East * Cos(Turn) + North * Sin(Turn);
  Result.Y := North * Cos(Turn) - East * Sin(Turn);
end;

function FogColor(const Style: TSketchStyle): LongWord;
begin
  Result := Style.GroundColor;
  if Style.Fog.OwnColor then Result := Style.Fog.Color;
end;

function HorizonColor(Sky: LongWord): LongWord;
var
  I, Part: Integer;
begin
  Result := 0;
  for I := 0 to 2 do
  begin
    Part := Sky shr (I * 8) and $FF;
    Result := Result or LongWord(Part + Round((255 - Part) * 0.77)) shl (I * 8);
  end;
end;

function DayText(Day: Integer): string;
const
  Days: array[1..12] of Integer = (31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31);
var
  Month: Integer;
begin
  Month := 1;
  while (Month < 12) and (Day > Days[Month]) do
  begin
    Dec(Day, Days[Month]);
    Inc(Month);
  end;
  Result := Format('%d월 %d일', [Month, Day]);
end;

function ClockText(Minutes: Integer): string;
const
  Halves: array[Boolean] of string = ('오전', '오후');
begin
  Result := Format('%s %d:%.2d', [Halves[Minutes >= 720],
    (Minutes div 60 + 11) mod 12 + 1, Minutes mod 60]);
end;

function TakeCamera(Camera: TCamera3D): TSketchCamera;
var
  Way: TVector3;
begin
  Result.Known := True;
  Result.Target := Camera.Target;
  Way := Camera.Forward;
  { Straight up or down, a very small tilt tells where the upper side of the picture is. }
  if Abs(Way.Z) > 1 - 1e-9 then
    Way := Normalize3(Add3(Way, Scale3(Camera.Up, 1e-4)));
  Result.Eye := Sub3(Result.Target, Scale3(Way, Camera.Distance));
  Result.Up := Vector3(0, 0, 0);
  if not Camera.Level then Result.Up := Camera.Up;
  Result.FieldOfView := Camera.FieldOfView;
  Result.Parallel := Camera.Projection = pkParallel;
  Result.Ratio := Camera.Ratio;
  Result.ShiftX := Camera.ShiftX;
  Result.ShiftY := Camera.ShiftY;
  Result.ShiftScale := 0;
  if Camera.Flat then Result.ShiftScale := Camera.ShiftScale;
  Result.HasFront := Camera.GetFront(Result.Front);
  Result.Front := Camera.Distance - Result.Front;
  if not Result.HasFront then Result.Front := 0;
end;

procedure PutCamera(const Saved: TSketchCamera; Camera: TCamera3D);
begin
  if not Saved.Known then Exit;
  Camera.FieldOfView := Saved.FieldOfView;
  if Saved.Parallel then
    Camera.Projection := pkParallel
  else
    Camera.Projection := pkPerspective;
  if Length3(Saved.Up) > 0 then
    Camera.LookAt(Saved.Eye, Saved.Target, Saved.Up)
  else
    Camera.LookAt(Saved.Eye, Saved.Target);
  Camera.Ratio := Saved.Ratio;
  if Saved.ShiftScale > 0 then
    Camera.SetShift(Saved.ShiftX, Saved.ShiftY, Saved.ShiftScale);
  if Saved.HasFront then Camera.SetFront(Camera.Distance - Saved.Front);
end;

{ What goes up in the picture of a camera, also when it is level }
function UpOf(const Saved: TSketchCamera): TVector3;
var
  Camera: TCamera3D;
begin
  Camera := TCamera3D.Create;
  try
    PutCamera(Saved, Camera);
    Result := Camera.Up;
  finally
    Camera.Free;
  end;
end;

{ From one direction to another, on the shorter way around }
function TurnBetween(const A, B, Way: TVector3; Part: Double): TVector3;
var
  Axis: TVector3;
begin
  Axis := Cross3(A, B);
  { Opposite ones turn in the picture. }
  if Length3(Axis) < 1e-6 then Axis := Way;
  Result := Rotate3(A, Normalize3(Axis), ArcCos(EnsureRange(Dot3(A, B), -1, 1)) * Part);
end;

{ How far two cameras look until their lines of sight are the nearest to each other. False
  when these are parallel. }
function MeetingOf(const Eye1, Way1, Eye2, Way2: TVector3; out Far1, Far2: Double): Boolean;
var
  Between: TVector3;
  Same, Rest: Double;
begin
  Between := Sub3(Eye1, Eye2);
  Same := Dot3(Way1, Way2);
  Rest := 1 - Same * Same;
  Result := Rest > 1e-9;
  if not Result then Exit;
  Far1 := (Same * Dot3(Way2, Between) - Dot3(Way1, Between)) / Rest;
  Far2 := (Dot3(Way2, Between) - Same * Dot3(Way1, Between)) / Rest;
end;

function EasedPart(Part: Double): Double;
begin
  Part := EnsureRange(Part, 0, 1);
  Result := Part * Part * (3 - 2 * Part);
end;

{ This is the way of SketchUp: the camera turns evenly from one line of sight to the other,
  around the point where they are the nearest to each other. }
function CameraBetween(const A, B: TSketchCamera; Part: Double): TSketchCamera;
var
  Way1, Way2, Way, Up1, Up2, Middle: TVector3;
  Look1, Look2, Look, Far1, Far2: Double;

  function ScaleOf(const Saved: TSketchCamera): Double;
  begin
    Result := Saved.ShiftScale;
    if Result = 0 then Result := 1;
  end;

  function Mix(const X, Y: Double): Double;
  begin
    Result := X + (Y - X) * Part;
  end;

  function MixPoints(const P, Q: TVector3): TVector3;
  begin
    Result := Add3(P, Scale3(Sub3(Q, P), Part));
  end;

begin
  Part := EnsureRange(Part, 0, 1);
  if (Part = 1) or not A.Known or not B.Known then Exit(B);
  if Part = 0 then Exit(A);
  Way1 := Sub3(A.Target, A.Eye);
  Way2 := Sub3(B.Target, B.Eye);
  Look1 := Length3(Way1);
  Look2 := Length3(Way2);
  if (Look1 < 1e-9) or (Look2 < 1e-9) then Exit(B);
  Way1 := Scale3(Way1, 1 / Look1);
  Way2 := Scale3(Way2, 1 / Look2);
  Up1 := UpOf(A);
  Up2 := UpOf(B);
  Way := TurnBetween(Way1, Way2, Up1, Part);
  Result := B;
  Result.HasFront := False;
  if not MeetingOf(A.Eye, Way1, B.Eye, Way2, Far1, Far2) then
  begin
    Far1 := 0;
    { They look at each other: around the middle }
    if Dot3(Way1, Way2) < 0 then Far1 := Dot3(Sub3(B.Eye, A.Eye), Way1) / 2;
    Far2 := Far1;
  end;
  { What is behind both is nothing to go around. }
  if (Far1 < 0) and (Far2 < 0) then
    Result.Eye := MixPoints(A.Eye, B.Eye)
  else
  begin
    Middle := MixPoints(Add3(A.Eye, Scale3(Way1, Far1)), Add3(B.Eye, Scale3(Way2, Far2)));
    Result.Eye := Sub3(Middle, Scale3(Way, Mix(Far1, Far2)));
  end;
  Look := Mix(Look1, Look2);
  Result.Target := Add3(Result.Eye, Scale3(Way, Look));
  { How high the picture is at the target changes evenly without perspective, and else how
    high it is at the distance 1. }
  Look1 := Tan(DegToRad(A.FieldOfView / 2)) * IfThen(B.Parallel, Look1, 1);
  Look2 := Tan(DegToRad(B.FieldOfView / 2)) * IfThen(B.Parallel, Look2, 1);
  Result.FieldOfView := RadToDeg(ArcTan(Mix(Look1, Look2) / IfThen(B.Parallel, Look, 1))) * 2;
  if (A.ShiftScale > 0) or (B.ShiftScale > 0) then
  begin
    Result.ShiftX := Mix(A.ShiftX, B.ShiftX);
    Result.ShiftY := Mix(A.ShiftY, B.ShiftY);
    Result.ShiftScale := Mix(ScaleOf(A), ScaleOf(B));
  end;
  Result.Up := TurnBetween(Up1, Up2, Way1, Part);
  Result.Up := Normalize3(Sub3(Result.Up, Scale3(Way, Dot3(Result.Up, Way))));
end;

end.
