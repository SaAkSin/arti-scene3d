{ A picture of the model that is made of lines, without those that are behind faces. It can
  be written into a file for CAD programs or printed as large as one wants. }
unit Scene3D.Sketch.Plot;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Math, Scene3D.Geometry, Scene3D.Sketch.Model, Scene3D.Sketch.Mesh,
  Scene3D.Sketch.Look, Scene3D.Sketch.Notes, Scene3D.Sketch.Section, Scene3D.Sketch.Cut,
  Scene3D.Sketch.NoteShow, Scene3D.Sketch.Hatch;

type
  { Edges inside of what is seen, those where it ends, what a section plane cuts through, the
    hatches there, and dimensions }
  TPlotKind = (pkEdge, pkOutline, pkCut, pkHatch, pkNote);

  TPlotLine = record
    X1, Y1, X2, Y2: Double;
    Kind: TPlotKind;
    { It is still in one piece; see BreakLines. }
    Pattern: TLinePattern;
  end;

  TPlotText = record
    { The lower left corner, and the height of a capital letter }
    X, Y, Height: Double;
    { How long it is }
    Width: Double;
    { Where it goes, in degrees counterclockwise. 0 is to the right. }
    Turn: Double;
    Text: string;
  end;

  TPlotPoint = record
    X, Y: Double;
  end;

  { Y goes up. Lengths are millimeters of the model. In a picture with perspective they are so
    at the target of the camera. }
  TPlot = record
    Lines: array of TPlotLine;
    Texts: array of TPlotText;
    { What is solid in a section that is seen from the front: three for each triangle }
    Fill: array of TPlotPoint;
    { One for each triangle }
    FillColors: array of LongWord;
    Left, Bottom, Right, Top: Double;
    { Everything is as long as it is, so that the plot has a scale. }
    IsTrue: Boolean;
  end;

{ NoteSize is how high the numbers of dimensions are, in millimeters of the model, or zero for
  the size that they have in the view. A picture with perspective ends where the view ends, and
  one without shows the whole model. Raises ESketchError when there is nothing to see. }
function PlotModel(Model: TSketchModel; Camera: TCamera3D; NoteSize: Double = 0): TPlot;
{ Only what the section planes cut through, its hatches and what is solid. The picture is as the
  section plane is seen from the front, or with AsSeen as the camera shows it. Where several
  planes cut and it is from the front, only what lies in the plane of the model counts, or in
  the first one when that has none. Raises ESketchError when nothing is cut. }
function PlotSection(Model: TSketchModel; Camera: TCamera3D; AsSeen: Boolean = False): TPlot;
{ Cuts lines with a pattern into their dashes. Unit_ is how many millimeters of the model stand
  for a pixel in the pattern. }
procedure BreakLines(var Plot: TPlot; Unit_: Double);

const
  { What is solid but has no hatch }
  PlainFill = $737373;

implementation

type
  { A corner in the picture. Depth gets larger with the distance, and it changes evenly along
    a line and over a face. }
  TSpot = record
    X, Y, Depth: Double;
  end;

  TPlotFace = record
    { Of its plane: the depth at X, Y is SlopeX * X + SlopeY * Y + Base. }
    SlopeX, SlopeY, Base: Double;
    { The three sides: inside A * X + B * Y + C is more than zero. The length of A, B is 1. }
    A, B, C: array[0..2] of Double;
    { The number of the face that the triangle is a part of }
    Owner: Integer;
  end;

  TPlotEdge = record
    P, Q: TSpot;
    Kind: TPlotKind;
    Pattern: TLinePattern;
    Owners: array[0..1] of Integer;
  end;

  TPiece = record
    Start, Stop: Double;
  end;

  TPlotter = class
  private
    FModel: TSketchModel;
    FCamera: TCamera3D;
    FPlot: TPlot;
    FNumLines: Integer;
    FRight, FUp: TVector3;
    { With perspective the size of the picture at the distance 1 }
    FPerspective: Boolean;
    { The sides of the view at distance 1 }
    FLeft, FRightmost, FBottom, FTop, FNear: Double;
    FHidesLines: Boolean;
    { Those that cut what is added now }
    FCuts: TCutPlanes;
    FFaces: array of TPlotFace;
    FNumFaces, FNumOwners: Integer;
    FEdges: array of TPlotEdge;
    FNumEdges: Integer;
    { The faces in each square of a grid over the picture }
    FGridLeft, FGridBottom, FGridStep: Double;
    FGridWidth, FGridHeight: Integer;
    FHeads, FEntryNext, FEntryFace, FSeen: TIndexes;
    FStamp: Integer;
    { The parts of a line that are behind something }
    FPieces: array of TPiece;
    FNumPieces: Integer;
    FKnown: TRowFinder;
    { There is nothing but the section. }
    FOnlyCut: Boolean;
    { Nor any other plane than this one }
    FInPlane: Boolean;
    FPlane: TCutPlane;
    procedure SetUp(Model: TSketchModel; Camera: TCamera3D);
    procedure DrawAll;
    function IsInFront(const Part: TCutPart): Boolean;
    procedure AddFill(const Part: TCutPart; Color: LongWord);
    function SpotOf(const P: TVector3): TSpot;
    function LooksAt(const P, Normal: TVector3): Double;
    procedure AddTriangle(const A, B, C: TVector3; Owner: Integer);
    procedure AddEdge(P, Q: TVector3; Kind: TPlotKind; Owner1, Owner2: Integer;
      Pattern: TLinePattern = lpSolid);
    procedure AddContent(const Content: TSketchContent; const World: TPlace3);
    procedure AddCut;
    procedure AddNotes(NoteSize: Double);
    procedure MakeGrid;
    procedure HidePart(const Edge: TPlotEdge; const Face: TPlotFace);
    procedure FindPieces(const Edge: TPlotEdge);
    procedure DrawEdge(const Edge: TPlotEdge);
    procedure PutLine(const Edge: TPlotEdge; Start, Stop: Double);
    function IsSeen(const P: TVector3): Boolean;
    procedure Finish;
  end;

