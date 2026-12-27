{ Draws the model: what is worked on, and the parts wherever they are placed. The triangles
  and lines of a part are on the graphics card only once. }
unit Scene3D.Sketch.Show;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Math, Vcl.Graphics, Scene3D.Geometry, Scene3D.Order, Scene3D.Painter,
  Scene3D.Sketch.Model, Scene3D.Sketch.Images, Scene3D.Sketch.Look, Scene3D.Sketch.Person,
  Scene3D.Sketch.Section, Scene3D.Sketch.Cut, Scene3D.Sketch.Hatch, Scene3D.Sketch.Normals,
  Scene3D.Light;

const
  PickedEdge = TColor($00E07818);
  { Around what is selected but locked }
  LockedEdge = TColor($002020E0);

type
  TShownSide = (ssBoth, ssFront, ssBack);

  { The faces and edges of one content }
  TContentShow = class
  private
    { Triangles with the same material. Zero leaves them the color for faces without one. }
    FMeshes: array of record
      Material: Integer;
      Side: TShownSide;
      NoCast, NoReceive, Net: Boolean;
      Mesh: TSceneMesh;
    end;
    FPicked: TSceneMesh;
    { What is selected is seen in every style. }
    FPickedEdges, FEdges: TSceneLines;
    { Of round surfaces, and for the thick lines around everything. The second ones are only
      there in a style that has them. }
    FProfiles, FOutlines, FPickedProfiles: TSceneProfiles;
    { Lines that belong together, for a style in which they are drawn by hand }
    FCurves: TSceneCurves;
    function MeshFor(Material: Integer; Side: TShownSide; const Paint: TFacePaint;
      Net: Boolean; const Origin: TVector3): TSceneMesh;
  public
    { Base is the material for faces without one, or zero. The face Hover looks as if it
      were selected. Level is how many open parts the content is in. }
    constructor Create(Model: TSketchModel; const Content: TSketchContent;
      const Style: TSketchStyle; Base: Integer; Hover: Integer = -1;
      Level: Integer = 0);
    destructor Destroy; override;
  end;

  TShownPart = record
    Version: Integer;
    { For faces without a material, when its picture has to be fitted to them. Zero is none. }
    Material: Integer;
    Show: TContentShow;
  end;

  { A picture of the style, and what is drawn with it }
  TShownPicture = record
    Image: TBytes;
    Texture: TSceneTexture;
  end;

  { Edges that are drawn by hand wait for the faces. What is light in them leaves no trace that
    could tell the faces behind to stay there. }
  TWaitingEdges = record
    Show: TContentShow;
    Place: TPlace3;
    Fade: Single;
    Net: Boolean;
    Cuts: TSceneCuts;
  end;

  { Faces that one can see through wait until all others are drawn. }
  TWaitingMesh = record
    Mesh: TSceneMesh;
    Look: TSceneLook;
    Cuts: TSceneCuts;
    Distance: Double;
    { Of two in the same content the back goes first, which is behind the front. }
    Rank: Integer;
  end;

  TModelShow = class
  private
    FModel: TSketchModel;
    FContent: TContentShow;
    { What is around each open part }
    FAround: array of record
      Points: TVectors;
      Faces: TSketchFaces;
      Show: TContentShow;
    end;
    { While other things are drawn than the open part: its number, so that its other places are
      found, or -1 }
    FAlike: Integer;
    FBoxes: TSceneLines;
    { What the active section plane cuts through }
    FCutLines: TSceneLines;
    FCutFill: TSceneMesh;
    FHatchLines: TSceneLines;
    { Those with a picture }
    FHatches: array of record
      Image: TBytes;
      Texture: TSceneTexture;
      Mesh: TSceneMesh;
    end;
    FParts: array of array of TShownPart;
    FTextures: array of record
      Image: TBytes;
      Color: LongWord;
      Recolor: TRecolor;
      Texture: TSceneTexture;
    end;
    { Of the style }
    FStrokes: TSceneStrokes;
    FEdges: array of TWaitingEdges;
    { How far from the camera the model begins and ends }
    FNearest, FFarthest: Double;
    FNumEdges: Integer;
    FMarks: array of TShownPicture;
    FHoldsPhoto: Boolean;
    FKnownPhoto: TBytes;
    { All around, where only one of both has something }
    FSky: TShownPicture;
    FSkyLight: TSceneLight;
    FWaiting: array of TWaitingMesh;
    FNumWaiting: Integer;
    FPainter: TScenePainter;
    FStyle, FBuiltStyle: TSketchStyle;
    { Of the materials or tags, when edges have them }
    FEdgeColors: TArray<LongWord>;
    { What turns to the camera looks along the first one, and its shadow along the second }
    FEye, FSunEye: TRay3;
    { Where the camera was when the shadows were made }
    FShadowEye: TRay3;
    { Another number for each time that something was built }
    FVersion: Integer;
    { The faces are drawn for the sun, to find the shadows. }
    FCasting: Boolean;
    { Also while casting: only where faces are, as the camera sees them }
    FWalking: Boolean;
    { Inside of something that always turns to the camera }
    FTurned: Boolean;
    { A photo lies on the faces. }
    FUnderPhoto: Boolean;
    { Inside of a part that has these }
    FNoCast, FNoReceive: Boolean;
    { Whether the part at hand is hidden, but shown as a net }
    FNet: Boolean;
    FFigure: TPersonFigure;
    procedure DrawSky(Painter: TScenePainter);
    function HasSky: Boolean;
    procedure BuildCut;
    procedure BuildHatch(const Hatch: TSketchHatch; const Plane: TCutPlane;
      const Corners: TVectors);
    { From now on as the content of an open part, or of the model with Level 0 }
    procedure UseCuts(Painter: TScenePainter; Level: Integer);
    procedure DrawAll;
    { With ByTag of the style, Material is the number of a tag here and below. }
    procedure DrawContent(Show: TContentShow; const Place: TPlace3; Material: Integer;
      Fade: Single; Lines: Boolean);
    procedure DrawEdges(Show: TContentShow; const Place: TPlace3; Fade: Single;
      Lines: Boolean);
    procedure DrawLinesOf(Show: TContentShow; const Place: TPlace3; Fade: Single);
    procedure DrawPlace(const Item: TSketchPlace; const Outer: TPlace3; Material: Integer;
      Fade: Single);
    procedure DrawWaiting;
    procedure LookFrom(Camera: TCamera3D);
    function DrawPieces: Boolean;
    { Whether a part has to be built for this material that it gets from outside }
    function CountsInside(Material: Integer): Boolean;
    function HasPicture(Material: Integer): Boolean;
    { What faces inside of something show when they have no material themselves, or no tag
      when the style shows tags. Material is the same for what is around it. }
    function Within(const Item: TSketchPlace; Material: Integer): Integer;
    function ShowOf(Part, Material: Integer): TContentShow;
    { Those of the marks of the style that are in the frame of the camera }
    procedure DrawPhotos(AreBehind: Boolean);
    function TextureOf(Material: Integer): TSceneTexture;
  public
    constructor Create(Model: TSketchModel);
    destructor Destroy; override;
    { Takes over what has changed in the model }
    procedure Build(Hover: Integer);
    { To be called before anything else is drawn. Does nothing without shadows. }
    procedure FindShadows(Painter: TScenePainter; const Shadows: TSketchShadows);
    procedure Draw(Painter: TScenePainter);
    { What is drawn from here to EndFog of the painter is in the fog, if there is any. }
    procedure BeginFog(Painter: TScenePainter);
    { The pictures of the style that are behind the model, or those before it }
    procedure BuildStrokes;
    procedure DrawMarks(Painter: TScenePainter; AreBehind: Boolean);
    { Whether the picture is taken from where the photo of the style was }
    function HasPhoto(Painter: TScenePainter): Boolean;
    { Shows the photo wherever the camera is, while somebody looks for its place }
    property HoldsPhoto: Boolean read FHoldsPhoto write FHoldsPhoto;
    { The last one that belonged to a scene. It is not shown any more without one, such as
      after Undo. }
    property KnownPhoto: TBytes read FKnownPhoto write FKnownPhoto;
    { The color of the ground when its shadows cover a picture that is behind the model,
      or clNone when they only make darker what is there }
    function ShadowGround: TColor;
    { Something that does not belong to the model yet, after Draw. Places are parts in it. }
    procedure DrawLoose(Painter: TScenePainter; Show: TContentShow;
      const Places: TSketchPlaces; const Place: TPlace3);
    { What is drawn between these two is cut like the model, without its parts. }
    procedure BeginCut(Painter: TScenePainter);
    procedure EndCut(Painter: TScenePainter);
    { Counts for the next call of Build }
    property Style: TSketchStyle read FStyle write FStyle;
    { Throws a shadow if the model shows it. The owner draws it. }
    property Figure: TPersonFigure read FFigure write FFigure;
  end;

{ Changes the colors of a picture, so that on average it has the one of the material. The
  pixels have 32 bits. }
procedure RecolorPicture(Bitmap: TBitmap; Color: LongWord; Kind: TRecolor;
  Average: LongWord = 0);

implementation

