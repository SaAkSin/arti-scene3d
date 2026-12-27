{ Paints a model with a photo from where it was taken, as a projector there would do it. }
unit Scene3D.Sketch.Project;

{$mode delphi}{$H+}

interface

uses
  Math, Scene3D.Geometry, Scene3D.Sketch.Look, Scene3D.Sketch.Model, Scene3D.Sketch.Match;

type
  TProjectOptions = record
    { Also faces that have a material already }
    Overwrites: Boolean;
    { Cuts faces where something else covers them, and leaves out what is covered. Faces in
      parts are not cut. }
    Trims: Boolean;
  end;

{ Whether a face that the camera sees has a material already. Both functions are for what is
  selected, or for everything when nothing is. }
function HasPaintBefore(Model: TSketchModel; const Camera: TSketchCamera): Boolean;
{ Between BeginChange and EndChange. Puts a material with a picture on the side of each face
  that looks to the camera, but on the back of it only where one sees that, and tells how many faces that were. }
function ProjectMaterial(Model: TSketchModel; const Camera: TSketchCamera; Material: Integer;
  const Options: TProjectOptions): Integer;

implementation

const
  { In millimeters: how far beside a line it is looked whether something covers a face there,
    and how much nearer that has to be }
  Beside = 0.2;
  Nearer = 0.05;

type
  TProjector = class
  private
    FModel: TSketchModel;
    FCamera: TSketchCamera;
    FMap: TTextureMap;
    FMaterial: Integer;
    FOptions: TProjectOptions;
    FAll: Boolean;
    FCount: Integer;
    { The outlines of all faces in the world, for Trim }
    FLoops: array of TVectors;
    FNormals: TVectors;
    function Collect(const Points: TVectors; const Face: TSketchFace; const World: TPlace3;
      var Paint: TFacePaint): Boolean;
    function Look(const Points: TVectors; const Face: TSketchFace; const World: TPlace3;
      var Paint: TFacePaint): Boolean;
    function Project(const Points: TVectors; const Face: TSketchFace; const World: TPlace3;
      var Paint: TFacePaint): Boolean;
    function IsCovered(const P: TVector3): Boolean;
    procedure Outline(Face: Integer; var Lines: TVectors);
    procedure Trim;
  end;

{ Whether a face looks to the eye, and with which side }
function LooksTo(const Eye, Corner, Normal: TVector3; const World: TPlace3;
  out Back: Boolean): Boolean;
var
  Way: Double;
begin
  Way := Dot3(PlaceNormal(World, Normal), Sub3(Eye, PlacePoint(World, Corner)));
  Back := Way < 0;
  Result := Abs(Way) > 1e-3;
end;

function PaintOf(const Paint: TFacePaint; Back: Boolean): Integer;
begin
  if Back then Result := Paint.Back else Result := Paint.Front;
end;

{ A point inside of a face, away from its edges }
function PointIn(const Points: TVectors; const Face: TSketchFace; const World: TPlace3): TVector3;
const
  Rows = 7;
var
  U, V, Base, P, Q: TVector3;
  I, J, K, N, Count: Integer;
  Low, High, Y, X1, X2, Y1, Y2, Wide, Best: Double;
  Cuts: array of Double;
begin
  PlaneAxes(Face.Normal, U, V);
  Base := Points[Face.Loops[0][0]];
  Low := MaxDouble;
  High := -MaxDouble;
  for I := 0 to System.High(Face.Loops[0]) do
  begin
    Y := Dot3(Sub3(Points[Face.Loops[0][I]], Base), V);
    Low := Min(Low, Y);
    High := Max(High, Y);
  end;
  Best := -1;
  Result := Base;
  Cuts := nil;
  for N := 1 to Rows do
  begin
    { Not where corners usually are }
    Y := Low + (High - Low) * (N - 0.47) / Rows;
    Count := 0;
    for I := 0 to System.High(Face.Loops) do
      for J := 0 to System.High(Face.Loops[I]) do
      begin
        P := Sub3(Points[Face.Loops[I][J]], Base);
        Q := Sub3(Points[Face.Loops[I][(J + 1) mod Length(Face.Loops[I])]], Base);
        Y1 := Dot3(P, V);
        Y2 := Dot3(Q, V);
        if (Y1 > Y) = (Y2 > Y) then Continue;
        X1 := Dot3(P, U);
        X2 := Dot3(Q, U);
        X1 := X1 + (X2 - X1) * (Y - Y1) / (Y2 - Y1);
        SetLength(Cuts, Count + 1);
        K := Count;
        while (K > 0) and (Cuts[K - 1] > X1) do
        begin
          Cuts[K] := Cuts[K - 1];
          Dec(K);
        end;
        Cuts[K] := X1;
        Inc(Count);
      end;
    for I := 0 to Count div 2 - 1 do
    begin
      Wide := Cuts[I * 2 + 1] - Cuts[I * 2];
      if Wide <= Best then Continue;
      Best := Wide;
      Result := Add3(Base, Add3(Scale3(U, (Cuts[I * 2] + Cuts[I * 2 + 1]) / 2), Scale3(V, Y)));
    end;
  end;
  Result := PlacePoint(World, Result);
