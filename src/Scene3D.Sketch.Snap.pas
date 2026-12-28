{ Finds the point in space that the user means with a place in the picture: a corner, the
  middle of an edge, a place on an edge or a face, a line along an axis, or the ground. The
  lines of a drawing that is traced and guides count like edges. }
unit Scene3D.Sketch.Snap;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Math, Scene3D.Geometry, Scene3D.Sketch.Model, Scene3D.Sketch.Drawing,
  Scene3D.Sketch.Notes, Scene3D.Sketch.Section;

type
  TPicturePoint = record
    X, Y: Double;
  end;

  { A part of the picture that things are looked for in: a box, or with a loop only what is
    inside of that }
  TPickFrame = record
    X1, Y1, X2, Y2: Double;
    Loop: TArray<TPicturePoint>;
  end;
  TSnapKind = (skNone, skOrigin, skEnd, skMiddle, skCenter, skEdge, skAxisX, skAxisY, skAxisZ,
    skLocked, skFace, skDrawing, skGround, skCross, skGuide, skGuidePoint);

  TSnap = record
    Kind: TSnapKind;
    Point: TVector3;
    { What is there, or -1. A face can also belong to one of the parts, or to what is around
      the open part. }
    Edge, Face, Drawing, Place: Integer;
    { Whether there is any face, and where it looks }
    HasFace: Boolean;
    Normal: TVector3;
    { The edge, the line or the guide that a point on it or in its middle belongs to. The
      ends of an endless one are only two of its points. }
    HasLine: Boolean;
    LineA, LineB: TVector3;
    { The point is along an axis from Base.Point, and along another one from here. }
    IsLevel: Boolean;
    Level: TVector3;
  end;

  { What drawing goes on from }
  TSnapBase = record
    Used: Boolean;
    Point: TVector3;
    { Only points on a line through Point along Direction }
    Locked: Boolean;
    Direction: TVector3;
    { Points from before, which the next one can be level with }
    Trail: TArray<TVector3>;
  end;

const
  NoBase: TSnapBase = (Used: False; Point: (X: 0; Y: 0; Z: 0); Locked: False;
    Direction: (X: 0; Y: 0; Z: 0); Trail: nil);

  { How many pixels away the mouse can be }
  PointReach = 10;
  EdgeReach = 7;

{ With Through, nothing hides what is behind a face. }
function FindSnap(Model: TSketchModel; Camera: TCamera3D; X, Y: Double;
  const Base: TSnapBase; Through: Boolean = False): TSnap;
{ The edge at a place in the picture that no face hides, or -1. Soft ones do not count. }
function EdgeAt(Model: TSketchModel; Camera: TCamera3D; X, Y: Double;
  out Point: TVector3; Through: Boolean = False): Integer;
{ The part at a place in the picture, by its edges or its faces, or -1. Distance is how far
  away a face is, and 0 for an edge. }
function PlaceUnder(Model: TSketchModel; Camera: TCamera3D; X, Y: Double;
  out Distance: Double; Through: Boolean = False): Integer;
{ How a part lies in a rectangle of the picture: 0 outside, 1 when an edge goes through it,
  and 2 when all of it is inside }
function PlaceInFrame(Model: TSketchModel; Camera: TCamera3D; Place: Integer;
  const Frame: TPickFrame): Integer;
function BoxFrame(X1, Y1, X2, Y2: Double): TPickFrame;
{ It is closed by itself, and needs a point at least. }
function LoopFrame(const Loop: TArray<TPicturePoint>): TPickFrame;
{ The same for a line }
function LineInFrame(Camera: TCamera3D; const A, B: TVector3;
  const Frame: TPickFrame): Integer;
{ What can be seen of a guide. False for a point. }
function GuideEnds(Camera: TCamera3D; const Guide: TSketchGuide; out A, B: TVector3): Boolean;
{ The place on a line that is the nearest one to the mouse }
function NearestSpot(const A, B: TVector3; const Ray: TRay3): TVector3;
{ The axis at a place in the picture, from 1 to 3, or 0. Point is the place on it. }
function AxisAt(Model: TSketchModel; Camera: TCamera3D; X, Y: Double; out Point: TVector3;
  Through: Boolean = False): Integer;
{ Whether no face hides the point }
function IsSeen(Model: TSketchModel; Camera: TCamera3D; const P: TVector3): Boolean;
{ How far along a line through Point the ray comes closest to it. Direction has the length 1.
  False when they go the same way. }
function NearestOnLine(const Point, Direction: TVector3; const Ray: TRay3;
  out Way: Double): Boolean;
{ Where a line through Point along Direction meets the one from A to B. False when they pass each
  other, or meet beyond its ends. }
function MeetsLine(const Point, Direction, A, B: TVector3; out Meeting: TVector3): Boolean;
{ Distance in the picture. Far when the point is behind the camera. }
function PixelsFrom(Camera: TCamera3D; const P: TVector3; X, Y: Double): Double;
{ The plane that drawing goes on in when nothing is there }
function OpenPlane(Camera: TCamera3D; const Axes: TPlace3): TVector3;

implementation

function NearestOnLine(const Point, Direction: TVector3; const Ray: TRay3;
  out Way: Double): Boolean;
var
  Between: TVector3;
  Same, Rest: Double;
