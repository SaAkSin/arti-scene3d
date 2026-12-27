{ Groups and components that are repeated along a path. What comes out is a component that
  knows its path, and so the copies can be spread in another way later. }
unit Scene3D.Sketch.Along;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Math, fpjson, jsonparser, Scene3D.Geometry, Scene3D.Sketch.Model,
  Scene3D.Sketch.Path;

type
  { apParts spreads them on every part of the path for itself. An arc is one part. }
  TAlongPlacing = (apCorners, apParts, apWhole);
  { asGap is measured between the copies, and asDistance from one to the same place of the
    next one. }
  TAlongSpacing = (asCount, asDistance, asGap);

  TAlongStyle = record
    Placing: TAlongPlacing;
    { Not for apCorners }
    Spacing: TAlongSpacing;
    Count: Integer;
    { In millimeters }
    Distance, Gap: Double;
    { Otherwise the distance or gap becomes a little larger, so that the last copy is as far
      from the end as the first one is from the beginning. }
    Exact: Boolean;
    { For apParts: shorter parts have shorter margins. }
    Relative: Boolean;
    { The copies lean with the path like cars on a road. Otherwise they stay upright like the
      steps of stairs. }
    Leans: Boolean;
    { For apCorners: a copy at a corner looks to the middle between both sides. }
    Smooth: Boolean;
    { Not their own origin goes along the path, but what is where the path begins. Then the
      first copy is at its beginning and the last one at its end, wherever their origin is.
      On a closed path there is none at the end, where the first one is already. }
    FromStart: Boolean;
  end;

  TPlaceList = TArray<TPlace3>;

const
  MaxAlong = 5000;

function DefaultAlong: TAlongStyle;
function SameAlong(const A, B: TAlongStyle): Boolean;
{ Where the copies of something go that is at Place. Box is around it, seen from its own axes.
  The first copy is always at Place itself, at the end of the path that is nearer, or for a
  closed path at the corner that is. Nil when the path or a number is of no use, or when there
  would be more than MaxAlong. }
function PlacesAlong(const Path: TSketchPath; const Place: TPlace3; const Box: TBox3;
  const Style: TAlongStyle): TPlaceList;
{ Puts a component with the copies of these places instead of them. The edges of the path go,
  too, unless a face needs them. Returns the number of its place, or -1 and changes nothing. }
function CopyAlong(Model: TSketchModel; const Places: TIndexes; const Path: TSketchPath;
  const Edges: TIndexes; const Style: TAlongStyle; const Name: string): Integer;
{ How the copies in this place were spread. False when it is something else, or when somebody
  has changed them by hand. }
function AlongOf(Model: TSketchModel; Place: Integer; out Style: TAlongStyle): Boolean;
{ Spreads them in another way. False, and no change, when that does not work. }
function ChangeAlong(Model: TSketchModel; Place: Integer; const Style: TAlongStyle): Boolean;
{ Puts what was repeated and the path back into the model, selected, instead of the copies }
function UndoAlong(Model: TSketchModel; Place: Integer): Boolean;

implementation

type
  { What a component with copies remembers. Its first places are what was repeated. }
  TAlongPart = record
    Style: TAlongStyle;
    Path: TSketchPath;
    Originals: Integer;
  end;

  { A straight piece of the path }
  TPiece = record
    A, Way: TVector3;
    { The way over the ground, also for an upright piece }
    Level: TVector3;
    { Where it begins along the path }
    Start, Length: Double;
    { The number of the part that it belongs to }
    Part: Integer;
  end;
  TPieces = array of TPiece;

const
  PlacingNames: array[TAlongPlacing] of string = ('corners', 'parts', 'whole');
  SpacingNames: array[TAlongSpacing] of string = ('count', 'distance', 'gap');
  Tiny = 1e-6;

function DefaultAlong: TAlongStyle;
begin
  Result := Default(TAlongStyle);
  Result.Placing := apWhole;
  Result.Spacing := asGap;
  Result.Count := 8;
  Result.Distance := 250;
  Result.Gap := 300;
end;

