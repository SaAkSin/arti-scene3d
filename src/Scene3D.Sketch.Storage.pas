{ Saves and loads models. The files (.ask, those of Arti Sketch) are JSON:
    format  3. The numbers in it that are given as Base64 are little endian: 32 bits for
            whole numbers and doubles for the others.
    points  x, y, z in millimeters, in Base64
    edges   four whole numbers in Base64: from, to, what it is like, curve. From and to count
            the points from 0. What it is like is the sum of 1 for soft, 2 for smooth and 4
            for hidden.
    faces   in Base64, for each one: the normal, the material at the front and at the back
            from 0 or -1, and a sum of 1 for hidden, 2 with a map for the front, 4 with one
            for the back, 8 when it throws no shadow, 16 when none is seen on it, 32 when the
            picture at the front is projected and 64 for the one at the back. Then come the
            maps of twelve numbers (see TTextureMap), the number of outlines, and for each
            outline the number of its points and the points. The holes follow the outline
            of the face.
    places  parts that are placed: definition, matrix (the three rows of a turn, and the
            place), and only where they have one name, material, hidden and tag, no cast and
            no receive as for a face, locked, and as
            hidden in the scenes that hide it, from 1 in their order. Guides, dimensions and
            sections have the last one, too.
    edge tags, face tags  only where there are some: the tag of each one from 0 or -1, as
            whole numbers in Base64
    edge scenes, face scenes  the scenes that hide edges and faces, only where there are
            hidden ones: the edge from 0 and the scene from 1, one after the other, as whole
            numbers in Base64. In a file without them the hidden ones are so in all scenes.
    guides  lines to draw by, only where there are some: from and to as vectors, which are
            the same for a point, endless, hidden, tag
    dimensions  only where there are some: kind as length, radius, diameter or label, from,
            to, and the way to the line or the text as vectors, axis as a vector when a length
            is only measured along it, text, hidden, tag. A label has the same point in from
            and to.
    definitions  the parts: name, group, turns, letters as the text that
            Scene3D.Sketch.Letters makes of a style, copies as the one that
            Scene3D.Sketch.Along makes of things along a path, and points, edges, faces, places,
            guides and dimensions as above
    materials  name, color as red, green, blue, opacity, and with a picture its file as image
            in Base64, width and height in millimeters, recolor as shift or tint, and average
            as a color when the picture counts as another one than it has on average
    tags    name, hidden, line as the pattern of its edges, and folder from 0
    tag folders  name, hidden, closed in lists, and the folder around it from 0
    view    how it is shown: style, shadows and camera. The names in them are those of the
            fields in Scene3D.Sketch.Look.pas, and what is missing has its default. Colors are red,
            green, blue.
    pictures  the files of those in the styles, in Base64, which count them from 0
    scenes  in their order: name, style, shadows and camera as in view, as hidden the tags
            that are hidden, from 0, as hidden folders the same for them, and hides when it
            knows which objects are hidden. The list leaves names what it does not touch when it
            is shown: camera, objects, tags, section, style, shadows.
            A scene that the tour leaves out has skip, and move time and stay time are there when
            they are its own, in seconds. One that is matched to a photo has match: name, the
            number of the picture, grid as inside, above or outside, planes as a list of red
            green, red blue and green blue, spacing, and as bars both ends of the four of them, X
            and Y one after the other as in TMatchPoint. Without bars they follow from the camera.
    hatches  the patterns for what is cut, once each: name, color, scale as two numbers, turn in
            degrees, lines as lists of angle, x, y, along, across, and pieces and gaps in turns,
            and the file of a picture as image in Base64. Places, sections, materials and styles
            have as hatch the number of theirs from 0. A style with only hatch gives its own one
            to everything.
    title, about  a name and what the model is for, only where there are any
    axes    where the axes are, only when they were moved: origin, and the directions red and
            green as vectors
    tour    how the scenes follow each other, only when it is not the usual way: moves, loops,
            and move time and stay time in seconds
    units   how lengths are written: format as decimal, architectural, engineering or
            fractional, unit as mm, cm, m, in or ft, precision, and bare without the unit
    sections  planes that cut, only where there are some: number, name, symbol, origin, normal
            to the side that stays, hidden, tag. As section a view and a scene have the number of
            the one that cuts.
    drawings  plans to be traced: name, width and height in their own unit, origin, across
            and up as vectors, hidden, and either the file of a picture as image or lines and
            centers, all three in Base64. A line is x1, y1, x2, y2 as doubles and 1 as a
            32-bit number when it is part of a curve. A center is x, y as doubles. The list
            texts is only there for CAD files with texts. Each has the fields of TDrawingText
            in their order.
  The formats 1 and 2 had the model in lists of numbers and no parts and materials. }
unit Scene3D.Sketch.Storage;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Classes, Math, fpjson, jsonparser, Scene3D.Geometry, Scene3D.Sketch.Model,
  Scene3D.Sketch.Drawing, Scene3D.Sketch.Look, Scene3D.Sketch.Notes, Scene3D.Sketch.Section,
  Scene3D.Sketch.Units, Scene3D.Sketch.Hatch;

{ How units are in a file }
function UnitsData(const Units: TSketchUnits): TJSONObject;
function UnitsFrom(Source: TJSONObject): TSketchUnits;
procedure SaveSketch(Model: TSketchModel; const FileName: string);
{ Replaces the model. When the file cannot be read, it raises ESketchError and leaves the
  model as it is. }
procedure LoadSketch(Model: TSketchModel; const FileName: string); overload;
{ The same from something else than a file. What raises is not for the user then. }
procedure LoadSketch(Model: TSketchModel; Stream: TStream); overload;

implementation

uses
  Scene3D.Sketch.Files;

const
  FileFormat = 3;
  { The first one with lists of bytes }
  PackedFormat = 3;
  ScenePartNames: array[TScenePart] of string = ('camera', 'objects', 'tags', 'section', 'style',
    'shadows', 'axes');
  { Pictures of lines in one style }
  MostStrokes = 256;
  SoftEdge = 1;
  SmoothEdge = 2;
  HiddenEdge = 4;
  HiddenFace = 1;
  FrontMapped = 2;
  BackMapped = 4;
  CastsNone = 8;
  ReceivesNone = 16;
  FrontProjects = 32;
  BackProjects = 64;
  Recolors: array[TRecolor] of string = ('', 'shift', 'tint');
  SizeEnds: array[TSizeEnds] of string = ('arrow', 'open arrow', 'slash', 'dot', 'none');
  LinePatterns: array[TLinePattern] of string = ('solid', 'dotted', 'dashed', 'short dash',
    'dash', 'dot', 'dash dot', 'dash double-dot', 'dash triple-dot', 'double-dash dot',
    'double-dash double-dot', 'double-dash triple-dot', 'long-dash dash',
    'long-dash double-dash');
  SizeKinds: array[TSizeKind] of string = ('length', 'radius', 'diameter', 'label');
  UnitFormats: array[TUnitFormat] of string = ('decimal', 'architectural', 'engineering',
    'fractional');
  LengthUnits: array[TLengthUnit] of string = ('mm', 'cm', 'm', 'in', 'ft', 'yd');
  SpaceUnits: array[TSpaceUnit] of string = ('', 'mm', 'cm', 'm', 'in', 'ft', 'yd');
  MarkLayouts: array[TMarkLayout] of string = ('stretch', 'tile', 'place',
    'frame');
  MatchGrids: array[TMatchGrid] of string = ('inside', 'above', 'outside');
  MatchPlanes: array[TMatchPlane] of string = ('red green', 'red blue', 'green blue');
  FaceStyles: array[TFaceStyle] of string = ('wire', 'hidden', 'shaded', 'textured', 'mono',
    'real');

type
  { Bytes that are written and read one number after the other }
  TPacker = record
    Data: TBytes;
    Count, Place: Integer;
    procedure Put(const Value; Size: Integer);
    procedure PutInt(Value: LongInt);
    procedure PutNumber(Value: Double);
    procedure Take(out Value; Size: Integer);
    function TakeInt: LongInt;
    function TakeNumber: Double;
    function Text: string;
  end;

function UnitsData(const Units: TSketchUnits): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('format', UnitFormats[Units.Format]);
  Result.Add('unit', LengthUnits[Units.LengthUnit]);
  Result.Add('precision', Units.Precision);
  if Units.Bare then Result.Add('bare', True);
  if Units.AreaUnit <> suLength then
  begin
    Result.Add('area', SpaceUnits[Units.AreaUnit]);
    Result.Add('area precision', Units.AreaPrecision);
  end;
  if Units.VolumeUnit <> suLength then
  begin
    Result.Add('volume', SpaceUnits[Units.VolumeUnit]);
    Result.Add('volume precision', Units.VolumePrecision);
  end;
  if Units.AnglePrecision <> 1 then Result.Add('angle precision', Units.AnglePrecision);
end;

function UnitsFrom(Source: TJSONObject): TSketchUnits;
var
  Kind: TUnitFormat;
  Name: TLengthUnit;

  function Digits(const Field: string; Usual: Integer): Integer;
  begin
    Result := EnsureRange(Source.Get(Field, Usual), 0, MostPrecision);
  end;

  function Space(const Field: string): TSpaceUnit;
  begin
    for Result := High(TSpaceUnit) downto suMillimeter do
      if Source.Get(Field, '') = SpaceUnits[Result] then Exit;
    Result := suLength;
  end;

begin
  Result := Millimeters;
  for Kind := Low(TUnitFormat) to High(TUnitFormat) do
    if Source.Get('format', '') = UnitFormats[Kind] then Result.Format := Kind;
  for Name := Low(TLengthUnit) to High(TLengthUnit) do
    if Source.Get('unit', '') = LengthUnits[Name] then Result.LengthUnit := Name;
  Result.Precision := Digits('precision', 1);
  Result.Bare := Source.Get('bare', False);
  Result.AreaUnit := Space('area');
  Result.VolumeUnit := Space('volume');
  Result.AreaPrecision := Digits('area precision', 2);
  Result.VolumePrecision := Digits('volume precision', 2);
  Result.AnglePrecision := Digits('angle precision', 1);
end;

procedure TPacker.Put(const Value; Size: Integer);
begin
  if Count + Size > Length(Data) then
    SetLength(Data, Max(256, (Count + Size) * 2));
  Move(Value, Data[Count], Size);
  Inc(Count, Size);
end;

procedure TPacker.PutInt(Value: LongInt);
begin
  Value := NtoLE(Value);
  Put(Value, SizeOf(Value));
end;

procedure TPacker.PutNumber(Value: Double);
begin
  Put(Value, SizeOf(Value));
end;

procedure TPacker.Take(out Value; Size: Integer);
begin
  if Place + Size > Count then
    raise ESketchError.Create('a list ends too early');
  Move(Data[Place], Value, Size);
  Inc(Place, Size);
end;

function TPacker.TakeInt: LongInt;
begin
  Take(Result, SizeOf(Result));
  Result := LEtoN(Result);
end;

function TPacker.TakeNumber: Double;
begin
  Take(Result, SizeOf(Result));
  if IsNan(Result) or (Abs(Result) > 1e15) then
    raise ESketchError.Create('a number is too large');
end;

{ The Base64 of the RTL goes through a stream byte by byte, which takes long for a large
  model. }
function Pack(Data: PByte; Count: Integer): string;
const
  Letters: array[0..63] of AnsiChar =
    'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