begin
  Between := Sub3(Point, Ray.Origin);
  Same := Dot3(Direction, Ray.Direction);
  Rest := 1 - Same * Same;
  Way := 0;
  Result := Rest > 1e-6;
  if Result then
    Way := (Same * Dot3(Between, Ray.Direction) - Dot3(Between, Direction)) / Rest;
end;

function MeetsLine(const Point, Direction, A, B: TVector3; out Meeting: TVector3): Boolean;
var
  Line: TRay3;
  Long, Way, Along: Double;
begin
  Result := False;
  Meeting := Point;
  Long := Length3(Sub3(B, A));
  if Long <= SamePoint then Exit;
  Line := Default(TRay3);
  Line.Origin := A;
  Line.Direction := Scale3(Sub3(B, A), 1 / Long);
  if not NearestOnLine(Point, Direction, Line, Way) then Exit;
  Meeting := Add3(Point, Scale3(Direction, Way));
  Along := Dot3(Sub3(Meeting, A), Line.Direction);
  Result := (Along >= -SamePoint) and (Along <= Long + SamePoint) and
    (Length3(Sub3(Meeting, Add3(A, Scale3(Line.Direction, Along)))) <= 0.01);
end;

function PixelsFrom(Camera: TCamera3D; const P: TVector3; X, Y: Double): Double;
var
  PX, PY: Double;
begin
  Result := MaxDouble;
  if Camera.Project(P, PX, PY) then
    Result := Sqrt(Sqr(PX - X) + Sqr(PY - Y));
end;

function IsSeen(Model: TSketchModel; Camera: TCamera3D; const P: TVector3): Boolean;
var
  X, Y, Way: Double;
  Ray: TRay3;
begin
  Result := False;
  if not Camera.Project(P, X, Y) then Exit;
  Ray := Camera.RayAt(X, Y);
  Result := not Model.Meets(Ray, Way) or
    (Way >= Dot3(Sub3(P, Ray.Origin), Ray.Direction) - Camera.UnitsPerPixel(P) * 2);
end;

{ Whether the user can mean a point: nothing hides it, or that does not matter, and no
  section plane cuts it away }
function IsFree(Model: TSketchModel; Camera: TCamera3D; const P: TVector3;
  Through: Boolean): Boolean;
begin
  Result := not Model.IsCutAway(P) and (Through or IsSeen(Model, Camera, P));
end;

type
  { An edge of a part, or of what is around the open one, that is near the mouse }
  TOtherEdge = record
    A, B: TVector3;
    { Which place of the model it belongs to, or -1 }
    Place: Integer;
    Curve, Hidden: Boolean;
  end;
  TOtherEdges = array of TOtherEdge;

  TSpot = record
    X, Y: Double;
    Seen: Boolean;
  end;

  { Goes through all edges that do not belong to the open part itself }
  TEdgeSearch = class
    { Around an open part: its number, so that its other places are found, or -1 }
    Alike: Integer;
    Model: TSketchModel;
    Camera: TCamera3D;
    X, Y: Double;
    Eye: TRay3;
    Found: TOtherEdges;
    Count: Integer;
    { For PlaceInFrame }
    Framed: Boolean;
    Frame: TPickFrame;
    Inside, Touching, Outside: Integer;
    { Of the parts that Look is in }
    Cuts: TCutPlanes;
    procedure Look(const Content: TSketchContent; const World: TPlace3; Place: Integer);
    procedure LookInto(const Item: TSketchPlace; const Outer: TPlace3; Place: Integer);
  end;

{ Whether a box is so far away from the frame in the picture that nothing of it is there }
function IsAside(Camera: TCamera3D; const Place: TPlace3; const Box: TBox3;
  X1, Y1, X2, Y2: Double): Boolean;
var
  I: Integer;
  P: TVector3;
  X, Y: Double;
  Left, Right, Above, Below: Boolean;
begin
  Left := True;
  Right := True;
  Above := True;
  Below := True;
  for I := 0 to 7 do
  begin
    P := Box.Min;
    if I and 1 <> 0 then P.X := Box.Max.X;
    if I and 2 <> 0 then P.Y := Box.Max.Y;
    if I and 4 <> 0 then P.Z := Box.Max.Z;
    { Around the camera it is anywhere. }
    if not Camera.Project(PlacePoint(Place, P), X, Y) then Exit(False);
    Left := Left and (X < X1);
    Right := Right and (X > X2);
    Above := Above and (Y < Y1);
    Below := Below and (Y > Y2);
  end;
  Result := Left or Right or Above or Below;
end;

procedure TEdgeSearch.Look(const Content: TSketchContent; const World: TPlace3;
  Place: Integer);
var
  I: Integer;
  Spots: array of TSpot;
  P, From, Till: TVector3;