function SameAlong(const A, B: TAlongStyle): Boolean;
begin
  Result := (A.Placing = B.Placing) and (A.Spacing = B.Spacing) and (A.Count = B.Count) and
    (A.Distance = B.Distance) and (A.Gap = B.Gap) and (A.Exact = B.Exact) and
    (A.Relative = B.Relative) and (A.Leans = B.Leans) and (A.Smooth = B.Smooth) and
    (A.FromStart = B.FromStart);
end;

{ Path }

function PiecesOf(const Points: TVectors; const Curves: TIndexes): TPieces;
var
  I, J, Curve, Last: Integer;
  Way: TVector3;
  Long, Start: Double;
begin
  Result := nil;
  Last := 0;
  Start := 0;
  for I := 0 to High(Points) - 1 do
  begin
    Way := Sub3(Points[I + 1], Points[I]);
    Long := Length3(Way);
    if Long <= Tiny then Continue;
    Curve := 0;
    if I <= High(Curves) then Curve := Curves[I];
    SetLength(Result, Length(Result) + 1);
    with Result[High(Result)] do
    begin
      A := Points[I];
      Length := Long;
      Way := Scale3(Sub3(Points[I + 1], Points[I]), 1 / Long);
      Level := Vector3(Way.X, Way.Y, 0);
      if Length3(Level) > 1e-4 then
        Level := Normalize3(Level)
      else
        Level := Vector3(0, 0, 0);
    end;
    Result[High(Result)].Start := Start;
    Start := Start + Long;
    if High(Result) > 0 then
    begin
      Result[High(Result)].Part := Result[High(Result) - 1].Part;
      if (Curve = 0) or (Curve <> Last) then Inc(Result[High(Result)].Part);
    end;
    Last := Curve;
  end;
  { An upright piece goes on the way that the path came, or else the way that it will go. }
  for I := 0 to High(Result) do
  begin
    if Length3(Result[I].Level) > 0 then Continue;
    if I > 0 then
      Result[I].Level := Result[I - 1].Level
    else
    begin
      Result[I].Level := Vector3(1, 0, 0);
      for J := High(Result) downto 1 do
        if Length3(Result[J].Level) > 0 then Result[I].Level := Result[J].Level;
    end;
  end;
end;

function LengthOf(const Pieces: TPieces): Double;
begin
  Result := Pieces[High(Pieces)].Start + Pieces[High(Pieces)].Length;
end;

{ How far along the path a point is. Beyond its ends the path goes straight on. }
function HowFar(const Pieces: TPieces; const P: TVector3; Last: Integer): Double;
var
  I: Integer;
  At, Low, High, Distance, Best: Double;
begin
  Result := 0;
  Best := MaxDouble;
  for I := 0 to Last do
  begin
    Low := 0;
    High := Pieces[I].Length;
    At := Dot3(Sub3(P, Pieces[I].A), Pieces[I].Way);
    Distance := Length3(Sub3(P, Add3(Pieces[I].A,
      Scale3(Pieces[I].Way, EnsureRange(At, Low, High)))));
    if Distance >= Best - Tiny then Continue;
    Best := Distance;
    if I = 0 then Low := -MaxDouble;
    if I = Length(Pieces) - 1 then High := MaxDouble;
    Result := Pieces[I].Start + EnsureRange(At, Low, High);
  end;
end;

function PieceAt(const Pieces: TPieces; At: Double; First, Last: Integer): Integer;
begin
  Result := First;
  while (Result < Last) and (At >= Pieces[Result + 1].Start - Tiny) do Inc(Result);
end;

{ The axes that go with the path: along it, to the left and up }
function FrameOf(const Way, Level: TVector3; Leans: Boolean): TPlace3;
begin
  Result.Origin := Vector3(0, 0, 0);
  Result.Y := Vector3(-Level.Y, Level.X, 0);
  if Leans then
  begin
    Result.X := Way;
    Result.Z := Cross3(Result.X, Result.Y);
  end
  else
  begin
    Result.X := Level;
    Result.Z := Vector3(0, 0, 1);
  end;
end;

function PlacesAlong(const Path: TSketchPath; const Place: TPlace3; const Box: TBox3;
  const Style: TAlongStyle): TPlaceList;