var
  I, Rest, All: Integer;
  Target: PAnsiChar;
begin
  Result := '';
  if Count = 0 then Exit;
  SetLength(Result, (Count + 2) div 3 * 4);
  Target := @Result[1];
  I := 0;
  while I < Count do
  begin
    Rest := Count - I;
    All := Data[I] shl 16;
    if Rest > 1 then All := All or Data[I + 1] shl 8;
    if Rest > 2 then All := All or Data[I + 2];
    Target[0] := Letters[All shr 18];
    Target[1] := Letters[All shr 12 and 63];
    Target[2] := '=';
    Target[3] := '=';
    if Rest > 1 then Target[2] := Letters[All shr 6 and 63];
    if Rest > 2 then Target[3] := Letters[All and 63];
    Inc(Target, 4);
    Inc(I, 3);
  end;
end;

function Unpack(const Text: string): TBytes;
var
  Values: array[AnsiChar] of ShortInt;
  I, All, Bits, Count: Integer;
  C: AnsiChar;
begin
  FillChar(Values, SizeOf(Values), $FF);
  for C := 'A' to 'Z' do Values[C] := Ord(C) - Ord('A');
  for C := 'a' to 'z' do Values[C] := Ord(C) - Ord('a') + 26;
  for C := '0' to '9' do Values[C] := Ord(C) - Ord('0') + 52;
  Values['+'] := 62;
  Values['/'] := 63;
  Result := nil;
  SetLength(Result, Length(Text) div 4 * 3 + 3);
  All := 0;
  Bits := 0;
  Count := 0;
  for I := 1 to Length(Text) do
  begin
    if Text[I] = '=' then Break;
    if Values[Text[I]] < 0 then
      raise ESketchError.Create('a list has a wrong letter');
    All := (All shl 6 or Values[Text[I]]) and $FFFFFF;
    Inc(Bits, 6);
    if Bits < 8 then Continue;
    Dec(Bits, 8);
    Result[Count] := All shr Bits and $FF;
    Inc(Count);
  end;
  SetLength(Result, Count);
end;

function TPacker.Text: string;
begin
  Result := Pack(PByte(Data), Count);
end;

function VectorData(const P: TVector3): TJSONArray;
begin
  Result := TJSONArray.Create([P.X, P.Y, P.Z]);
end;

{ The usual ones have nothing in it. }
function AxesData(const Axes: TPlace3): TJSONObject;
begin
  Result := TJSONObject.Create;
  if Length3(Axes.X) = 0 then Exit;
  Result.Add('origin', VectorData(Axes.Origin));
  Result.Add('red', VectorData(Axes.X));
  Result.Add('green', VectorData(Axes.Y));
end;

function NumbersData(const Numbers: TArray<Integer>): TJSONArray;
var
  I: Integer;
begin
  Result := TJSONArray.Create;
  for I := 0 to High(Numbers) do
    Result.Add(Numbers[I]);
end;

function TextData(const Text: TDrawingText): TJSONArray;
begin
  Result := TJSONArray.Create([Text.Text, Text.X, Text.Y, Text.AcrossX, Text.AcrossY,
    Text.UpX, Text.UpY, Ord(Text.Align), Ord(Text.Stand), Text.Wrap, Text.Spacing]);
end;

function DrawingData(const Drawing: TSketchDrawing): TJSONObject;
var
  Texts: TJSONArray;
  I: Integer;
begin
  Result := TJSONObject.Create;
  Result.Add('name', Drawing.Name);
  Result.Add('width', Drawing.Width);
  Result.Add('height', Drawing.Height);
  Result.Add('origin', VectorData(Drawing.Origin));
  Result.Add('across', VectorData(Drawing.Across));
  Result.Add('up', VectorData(Drawing.Up));
  Result.Add('hidden', Drawing.Hidden);
  if Drawing.Image <> nil then
    Result.Add('image', Pack(@Drawing.Image[0], Length(Drawing.Image)))
  else
  begin
    Result.Add('lines', Pack(Pointer(Drawing.Lines),
      Length(Drawing.Lines) * SizeOf(TDrawingLine)));
    Result.Add('centers', Pack(Pointer(Drawing.Centers),
      Length(Drawing.Centers) * SizeOf(TDrawingPoint)));
    if Drawing.Texts <> nil then
    begin
      Texts := TJSONArray.Create;
      Result.Add('texts', Texts);
      for I := 0 to High(Drawing.Texts) do
        Texts.Add(TextData(Drawing.Texts[I]));
    end;
  end;
end;

{ Where the scenes with these numbers are in their list, from 1 }
procedure AddScenes(Target: TJSONObject; const Numbers: TArray<Integer>;
  const Scenes: TSketchScenes);
var
  List: TJSONArray;
  I, J: Integer;
begin
  if Numbers = nil then Exit;
  List := TJSONArray.Create;
  for I := 0 to High(Scenes) do
    for J := 0 to High(Numbers) do
      if Scenes[I].Number = Numbers[J] then List.Add(I + 1);
  if List.Count > 0 then
    Target.Add('hidden in', List)
  else
    List.Free;
end;

{ Adds which scenes hide an edge or a face }
procedure PutScenes(var Bytes: TPacker; Index: Integer; const Numbers: TArray<Integer>;
  const Scenes: TSketchScenes);
var
  I, J: Integer;
begin
  if Numbers = nil then Exit;
  for I := 0 to High(Scenes) do
    for J := 0 to High(Numbers) do
      if Scenes[I].Number = Numbers[J] then
      begin
        Bytes.PutInt(Index);
        Bytes.PutInt(I + 1);
      end;
end;

procedure AddFont(Target: TJSONObject; const Font: TNoteFont);
var
  Item: TJSONObject;
begin
  if (Font.Name = '') and (Font.Points = 0) and (Font.Height = 0) and not Font.Bold and
    not Font.Italic then Exit;
  Item := TJSONObject.Create;
  Target.Add('font', Item);
  if Font.Name <> '' then Item.Add('name', Font.Name);
  if Font.Points > 0 then Item.Add('points', Font.Points);
  if Font.Bold then Item.Add('bold', True);
  if Font.Italic then Item.Add('italic', True);
  if Font.Height > 0 then Item.Add('height', Font.Height);
end;

procedure AddHatch(Target: TJSONObject; const Hatch, All: TSketchHatches);
var
  I: Integer;
begin
  if Hatch = nil then Exit;
  for I := 0 to High(All) do
    if SameHatch(All[I], Hatch[0]) then
    begin
      Target.Add('hatch', I);
      Exit;
    end;
end;

procedure AddContent(Target: TJSONObject; const Content: TSketchContent;
  const Scenes: TSketchScenes; const Hatches: TSketchHatches);
var
  Bytes: TPacker;
  Places: TJSONArray;
  Item: TJSONObject;
  I, J, K, Kind: Integer;
  Any: Boolean;
begin
  Bytes := Default(TPacker);
  for I := 0 to High(Content.Points) do
  begin
    Bytes.PutNumber(Content.Points[I].X);
    Bytes.PutNumber(Content.Points[I].Y);
    Bytes.PutNumber(Content.Points[I].Z);
  end;
  Target.Add('points', Bytes.Text);
  Bytes := Default(TPacker);
  for I := 0 to High(Content.Edges) do
    with Content.Edges[I] do
    begin
      Bytes.PutInt(A);
      Bytes.PutInt(B);
      Bytes.PutInt(Ord(Soft) * SoftEdge + Ord(Smooth) * SmoothEdge + Ord(Hidden) * HiddenEdge);
      Bytes.PutInt(Curve);
    end;
  Target.Add('edges', Bytes.Text);
  Bytes := Default(TPacker);
  for I := 0 to High(Content.Faces) do
    with Content.Faces[I] do
    begin
      Bytes.PutNumber(Normal.X);
      Bytes.PutNumber(Normal.Y);
      Bytes.PutNumber(Normal.Z);
      Bytes.PutInt(Paint.Front - 1);
      Bytes.PutInt(Paint.Back - 1);
      Kind := Ord(Hidden) * HiddenFace;
      if Paint.FrontMap <> nil then Kind := Kind or FrontMapped;
      if Paint.BackMap <> nil then Kind := Kind or BackMapped;
      if Paint.NoCast then Kind := Kind or CastsNone;
      if Paint.NoReceive then Kind := Kind or ReceivesNone;
      if Paint.FrontProjected then Kind := Kind or FrontProjects;
      if Paint.BackProjected then Kind := Kind or BackProjects;
      Bytes.PutInt(Kind);
      for J := 0 to High(Paint.FrontMap) do
        Bytes.PutNumber(Paint.FrontMap[J]);
      for J := 0 to High(Paint.BackMap) do
        Bytes.PutNumber(Paint.BackMap[J]);
      Bytes.PutInt(Length(Loops));
      for J := 0 to High(Loops) do
      begin
        Bytes.PutInt(Length(Loops[J]));
        for K := 0 to High(Loops[J]) do
          Bytes.PutInt(Loops[J][K]);
      end;
    end;
  Target.Add('faces', Bytes.Text);
  Bytes := Default(TPacker);
  Any := False;
  for I := 0 to High(Content.Edges) do
  begin
    Bytes.PutInt(Content.Edges[I].Tag - 1);
    Any := Any or (Content.Edges[I].Tag > 0);
  end;
  if Any then Target.Add('edge tags', Bytes.Text);
  Bytes := Default(TPacker);
  Any := False;
  for I := 0 to High(Content.Edges) do
  begin
    Bytes.PutInt(Content.Edges[I].Paint - 1);
    Any := Any or (Content.Edges[I].Paint > 0);
  end;
  if Any then Target.Add('edge materials', Bytes.Text);
  Bytes := Default(TPacker);
  Any := False;
  for I := 0 to High(Content.Edges) do
  begin
    Any := Any or Content.Edges[I].Hidden;
    PutScenes(Bytes, I, Content.Edges[I].HiddenIn, Scenes);
  end;
  if (Scenes <> nil) and (Any or (Bytes.Count > 0)) then Target.Add('edge scenes', Bytes.Text);
  Bytes := Default(TPacker);
  Any := False;
  for I := 0 to High(Content.Faces) do
  begin
    Any := Any or Content.Faces[I].Hidden;
    PutScenes(Bytes, I, Content.Faces[I].HiddenIn, Scenes);
  end;
  if (Scenes <> nil) and (Any or (Bytes.Count > 0)) then Target.Add('face scenes', Bytes.Text);
  Bytes := Default(TPacker);
  Any := False;
  for I := 0 to High(Content.Faces) do
  begin
    Bytes.PutInt(Content.Faces[I].Paint.Tag - 1);
    Any := Any or (Content.Faces[I].Paint.Tag > 0);
  end;
  if Any then Target.Add('face tags', Bytes.Text);
  Places := TJSONArray.Create;
  Target.Add('places', Places);
  for I := 0 to High(Content.Places) do
    with Content.Places[I] do
    begin
      Item := TJSONObject.Create;
      Places.Add(Item);
      Item.Add('definition', Part);
      Item.Add('matrix', TJSONArray.Create([Place.X.X, Place.Y.X, Place.Z.X, Place.X.Y,
        Place.Y.Y, Place.Z.Y, Place.X.Z, Place.Y.Z, Place.Z.Z, Place.Origin.X, Place.Origin.Y,
        Place.Origin.Z]));
      if Name <> '' then Item.Add('name', Name);
      if Paint > 0 then Item.Add('material', Paint - 1);
      if Hidden then Item.Add('hidden', True);
      if Tag > 0 then Item.Add('tag', Tag - 1);
      if NoCast then Item.Add('no cast', True);
      if NoReceive then Item.Add('no receive', True);
      if Locked then Item.Add('locked', True);
      AddHatch(Item, Hatch, Hatches);
      AddScenes(Item, HiddenIn, Scenes);
    end;
  if Content.Sections <> nil then
  begin
    Places := TJSONArray.Create;
    Target.Add('sections', Places);
    for I := 0 to High(Content.Sections) do
      with Content.Sections[I] do
      begin
        Item := TJSONObject.Create;
        Places.Add(Item);
        Item.Add('number', Number);
        Item.Add('name', Name);
        Item.Add('symbol', Symbol);
        Item.Add('origin', VectorData(Origin));
        Item.Add('normal', VectorData(Normal));
        if Hidden then Item.Add('hidden', True);
        if Tag > 0 then Item.Add('tag', Tag - 1);
        AddHatch(Item, Hatch, Hatches);
        AddScenes(Item, HiddenIn, Scenes);
      end;
  end;
  if Content.Guides <> nil then
  begin
    Places := TJSONArray.Create;
    Target.Add('guides', Places);
    for I := 0 to High(Content.Guides) do
      with Content.Guides[I] do
      begin
        Item := TJSONObject.Create;
        Places.Add(Item);
        Item.Add('from', VectorData(A));
        Item.Add('to', VectorData(B));
        if Endless then Item.Add('endless', True);
        if Plain then Item.Add('no point', True);
        if Dotted then Item.Add('dotted', True);
        if Hidden then Item.Add('hidden', True);
        if Tag > 0 then Item.Add('tag', Tag - 1);
        AddScenes(Item, HiddenIn, Scenes);
      end;
  end;
  if Content.Sizes = nil then Exit;
  Places := TJSONArray.Create;
  Target.Add('dimensions', Places);
  for I := 0 to High(Content.Sizes) do
    with Content.Sizes[I] do
    begin
      Item := TJSONObject.Create;
      Places.Add(Item);
      Item.Add('kind', SizeKinds[Kind]);
      if Fixed then
        Item.Add('at', TJSONArray.Create([FixedX, FixedY]))
      else
      begin
        Item.Add('from', VectorData(A));
        Item.Add('to', VectorData(B));
        Item.Add('way', VectorData(Way));
      end;
      if Length3(Axis) > 0.5 then Item.Add('axis', VectorData(Axis));
      if Text <> '' then Item.Add('text', Text);
      if Along then Item.Add('along', True);
      AddFont(Item, Font);
      if Paint > 0 then Item.Add('material', Paint - 1);
      if Ends <> seArrow then Item.Add('ends', SizeEnds[Ends]);
      if Hidden then Item.Add('hidden', True);
      if Tag > 0 then Item.Add('tag', Tag - 1);
      AddScenes(Item, HiddenIn, Scenes);
    end;