begin
  Spots := nil;
  SetLength(Spots, Length(Content.Points));
  for I := 0 to High(Spots) do
  begin
    P := PlacePoint(World, Content.Points[I]);
    Spots[I].Seen := Camera.Project(P, Spots[I].X, Spots[I].Y);
  end;
  for I := 0 to High(Content.Edges) do
    with Content.Edges[I] do
    begin
      if Dead or Off then Continue;
      if Framed then
      begin
        if Hidden and not Model.Style.HiddenEdges then Continue;
        case LineInFrame(Camera, PlacePoint(World, Content.Points[A]),
          PlacePoint(World, Content.Points[B]), Frame) of
          0: Inc(Outside);
          1: Inc(Touching);
          2: Inc(Inside);
        end;
        Continue;
      end;
      if not Spots[A].Seen and not Spots[B].Seen then Continue;
      { With one end behind the camera it can be anywhere. }
      if Spots[A].Seen and Spots[B].Seen and
        ((Min(Spots[A].X, Spots[B].X) > X + PointReach) or
        (Max(Spots[A].X, Spots[B].X) < X - PointReach) or
        (Min(Spots[A].Y, Spots[B].Y) > Y + PointReach) or
        (Max(Spots[A].Y, Spots[B].Y) < Y - PointReach)) then Continue;
      From := PlacePoint(World, Content.Points[A]);
      Till := PlacePoint(World, Content.Points[B]);
      if not CutLine(Cuts, From, Till) then Continue;
      if Count = Length(Found) then
        SetLength(Found, Count * 2 + 16);
      Found[Count].A := From;
      Found[Count].B := Till;
      Found[Count].Place := Place;
      Found[Count].Curve := Curve > 0;
      Found[Count].Hidden := Hidden or Soft;
      Inc(Count);
    end;
end;

procedure TEdgeSearch.LookInto(const Item: TSketchPlace; const Outer: TPlace3;
  Place: Integer);
var
  World: TPlace3;
  Inner: TRay3;
  I: Integer;
  Content: TSketchContent;
  Aside: Boolean;
  Plane: TCutPlane;
  WereCuts: TCutPlanes;
begin
  if not Model.IsShown(Item) or not Model.PartBox(Item.Part).Filled then Exit;
  if Item.Part = Alike then
  begin
    if Model.Style.HideAlike then Exit;
    Alike := -1;
    LookInto(Item, Outer, Place);
    Alike := Item.Part;
    Exit;
  end;
  World := PlaceInside(Outer, Item.Place);
  if Model.Parts[Item.Part].Turns and RayInside(Eye, Outer, Inner) then
    World := PlaceInside(Outer, Model.TurnedPlace(Item, Inner));
  if Framed then
    Aside := IsAside(Camera, World, Model.PartBox(Item.Part), Frame.X1, Frame.Y1, Frame.X2,
      Frame.Y2)
  else
    Aside := IsAside(Camera, World, Model.PartBox(Item.Part), X - PointReach, Y - PointReach,
      X + PointReach, Y + PointReach);
  if Aside then
  begin
    Inc(Outside);
    Exit;
  end;
  Content := Model.Parts[Item.Part].Content;
  WereCuts := Cuts;
  if Model.CutOf(Content, Plane) then Cuts := Cuts + [PlacedCut(Plane, World)];
  if (Alike < 0) or not Model.Style.HideRest then Look(Content, World, Place);
  for I := 0 to High(Content.Places) do
    LookInto(Content.Places[I], World, Place);
  Cuts := WereCuts;
end;

function StartSearch(Model: TSketchModel; Camera: TCamera3D): TEdgeSearch;
begin
  Result := TEdgeSearch.Create;
  Result.Model := Model;
  Result.Alike := -1;
  Result.Camera := Camera;
  Result.Eye.Origin := Camera.Eye;
  Result.Eye.Direction := Camera.Forward;
  Result.Eye.Ahead := Camera.Forward;
end;

{ The edges near the mouse that do not belong to the open part itself }
function OtherEdges(Model: TSketchModel; Camera: TCamera3D; X, Y: Double;
  OnlyParts: Boolean): TOtherEdges;
var
  Search: TEdgeSearch;
  I, J: Integer;
begin
  Search := StartSearch(Model, Camera);
  try
    Search.X := X;
    Search.Y := Y;
    for I := 0 to Model.NumPlaces - 1 do
      Search.LookInto(Model.Places[I], NoPlace3, I);
    if not OnlyParts and (Model.NumOpen > 0) then
    begin
      with Model.OpenPartAt(Model.NumOpen - 1) do
        Search.Alike := Outer.Places[Index].Part;
      for I := 0 to Model.NumOpen - 1 do
        with Model.OpenPartAt(I) do
        begin
          if not Model.Style.HideRest then Search.Look(Outer, NoPlace3, -1);
          for J := 0 to High(Outer.Places) do
            if J <> Index then
              Search.LookInto(Outer.Places[J], NoPlace3, -1);
        end;
    end;
    Result := Search.Found;
    SetLength(Result, Search.Count);
  finally
    Search.Free;
  end;
end;

function BoxFrame(X1, Y1, X2, Y2: Double): TPickFrame;
begin
  Result.X1 := Min(X1, X2);
  Result.Y1 := Min(Y1, Y2);
  Result.X2 := Max(X1, X2);
  Result.Y2 := Max(Y1, Y2);
  Result.Loop := nil;
end;

function LoopFrame(const Loop: TArray<TPicturePoint>): TPickFrame;
var
  I: Integer;
begin
  Result := BoxFrame(Loop[0].X, Loop[0].Y, Loop[0].X, Loop[0].Y);
  for I := 1 to High(Loop) do
  begin
    Result.X1 := Min(Result.X1, Loop[I].X);
    Result.Y1 := Min(Result.Y1, Loop[I].Y);
    Result.X2 := Max(Result.X2, Loop[I].X);
    Result.Y2 := Max(Result.Y2, Loop[I].Y);
  end;
  Result.Loop := Loop;
