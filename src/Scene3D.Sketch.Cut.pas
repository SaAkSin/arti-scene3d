{ What a section plane goes through: the lines where it meets the faces, and what is solid
  between them. The content of each part is cut for itself, so that one part inside of
  another one does not make a hole in it. Nothing here draws. }
unit Scene3D.Sketch.Cut;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Math, Scene3D.Geometry, Scene3D.Sketch.Model, Scene3D.Sketch.Section,
  Scene3D.Sketch.Hatch;

type
  TCutLine = record
    A, B: TVector3;
  end;
  TCutLines = array of TCutLine;

  { One content }
  TCutPart = record
    Lines: TCutLines;
    { Those that close outlines, of which every second one from outside is a hole. Those of
      hidden faces belong to them, too, unless all of an outline is hidden. }
    Outlines: TCutLines;
    { Where this cut is, and what else cuts the same content }
    Plane: TCutPlane;
    Others: TCutPlanes;
    { That of the nearest group or component around it that has one, or of the section plane.
      Without one it is filled as the style says. Only CutAll finds it. }
    Hatch: TSketchHatches;
  end;
  TCutParts = array of TCutPart;

{ Without hidden parts and tags, and without parts that always turn to the camera. The lines
  of hidden faces are left out, unless the style shows them. }
function CutModel(Model: TSketchModel; const Plane: TCutPlane): TCutParts;
{ What all the planes that cut now go through. Each content has one part for each plane. }
function CutAll(Model: TSketchModel): TCutParts;
{ The part of an outline on the side of a plane that stays }
function CutOutline(const Points: TVectors; const Plane: TCutPlane): TVectors;
{ The space between the outlines: three points for each triangle }
function FillCut(const Part: TCutPart; const Plane: TCutPlane): TVectors;
{ The lines of a hatch in this space }
function HatchCut(const Part: TCutPart; const Hatch: TSketchHatch): TCutLines;
{ Edges, and faces where it is solid, for a group. They are in the section plane itself. }
function CutContent(const Parts: TCutParts; const Plane: TCutPlane): TSketchContent;

implementation

type
  TFlatLine = record
    X1, Y1, X2, Y2: Double;
  end;
  TFlatLines = array of TFlatLine;

  { Where the plane goes through an edge. All faces at the edge have the same node there. }
  TCutEnd = record
    Key: Int64;
    Node: Integer;
    P: TVector3;
    { Along the line }
    Way: Double;
    { The line is not drawn. }
    Hidden: Boolean;
  end;
  TCutEnds = array of TCutEnd;

  TSortKey = record
    Value: Double;
    Index: Integer;
  end;
  TSortKeys = array of TSortKey;

procedure SortKeys(var Keys: TSortKeys; First, Last: Integer);
var
  I, J: Integer;
  Middle: Double;
  Swap: TSortKey;
begin
  while First < Last do
  begin
    I := First;
    J := Last;
    Middle := Keys[(First + Last) div 2].Value;
    repeat
      while Keys[I].Value < Middle do Inc(I);
      while Middle < Keys[J].Value do Dec(J);
      if I <= J then
      begin
        Swap := Keys[I];
        Keys[I] := Keys[J];
        Keys[J] := Swap;
        Inc(I);
        Dec(J);
      end;
    until I > J;
    { The shorter part first, so that this does not go deep }
    if J - First < Last - I then
    begin
      SortKeys(Keys, First, J);
      First := I;
    end
    else
    begin
      SortKeys(Keys, I, Last);
      Last := J;
    end;
  end;
end;

{ Leaves only lines that are part of an outline. Ends has two for each line. When a face
  divides the inside, what is around all of it is the outline. }
function FindOutlines(const Ends: TCutEnds; NumNodes: Integer;
  const Plane: TCutPlane): TCutLines;