end;

function TProjector.Look(const Points: TVectors; const Face: TSketchFace;
  const World: TPlace3; var Paint: TFacePaint): Boolean;
var
  Back: Boolean;
begin
  if LooksTo(FCamera.Eye, Points[Face.Loops[0][0]], Face.Normal, World, Back) and
    (PaintOf(Paint, Back) > 0) and
    not (Back and IsCovered(PointIn(Points, Face, World))) then
    Inc(FCount);
  Result := False;
end;

function TProjector.Project(const Points: TVectors; const Face: TSketchFace;
  const World: TPlace3; var Paint: TFacePaint): Boolean;
var
  Back: Boolean;
begin
  Result := False;
  if not LooksTo(FCamera.Eye, Points[Face.Loops[0][0]], Face.Normal, World, Back) then Exit;
  if (PaintOf(Paint, Back) > 0) and not FOptions.Overwrites then Exit;
  { The back of a face is mostly inside of a body, where nobody sees it. }
  if (FOptions.Trims or Back) and IsCovered(PointIn(Points, Face, World)) then Exit;
  if Back then
  begin
    Paint.Back := FMaterial;
    Paint.BackMap := MovedMap(FMap, World);
    Paint.BackProjected := True;
  end
  else
  begin
    Paint.Front := FMaterial;
    Paint.FrontMap := MovedMap(FMap, World);
    Paint.FrontProjected := True;
  end;
  Inc(FCount);
  Result := True;
end;

function TProjector.IsCovered(const P: TVector3): Boolean;
var
  Ray: TRay3;
  Way, Distance: Double;
begin
  Ray.Origin := FCamera.Eye;
  Ray.Direction := Sub3(P, Ray.Origin);
  Way := Length3(Ray.Direction);
  Ray.Direction := Normalize3(Ray.Direction);
  Result := FModel.Meets(Ray, Distance) and (Distance < Way - Nearer);
end;

function TProjector.Collect(const Points: TVectors; const Face: TSketchFace;
  const World: TPlace3; var Paint: TFacePaint): Boolean;
var
  I, J: Integer;
begin
  Result := False;
  for I := 0 to High(Face.Loops) do
  begin
    SetLength(FLoops, Length(FLoops) + 1);
    SetLength(FLoops[High(FLoops)], Length(Face.Loops[I]));
    for J := 0 to High(Face.Loops[I]) do
      FLoops[High(FLoops)][J] := PlacePoint(World, Points[Face.Loops[I][J]]);
    SetLength(FNormals, Length(FNormals) + 1);
    FNormals[High(FNormals)] := PlaceNormal(World, Face.Normal);
  end;
end;

{ Adds the lines on a face, two points for each of them, on one side of which something covers
  it and on the other side not }
procedure TProjector.Outline(Face: Integer; var Lines: TVectors);
type
  TLine = record
    X1, Y1, X2, Y2: Double;
    IsEdge: Boolean;
  end;