end;

{ Whether a point is inside of the loop of a frame }
function InLoop(const Frame: TPickFrame; X, Y: Double): Boolean;
var
  I: Integer;
  P, Q: TPicturePoint;
begin
  Result := False;
  P := Frame.Loop[High(Frame.Loop)];
  for I := 0 to High(Frame.Loop) do
  begin
    Q := Frame.Loop[I];
    if ((P.Y > Y) <> (Q.Y > Y)) and (P.X + (Y - P.Y) * (Q.X - P.X) / (Q.Y - P.Y) > X) then
      Result := not Result;
    P := Q;
  end;
end;

{ Whether a line crosses the loop of a frame }
function CrossesLoop(const Frame: TPickFrame; AX, AY, BX, BY: Double): Boolean;
var
  I: Integer;
  P, Q: TPicturePoint;

  function Side(X1, Y1, X2, Y2, X, Y: Double): Boolean;
  begin
    Result := (X2 - X1) * (Y - Y1) - (Y2 - Y1) * (X - X1) > 0;
  end;

begin
  Result := True;
  P := Frame.Loop[High(Frame.Loop)];
  for I := 0 to High(Frame.Loop) do
  begin
    Q := Frame.Loop[I];
    if (Side(AX, AY, BX, BY, P.X, P.Y) <> Side(AX, AY, BX, BY, Q.X, Q.Y)) and
      (Side(P.X, P.Y, Q.X, Q.Y, AX, AY) <> Side(P.X, P.Y, Q.X, Q.Y, BX, BY)) then Exit;
    P := Q;
  end;
  Result := False;
end;

function LineInFrame(Camera: TCamera3D; const A, B: TVector3;
  const Frame: TPickFrame): Integer;
var
  AX, AY, BX, BY, T1, T2: Double;

  procedure Clip(P, Q: Double);
  begin
    if P = 0 then
    begin
      if Q < 0 then T2 := -1;
    end
    else if P < 0 then
      T1 := Max(T1, Q / P)
    else
      T2 := Min(T2, Q / P);
  end;

begin
  Result := 0;
  if not Camera.Project(A, AX, AY) or not Camera.Project(B, BX, BY) then Exit;
  if Frame.Loop <> nil then
  begin
    if CrossesLoop(Frame, AX, AY, BX, BY) then Exit(1);
    Exit(Ord(InLoop(Frame, AX, AY)) * 2);
  end;
  if (Min(AX, BX) >= Frame.X1) and (Max(AX, BX) <= Frame.X2) and (Min(AY, BY) >= Frame.Y1) and
    (Max(AY, BY) <= Frame.Y2) then Exit(2);
  T1 := 0;
  T2 := 1;
  Clip(AX - BX, AX - Frame.X1);
  Clip(BX - AX, Frame.X2 - AX);
  Clip(AY - BY, AY - Frame.Y1);
  Clip(BY - AY, Frame.Y2 - AY);
  if T1 <= T2 then Result := 1;
end;

function PlaceInFrame(Model: TSketchModel; Camera: TCamera3D; Place: Integer;
  const Frame: TPickFrame): Integer;
var
  Search: TEdgeSearch;
begin
  Search := StartSearch(Model, Camera);
  try
    Search.Framed := True;
    Search.Frame := Frame;
    Search.LookInto(Model.Places[Place], NoPlace3, Place);
    Result := 0;
    if Search.Inside + Search.Touching > 0 then Result := 1;
    if (Search.Inside > 0) and (Search.Touching + Search.Outside = 0) then Result := 2;
  finally
    Search.Free;
  end;
end;

function GuideEnds(Camera: TCamera3D; const Guide: TSketchGuide; out A, B: TVector3): Boolean;
var
  Way, Middle: TVector3;
  Reach, First, Last, Depth, Deeper: Double;
begin
  A := Guide.A;
  B := Guide.B;
  if IsGuidePoint(Guide) then Exit(False);
  Result := True;
  if not Guide.Endless then Exit;
  Way := GuideWay(Guide);
  Middle := Add3(Guide.A, Scale3(Way, Dot3(Sub3(Camera.Target, Guide.A), Way)));
  Reach := Camera.Distance * 100;
  First := -Reach;
  Last := Reach;
  { What is behind the camera is left out. Beside it the line would have no place in the
    picture. }
  if Camera.Projection = pkPerspective then
  begin
    Depth := Camera.DepthOf(Middle) - Camera.Distance * 0.001;
    Deeper := Dot3(Way, Camera.Forward);
    if Abs(Deeper) < 1e-9 then
      Result := Depth > 0
    else if Deeper > 0 then
      First := Max(First, -Depth / Deeper)
    else
      Last := Min(Last, -Depth / Deeper);
    Result := Result and (First < Last);
  end;
  A := Add3(Middle, Scale3(Way, First));
  B := Add3(Middle, Scale3(Way, Last));
end;

function NearestSpot(const A, B: TVector3; const Ray: TRay3): TVector3;
var
  Way: TVector3;
  Size, Place: Double;