const
  PickedColor = TColor($00F2C48C);
  XRayOpacity = 0.51;
  EdgeWidth = 1;
  HatchWidth = 1;
  { How much thicker the outlines are than other edges when they are drawn by hand }
  HandOutline = 1.25;
  OutlinesBehind = 0.0001;
  { Parts that are smaller in the picture, in pixels, are not drawn, or without their edges. }
  SmallestPart = 0.7;
  SmallestEdges = 2.5;

{ The way that SketchUp does it, as the library openskp (MIT, see tools/skp2ask) has found
  out: hue, lightness and saturation go as far as the average has to go. }

procedure FindHue(R, G, B: Single; out Hue, Light, Strong: Single);
var
  High, Low, Range: Single;
begin
  High := Max(R, Max(G, B));
  Low := Min(R, Min(G, B));
  Range := High - Low;
  Light := (High + Low) / 2;
  Hue := 0;
  Strong := 0;
  if Range <= 1e-6 then Exit;
  if Light <= 0.5 then
    Strong := Range / (High + Low)
  else
    Strong := Range / (2 - High - Low);
  if R = High then
    Hue := (G - B) / Range
  else if G = High then
    Hue := (B - R) / Range + 2
  else
    Hue := (R - G) / Range + 4;
  Hue := Hue / 6;
  Hue := Hue - Floor(Hue);
end;

procedure RecolorPicture(Bitmap: TBitmap; Color: LongWord; Kind: TRecolor;
  Average: LongWord = 0);
var
  Row: PByte;
  X, Y, I: Integer;
  Sums: array[0..2] of Int64;
  Hue, Light, Strong, NewHue, NewLight, NewStrong: Single;
  MoreHue, MoreLight, MoreStrong, Upper, Lower, Part: Single;
begin
  if (Kind = rcNone) or (Bitmap.Width = 0) or (Bitmap.Height = 0) then Exit;
  FillChar(Sums, SizeOf(Sums), 0);
  for Y := 0 to Bitmap.Height - 1 do
  begin
    Row := Bitmap.ScanLine[Y];
    for X := 0 to Bitmap.Width - 1 do
    begin
      for I := 0 to 2 do
        Inc(Sums[I], Row[I]);
      Inc(Row, 4);
    end;
  end;
  X := Bitmap.Width * Bitmap.Height;
  if Average <> 0 then
  begin
    X := 1;
    for I := 0 to 2 do
      Sums[I] := Average shr (16 - I * 8) and $FF;
  end;
  { The blue one comes first in a bitmap. }
  FindHue(Sums[2] div X / 255, Sums[1] div X / 255, Sums[0] div X / 255, Hue, Light, Strong);
  FindHue((Color and $FF) / 255, (Color shr 8 and $FF) / 255, (Color shr 16 and $FF) / 255,
    NewHue, NewLight, NewStrong);
  MoreHue := NewHue - Hue;
  MoreLight := NewLight - Light;
  MoreStrong := NewStrong - Strong;
  if (NewStrong = 0) and (Strong > 0) then MoreStrong := -1;
  for Y := 0 to Bitmap.Height - 1 do
  begin
    Row := Bitmap.ScanLine[Y];
    for X := 0 to Bitmap.Width - 1 do
    begin
      FindHue(Row[2] / 255, Row[1] / 255, Row[0] / 255, Hue, Light, Strong);
      if Kind = rcTint then
        Hue := NewHue
      else
      begin
        if Strong = 0 then Hue := -1 / 360;
        Hue := Hue + MoreHue;
        Hue := Hue - Floor(Hue);
      end;
      Light := EnsureRange(Light + MoreLight, 0.01, 1);
      Strong := EnsureRange(Strong + MoreStrong, 0, 1);
      if Light > 0.5 then
        Upper := Light + Strong * (1 - Light)
      else
        Upper := Light + Light * Strong;
      Lower := Light * 2 - Upper;
      for I := 0 to 2 do
      begin
        { Red is a third of the circle ahead, and blue one behind. }
        Part := Hue + (I - 1) / 3;
        Part := Part - Floor(Part);
        Part := EnsureRange(2 - Abs(Part * 6 - 2), 0, 1);
        Row[I] := Trunc(EnsureRange((Lower + Part * (Upper - Lower)) * 255, 0, 255));
      end;
      Inc(Row, 4);
    end;
  end;
end;

{ TContentShow }

function TContentShow.MeshFor(Material: Integer; Side: TShownSide; const Paint: TFacePaint;
  Net: Boolean; const Origin: TVector3): TSceneMesh;
var
  I: Integer;
begin
  for I := 0 to High(FMeshes) do
    if (FMeshes[I].Material = Material) and (FMeshes[I].Side = Side) and
      (FMeshes[I].NoCast = Paint.NoCast) and (FMeshes[I].NoReceive = Paint.NoReceive) and
      (FMeshes[I].Net = Net) then
      Exit(FMeshes[I].Mesh);
  Result := TSceneMesh.Create;
  Result.SetOrigin(Origin);
  SetLength(FMeshes, Length(FMeshes) + 1);
  FMeshes[High(FMeshes)].Material := Material;
  FMeshes[High(FMeshes)].Side := Side;
  FMeshes[High(FMeshes)].NoCast := Paint.NoCast;
  FMeshes[High(FMeshes)].NoReceive := Paint.NoReceive;
  FMeshes[High(FMeshes)].Net := Net;
  FMeshes[High(FMeshes)].Mesh := Result;
end;

constructor TContentShow.Create(Model: TSketchModel; const Content: TSketchContent;
  const Style: TSketchStyle; Base: Integer; Hover, Level: Integer);
var
  Beside: TIndexLists;
  { Where the corners of each face begin in the lists below }
  First: TIndexes;
  { Nil without round surfaces }
  Normals: TVectors;
  { The corner of the face at hand at each point }
  Corners: TIndexes;
  Center: TVector3;
  ByHand: Boolean;
  Outline: Single;
  { The lines of a curve at each point }
  Near: TIndexLists;

  procedure AddSide(const T: TIndexes; Material: Integer; Side: TShownSide; Map: TTextureMap;
    const Face: TSketchFace; Picked: Boolean);
  var
    Mesh: TSceneMesh;
    I, Point: Integer;
    P, Normal, Spot: TVector3;
    Color: TColor;
  begin
    Color := TColor(Style.FrontColor);
    Spot := Vector3(0, 0, 1);
    if Picked then
    begin
      Mesh := FPicked;
      Color := PickedColor;
    end
    else
    begin
      if not Style.ByTag and (Material > 0) and (Model.Materials[Material].Image <> nil) and
        (Map = nil) then
        Map := Model.OpenMap(Level, Face.Normal, Material);
      if (Material = 0) and (Side = ssBack) then
        Color := TColor(Style.BackColor);
      Mesh := MeshFor(Material, Side, Face.Paint, Face.Hidden, Center);
    end;
    for I := 0 to High(T) do
    begin
      { Backwards for the other side }
      if Side = ssBack then
        Point := T[High(T) - I]
      else
        Point := T[I];
      P := Content.Points[Point];
      if Normals <> nil then
        Normal := Normals[Corners[Point]]
      else
        Normal := Face.Normal;
      if Side = ssBack then
        Normal := Scale3(Normal, -1);
      if Map <> nil then
        Spot := Vector3(Map[0] * P.X + Map[1] * P.Y + Map[2] * P.Z + Map[3],
          Map[4] * P.X + Map[5] * P.Y + Map[6] * P.Z + Map[7],
          Map[8] * P.X + Map[9] * P.Y + Map[10] * P.Z + Map[11]);
      Mesh.AddCorner(P, Normal, Spot, Color);
    end;
  end;