var
  { The ends at each node, as a list }
  First, Next, Degree, Waiting: TIndexes;
  Gone, Used: array of Boolean;
  Group: TIndexes;
  U, V: TVector3;
  I, J, K, N, Count, NumWaiting, Start, Node, Line, Last, From: Integer;
  Odd, Shown: Boolean;
  Turn, Best, Back: Double;
  P: TVector3;

  procedure Add(Line: Integer);
  begin
    Result[Count].A := Ends[Line * 2].P;
    Result[Count].B := Ends[Line * 2 + 1].P;
    Inc(Count);
  end;

  { The direction from one end of a line to the other one }
  function Angle(AnEnd: Integer): Double;
  var
    Way: TVector3;
  begin
    Way := Sub3(Ends[AnEnd xor 1].P, Ends[AnEnd].P);
    Result := ArcTan2(Dot3(Way, V), Dot3(Way, U));
  end;

begin
  Result := nil;
  Count := 0;
  N := Length(Ends) div 2;
  SetLength(Result, N);
  First := nil;
  Next := nil;
  Degree := nil;
  Waiting := nil;
  Gone := nil;
  Used := nil;
  Group := nil;
  SetLength(First, NumNodes);
  SetLength(Next, N * 2);
  SetLength(Degree, NumNodes);
  SetLength(Waiting, Max(NumNodes, N) + 1);
  SetLength(Gone, N);
  SetLength(Used, N);
  for I := 0 to NumNodes - 1 do
    First[I] := -1;
  for I := 0 to N * 2 - 1 do
  begin
    { A line from a node to itself has no length. }
    if Ends[I].Node = Ends[I xor 1].Node then
    begin
      Gone[I div 2] := True;
      Continue;
    end;
    Next[I] := First[Ends[I].Node];
    First[Ends[I].Node] := I;
    Inc(Degree[Ends[I].Node]);
  end;

  { What ends somewhere closes nothing. }
  for I := 0 to NumNodes - 1 do
  begin
    Node := I;
    while Degree[Node] = 1 do
    begin
      J := First[Node];
      while Gone[J div 2] do J := Next[J];
      Gone[J div 2] := True;
      Dec(Degree[Node]);
      Node := Ends[J xor 1].Node;
      Dec(Degree[Node]);
    end;
  end;

  SectionAxes(Plane.Normal, U, V);
  for I := 0 to N - 1 do
  begin
    if Gone[I] or Used[I] then Continue;
    { All that hangs together }
    Group := nil;
    SetLength(Group, 16);
    K := 0;
    NumWaiting := 1;
    Waiting[0] := I;
    Used[I] := True;
    Odd := False;
    Shown := False;
    while NumWaiting > 0 do
    begin
      Dec(NumWaiting);
      Line := Waiting[NumWaiting];
      if K = Length(Group) then SetLength(Group, K * 2);
      Group[K] := Line;
      Inc(K);
      if not Ends[Line * 2].Hidden then Shown := True;
      for Node := Line * 2 to Line * 2 + 1 do
      begin
        if Odd or (Degree[Ends[Node].Node] and 1 <> 0) then Odd := True;
        J := First[Ends[Node].Node];
        while J >= 0 do
        begin
          if not Gone[J div 2] and not Used[J div 2] then
          begin
            Used[J div 2] := True;
            Waiting[NumWaiting] := J div 2;
            Inc(NumWaiting);
          end;
          J := Next[J];
        end;
      end;
    end;
    if not Shown then Continue;
    if not Odd then
    begin
      for J := 0 to K - 1 do
        Add(Group[J]);
      Continue;
    end;

    { Around it from its leftmost node, always as far to the right as possible }
    Start := Group[0] * 2;
    for J := 0 to K - 1 do
      for Node := Group[J] * 2 to Group[J] * 2 + 1 do
      begin
        P := Sub3(Ends[Node].P, Ends[Start].P);
        if (Dot3(P, U) < 0) or ((Dot3(P, U) = 0) and (Dot3(P, V) < 0)) then Start := Node;
      end;
    Node := Ends[Start].Node;
    Back := Pi;
    Start := -1;
    From := -1;
    for Last := 0 to K * 2 do
    begin
      Line := -1;
      Best := 0;
      J := First[Node];
      while J >= 0 do
      begin
        if not Gone[J div 2] and (J <> From) then
        begin
          Turn := Angle(J) - Back;
          while Turn <= 1e-9 do Turn := Turn + 2 * Pi;
          while Turn > 2 * Pi + 1e-9 do Turn := Turn - 2 * Pi;
          if (Line < 0) or (Turn < Best) then
          begin
            Line := J;
            Best := Turn;
          end;
        end;
        J := Next[J];
      end;
      { Back where it began, or at a node that nothing else leads away from }
      if (Line < 0) or (Line = Start) then Break;
      if Start < 0 then Start := Line;
      if Count = Length(Result) then SetLength(Result, Count * 2 + 8);
      Add(Line div 2);
      From := Line xor 1;
      Node := Ends[From].Node;
      Back := Angle(From);
    end;
  end;
  SetLength(Result, Count);