begin
  Way := Sub3(B, A);
  Size := Length3(Way);
  if Size <= 0 then Exit(A);
  Way := Scale3(Way, 1 / Size);
  if not NearestOnLine(A, Way, Ray, Place) then Place := 0;
  Result := Add3(A, Scale3(Way, EnsureRange(Place, 0, Size)));
end;

function PlaceUnder(Model: TSketchModel; Camera: TCamera3D; X, Y: Double;
  out Distance: Double; Through: Boolean): Integer;
var
  Others: TOtherEdges;
  I: Integer;
  Best, Pixels: Double;
  Ray: TRay3;
  P: TVector3;
begin
  Result := -1;
  Distance := 0;
  Best := EdgeReach;
  Ray := Camera.RayAt(X, Y);
  Others := OtherEdges(Model, Camera, X, Y, True);
  for I := 0 to High(Others) do
  begin
    if Others[I].Hidden then Continue;
    P := NearestSpot(Others[I].A, Others[I].B, Ray);
    Pixels := PixelsFrom(Camera, P, X, Y);
    if (Pixels >= Best) or not IsFree(Model, Camera, P, Through) then Continue;
    Best := Pixels;
    Result := Others[I].Place;
  end;
  if Result < 0 then
    Result := Model.PlaceAt(Ray, Distance);
end;

function WayOf(const Axes: TPlace3; Axis: Integer): TVector3;
begin
  case Axis of
    0: Result := Axes.X;
    1: Result := Axes.Y;
  else
    Result := Axes.Z;
  end;
end;

function AxisAt(Model: TSketchModel; Camera: TCamera3D; X, Y: Double; out Point: TVector3;
  Through: Boolean): Integer;
var
  I: Integer;
  Way, Best, Pixels: Double;
  P: TVector3;
  Axes: TPlace3;
begin
  Result := 0;
  Axes := Model.Axes;
  Best := EdgeReach;
  for I := 0 to 2 do
  begin
    if not NearestOnLine(Axes.Origin, WayOf(Axes, I), Camera.RayAt(X, Y), Way) then Continue;
    P := Add3(Axes.Origin, Scale3(WayOf(Axes, I), Way));
    Pixels := PixelsFrom(Camera, P, X, Y);
    if (Pixels >= Best) or not IsFree(Model, Camera, P, Through) then Continue;
    Best := Pixels;
    Result := I + 1;
    Point := P;
  end;
end;

function EdgeAt(Model: TSketchModel; Camera: TCamera3D; X, Y: Double;
  out Point: TVector3; Through: Boolean): Integer;
var
  I: Integer;
  A, Way, P: TVector3;
  Size, Place, Pixels, Best: Double;
  Ray: TRay3;
begin
  Result := -1;
  Best := EdgeReach;
  Ray := Camera.RayAt(X, Y);
  for I := 0 to Model.NumEdges - 1 do
  begin
    if Model.Edges[I].Dead or Model.Edges[I].Off or ((Model.Edges[I].Soft or
      Model.Edges[I].Hidden) and not Model.Style.HiddenEdges) then Continue;
    A := Model.Points[Model.Edges[I].A];
    Way := Sub3(Model.Points[Model.Edges[I].B], A);
    Size := Length3(Way);
    if Size <= 0 then Continue;
    Way := Scale3(Way, 1 / Size);
    if not NearestOnLine(A, Way, Ray, Place) then Place := 0;
    P := Add3(A, Scale3(Way, EnsureRange(Place, 0, Size)));
    Pixels := PixelsFrom(Camera, P, X, Y);
    if (Pixels >= Best) or not IsFree(Model, Camera, P, Through) then Continue;
    Best := Pixels;
    Result := I;
    Point := P;
  end;
end;

function OpenPlane(Camera: TCamera3D; const Axes: TPlace3): TVector3;
begin
  if Abs(Dot3(Camera.Forward, Axes.Z)) > 0.12 then
    Result := Axes.Z
  else if Abs(Dot3(Camera.Forward, Axes.Y)) >= Abs(Dot3(Camera.Forward, Axes.X)) then
    Result := Axes.Y
  else
    Result := Axes.X;
end;

function FindSnap(Model: TSketchModel; Camera: TCamera3D; X, Y: Double;
  const Base: TSnapBase; Through: Boolean): TSnap;