var
  Pieces: TPieces;
  Home, HomeBack: TPlace3;
  Rest: TVector3;
  From, Margin, Low, High, Width: Double;
  TooMany: Boolean;

  procedure Reverse(var Points: TVectors; var Curves: TIndexes);
  var
    I, N: Integer;
    OldPoints: TVectors;
    OldCurves: TIndexes;
  begin
    OldPoints := System.Copy(Points);
    OldCurves := System.Copy(Curves);
    N := Length(Points);
    for I := 0 to N - 1 do Points[I] := OldPoints[N - 1 - I];
    for I := 0 to N - 2 do Curves[I] := OldCurves[N - 2 - I];
  end;

  { The path from where it begins for this place }
  function Read: Boolean;
  var
    Points: TVectors;
    Curves: TIndexes;
    I, N, First: Integer;
    Best: Double;
  begin
    N := Length(Path.Points);
    if N < 2 then Exit(False);
    Points := System.Copy(Path.Points);
    Curves := System.Copy(Path.Curves);
    SetLength(Curves, N);
    for I := Length(Path.Curves) to N - 1 do Curves[I] := 0;
    if Path.Closed then
    begin
      First := 0;
      Best := MaxDouble;
      for I := 0 to N - 1 do
      begin
        { A circle and an arc begin where they were drawn from. }
        if (Curves[I] <> 0) and (Curves[I] = Curves[(I + N - 1) mod N]) and (I > 0) then
          Continue;
        if Length3(Sub3(Points[I], Place.Origin)) >= Best - Tiny then Continue;
        Best := Length3(Sub3(Points[I], Place.Origin));
        First := I;
      end;
      SetLength(Points, N + 1);
      for I := 0 to N do Points[I] := Path.Points[(First + I) mod N];
      for I := 0 to N - 1 do
        if (First + I) mod N <= System.High(Path.Curves) then
          Curves[I] := Path.Curves[(First + I) mod N]
        else
          Curves[I] := 0;
    end;
    Pieces := PiecesOf(Points, Curves);
    if Pieces = nil then Exit(False);
    if HowFar(Pieces, Place.Origin, System.High(Pieces)) > LengthOf(Pieces) / 2 + Tiny then
    begin
      Reverse(Points, Curves);
      Pieces := PiecesOf(Points, Curves);
    end;
    Result := True;
  end;

  { The end or, for a closed path, the corner that is nearer to the place }
  function Beginning: TVector3;
  var
    I, N: Integer;
    Best, Distance: Double;
  begin
    N := Length(Path.Points);
    Best := MaxDouble;
    for I := 0 to N - 1 do
    begin
      if Path.Closed then
      begin
        if (I > 0) and (I <= System.High(Path.Curves)) and (Path.Curves[I] <> 0) and
          (Path.Curves[I] = Path.Curves[I - 1]) then Continue;
      end
      else if (I > 0) and (I < N - 1) then
        Continue;
      Distance := Length3(Sub3(Path.Points[I], Place.Origin));
      if Distance >= Best - Tiny then Continue;
      Best := Distance;
      Result := Path.Points[I];
    end;
  end;

  { Ahead is how far beyond that place it is, for a corner. }
  procedure Add(At: Double; First, Last: Integer; Ahead: Double);
  var
    P, Before: Integer;
    Q, Way, Level: TVector3;
    Turn: TPlace3;
    Copied: TPlace3;
  begin
    if Length(Result) >= MaxAlong then
    begin
      TooMany := True;
      Exit;
    end;
    P := PieceAt(Pieces, At, First, Last);
    Turn := PlaceInside(FrameOf(Pieces[P].Way, Pieces[P].Level, Style.Leans), HomeBack);
    Q := Add3(Pieces[P].A, Scale3(Pieces[P].Way, At - Pieces[P].Start + Ahead));
    Copied.Origin := Add3(Q, PlacePoint(Turn, Rest));
    if (Style.Placing = apCorners) and Style.Smooth then
    begin
      Before := P - 1;
      if (Before >= 0) and (Abs(At - Pieces[P].Start) <= Tiny) then
      begin
        Way := Add3(Pieces[Before].Way, Pieces[P].Way);
        Level := Vector3(Way.X, Way.Y, 0);
        if Length3(Level) > 1e-4 then
        begin
          Level := Normalize3(Level);
          Way := Scale3(Level, Length3(Vector3(Pieces[P].Way.X, Pieces[P].Way.Y, 0)));
          Way.Z := Pieces[P].Way.Z;
          Turn := PlaceInside(FrameOf(Way, Level, Style.Leans), HomeBack);
        end;
      end;
    end;
    Copied.X := PlacePoint(Turn, Place.X);
    Copied.Y := PlacePoint(Turn, Place.Y);
    Copied.Z := PlacePoint(Turn, Place.Z);
    SetLength(Result, Length(Result) + 1);
    Result[System.High(Result)] := Copied;
  end;

  { Between the margins of a part of the path, or of all of it }
  procedure Spread(First, Last: Integer; Gone: Double);
  var
    A, B, Step, Long: Double;
    I, N: Integer;
  begin
    A := Pieces[First].Start + Gone;
    B := Pieces[Last].Start + Pieces[Last].Length - Gone;
    if Style.Spacing = asGap then
    begin
      { From the outer side of the first copy to that of the last one }
      A := A + Low;
      B := B - Low;
    end;
    Long := B - A;
    if Long < -Tiny then Exit;
    case Style.Spacing of
      asCount:
        begin
          N := Style.Count;
          Step := Long / (N - 1);
        end;
      asDistance:
        begin
          N := Max(1, Floor(Min(Long / Style.Distance, 1e6) + Tiny)) + 1;
          Step := Style.Distance;
          if not Style.Exact then Step := Long / (N - 1);
        end;
    else
      begin
        N := Floor(Min((Long + Style.Gap) / (Width + Style.Gap), 1e6) + Tiny);
        Step := Width + Style.Gap;
        if not Style.Exact and (N > 1) then Step := (Long - Width) / (N - 1);
      end;
    end;
    if N > MaxAlong then
    begin
      TooMany := True;
      Exit;
    end;
    for I := 0 to N - 1 do
      if Style.Spacing = asGap then
        Add(A - Low + I * Step, First, Last, 0)
      else
        Add(A + I * Step, First, Last, 0);
  end;

  procedure Measure;
  var
    I: Integer;
    P: TVector3;
    At: Double;
  begin
    Low := MaxDouble;
    High := -MaxDouble;
    for I := 0 to 7 do
    begin
      P := Box.Min;
      if I and 1 <> 0 then P.X := Box.Max.X;
      if I and 2 <> 0 then P.Y := Box.Max.Y;
      if I and 4 <> 0 then P.Z := Box.Max.Z;
      At := Dot3(Sub3(PlacePoint(Place, P), Place.Origin), Home.X);
      Low := Min(Low, At);
      High := Max(High, At);
    end;
    Width := High - Low;
  end;