end;

procedure CutOne(const Content: TSketchContent; const World: TPlace3;
  const Plane: TCutPlane; ShowsHidden: Boolean; var Parts: TCutParts; var NumParts: Integer);
var
  Points: TVectors;
  Sides: array of Double;
  Ends, Hits: TCutEnds;
  Keys: TSortKeys;
  I, J, K, A, B, NumEnds, NumHits, NumNodes: Integer;
  Any: array[Boolean] of Boolean;
  Way: TVector3;
  Swap: TCutEnd;
begin
  if (Content.Faces = nil) or (Content.Points = nil) then Exit;
  Points := nil;
  Sides := nil;
  SetLength(Points, Length(Content.Points));
  SetLength(Sides, Length(Content.Points));
  Any[False] := False;
  Any[True] := False;
  for I := 0 to High(Points) do
  begin
    Points[I] := PlacePoint(World, Content.Points[I]);
    Sides[I] := CutSide(Plane, Points[I]);
    Any[Sides[I] >= 0] := True;
  end;
  if not Any[False] or not Any[True] then Exit;
  Ends := nil;
  Hits := nil;
  NumEnds := 0;
  for I := 0 to High(Content.Faces) do
  begin
    if Content.Faces[I].Dead or Content.Faces[I].Paint.Off then Continue;
    NumHits := 0;
    for J := 0 to High(Content.Faces[I].Loops) do
    begin
      B := Content.Faces[I].Loops[J][High(Content.Faces[I].Loops[J])];
      for K := 0 to High(Content.Faces[I].Loops[J]) do
      begin
        A := B;
        B := Content.Faces[I].Loops[J][K];
        if (Sides[A] >= 0) = (Sides[B] >= 0) then Continue;
        if NumHits = Length(Hits) then SetLength(Hits, NumHits * 2 + 8);
        { The same for every face that has this edge }
        Hits[NumHits].Key := Int64(Min(A, B)) shl 32 or Max(A, B);
        Way := Sub3(Points[Max(A, B)], Points[Min(A, B)]);
        Hits[NumHits].P := Add3(Points[Min(A, B)], Scale3(Way, Sides[Min(A, B)] /
          (Sides[Min(A, B)] - Sides[Max(A, B)])));
        Inc(NumHits);
      end;
    end;
    if NumHits < 2 then Continue;
    if NumHits > 2 then
    begin
      Way := Cross3(Plane.Normal, PlaceNormal(World, Content.Faces[I].Normal));
      for J := 0 to NumHits - 1 do
        Hits[J].Way := Dot3(Hits[J].P, Way);
      for J := 1 to NumHits - 1 do
      begin
        Swap := Hits[J];
        K := J;
        while (K > 0) and (Hits[K - 1].Way > Swap.Way) do
        begin
          Hits[K] := Hits[K - 1];
          Dec(K);
        end;
        Hits[K] := Swap;
      end;
    end;
    if NumEnds + NumHits > Length(Ends) then
      SetLength(Ends, (NumEnds + NumHits) * 2);
    for J := 0 to NumHits div 2 * 2 - 1 do
    begin
      Ends[NumEnds] := Hits[J];
      Ends[NumEnds].Hidden := Content.Faces[I].Hidden and not ShowsHidden;
      Inc(NumEnds);
    end;
  end;
  if NumEnds = 0 then Exit;
  SetLength(Ends, NumEnds);

  { Numbers for the nodes. A key fits into a double, because there are fewer points than
    two to the power of 26 in a part. }
  Keys := nil;
  SetLength(Keys, NumEnds);
  for I := 0 to NumEnds - 1 do
  begin
    Keys[I].Value := (Ends[I].Key shr 32) * 67108864.0 + (Ends[I].Key and $FFFFFFFF);
    Keys[I].Index := I;
  end;
  SortKeys(Keys, 0, NumEnds - 1);
  NumNodes := 0;
  for I := 0 to NumEnds - 1 do
  begin
    if (I > 0) and (Keys[I].Value <> Keys[I - 1].Value) then Inc(NumNodes);
    Ends[Keys[I].Index].Node := NumNodes;
  end;
  Inc(NumNodes);

  if NumParts = Length(Parts) then SetLength(Parts, NumParts * 2 + 8);
  Parts[NumParts] := Default(TCutPart);
  SetLength(Parts[NumParts].Lines, NumEnds div 2);
  J := 0;
  for I := 0 to NumEnds div 2 - 1 do
  begin
    if Ends[I * 2].Hidden then Continue;
    Parts[NumParts].Lines[J].A := Ends[I * 2].P;
    Parts[NumParts].Lines[J].B := Ends[I * 2 + 1].P;
    Inc(J);
  end;
  if J = 0 then Exit;
  SetLength(Parts[NumParts].Lines, J);
  Parts[NumParts].Outlines := FindOutlines(Ends, NumNodes, Plane);
  Parts[NumParts].Plane := Plane;
  Inc(NumParts);