const
  { How much closer a face must be to hide a line, as a part of the distance and, without
    perspective, in millimeters }
  DepthPart = 2e-6;
  DepthRoom = 0.02;
  { A face that turns less out of the view than this is seen from its edge. }
  EvenPart = 1e-7;

function TPlotter.SpotOf(const P: TVector3): TSpot;
var
  Way: TVector3;
begin
  Way := Sub3(P, FCamera.Eye);
  Result.X := Dot3(Way, FRight);
  Result.Y := Dot3(Way, FUp);
  Result.Depth := Dot3(Way, FCamera.Forward);
  if not FPerspective then Exit;
  Result.X := Result.X * FCamera.Distance / Result.Depth;
  Result.Y := Result.Y * FCamera.Distance / Result.Depth;
  { One divided by the distance is even in the picture. }
  Result.Depth := -FCamera.Distance / Result.Depth;
end;

{ More than zero when the front of a face is seen }
function TPlotter.LooksAt(const P, Normal: TVector3): Double;
begin
  if FPerspective then
    Result := Dot3(Sub3(FCamera.Eye, P), Normal)
  else
    Result := -Dot3(FCamera.Forward, Normal);
end;

function PlaneAt(const Origin, Normal: TVector3): TCutPlane;
begin
  Result.Origin := Origin;
  Result.Normal := Normal;
end;

procedure TPlotter.AddTriangle(const A, B, C: TVector3; Owner: Integer);
var
  Points: TVectors;
  Spots: array of TSpot;
  I, J: Integer;
  Size, Long, X, Y: Double;
  P: array[0..2] of TSpot;
  Face: TPlotFace;
begin
  Points := TVectors.Create(A, B, C);
  for I := 0 to High(FCuts) do
    Points := CutOutline(Points, FCuts[I]);
  if FPerspective and (Points <> nil) then
    Points := CutOutline(Points, PlaneAt(Add3(FCamera.Eye, Scale3(FCamera.Forward, FNear)),
      FCamera.Forward));
  if Length(Points) < 3 then Exit;
  SetLength(Spots, Length(Points));
  for I := 0 to High(Points) do
    Spots[I] := SpotOf(Points[I]);
  for I := 1 to High(Points) - 1 do
  begin
    P[0] := Spots[0];
    P[1] := Spots[I];
    P[2] := Spots[I + 1];
    Size := (P[1].X - P[0].X) * (P[2].Y - P[0].Y) - (P[1].Y - P[0].Y) * (P[2].X - P[0].X);
    if Size < 0 then
    begin
      P[1] := Spots[I + 1];
      P[2] := Spots[I];
      Size := -Size;
    end;
    { One that is only a line in the picture hides nothing. }
    Long := 0;
    for J := 0 to 2 do
      Long := Max(Long, Sqr(P[(J + 1) mod 3].X - P[J].X) + Sqr(P[(J + 1) mod 3].Y - P[J].Y));
    if (Size < 1e-9) or (Size < Long * 1e-7) then Continue;
    Face.Owner := Owner;
    Face.SlopeX := ((P[1].Depth - P[0].Depth) * (P[2].Y - P[0].Y) -
      (P[2].Depth - P[0].Depth) * (P[1].Y - P[0].Y)) / Size;
    Face.SlopeY := ((P[2].Depth - P[0].Depth) * (P[1].X - P[0].X) -
      (P[1].Depth - P[0].Depth) * (P[2].X - P[0].X)) / Size;
    Face.Base := P[0].Depth - Face.SlopeX * P[0].X - Face.SlopeY * P[0].Y;
    for J := 0 to 2 do
    begin
      X := P[(J + 1) mod 3].X - P[J].X;
      Y := P[(J + 1) mod 3].Y - P[J].Y;
      Long := Sqrt(Sqr(X) + Sqr(Y));
      Face.A[J] := -Y / Long;
      Face.B[J] := X / Long;
      Face.C[J] := -(Face.A[J] * P[J].X + Face.B[J] * P[J].Y);
    end;
    if FNumFaces = Length(FFaces) then
      SetLength(FFaces, FNumFaces * 2 + 256);
    FFaces[FNumFaces] := Face;
    Inc(FNumFaces);
  end;
end;

procedure TPlotter.AddEdge(P, Q: TVector3; Kind: TPlotKind; Owner1, Owner2: Integer;
  Pattern: TLinePattern);

  function Cut(const Origin, Normal: TVector3): Boolean;
  begin
    Result := CutLine([PlaneAt(Origin, Normal)], P, Q);
  end;

var
  Edge: TPlotEdge;