var
  I, First, Last, P: Integer;
  Long, OwnLength: Double;
  Own: TAlongStyle;
  Moved, Back: TPlace3;
  Start: TVector3;
  Around: TBox3;
begin
  Result := nil;
  if Style.FromStart then
  begin
    if (Path.Points = nil) or not InvertPlace(Place, Back) then Exit;
    Own := Style;
    Own.FromStart := False;
    Moved := Place;
    Moved.Origin := Beginning;
    Start := PlacePoint(Back, Moved.Origin);
    Around.Min := Sub3(Box.Min, Start);
    Around.Max := Sub3(Box.Max, Start);
    Around.Filled := Box.Filled;
    if Path.Closed and (Own.Placing = apWhole) then Inc(Own.Count);
    Result := PlacesAlong(Path, Moved, Around, Own);
    if Path.Closed and (Own.Placing <> apParts) and (Length(Result) > 1) and
      (Length3(Sub3(Result[System.High(Result)].Origin, Moved.Origin)) <= SamePoint) then
      SetLength(Result, System.High(Result));
    for I := 0 to System.High(Result) do
      Result[I].Origin := PlacePoint(Result[I], Scale3(Start, -1));
    if Result <> nil then Result[0] := Place;
    Exit;
  end;
  TooMany := False;
  if (Style.Placing <> apCorners) and
    ((Style.Spacing = asCount) and (Style.Count < 2) or
    (Style.Spacing = asDistance) and (Style.Distance < SamePoint) or
    (Style.Spacing = asGap) and (Style.Gap < 0)) then Exit;
  if not Read then Exit;

  { How the original lies beside the path, which all copies do in the same way }
  Last := 0;
  while (Last < System.High(Pieces)) and (Pieces[Last + 1].Part = Pieces[0].Part) do Inc(Last);
  if Style.Placing = apWhole then Last := System.High(Pieces);
  if Style.Placing = apCorners then
    From := Dot3(Sub3(Place.Origin, Pieces[0].A), Pieces[0].Way)
  else
    From := HowFar(Pieces, Place.Origin, Last);
  P := 0;
  if Style.Placing <> apCorners then P := PieceAt(Pieces, From, 0, Last);
  Home := FrameOf(Pieces[P].Way, Pieces[P].Level, True);
  Measure;
  Home := FrameOf(Pieces[P].Way, Pieces[P].Level, Style.Leans);
  if not InvertPlace(Home, HomeBack) then Exit;
  Rest := Sub3(Place.Origin,
    Add3(Pieces[P].A, Scale3(Pieces[P].Way, From - Pieces[P].Start)));

  case Style.Placing of
    apCorners:
      begin
        for I := 0 to System.High(Pieces) do
          if (I = 0) or (Pieces[I].Part <> Pieces[I - 1].Part) then
            Add(Pieces[I].Start, I, I, From);
        I := System.High(Pieces);
        Add(LengthOf(Pieces), I, I, From);
      end;
    apWhole:
      if (Style.Spacing = asGap) and (Width + Style.Gap < SamePoint) then
        Exit
      else
        Spread(0, System.High(Pieces), From);
  else
    begin
      if (Style.Spacing = asGap) and (Width + Style.Gap < SamePoint) then Exit;
      OwnLength := Pieces[Last].Start + Pieces[Last].Length;
      First := 0;
      while First <= System.High(Pieces) do
      begin
        Last := First;
        while (Last < System.High(Pieces)) and (Pieces[Last + 1].Part = Pieces[First].Part) do
          Inc(Last);
        Long := Pieces[Last].Start + Pieces[Last].Length - Pieces[First].Start;
        Margin := From;
        if Style.Relative then Margin := From * Long / OwnLength;
        Spread(First, Last, Margin);
        First := Last + 1;
      end;
    end;
  end;
  if TooMany then Exit(nil);
  { It does not move, not even by a rounding. }
  if Result = nil then
    Result := [Place]
  else if Length3(Sub3(Result[0].Origin, Place.Origin)) <= SamePoint then
    Result[0] := Place
  else
    Insert(Place, Result, 0);