end;

function CutOutline(const Points: TVectors; const Plane: TCutPlane): TVectors;
var
  I, J, N: Integer;
  A, B: Double;
begin
  Result := nil;
  SetLength(Result, Length(Points) * 2);
  N := 0;
  for I := 0 to High(Points) do
  begin
    J := (I + 1) mod Length(Points);
    A := CutSide(Plane, Points[I]);
    B := CutSide(Plane, Points[J]);
    if A >= 0 then
    begin
      Result[N] := Points[I];
      Inc(N);
    end;
    if (A >= 0) <> (B >= 0) then
    begin
      Result[N] := Add3(Points[I], Scale3(Sub3(Points[J], Points[I]), A / (A - B)));
      Inc(N);
    end;
  end;
  SetLength(Result, N);
end;

function IsShown(Model: TSketchModel; const Place: TSketchPlace): Boolean;
begin
  Result := not (Place.Dead or Place.Hidden or Place.Off or Model.Parts[Place.Part].Turns) and
    Model.PartBox(Place.Part).Filled;
end;

function IsNear(const Plane: TCutPlane; const World: TPlace3; const Box: TBox3): Boolean;
begin
  Result := Abs(CutSide(Plane, PlacePoint(World, Box.Center))) <= Box.Radius *
    (Length3(World.X) + Length3(World.Y) + Length3(World.Z));
end;

function CutModel(Model: TSketchModel; const Plane: TCutPlane): TCutParts;
var
  Count: Integer;
  Shows: Boolean;

  procedure Look(const Places: TSketchPlaces; const Outer: TPlace3; Skip: Integer);
  var
    I: Integer;
    World: TPlace3;
  begin
    for I := 0 to High(Places) do
    begin
      if (I = Skip) or not IsShown(Model, Places[I]) then Continue;
      World := PlaceInside(Outer, Places[I].Place);
      if not IsNear(Plane, World, Model.PartBox(Places[I].Part)) then Continue;
      CutOne(Model.Parts[Places[I].Part].Content, World, Plane, Shows, Result, Count);
      Look(Model.Parts[Places[I].Part].Content.Places, World, -1);
    end;
  end;

var
  I: Integer;
  Content: TSketchContent;
begin
  Result := nil;
  Count := 0;
  Shows := Model.Style.HiddenEdges;
  Content := Model.Content;
  CutOne(Content, NoPlace3, Plane, Shows, Result, Count);
  Look(Content.Places, NoPlace3, -1);
  for I := 0 to Model.NumOpen - 1 do
  begin
    Content := Model.OpenPartAt(I).Outer;
    CutOne(Content, NoPlace3, Plane, Shows, Result, Count);
    Look(Content.Places, NoPlace3, Model.OpenPartAt(I).Index);
  end;
  SetLength(Result, Count);
end;

function CutAll(Model: TSketchModel): TCutParts;
type
  TKnown = (kwNo, kwYes, kwNew);