begin
  { The lines of the cut are in the plane itself. }
  if (Kind in [pkEdge, pkOutline]) and not CutLine(FCuts, P, Q) then Exit;
  if FPerspective then
  begin
    if not Cut(Add3(FCamera.Eye, Scale3(FCamera.Forward, FNear)), FCamera.Forward) then Exit;
    if not Cut(FCamera.Eye, Sub3(FRight, Scale3(FCamera.Forward, FLeft))) or
      not Cut(FCamera.Eye, Sub3(Scale3(FCamera.Forward, FRightmost), FRight)) or
      not Cut(FCamera.Eye, Sub3(FUp, Scale3(FCamera.Forward, FBottom))) or
      not Cut(FCamera.Eye, Sub3(Scale3(FCamera.Forward, FTop), FUp)) then Exit;
  end;
  Edge.P := SpotOf(P);
  Edge.Q := SpotOf(Q);
  Edge.Kind := Kind;
  Edge.Pattern := Pattern;
  Edge.Owners[0] := Owner1;
  Edge.Owners[1] := Owner2;
  if Sqr(Edge.P.X - Edge.Q.X) + Sqr(Edge.P.Y - Edge.Q.Y) < 1e-8 then Exit;
  if FNumEdges = Length(FEdges) then
    SetLength(FEdges, FNumEdges * 2 + 256);
  FEdges[FNumEdges] := Edge;
  Inc(FNumEdges);
end;

procedure TPlotter.AddContent(const Content: TSketchContent; const World: TPlace3);
var
  Points, Normals: TVectors;
  Beside: TIndexLists;
  { What each face is seen from: 1 the front, -1 the back, 0 is not there }
  Sides: TIndexes;
  T: TIndexes;
  I, J, First, Owner1, Owner2: Integer;
  Kind: TPlotKind;
  Ray, Inside: TRay3;
  Outer: TPlace3;
  Plane: TCutPlane;
  WereCuts: TCutPlanes;
begin
  SetLength(Points, Length(Content.Points));
  for I := 0 to High(Points) do
    Points[I] := PlacePoint(World, Content.Points[I]);
  SetLength(Normals, Length(Content.Faces));
  SetLength(Sides, Length(Content.Faces));
  First := FNumOwners;
  Inc(FNumOwners, Length(Content.Faces));
  for I := 0 to High(Content.Faces) do
    with Content.Faces[I] do
    begin
      if Dead or Hidden or Paint.Off then Continue;
      Normals[I] := PlaceNormal(World, Normal);
      { Zero for a face that is seen from its edge, like the sides of a box from the front }
      Sides[I] := CompareValue(LooksAt(Points[Loops[0][0]], Normals[I]), 0, EvenPart *
        IfThen(FPerspective, FCamera.Distance, 1));
      if not FHidesLines then Continue;
      T := CutFace(Content, I);
      for J := 0 to Length(T) div 3 - 1 do
        AddTriangle(Points[T[J * 3]], Points[T[J * 3 + 1]], Points[T[J * 3 + 2]], First + I);
    end;
  Beside := FacesOfEdges(Content);
  for I := 0 to High(Content.Edges) do
    with Content.Edges[I] do
    begin
      if Dead or Off then Continue;
      Owner1 := -1;
      Owner2 := -1;
      Kind := pkEdge;
      if Length(Beside[I]) > 0 then Owner1 := First + Beside[I][0];
      if Length(Beside[I]) > 1 then Owner2 := First + Beside[I][1];
      { A surface ends where its sides are not both seen from the front or from behind. }
      if (Length(Beside[I]) = 1) or (Length(Beside[I]) = 2) and
        (Sides[Beside[I][0]] <> Sides[Beside[I][1]]) then Kind := pkOutline;
      if Hidden or Soft and ((Length(Beside[I]) <> 2) or (Kind = pkEdge)) then
      begin
        if FModel.Style.HiddenEdges then
          AddEdge(Points[A], Points[B], pkEdge, Owner1, Owner2, lpDotted);
        Continue;
      end;
      AddEdge(Points[A], Points[B], Kind, Owner1, Owner2, Pattern);
    end;
  Ray.Origin := FCamera.Eye;
  Ray.Direction := FCamera.Forward;
  Ray.Ahead := FCamera.Forward;
  for I := 0 to High(Content.Places) do
    with Content.Places[I] do
    begin
      if Dead or Hidden or Off then Continue;
      Outer := PlaceInside(World, Place);
      if FModel.Parts[Part].Turns and RayInside(Ray, World, Inside) then
        Outer := PlaceInside(World, FModel.TurnedPlace(Content.Places[I], Inside));
      WereCuts := FCuts;
      if FModel.CutOf(FModel.Parts[Part].Content, Plane) then
        FCuts := FCuts + [PlacedCut(Plane, Outer)];
      AddContent(FModel.Parts[Part].Content, Outer);
      FCuts := WereCuts;
    end;
end;

{ Whether nothing can be before what is cut. From the side other things could be, and also when
  it is only that of a part. }
function TPlotter.IsInFront(const Part: TCutPart): Boolean;
var
  Plane: TCutPlane;