var
  Best: Double;
  Found: TSnap;
  Ray: TRay3;
  Axes: TPlace3;
  I, J, Count: Integer;
  Way: Double;
  P: TVector3;

  { The ends, middles and centers of a drawing, or else the nearest place on a line of it }
  procedure SearchDrawing(Index: Integer; Lines: Boolean);
  var
    D: TSketchDrawing;
    Way, PX, PY, Reach, Slope, T, Pixels: Double;
    K: Integer;
    Q: TVector3;

    function IsNear(AX, AY: Double): Boolean;
    begin
      Result := (Abs(AX - PX) <= Reach) and (Abs(AY - PY) <= Reach);
    end;

    procedure OfferPlace(AX, AY: Double; Kind: TSnapKind);
    begin
      if IsNear(AX, AY) then
      begin
        Q := DrawingPoint(D, AX, AY);
        Pixels := PixelsFrom(Camera, Q, X, Y);
        if Kind in [skMiddle, skCenter] then Pixels := Pixels + 2;
        if (Pixels >= Best) or not IsFree(Model, Camera, Q, Through) then Exit;
        Best := Pixels;
        Found.Kind := Kind;
        Found.Point := Q;
        Found.Edge := -1;
        Found.Drawing := Index;
        Found.HasLine := Kind in [skMiddle, skEdge];
        if not Found.HasLine then Exit;
        Found.LineA := DrawingPoint(D, D.Lines[K].X1, D.Lines[K].Y1);
        Found.LineB := DrawingPoint(D, D.Lines[K].X2, D.Lines[K].Y2);
      end;
    end;

  begin
    D := Model.Drawings[Index];
    if D.Hidden or (D.Lines = nil) or
      not RayMeetsPlane(Ray, D.Origin, DrawingNormal(D), Way) then Exit;
    Q := PointOnRay(Ray, Way);
    DrawingPlace(D, Q, PX, PY);
    { How far the reach goes in the plane, which can lie at a slant }
    Slope := Max(0.05, Abs(Dot3(Ray.Direction, DrawingNormal(D))));
    Reach := Camera.UnitsPerPixel(Q) * PointReach * 2 / Slope / DrawingScale(D);
    for K := 0 to High(D.Lines) do
      with D.Lines[K] do
      begin
        if (Min(X1, X2) > PX + Reach) or (Max(X1, X2) < PX - Reach) or
          (Min(Y1, Y2) > PY + Reach) or (Max(Y1, Y2) < PY - Reach) then Continue;
        if Lines then
        begin
          T := ((PX - X1) * (X2 - X1) + (PY - Y1) * (Y2 - Y1)) /
            Max(Sqr(X2 - X1) + Sqr(Y2 - Y1), 1e-300);
          T := EnsureRange(T, 0, 1);
          OfferPlace(X1 + (X2 - X1) * T, Y1 + (Y2 - Y1) * T, skEdge);
          Continue;
        end;
        OfferPlace(X1, Y1, skEnd);
        OfferPlace(X2, Y2, skEnd);
        if not Round then
          OfferPlace((X1 + X2) / 2, (Y1 + Y2) / 2, skMiddle);
      end;
    if not Lines then
      for K := 0 to High(D.Centers) do
        OfferPlace(D.Centers[K].X, D.Centers[K].Y, skCenter);
  end;

  function Offer(const P: TVector3; Kind: TSnapKind; Edge: Integer): Boolean;
  var
    Pixels: Double;
  begin
    Pixels := PixelsFrom(Camera, P, X, Y);
    { A corner wins over the middle of a short edge. }
    if Kind in [skMiddle, skCenter] then Pixels := Pixels + 2;
    { Often a guide crosses at a corner, which says more. }
    if Kind = skCross then Pixels := Pixels + 1;
    Result := (Pixels < Best) and IsFree(Model, Camera, P, Through);
    if not Result then Exit;
    Best := Pixels;
    Found.Kind := Kind;
    Found.Point := P;
    Found.Edge := Edge;
    Found.HasLine := False;
  end;

  procedure OfferOn(const P, A, B: TVector3; Kind: TSnapKind; Edge: Integer);
  begin
    if not Offer(P, Kind, Edge) then Exit;
    Found.HasLine := True;
    Found.LineA := A;
    Found.LineB := B;
  end;