var
  I, J, K, N, Front, Back: Integer;
  T: TIndexes;
  Box: TBox3;
  N1, N2: TVector3;
  Alike, Once, Outlined: Boolean;
  { For each point the soft edges where the surface turns }
  Turns: TIndexLists;

  function ColorOf(Edge: Integer): TColor;
  var
    Material: Integer;
  begin
    Result := TColor(Style.EdgeColor);
    if Style.EdgeColors <> ecMaterial then Exit;
    Material := Content.Edges[Edge].Paint;
    if Style.ByTag then Material := Content.Edges[Edge].Tag;
    if Material = 0 then Material := Base;
    if Style.ByTag then
      Result := TColor(Model.TagColor(Material))
    else if Material > 0 then Result := TColor(Model.Materials[Material].Color);
  end;

  { What the faces beside an edge look to, for lines that are thicker around something }
  procedure SidesOf(Edge: Integer; out N1, N2: TVector3);
  begin
    if Length(Beside[Edge]) = 2 then
    begin
      N1 := Content.Faces[Beside[Edge][0]].Normal;
      N2 := Content.Faces[Beside[Edge][1]].Normal;
      Exit;
    end;
    { A surface ends here from wherever it is seen. }
    N1 := Vector3(0.36, 0.48, 0.8);
    if Beside[Edge] <> nil then N1 := Content.Faces[Beside[Edge][0]].Normal;
    N2 := Scale3(N1, -1);
  end;

  { Whether a round surface ends at a soft edge: next to both ends of the edge, the surface goes
    on with a turn. SketchUp draws that rim, but not the border of ground that is nearly flat. }
  function IsRim(Edge: Integer): Boolean;

    function TurnsAt(Point: Integer): Boolean;
    var
      I, Face: Integer;
    begin
      Face := Beside[Edge][0];
      for I in Turns[Point] do
        if (Beside[I][0] = Face) or (Beside[I][1] = Face) then Exit(True);
      Result := False;
    end;

  var
    I: Integer;
  begin
    if Length(Beside[Edge]) <> 1 then Exit(False);
    if Turns = nil then
    begin
      SetLength(Turns, Length(Content.Points));
      for I := 0 to High(Content.Edges) do
        with Content.Edges[I] do
          if Soft and not Dead and (Length(Beside[I]) = 2) and
            (Abs(Dot3(Content.Faces[Beside[I][0]].Normal, Content.Faces[Beside[I][1]].Normal)) <
            0.999) then
          begin
            Turns[A] := Turns[A] + [I];
            Turns[B] := Turns[B] + [I];
          end;
    end;
    Result := TurnsAt(Content.Edges[Edge].A) and TurnsAt(Content.Edges[Edge].B);
  end;

  { Whether the edge is drawn together with others }
  function IsRound(Edge: Integer): Boolean;
  begin
    with Content.Edges[Edge] do
      Result := ByHand and (Curve > 0) and not (Dead or Off or Hidden or Soft or Selected) and
        (Pattern = lpSolid) and (Style.Edges or Style.Profiles);
  end;

  { Puts the edges of every curve one after the other. Edges is all that belong to it. }
  procedure AddCurve(const Edges: TIndexes);
  var
    Path, Points: TIndexes;
    Used: array of Boolean;
    I, J, K, Point, Start, Next: Integer;
    Total: Double;
    Box: TBox3;
    N1, N2: TVector3;
  begin
    SetLength(Used, Length(Edges));
    for I := 0 to High(Used) do
      Used[I] := False;
    for I := 0 to High(Edges) do
      with Content.Edges[Edges[I]] do
      begin
        Near[A] := Near[A] + [I];
        Near[B] := Near[B] + [I];
      end;
    { From the open ends first, and from the first edge of those that have none }
    for I := 0 to 2 * Length(Edges) - 1 do
    begin
      J := I mod Length(Edges);
      if Used[J] then Continue;
      Start := Content.Edges[Edges[J]].A;
      if (I < Length(Edges)) and (Length(Near[Start]) <> 1) then
      begin
        Start := Content.Edges[Edges[J]].B;
        if Length(Near[Start]) <> 1 then Continue;
      end;
      Path := nil;
      Points := [Start];
      Point := Start;
      Next := J;
      Total := 0;
      Box.Clear;
      Box.Include(Content.Points[Point]);
      while Next >= 0 do
      begin
        Used[Next] := True;
        Path := Path + [Edges[Next]];
        with Content.Edges[Edges[Next]] do
        begin
          Total := Total + Length3(Sub3(Content.Points[A], Content.Points[B]));
          Point := A + B - Point;
        end;
        Points := Points + [Point];
        Box.Include(Content.Points[Point]);
        Next := -1;
        for K := 0 to High(Near[Point]) do
          if not Used[Near[Point][K]] then Next := Near[Point][K];
      end;
      FCurves.BeginCurve(Box.Center, Total, Point = Start);
      for K := 0 to High(Path) do
      begin
        SidesOf(Path[K], N1, N2);
        FCurves.AddLine(Content.Points[Points[K]], Content.Points[Points[K + 1]], N1, N2,
          ColorOf(Path[K]), IfThen(Style.Profiles, Outline, EdgeWidth), Style.Edges);
      end;
    end;
    for I := 0 to High(Edges) do
      with Content.Edges[Edges[I]] do
      begin
        Near[A] := nil;
        Near[B] := nil;
      end;
  end;

  procedure AddCurves;
  var
    Keys: array of Int64;
    Curve: TIndexes;
    I, Edge: Integer;

    procedure Sort(First, Last: Integer);
    var
      I, J: Integer;
      Middle, Swap: Int64;
    begin
      if First >= Last then Exit;
      I := First;
      J := Last;
      Middle := Keys[(First + Last) div 2];
      repeat
        while Keys[I] < Middle do Inc(I);
        while Keys[J] > Middle do Dec(J);
        if I <= J then
        begin
          Swap := Keys[I];
          Keys[I] := Keys[J];
          Keys[J] := Swap;
          Inc(I);
          Dec(J);
        end;
      until I > J;
      Sort(First, J);
      Sort(I, Last);
    end;

  begin
    Keys := nil;
    for I := 0 to High(Content.Edges) do
      if IsRound(I) then
        Keys := Keys + [Int64(Content.Edges[I].Curve) shl 32 or I];
    if Keys = nil then Exit;
    Sort(0, High(Keys));
    SetLength(Near, Length(Content.Points));
    Curve := nil;
    for I := 0 to High(Keys) do
    begin
      Edge := Keys[I] and $7FFFFFFF;
      Curve := Curve + [Edge];
      if (I < High(Keys)) and (Keys[I + 1] shr 32 = Keys[I] shr 32) then Continue;
      AddCurve(Curve);
      Curve := nil;
    end;
  end;

begin
  inherited Create;
  Box.Clear;
  for I := 0 to High(Content.Points) do
    Box.Include(Content.Points[I]);
  Center := Vector3(0, 0, 0);
  if Box.Filled then Center := Box.Center;
  FPicked := TSceneMesh.Create;
  FPicked.SetOrigin(Center);
  FEdges := TSceneLines.Create;
  FEdges.SetOrigin(Center);
  FPickedEdges := TSceneLines.Create;
  FPickedEdges.SetOrigin(Center);
  FProfiles := TSceneProfiles.Create;
  FProfiles.SetOrigin(Center);
  FOutlines := TSceneProfiles.Create;
  FOutlines.SetOrigin(Center);
  FPickedProfiles := TSceneProfiles.Create;
  FPickedProfiles.SetOrigin(Center);
  FCurves := TSceneCurves.Create;
  FCurves.SetOrigin(Center);
  { By hand, a width is a part of the usual one, and nothing is drawn twice. }
  ByHand := Style.Strokes.Items <> nil;
  Outline := Style.ProfileWidth;
  if ByHand then Outline := HandOutline;
  Beside := FacesOfEdges(Content);
  Normals := RoundNormals(Content, Beside, First);
  Corners := nil;
  SetLength(Corners, Length(Content.Points));
  for I := 0 to High(Content.Faces) do
    with Content.Faces[I] do
    begin
      if Dead or (Hidden and not Style.HiddenEdges) or Paint.Off then Continue;
      T := CutFace(Content, I);
      if T = nil then Continue;
      if Normals <> nil then
      begin
        N := First[I];
        for J := 0 to High(Loops) do
          for K := 0 to High(Loops[J]) do
          begin
            Corners[Loops[J][K]] := N;
            Inc(N);
          end;
      end;
      if Selected or (I = Hover) then
      begin
        AddSide(T, 0, ssBoth, nil, Content.Faces[I], True);
        Continue;
      end;
      if Style.ByTag then
      begin
        Front := Paint.Tag;
        if Front = 0 then Front := Base;
        AddSide(T, Front, ssBoth, nil, Content.Faces[I], False);
        Continue;
      end;
      Front := Paint.Front;
      if Front = 0 then Front := Base;
      Back := Paint.Back;
      if Back = 0 then Back := Base;
      Alike := (Front = Back) and
        ((Front = 0) or (Model.Materials[Front].Image = nil));
      if Alike then
        AddSide(T, Front, ssBoth, nil, Content.Faces[I], False)
      else
      begin
        AddSide(T, Front, ssFront, Paint.FrontMap, Content.Faces[I], False);
        AddSide(T, Back, ssBack, Paint.BackMap, Content.Faces[I], False);
      end;
    end;
  for I := 0 to High(Content.Edges) do
    with Content.Edges[I] do
    begin
      if Dead or Off then Continue;
      if Style.HiddenEdges and (Hidden or Soft) and not Selected then
        FEdges.AddLine(Content.Points[A], Content.Points[B], ColorOf(I),
          EdgeWidth, lpDotted);
      if Hidden then Continue;
      if Soft then
      begin
        if (Length(Beside[I]) <> 2) and not IsRim(I) then Continue;
        SidesOf(I, N1, N2);
        if FrontMeetsBack(Content, Beside, I) then N2 := Scale3(N2, -1);
        if Selected then
          FPickedProfiles.AddLine(Content.Points[A], Content.Points[B], N1, N2,
            PickedEdge, 2.6)
        else
          FProfiles.AddLine(Content.Points[A], Content.Points[B], N1, N2,
            ColorOf(I), IfThen(Style.Profiles, Outline, EdgeWidth));
        Continue;
      end;
      if IsRound(I) then Continue;
      if Selected then
      begin
        FPickedEdges.AddLine(Content.Points[A], Content.Points[B], PickedEdge, 2.6);
        Continue;
      end;
      { Where more than two faces meet, none of them ends in the picture. }
      Outlined := Style.Profiles and (Length(Beside[I]) <= 2);
      Once := ByHand and Outlined and (Pattern = lpSolid);
      if not Once then
        FEdges.AddLine(Content.Points[A], Content.Points[B], ColorOf(I),
          EdgeWidth, Pattern, Curve > 0);
      if not Outlined then Continue;
      SidesOf(I, N1, N2);
      FOutlines.AddLine(Content.Points[A], Content.Points[B], N1, N2,
        ColorOf(I), Outline, Pattern, Once and Style.Edges, Curve > 0);
    end;
  if ByHand then AddCurves;