begin
  Result := FOnlyCut or not FPerspective and FModel.FindCut(Plane) and
    SameValue(CutSide(Plane, Part.Plane.Origin), 0) and
    (Dot3(Plane.Normal, Part.Plane.Normal) > 0.999999) and
    (Dot3(Plane.Normal, FCamera.Forward) > 0.9999);
end;

procedure TPlotter.AddFill(const Part: TCutPart; Color: LongWord);
var
  Corners: TVectors;
  I, J, N: Integer;
  S: TSpot;
begin
  Corners := FillCut(Part, Part.Plane);
  N := Length(FPlot.FillColors);
  SetLength(FPlot.Fill, (N + Length(Corners) div 3) * 3);
  SetLength(FPlot.FillColors, N + Length(Corners) div 3);
  for I := 0 to Length(Corners) div 3 - 1 do
  begin
    { Behind the eye there is no picture. }
    if FPerspective and (Min(FCamera.DepthOf(Corners[I * 3]), Min(FCamera.DepthOf(
      Corners[I * 3 + 1]), FCamera.DepthOf(Corners[I * 3 + 2]))) < FNear) then Continue;
    for J := 0 to 2 do
    begin
      S := SpotOf(Corners[I * 3 + J]);
      FPlot.Fill[N * 3 + J].X := S.X;
      FPlot.Fill[N * 3 + J].Y := S.Y;
    end;
    FPlot.FillColors[N] := Color;
    Inc(N);
  end;
  SetLength(FPlot.Fill, N * 3);
  SetLength(FPlot.FillColors, N);
end;

procedure TPlotter.AddCut;
var
  Parts: TCutParts;
  Pieces: TCutLines;
  Hatch: TSketchHatches;
  Color: LongWord;
  I, J: Integer;
begin
  Parts := CutAll(FModel);
  for I := 0 to High(Parts) do
  begin
    if FInPlane and ((Abs(CutSide(FPlane, Parts[I].Plane.Origin)) > SamePoint) or
      (Dot3(FPlane.Normal, Parts[I].Plane.Normal) < 0.999999)) then Continue;
    for J := 0 to High(Parts[I].Lines) do
      AddEdge(Parts[I].Lines[J].A, Parts[I].Lines[J].B, pkCut, -1, -1);
    if not FModel.Style.CutFill then Continue;
    Color := PlainFill;
    Hatch := Parts[I].Hatch;
    if Hatch <> nil then
      Color := Hatch[0].Color
    else
    begin
      Hatch := FModel.Style.Hatch;
      if Hatch <> nil then Color := FModel.Style.CutColor;
    end;
    if IsInFront(Parts[I]) then AddFill(Parts[I], Color);
    if Hatch = nil then Continue;
    Pieces := HatchCut(Parts[I], Hatch[0]);
    for J := 0 to High(Pieces) do
      AddEdge(Pieces[J].A, Pieces[J].B, pkHatch, -1, -1);
  end;
end;

procedure TPlotter.AddNotes(NoteSize: Double);
var
  Notes: TShownNotes;
  Show: TNoteShow;
  Look: TSizeLook;
  Camera: TCamera3D;
  I, J, N: Integer;
  P, Q, R: TSpot;
  Along: Double;
begin
  Notes := FModel.ShownNotes;
  if Notes.Sizes = nil then Exit;
  Show := TNoteShow.Create;
  Camera := TCamera3D.Create;
  try
    Camera.Assign(FCamera);
    Camera.SetViewSize(FCamera.ViewWidth, FCamera.ViewHeight);
    { The camera goes away until a letter is as large as it should be. Without perspective
      nothing else changes. }
    if not FPerspective and (NoteSize > 0) then
      Camera.Distance := Camera.Distance * NoteSize / (NoteCapHeight *
        Camera.UnitsPerPixel(Camera.Target));
    for I := 0 to High(Notes.Sizes) do
    begin
      { One that goes away from the camera would lie on what it measures. }
      if not FPerspective and (Notes.Sizes[I].Kind = zkLength) and
        (Length3(Cross3(FCamera.Forward, Normalize3(Notes.Sizes[I].Way))) < 0.05) then
        Continue;
      if Notes.Sizes[I].Fixed then
        Look := Show.LayOut(FCamera, Notes.Sizes[I], Notes.Units)
      else
        Look := Show.LayOut(Camera, Notes.Sizes[I], Notes.Units);
      for J := 0 to High(Look.Lines) do
        AddEdge(Look.Lines[J].A, Look.Lines[J].B, pkNote, -1, -1);
      { A plot only has lines, so an arrow gets one more through its middle. }
      for J := 0 to High(Look.Arrows) do
      begin
        for N := 0 to 2 do
          AddEdge(Look.Arrows[J][N], Look.Arrows[J][(N + 1) mod 3], pkNote, -1, -1);
        AddEdge(Look.Arrows[J][0], Scale3(Add3(Look.Arrows[J][1], Look.Arrows[J][2]), 0.5),
          pkNote, -1, -1);
      end;
      if (Look.Texts = nil) or
        not (Notes.Sizes[I].Fixed or IsSeen(Look.Texts[0].Place)) then Continue;
      for J := 0 to High(Look.Texts) do
      begin
        P := SpotOf(Look.Texts[J].Place);
        Q := SpotOf(Add3(Look.Texts[J].Place, Look.Up));
        if FPerspective and ((P.X < FLeft * FCamera.Distance) or
          (P.X > FRightmost * FCamera.Distance) or (P.Y < FBottom * FCamera.Distance) or
          (P.Y > FTop * FCamera.Distance)) then Continue;
        N := Length(FPlot.Texts);
        SetLength(FPlot.Texts, N + 1);
        FPlot.Texts[N].X := P.X;
        FPlot.Texts[N].Y := P.Y;
        { One that lies in space is drawn as if it was only turned. }
        R := SpotOf(Add3(Look.Texts[J].Place, Look.Across));
        Along := Hypot(R.X - P.X, R.Y - P.Y);
        if Along < 1e-9 then Along := 1;
        FPlot.Texts[N].Height := Abs((R.X - P.X) * (Q.Y - P.Y) -
          (R.Y - P.Y) * (Q.X - P.X)) / Along;
        FPlot.Texts[N].Width := Show.TextWidth(Look.Texts[J].Text) * Along;
        if Notes.Sizes[I].Along then
          FPlot.Texts[N].Turn := RadToDeg(ArcTan2(R.Y - P.Y, R.X - P.X));
        FPlot.Texts[N].Text := Look.Texts[J].Text;
      end;
    end;
  finally
    Camera.Free;
    Show.Free;
  end;