var
  All: array of TLine;
  Count, I, J, K, N: Integer;
  U, V, Normal, Base: TVector3;
  Low, High: array[0..1] of Double;
  EyeHeight, X, Y, Cross, S, T: Double;
  Cuts: array of Double;
  Shape: TSketchFace;

  procedure Add(const P, Q: TVector3; IsEdge: Boolean);
  begin
    if Count = Length(All) then SetLength(All, Count * 2 + 64);
    All[Count].X1 := Dot3(Sub3(P, Base), U);
    All[Count].Y1 := Dot3(Sub3(P, Base), V);
    All[Count].X2 := Dot3(Sub3(Q, Base), U);
    All[Count].Y2 := Dot3(Sub3(Q, Base), V);
    All[Count].IsEdge := IsEdge;
    with All[Count] do
      if (Hypot(X2 - X1, Y2 - Y1) < Beside) or (Min(X1, X2) > High[0]) or
        (Min(Y1, Y2) > High[1]) or (Max(X1, X2) < Low[0]) or (Max(Y1, Y2) < Low[1]) then Exit;
    Inc(Count);
  end;

  function HeightOf(const P: TVector3): Double;
  begin
    Result := Dot3(Sub3(P, Base), Normal);
  end;

  { Where a point before the face is seen on it }
  function Shadow(const P: TVector3): TVector3;
  begin
    Result := Add3(FCamera.Eye, Scale3(Sub3(P, FCamera.Eye),
      EyeHeight / (EyeHeight - HeightOf(P))));
  end;

  { Only what is between the plane of the face and the eye }
  procedure AddShadow(P, Q: TVector3);
  var
    A, B, Most: Double;
    Swap: TVector3;
  begin
    if HeightOf(P) > HeightOf(Q) then
    begin
      Swap := P;
      P := Q;
      Q := Swap;
    end;
    A := HeightOf(P);
    B := HeightOf(Q);
    Most := EyeHeight * 0.9999;
    if (B < -1e-3) or (A > Most) then Exit;
    Swap := P;
    if A < 0 then P := Add3(P, Scale3(Sub3(Q, P), -A / Max(B - A, 1e-9)));
    if B > Most then Q := Add3(Swap, Scale3(Sub3(Q, Swap), (Most - A) / (B - A)));
    Add(Shadow(P), Shadow(Q), False);
  end;

  { The line in which another face goes through the plane, as far as corners tell it. What is
    not in the other face covers nothing on both sides. }
  procedure AddMeeting(const Loop: TVectors; const Other: TVector3);
  var
    Way, P, Q, First, Last: TVector3;
    A, B: Double;
    I, Found: Integer;
  begin
    Way := Cross3(Normal, Other);
    if Length3(Way) < 1e-6 then Exit;
    Found := 0;
    First := Base;
    Last := Base;
    for I := 0 to System.High(Loop) do
    begin
      P := Loop[I];
      Q := Loop[(I + 1) mod Length(Loop)];
      A := HeightOf(P);
      B := HeightOf(Q);
      if (A > 0) = (B > 0) then Continue;
      P := Add3(P, Scale3(Sub3(Q, P), A / (A - B)));
      if (Found = 0) or (Dot3(Sub3(P, First), Way) < 0) then First := P;
      if (Found = 0) or (Dot3(Sub3(P, Last), Way) > 0) then Last := P;
      Inc(Found);
    end;
    if Found > 1 then Add(First, Last, False);
  end;

  function InSpace(X, Y: Double): TVector3;
  begin
    Result := Add3(Base, Add3(Scale3(U, X), Scale3(V, Y)));
  end;

  { By the edges of the face, against which the other lines are cut }
  function IsOn(X, Y: Double): Boolean;
  var
    I: Integer;
  begin
    Result := False;
    for I := 0 to Count - 1 do
      with All[I] do
        if IsEdge and ((Y1 > Y) <> (Y2 > Y)) and
          (X < X1 + (X2 - X1) * (Y - Y1) / (Y2 - Y1)) then Result := not Result;
  end;