end;

function ColorData(Color: LongWord): TJSONArray;
begin
  Result := TJSONArray.Create([Integer(Color and $FF), Integer(Color shr 8 and $FF),
    Integer(Color shr 16 and $FF)]);
end;

function HatchData(const Hatch: TSketchHatch): TJSONObject;
var
  List, Line: TJSONArray;
  I, J: Integer;
begin
  Result := TJSONObject.Create;
  Result.Add('name', Hatch.Name);
  Result.Add('color', ColorData(Hatch.Color));
  Result.Add('scale', TJSONArray.Create([Hatch.ScaleX, Hatch.ScaleY]));
  if Hatch.Angle <> 0 then Result.Add('turn', Hatch.Angle);
  if Hatch.Image <> nil then
    Result.Add('image', Pack(@Hatch.Image[0], Length(Hatch.Image)));
  if Hatch.Lines = nil then Exit;
  List := TJSONArray.Create;
  Result.Add('lines', List);
  for I := 0 to High(Hatch.Lines) do
    with Hatch.Lines[I] do
    begin
      Line := TJSONArray.Create([Angle, X, Y, Along, Across]);
      List.Add(Line);
      for J := 0 to High(Dashes) do
        Line.Add(Dashes[J]);
    end;
end;

function MaterialData(const Material: TSketchMaterial; const Hatches: TSketchHatches): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('name', Material.Name);
  Result.Add('color', TJSONArray.Create([Integer(Material.Color and $FF),
    Integer(Material.Color shr 8 and $FF), Integer(Material.Color shr 16 and $FF)]));
  Result.Add('opacity', Material.Opacity);
  if Material.Metal > 0 then Result.Add('metal', Material.Metal);
  if Material.Rough > 0 then Result.Add('rough', Material.Rough);
  AddHatch(Result, Material.Hatch, Hatches);
  if Material.Image = nil then Exit;
  Result.Add('width', Material.Width);
  Result.Add('height', Material.Height);
  Result.Add('image', Pack(@Material.Image[0], Length(Material.Image)));
  if Material.Recolor <> rcNone then
    Result.Add('recolor', Recolors[Material.Recolor]);
  if (Material.Recolor <> rcNone) and (Material.Average <> 0) then
    Result.Add('average', ColorData(Material.Average));
end;

type
  TPictureList = array of TBytes;

function PictureOf(const Image: TBytes; var Pictures: TPictureList): Integer;
begin
  for Result := 0 to High(Pictures) do
    if Pointer(Pictures[Result]) = Pointer(Image) then Exit;
  Result := Length(Pictures);
  SetLength(Pictures, Result + 1);
  Pictures[Result] := Image;
end;

procedure AddMatch(Target: TJSONObject; const Match: TSceneMatch; var Pictures: TPictureList);
var
  Item: TJSONObject;
  List: TJSONArray;
  Plane: TMatchPlane;
  I, J: Integer;
begin
  if Match.Image = nil then Exit;
  Item := TJSONObject.Create;
  Target.Add('match', Item);
  Item.Add('name', Match.Name);
  Item.Add('picture', PictureOf(Match.Image, Pictures));
  Item.Add('grid', MatchGrids[Match.Grid]);
  List := TJSONArray.Create;
  Item.Add('planes', List);
  for Plane in Match.Planes do
    List.Add(MatchPlanes[Plane]);
  Item.Add('spacing', Match.Spacing);
  if not Match.HasBars then Exit;
  List := TJSONArray.Create;
  Item.Add('bars', List);
  for I := 0 to High(Match.Bars) do
    for J := 0 to 1 do
    begin
      List.Add(Match.Bars[I][J].X);
      List.Add(Match.Bars[I][J].Y);
    end;
end;

{ Adds style, shadows and camera. The styles of several scenes can have the same picture,
  which is in the file only once. }
procedure AddView(Target: TJSONObject; const View: TSketchView; var Pictures: TPictureList;
  const Hatches: TSketchHatches);
var
  Item, Part: TJSONObject;
  List: TJSONArray;
  I: Integer;
begin
  Item := TJSONObject.Create;
  Target.Add('style', Item);
  with View.Style do
  begin
    Item.Add('faces', FaceStyles[Faces]);
    Item.Add('xray', XRay);
    Item.Add('edges', Edges);
    Item.Add('profiles', Profiles);
    Item.Add('profile width', ProfileWidth);
    if Extensions > 0 then Item.Add('extensions', Extensions);
    if Ends > 0 then Item.Add('ends', Ends);
    if Strokes.Items <> nil then
    begin
      Part := TJSONObject.Create;
      Item.Add('strokes', Part);
      Part.Add('name', Strokes.Name);
      Part.Add('width', Strokes.Width);
      Part.Add('least', Strokes.Least);
      Part.Add('full', Strokes.Full);
      List := TJSONArray.Create;
      Part.Add('pictures', List);
      for I := 0 to High(Strokes.Items) do
        List.Add(TJSONArray.Create([Strokes.Items[I].Long, PictureOf(Strokes.Items[I].Image,
          Pictures)]));
    end;
    if NearWidth > 0 then Item.Add('near width', NearWidth);
    if ByTag then Item.Add('by tag', True);
    if EdgeColors = ecAxis then Item.Add('axis edges', True);
    if EdgeColors = ecMaterial then Item.Add('material edges', True);
    if HiddenEdges then Item.Add('hidden edges', True);
    if HiddenObjects then Item.Add('hidden objects', True);
    if HideRest then Item.Add('hide rest', True);
    if HideAlike then Item.Add('hide alike', True);
    if RestColor <> DefaultStyle.RestColor then Item.Add('rest color', RestColor);
    if AlikeColor <> DefaultStyle.AlikeColor then Item.Add('alike color', AlikeColor);
    Item.Add('sky', Sky);
    if SkyPicture <> nil then
    begin
      Item.Add('sky picture', PictureOf(SkyPicture, Pictures));
      if SkyTurn <> 0 then Item.Add('sky turn', SkyTurn);
      if SkyUse <> suBoth then Item.Add('sky use', Ord(SkyUse));
      if SkyPower <> 1 then Item.Add('sky power', SkyPower);
      if LightPower <> 1 then Item.Add('light power', LightPower);
      if SunInSky then Item.Add('sun in sky', TJSONArray.Create([SunAcross, SunUp]));
    end;
    Item.Add('axes', Axes);
    Item.Add('ground', Ground);
    Item.Add('guides', Guides);
    Item.Add('sections', Sections);
    Item.Add('cuts', Cuts);
    Item.Add('cut fill', CutFill);
    AddHatch(Item, Hatch, Hatches);
    if OnlyHatch then Item.Add('only hatch', True);
    Item.Add('cut color', ColorData(CutColor));
    Item.Add('front color', ColorData(FrontColor));
    Item.Add('back color', ColorData(BackColor));
    Item.Add('edge color', ColorData(EdgeColor));
    Item.Add('sky color', ColorData(SkyColor));
    Item.Add('ground color', ColorData(GroundColor));
    Item.Add('cut line color', ColorData(CutLineColor));
    Item.Add('guide color', ColorData(GuideColor));
    Item.Add('cut width', CutWidth);
    Item.Add('ground haze', GroundHaze);
    Part := TJSONObject.Create;
    Item.Add('fog', Part);
    Part.Add('shown', Fog.Shown);
    if Fog.OwnColor then Part.Add('color', ColorData(Fog.Color));
    if Fog.First >= 0 then Part.Add('first', Fog.First);
    if Fog.Last >= 0 then Part.Add('last', Fog.Last);
    Part := TJSONObject.Create;
    Item.Add('corners', Part);
    Part.Add('shown', Corners.Shown);
    Part.Add('distance', Corners.Distance);
    Part.Add('strength', Corners.Strength);
    List := TJSONArray.Create;
    Item.Add('marks', List);
    for I := 0 to High(Marks) do
    begin
      Part := TJSONObject.Create;
      List.Add(Part);
      Part.Add('name', Marks[I].Name);
      Part.Add('picture', PictureOf(Marks[I].Image, Pictures));
      Part.Add('behind', Marks[I].Behind);
      Part.Add('layout', MarkLayouts[Marks[I].Layout]);
      if Marks[I].KeepShape then Part.Add('keep shape', True);
      Part.Add('position', Marks[I].Position);
      Part.Add('scale', Marks[I].Scale);
      Part.Add('opacity', Marks[I].Opacity);
    end;
  end;
  Item := TJSONObject.Create;
  Target.Add('shadows', Item);
  with View.Shadows do
  begin
    Item.Add('shown', Shown);
    Item.Add('on faces', OnFaces);
    Item.Add('on ground', OnGround);
    Item.Add('day', Day);
    Item.Add('minutes', Minutes);
    Item.Add('zone', Zone);
    Item.Add('latitude', Latitude);
    Item.Add('longitude', Longitude);
    if North <> 0 then Item.Add('north', North);
    Item.Add('light', Light);
    Item.Add('dark', Dark);
    if Shades then Item.Add('shades', True);
  end;
  { Most often it is only one. }
  if Length(View.Cutting) = 1 then
    Target.Add('section', View.Cutting[0])
  else if View.Cutting <> nil then
    Target.Add('section', NumbersData(View.Cutting));
  if not View.Camera.Known then Exit;
  Item := TJSONObject.Create;
  Target.Add('camera', Item);
  with View.Camera do
  begin
    Item.Add('eye', TJSONArray.Create([Eye.X, Eye.Y, Eye.Z]));
    Item.Add('target', TJSONArray.Create([Target.X, Target.Y, Target.Z]));
    if Length3(Up) > 0 then Item.Add('up', TJSONArray.Create([Up.X, Up.Y, Up.Z]));
    Item.Add('angle', FieldOfView);
    if Parallel then Item.Add('parallel', True);
    if Parallel and HasFront then Item.Add('front', Front);
    if Ratio > 0 then Item.Add('ratio', Ratio);
    if ShiftScale > 0 then
    begin
      Item.Add('scale', ShiftScale);
      Item.Add('shift', TJSONArray.Create([ShiftX, ShiftY]));
    end;
  end;