end;

{ Finding what is in front }

procedure TPlotter.MakeGrid;
var
  I, J, X, Y, X1, Y1, X2, Y2, N: Integer;
  Boxes: array of array[0..3] of Double;
  Left, Bottom, Right, Top, PX, PY, Size: Double;
begin
  FGridWidth := 0;
  FGridHeight := 0;
  if FNumFaces = 0 then Exit;
  SetLength(Boxes, FNumFaces);
  Left := MaxDouble;
  Bottom := MaxDouble;
  Right := -MaxDouble;
  Top := -MaxDouble;
  for I := 0 to FNumFaces - 1 do
    with FFaces[I] do
    begin
      Boxes[I][0] := MaxDouble;
      Boxes[I][1] := MaxDouble;
      Boxes[I][2] := -MaxDouble;
      Boxes[I][3] := -MaxDouble;
      for J := 0 to 2 do
      begin
        { Where two sides meet }
        N := (J + 1) mod 3;
        Size := A[J] * B[N] - A[N] * B[J];
        PX := (B[J] * C[N] - B[N] * C[J]) / Size;
        PY := (C[J] * A[N] - C[N] * A[J]) / Size;
        Boxes[I][0] := Min(Boxes[I][0], PX);
        Boxes[I][1] := Min(Boxes[I][1], PY);
        Boxes[I][2] := Max(Boxes[I][2], PX);
        Boxes[I][3] := Max(Boxes[I][3], PY);
      end;
      Left := Min(Left, Boxes[I][0]);
      Bottom := Min(Bottom, Boxes[I][1]);
      Right := Max(Right, Boxes[I][2]);
      Top := Max(Top, Boxes[I][3]);
    end;
  { Faces far outside of the view do not make the squares larger. }
  if FPerspective then
  begin
    Left := Max(Left, FLeft * FCamera.Distance);
    Right := Max(Min(Right, FRightmost * FCamera.Distance), Left);
    Bottom := Max(Bottom, FBottom * FCamera.Distance);
    Top := Max(Min(Top, FTop * FCamera.Distance), Bottom);
  end;
  N := EnsureRange(Round(Sqrt(FNumFaces)), 4, 512);
  FGridStep := Max(Max(Right - Left, Top - Bottom) / N, 1e-6);
  FGridLeft := Left - FGridStep / 2;
  FGridBottom := Bottom - FGridStep / 2;
  FGridWidth := Floor((Right - FGridLeft) / FGridStep) + 1;
  FGridHeight := Floor((Top - FGridBottom) / FGridStep) + 1;
  SetLength(FHeads, FGridWidth * FGridHeight);
  for I := 0 to High(FHeads) do
    FHeads[I] := -1;
  SetLength(FSeen, FNumFaces);
  N := 0;
  for I := 0 to FNumFaces - 1 do
  begin
    if (Boxes[I][2] < Left) or (Boxes[I][0] > Right) or (Boxes[I][3] < Bottom) or
      (Boxes[I][1] > Top) then Continue;
    X1 := Floor((Max(Boxes[I][0], Left) - FGridLeft) / FGridStep - 1e-6);
    X2 := Floor((Min(Boxes[I][2], Right) - FGridLeft) / FGridStep + 1e-6);
    Y1 := Floor((Max(Boxes[I][1], Bottom) - FGridBottom) / FGridStep - 1e-6);
    Y2 := Floor((Min(Boxes[I][3], Top) - FGridBottom) / FGridStep + 1e-6);
    for Y := Max(Y1, 0) to Min(Y2, FGridHeight - 1) do
      for X := Max(X1, 0) to Min(X2, FGridWidth - 1) do
      begin
        { Not those where all of the square is outside of one side }
        PX := FGridLeft + (X + 0.5) * FGridStep;
        PY := FGridBottom + (Y + 0.5) * FGridStep;
        with FFaces[I] do
        begin
          J := 0;
          while (J < 3) and (A[J] * PX + B[J] * PY + C[J] > -FGridStep * 0.75) do
            Inc(J);
        end;
        if J < 3 then Continue;
        if N = Length(FEntryFace) then
        begin
          SetLength(FEntryFace, N * 2 + 1024);
          SetLength(FEntryNext, Length(FEntryFace));
        end;
        FEntryFace[N] := I;
        FEntryNext[N] := FHeads[Y * FGridWidth + X];
        FHeads[Y * FGridWidth + X] := N;
        Inc(N);
      end;
  end;
