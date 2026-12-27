{ Finds the ground that the mouse is over, in a group or beside all groups, and puts it back
  when Scene3D.Sketch.Terrain has changed it. }
unit Scene3D.Sketch.Ground;

{$mode delphi}{$H+}

interface

uses
  Math, Scene3D.Geometry, Scene3D.Sketch.Model, Scene3D.Sketch.Terrain;

type
  TGroundSpot = record
    { The part, or -1 when the face is not in one }
    Place: Integer;
    { In the content of the part, or in the model }
    Face: Integer;
    Point: TVector3;
  end;

{ The face of a surface at a ray. False when nothing is there, or only something upright. }
function FindGround(Model: TSketchModel; const Ray: TRay3; out Spot: TGroundSpot): Boolean;
{ Everything that is connected with the face, to be changed. Rest is what else is there, and
  has to be given back. The caller frees the result. }
function TakeGround(Model: TSketchModel; const Spot: TGroundSpot;
  out Rest: TSketchContent): TTerrain;
{ In a change of the model }
procedure PutGround(Model: TSketchModel; const Spot: TGroundSpot; Terrain: TTerrain;
  const Rest: TSketchContent);
{ Everything in a part as it lies in the world, also in the parts inside, or nothing when it
  is hidden }
function WholePlace(Model: TSketchModel; const Place: TSketchPlace): TSketchContent;
{ What is selected as it lies in the world, also what is inside of parts }
function SelectedContent(Model: TSketchModel): TSketchContent;

implementation

function FindGround(Model: TSketchModel; const Ray: TRay3; out Spot: TGroundSpot): Boolean;
var
  Way, PlaceWay: Double;
  Content: TSketchContent;
begin
  Result := False;
  Spot.Face := Model.FaceAt(Ray, Way);
  Spot.Place := Model.PlaceAt(Ray, PlaceWay);
  if (Spot.Place >= 0) and ((Spot.Face < 0) or (PlaceWay < Way)) then
  begin
    Content := Model.PartContent(Spot.Place);
    Spot.Face := ContentFaceAt(Content, Ray, Way, PlaceWay * (1 - 1e-6) - 0.01);
    if Spot.Face < 0 then Exit;
    Result := Abs(Content.Faces[Spot.Face].Normal.Z) > 1e-3;
  end
  else
  begin
    Spot.Place := -1;
    if Spot.Face < 0 then Exit;
    Result := Abs(Model.Faces[Spot.Face].Normal.Z) > 1e-3;
  end;
  Spot.Point := PointOnRay(Ray, Way);
end;

{ Adds the points, edges and faces of one content to another one }
procedure Add(var Content: TSketchContent; const More: TSketchContent);
var
  Points, Edges, Faces, I, J, K: Integer;
  Loops: TLoops;
begin
  Points := Length(Content.Points);
  Edges := Length(Content.Edges);
  Faces := Length(Content.Faces);
  SetLength(Content.Points, Points + Length(More.Points));
  for I := 0 to High(More.Points) do
    Content.Points[Points + I] := More.Points[I];
  SetLength(Content.Edges, Edges + Length(More.Edges));
  for I := 0 to High(More.Edges) do
  begin
    Content.Edges[Edges + I] := More.Edges[I];
    Inc(Content.Edges[Edges + I].A, Points);
    Inc(Content.Edges[Edges + I].B, Points);
  end;
  SetLength(Content.Faces, Faces + Length(More.Faces));
  for I := 0 to High(More.Faces) do
  begin
    Loops := nil;
    SetLength(Loops, Length(More.Faces[I].Loops));
    for J := 0 to High(Loops) do
    begin
      SetLength(Loops[J], Length(More.Faces[I].Loops[J]));
      for K := 0 to High(Loops[J]) do
        Loops[J][K] := More.Faces[I].Loops[J][K] + Points;
    end;
    Content.Faces[Faces + I] := More.Faces[I];
    Content.Faces[Faces + I].Loops := Loops;
  end;
end;

{ Only the edges and faces whose points are marked, or are not }
function Part(const Content: TSketchContent; const Marked: array of Boolean;
  Value: Boolean): TSketchContent;
var
  Places: TIndexes;
  I, J, K, N: Integer;
  Loops: TLoops;
begin
  Result := Default(TSketchContent);
  Places := nil;
  SetLength(Places, Length(Content.Points));
  SetLength(Result.Points, Length(Content.Points));
  N := 0;
  for I := 0 to High(Content.Points) do
    if Marked[I] = Value then
    begin
      Places[I] := N;
      Result.Points[N] := Content.Points[I];
      Inc(N);
    end;
  SetLength(Result.Points, N);
  SetLength(Result.Edges, Length(Content.Edges));
  N := 0;
  for I := 0 to High(Content.Edges) do
    if Marked[Content.Edges[I].A] = Value then
    begin
      Result.Edges[N] := Content.Edges[I];
      Result.Edges[N].A := Places[Result.Edges[N].A];
      Result.Edges[N].B := Places[Result.Edges[N].B];
      Inc(N);
    end;
  SetLength(Result.Edges, N);
  SetLength(Result.Faces, Length(Content.Faces));
  N := 0;
  for I := 0 to High(Content.Faces) do
    if Marked[Content.Faces[I].Loops[0][0]] = Value then
    begin
      Loops := nil;
      SetLength(Loops, Length(Content.Faces[I].Loops));
      for J := 0 to High(Loops) do
      begin
        SetLength(Loops[J], Length(Content.Faces[I].Loops[J]));
        for K := 0 to High(Loops[J]) do
          Loops[J][K] := Places[Content.Faces[I].Loops[J][K]];
      end;
      Result.Faces[N] := Content.Faces[I];
      Result.Faces[N].Loops := Loops;
      Inc(N);
    end;
  SetLength(Result.Faces, N);