end;

destructor TContentShow.Destroy;
var
  I: Integer;
begin
  for I := 0 to High(FMeshes) do
    FMeshes[I].Mesh.Free;
  FPicked.Free;
  FEdges.Free;
  FPickedEdges.Free;
  FProfiles.Free;
  FOutlines.Free;
  FPickedProfiles.Free;
  FCurves.Free;
  inherited Destroy;
end;

{ TModelShow }

constructor TModelShow.Create(Model: TSketchModel);
begin
  inherited Create;
  FModel := Model;
  FBoxes := TSceneLines.Create;
  FCutLines := TSceneLines.Create;
  FCutFill := TSceneMesh.Create;
  FHatchLines := TSceneLines.Create;
  FStrokes := TSceneStrokes.Create;
end;

destructor TModelShow.Destroy;
var
  I, J: Integer;
begin
  FContent.Free;
  FBoxes.Free;
  FCutLines.Free;
  FCutFill.Free;
  FHatchLines.Free;
  for I := 0 to High(FHatches) do
  begin
    FHatches[I].Texture.Free;
    FHatches[I].Mesh.Free;
  end;
  FStrokes.Free;
  for I := 0 to High(FAround) do
    FAround[I].Show.Free;
  for I := 0 to High(FParts) do
    for J := 0 to High(FParts[I]) do
      FParts[I][J].Show.Free;
  for I := 0 to High(FTextures) do
    FTextures[I].Texture.Free;
  for I := 0 to High(FMarks) do
    FMarks[I].Texture.Free;
  FSky.Texture.Free;
  FSkyLight.Free;
  inherited Destroy;
end;

function TModelShow.CountsInside(Material: Integer): Boolean;
begin
  Result := not FStyle.ByTag and HasPicture(Material) or (FStyle.EdgeColors = ecMaterial);
end;

function TModelShow.Within(const Item: TSketchPlace; Material: Integer): Integer;
begin
  Result := Item.Paint;
  if FStyle.ByTag then Result := Item.Tag;
  if Result = 0 then Result := Material;
end;

function TModelShow.HasPicture(Material: Integer): Boolean;
begin
  Result := (Material > 0) and (FModel.Materials[Material].Image <> nil);
end;

{ The picture of a material as it is shown, or nil }
function TModelShow.TextureOf(Material: Integer): TSceneTexture;
var
  Bitmap: TBitmap;
  HasAlpha: Boolean;
  M: TSketchMaterial;
begin
  if not HasPicture(Material) then Exit(nil);
  if Material > High(FTextures) then
    SetLength(FTextures, FModel.NumMaterials + 1);
  M := FModel.Materials[Material];
  with FTextures[Material] do
  begin
    if (Pointer(Image) = Pointer(M.Image)) and (Recolor = M.Recolor) and
      ((Recolor = rcNone) or (Color = M.Color)) then Exit(Texture);
    FreeAndNil(Texture);
    Image := M.Image;
    Recolor := M.Recolor;
    Color := M.Color;
    { One that cannot be read leaves the color of the material. }
    try
      Bitmap := DecodeTexture(M.Image, HasAlpha);
      try
        RecolorPicture(Bitmap, M.Color, M.Recolor, M.Average);
        Texture := TSceneTexture.Create;
        Texture.SetBitmap(Bitmap, HasAlpha);
      finally
        Bitmap.Free;
      end;
    except
      on ESketchError do;
    end;
    Result := Texture;
  end;
end;

function TModelShow.ShowOf(Part, Material: Integer): TContentShow;
var
  I: Integer;
begin
  if not CountsInside(Material) then Material := 0;
  for I := 0 to High(FParts[Part]) do
    if FParts[Part][I].Material = Material then Exit(FParts[Part][I].Show);
  Result := TContentShow.Create(FModel, FModel.Parts[Part].Content, FStyle, Material);
  I := Length(FParts[Part]);
  SetLength(FParts[Part], I + 1);
  FParts[Part][I].Version := FModel.Parts[Part].Version;
  FParts[Part][I].Material := Material;
  FParts[Part][I].Show := Result;
end;

procedure TModelShow.BuildCut;
var
  Parts: TCutParts;
  Corners: TVectors;
  Hatch: TSketchHatches;
  Pieces: TCutLines;
  Color: LongWord;
  I, J: Integer;
begin
  FCutLines.Clear;
  FCutFill.Clear;
  FHatchLines.Clear;
  for I := 0 to High(FHatches) do
    FHatches[I].Mesh.Clear;
  Parts := CutAll(FModel);
  if Parts = nil then Exit;
  FCutLines.SetOrigin(Parts[0].Plane.Origin);
  FCutFill.SetOrigin(Parts[0].Plane.Origin);
  FHatchLines.SetOrigin(Parts[0].Plane.Origin);
  for I := 0 to High(Parts) do
  begin
    for J := 0 to High(Parts[I].Lines) do
      FCutLines.AddLine(Parts[I].Lines[J].A, Parts[I].Lines[J].B,
        TColor(FStyle.CutLineColor), FStyle.CutWidth);
    if not FStyle.CutFill then Continue;
    Hatch := Parts[I].Hatch;
    Color := FStyle.CutColor;
    if Hatch = nil then
      Hatch := FStyle.Hatch
    else
      Color := Hatch[0].Color;
    Corners := FillCut(Parts[I], Parts[I].Plane);
    for J := 0 to High(Corners) do
      FCutFill.AddCorner(Corners[J], Scale3(Parts[I].Plane.Normal, -1), Vector3(0, 0, 1),
        TColor(Color));
    if Hatch = nil then Continue;
    if Hatch[0].Image <> nil then BuildHatch(Hatch[0], Parts[I].Plane, Corners);
    Pieces := HatchCut(Parts[I], Hatch[0]);
    for J := 0 to High(Pieces) do
      FHatchLines.AddLine(Pieces[J].A, Pieces[J].B, TColor(FStyle.CutLineColor), HatchWidth);
  end;
  { Pictures that are not there any more }
  for I := High(FHatches) downto 0 do
    if FHatches[I].Mesh.Count = 0 then
    begin
      FHatches[I].Texture.Free;
      FHatches[I].Mesh.Free;
      Delete(FHatches, I, 1);
    end;
end;

{ Puts the picture of a hatch on triangles }
procedure TModelShow.BuildHatch(const Hatch: TSketchHatch; const Plane: TCutPlane;
  const Corners: TVectors);
var
  Index, I: Integer;
  Bitmap: TBitmap;
  HasAlpha: Boolean;
  Space: THatchPlane;
  Point: THatchPoint;
begin
  Index := 0;
  while (Index <= High(FHatches)) and (FHatches[Index].Image <> Hatch.Image) do
    Inc(Index);
  if Index > High(FHatches) then
  begin
    SetLength(FHatches, Index + 1);
    FHatches[Index].Image := Hatch.Image;
    FHatches[Index].Mesh := TSceneMesh.Create;
    { One that cannot be read leaves the color. }
    try
      Bitmap := DecodeTexture(Hatch.Image, HasAlpha);
      try
        FHatches[Index].Texture := TSceneTexture.Create;
        FHatches[Index].Texture.SetBitmap(Bitmap, HasAlpha);
      finally
        Bitmap.Free;
      end;
    except
      FreeAndNil(FHatches[Index].Texture);
    end;
  end;
  with FHatches[Index] do
  begin
    if Texture = nil then Exit;
    if Mesh.Count = 0 then Mesh.SetOrigin(Plane.Origin);
    Space := HatchPlane(Hatch, Plane.Origin, Plane.Normal);
    for I := 0 to High(Corners) do
    begin
      Point := Space.ToPattern(Corners[I]);
      Mesh.AddCorner(Corners[I], Scale3(Plane.Normal, -1), Vector3(Point.X, Point.Y, 1),
        clWhite);
    end;
  end;
end;

procedure TModelShow.Build(Hover: Integer);
const
  { Which corners of a box have a line between them: those that differ in one direction }
  Ways: array[0..2] of Integer = (1, 2, 4);
var
  I, J, K, Material: Integer;
  Box: TBox3;
  Place: TPlace3;
  Around: TSketchContent;
  Pale, Again: Boolean;
  Colors: TArray<LongWord>;
  Line: TColor;

  function Corner(Index: Integer): TVector3;
  begin
    Result := Box.Min;
    if Index and 1 <> 0 then Result.X := Box.Max.X;
    if Index and 2 <> 0 then Result.Y := Box.Max.Y;
    if Index and 4 <> 0 then Result.Z := Box.Max.Z;
    Result := PlacePoint(Place, Result);
  end;

  { What the faces without a material show inside of this many open parts }
  function OpenBase(Level: Integer): Integer;
  var
    K: Integer;
  begin
    Result := 0;
    for K := 0 to Level - 1 do
      with FModel.OpenPartAt(K) do
        Result := Within(Outer.Places[Index], Result);
    if not CountsInside(Result) then Result := 0;
  end;