var
  Count: Integer;
  { Whether something cuts in a part or in what is in it }
  Known: array of TKnown;

  function HasCuts(Part: Integer): Boolean;
  var
    Plane: TCutPlane;
    I: Integer;
  begin
    if Known[Part] = kwNew then
    begin
      Result := Model.CutOf(Model.Parts[Part].Content, Plane);
      with Model.Parts[Part].Content do
        for I := 0 to High(Places) do
          if not Result then Result := HasCuts(Places[I].Part);
      Known[Part] := TKnown(Ord(Result));
    end;
    Result := Known[Part] = kwYes;
  end;

  procedure CutHere(const Content: TSketchContent; const World: TPlace3;
    const Planes: TCutPlanes; const Hatch: TSketchHatches);
  var
    I, J, N, First: Integer;
  begin
    First := Count;
    for I := 0 to High(Planes) do
    begin
      N := Count;
      CutOne(Content, World, Planes[I], Model.Style.HiddenEdges,
        Result, Count);
      if N = Count then Continue;
      if not Model.Style.OnlyHatch then
      begin
        Result[N].Hatch := Hatch;
        if Hatch = nil then Result[N].Hatch := Planes[I].Hatch;
      end;
      for J := 0 to High(Planes) do
        if J <> I then Result[N].Others := Result[N].Others + [Planes[J]];
    end;
    for I := First to Count - 1 do
      if Result[I].Others <> nil then
      begin
        N := 0;
        for J := 0 to High(Result[I].Lines) do
        begin
          Result[I].Lines[N] := Result[I].Lines[J];
          if CutLine(Result[I].Others, Result[I].Lines[N].A, Result[I].Lines[N].B) then Inc(N);
        end;
        SetLength(Result[I].Lines, N);
      end;
  end;

  procedure Look(const Places: TSketchPlaces; const Outer: TPlace3; Skip: Integer;
    const Planes: TCutPlanes; const Hatch: TSketchHatches);
  var
    I, J: Integer;
    Inner: TSketchHatches;
    World: TPlace3;
    Mine: TCutPlanes;
    Plane: TCutPlane;
    Any: Boolean;
  begin
    for I := 0 to High(Places) do
    begin
      if (I = Skip) or not IsShown(Model, Places[I]) then Continue;
      World := PlaceInside(Outer, Places[I].Place);
      Mine := Planes;
      Any := HasCuts(Places[I].Part);
      for J := 0 to High(Planes) do
        Any := Any or IsNear(Planes[J], World, Model.PartBox(Places[I].Part));
      if not Any then Continue;
      if Model.CutOf(Model.Parts[Places[I].Part].Content, Plane) then
        Mine := Mine + [PlacedCut(Plane, World)];
      Inner := Model.HatchOf(Places[I]);
      if Inner = nil then Inner := Hatch;
      CutHere(Model.Parts[Places[I].Part].Content, World, Mine, Inner);
      Look(Model.Parts[Places[I].Part].Content.Places, World, -1, Mine, Inner);
    end;
  end;

  { What the content of this many open parts gets from them }
  function OpenHatch(Level: Integer): TSketchHatches;
  begin
    Result := nil;
    while (Level > 0) and (Result = nil) do
    begin
      Dec(Level);
      with Model.OpenPartAt(Level) do
        Result := Model.HatchOf(Outer.Places[Index]);
    end;
  end;

var
  I: Integer;
  Content: TSketchContent;
  Planes: TCutPlanes;
  Hatch: TSketchHatches;
begin
  Result := nil;
  Count := 0;
  if not Model.Style.Cuts or (Model.Cutting = nil) then Exit;
  Known := nil;
  SetLength(Known, Model.NumParts);
  for I := 0 to High(Known) do
    Known[I] := kwNew;
  Content := Model.Content;
  Planes := Model.CutsAt(Model.NumOpen);
  Hatch := OpenHatch(Model.NumOpen);
  CutHere(Content, NoPlace3, Planes, Hatch);
  Look(Content.Places, NoPlace3, -1, Planes, Hatch);
  for I := 0 to Model.NumOpen - 1 do
  begin
    Content := Model.OpenPartAt(I).Outer;
    Planes := Model.CutsAt(I);
    Hatch := OpenHatch(I);
    CutHere(Content, NoPlace3, Planes, Hatch);
    Look(Content.Places, NoPlace3, Model.OpenPartAt(I).Index, Planes, Hatch);
  end;
  SetLength(Result, Count);