end;

function TakeGround(Model: TSketchModel; const Spot: TGroundSpot;
  out Rest: TSketchContent): TTerrain;
var
  Content, Ground: TSketchContent;
  Marked: array of Boolean;
  I, J, K, Face: Integer;
  Again: Boolean;
begin
  if Spot.Place >= 0 then
    Content := Model.PartContent(Spot.Place)
  else
    Content := Model.Content;
  Marked := nil;
  SetLength(Marked, Length(Content.Points));
  Marked[Content.Faces[Spot.Face].Loops[0][0]] := True;
  repeat
    Again := False;
    for I := 0 to High(Content.Edges) do
      with Content.Edges[I] do
        if Marked[A] <> Marked[B] then
        begin
          Marked[A] := True;
          Marked[B] := True;
          Again := True;
        end;
    { The other way round, too, because the edges of a grid come in rows }
    for I := High(Content.Edges) downto 0 do
      with Content.Edges[I] do
        if Marked[A] <> Marked[B] then
        begin
          Marked[A] := True;
          Marked[B] := True;
        end;
    { The holes of a face hang together with it only through the face. }
    for I := 0 to High(Content.Faces) do
      with Content.Faces[I] do
        for J := 1 to High(Loops) do
          if Marked[Loops[0][0]] <> Marked[Loops[J][0]] then
          begin
            for K := 0 to High(Loops) do Marked[Loops[K][0]] := True;
            Again := True;
          end;
  until not Again;
  Face := 0;
  for I := 0 to Spot.Face - 1 do
    if Marked[Content.Faces[I].Loops[0][0]] then Inc(Face);
  Ground := Part(Content, Marked, True);
  Rest := Part(Content, Marked, False);
  Rest.Places := Content.Places;
  Rest.Guides := Content.Guides;
  Rest.Sizes := Content.Sizes;
  Result := TTerrain.Create(Ground, Face);
end;

procedure PutGround(Model: TSketchModel; const Spot: TGroundSpot; Terrain: TTerrain;
  const Rest: TSketchContent);
var
  All: TSketchContent;
begin
  All := Rest;
  Add(All, Terrain.Content);
  Model.ReplaceContent(Spot.Place, All);
end;

function WholePlace(Model: TSketchModel; const Place: TSketchPlace): TSketchContent;
var
  Found: TSketchContent;

  procedure AddPart(const Place: TSketchPlace; const Outer: TPlace3);
  var
    World: TPlace3;
    I: Integer;
  begin
    if Place.Dead or Place.Hidden or Place.Off then Exit;
    World := PlaceInside(Outer, Place.Place);
    Add(Found, MovedContent(Model.Parts[Place.Part].Content, World));
    for I := 0 to High(Model.Parts[Place.Part].Content.Places) do
      AddPart(Model.Parts[Place.Part].Content.Places[I], World);
  end;

begin
  Found := Default(TSketchContent);
  AddPart(Place, NoPlace3);
  Result := Found;
end;

function SelectedContent(Model: TSketchModel): TSketchContent;
var
  All, Found: TSketchContent;
  Loops: TLoops;
  Places: TIndexes;
  I, J, K, N: Integer;

  function Need(Point: Integer): Integer;
  begin
    if Places[Point] < 0 then
    begin
      Places[Point] := N;
      Found.Points[N] := All.Points[Point];
      Inc(N);
    end;
    Result := Places[Point];
  end;

begin
  Found := Default(TSketchContent);
  All := Model.Content;
  Places := nil;
  SetLength(Places, Length(All.Points));
  for I := 0 to High(Places) do Places[I] := -1;
  SetLength(Found.Points, Length(All.Points));
  N := 0;
  for I := 0 to High(All.Edges) do
    if All.Edges[I].Selected then
    begin
      SetLength(Found.Edges, Length(Found.Edges) + 1);
      Found.Edges[High(Found.Edges)] := All.Edges[I];
      Found.Edges[High(Found.Edges)].A := Need(All.Edges[I].A);
      Found.Edges[High(Found.Edges)].B := Need(All.Edges[I].B);
    end;
  for I := 0 to High(All.Faces) do
    if All.Faces[I].Selected then
    begin
      SetLength(Found.Faces, Length(Found.Faces) + 1);
      Found.Faces[High(Found.Faces)] := All.Faces[I];
      Loops := nil;
      SetLength(Loops, Length(All.Faces[I].Loops));
      for J := 0 to High(Loops) do
      begin
        SetLength(Loops[J], Length(All.Faces[I].Loops[J]));
        for K := 0 to High(Loops[J]) do
          Loops[J][K] := Need(All.Faces[I].Loops[J][K]);
      end;
      Found.Faces[High(Found.Faces)].Loops := Loops;
    end;
  SetLength(Found.Points, N);
  for I := 0 to High(All.Places) do
    if All.Places[I].Selected then Add(Found, WholePlace(Model, All.Places[I]));
  Result := Found;
end;

end.