begin
  Inc(FVersion);
  { These are in the triangles and lines. }
  Again := (FStyle.FrontColor <> FBuiltStyle.FrontColor) or
    (FStyle.BackColor <> FBuiltStyle.BackColor) or
    (FStyle.EdgeColor <> FBuiltStyle.EdgeColor) or (FStyle.Profiles <> FBuiltStyle.Profiles) or
    (FStyle.ProfileWidth <> FBuiltStyle.ProfileWidth) or
    (FStyle.Edges <> FBuiltStyle.Edges) or (FStyle.ByTag <> FBuiltStyle.ByTag) or
    (FStyle.HiddenEdges <> FBuiltStyle.HiddenEdges) or
    ((FStyle.EdgeColors = ecMaterial) <> (FBuiltStyle.EdgeColors = ecMaterial)) or
    ((FStyle.Strokes.Items = nil) <> (FBuiltStyle.Strokes.Items = nil));
  if FStyle.EdgeColors = ecMaterial then
  begin
    Colors := nil;
    if FStyle.ByTag then
      for I := 0 to FModel.NumTags do
        Colors := Colors + [FModel.TagColor(I)]
    else
      for I := 1 to FModel.NumMaterials do
        Colors := Colors + [FModel.Materials[I].Color];
    Again := Again or (Length(Colors) <> Length(FEdgeColors));
    if not Again then
      for I := 0 to High(Colors) do
        Again := Again or (Colors[I] <> FEdgeColors[I]);
    FEdgeColors := Colors;
  end;
  if not SameStrokes(FStyle.Strokes, FBuiltStyle.Strokes) then BuildStrokes;
  FBuiltStyle := FStyle;
  { Parts that are not the same any more are made again when they are drawn. }
  for I := 0 to High(FParts) do
  begin
    if (FParts[I] = nil) or (not Again and (I < FModel.NumParts) and
      (FParts[I][0].Version = FModel.Parts[I].Version)) then Continue;
    for J := 0 to High(FParts[I]) do
      FParts[I][J].Show.Free;
    FParts[I] := nil;
  end;
  SetLength(FParts, FModel.NumParts);
  for I := FModel.NumMaterials + 1 to High(FTextures) do
    FTextures[I].Texture.Free;
  if Length(FTextures) > FModel.NumMaterials + 1 then
    SetLength(FTextures, FModel.NumMaterials + 1);

  FreeAndNil(FContent);
  FContent := TContentShow.Create(FModel, FModel.Content, FStyle, OpenBase(FModel.NumOpen),
    Hover, FModel.NumOpen);

  for I := FModel.NumOpen to High(FAround) do
    FAround[I].Show.Free;
  SetLength(FAround, FModel.NumOpen);
  for I := 0 to High(FAround) do
  begin
    Around := FModel.OpenPartAt(I).Outer;
    if not Again and (FAround[I].Show <> nil) and (Pointer(FAround[I].Points) = Pointer(Around.Points)) and
      (Pointer(FAround[I].Faces) = Pointer(Around.Faces)) then Continue;
    FAround[I].Show.Free;
    FAround[I].Show := TContentShow.Create(FModel, Around, FStyle, OpenBase(I), -1, I);
    FAround[I].Points := Around.Points;
    FAround[I].Faces := Around.Faces;
  end;

  BuildCut;
  FBoxes.Clear;
  for I := 0 to FModel.NumPlaces - 1 + FModel.NumOpen do
  begin
    Pale := I >= FModel.NumPlaces;
    if Pale then
      with FModel.OpenPartAt(I - FModel.NumPlaces) do
      begin
        Place := Outer.Places[Index].Place;
        Box := FModel.PartBox(Outer.Places[Index].Part);
      end
    else
    begin
      if not FModel.Places[I].Selected or FModel.Places[I].Dead then Continue;
      Place := FModel.Places[I].Place;
      Box := FModel.PartBox(FModel.Places[I].Part);
    end;
    if not Pale and FModel.Places[I].Locked then
      Line := LockedEdge
    else
      Line := PickedEdge;
    if not Box.Filled then Continue;
    for J := 0 to 7 do
      for K := 0 to 2 do
        if J and Ways[K] = 0 then
          if Pale then
            FBoxes.AddLine(Corner(J), Corner(J or Ways[K]), TColor($00808080), 1, lpDashed)
          else
            FBoxes.AddLine(Corner(J), Corner(J or Ways[K]), Line, 1.6);
  end;
end;

procedure TModelShow.DrawContent(Show: TContentShow; const Place: TPlace3; Material: Integer;
  Fade: Single; Lines: Boolean);
var
  I, Used: Integer;
  Look: TSceneLook;
begin
  if (FStyle.Faces = fsWire) and not FCasting then
  begin
    { Only its lines }
    Look := NewLook;
    Look.Place := Place;
    Look.Opacity := 0.25;
    Look.Hides := False;
    FPainter.DrawMesh(Show.FPicked, Look);
    DrawEdges(Show, Place, Fade, Lines);
    Exit;
  end;
  for I := 0 to High(Show.FMeshes) do
  begin
    if FCasting and not FWalking and (FNoCast or Show.FMeshes[I].NoCast) then Continue;
    if FCasting and (FNet or Show.FMeshes[I].Net) then Continue;
    Look := NewLook;
    Look.InSun := not FTurned;
    Look.Real := FStyle.Faces = fsReal;
    Look.Receives := not (FNoReceive or Show.FMeshes[I].NoReceive);
    Look.Place := Place;
    Look.Net := FNet or Show.FMeshes[I].Net;
    Look.Fade := Fade;
    Look.HasBack := Show.FMeshes[I].Side = ssBoth;
    Used := Show.FMeshes[I].Material;
    if Used = 0 then Used := Material;
    if (FStyle.Faces = fsMono) and (not FCasting or FWalking) then Used := 0;
    if FStyle.ByTag and (FStyle.Faces <> fsMono) then
      Look.Color := TColor(FModel.TagColor(Used))
    else if Used > 0 then
    begin
      Look.Color := TColor(FModel.Materials[Used].Color);
      Look.Opacity := FModel.Materials[Used].Opacity;
      Look.Metal := FModel.Materials[Used].Metal;
      Look.Rough := FModel.Materials[Used].Rough;
      if (FStyle.Faces in [fsTextured, fsReal]) or (FCasting and not FWalking) then
        Look.Texture := TextureOf(Used);
    end
    else
    begin
      { A mesh with a material has its color in the triangles. }
      if Show.FMeshes[I].Material > 0 then
        if Show.FMeshes[I].Side = ssBack then
          Look.Color := TColor(FStyle.BackColor)
        else
          Look.Color := TColor(FStyle.FrontColor);
      if Look.HasBack then Look.BackColor := TColor(FStyle.BackColor);
    end;
    if FCasting then
    begin
      FPainter.DrawMesh(Show.FMeshes[I].Mesh, Look);
      Continue;
    end;
    if (FStyle.Faces = fsHidden) or FUnderPhoto then
    begin
      Look := NewLook;
      Look.Place := Place;
      Look.Net := FNet or Show.FMeshes[I].Net;
      Look.HasBack := Show.FMeshes[I].Side = ssBoth;
      Look.InSun := not FTurned;
      Look.Receives := not (FNoReceive or Show.FMeshes[I].NoReceive);
      Look.Color := TColor(FStyle.GroundColor);
      Look.Shaded := False;
    end;
    if FStyle.XRay then
      Look.Opacity := Look.Opacity * XRayOpacity;
    if Look.Opacity > 0.995 then
    begin
      FPainter.DrawMesh(Show.FMeshes[I].Mesh, Look);
      Continue;
    end;
    Look.Hides := False;
    if FNumWaiting = Length(FWaiting) then
      SetLength(FWaiting, FNumWaiting * 2 + 16);
    FWaiting[FNumWaiting].Mesh := Show.FMeshes[I].Mesh;
    FWaiting[FNumWaiting].Look := Look;
    FWaiting[FNumWaiting].Cuts := FPainter.Cuts;
    FWaiting[FNumWaiting].Distance :=
      FPainter.Camera.DepthOf(PlacePoint(Place, Show.FMeshes[I].Mesh.Origin));
    FWaiting[FNumWaiting].Rank := Ord(Show.FMeshes[I].Side <> ssBack);
    Inc(FNumWaiting);
  end;
  Look := NewLook;
  Look.Place := Place;
  Look.Receives := not FNoReceive;
  Look.Hides := not FStyle.XRay;
  if FStyle.XRay and not FCasting then Look.Opacity := XRayOpacity;
  if not (FCasting and not FWalking and FNoCast) then FPainter.DrawMesh(Show.FPicked, Look);
  DrawEdges(Show, Place, Fade, Lines);
end;

procedure TModelShow.DrawEdges(Show: TContentShow; const Place: TPlace3; Fade: Single;
  Lines: Boolean);
begin
  if FCasting then Exit;
  FPainter.DrawLines(Show.FPickedEdges, Place);
  FPainter.DrawProfiles(Show.FPickedProfiles, Place, Fade);
  if not Lines then Exit;
  { Those by hand and those over a photo come after all faces. }
  if FStrokes.IsEmpty and not FUnderPhoto then
  begin
    DrawLinesOf(Show, Place, Fade);
    Exit;
  end;
  if FNumEdges = Length(FEdges) then
    SetLength(FEdges, FNumEdges * 2 + 16);
  FEdges[FNumEdges].Show := Show;
  FEdges[FNumEdges].Place := Place;
  FEdges[FNumEdges].Fade := Fade;
  FEdges[FNumEdges].Net := FNet;
  FEdges[FNumEdges].Cuts := FPainter.Cuts;
  Inc(FNumEdges);