end;

{ What a part remembers }

function PartToText(const Part: TAlongPart): string;
var
  Item: TJSONObject;
  List: TJSONArray;
  I: Integer;
begin
  Item := TJSONObject.Create;
  try
    Item.Add('placing', PlacingNames[Part.Style.Placing]);
    Item.Add('spacing', SpacingNames[Part.Style.Spacing]);
    Item.Add('count', Part.Style.Count);
    Item.Add('distance', Part.Style.Distance);
    Item.Add('gap', Part.Style.Gap);
    if Part.Style.Exact then Item.Add('exact', True);
    if Part.Style.Relative then Item.Add('relative', True);
    if Part.Style.Leans then Item.Add('leans', True);
    if Part.Style.Smooth then Item.Add('smooth', True);
    if Part.Style.FromStart then Item.Add('from_start', True);
    Item.Add('originals', Part.Originals);
    if Part.Path.Closed then Item.Add('closed', True);
    List := TJSONArray.Create;
    Item.Add('path', List);
    for I := 0 to High(Part.Path.Points) do
    begin
      List.Add(Part.Path.Points[I].X);
      List.Add(Part.Path.Points[I].Y);
      List.Add(Part.Path.Points[I].Z);
    end;
    List := TJSONArray.Create;
    Item.Add('curves', List);
    for I := 0 to High(Part.Path.Curves) do List.Add(Part.Path.Curves[I]);
    Result := Item.AsJSON;
  finally
    Item.Free;
  end;