var
  FaceWay, OtherWay, DrawingWay: Double;
  Side: TVector3;
  Others: TOtherEdges;
  Guides: TSketchGuides;

  { Where guides near the mouse meet each other, an edge or an axis }
  procedure SearchCrosses;
  type
    TNearLine = record
      A, B: TVector3;
      IsGuide: Boolean;
    end;
  var
    Lines: array of TNearLine;
    Count, K, L: Integer;
    U, V, W, P: TVector3;
    Long1, Long2, Same, Rest, S, T: Double;

    procedure Add(const A, B: TVector3; IsGuide: Boolean);
    begin
      if PixelsFrom(Camera, NearestSpot(A, B, Ray), X, Y) > PointReach then Exit;
      if Count = Length(Lines) then
        SetLength(Lines, Count * 2 + 8);
      Lines[Count].A := A;
      Lines[Count].B := B;
      Lines[Count].IsGuide := IsGuide;
      Inc(Count);
    end;

  begin
    Lines := nil;
    Count := 0;
    for K := 0 to High(Guides) do
      if GuideEnds(Camera, Guides[K], U, V) then Add(U, V, True);
    if Count = 0 then Exit;
    for K := 0 to 2 do
    begin
      W := Scale3(WayOf(Axes, K), Camera.Distance * 100);
      Add(Sub3(Axes.Origin, W), Add3(Axes.Origin, W), False);
    end;
    for K := 0 to Model.NumEdges - 1 do
      with Model.Edges[K] do
        if not Dead and not Hidden and not Off and not Soft then
          Add(Model.Points[A], Model.Points[B], False);
    for K := 0 to High(Others) do
      if not Others[K].Hidden then
        Add(Others[K].A, Others[K].B, False);
    for K := 0 to Count - 2 do
      if Lines[K].IsGuide then
        for L := K + 1 to Count - 1 do
        begin
          U := Sub3(Lines[K].B, Lines[K].A);
          V := Sub3(Lines[L].B, Lines[L].A);
          Long1 := Length3(U);
          Long2 := Length3(V);
          U := Scale3(U, 1 / Long1);
          V := Scale3(V, 1 / Long2);
          W := Sub3(Lines[L].A, Lines[K].A);
          Same := Dot3(U, V);
          Rest := 1 - Same * Same;
          if Rest < 1e-9 then Continue;
          S := (Dot3(W, U) - Same * Dot3(W, V)) / Rest;
          T := (Same * Dot3(W, U) - Dot3(W, V)) / Rest;
          if (S < -SamePoint) or (S > Long1 + SamePoint) or (T < -SamePoint) or
            (T > Long2 + SamePoint) then Continue;
          P := Add3(Lines[K].A, Scale3(U, S));
          { They can also only look as if they met. }
          if Length3(Sub3(P, Add3(Lines[L].A, Scale3(V, T)))) > 0.01 then Continue;
          Offer(P, skCross, -1);
        end;
  end;

  { A point along an axis is just where that meets the edge, the guide or the face below the
    mouse, so that nothing is left over. Without one it can be level with a point from before. }
  procedure EndAxis(const Direction: TVector3);
  var
    K: Integer;
    P: TVector3;
    Line: TRay3;
    Way: Double;
  begin
    if Found.Kind in [skEdge, skGuide] then
    begin
      if Found.HasLine and MeetsLine(Base.Point, Direction, Found.LineA, Found.LineB, P) and
        (PixelsFrom(Camera, P, X, Y) < PointReach) then
        Result.Point := P;
      Exit;
    end;
    if Found.HasFace and (Abs(Dot3(Direction, Found.Normal)) > 1e-6) then
    begin
      Line := Default(TRay3);
      Line.Origin := Base.Point;
      Line.Direction := Direction;
      if Dot3(Sub3(Result.Point, Base.Point), Direction) < 0 then
        Line.Direction := Scale3(Direction, -1);
      if RayMeetsPlane(Line, PointOnRay(Ray, FaceWay), Found.Normal, Way) and
        (Way > SamePoint) and
        (PixelsFrom(Camera, PointOnRay(Line, Way), X, Y) < EdgeReach) then
      begin
        Result.Point := PointOnRay(Line, Way);
        Exit;
      end;
    end;
    Best := EdgeReach;
    for K := 0 to High(Base.Trail) do
    begin
      P := Add3(Base.Point, Scale3(Direction,
        Dot3(Sub3(Base.Trail[K], Base.Point), Direction)));
      if (Length3(Sub3(P, Base.Trail[K])) <= SamePoint) or
        (Length3(Sub3(P, Base.Point)) <= SamePoint) or
        (PixelsFrom(Camera, P, X, Y) >= Best) then Continue;
      Best := PixelsFrom(Camera, P, X, Y);
      Result.Point := P;
      Result.IsLevel := True;
      Result.Level := Base.Trail[K];
    end;
  end;