end;

{ All edges that are not selected }
procedure TModelShow.DrawLinesOf(Show: TContentShow; const Place: TPlace3; Fade: Single);
var
  Ends, Curved: TSceneEnds;
begin
  Curved := NoEnds;
  Curved.ByAxis := FStyle.EdgeColors = ecAxis;
  FPainter.EdgeAxes := FModel.Axes;
  Curved.Dotted := FNet;
  if FStyle.NearWidth > 1 then
  begin
    Curved.NearWidth := FStyle.NearWidth;
    Curved.First := FNearest;
    Curved.Last := FFarthest;
  end;
  Ends := Curved;
  Ends.Extension := FStyle.Extensions;
  Ends.Bold := FStyle.Ends;
  if not FStrokes.IsEmpty then
  begin
    Ends.Strokes := FStrokes;
    Curved := Ends;
  end;
  if FStyle.Edges then
    FPainter.DrawLines(Show.FEdges, Place, Fade, Ends);
  { Hand-drawn lines go around round surfaces in any case. }
  if FStyle.Profiles or (FStyle.Edges and (Ends.Strokes <> nil)) then
    FPainter.DrawProfiles(Show.FProfiles, Place, Fade, Curved);
  if FStyle.Edges and (Ends.Strokes = nil) then Ends.Behind := OutlinesBehind;
  FPainter.DrawProfiles(Show.FOutlines, Place, Fade, Ends);
  Ends.Behind := 0;
  FPainter.DrawCurves(Show.FCurves, Place, Fade, Ends);
end;

procedure TModelShow.DrawPlace(const Item: TSketchPlace; const Outer: TPlace3;
  Material: Integer; Fade: Single);
var
  World: TPlace3;
  Box: TBox3;
  Pixels, Radius: Double;
  Way, Eye: TRay3;
  I: Integer;
  Inner: TSketchPlaces;
  Turned, WasNoCast, WasNoReceive, WasNet, HasCut: Boolean;
  Plane: TCutPlane;
begin
  if Item.Dead or Item.Off or (Item.Hidden and not FStyle.HiddenObjects) then Exit;
  if Item.Part = FAlike then
  begin
    if FStyle.HideAlike then Exit;
    FAlike := -1;
    DrawPlace(Item, Outer, Material, 1 - FStyle.AlikeColor);
    FAlike := Item.Part;
    Exit;
  end;
  World := PlaceInside(Outer, Item.Place);
  Box := FModel.PartBox(Item.Part);
  if not Box.Filled then Exit;
  Way := FEye;
  Turned := FCasting and not FWalking and not FModel.Parts[Item.Part].OwnShadow;
  if Turned then Way := FSunEye;
  if FModel.Parts[Item.Part].Turns and RayInside(Way, Outer, Eye) then
    if Turned then
      World := PlaceInside(Outer, FModel.TurnedToSun(Item, Eye))
    else
      World := PlaceInside(Outer, FModel.TurnedPlace(Item, Eye));
  Radius := Box.Radius * Max(Length3(World.X), Max(Length3(World.Y), Length3(World.Z)));
  if FCasting and not FWalking then
  begin
    if not FPainter.CanCast(PlacePoint(World, Box.Center), Radius) then Exit;
  end
  else if not FPainter.Camera.Shows(PlacePoint(World, Box.Center), Radius, Pixels) or
    (Pixels < SmallestPart) then
    Exit;
  Turned := FTurned;
  FTurned := FTurned or FModel.Parts[Item.Part].Turns;
  WasNoCast := FNoCast;
  WasNoReceive := FNoReceive;
  WasNet := FNet;
  FNoCast := FNoCast or Item.NoCast;
  FNoReceive := FNoReceive or Item.NoReceive;
  FNet := FNet or Item.Hidden;
  Material := Within(Item, Material);
  HasCut := FModel.CutOf(FModel.Parts[Item.Part].Content, Plane);
  if HasCut then
  begin
    Plane := PlacedCut(Plane, World);
    FPainter.BeginCut(Plane.Origin, Plane.Normal);
  end;
  if (FAlike < 0) or not FStyle.HideRest then
    DrawContent(ShowOf(Item.Part, Material), World, Material, Fade, Pixels > SmallestEdges);
  Inner := FModel.Parts[Item.Part].Content.Places;
  for I := 0 to High(Inner) do
    DrawPlace(Inner[I], World, Material, Fade);
  if HasCut then FPainter.EndCut;
  FTurned := Turned;
  FNoCast := WasNoCast;
  FNoReceive := WasNoReceive;
  FNet := WasNet;
end;

procedure TModelShow.DrawWaiting;

  function IsBefore(const A, B: TWaitingMesh): Boolean;
  begin
    Result := (A.Distance > B.Distance) or ((A.Distance = B.Distance) and (A.Rank < B.Rank));
  end;

  { The farthest one first }
  procedure Sort(First, Last: Integer);
  var
    I, J: Integer;
    Middle, Swap: TWaitingMesh;
  begin
    if First >= Last then Exit;
    I := First;
    J := Last;
    Middle := FWaiting[(First + Last) div 2];
    repeat
      while IsBefore(FWaiting[I], Middle) do Inc(I);
      while IsBefore(Middle, FWaiting[J]) do Dec(J);
      if I <= J then
      begin
        Swap := FWaiting[I];
        FWaiting[I] := FWaiting[J];
        FWaiting[J] := Swap;
        Inc(I);
        Dec(J);
      end;
    until I > J;
    Sort(First, J);
    Sort(I, Last);
  end;

var
  I: Integer;
begin
  if not DrawPieces then
  begin
    Sort(0, FNumWaiting - 1);
    for I := 0 to FNumWaiting - 1 do
    begin
      FPainter.Cuts := FWaiting[I].Cuts;
      FPainter.DrawMesh(FWaiting[I].Mesh, FWaiting[I].Look);
    end;
  end;
  EndCut(FPainter);
  FNumWaiting := 0;
end;

{ Draws what is behind other faces first, so that one sees through them in the right order.
  False when there are too many to do so in every picture. }
function TModelShow.DrawPieces: Boolean;
const
  MostPieces = 60000;
  { How often another mesh can go on }
  MostTurns = 4000;
var
  Faces: array of TCorners;
  Meshes, Places, Order: TArray<Integer>;
  Parts: TMeshPieces;
  Firsts, Counts: TArray<Integer>;
  Right, Up, Ahead, Eye: TVector3;
  AlongX, AlongY, AlongZ, Origin: TVector3;
  I, J, K, N, Turns: Integer;

  { How the camera sees a direction }
  function Turned(const P: TVector3): TVector3;
  begin
    Result := Vector3(Dot3(P, Right), Dot3(P, Up), Dot3(P, Ahead));
  end;

begin
  N := 0;
  for I := 0 to FNumWaiting - 1 do
  begin
    { So many triangles need no closer look. }
    if FWaiting[I].Mesh.Count > MostPieces * 30 then Exit(False);
    Inc(N, Length(FWaiting[I].Mesh.Pieces));
    if N > MostPieces then Exit(False);
  end;
  Right := FPainter.Camera.Right;
  Up := FPainter.Camera.Up;
  Ahead := FPainter.Camera.Forward;
  Eye := FPainter.Camera.Eye;
  Faces := nil;
  Meshes := nil;
  Places := nil;
  SetLength(Faces, N);
  SetLength(Meshes, N);
  SetLength(Places, N);
  N := 0;
  for I := 0 to FNumWaiting - 1 do
    with FWaiting[I] do
    begin
      AlongX := Turned(Look.Place.X);
      AlongY := Turned(Look.Place.Y);
      AlongZ := Turned(Look.Place.Z);
      Origin := Turned(Sub3(PlacePoint(Look.Place, Mesh.Origin), Eye));
      Parts := Mesh.Pieces;
      for J := 0 to High(Parts) do
      begin
        Meshes[N] := I;
        Places[N] := J;
        SetLength(Faces[N], Length(Parts[J].Outline));
        for K := 0 to High(Faces[N]) do
          with Parts[J].Outline[K] do
            Faces[N][K] := Add3(Add3(Origin, Scale3(AlongX, X)),
              Add3(Scale3(AlongY, Y), Scale3(AlongZ, Z)));
        Inc(N);
      end;
    end;
  Order := OrderOfFaces(Faces, FPainter.Camera.Projection = pkParallel);
  Turns := 0;
  for I := 1 to N - 1 do
    Inc(Turns, Ord(Meshes[Order[I]] <> Meshes[Order[I - 1]]));
  if Turns > MostTurns then Exit(False);
  I := 0;
  while I < N do
  begin
    J := I;
    while (J < N) and (Meshes[Order[J]] = Meshes[Order[I]]) do Inc(J);
    Firsts := nil;
    Counts := nil;
    SetLength(Firsts, J - I);
    SetLength(Counts, J - I);
    with FWaiting[Meshes[Order[I]]] do
    begin
      Parts := Mesh.Pieces;
      for K := I to J - 1 do
      begin
        Firsts[K - I] := Parts[Places[Order[K]]].First;
        Counts[K - I] := Parts[Places[Order[K]]].Count;
      end;
      FPainter.Cuts := Cuts;
      FPainter.DrawMesh(Mesh, Look, Firsts, Counts);
    end;
    I := J;
  end;
  Result := True;