end;

function TextToPart(const Text: string; out Part: TAlongPart): Boolean;
var
  Data: TJSONData;
  Item: TJSONObject;
  List: TJSONArray;
  Placing: TAlongPlacing;
  Spacing: TAlongSpacing;
  I: Integer;
begin
  Part := Default(TAlongPart);
  Part.Style := DefaultAlong;
  Result := False;
  if Text = '' then Exit;
  Data := nil;
  try
    Data := GetJSON(Text);
    if Data is TJSONObject then
    begin
      Item := TJSONObject(Data);
      for Placing := Low(Placing) to High(Placing) do
        if Item.Get('placing', '') = PlacingNames[Placing] then
          Part.Style.Placing := Placing;
      for Spacing := Low(Spacing) to High(Spacing) do
        if Item.Get('spacing', '') = SpacingNames[Spacing] then
          Part.Style.Spacing := Spacing;
      Part.Style.Count := Item.Get('count', Part.Style.Count);
      Part.Style.Distance := Item.Get('distance', Part.Style.Distance);
      Part.Style.Gap := Item.Get('gap', Part.Style.Gap);
      Part.Style.Exact := Item.Get('exact', False);
      Part.Style.Relative := Item.Get('relative', False);
      Part.Style.Leans := Item.Get('leans', False);
      Part.Style.Smooth := Item.Get('smooth', False);
      Part.Style.FromStart := Item.Get('from_start', False);
      Part.Originals := Item.Get('originals', 0);
      Part.Path.Closed := Item.Get('closed', False);
      List := Item.Get('path', TJSONArray(nil));
      if List <> nil then
      begin
        SetLength(Part.Path.Points, List.Count div 3);
        for I := 0 to High(Part.Path.Points) do
          Part.Path.Points[I] := Vector3(List.Floats[I * 3], List.Floats[I * 3 + 1],
            List.Floats[I * 3 + 2]);
      end;
      List := Item.Get('curves', TJSONArray(nil));
      if List <> nil then
      begin
        SetLength(Part.Path.Curves, List.Count);
        for I := 0 to High(Part.Path.Curves) do Part.Path.Curves[I] := List.Integers[I];
      end;
      Result := (Part.Originals > 0) and (Length(Part.Path.Points) > 1);
    end;
  except
    { From a file that somebody else wrote }
    on EJSON do Result := False;
    on EJSONParser do Result := False;
    on EConvertError do Result := False;
  end;
  Data.Free;
end;

{ The copies of all originals, which come first. Nil when one of them cannot be copied. }
function Repeated(Model: TSketchModel; const Originals: TSketchPlaces;
  const Path: TSketchPath; const Style: TAlongStyle): TSketchPlaces;
var
  List: TPlaceList;
  I, J, N: Integer;
begin
  Result := System.Copy(Originals);
  N := Length(Result);
  for I := 0 to High(Originals) do
  begin
    List := PlacesAlong(Path, Originals[I].Place, Model.PartBox(Originals[I].Part), Style);
    if (List = nil) or (N + Length(List) > MaxAlong) then Exit(nil);
    SetLength(Result, N + High(List));
    for J := 1 to High(List) do
    begin
      Result[N] := Originals[I];
      Result[N].Place := List[J];
      Inc(N);
    end;
  end;
end;

function CopyAlong(Model: TSketchModel; const Places: TIndexes; const Path: TSketchPath;
  const Edges: TIndexes; const Style: TAlongStyle; const Name: string): Integer;
var
  Part: TAlongPart;
  Content: TSketchContent;
  Around, Box: TBox3;
  Place: TPlace3;
  I: Integer;