end;

{ They count from 1 here and from 0 in the file. }
procedure AddNumbers(Target: TJSONObject; const Name: string; const Numbers: TArray<Integer>);
var
  List: TJSONArray;
  I: Integer;
begin
  if Numbers = nil then Exit;
  List := TJSONArray.Create;
  Target.Add(Name, List);
  for I := 0 to High(Numbers) do
    List.Add(Numbers[I] - 1);
end;

procedure SaveSketch(Model: TSketchModel; const FileName: string);
var
  Root, Item: TJSONObject;
  List: TJSONArray;
  Stream: TFileStream;
  Text: string;
  State: TSketchState;
  Content: TSketchContent;
  Pictures: TPictureList;
  Hatches: TSketchHatches;
  Names: TJSONArray;
  Part: TScenePart;
  I: Integer;
begin
  Pictures := nil;
  { What is open belongs to the model, too. }
  State := Model.Whole;
  Hatches := HatchesOf(State);
  Root := TJSONObject.Create;
  try
    Root.Add('format', FileFormat);
    if State.About.Title <> '' then Root.Add('title', State.About.Title);
    if State.About.Text <> '' then Root.Add('about', State.About.Text);
    if State.NoFigure then
      Root.Add('figure', False);
    if Length3(State.Axes.X) > 0 then Root.Add('axes', AxesData(State.Axes));
    if not SameUnits(State.Units, Millimeters) then
      Root.Add('units', UnitsData(State.Units));
    with State.Tour do
      if (Moves <> DefaultTour.Moves) or (Loops <> DefaultTour.Loops) or
        (MoveTime <> DefaultTour.MoveTime) or (StayTime <> DefaultTour.StayTime) then
      begin
        Item := TJSONObject.Create;
        Root.Add('tour', Item);
        Item.Add('moves', Moves);
        Item.Add('loops', Loops);
        Item.Add('move time', MoveTime);
        Item.Add('stay time', StayTime);
      end;
    if Hatches <> nil then
    begin
      List := TJSONArray.Create;
      Root.Add('hatches', List);
      for I := 0 to High(Hatches) do
        List.Add(HatchData(Hatches[I]));
    end;
    if State.Materials <> nil then
    begin
      List := TJSONArray.Create;
      Root.Add('materials', List);
      for I := 0 to High(State.Materials) do
        List.Add(MaterialData(State.Materials[I], Hatches));
    end;
    if State.Tags <> nil then
    begin
      List := TJSONArray.Create;
      Root.Add('tags', List);
      for I := 0 to High(State.Tags) do
      begin
        Item := TJSONObject.Create;
        List.Add(Item);
        Item.Add('name', State.Tags[I].Name);
        Item.Add('color', ColorData(State.Tags[I].Color));
        if State.Tags[I].Hidden then Item.Add('hidden', True);
        if State.Tags[I].Pattern <> lpSolid then
          Item.Add('line', LinePatterns[State.Tags[I].Pattern]);
        if State.Tags[I].Folder > 0 then Item.Add('folder', State.Tags[I].Folder - 1);
      end;
    end;
    Root.Add('untagged color', ColorData(State.UntaggedColor));
    if State.TagFolders <> nil then
    begin
      List := TJSONArray.Create;
      Root.Add('tag folders', List);
      for I := 0 to High(State.TagFolders) do
      begin
        Item := TJSONObject.Create;
        List.Add(Item);
        Item.Add('name', State.TagFolders[I].Name);
        if State.TagFolders[I].Hidden then Item.Add('hidden', True);
        if State.TagFolders[I].Closed then Item.Add('closed', True);
        if State.TagFolders[I].Folder > 0 then
          Item.Add('folder', State.TagFolders[I].Folder - 1);
      end;
    end;
    Item := TJSONObject.Create;
    Root.Add('view', Item);
    AddView(Item, State.View, Pictures, Hatches);
    if State.Scenes <> nil then
    begin
      List := TJSONArray.Create;
      Root.Add('scenes', List);
      for I := 0 to High(State.Scenes) do
      begin
        Item := TJSONObject.Create;
        List.Add(Item);
        Item.Add('name', State.Scenes[I].Name);
        AddView(Item, State.Scenes[I].View, Pictures, Hatches);
        AddMatch(Item, State.Scenes[I].Match, Pictures);
        if State.Scenes[I].Hides then Item.Add('hides', True);
        if State.Scenes[I].HasAxes then Item.Add('axes', AxesData(State.Scenes[I].Axes));
        if State.Scenes[I].Tour.Skipped then Item.Add('skip', True);
        if State.Scenes[I].Tour.OwnMove then
          Item.Add('move time', State.Scenes[I].Tour.MoveTime);
        if State.Scenes[I].Tour.OwnStay then
          Item.Add('stay time', State.Scenes[I].Tour.StayTime);
        if State.Scenes[I].Leaves <> [] then
        begin
          Names := TJSONArray.Create;
          Item.Add('leaves', Names);
          for Part in State.Scenes[I].Leaves do
            Names.Add(ScenePartNames[Part]);
        end;
        AddNumbers(Item, 'hidden', State.Scenes[I].HiddenTags);
        AddNumbers(Item, 'hidden folders', State.Scenes[I].HiddenFolders);
      end;
    end;
    if State.Parts <> nil then
    begin
      List := TJSONArray.Create;
      Root.Add('definitions', List);
      for I := 0 to High(State.Parts) do
      begin
        Item := TJSONObject.Create;
        List.Add(Item);
        Item.Add('name', State.Parts[I].Name);
        if State.Parts[I].IsGroup then Item.Add('group', True);
        if State.Parts[I].Turns then Item.Add('turns', True);
        if State.Parts[I].OwnShadow then Item.Add('own shadow', True);
        if State.Parts[I].Letters <> '' then Item.Add('letters', State.Parts[I].Letters);
        if State.Parts[I].Copies <> '' then Item.Add('copies', State.Parts[I].Copies);
        AddContent(Item, State.Parts[I].Content, State.Scenes, Hatches);
      end;
    end;
    Content.Points := State.Points;
    Content.Edges := State.Edges;
    Content.Faces := State.Faces;
    Content.Places := State.Places;
    Content.Guides := State.Guides;
    Content.Sizes := State.Sizes;
    Content.Sections := State.Sections;
    AddContent(Root, Content, State.Scenes, Hatches);
    if Length(State.Drawings) > 0 then
    begin
      List := TJSONArray.Create;
      Root.Add('drawings', List);
      for I := 0 to High(State.Drawings) do
        List.Add(DrawingData(State.Drawings[I]));
    end;
    if Pictures <> nil then
    begin
      List := TJSONArray.Create;
      Root.Add('pictures', List);
      for I := 0 to High(Pictures) do
        List.Add(Pack(PByte(Pictures[I]), Length(Pictures[I])));
    end;
    Text := Root.AsJSON;
  finally
    Root.Free;
  end;
  { The old file stays whole until the new one is. }
  try
    Stream := TFileStream.Create(FileName + '.new', fmCreate);
    try
      Stream.WriteBuffer(Text[1], Length(Text));
    finally
      Stream.Free;
    end;
    if not MoveOver(FileName + '.new', FileName) then
      raise ESketchError.Create('');
  except
    on E: Exception do
    begin
      DeleteFile(FileName + '.new');
      raise ESketchError.CreateFmt('%s 파일을 저장할 수 없습니다.', [FileName]);
    end;
  end;
end;