end;

procedure TModelShow.LookFrom(Camera: TCamera3D);
begin
  FEye.Origin := Camera.Eye;
  FEye.Direction := Camera.Forward;
  FEye.Ahead := FEye.Direction;
end;

procedure TModelShow.FindShadows(Painter: TScenePainter; const Shadows: TSketchShadows);
var
  Sun: TSceneSun;
  Box: TBox3;
  WithFigure, Moved: Boolean;
  I: Integer;

  procedure Cast;
  begin
    { What always turns to the camera turns to the sun now, except for some. }
    FPainter := Painter;
    FSunEye.Direction := Scale3(Sun.Direction, -1);
    FSunEye.Ahead := FSunEye.Direction;
    FSunEye.Origin := Add3(Box.Center, Scale3(Sun.Direction, Box.Radius * 2));
    FCasting := True;
    try
      DrawAll;
      BeginCut(Painter);
      if WithFigure then FFigure.Cast(Painter, Sun.Direction);
      EndCut(Painter);
      Painter.DrawMesh(FCutFill);
    finally
      EndCut(Painter);
      FCasting := False;
      Painter.EndShadows;
    end;
  end;

begin
  if not (Shadows.Shown or Shadows.Shades) or (FStyle.Faces = fsWire) then Exit;
  Sun.Direction := SunDirection(FStyle, Shadows);
  Sun.Light := Shadows.Light;
  Sun.Dark := Shadows.Dark;
  Sun.OnFaces := Shadows.OnFaces;
  if not Shadows.Shown then
  begin
    Painter.LightBySun(Sun);
    Exit;
  end;
  Box := FModel.Box;
  WithFigure := (FFigure <> nil) and not FModel.NoFigure;
  if WithFigure then FFigure.AddTo(Box);
  LookFrom(Painter.Camera);
  { The shadows of those that go with the camera are made again when it moves. }
  Moved := (Length3(Sub3(FEye.Origin, FShadowEye.Origin)) > 0) or
    (Length3(Sub3(FEye.Direction, FShadowEye.Direction)) > 0);
  if Moved then
    for I := 0 to FModel.NumParts - 1 do
      if FModel.Parts[I].Turns and FModel.Parts[I].OwnShadow then
      begin
        Inc(FVersion);
        FShadowEye := FEye;
        Break;
      end;
  if Painter.BeginShadows(Sun, Box, FVersion) then Cast;
  while Painter.BeginNearShadows do Cast;
end;

procedure TModelShow.BeginCut(Painter: TScenePainter);
begin
  UseCuts(Painter, 0);
end;

procedure TModelShow.UseCuts(Painter: TScenePainter; Level: Integer);
var
  Planes: TCutPlanes;
  I: Integer;
begin
  Painter.Cuts := Default(TSceneCuts);
  Planes := FModel.CutsAt(Level);
  for I := 0 to High(Planes) do
    Painter.BeginCut(Planes[I].Origin, Planes[I].Normal);
end;

procedure TModelShow.EndCut(Painter: TScenePainter);
begin
  Painter.Cuts := Default(TSceneCuts);
end;

procedure TModelShow.Draw(Painter: TScenePainter);
var
  Look: TSceneLook;
  Corners: TSceneCorners;
  Box: TBox3;
  I: Integer;
begin
  FPainter := Painter;
  if FStyle.NearWidth > 1 then
  begin
    Box := FModel.Box;
    FNearest := Painter.Camera.DepthOf(Box.Center) - Box.Radius;
    FFarthest := FNearest + Box.Radius * 2;
  end;
  FNumWaiting := 0;
  FNumEdges := 0;
  LookFrom(Painter.Camera);
  Corners.Distance := FStyle.Corners.Distance;
  Corners.Strength := FStyle.Corners.Strength * Ord(FStyle.Corners.Shown);
  if not FStyle.XRay and (FStyle.Faces <> fsWire) and Painter.BeginCorners(Corners) then
    try
      FCasting := True;
      FWalking := True;
      DrawAll;
      Painter.DrawMesh(FCutFill);
    finally
      EndCut(Painter);
      FWalking := False;
      FCasting := False;
      Painter.EndCorners;
    end;
  FUnderPhoto := False;
  if HasPhoto(Painter) then
    for I := 0 to High(FStyle.Marks) do
      if (FStyle.Marks[I].Layout = mlFrame) and not FStyle.Marks[I].Behind then
        FUnderPhoto := True;
  DrawAll;
  if FUnderPhoto then DrawPhotos(False);
  for I := 0 to FNumEdges - 1 do
    with FEdges[I] do
    begin
      Painter.Cuts := Cuts;
      FNet := Net;
      DrawLinesOf(Show, Place, Fade);
    end;
  FNet := False;
  EndCut(Painter);
  Painter.DrawLines(FBoxes);
  if FStyle.Faces <> fsWire then
  begin
    { One color, wherever the light comes from }
    Look := NewLook;
    Look.Shaded := False;
    Look.InSun := False;
    Painter.DrawMesh(FCutFill, Look);
    for I := 0 to High(FHatches) do
      if FHatches[I].Texture <> nil then
      begin
        Look.Texture := FHatches[I].Texture;
        Painter.DrawMesh(FHatches[I].Mesh, Look);
      end;
    Painter.DrawLines(FHatchLines);
  end;
  Painter.DrawLines(FCutLines);
  DrawWaiting;
end;

procedure TModelShow.BeginFog(Painter: TScenePainter);
var
  Fog: TSceneFog;
  Box: TBox3;
  Way: Double;
begin
  Painter.EndFog;
  if not FStyle.Fog.Shown then Exit;
  Fog.Color := TColor(FogColor(FStyle));
  Box := FModel.Box;
  Way := Length3(Sub3(Box.Center, Painter.Camera.Eye));
  Fog.First := FStyle.Fog.First;
  if Fog.First < 0 then Fog.First := Max(Way - Box.Radius, 0);
  Fog.Last := FStyle.Fog.Last;
  if Fog.Last < 0 then Fog.Last := Way + Box.Radius;
  Painter.BeginFog(Fog);
end;

{ Takes the pictures of the style, shorter ones first. One that cannot be read is not there. }
procedure TModelShow.BuildStrokes;
var
  Bitmaps: array of TBitmap;
  Lengths, Taken: array of Integer;
  I, J, Row, Swap, Tall, Variants: Integer;
  HasAlpha: Boolean;
begin
  FStrokes.Clear;
  Bitmaps := nil;
  Lengths := nil;
  SetLength(Bitmaps, Length(FStyle.Strokes.Items));
  Tall := 1;
  try
    for I := 0 to High(Bitmaps) do
    begin
      try
        Bitmaps[I] := DecodeTexture(FStyle.Strokes.Items[I].Image, HasAlpha);
      except
        on ESketchError do Continue;
      end;
      Tall := Max(Tall, Bitmaps[I].Height);
      J := High(Lengths);
      while (J >= 0) and (Lengths[J] <> FStyle.Strokes.Items[I].Long) do Dec(J);
      if J >= 0 then Continue;
      SetLength(Lengths, Length(Lengths) + 1);
      J := High(Lengths);
      Lengths[J] := FStyle.Strokes.Items[I].Long;
      while (J > 0) and (Lengths[J - 1] > Lengths[J]) do
      begin
        Swap := Lengths[J];
        Lengths[J] := Lengths[J - 1];
        Lengths[J - 1] := Swap;
        Dec(J);
      end;
    end;
    if Lengths = nil then Exit;
    if Length(Lengths) > TSceneStrokes.MostLengths then
      SetLength(Lengths, TSceneStrokes.MostLengths);
    Taken := nil;
    SetLength(Taken, Length(Lengths));
    for I := 0 to High(Bitmaps) do
      for Row := 0 to High(Lengths) do
        if (Bitmaps[I] <> nil) and (Lengths[Row] = FStyle.Strokes.Items[I].Long) then
          Inc(Taken[Row]);
    { Every length has as many of them as the one with the fewest. }
    Variants := Taken[0];
    for Row := 1 to High(Taken) do
      Variants := Min(Variants, Taken[Row]);
    with FStyle.Strokes do
      FStrokes.SetSize(Lengths, Variants, Width, Tall, Least, Full);
    for Row := 0 to High(Taken) do
      Taken[Row] := 0;
    for I := 0 to High(Bitmaps) do
      for Row := 0 to High(Lengths) do
        if (Bitmaps[I] <> nil) and (Lengths[Row] = FStyle.Strokes.Items[I].Long) then
        begin
          FStrokes.SetStroke(Row, Taken[Row], Bitmaps[I]);
          Inc(Taken[Row]);
        end;
  finally
    for I := 0 to High(Bitmaps) do
      Bitmaps[I].Free;
  end;
end;

{ Makes a texture of a picture when it is another one than before. One that cannot be read is
  not there. }
procedure ReadPicture(var Shown: TShownPicture; const Image: TBytes);
var
  Bitmap: TBitmap;
  HasAlpha: Boolean;