begin
  Shape := FModel.Faces[Face];
  Normal := Shape.Normal;
  Base := FModel.Points[Shape.Loops[0][0]];
  if HeightOf(FCamera.Eye) < 0 then Normal := Scale3(Normal, -1);
  EyeHeight := HeightOf(FCamera.Eye);
  if EyeHeight < 1 then Exit;
  PlaneAxes(Normal, U, V);
  Low[0] := MaxDouble;
  Low[1] := MaxDouble;
  High[0] := -MaxDouble;
  High[1] := -MaxDouble;
  for I := 0 to System.High(Shape.Loops[0]) do
  begin
    X := Dot3(Sub3(FModel.Points[Shape.Loops[0][I]], Base), U);
    Y := Dot3(Sub3(FModel.Points[Shape.Loops[0][I]], Base), V);
    Low[0] := Min(Low[0], X);
    Low[1] := Min(Low[1], Y);
    High[0] := Max(High[0], X);
    High[1] := Max(High[1], Y);
  end;
  All := nil;
  Count := 0;
  for I := 0 to System.High(Shape.Loops) do
    for J := 0 to System.High(Shape.Loops[I]) do
      Add(FModel.Points[Shape.Loops[I][J]],
        FModel.Points[Shape.Loops[I][(J + 1) mod Length(Shape.Loops[I])]], True);
  N := Count;
  for I := 0 to System.High(FLoops) do
  begin
    for J := 0 to System.High(FLoops[I]) do
      AddShadow(FLoops[I][J], FLoops[I][(J + 1) mod Length(FLoops[I])]);
    AddMeeting(FLoops[I], FNormals[I]);
  end;
  { Each one in the parts between where it meets the others }
  for I := N to Count - 1 do
  begin
    Cuts := [0, 1];
    for J := 0 to Count - 1 do
    begin
      if J = I then Continue;
      Cross := (All[I].X2 - All[I].X1) * (All[J].Y2 - All[J].Y1) -
        (All[I].Y2 - All[I].Y1) * (All[J].X2 - All[J].X1);
      if Abs(Cross) < 1e-6 then Continue;
      X := All[J].X1 - All[I].X1;
      Y := All[J].Y1 - All[I].Y1;
      S := (X * (All[J].Y2 - All[J].Y1) - Y * (All[J].X2 - All[J].X1)) / Cross;
      T := (X * (All[I].Y2 - All[I].Y1) - Y * (All[I].X2 - All[I].X1)) / Cross;
      if (S <= 0) or (S >= 1) or (T < -1e-6) or (T > 1 + 1e-6) then Continue;
      K := Length(Cuts);
      SetLength(Cuts, K + 1);
      while Cuts[K - 1] > S do
      begin
        Cuts[K] := Cuts[K - 1];
        Dec(K);
      end;
      Cuts[K] := S;
    end;
    for K := 0 to System.High(Cuts) - 1 do
      with All[I] do
      begin
        T := Hypot(X2 - X1, Y2 - Y1);
        if (Cuts[K + 1] - Cuts[K]) * T < Beside then Continue;
        S := (Cuts[K] + Cuts[K + 1]) / 2;
        X := (Y1 - Y2) / T * Beside;
        Y := (X2 - X1) / T * Beside;
        if not IsOn(X1 + (X2 - X1) * S + X, Y1 + (Y2 - Y1) * S + Y) or
          not IsOn(X1 + (X2 - X1) * S - X, Y1 + (Y2 - Y1) * S - Y) or
          (IsCovered(InSpace(X1 + (X2 - X1) * S + X, Y1 + (Y2 - Y1) * S + Y)) =
          IsCovered(InSpace(X1 + (X2 - X1) * S - X, Y1 + (Y2 - Y1) * S - Y))) then Continue;
        SetLength(Lines, Length(Lines) + 2);
        Lines[System.High(Lines) - 1] := InSpace(X1 + (X2 - X1) * Cuts[K],
          Y1 + (Y2 - Y1) * Cuts[K]);
        Lines[System.High(Lines)] := InSpace(X1 + (X2 - X1) * Cuts[K + 1],
          Y1 + (Y2 - Y1) * Cuts[K + 1]);
      end;
  end;
end;

procedure TProjector.Trim;
var
  I: Integer;
  Lines: TVectors;
  Back: Boolean;
begin
  FModel.RepaintFaces(False, Collect);
  Lines := nil;
  for I := 0 to FModel.NumFaces - 1 do
    with FModel.Faces[I] do
      if not Dead and not Hidden and not Paint.Off and (FAll or Selected) and
        LooksTo(FCamera.Eye, FModel.Points[Loops[0][0]], Normal, NoPlace3, Back) and
        (FOptions.Overwrites or (PaintOf(Paint, Back) = 0)) then
        Outline(I, Lines);
  if Lines = nil then Exit;
  for I := 0 to High(Lines) div 2 do
    FModel.AddEdge(Lines[I * 2], Lines[I * 2 + 1]);
  FModel.SplitFaces;
end;

function NewProjector(Model: TSketchModel; const Camera: TSketchCamera): TProjector;
begin
  Result := TProjector.Create;
  Result.FModel := Model;
  Result.FCamera := Camera;
  Result.FAll := not Model.HasSelection;
end;

function HasPaintBefore(Model: TSketchModel; const Camera: TSketchCamera): Boolean;
var
  Projector: TProjector;
begin
  Projector := NewProjector(Model, Camera);
  try
    Model.RepaintFaces(not Projector.FAll, Projector.Look);
    Result := Projector.FCount > 0;
  finally
    Projector.Free;
  end;
end;

function ProjectMaterial(Model: TSketchModel; const Camera: TSketchCamera; Material: Integer;
  const Options: TProjectOptions): Integer;
var
  Projector: TProjector;
begin
  Projector := NewProjector(Model, Camera);
  try
    Projector.FMaterial := Material;
    Projector.FOptions := Options;
    Projector.FMap := PhotoMap(Camera);
    if Options.Trims then Projector.Trim;
    Model.RepaintFaces(not Projector.FAll, Projector.Project);
    Result := Projector.FCount;
  finally
    Projector.Free;
  end;
end;

end.