procedure LoadSketch(Model: TSketchModel; Stream: TStream);
var
  State: TSketchState;
  Data: TJSONData;
  Root, Item: TJSONObject;
  List, Row, Loops: TJSONArray;
  Content: TSketchContent;
  Pictures: TPictureList;
  Hatches: array of TSketchHatches;
  I, J, K, Version: Integer;
  Pattern: TLinePattern;

  procedure Fail(const Why: string);
  begin
    raise ESketchError.Create(Why);
  end;

  function ReadVector(Source: TJSONArray): TVector3;
  begin
    if Source.Count <> 3 then Fail('a point needs three numbers');
    Result := Vector3(Source.Floats[0], Source.Floats[1], Source.Floats[2]);
    if IsNan(Result.X + Result.Y + Result.Z) or IsInfinite(Result.X + Result.Y + Result.Z) then
      Fail('a point is nowhere');
  end;

  function Usable(Value: Double): Boolean;
  begin
    Result := not IsNan(Value) and (Abs(Value) < 1e12);
  end;

  function ReadFont(Source: TJSONObject): TNoteFont;
  begin
    Result := Default(TNoteFont);
    if Source.IndexOfName('font') < 0 then Exit;
    Source := Source.Objects['font'];
    Result.Name := Source.Get('name', '');
    Result.Points := Source.Get('points', 0.0);
    Result.Bold := Source.Get('bold', False);
    Result.Italic := Source.Get('italic', False);
    Result.Height := Source.Get('height', 0.0);
    if not Usable(Result.Points) or not Usable(Result.Height) or (Result.Points < 0) or
      (Result.Points > 1000) or (Result.Height < 0) then
      Fail('a font has no size');
  end;

  { Every side of a face is an edge, and every edge is there once. }
  procedure CheckContent(const Content: TSketchContent);
  var
    { The edges at each point }
    First, Next, Ends: TIndexes;
    N, M, L, A, B, Count: Integer;

    function Number(A, B: Integer): Integer;
    var
      E: Integer;
    begin
      Result := 0;
      for E := First[A] to First[A + 1] - 1 do
        if Ends[E] = B then Inc(Result);
    end;

  begin
    Count := Length(Content.Points);
    First := nil;
    Ends := nil;
    SetLength(First, Count + 1);
    SetLength(Ends, Length(Content.Edges) * 2);
    for N := 0 to High(Content.Edges) do
    begin
      A := Content.Edges[N].A;
      B := Content.Edges[N].B;
      if (A < 0) or (A >= Count) or (B < 0) or (B >= Count) then Fail('a point is missing');
      if A = B then Fail('an edge has no length');
      Inc(First[A + 1]);
      Inc(First[B + 1]);
    end;
    for N := 1 to Count do
      Inc(First[N], First[N - 1]);
    Next := System.Copy(First);
    for N := 0 to High(Content.Edges) do
    begin
      A := Content.Edges[N].A;
      B := Content.Edges[N].B;
      Ends[Next[A]] := B;
      Inc(Next[A]);
      Ends[Next[B]] := A;
      Inc(Next[B]);
    end;
    for N := 0 to High(Content.Edges) do
      if Number(Content.Edges[N].A, Content.Edges[N].B) <> 1 then Fail('an edge is there twice');
    for N := 0 to High(Content.Edges) do
      if (Content.Edges[N].Paint < 0) or
        (Content.Edges[N].Paint > Length(State.Materials)) then Fail('a material is missing');
    for N := 0 to High(Content.Faces) do
      with Content.Faces[N] do
      begin
        if Abs(Length3(Normal) - 1) > 1e-3 then Fail('a face has no direction');
        if Loops = nil then Fail('a face has no outline');
        if (Paint.Front < 0) or (Paint.Front > Length(State.Materials)) or (Paint.Back < 0) or
          (Paint.Back > Length(State.Materials)) then Fail('a material is missing');
        for M := 0 to High(Loops) do
        begin
          if Length(Loops[M]) < 3 then Fail('an outline is too short');
          for L := 0 to High(Loops[M]) do
            if (Loops[M][L] < 0) or (Loops[M][L] >= Count) then Fail('a point is missing');
          for L := 0 to High(Loops[M]) do
            if Number(Loops[M][L], Loops[M][(L + 1) mod Length(Loops[M])]) = 0 then
              Fail('a face has no edge at its side');
        end;
      end;
  end;

  function PackedOf(Source: TJSONObject; const Name: string): TPacker;
  begin
    Result := Default(TPacker);
    if Source.IndexOfName(Name) < 0 then Exit;
    Result.Data := Unpack(Source.Strings[Name]);
    Result.Count := Length(Result.Data);
  end;

  function TakeTag(var Bytes: TPacker): Integer;
  begin
    if Bytes.Count = 0 then Exit(0);
    Result := Bytes.TakeInt + 1;
    if (Result < 0) or (Result > Length(State.Tags)) then Fail('a tag is missing');
  end;

  function TagOf(Source: TJSONObject): Integer;
  begin
    Result := Source.Get('tag', -1) + 1;
    if (Result < 0) or (Result > Length(State.Tags)) then Fail('a tag is missing');
  end;

  { They are read before what has them. }
  function HatchOf(Source: TJSONObject): TSketchHatches;
  var
    Number: Integer;
  begin
    Result := nil;
    if Source.IndexOfName('hatch') < 0 then Exit;
    Number := Source.Integers['hatch'];
    if (Number < 0) or (Number > High(Hatches)) then Fail('a hatch is missing');
    { All that have the same one share it. }
    Result := Hatches[Number];
  end;

  { They are read before what they hide. }
  function ScenesOf(Source: TJSONObject): TArray<Integer>;
  var
    Numbers: TJSONArray;
    N: Integer;
  begin
    Result := nil;
    if Source.IndexOfName('hidden in') < 0 then Exit;
    Numbers := Source.Arrays['hidden in'];
    SetLength(Result, Numbers.Count);
    for N := 0 to Numbers.Count - 1 do
    begin
      Result[N] := Numbers.Integers[N];
      if (Result[N] < 1) or (Result[N] > State.LastScene) then Fail('a scene is missing');
    end;
  end;

  function AllScenes: TArray<Integer>;
  var
    N: Integer;
  begin
    Result := nil;
    SetLength(Result, State.LastScene);
    for N := 0 to High(Result) do
      Result[N] := N + 1;
  end;

  { The next edge or face and a scene that hides it }
  function TakeScene(var Bytes: TPacker; Count: Integer; out Index: Integer): Integer;
  begin
    Index := Bytes.TakeInt;
    Result := Bytes.TakeInt;
    if (Index < 0) or (Index >= Count) then Fail('what a scene hides is missing');
    if (Result < 1) or (Result > State.LastScene) then Fail('a scene is missing');
  end;

  function TakeMap(var Bytes: TPacker): TTextureMap;
  var
    N: Integer;
  begin
    Result := nil;
    SetLength(Result, 12);
    for N := 0 to 11 do
      Result[N] := Bytes.TakeNumber;
  end;

  function ReadContent(Source: TJSONObject; Parts: Integer): TSketchContent;
  var
    Bytes: TPacker;
    Places, Matrix: TJSONArray;
    One: TJSONObject;
    Kind, N, M, L, Count: Integer;
    SizeKind: TSizeKind;
    SizeEnd: TSizeEnds;
  begin
    Result := Default(TSketchContent);
    Bytes := PackedOf(Source, 'points');
    SetLength(Result.Points, Bytes.Count div 24);
    for N := 0 to High(Result.Points) do
    begin
      Result.Points[N].X := Bytes.TakeNumber;
      Result.Points[N].Y := Bytes.TakeNumber;
      Result.Points[N].Z := Bytes.TakeNumber;
    end;
    Bytes := PackedOf(Source, 'edges');
    SetLength(Result.Edges, Bytes.Count div 16);
    for N := 0 to High(Result.Edges) do
      with Result.Edges[N] do
      begin
        A := Bytes.TakeInt;
        B := Bytes.TakeInt;
        Kind := Bytes.TakeInt;
        Soft := Kind and SoftEdge <> 0;
        Smooth := Kind and SmoothEdge <> 0;
        Hidden := Kind and HiddenEdge <> 0;
        Curve := Bytes.TakeInt;
        State.LastCurve := Max(State.LastCurve, Abs(Curve));
      end;
    Bytes := PackedOf(Source, 'faces');
    Count := 0;
    while Bytes.Place < Bytes.Count do
    begin
      if Count >= Length(Result.Faces) then
        SetLength(Result.Faces, Max(16, Count * 2));
      with Result.Faces[Count] do
      begin
        Normal.X := Bytes.TakeNumber;
        Normal.Y := Bytes.TakeNumber;
        Normal.Z := Bytes.TakeNumber;
        Paint.Front := Bytes.TakeInt + 1;
        Paint.Back := Bytes.TakeInt + 1;
        Kind := Bytes.TakeInt;
        Hidden := Kind and HiddenFace <> 0;
        Paint.NoCast := Kind and CastsNone <> 0;
        Paint.NoReceive := Kind and ReceivesNone <> 0;
        Paint.FrontProjected := Kind and FrontProjects <> 0;
        Paint.BackProjected := Kind and BackProjects <> 0;
        if Kind and FrontMapped <> 0 then Paint.FrontMap := TakeMap(Bytes);
        if Kind and BackMapped <> 0 then Paint.BackMap := TakeMap(Bytes);
        M := Bytes.TakeInt;
        if (M < 1) or (M > Bytes.Count) then Fail('a face has no outline');
        SetLength(Loops, M);
        for M := 0 to High(Loops) do
        begin
          L := Bytes.TakeInt;
          if (L < 3) or (L > Bytes.Count) then Fail('an outline is too short');
          SetLength(Loops[M], L);
          for L := 0 to High(Loops[M]) do
            Loops[M][L] := Bytes.TakeInt;
        end;
      end;
      Inc(Count);
    end;
    SetLength(Result.Faces, Count);
    Bytes := PackedOf(Source, 'edge tags');
    for N := 0 to High(Result.Edges) do
      Result.Edges[N].Tag := TakeTag(Bytes);
    Bytes := PackedOf(Source, 'edge materials');
    for N := 0 to High(Result.Edges) do
      if Bytes.Place < Bytes.Count then
        Result.Edges[N].Paint := Bytes.TakeInt + 1;
    Bytes := PackedOf(Source, 'face tags');
    for N := 0 to High(Result.Faces) do
      Result.Faces[N].Paint.Tag := TakeTag(Bytes);
    if Source.IndexOfName('edge scenes') >= 0 then
    begin
      Bytes := PackedOf(Source, 'edge scenes');
      while Bytes.Place < Bytes.Count do
      begin
        L := TakeScene(Bytes, Length(Result.Edges), N);
        Result.Edges[N].HiddenIn := Result.Edges[N].HiddenIn + [L];
      end;
    end
    else
      for N := 0 to High(Result.Edges) do
        if Result.Edges[N].Hidden then Result.Edges[N].HiddenIn := AllScenes;
    if Source.IndexOfName('face scenes') >= 0 then
    begin
      Bytes := PackedOf(Source, 'face scenes');
      while Bytes.Place < Bytes.Count do
      begin
        L := TakeScene(Bytes, Length(Result.Faces), N);
        Result.Faces[N].HiddenIn := Result.Faces[N].HiddenIn + [L];
      end;
    end
    else
      for N := 0 to High(Result.Faces) do
        if Result.Faces[N].Hidden then Result.Faces[N].HiddenIn := AllScenes;
    if Source.IndexOfName('places') >= 0 then
    begin
      Places := Source.Arrays['places'];
      SetLength(Result.Places, Places.Count);
      for N := 0 to Places.Count - 1 do
      begin
        One := Places.Objects[N];
        with Result.Places[N] do
        begin
          Part := One.Integers['definition'];
          if (Part < 0) or (Part >= Parts) then Fail('a part is missing');
          Matrix := One.Arrays['matrix'];
          if Matrix.Count <> 12 then Fail('a part has no place');
          for M := 0 to 11 do
            if not Usable(Matrix.Floats[M]) then Fail('a part is nowhere');
          Place.X := Vector3(Matrix.Floats[0], Matrix.Floats[3], Matrix.Floats[6]);
          Place.Y := Vector3(Matrix.Floats[1], Matrix.Floats[4], Matrix.Floats[7]);
          Place.Z := Vector3(Matrix.Floats[2], Matrix.Floats[5], Matrix.Floats[8]);
          Place.Origin := Vector3(Matrix.Floats[9], Matrix.Floats[10], Matrix.Floats[11]);
          Name := One.Get('name', '');
          Paint := One.Get('material', -1) + 1;
          if (Paint < 0) or (Paint > Length(State.Materials)) then Fail('a material is missing');
          Hidden := One.Get('hidden', False);
          NoCast := One.Get('no cast', False);
          NoReceive := One.Get('no receive', False);
          Locked := One.Get('locked', False);
          Hatch := HatchOf(One);
          Tag := One.Get('tag', -1) + 1;
          if (Tag < 0) or (Tag > Length(State.Tags)) then Fail('a tag is missing');
          HiddenIn := ScenesOf(One);
        end;
      end;
    end;
    if Source.IndexOfName('sections') >= 0 then
    begin
      Places := Source.Arrays['sections'];
      SetLength(Result.Sections, Places.Count);
      for N := 0 to Places.Count - 1 do
      begin
        One := Places.Objects[N];
        Result.Sections[N] := NewSection(ReadVector(One.Arrays['origin']),
          ReadVector(One.Arrays['normal']));
        with Result.Sections[N] do
        begin
          if Length3(Normal) < 0.5 then Fail('a section has no direction');
          Number := One.Get('number', 0);
          Name := One.Get('name', '');
          Symbol := One.Get('symbol', '');
          Tag := TagOf(One);
          Hidden := One.Get('hidden', False);
          HiddenIn := ScenesOf(One);
          Hatch := HatchOf(One);
          for M := 0 to N - 1 do
            if Result.Sections[M].Number = Number then
              Fail('two sections have the same number');
          if Number < 1 then Fail('a section has no number');
          State.LastSection := Max(State.LastSection, Number);
        end;
      end;
    end;
    if Source.IndexOfName('guides') >= 0 then
    begin
      Places := Source.Arrays['guides'];
      SetLength(Result.Guides, Places.Count);
      for N := 0 to Places.Count - 1 do
      begin
        One := Places.Objects[N];
        Result.Guides[N] := NewGuide(ReadVector(One.Arrays['from']),
          ReadVector(One.Arrays['to']), One.Get('endless', False));
        Result.Guides[N].Plain := One.Get('no point', False);
        Result.Guides[N].Dotted := One.Get('dotted', False);
        Result.Guides[N].Hidden := One.Get('hidden', False);
        Result.Guides[N].Tag := TagOf(One);
        Result.Guides[N].HiddenIn := ScenesOf(One);
      end;
    end;
    if Source.IndexOfName('dimensions') >= 0 then
    begin
      Places := Source.Arrays['dimensions'];
      SetLength(Result.Sizes, Places.Count);
      for N := 0 to Places.Count - 1 do
      begin
        One := Places.Objects[N];
        with Result.Sizes[N] do
        begin
          for SizeKind := Low(TSizeKind) to High(TSizeKind) do
            if One.Get('kind', '') = SizeKinds[SizeKind] then Kind := SizeKind;
          Fixed := (Kind = zkLabel) and (One.IndexOfName('at') >= 0);
          if Fixed then
          begin
            if One.Arrays['at'].Count <> 2 then Fail('a text has no place');
            FixedX := One.Arrays['at'].Floats[0];
            FixedY := One.Arrays['at'].Floats[1];
          end
          else
          begin
            A := ReadVector(One.Arrays['from']);
            B := ReadVector(One.Arrays['to']);
            Way := ReadVector(One.Arrays['way']);
          end;
          if (Kind <> zkLabel) and (Length3(Sub3(B, A)) <= SamePoint) then
            Fail('a dimension measures nothing');
          if One.IndexOfName('axis') >= 0 then
            Axis := Normalize3(ReadVector(One.Arrays['axis']));
          Text := One.Get('text', '');
          Along := (Kind = zkLength) and One.Get('along', False);
          Font := ReadFont(One);
          Paint := One.Get('material', -1) + 1;
          if (Paint < 0) or (Paint > Length(State.Materials)) then Fail('a material is missing');
          for SizeEnd := Low(TSizeEnds) to High(TSizeEnds) do
            if One.Get('ends', '') = SizeEnds[SizeEnd] then Ends := SizeEnd;
          Hidden := One.Get('hidden', False);
          Tag := TagOf(One);
          HiddenIn := ScenesOf(One);
        end;
      end;
    end;
    CheckContent(Result);
  end;

  function ReadColor(Source: TJSONObject; const Name: string; Old: LongWord): LongWord;
  var
    Parts: TJSONArray;
  begin
    if Source.IndexOfName(Name) < 0 then Exit(Old);
    Parts := Source.Arrays[Name];
    if Parts.Count <> 3 then Fail('a color needs three numbers');
    Result := Parts.Integers[0] and $FF or (Parts.Integers[1] and $FF) shl 8 or
      (Parts.Integers[2] and $FF) shl 16;
  end;

  function ReadHatch(Source: TJSONObject): TSketchHatch;
  var
    Rows, Row: TJSONArray;
    N, M: Integer;
    Sum: Double;

    function ScaleOf(Value: Double): Double;
    begin
      if not Usable(Value) or (Value <= 0) then Fail('a hatch has no size');
      Result := Value;
    end;

  begin
    Result := NewHatch(Source.Get('name', ''), ReadColor(Source, 'color', $FFFFFF));
    if Source.IndexOfName('scale') >= 0 then
    begin
      Row := Source.Arrays['scale'];
      if Row.Count <> 2 then Fail('a hatch has no size');
      Result.ScaleX := ScaleOf(Row.Floats[0]);
      Result.ScaleY := ScaleOf(Row.Floats[1]);
    end;
    Result.Angle := Source.Get('turn', 0.0);
    if not Usable(Result.Angle) then Fail('a hatch is turned too far');
    Result.Image := Unpack(Source.Get('image', ''));
    if Source.IndexOfName('lines') < 0 then Exit;
    Rows := Source.Arrays['lines'];
    SetLength(Result.Lines, Rows.Count);
    for N := 0 to Rows.Count - 1 do
    begin
      Row := Rows.Arrays[N];
      if (Row.Count < 5) or not Odd(Row.Count) then Fail('a hatch is not whole');
      for M := 0 to Row.Count - 1 do
        if not Usable(Row.Floats[M]) then Fail('a hatch is too large');
      with Result.Lines[N] do
      begin
        Angle := Row.Floats[0];
        X := Row.Floats[1];
        Y := Row.Floats[2];
        Along := Row.Floats[3];
        Across := Row.Floats[4];
        SetLength(Dashes, Row.Count - 5);
        Sum := 0;
        for M := 0 to High(Dashes) do
        begin
          Dashes[M] := Row.Floats[M + 5];
          if Dashes[M] < 0 then Fail('a piece is shorter than nothing');
          Sum := Sum + Dashes[M];
        end;
        if Sum < 1e-6 then Dashes := nil;
      end;
    end;
  end;

  function ReadMaterial(Source: TJSONObject): TSketchMaterial;
  var
    Recolor: TRecolor;
  begin
    Result := Default(TSketchMaterial);
    Result.Name := Source.Get('name', '');
    Result.Color := ReadColor(Source, 'color', 0);
    Result.Opacity := EnsureRange(Source.Get('opacity', 1.0), 0, 1);
    Result.Metal := EnsureRange(Source.Get('metal', 0.0), 0, 1);
    Result.Rough := EnsureRange(Source.Get('rough', 0.0), 0, 1);
    Result.Hatch := HatchOf(Source);
    Result.Image := Unpack(Source.Get('image', ''));
    if Result.Image = nil then Exit;
    Result.Width := Source.Floats['width'];
    Result.Height := Source.Floats['height'];
    if not Usable(Result.Width) or not Usable(Result.Height) or (Result.Width <= 0) or
      (Result.Height <= 0) then Fail('a picture has no size');
    for Recolor := rcShift to rcTint do
      if Source.Get('recolor', '') = Recolors[Recolor] then Result.Recolor := Recolor;
    Result.Average := ReadColor(Source, 'average', 0);
  end;

  { A part inside of itself would never end. }
  procedure CheckParts;
  var
    Seen: array of Byte;

    procedure Look(Part: Integer);
    var
      N: Integer;
    begin
      if Seen[Part] = 2 then Exit;
      if Seen[Part] = 1 then Fail('a part is inside of itself');
      Seen[Part] := 1;
      for N := 0 to High(State.Parts[Part].Content.Places) do
        Look(State.Parts[Part].Content.Places[N].Part);
      Seen[Part] := 2;
    end;

  var
    N: Integer;
  begin
    Seen := nil;
    SetLength(Seen, Length(State.Parts));
    for N := 0 to High(Seen) do
      Look(N);
  end;

  { What is missing is as in Base. }
  function ReadView(Source: TJSONObject; const Base: TSketchView): TSketchView;
  var
    Item, All: TJSONObject;
    Style: TFaceStyle;
    Shape: TMarkLayout;
    Marks, Numbers: TJSONArray;
    N, Number: Integer;

    function ColorOf(const Name: string; Old: LongWord): LongWord;
    begin
      Result := ReadColor(Item, Name, Old);
    end;

    function NumberOf(const Name: string; Old, Low, High: Double): Double;
    begin
      Result := Item.Get(Name, Old);
      if not Usable(Result) then Fail('a number is too large');
      Result := EnsureRange(Result, Low, High);
    end;

  begin
    Result := Base;
    Result.Cutting := nil;
    if Source.Find('section') is TJSONArray then
    begin
      Numbers := Source.Arrays['section'];
      SetLength(Result.Cutting, Numbers.Count);
      for N := 0 to Numbers.Count - 1 do
        Result.Cutting[N] := Numbers.Integers[N];
    end
    else if Source.Get('section', 0) > 0 then
      Result.Cutting := [Source.Get('section', 0)];
    for N := 0 to High(Result.Cutting) do
      State.LastSection := Max(State.LastSection, Result.Cutting[N]);
    if Source.IndexOfName('style') >= 0 then
    begin
      { What is not in the style of a scene is not the way it is in the view of the file. }
      Result.Style := DefaultView.Style;
      Item := Source.Objects['style'];
      for Style := Low(TFaceStyle) to High(TFaceStyle) do
        if Item.Get('faces', '') = FaceStyles[Style] then Result.Style.Faces := Style;
      with Result.Style do
      begin
        XRay := Item.Get('xray', XRay);
        ByTag := Item.Get('by tag', False);
        Edges := Item.Get('edges', Edges);
        Profiles := Item.Get('profiles', Profiles);
        ProfileWidth := EnsureRange(Item.Get('profile width', ProfileWidth), 1, MostPixels);
        Extensions := EnsureRange(Item.Get('extensions', Extensions), 0, MostPixels);
        Ends := EnsureRange(Item.Get('ends', Ends), 0, MostPixels);
        NearWidth := EnsureRange(Item.Get('near width', NearWidth), 0, MostPixels);
        if Item.Get('axis edges', False) then
          EdgeColors := ecAxis
        else if Item.Get('material edges', False) then
          EdgeColors := ecMaterial;
        HiddenEdges := Item.Get('hidden edges', HiddenEdges);
        HiddenObjects := Item.Get('hidden objects', HiddenObjects);
        HideRest := Item.Get('hide rest', False);
        HideAlike := Item.Get('hide alike', False);
        RestColor := EnsureRange(Item.Get('rest color', RestColor), 0, 1);
        AlikeColor := EnsureRange(Item.Get('alike color', AlikeColor), 0, 1);
        Sky := Item.Get('sky', Sky);
        Axes := Item.Get('axes', Axes);
        Ground := Item.Get('ground', Ground);
        Guides := Item.Get('guides', Guides);
        Sections := Item.Get('sections', Sections);
        Cuts := Item.Get('cuts', Cuts);
        CutFill := Item.Get('cut fill', CutFill);
        Hatch := HatchOf(Item);
        OnlyHatch := Item.Get('only hatch', False);
        CutColor := ColorOf('cut color', CutColor);
        FrontColor := ColorOf('front color', FrontColor);
        BackColor := ColorOf('back color', BackColor);
        EdgeColor := ColorOf('edge color', EdgeColor);
        { Older files have the same color for both. }
        CutLineColor := ColorOf('cut line color', EdgeColor);
        GuideColor := ColorOf('guide color', GuideColor);
        SkyColor := ColorOf('sky color', SkyColor);
        GroundColor := ColorOf('ground color', GroundColor);
        CutWidth := EnsureRange(Item.Get('cut width', CutWidth), 1, MostPixels);
        GroundHaze := EnsureRange(Item.Get('ground haze', GroundHaze), 0, 100);
      end;
      All := Item;
      if All.IndexOfName('fog') >= 0 then
      begin
        Item := All.Objects['fog'];
        Result.Style.Fog.Shown := Item.Get('shown', False);
        Result.Style.Fog.OwnColor := Item.IndexOfName('color') >= 0;
        Result.Style.Fog.Color := ColorOf('color', $FFFFFF);
        Result.Style.Fog.First := NumberOf('first', -1, -1, 1e12);
        Result.Style.Fog.Last := NumberOf('last', -1, -1, 1e12);
      end;
      if All.IndexOfName('corners') >= 0 then
      begin
        Item := All.Objects['corners'];
        Result.Style.Corners.Shown := Item.Get('shown', False);
        Result.Style.Corners.Distance := NumberOf('distance', 254, 0, 1e6);
        Result.Style.Corners.Strength := NumberOf('strength', 1, 0, 1);
      end;
      if All.IndexOfName('strokes') >= 0 then
      begin
        Item := All.Objects['strokes'];
        Result.Style.Strokes.Name := Item.Get('name', '');
        Result.Style.Strokes.Width := EnsureRange(Item.Get('width', 8), 1, 64);
        Result.Style.Strokes.Least := NumberOf('least', 0, 0, 1);
        Result.Style.Strokes.Full := NumberOf('full', 0, 0, 1);
        Marks := Item.Arrays['pictures'];
        if Marks.Count > MostStrokes then Fail('too many strokes');
        SetLength(Result.Style.Strokes.Items, Marks.Count);
        for N := 0 to Marks.Count - 1 do
        begin
          Number := Marks.Arrays[N].Integers[1];
          if (Number < 0) or (Number > High(Pictures)) then Fail('a picture is missing');
          Result.Style.Strokes.Items[N].Long := EnsureRange(Marks.Arrays[N].Integers[0], 1, 1024);
          Result.Style.Strokes.Items[N].Image := Pictures[Number];
        end;
      end;
      if All.IndexOfName('sky picture') >= 0 then
      begin
        Number := All.Integers['sky picture'];
        if (Number < 0) or (Number > High(Pictures)) then Fail('a picture is missing');
        Result.Style.SkyPicture := Pictures[Number];
        Result.Style.SkyTurn := 0;
        if Usable(All.Get('sky turn', 0.0)) then Result.Style.SkyTurn := All.Get('sky turn', 0.0);
        Result.Style.SkyUse := TSkyUse(EnsureRange(All.Get('sky use', 0), 0,
          Ord(High(TSkyUse))));
        Item := All;
        Result.Style.SkyPower := NumberOf('sky power', 1, 0, 1e6);
        Result.Style.LightPower := NumberOf('light power', 1, 0, 1e6);
        Result.Style.SunInSky := All.IndexOfName('sun in sky') >= 0;
        if Result.Style.SunInSky then
        begin
          Marks := All.Arrays['sun in sky'];
          if (Marks.Count <> 2) or not Usable(Marks.Floats[0]) or
            not Usable(Marks.Floats[1]) then Fail('the place of the sun is missing');
          Result.Style.SunAcross := Marks.Floats[0];
          Result.Style.SunUp := EnsureRange(Marks.Floats[1], -1, 1);
        end;
      end
      else
        Result.Style.SkyPicture := nil;
      if All.IndexOfName('marks') >= 0 then
      begin
        Marks := All.Arrays['marks'];
        Result.Style.Marks := nil;
        SetLength(Result.Style.Marks, Marks.Count);
        for N := 0 to Marks.Count - 1 do
        begin
          Item := Marks.Objects[N];
          Number := Item.Integers['picture'];
          if (Number < 0) or (Number > High(Pictures)) then Fail('a picture is missing');
          with Result.Style.Marks[N] do
          begin
            Name := Item.Get('name', '');
            Image := Pictures[Number];
            Behind := Item.Get('behind', True);
            for Shape := Low(TMarkLayout) to High(TMarkLayout) do
              if Item.Get('layout', '') = MarkLayouts[Shape] then Layout := Shape;
            KeepShape := Item.Get('keep shape', False);
            Position := EnsureRange(Item.Get('position', 4), 0, 8);
            Scale := NumberOf('scale', 1, 0, 1);
            Opacity := NumberOf('opacity', 1, 0, 1);
          end;
        end;
      end;
    end;
    if Source.IndexOfName('shadows') >= 0 then
    begin
      Item := Source.Objects['shadows'];
      with Result.Shadows do
      begin
        Shown := Item.Get('shown', Shown);
        OnFaces := Item.Get('on faces', OnFaces);
        OnGround := Item.Get('on ground', OnGround);
        Day := EnsureRange(Item.Get('day', Day), 1, 365);
        Minutes := EnsureRange(Item.Get('minutes', Minutes), 0, 1439);
        Zone := NumberOf('zone', Zone, -12, 14);
        Latitude := NumberOf('latitude', Latitude, -90, 90);
        Longitude := NumberOf('longitude', Longitude, -180, 180);
        North := NumberOf('north', North, -360, 360);
        Light := NumberOf('light', Light, 0, 1);
        Dark := NumberOf('dark', Dark, 0, 1);
        Shades := Item.Get('shades', Shades);
      end;
    end;
    if Source.IndexOfName('camera') < 0 then Exit;
    Item := Source.Objects['camera'];
    Result.Camera := Default(TSketchCamera);
    Result.Camera.Eye := ReadVector(Item.Arrays['eye']);
    Result.Camera.Target := ReadVector(Item.Arrays['target']);
    if Item.IndexOfName('up') >= 0 then
      Result.Camera.Up := ReadVector(Item.Arrays['up']);
    Result.Camera.FieldOfView := NumberOf('angle', 35, 1, 150);
    Result.Camera.Parallel := Item.Get('parallel', False);
    Result.Camera.HasFront := Item.IndexOfName('front') >= 0;
    if Result.Camera.HasFront then
      Result.Camera.Front := NumberOf('front', 0, -1e12, 1e12);
    if Item.IndexOfName('ratio') >= 0 then
      Result.Camera.Ratio := NumberOf('ratio', 1, 0.01, 100);
    if Item.IndexOfName('shift') >= 0 then
    begin
      Result.Camera.ShiftX := EnsureRange(Item.Arrays['shift'].Floats[0], -1000, 1000);
      Result.Camera.ShiftY := EnsureRange(Item.Arrays['shift'].Floats[1], -1000, 1000);
      Result.Camera.ShiftScale := NumberOf('scale', 1, 0.001, 1000);
    end;
    { One without a direction is none. }
    Result.Camera.Known := Length3(Sub3(Result.Camera.Eye, Result.Camera.Target)) > 1e-3;
  end;

  { They count from 0 in the file and from 1 here, up to Last. }
  function ReadNumbers(Source: TJSONObject; const Name: string; Last: Integer): TArray<Integer>;
  var
    List: TJSONArray;
    N: Integer;
  begin
    Result := nil;
    if Source.IndexOfName(Name) < 0 then Exit;
    List := Source.Arrays[Name];
    SetLength(Result, List.Count);
    for N := 0 to List.Count - 1 do
    begin
      Result[N] := List.Integers[N] + 1;
      if (Result[N] < 1) or (Result[N] > Last) then Fail('a tag is missing');
    end;
  end;

  function FolderOf(Source: TJSONObject): Integer;
  begin
    Result := Source.Get('folder', -1) + 1;
    if (Result < 0) or (Result > Length(State.TagFolders)) then
      Fail('a folder of tags is missing');
  end;

  procedure ReadTagFolders(List: TJSONArray);
  var
    N, Around, Steps: Integer;
  begin
    SetLength(State.TagFolders, List.Count);
    for N := 0 to List.Count - 1 do
    begin
      State.TagFolders[N].Name := List.Objects[N].Get('name', '');
      State.TagFolders[N].Hidden := List.Objects[N].Get('hidden', False);
      State.TagFolders[N].Closed := List.Objects[N].Get('closed', False);
      State.TagFolders[N].Folder := FolderOf(List.Objects[N]);
    end;
    for N := 0 to List.Count - 1 do
    begin
      Around := N + 1;
      Steps := 0;
      while Around > 0 do
      begin
        Inc(Steps);
        if Steps > List.Count then Fail('a folder of tags is in itself');
        Around := State.TagFolders[Around - 1].Folder;
      end;
    end;
  end;

  function ReadMatch(Source: TJSONObject): TSceneMatch;
  var
    List: TJSONArray;
    Number, N: Integer;
    Grid: TMatchGrid;
    Plane: TMatchPlane;
  begin
    Result := DefaultMatch;
    Result.Name := Source.Get('name', '');
    Number := Source.Integers['picture'];
    if (Number < 0) or (Number > High(Pictures)) then Fail('a picture is missing');
    Result.Image := Pictures[Number];
    for Grid := Low(TMatchGrid) to High(TMatchGrid) do
      if Source.Get('grid', '') = MatchGrids[Grid] then Result.Grid := Grid;
    if Source.IndexOfName('planes') >= 0 then
    begin
      Result.Planes := [];
      List := Source.Arrays['planes'];
      for N := 0 to List.Count - 1 do
        for Plane := Low(TMatchPlane) to High(TMatchPlane) do
          if List.Strings[N] = MatchPlanes[Plane] then Include(Result.Planes, Plane);
    end;
    Result.Spacing := Source.Get('spacing', Result.Spacing);
    if not Usable(Result.Spacing) or (Result.Spacing <= 0) then
      Result.Spacing := DefaultMatch.Spacing;
    if Source.IndexOfName('bars') < 0 then Exit;
    List := Source.Arrays['bars'];
    if List.Count <> 16 then Fail('the bars of a photo are missing');
    Result.HasBars := True;
    for N := 0 to 15 do
      if not Usable(List.Floats[N]) then Fail('a number is too large');
    for N := 0 to 7 do
    begin
      Result.Bars[N div 2][N mod 2].X := List.Floats[N * 2];
      Result.Bars[N div 2][N mod 2].Y := List.Floats[N * 2 + 1];
    end;
  end;

  { Without a direction they are the usual ones. }
  function ReadAxes(Source: TJSONObject): TPlace3;
  begin
    Result := Default(TPlace3);
    if Source.IndexOfName('red') < 0 then Exit;
    Result.Origin := ReadVector(Source.Arrays['origin']);
    Result.X := ReadVector(Source.Arrays['red']);
    Result.Y := ReadVector(Source.Arrays['green']);
    Result := SquarePlace(Result);
  end;

  function ReadScene(Source: TJSONObject): TSketchScene;
  var
    Names: TJSONArray;
    Part: TScenePart;
    I: Integer;
  begin
    Result := Default(TSketchScene);
    Result.Name := Source.Get('name', '');
    Result.Hides := Source.Get('hides', False);
    Result.HasAxes := Source.IndexOfName('axes') >= 0;
    if Result.HasAxes then Result.Axes := ReadAxes(Source.Objects['axes']);
    Result.Tour.Skipped := Source.Get('skip', False);
    Result.Tour.OwnMove := Source.IndexOfName('move time') >= 0;
    Result.Tour.MoveTime := EnsureRange(Source.Get('move time', 0.0), 0, MostTourTime);
    Result.Tour.OwnStay := Source.IndexOfName('stay time') >= 0;
    Result.Tour.StayTime := EnsureRange(Source.Get('stay time', 0.0), 0, MostTourTime);
    if Source.IndexOfName('leaves') >= 0 then
    begin
      Names := Source.Arrays['leaves'];
      for Part := Low(TScenePart) to High(TScenePart) do
        for I := 0 to Names.Count - 1 do
          if Names.Strings[I] = ScenePartNames[Part] then Include(Result.Leaves, Part);
    end;
    Result.View := State.View;
    Result.View.Camera.Known := False;
    Result.View := ReadView(Source, Result.View);
    if Source.IndexOfName('match') >= 0 then
      Result.Match := ReadMatch(Source.Objects['match']);
    Result.HiddenTags := ReadNumbers(Source, 'hidden', Length(State.Tags));
    Result.HiddenFolders := ReadNumbers(Source, 'hidden folders', Length(State.TagFolders));
  end;

  function ReadDrawing(Source: TJSONObject): TSketchDrawing;
  var
    Bytes: TBytes;
    Texts, One: TJSONArray;
    N: Integer;
  begin
    Result.Name := Source.Get('name', '');
    Result.Image := nil;
    Result.Lines := nil;
    Result.Centers := nil;
    Result.Texts := nil;
    Result.Width := Source.Floats['width'];
    Result.Height := Source.Floats['height'];
    if not Usable(Result.Width) or not Usable(Result.Height) or (Result.Width < 0) or
      (Result.Height < 0) then Fail('a drawing has no size');
    Result.Origin := ReadVector(Source.Arrays['origin']);
    Result.Across := ReadVector(Source.Arrays['across']);
    Result.Up := ReadVector(Source.Arrays['up']);
    if (Length3(Result.Across) = 0) or (Length3(Cross3(Result.Across, Result.Up)) = 0) then
      Fail('a drawing is not flat');
    Result.Hidden := Source.Get('hidden', False);
    Result.Selected := False;
    Result.Image := Unpack(Source.Get('image', ''));
    if Result.Image <> nil then Exit;
    Bytes := Unpack(Source.Strings['lines']);
    if Length(Bytes) mod SizeOf(TDrawingLine) <> 0 then Fail('a line is not whole');
    SetLength(Result.Lines, Length(Bytes) div SizeOf(TDrawingLine));
    if Bytes <> nil then
      Move(Bytes[0], Result.Lines[0], Length(Bytes));
    for N := 0 to High(Result.Lines) do
      with Result.Lines[N] do
        if not (Usable(X1) and Usable(Y1) and Usable(X2) and Usable(Y2)) then
          Fail('a line is nowhere');
    Bytes := Unpack(Source.Strings['centers']);
    if Length(Bytes) mod SizeOf(TDrawingPoint) <> 0 then Fail('a center is not whole');
    SetLength(Result.Centers, Length(Bytes) div SizeOf(TDrawingPoint));
    if Bytes <> nil then
      Move(Bytes[0], Result.Centers[0], Length(Bytes));
    for N := 0 to High(Result.Centers) do
      if not (Usable(Result.Centers[N].X) and Usable(Result.Centers[N].Y)) then
        Fail('a center is nowhere');
    if Source.IndexOfName('texts') < 0 then Exit;
    Texts := Source.Arrays['texts'];
    SetLength(Result.Texts, Texts.Count);
    for N := 0 to Texts.Count - 1 do
      with Result.Texts[N] do
      begin
        One := Texts.Arrays[N];
        if One.Count <> 11 then Fail('a text is not whole');
        Text := One.Strings[0];
        X := One.Floats[1];
        Y := One.Floats[2];
        AcrossX := One.Floats[3];
        AcrossY := One.Floats[4];
        UpX := One.Floats[5];
        UpY := One.Floats[6];
        if not (One.Integers[7] in [0..Ord(High(TTextAlign))]) or
          not (One.Integers[8] in [0..Ord(High(TTextStand))]) then Fail('a text has no place');
        Align := TTextAlign(One.Integers[7]);
        Stand := TTextStand(One.Integers[8]);
        Wrap := One.Floats[9];
        Spacing := One.Floats[10];
        if not (Usable(X) and Usable(Y) and Usable(AcrossX) and Usable(AcrossY) and
          Usable(UpX) and Usable(UpY) and Usable(Wrap) and Usable(Spacing)) then
          Fail('a text is nowhere');
      end;
  end;