begin
  if Pointer(Shown.Image) = Pointer(Image) then Exit;
  FreeAndNil(Shown.Texture);
  Shown.Image := Image;
  if Image = nil then Exit;
  try
    Bitmap := DecodeTexture(Image, HasAlpha);
    try
      Shown.Texture := TSceneTexture.Create;
      Shown.Texture.SetBitmap(Bitmap, HasAlpha);
    finally
      Bitmap.Free;
    end;
  except
    on ESketchError do;
  end;
end;

var
  { It takes long to read them, and more than one can show the same. }
  KnownLights: array[0..1] of record
    Data: TBytes;
    Light: ILightPicture;
  end;

{ Nil when the file cannot be read }
function LightOf(const Data: TBytes): ILightPicture;
begin
  if Pointer(KnownLights[0].Data) <> Pointer(Data) then
  begin
    if Pointer(KnownLights[1].Data) = Pointer(Data) then
    begin
      Result := KnownLights[1].Light;
      KnownLights[1] := KnownLights[0];
    end
    else
    begin
      KnownLights[1] := KnownLights[0];
      try
        Result := TLightPicture.Create(Data);
      except
        on ELightError do Result := nil;
      end;
    end;
    KnownLights[0].Data := Data;
    KnownLights[0].Light := Result;
  end;
  Result := KnownLights[0].Light;
end;

procedure TModelShow.DrawSky(Painter: TScenePainter);
begin
  if not TLightPicture.CanRead(FStyle.SkyPicture) then
  begin
    FreeAndNil(FSkyLight);
    ReadPicture(FSky, FStyle.SkyPicture);
    if HasSky then Painter.DrawAround(FSky.Texture, FStyle.SkyTurn);
    Exit;
  end;
  ReadPicture(FSky, nil);
  if FSkyLight = nil then FSkyLight := TSceneLight.Create;
  FSkyLight.SetPicture(LightOf(FStyle.SkyPicture));
  if HasSky then Painter.DrawAround(FSkyLight, FStyle.SkyTurn, FStyle.SkyPower);
  if (FStyle.Faces = fsReal) and (FStyle.SkyUse <> suPicture) then
    Painter.LightAround(FSkyLight, FStyle.SkyTurn, FStyle.LightPower);
end;

{ Whether the picture all around can be seen }
function TModelShow.HasSky: Boolean;
begin
  Result := (FStyle.SkyUse <> suLight) and not FStyle.Fog.Shown and
    ((FSky.Texture <> nil) or (FSkyLight <> nil) and (FSkyLight.Picture <> nil));
end;

procedure TModelShow.DrawMarks(Painter: TScenePainter; AreBehind: Boolean);
var
  I: Integer;
  Width, Height, Left, Top: Double;
begin
  if AreBehind then DrawSky(Painter);
  for I := Length(FStyle.Marks) to High(FMarks) do
    FMarks[I].Texture.Free;
  SetLength(FMarks, Length(FStyle.Marks));
  for I := 0 to High(FMarks) do
    with FStyle.Marks[I] do
    begin
      ReadPicture(FMarks[I], Image);
      if (AreBehind and FStyle.Fog.Shown) or (Layout = mlFrame) then Continue;
      if (FMarks[I].Texture = nil) or (FMarks[I].Texture.PixelWidth = 0) or
        (Behind <> AreBehind) then Continue;
      Width := 1;
      Height := 1;
      if Layout = mlTile then
      begin
        { Tiles are as large as the picture itself, with whole pixels so that they stay
          sharp. }
        Width := FMarks[I].Texture.PixelWidth * Max(1, Round(Painter.PixelScale)) /
          Painter.Width;
        Height := FMarks[I].Texture.PixelHeight * Max(1, Round(Painter.PixelScale)) /
          Painter.Height;
      end
      else if (Layout <> mlStretch) or KeepShape then
      begin
        { How wide it would be at the full height }
        Width := FMarks[I].Texture.PixelWidth / FMarks[I].Texture.PixelHeight *
          Painter.Height / Painter.Width;
        if Width > 1 then
        begin
          Height := 1 / Width;
          Width := 1;
        end;
      end;
      if Layout <> mlStretch then
      begin
        Width := Width * Max(Scale, 0.01);
        Height := Height * Max(Scale, 0.01);
      end;
      if Layout = mlTile then
      begin
        Painter.DrawBackdrop(FMarks[I].Texture, 0, 0, 1, 1, 1 / Width, 1 / Height, Opacity);
        Continue;
      end;
      Left := (1 - Width) / 2;
      Top := (1 - Height) / 2;
      if Layout = mlPlace then
      begin
        Left := (1 - Width) * (Position mod 3) / 2;
        Top := (1 - Height) * (Position div 3) / 2;
      end;
      Painter.DrawBackdrop(FMarks[I].Texture, Left, Top, Left + Width, Top + Height, 1, 1,
        Opacity);
    end;
  if AreBehind and HasPhoto(Painter) then
  begin
    FPainter := Painter;
    DrawPhotos(True);
  end;
end;

procedure TModelShow.DrawPhotos(AreBehind: Boolean);
var
  I, Width, Height: Integer;
  Left, Top, Right, Bottom: Double;
begin
  Left := 0;
  Top := 0;
  Width := FPainter.Camera.ViewWidth;
  Height := FPainter.Camera.ViewHeight;
  Right := Width;
  Bottom := Height;
  if FPainter.Camera.Ratio > 0 then FPainter.Camera.GetFrame(Left, Top, Right, Bottom);
  for I := 0 to Min(High(FMarks), High(FStyle.Marks)) do
    if (FStyle.Marks[I].Layout = mlFrame) and (FStyle.Marks[I].Behind = AreBehind) and
      (FMarks[I].Texture <> nil) then
      FPainter.DrawBackdrop(FMarks[I].Texture, Left / Width, Top / Height, Right / Width,
        Bottom / Height, 1, 1, FStyle.Marks[I].Opacity);
end;

function TModelShow.ShadowGround: TColor;
var
  I: Integer;
begin
  Result := clNone;
  if HasSky then Result := TColor(FStyle.GroundColor);
  if not FStyle.Fog.Shown then
    for I := 0 to Min(High(FMarks), High(FStyle.Marks)) do
      if FStyle.Marks[I].Behind and (FStyle.Marks[I].Layout <> mlFrame) and
        (FMarks[I].Texture <> nil) then Result := TColor(FStyle.GroundColor);
end;

function TModelShow.HasPhoto(Painter: TScenePainter): Boolean;
var
  I, J: Integer;
  Photo: TBytes;

  function IsThere(const From: TSketchCamera): Boolean;
  var
    Way: TVector3;
    Reach: Double;
  begin
    Way := Sub3(From.Target, From.Eye);
    Reach := Length3(Way) * 1e-4;
    Result := (Length3(Sub3(Painter.Camera.Eye, From.Eye)) < Reach) and
      (Length3(Sub3(Painter.Camera.Forward, Normalize3(Way))) < 1e-4);
  end;

begin
  Photo := nil;
  for I := 0 to High(FStyle.Marks) do
    if FStyle.Marks[I].Layout = mlFrame then Photo := FStyle.Marks[I].Image;
  if Photo = nil then Exit(False);
  if FHoldsPhoto then
  begin
    FKnownPhoto := Photo;
    Exit(True);
  end;
  { Without a scene for it nobody knows where it was taken. }
  Result := Pointer(FKnownPhoto) <> Pointer(Photo);
  for I := 1 to FModel.NumScenes do
    with FModel.Scenes[I].View do
      for J := 0 to High(Style.Marks) do
        if (Style.Marks[J].Layout = mlFrame) and
          (Pointer(Style.Marks[J].Image) = Pointer(Photo)) then
        begin
          FKnownPhoto := Photo;
          if IsThere(Camera) then Exit(True);
          Result := False;
        end;
end;

procedure TModelShow.DrawLoose(Painter: TScenePainter; Show: TContentShow;
  const Places: TSketchPlaces; const Place: TPlace3);
var
  I: Integer;
begin
  FPainter := Painter;
  FNumWaiting := 0;
  DrawContent(Show, Place, 0, 0, True);
  for I := 0 to High(Places) do
    DrawPlace(Places[I], Place, 0, 0);
  DrawWaiting;
end;

procedure TModelShow.DrawAll;
var
  I, J, Material: Integer;
  Around: TSketchPlaces;
begin
  Material := 0;
  FAlike := -1;
  if FAround <> nil then
    with FModel.OpenPartAt(High(FAround)) do
      FAlike := Outer.Places[Index].Part;
  for I := 0 to High(FAround) do
  begin
    Around := FModel.OpenPartAt(I).Outer.Places;
    UseCuts(FPainter, I);
    if not FStyle.HideRest then
      DrawContent(FAround[I].Show, NoPlace3, Material, 1 - FStyle.RestColor, True);
    for J := 0 to High(Around) do
      if J <> FModel.OpenPartAt(I).Index then
        DrawPlace(Around[J], NoPlace3, Material, 1 - FStyle.RestColor);
    J := FModel.OpenPartAt(I).Index;
    Material := Within(Around[J], Material);
  end;
  FAlike := -1;
  UseCuts(FPainter, FModel.NumOpen);
  DrawContent(FContent, NoPlace3, Material, 0, True);
  for I := 0 to FModel.NumPlaces - 1 do
    DrawPlace(FModel.Places[I], NoPlace3, Material, 0);
  EndCut(FPainter);
end;

end.