begin
  Result := -1;
  if Places = nil then Exit;
  Around.Clear;
  Content := Default(TSketchContent);
  SetLength(Content.Places, Length(Places));
  for I := 0 to High(Places) do
  begin
    Content.Places[I] := Model.Places[Places[I]];
    Content.Places[I].Selected := False;
    Box := Model.PlacedBox(Places[I]);
    Around.Include(Box.Min);
    Around.Include(Box.Max);
  end;
  for I := 0 to High(Path.Points) do Around.Include(Path.Points[I]);
  { From here on it is seen from the corner of all that belongs to it. }
  Place := NoPlace3;
  Place.Origin := Around.Min;
  for I := 0 to High(Places) do
    Content.Places[I].Place.Origin := Sub3(Content.Places[I].Place.Origin, Around.Min);
  Part.Style := Style;
  Part.Originals := Length(Places);
  Part.Path := Path;
  Part.Path.Points := System.Copy(Path.Points);
  for I := 0 to High(Path.Points) do
    Part.Path.Points[I] := Sub3(Path.Points[I], Around.Min);
  if Repeated(Model, Content.Places, Part.Path, Style) = nil then Exit;

  for I := 0 to High(Places) do
  begin
    { The copies of a group stay the same when one of them is changed, but others do not
      change with them. }
    if Model.Parts[Model.Places[Places[I]].Part].IsGroup then Model.MakeOwn(Places[I]);
    Content.Places[I].Part := Model.Places[Places[I]].Part;
  end;
  Content.Places := Repeated(Model, Content.Places, Part.Path, Style);
  for I := 0 to High(Places) do Model.ErasePlace(Places[I]);
  for I := 0 to High(Edges) do
    if not Model.Edges[Edges[I]].Dead and (Model.FacesAt(Edges[I]) = nil) then
      Model.EraseEdge(Edges[I]);
  Model.SelectNone;
  Result := Model.AddPlaced(False, Name, Content, Place, '', PartToText(Part));
end;

function Remembered(Model: TSketchModel; Place: Integer; out Part: TAlongPart): Boolean;
begin
  Part := Default(TAlongPart);
  Result := (Place >= 0) and (Place < Model.NumPlaces) and not Model.Places[Place].Dead and
    TextToPart(Model.Parts[Model.Places[Place].Part].Copies, Part) and
    (Part.Originals <= Length(Model.Parts[Model.Places[Place].Part].Content.Places));
end;

function AlongOf(Model: TSketchModel; Place: Integer; out Style: TAlongStyle): Boolean;
var
  Part: TAlongPart;
begin
  Result := Remembered(Model, Place, Part);
  Style := Part.Style;
end;

function OriginalsOf(Model: TSketchModel; Place: Integer; const Part: TAlongPart): TSketchPlaces;
begin
  Result := System.Copy(Model.Parts[Model.Places[Place].Part].Content.Places, 0,
    Part.Originals);
end;

function ChangeAlong(Model: TSketchModel; Place: Integer; const Style: TAlongStyle): Boolean;
var
  Part: TAlongPart;
  Content: TSketchContent;
begin
  Result := False;
  if not Remembered(Model, Place, Part) then Exit;
  Part.Style := Style;
  Content := Default(TSketchContent);
  Content.Places := Repeated(Model, OriginalsOf(Model, Place, Part), Part.Path, Style);
  if Content.Places = nil then Exit;
  Model.RemakePart(Place, Content, '', PartToText(Part));
  Result := True;
end;

function UndoAlong(Model: TSketchModel; Place: Integer): Boolean;
var
  Part: TAlongPart;
  Content: TSketchContent;
  I, N: Integer;
begin
  Result := Remembered(Model, Place, Part);
  if not Result then Exit;
  Content := Default(TSketchContent);
  Content.Places := OriginalsOf(Model, Place, Part);
  Content.Points := System.Copy(Part.Path.Points);
  N := Length(Content.Points);
  SetLength(Content.Edges, N - 1 + Ord(Part.Path.Closed));
  for I := 0 to High(Content.Edges) do
  begin
    Content.Edges[I] := Default(TSketchEdge);
    Content.Edges[I].A := I;
    Content.Edges[I].B := (I + 1) mod N;
    if I <= High(Part.Path.Curves) then Content.Edges[I].Curve := Part.Path.Curves[I];
  end;
  Model.MakeOwn(Place);
  Model.RemakePart(Place, Content, '');
  Model.SelectNone;
  Model.SelectPlace(Place, True);
  Model.ExplodeSelected;
end;

end.