end;

{ Notes which part of a line is behind a face }
procedure TPlotter.HidePart(const Edge: TPlotEdge; const Face: TPlotFace);
var
  Start, Stop: Double;

  { Leaves where a value that changes evenly is more than zero }
  function Limit(AtStart, AtStop: Double): Boolean;
  begin
    Result := (AtStart > 0) or (AtStop > 0);
    if not Result or (AtStart > 0) and (AtStop > 0) then Exit;
    if AtStart > 0 then
      Stop := Min(Stop, AtStart / (AtStart - AtStop))
    else
      Start := Max(Start, AtStart / (AtStart - AtStop));
    Result := Start < Stop;
  end;

const
  { Faces that share a side leave no gap there. }
  Rim = 1e-6;
var
  I: Integer;
  P, Q: Double;
begin
  if (Face.Owner = Edge.Owners[0]) or (Face.Owner = Edge.Owners[1]) then Exit;
  Start := 0;
  Stop := 1;
  P := Edge.P.Depth;
  Q := Edge.Q.Depth;
  if FPerspective then
  begin
    P := P * (1 + DepthPart);
    Q := Q * (1 + DepthPart);
  end
  else
  begin
    P := P - DepthRoom;
    Q := Q - DepthRoom;
  end;
  { Lines of the cut lie on what they belong to, and so do dimensions on a wall. }
  if not Limit(P - (Face.SlopeX * Edge.P.X + Face.SlopeY * Edge.P.Y + Face.Base),
    Q - (Face.SlopeX * Edge.Q.X + Face.SlopeY * Edge.Q.Y + Face.Base)) then Exit;
  for I := 0 to 2 do
    if not Limit(Face.A[I] * Edge.P.X + Face.B[I] * Edge.P.Y + Face.C[I] + Rim,
      Face.A[I] * Edge.Q.X + Face.B[I] * Edge.Q.Y + Face.C[I] + Rim) then Exit;
  if FNumPieces = Length(FPieces) then
    SetLength(FPieces, FNumPieces * 2 + 32);
  FPieces[FNumPieces].Start := Start;
  FPieces[FNumPieces].Stop := Stop;
  Inc(FNumPieces);
end;

procedure TPlotter.PutLine(const Edge: TPlotEdge; Start, Stop: Double);
var
  Line, Swap: TPlotLine;
  IsNew: Boolean;
begin
  Line.X1 := Edge.P.X + (Edge.Q.X - Edge.P.X) * Start;
  Line.Y1 := Edge.P.Y + (Edge.Q.Y - Edge.P.Y) * Start;
  Line.X2 := Edge.P.X + (Edge.Q.X - Edge.P.X) * Stop;
  Line.Y2 := Edge.P.Y + (Edge.Q.Y - Edge.P.Y) * Stop;
  if (Line.X1 > Line.X2) or (Line.X1 = Line.X2) and (Line.Y1 > Line.Y2) then
  begin
    Swap := Line;
    Line.X1 := Swap.X2;
    Line.Y1 := Swap.Y2;
    Line.X2 := Swap.X1;
    Line.Y2 := Swap.Y1;
  end;
  Line.Kind := Edge.Kind;
  Line.Pattern := Edge.Pattern;
  if Sqr(Line.X2 - Line.X1) + Sqr(Line.Y2 - Line.Y1) < 1e-4 then Exit;
  { Things behind each other can have the same line. }
  FKnown.Add([RoundTo(Line.X1, -2), RoundTo(Line.Y1, -2), RoundTo(Line.X2, -2),
    RoundTo(Line.Y2, -2)], IsNew);
  if not IsNew then Exit;
  if FNumLines = Length(FPlot.Lines) then
    SetLength(FPlot.Lines, FNumLines * 2 + 256);
  FPlot.Lines[FNumLines] := Line;
  Inc(FNumLines);
end;