begin
  Guides := Model.ShownNotes.Guides;
  Ray := Camera.RayAt(X, Y);
  Found := Default(TSnap);
  Found.Kind := skNone;
  Found.Point := Vector3(0, 0, 0);
  Found.Edge := -1;
  Found.Place := -1;
  Found.HasLine := False;
  Found.LineA := Found.Point;
  Found.LineB := Found.Point;
  Found.Face := Model.FaceAt(Ray, FaceWay);
  Found.HasFace := Found.Face >= 0;
  Found.Normal := Vector3(0, 0, 1);
  if Found.HasFace then
    Found.Normal := Model.Faces[Found.Face].Normal;
  { A face of the open part goes before others in the same plane. }
  if Model.Meets(Ray, OtherWay, Side) and
    (not Found.HasFace or (OtherWay < FaceWay * (1 - 1e-6))) then
  begin
    Found.HasFace := True;
    Found.Face := -1;
    Found.Normal := Side;
    FaceWay := OtherWay;
    Found.Place := Model.PlaceAt(Ray, OtherWay);
    if OtherWay > FaceWay * (1 + 1e-6) then
      Found.Place := -1;
  end;
  Found.Drawing := Model.DrawingAt(Ray, DrawingWay);
  { A face that lies on the drawing covers it. }
  if (Found.Drawing >= 0) and Found.HasFace then
    if DrawingWay < FaceWay * (1 - 1e-6) then
    begin
      Found.Face := -1;
      Found.Place := -1;
      Found.HasFace := False;
    end
    else
      Found.Drawing := -1;
  Best := PointReach;
  Axes := Model.Axes;
  Offer(Axes.Origin, skOrigin, -1);
  for I := 0 to Model.NumEdges - 1 do
  begin
    if Model.Edges[I].Dead or Model.Edges[I].Hidden or Model.Edges[I].Off then Continue;
    Offer(Model.Points[Model.Edges[I].A], skEnd, I);
    Offer(Model.Points[Model.Edges[I].B], skEnd, I);
    if (Model.Edges[I].Curve <= 0) and not Model.Edges[I].Soft then
      OfferOn(Scale3(Add3(Model.Points[Model.Edges[I].A], Model.Points[Model.Edges[I].B]),
        0.5), Model.Points[Model.Edges[I].A], Model.Points[Model.Edges[I].B], skMiddle, I);
  end;
  { The center of a whole circle or polygon. Its edges stand together, one after the other. }
  I := 0;
  while I < Model.NumEdges do
  begin
    J := I;
    P := Vector3(0, 0, 0);
    Count := 0;
    while (J < Model.NumEdges) and (Model.Edges[J].Curve <> 0) and
      (Model.Edges[J].Curve = Model.Edges[I].Curve) do
    begin
      P := Add3(P, Add3(Model.Points[Model.Edges[J].A], Model.Points[Model.Edges[J].B]));
      Inc(Count);
      Inc(J);
    end;
    if (Count > 2) and ((Model.Edges[I].A = Model.Edges[J - 1].B) or
      (Model.Edges[I].B = Model.Edges[J - 1].A) or (Model.Edges[I].A = Model.Edges[J - 1].A)) then
      Offer(Scale3(P, 0.5 / Count), skCenter, I);
    I := Max(J, I + 1);
  end;
  Others := OtherEdges(Model, Camera, X, Y, False);
  for I := 0 to High(Others) do
  begin
    Offer(Others[I].A, skEnd, -1);
    Offer(Others[I].B, skEnd, -1);
    if not Others[I].Curve and not Others[I].Hidden then
      OfferOn(Scale3(Add3(Others[I].A, Others[I].B), 0.5), Others[I].A, Others[I].B,
        skMiddle, -1);
  end;
  for I := 0 to High(Guides) do
    if not Guides[I].Endless then
    begin
      Offer(Guides[I].B, skGuidePoint, -1);
      Offer(Guides[I].A, skGuidePoint, -1);
    end;
  SearchCrosses;
  for I := 0 to Model.NumDrawings - 1 do
    SearchDrawing(I, False);
  if Found.Kind = skNone then
  begin
    Found.Edge := EdgeAt(Model, Camera, X, Y, P, Through);
    if Found.Edge >= 0 then
    begin
      Found.Kind := skEdge;
      Found.Point := P;
      Found.HasLine := True;
      Found.LineA := Model.Points[Model.Edges[Found.Edge].A];
      Found.LineB := Model.Points[Model.Edges[Found.Edge].B];
    end
    else
    begin
      Best := EdgeReach;
      for I := 0 to High(Others) do
        if not Others[I].Hidden then
          OfferOn(NearestSpot(Others[I].A, Others[I].B, Ray), Others[I].A, Others[I].B,
            skEdge, -1);
      for I := 0 to Model.NumDrawings - 1 do
        SearchDrawing(I, True);
      if Found.Kind = skNone then
        for I := 0 to High(Guides) do
          if GuideEnds(Camera, Guides[I], P, Side) then
            OfferOn(NearestSpot(P, Side, Ray), P, Side, skGuide, -1);
    end;
  end;
  Result := Found;

  if Base.Used and Base.Locked then
  begin
    if (Result.Kind in [skEdge, skGuide]) and Result.HasLine and MeetsLine(Base.Point,
      Base.Direction, Result.LineA, Result.LineB, P) and
      (PixelsFrom(Camera, P, X, Y) < PointReach) then
      Way := Dot3(Sub3(P, Base.Point), Base.Direction)
    else if Result.Kind <> skNone then
      Way := Dot3(Sub3(Result.Point, Base.Point), Base.Direction)
    else if not NearestOnLine(Base.Point, Base.Direction, Ray, Way) then
      Way := 0;
    Result.Kind := skLocked;
    Result.Point := Add3(Base.Point, Scale3(Base.Direction, Way));
    Exit;
  end;
  if Result.Kind in [skOrigin, skEnd, skMiddle, skCenter, skCross, skGuidePoint] then Exit;

  if Base.Used then
  begin
    { Along an axis }
    Best := EdgeReach;
    for I := 0 to 2 do
    begin
      if not NearestOnLine(Base.Point, WayOf(Axes, I), Ray, Way) then Continue;
      P := Add3(Base.Point, Scale3(WayOf(Axes, I), Way));
      { Close to the base every way is along an axis. }
      if PixelsFrom(Camera, Base.Point, X, Y) < 6 then Break;
      if PixelsFrom(Camera, P, X, Y) >= Best then Continue;
      Best := PixelsFrom(Camera, P, X, Y);
      Result.Kind := TSnapKind(Ord(skAxisX) + I);
      Result.Point := P;
    end;
    if Result.Kind in [skAxisX..skAxisZ] then
      EndAxis(WayOf(Axes, Ord(Result.Kind) - Ord(skAxisX)));
  end;
  if Result.Kind <> skNone then Exit;

  if Result.HasFace then
  begin
    Result.Kind := skFace;
    Result.Point := PointOnRay(Ray, FaceWay);
    Exit;
  end;
  if Result.Drawing >= 0 then
  begin
    Result.Kind := skDrawing;
    Result.Point := PointOnRay(Ray, DrawingWay);
    Exit;
  end;
  Result.Kind := skGround;
  P := Axes.Origin;
  if Base.Used then P := Base.Point;
  if RayMeetsPlane(Ray, P, OpenPlane(Camera, Axes), Way) and (Way < Camera.Distance * 50) then
    Result.Point := PointOnRay(Ray, Way)
  else
    Result.Point := PointOnRay(Ray, Camera.Distance);
end;

end.