end;

function Flatten(const Lines: TCutLines; const Plane: TCutPlane): TFlatLines;
var
  U, V, P: TVector3;
  I: Integer;
begin
  SectionAxes(Plane.Normal, U, V);
  Result := nil;
  SetLength(Result, Length(Lines));
  for I := 0 to High(Lines) do
  begin
    P := Sub3(Lines[I].A, Plane.Origin);
    Result[I].X1 := Dot3(P, U);
    Result[I].Y1 := Dot3(P, V);
    P := Sub3(Lines[I].B, Plane.Origin);
    Result[I].X2 := Dot3(P, U);
    Result[I].Y2 := Dot3(P, V);
  end;
end;

{ Between the heights of two ends that follow each other, the lines only go on. There every
  second space between them is solid. }
function FillCut(const Part: TCutPart; const Plane: TCutPlane): TVectors;
var
  Flat: TFlatLines;
  Heights, Lows, Across: TSortKeys;
  Active: TIndexes;
  I, J, NumActive, NextLow, Left, Count, NumAcross: Integer;
  U, V: TVector3;
  Low1, High1, Swap: Double;

  function XAt(Line: Integer; Y: Double): Double;
  begin
    with Flat[Line] do
      Result := X1 + (X2 - X1) * EnsureRange((Y - Y1) / (Y2 - Y1), 0, 1);
  end;

  function At(X, Y: Double): TVector3;
  begin
    Result := Add3(Plane.Origin, Add3(Scale3(U, X), Scale3(V, Y)));
  end;

  procedure AddTriangle(X1, Y1, X2, Y2, X3, Y3: Double);
  var
    Points: TVectors;
    I: Integer;
  begin
    if Abs((X2 - X1) * (Y3 - Y1) - (X3 - X1) * (Y2 - Y1)) < 1e-9 then Exit;
    Points := TVectors.Create(At(X1, Y1), At(X2, Y2), At(X3, Y3));
    for I := 0 to High(Part.Others) do
      Points := CutOutline(Points, Part.Others[I]);
    for I := 1 to High(Points) - 1 do
    begin
      if Count + 3 > Length(Result) then SetLength(Result, Count * 2 + 48);
      Result[Count] := Points[0];
      Result[Count + 1] := Points[I];
      Result[Count + 2] := Points[I + 1];
      Inc(Count, 3);
    end;
  end;

begin
  Result := nil;
  Count := 0;
  if Part.Outlines = nil then Exit;
  SectionAxes(Plane.Normal, U, V);
  Flat := Flatten(Part.Outlines, Plane);
  Heights := nil;
  Lows := nil;
  Across := nil;
  Active := nil;
  SetLength(Heights, Length(Flat) * 2);
  SetLength(Lows, Length(Flat));
  SetLength(Across, Length(Flat));
  SetLength(Active, Length(Flat));
  for I := 0 to High(Flat) do
    with Flat[I] do
    begin
      if Y1 > Y2 then
      begin
        Swap := Y1;
        Y1 := Y2;
        Y2 := Swap;
        Swap := X1;
        X1 := X2;
        X2 := Swap;
      end;
      Heights[I * 2].Value := Y1;
      Heights[I * 2 + 1].Value := Y2;
      Lows[I].Value := Y1;
      Lows[I].Index := I;
    end;
  SortKeys(Heights, 0, High(Heights));
  SortKeys(Lows, 0, High(Lows));
  NumActive := 0;
  NextLow := 0;
  for I := 0 to High(Heights) - 1 do
  begin
    Low1 := Heights[I].Value;
    High1 := Heights[I + 1].Value;
    if High1 <= Low1 then Continue;
    while (NextLow < Length(Lows)) and (Lows[NextLow].Value <= Low1) do
    begin
      Active[NumActive] := Lows[NextLow].Index;
      Inc(NumActive);
      Inc(NextLow);
    end;
    Left := 0;
    NumAcross := 0;
    for J := 0 to NumActive - 1 do
    begin
      if Flat[Active[J]].Y2 <= Low1 then Continue;
      Active[Left] := Active[J];
      Inc(Left);
      Across[NumAcross].Index := Active[J];
      Across[NumAcross].Value := XAt(Active[J], (Low1 + High1) / 2);
      Inc(NumAcross);
    end;
    NumActive := Left;
    SortKeys(Across, 0, NumAcross - 1);
    for J := 0 to NumAcross div 2 - 1 do
    begin
      AddTriangle(XAt(Across[J * 2].Index, Low1), Low1, XAt(Across[J * 2 + 1].Index, Low1),
        Low1, XAt(Across[J * 2 + 1].Index, High1), High1);
      AddTriangle(XAt(Across[J * 2].Index, Low1), Low1, XAt(Across[J * 2 + 1].Index, High1),
        High1, XAt(Across[J * 2].Index, High1), High1);
    end;
  end;
  SetLength(Result, Count);