procedure TPlotter.FindPieces(const Edge: TPlotEdge);

  procedure LookIn(X, Y: Integer);
  var
    Entry, Face: Integer;
  begin
    if (X < 0) or (Y < 0) or (X >= FGridWidth) or (Y >= FGridHeight) then Exit;
    Entry := FHeads[Y * FGridWidth + X];
    while Entry >= 0 do
    begin
      Face := FEntryFace[Entry];
      if FSeen[Face] <> FStamp then
      begin
        FSeen[Face] := FStamp;
        HidePart(Edge, FFaces[Face]);
      end;
      Entry := FEntryNext[Entry];
    end;
  end;

  { All squares that the line goes through, column by column or row by row }
  procedure Walk;
  var
    A1, B1, A2, B2, Swap, From, Goal: Double;
    I, J, First, Last: Integer;
    IsSteep: Boolean;
  begin
    A1 := (Edge.P.X - FGridLeft) / FGridStep;
    B1 := (Edge.P.Y - FGridBottom) / FGridStep;
    A2 := (Edge.Q.X - FGridLeft) / FGridStep;
    B2 := (Edge.Q.Y - FGridBottom) / FGridStep;
    IsSteep := Abs(B2 - B1) > Abs(A2 - A1);
    if IsSteep then
    begin
      Swap := A1;
      A1 := B1;
      B1 := Swap;
      Swap := A2;
      A2 := B2;
      B2 := Swap;
    end;
    if A1 > A2 then
    begin
      Swap := A1;
      A1 := A2;
      A2 := Swap;
      Swap := B1;
      B1 := B2;
      B2 := Swap;
    end;
    First := Floor(EnsureRange(A1 - 1e-6, -1, 10000));
    Last := Floor(EnsureRange(A2 + 1e-6, -1, 10000));
    for I := First to Last do
    begin
      From := B1 + (B2 - B1) * EnsureRange((I - A1) / Max(A2 - A1, 1e-12), 0, 1);
      Goal := B1 + (B2 - B1) * EnsureRange((I + 1 - A1) / Max(A2 - A1, 1e-12), 0, 1);
      for J := Floor(EnsureRange(Min(From, Goal) - 1e-6, -1, 10000)) to
        Floor(EnsureRange(Max(From, Goal) + 1e-6, -1, 10000)) do
        if IsSteep then
          LookIn(J, I)
        else
          LookIn(I, J);
    end;
  end;

begin
  FNumPieces := 0;
  Inc(FStamp);
  if FGridWidth > 0 then Walk;
end;

procedure TPlotter.DrawEdge(const Edge: TPlotEdge);
var
  I, J: Integer;
  Swap: TPiece;
  At: Double;
begin
  FindPieces(Edge);
  for I := 1 to FNumPieces - 1 do
  begin
    Swap := FPieces[I];
    J := I - 1;
    while (J >= 0) and (FPieces[J].Start > Swap.Start) do
    begin
      FPieces[J + 1] := FPieces[J];
      Dec(J);
    end;
    FPieces[J + 1] := Swap;
  end;
  At := 0;
  for I := 0 to FNumPieces - 1 do
  begin
    if FPieces[I].Start > At + 1e-9 then PutLine(Edge, At, FPieces[I].Start);
    At := Max(At, FPieces[I].Stop);
  end;
  if At < 1 then PutLine(Edge, At, 1);
end;

function TPlotter.IsSeen(const P: TVector3): Boolean;
var
  Edge: TPlotEdge;
begin
  Result := False;
  if FPerspective and (Dot3(Sub3(P, FCamera.Eye), FCamera.Forward) < FNear) then Exit;
  Edge.P := SpotOf(P);
  Edge.Q := Edge.P;
  Edge.Q.X := Edge.Q.X + 0.1;
  Edge.Kind := pkNote;
  Edge.Owners[0] := -1;
  Edge.Owners[1] := -1;
  FindPieces(Edge);
  Result := FNumPieces = 0;
end;

procedure TPlotter.Finish;
var
  I: Integer;
  Across, Up: Double;

  procedure Include(X, Y: Double);
  begin
    FPlot.Left := Min(FPlot.Left, X);
    FPlot.Bottom := Min(FPlot.Bottom, Y);
    FPlot.Right := Max(FPlot.Right, X);
    FPlot.Top := Max(FPlot.Top, Y);
  end;

begin
  SetLength(FPlot.Lines, FNumLines);
  if FNumLines = 0 then
    raise ESketchError.Create('그릴 선이 없습니다.');
  FPlot.Left := FPlot.Lines[0].X1;
  FPlot.Right := FPlot.Left;
  FPlot.Bottom := FPlot.Lines[0].Y1;
  FPlot.Top := FPlot.Bottom;
  for I := 0 to High(FPlot.Lines) do
  begin
    Include(FPlot.Lines[I].X1, FPlot.Lines[I].Y1);
    Include(FPlot.Lines[I].X2, FPlot.Lines[I].Y2);
  end;
  for I := 0 to High(FPlot.Texts) do
    with FPlot.Texts[I] do
    begin
      SinCos(DegToRad(Turn), Up, Across);
      Include(X, Y);
      Include(X + Across * Width, Y + Up * Width);
      Include(X - Up * Height, Y + Across * Height);
      Include(X + Across * Width - Up * Height, Y + Up * Width + Across * Height);
    end;
end;

procedure TPlotter.SetUp(Model: TSketchModel; Camera: TCamera3D);
begin
  FKnown := TRowFinder.Create(4);
  FModel := Model;
  FCamera := Camera;
  FPerspective := Camera.Projection = pkPerspective;
  FRight := Camera.Right;
  FUp := Camera.Up;
  FLeft := Camera.MiddleX - Camera.HalfWidth;
  FRightmost := Camera.MiddleX + Camera.HalfWidth;
  FBottom := Camera.MiddleY - Camera.HalfHeight;
  FTop := Camera.MiddleY + Camera.HalfHeight;
  FNear := Max(Camera.Distance * 1e-3, 1);
  FPlot.IsTrue := not FPerspective;
end;

{ The outlines come first, so that they stay where two lines are the same. }
procedure TPlotter.DrawAll;
var
  I: Integer;
begin
  for I := 0 to FNumEdges - 1 do
    if FEdges[I].Kind = pkCut then DrawEdge(FEdges[I]);
  for I := 0 to FNumEdges - 1 do
    if FEdges[I].Kind = pkOutline then DrawEdge(FEdges[I]);
  for I := 0 to FNumEdges - 1 do
    if FEdges[I].Kind in [pkEdge, pkHatch, pkNote] then DrawEdge(FEdges[I]);
  Finish;