begin
  State := Default(TSketchState);
  State.View := DefaultView;
  State.Units := Millimeters;
  Data := GetJSON(Stream);
  try
    if not (Data is TJSONObject) then Fail('no object');
    Root := TJSONObject(Data);
    Version := Root.Get('format', 0);
    if (Version < 1) or (Version > FileFormat) then Fail('another format');
    State.NoFigure := not Root.Get('figure', True);
    State.About.Title := Root.Get('title', '');
    State.About.Text := Root.Get('about', '');
    if Root.IndexOfName('axes') >= 0 then State.Axes := ReadAxes(Root.Objects['axes']);
    State.UntaggedColor := ReadColor(Root, 'untagged color', UsualUntagged);
    if Version >= PackedFormat then
    begin
      if Root.IndexOfName('hatches') >= 0 then
      begin
        List := Root.Arrays['hatches'];
        SetLength(Hatches, List.Count);
        for I := 0 to List.Count - 1 do
          Hatches[I] := [ReadHatch(List.Objects[I])];
      end;
      if Root.IndexOfName('materials') >= 0 then
      begin
        List := Root.Arrays['materials'];
        SetLength(State.Materials, List.Count);
        for I := 0 to List.Count - 1 do
          State.Materials[I] := ReadMaterial(List.Objects[I]);
      end;
      if Root.IndexOfName('tag folders') >= 0 then
        ReadTagFolders(Root.Arrays['tag folders']);
      if Root.IndexOfName('tags') >= 0 then
      begin
        List := Root.Arrays['tags'];
        SetLength(State.Tags, List.Count);
        for I := 0 to List.Count - 1 do
        begin
          State.Tags[I].Name := List.Objects[I].Get('name', '');
          State.Tags[I].Color := ReadColor(List.Objects[I], 'color', NextTagColor(State));
          State.Tags[I].Hidden := List.Objects[I].Get('hidden', False);
          for Pattern := Low(TLinePattern) to High(TLinePattern) do
            if List.Objects[I].Get('line', '') = LinePatterns[Pattern] then
              State.Tags[I].Pattern := Pattern;
          State.Tags[I].Folder := FolderOf(List.Objects[I]);
        end;
      end;
      if Root.IndexOfName('view') >= 0 then
      begin
        Pictures := nil;
        if Root.IndexOfName('pictures') >= 0 then
        begin
          List := Root.Arrays['pictures'];
          SetLength(Pictures, List.Count);
          for I := 0 to List.Count - 1 do
            Pictures[I] := Unpack(List.Strings[I]);
        end;
        State.View := ReadView(Root.Objects['view'], State.View);
      end;
      if Root.IndexOfName('units') >= 0 then
        State.Units := UnitsFrom(Root.Objects['units']);
      if Root.IndexOfName('tour') >= 0 then
      begin
        Item := Root.Objects['tour'];
        State.Tour.Moves := Item.Get('moves', True);
        State.Tour.Loops := Item.Get('loops', True);
        State.Tour.MoveTime := EnsureRange(Item.Get('move time', DefaultTour.MoveTime), 0,
          MostTourTime);
        State.Tour.StayTime := EnsureRange(Item.Get('stay time', DefaultTour.StayTime), 0,
          MostTourTime);
      end;
      if Root.IndexOfName('scenes') >= 0 then
      begin
        List := Root.Arrays['scenes'];
        SetLength(State.Scenes, List.Count);
        State.LastScene := List.Count;
        for I := 0 to List.Count - 1 do
        begin
          State.Scenes[I] := ReadScene(List.Objects[I]);
          State.Scenes[I].Number := I + 1;
        end;
      end;
      if Root.IndexOfName('definitions') >= 0 then
      begin
        List := Root.Arrays['definitions'];
        SetLength(State.Parts, List.Count);
        for I := 0 to List.Count - 1 do
        begin
          Item := List.Objects[I];
          State.Parts[I].Name := Item.Get('name', '');
          State.Parts[I].IsGroup := Item.Get('group', False);
          State.Parts[I].Turns := Item.Get('turns', False);
          State.Parts[I].OwnShadow := Item.Get('own shadow', False);
          State.Parts[I].Letters := Item.Get('letters', '');
          State.Parts[I].Copies := Item.Get('copies', '');
          State.Parts[I].Content := ReadContent(Item, List.Count);
        end;
      end;
      CheckParts;
      Content := ReadContent(Root, Length(State.Parts));
    end
    else
    begin
      Content := Default(TSketchContent);
      List := Root.Arrays['points'];
      SetLength(Content.Points, List.Count);
      for I := 0 to List.Count - 1 do
        Content.Points[I] := ReadVector(List.Arrays[I]);
      List := Root.Arrays['edges'];
      SetLength(Content.Edges, List.Count);
      for I := 0 to List.Count - 1 do
      begin
        Row := List.Arrays[I];
        Content.Edges[I].A := Row.Integers[0];
        Content.Edges[I].B := Row.Integers[1];
        Content.Edges[I].Soft := Row.Integers[2] <> 0;
        Content.Edges[I].Smooth := Content.Edges[I].Soft;
        Content.Edges[I].Curve := Row.Integers[3];
        State.LastCurve := Max(State.LastCurve, Abs(Content.Edges[I].Curve));
      end;
      List := Root.Arrays['faces'];
      SetLength(Content.Faces, List.Count);
      for I := 0 to List.Count - 1 do
      begin
        Item := List.Objects[I];
        Content.Faces[I].Normal := Normalize3(ReadVector(Item.Arrays['normal']));
        Loops := Item.Arrays['loops'];
        SetLength(Content.Faces[I].Loops, Loops.Count);
        for J := 0 to Loops.Count - 1 do
        begin
          Row := Loops.Arrays[J];
          SetLength(Content.Faces[I].Loops[J], Row.Count);
          for K := 0 to Row.Count - 1 do
            Content.Faces[I].Loops[J][K] := Row.Integers[K];
        end;
      end;
      CheckContent(Content);
    end;
    State.Points := Content.Points;
    State.Edges := Content.Edges;
    State.Faces := Content.Faces;
    State.Places := Content.Places;
    State.Guides := Content.Guides;
    State.Sizes := Content.Sizes;
    State.Sections := Content.Sections;
    if Root.IndexOfName('drawings') >= 0 then
    begin
      List := Root.Arrays['drawings'];
      SetLength(State.Drawings, List.Count);
      for I := 0 to List.Count - 1 do
        State.Drawings[I] := ReadDrawing(List.Objects[I]);
    end;
  finally
    Data.Free;
  end;
  Model.Assign(State);
end;

procedure LoadSketch(Model: TSketchModel; const FileName: string);
var
  Stream: TFileStream;
begin
  try
    Stream := TFileStream.Create(FileName, fmOpenRead or fmShareDenyWrite);
    try
      LoadSketch(Model, Stream);
    finally
      Stream.Free;
    end;
  except
    on E: Exception do
      raise ESketchError.CreateFmt('%s 파일을 열 수 없습니다. 아띠 스케치 파일이 아니거나 ' +
        '손상되었습니다.', [FileName]);
  end;
end;

end.