end;

function HatchCut(const Part: TCutPart; const Hatch: TSketchHatch): TCutLines;
var
  Points: TVectors;
  Pieces: THatchPieces;
  I, N: Integer;
begin
  Points := nil;
  SetLength(Points, Length(Part.Outlines) * 2);
  for I := 0 to High(Part.Outlines) do
  begin
    Points[I * 2] := Part.Outlines[I].A;
    Points[I * 2 + 1] := Part.Outlines[I].B;
  end;
  Pieces := HatchPieces(Hatch, Part.Plane.Origin, Part.Plane.Normal, Points);
  Result := nil;
  SetLength(Result, Length(Pieces));
  N := 0;
  for I := 0 to High(Pieces) do
  begin
    Result[N].A := Pieces[I].A;
    Result[N].B := Pieces[I].B;
    if CutLine(Part.Others, Result[N].A, Result[N].B) then Inc(N);
  end;
  SetLength(Result, N);
end;

function CutContent(const Parts: TCutParts; const Plane: TCutPlane): TSketchContent;
var
  Sheet: TSketchModel;
  Flats: array of TFlatLines;
  I, J, K: Integer;
  U, V, P: TVector3;
  T: TIndexes;
  X, Y: Double;
  Solid, Inside: Boolean;
begin
  Sheet := TSketchModel.Create;
  try
    Sheet.BeginChange;
    Flats := nil;
    SetLength(Flats, Length(Parts));
    for I := 0 to High(Parts) do
    begin
      Flats[I] := Flatten(Parts[I].Outlines, Plane);
      for J := 0 to High(Parts[I].Lines) do
        if Length3(Sub3(Parts[I].Lines[J].B, Parts[I].Lines[J].A)) > SamePoint then
          Sheet.AddEdge(Parts[I].Lines[J].A, Parts[I].Lines[J].B);
    end;
    { The cut faces were triangles or had corners where nothing turns. }
    Sheet.JoinEdges(Sheet.NumPoints);
    Sheet.FillPlane(Plane.Origin, Plane.Normal);
    SectionAxes(Plane.Normal, U, V);
    for I := 0 to Sheet.NumFaces - 1 do
    begin
      if Sheet.Faces[I].Dead then Continue;
      T := Sheet.Triangulate(I);
      if T = nil then Continue;
      P := Scale3(Add3(Add3(Sheet.Points[T[0]], Sheet.Points[T[1]]), Sheet.Points[T[2]]), 1 / 3);
      P := Sub3(P, Plane.Origin);
      X := Dot3(P, U);
      Y := Dot3(P, V);
      Solid := False;
      for J := 0 to High(Flats) do
      begin
        Inside := False;
        for K := 0 to High(Flats[J]) do
          with Flats[J][K] do
            if ((Y1 > Y) <> (Y2 > Y)) and (X < X1 + (X2 - X1) * (Y - Y1) / (Y2 - Y1)) then
              Inside := not Inside;
        Solid := Solid or Inside;
      end;
      if not Solid then Sheet.EraseFace(I);
    end;
    Sheet.EndChange;
    Sheet.SelectNone;
    Result := Sheet.Content;
    for I := 0 to High(Result.Points) do
      Result.Points[I] := Sub3(Result.Points[I], Scale3(Plane.Normal, CutRoom));
  finally
    Sheet.Free;
  end;
end;

end.