end;

function PlotModel(Model: TSketchModel; Camera: TCamera3D; NoteSize: Double): TPlot;
var
  Plotter: TPlotter;
  Clean: TSketchModel;
begin
  Plotter := TPlotter.Create;
  Clean := TSketchModel.Create;
  try
    { Without an open part, so that nothing has to be put together }
    Clean.Assign(Model.Whole);
    Plotter.SetUp(Clean, Camera);
    with Plotter do
    begin
      FHidesLines := (Clean.Style.Faces <> fsWire) and not Clean.Style.XRay;
      FCuts := Clean.CutsAt(0);
      AddContent(Clean.Content, NoPlace3);
      AddCut;
      MakeGrid;
      AddNotes(NoteSize);
      DrawAll;
      Result := FPlot;
    end;
  finally
    Plotter.FKnown.Free;
    Plotter.Free;
    Clean.Free;
  end;
end;

function PlotSection(Model: TSketchModel; Camera: TCamera3D; AsSeen: Boolean): TPlot;
var
  Plotter: TPlotter;
  Clean: TSketchModel;
  Mine: TCamera3D;
  Parts: TCutParts;
  Plane: TCutPlane;
  Space: THatchPlane;
begin
  Plotter := TPlotter.Create;
  Clean := TSketchModel.Create;
  Mine := TCamera3D.Create;
  try
    Clean.Assign(Model.Whole);
    Parts := CutAll(Clean);
    if Parts = nil then
      raise ESketchError.Create('단면 평면이 자르는 것이 없습니다.');
    if not Clean.FindCut(Plane) then Plane := Parts[0].Plane;
    if AsSeen then
    begin
      Mine.Assign(Camera);
      Mine.SetViewSize(Camera.ViewWidth, Camera.ViewHeight);
    end
    else
    begin
      { The hatches lie upright in it. }
      Space := HatchPlane(NewHatch('', 0), Plane.Origin, Plane.Normal);
      Mine.LookAt(Sub3(Plane.Origin, Scale3(Plane.Normal, 1000)), Plane.Origin, Space.V);
      Mine.Projection := pkParallel;
    end;
    Plotter.SetUp(Clean, Mine);
    with Plotter do
    begin
      FOnlyCut := True;
      FInPlane := not AsSeen;
      FPlane := Plane;
      AddCut;
      DrawAll;
      Result := FPlot;
    end;
  finally
    Plotter.FKnown.Free;
    Plotter.Free;
    Clean.Free;
    Mine.Free;
  end;
end;

procedure BreakLines(var Plot: TPlot; Unit_: Double);
const
  { A line with more pieces would look gray anyway. }
  MostPieces = 5000;
var
  Whole: array of TPlotLine;
  Count, I: Integer;

  procedure Put(const Line: TPlotLine);
  begin
    if Count = Length(Plot.Lines) then SetLength(Plot.Lines, Count * 2 + 256);
    Plot.Lines[Count] := Line;
    Inc(Count);
  end;

  procedure Cut(const Line: TPlotLine);
  var
    Long, Place, All: Double;
    Shape: TPatternShape;
    J: Integer;

    procedure Dash(Size: Double);
    var
      Piece: TPlotLine;
      Stop: Double;
    begin
      if Place < Long then
      begin
        Stop := (Place + Size) / Long;
        if Stop > 1 then Stop := 1;
        Piece := Line;
        Piece.Pattern := lpSolid;
        Piece.X1 := Line.X1 + (Line.X2 - Line.X1) * Place / Long;
        Piece.Y1 := Line.Y1 + (Line.Y2 - Line.Y1) * Place / Long;
        Piece.X2 := Line.X1 + (Line.X2 - Line.X1) * Stop;
        Piece.Y2 := Line.Y1 + (Line.Y2 - Line.Y1) * Stop;
        Put(Piece);
      end;
      Place := Place + Size + Shape.Gap;
    end;

  begin
    Shape := PatternShapes[Line.Pattern];
    Long := Sqrt(Sqr(Line.X2 - Line.X1) + Sqr(Line.Y2 - Line.Y1)) / Unit_;
    All := Shape.Dashes * (Shape.Dash + Shape.Gap) + Shape.Dots * (1 + Shape.Gap);
    if (Line.Pattern = lpSolid) or (Long / All * (Shape.Dashes + Shape.Dots) > MostPieces) then
    begin
      Put(Line);
      Exit;
    end;
    Place := 0;
    while Place < Long do
    begin
      if Shape.Long > 0 then Dash(Shape.Long);
      for J := 1 to Shape.Dashes do
        Dash(Shape.Dash);
      for J := 1 to Shape.Dots do
        Dash(1);
    end;
  end;

begin
  if Unit_ <= 0 then Exit;
  Count := 0;
  for I := 0 to High(Plot.Lines) do
    if Plot.Lines[I].Pattern <> lpSolid then Inc(Count);
  if Count = 0 then Exit;
  Whole := Copy(Plot.Lines);
  Count := 0;
  for I := 0 to High(Whole) do
    Cut(Whole[I]);
  SetLength(Plot.Lines, Count);
end;

end.
