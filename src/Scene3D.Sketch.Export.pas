{ Writes a model into the 3D files of other programs:
    .stl  only triangles, for 3D printers
    .obj  with a .mtl file and a folder with the pictures beside it
    .glb  glTF in one file, with the parts and the pictures
    .dae  COLLADA, with the parts and a folder with the pictures beside it
    .dxf  faces and edges for CAD programs }
unit Scene3D.Sketch.Export;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Classes, Math, Scene3D.Geometry, Scene3D.Sketch.Model, Scene3D.Sketch.Mesh;

type
  TExportOptions = record
    { How long one unit of the file is, in millimeters }
    UnitSize: Double;
    { The Y axis goes up, and not the Z axis. }
    YUp: Boolean;
    OnlySelected: Boolean;
  end;

const
  ExportKinds: array[0..4] of string = ('.obj', '.stl', '.glb', '.dae', '.dxf');

{ What programs expect in a file with this name. A .glb file is always in meters with Y up. }
function DefaultExport(const FileName: string): TExportOptions;
{ The extension tells the kind of the file. Raises ESketchError, which tells the user why it
  cannot be written. }
procedure ExportModel(Model: TSketchModel; const FileName: string;
  const Options: TExportOptions); overload;
procedure ExportModel(Model: TSketchModel; const FileName: string); overload;

implementation

type
  { Text that grows fast }
  TTextMaker = class
  private
    FData: TBytes;
    FSize: Integer;
  public
    procedure Add(const Text: string);
    procedure Line(const Text: string);
    { Numbers with a space in front of each one }
    procedure Numbers(const Values: array of Double);
    procedure SaveTo(const FileName: string);
  end;

  TModelWriter = class
  private
    FScene: TMeshScene;
    FFileName: string;
    FOptions: TExportOptions;
    { The names of the pictures as they are written into the file, or empty }
    FPictures: array of string;
    { For names in a file that has no spaces in them }
    FNames: array of string;
    function PointOut(const P: TVector3): TVector3;
    function WayOut(const V: TVector3): TVector3;
    function PlaceOut(const Place: TPlace3): TPlace3;
    procedure FindNames;
    procedure WritePictures;
    procedure WriteStl;
    procedure WriteObj;
    procedure WriteGlb;
    procedure WriteDae;
    procedure WriteDxf;
  end;

var
  Dots: TFormatSettings;

function Number(Value: Double): string;
begin
  { Neither -0 nor what is left of it after a turn }
  if Abs(Value) < 1e-9 then Exit('0');
  Result := FloatToStrF(Value, ffGeneral, 9, 0, Dots);
end;

procedure SaveBytes(const FileName: string; const Data; Size: Integer);
var
  Stream: TFileStream;
begin
  try
    Stream := TFileStream.Create(FileName, fmCreate);
    try
      Stream.WriteBuffer(Data, Size);
    finally
      Stream.Free;
    end;
  except
    raise ESketchError.CreateFmt('%s 파일을 쓸 수 없습니다.', [FileName]);
  end;
end;

{ TTextMaker }

procedure TTextMaker.Add(const Text: string);
begin
  if Text = '' then Exit;
  if FSize + Length(Text) > Length(FData) then
    SetLength(FData, Max(65536, (FSize + Length(Text)) * 2));
  Move(Text[1], FData[FSize], Length(Text));
  Inc(FSize, Length(Text));
end;

procedure TTextMaker.Line(const Text: string);
begin
  Add(Text);
  Add(#10);
end;

procedure TTextMaker.Numbers(const Values: array of Double);
var
  I: Integer;
begin
  for I := 0 to High(Values) do
  begin
    Add(' ');
    Add(Number(Values[I]));
  end;
end;

procedure TTextMaker.SaveTo(const FileName: string);
begin
  if FSize = 0 then Line('');
  SaveBytes(FileName, FData[0], FSize);
end;

{ TModelWriter }

function TModelWriter.WayOut(const V: TVector3): TVector3;
begin
  if FOptions.YUp then
    Result := Vector3(V.X, V.Z, -V.Y)
  else
    Result := V;
end;

function TModelWriter.PointOut(const P: TVector3): TVector3;
begin
  Result := Scale3(WayOut(P), 1 / FOptions.UnitSize);
end;

{ The same place for things that are written with PointOut }
function TModelWriter.PlaceOut(const Place: TPlace3): TPlace3;
begin
  Result.X := WayOut(Place.X);
  Result.Y := WayOut(Place.Y);
  Result.Z := WayOut(Place.Z);
  if FOptions.YUp then
  begin
    Result.Y := WayOut(Place.Z);
    Result.Z := WayOut(Scale3(Place.Y, -1));
  end;
  Result.Origin := PointOut(Place.Origin);
end;

procedure TModelWriter.FindNames;
var
  I, J: Integer;
  Taken: TStringList;
begin
  SetLength(FNames, Length(FScene.Materials));
  Taken := TStringList.Create;
  try
    Taken.Sorted := True;
    for I := 0 to High(FNames) do
    begin
      FNames[I] := FScene.Materials[I].Name;
      for J := 1 to Length(FNames[I]) do
        if FNames[I][J] in [#0..' ', '#'] then FNames[I][J] := '_';
      while (FNames[I] = '') or (Taken.IndexOf(FNames[I]) >= 0) do
        FNames[I] := FNames[I] + '_';
      Taken.Add(FNames[I]);
    end;
  finally
    Taken.Free;
  end;
end;

{ In a folder with the name of the file. Only those that are used are written. }
procedure TModelWriter.WritePictures;
var
  I, J: Integer;
  Used: array of Boolean;
  Folder: string;
begin
  Used := nil;
  SetLength(Used, Length(FScene.Materials));
  SetLength(FPictures, Length(FScene.Materials));
  for I := 0 to High(FScene.Parts) do
    for J := 0 to High(FScene.Parts[I].Groups) do
      Used[FScene.Parts[I].Groups[J].Material] := True;
  Folder := StringReplace(ChangeFileExt(ExtractFileName(FFileName), ''), ' ', '_',
    [rfReplaceAll]) + '_textures';
  for I := 0 to High(Used) do
    if Used[I] and (FScene.Materials[I].Image <> nil) then
    begin
      if not ForceDirectories(ExtractFilePath(FFileName) + Folder) then
        raise ESketchError.CreateFmt('%s 폴더를 만들 수 없습니다.', [Folder]);
      FPictures[I] := Format('%s/texture_%d%s', [Folder, I, FScene.Materials[I].ImageKind]);
      SaveBytes(ExtractFilePath(FFileName) + FPictures[I], FScene.Materials[I].Image[0],
        Length(FScene.Materials[I].Image));
    end;
end;

procedure TModelWriter.WriteStl;
type
  TStlTriangle = packed record
    Numbers: array[0..11] of Single;
    Extra: Word;
  end;
var
  Data: TBytes;
  All: TFlatParts;
  Count: LongWord;
  I, J, K, L, Place: Integer;
  P: array[0..2] of TVector3;
  Swap: TVector3;
  T: TStlTriangle;

  procedure PutVector(At: Integer; const V: TVector3);
  begin
    T.Numbers[At] := V.X;
    T.Numbers[At + 1] := V.Y;
    T.Numbers[At + 2] := V.Z;
  end;

const
  { It must not begin with "solid", as a file with text does. }
  Head: array[0..21] of AnsiChar = 'binary STL, Scene3D   ';
begin
  Count := MeshTriangles(FScene);
  Data := nil;
  SetLength(Data, 84 + Int64(Count) * 50);
  Move(Head, Data[0], SizeOf(Head));
  Count := NtoLE(Count);
  Move(Count, Data[80], 4);
  Place := 84;
  All := FlatParts(FScene);
  for I := 0 to High(All) do
    for J := 0 to High(FScene.Parts[All[I].Part].Groups) do
      with FScene.Parts[All[I].Part].Groups[J] do
        for K := 0 to Count div 3 - 1 do
        begin
          for L := 0 to 2 do
            P[L] := PointOut(PlacePoint(All[I].World, Corners[K * 3 + L].Point));
          if PlaceSize(All[I].World) < 0 then
          begin
            Swap := P[1];
            P[1] := P[2];
            P[2] := Swap;
          end;
          PutVector(0, Normalize3(Cross3(Sub3(P[1], P[0]), Sub3(P[2], P[0]))));
          for L := 0 to 2 do
            PutVector(3 + L * 3, P[L]);
          T.Extra := 0;
          Move(T, Data[Place], 50);
          Inc(Place, 50);
        end;
  SaveBytes(FFileName, Data[0], Length(Data));
end;

procedure TModelWriter.WriteObj;
var
  Text, Library_: TTextMaker;
  All: TFlatParts;
  Points, Normals, Spots: TRowFinder;
  I, J, K, L, PointNo, NormalNo, SpotNo: Integer;
  P: TVector3;
  IsNew, Mirrored, Pictured: Boolean;
  Corners: array[0..2] of string;
  FileName: string;
begin
  WritePictures;
  FileName := ChangeFileExt(FFileName, '.mtl');
  FileName := ExtractFilePath(FileName) +
    StringReplace(ExtractFileName(FileName), ' ', '_', [rfReplaceAll]);
  All := FlatParts(FScene);
  Text := TTextMaker.Create;
  Library_ := TTextMaker.Create;
  Points := TRowFinder.Create(3);
  Normals := TRowFinder.Create(3);
  Spots := TRowFinder.Create(2);
  try
    { These two lines are also what the import looks for. }
    Text.Line('# File units = ' + Number(FOptions.UnitSize) + ' millimeters');
    if FOptions.YUp then
      Text.Line('# Up axis = Y')
    else
      Text.Line('# Up axis = Z');
    Text.Line('mtllib ' + ExtractFileName(FileName));
    for I := 0 to High(All) do
    begin
      if FScene.Parts[All[I].Part].Groups = nil then Continue;
      Text.Line(Format('o %s_%d', [StringReplace(All[I].Name, ' ', '_', [rfReplaceAll]), I]));
      Mirrored := PlaceSize(All[I].World) < 0;
      for J := 0 to High(FScene.Parts[All[I].Part].Groups) do
      begin
        with FScene.Parts[All[I].Part].Groups[J] do
          Text.Line('usemtl ' + FNames[Material]);
        Pictured := FPictures[FScene.Parts[All[I].Part].Groups[J].Material] <> '';
        for K := 0 to FScene.Parts[All[I].Part].Groups[J].Count div 3 - 1 do
        begin
          for L := 0 to 2 do
            with FScene.Parts[All[I].Part].Groups[J].Corners[K * 3 + L] do
            begin
              P := PointOut(PlacePoint(All[I].World, Point));
              { Parts that touch have the same point there in spite of rounding. }
              PointNo := Points.Add([RoundTo(P.X, -7), RoundTo(P.Y, -7), RoundTo(P.Z, -7)],
                IsNew);
              if IsNew then
              begin
                Text.Add('v');
                Text.Numbers([P.X, P.Y, P.Z]);
                Text.Line('');
              end;
              P := WayOut(PlaceNormal(All[I].World, Normal));
              NormalNo := Normals.Add([RoundTo(P.X, -6), RoundTo(P.Y, -6),
                RoundTo(P.Z, -6)], IsNew);
              if IsNew then
              begin
                Text.Add('vn');
                Text.Numbers([P.X, P.Y, P.Z]);
                Text.Line('');
              end;
              if Pictured then
              begin
                SpotNo := Spots.Add([RoundTo(Across, -7), RoundTo(Up, -7)], IsNew);
                if IsNew then
                begin
                  Text.Add('vt');
                  Text.Numbers([Across, Up]);
                  Text.Line('');
                end;
                Corners[L] := Format(' %d/%d/%d', [PointNo + 1, SpotNo + 1, NormalNo + 1]);
              end
              else
                Corners[L] := Format(' %d//%d', [PointNo + 1, NormalNo + 1]);
            end;
          if Mirrored then
            Text.Line('f' + Corners[0] + Corners[2] + Corners[1])
          else
            Text.Line('f' + Corners[0] + Corners[1] + Corners[2]);
        end;
      end;
    end;
    for I := 0 to High(FScene.Materials) do
      with FScene.Materials[I] do
      begin
        Library_.Line('newmtl ' + FNames[I]);
        Library_.Add('Kd');
        { The picture is multiplied by the color. }
        if FPictures[I] <> '' then
          Library_.Numbers([1, 1, 1])
        else
          Library_.Numbers([(Color and $FF) / 255, (Color shr 8 and $FF) / 255,
            (Color shr 16 and $FF) / 255]);
        Library_.Line('');
        Library_.Line('Ka 0 0 0');
        Library_.Line('Ks 0 0 0');
        Library_.Line('d ' + Number(Opacity));
        Library_.Line('illum 1');
        if FPictures[I] <> '' then
          Library_.Line('map_Kd ' + FPictures[I]);
        Library_.Line('');
      end;
    Library_.SaveTo(FileName);
    Text.SaveTo(FFileName);
  finally
    Spots.Free;
    Normals.Free;
    Points.Free;
    Library_.Free;
    Text.Free;
  end;
end;

function JsonText(const S: string): string;
var
  I: Integer;
begin
  Result := '"';
  for I := 1 to Length(S) do
    case S[I] of
      '"', '\': Result := Result + '\' + S[I];
      #0..#31: Result := Result + Format('\u%.4x', [Ord(S[I])]);
    else
      Result := Result + S[I];
    end;
  Result := Result + '"';
end;

{ How bright a color of the screen is }
function Linear(Value: Byte): Double;
begin
  Result := Value / 255;
  if Result <= 0.04045 then
    Result := Result / 12.92
  else
    Result := Power((Result + 0.055) / 1.055, 2.4);
end;

procedure TModelWriter.WriteGlb;
const
  { The names of glTF for what the numbers are }
  FloatNumbers = 5126;
  WholeNumbers = 5125;
  VertexData = 34962;
  IndexData = 34963;
var
  Data: TMemoryStream;
  Views, Accessors, Meshes, Nodes, Materials, Images, Textures: string;
  NumViews, NumAccessors, NumMeshes, NumNodes, NumImages: Integer;
  { The mesh of each part, or -1 }
  MeshOf: TIndexes;

  { Without a copy of the list each time }
  procedure Join(var List: string; const Item: string);
  var
    Old: Integer;
  begin
    Old := Length(List);
    if Old > 0 then Inc(Old);
    SetLength(List, Old + Length(Item));
    if Old > 0 then List[Old] := ',';
    if Item <> '' then Move(Item[1], List[Old + 1], Length(Item));
  end;

  { Returns the number of the piece. }
  function AddView(const Bytes; Size, Target: Integer): Integer;
  const
    Zeros: LongWord = 0;
  var
    Start: Int64;
    Item: string;
  begin
    Start := Data.Size;
    Data.WriteBuffer(Bytes, Size);
    if Size mod 4 > 0 then Data.WriteBuffer(Zeros, 4 - Size mod 4);
    Item := Format('{"buffer":0,"byteOffset":%d,"byteLength":%d', [Start, Size]);
    if Target > 0 then Item := Item + Format(',"target":%d', [Target]);
    Join(Views, Item + '}');
    Result := NumViews;
    Inc(NumViews);
  end;

  function AddAccessor(View, Kind, Count: Integer; const Shape, More: string): Integer;
  begin
    Join(Accessors, Format('{"bufferView":%d,"componentType":%d,"count":%d,"type":"%s"%s}',
      [View, Kind, Count, Shape, More]));
    Result := NumAccessors;
    Inc(NumAccessors);
  end;

  function GroupItem(const Group: TMeshGroup): string;
  var
    Rows: TRowFinder;
    Points, Ways, Spots: array of Single;
    Indexes: array of LongWord;
    I, N, V: Integer;
    P, Way, Low, Top: TVector3;
    IsNew: Boolean;
  begin
    Points := nil;
    Ways := nil;
    Spots := nil;
    Indexes := nil;
    SetLength(Points, Group.Count * 3);
    SetLength(Ways, Group.Count * 3);
    SetLength(Spots, Group.Count * 2);
    SetLength(Indexes, Group.Count);
    Low := Vector3(MaxSingle, MaxSingle, MaxSingle);
    Top := Scale3(Low, -1);
    Rows := TRowFinder.Create(8);
    try
      for I := 0 to Group.Count - 1 do
        with Group.Corners[I] do
        begin
          P := PointOut(Point);
          Way := WayOut(Normal);
          N := Rows.Add([P.X, P.Y, P.Z, RoundTo(Way.X, -6), RoundTo(Way.Y, -6),
            RoundTo(Way.Z, -6), Across, Up], IsNew);
          Indexes[I] := NtoLE(LongWord(N));
          if not IsNew then Continue;
          Points[N * 3] := P.X;
          Points[N * 3 + 1] := P.Y;
          Points[N * 3 + 2] := P.Z;
          Low := Vector3(Min(Low.X, Points[N * 3]), Min(Low.Y, Points[N * 3 + 1]),
            Min(Low.Z, Points[N * 3 + 2]));
          Top := Vector3(Max(Top.X, Points[N * 3]), Max(Top.Y, Points[N * 3 + 1]),
            Max(Top.Z, Points[N * 3 + 2]));
          Ways[N * 3] := Way.X;
          Ways[N * 3 + 1] := Way.Y;
          Ways[N * 3 + 2] := Way.Z;
          Spots[N * 2] := Across;
          { Here the first row of a picture is at 0. }
          Spots[N * 2 + 1] := 1 - Up;
        end;
      N := Rows.Count;
    finally
      Rows.Free;
    end;
    V := AddView(Points[0], N * 12, VertexData);
    Result := Format('{"attributes":{"POSITION":%d', [AddAccessor(V, FloatNumbers, N, 'VEC3',
      Format(',"min":[%s,%s,%s],"max":[%s,%s,%s]', [Number(Low.X), Number(Low.Y),
      Number(Low.Z), Number(Top.X), Number(Top.Y), Number(Top.Z)]))]);
    V := AddView(Ways[0], N * 12, VertexData);
    Result := Result + Format(',"NORMAL":%d', [AddAccessor(V, FloatNumbers, N, 'VEC3', '')]);
    if FScene.Materials[Group.Material].Image <> nil then
    begin
      V := AddView(Spots[0], N * 8, VertexData);
      Result := Result + Format(',"TEXCOORD_0":%d',
        [AddAccessor(V, FloatNumbers, N, 'VEC2', '')]);
    end;
    V := AddView(Indexes[0], Group.Count * 4, IndexData);
    Result := Result + Format('},"indices":%d,"material":%d}',
      [AddAccessor(V, WholeNumbers, Group.Count, 'SCALAR', ''), Group.Material]);
  end;

  { Everything is a tree there, so that a part has nodes of its own wherever it is. Only the
    triangles are there once. }
  function AddNode(Part: Integer; const Name: string; const Place: TPlace3): Integer;
  var
    I: Integer;
    Children, Item: string;
    M: TPlace3;
  begin
    Children := '';
    for I := 0 to High(FScene.Parts[Part].Nodes) do
      Join(Children, IntToStr(AddNode(FScene.Parts[Part].Nodes[I].Part,
        FScene.Parts[Part].Nodes[I].Name, FScene.Parts[Part].Nodes[I].Place)));
    Item := '{"name":' + JsonText(Name);
    if MeshOf[Part] >= 0 then Item := Item + Format(',"mesh":%d', [MeshOf[Part]]);
    if Children <> '' then Item := Item + ',"children":[' + Children + ']';
    M := PlaceOut(Place);
    if not CompareMem(@Place, @NoPlace3, SizeOf(Place)) then
      Item := Item + Format(',"matrix":[%s,%s,%s,0,%s,%s,%s,0,%s,%s,%s,0,%s,%s,%s,1]',
        [Number(M.X.X), Number(M.X.Y), Number(M.X.Z), Number(M.Y.X), Number(M.Y.Y),
        Number(M.Y.Z), Number(M.Z.X), Number(M.Z.Y), Number(M.Z.Z), Number(M.Origin.X),
        Number(M.Origin.Y), Number(M.Origin.Z)]);
    Join(Nodes, Item + '}');
    Result := NumNodes;
    Inc(NumNodes);
  end;

  procedure AddMaterial(const Material: TMeshMaterial);
  var
    Item: string;
    V: Integer;
  begin
    Item := '{"name":' + JsonText(Material.Name) + ',"doubleSided":true,' +
      '"pbrMetallicRoughness":{"metallicFactor":0,"roughnessFactor":1,"baseColorFactor":[';
    if Material.Image <> nil then
      Item := Item + '1,1,1,'
    else
      Item := Item + Format('%s,%s,%s,', [Number(Linear(Material.Color and $FF)),
        Number(Linear(Material.Color shr 8 and $FF)),
        Number(Linear(Material.Color shr 16 and $FF))]);
    Item := Item + Number(Material.Opacity) + ']';
    if Material.Image <> nil then
    begin
      V := AddView(Material.Image[0], Length(Material.Image), 0);
      if Material.ImageKind = '.jpg' then
        Join(Images, Format('{"bufferView":%d,"mimeType":"image/jpeg"}', [V]))
      else
        Join(Images, Format('{"bufferView":%d,"mimeType":"image/png"}', [V]));
      Join(Textures, Format('{"source":%d}', [NumImages]));
      Item := Item + Format(',"baseColorTexture":{"index":%d}', [NumImages]);
      Inc(NumImages);
    end;
    Item := Item + '}';
    if Material.Opacity < 1 then
      Item := Item + ',"alphaMode":"BLEND"'
    else if Material.ImageKind = '.png' then
      Item := Item + ',"alphaMode":"MASK"';
    Join(Materials, Item + '}');
  end;

  procedure PutWord(Stream: TStream; Value: LongWord);
  begin
    Value := NtoLE(Value);
    Stream.WriteBuffer(Value, 4);
  end;

var
  I, J, Root: Integer;
  Text: string;
  Whole: TMemoryStream;
begin
  { The format has no other unit and no other axis. }
  FOptions.UnitSize := 1000;
  FOptions.YUp := True;
  NumViews := 0;
  NumAccessors := 0;
  NumMeshes := 0;
  NumNodes := 0;
  NumImages := 0;
  Data := TMemoryStream.Create;
  Whole := TMemoryStream.Create;
  try
    MeshOf := nil;
    SetLength(MeshOf, Length(FScene.Parts));
    for I := 0 to High(FScene.Parts) do
    begin
      MeshOf[I] := -1;
      if FScene.Parts[I].Groups = nil then Continue;
      Text := '';
      for J := 0 to High(FScene.Parts[I].Groups) do
        Join(Text, GroupItem(FScene.Parts[I].Groups[J]));
      Join(Meshes, '{"name":' + JsonText(FScene.Parts[I].Name) + ',"primitives":[' + Text +
        ']}');
      MeshOf[I] := NumMeshes;
      Inc(NumMeshes);
    end;
    for I := 0 to High(FScene.Materials) do
      AddMaterial(FScene.Materials[I]);
    Root := AddNode(0, 'Model', NoPlace3);
    Text := Format('{"asset":{"version":"2.0","generator":"Scene3D"},"scene":0,' +
      '"scenes":[{"nodes":[%d]}],"nodes":[', [Root]) + Nodes + '],"meshes":[' + Meshes +
      '],"materials":[' + Materials + ']';
    if Images <> '' then
      Text := Text + ',"images":[' + Images + '],"textures":[' + Textures + ']';
    Text := Text + ',"accessors":[' + Accessors + '],"bufferViews":[' + Views +
      Format('],"buffers":[{"byteLength":%d}]}', [Data.Size]);
    while Length(Text) mod 4 > 0 do
      Text := Text + ' ';
    Whole.WriteBuffer(PAnsiChar('glTF')^, 4);
    PutWord(Whole, 2);
    PutWord(Whole, 28 + Length(Text) + Data.Size);
    PutWord(Whole, Length(Text));
    Whole.WriteBuffer(PAnsiChar('JSON')^, 4);
    Whole.WriteBuffer(Text[1], Length(Text));
    PutWord(Whole, Data.Size);
    Whole.WriteBuffer(PAnsiChar('BIN'#0)^, 4);
    Whole.WriteBuffer(Data.Memory^, Data.Size);
    SaveBytes(FFileName, Whole.Memory^, Whole.Size);
  finally
    Whole.Free;
    Data.Free;
  end;
end;

function XmlText(const S: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(S) do
    case S[I] of
      '&': Result := Result + '&amp;';
      '<': Result := Result + '&lt;';
      '>': Result := Result + '&gt;';
      '"': Result := Result + '&quot;';
      #0..#31: Result := Result + ' ';
    else
      Result := Result + S[I];
    end;
end;

{ A name of a file in an address }
function AddressText(const S: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(S) do
    if S[I] in ['A'..'Z', 'a'..'z', '0'..'9', '.', '_', '-', '/'] then
      Result := Result + S[I]
    else
      Result := Result + '%' + IntToHex(Ord(S[I]), 2);
end;

procedure TModelWriter.WriteDae;
var
  Text: TTextMaker;

  procedure AddSource(const Id, Names: string; const Values: array of Double;
    Count, Size: Integer);
  var
    I: Integer;
  begin
    Text.Line(Format('<source id="%s"><float_array id="%s-array" count="%d">',
      [Id, Id, Count * Size]));
    for I := 0 to Count * Size - 1 do
    begin
      Text.Add(Number(Values[I]));
      Text.Add(' ');
    end;
    Text.Line('</float_array><technique_common>');
    Text.Add(Format('<accessor source="#%s-array" count="%d" stride="%d">', [Id, Count,
      Size]));
    for I := 1 to Length(Names) do
      Text.Add(Format('<param name="%s" type="float"/>', [Names[I]]));
    Text.Line('</accessor></technique_common></source>');
  end;

  procedure AddGeometry(Part: Integer);
  var
    Rows: TRowFinder;
    Points, Ways, Spots: array of Double;
    Numbers: TIndexes;
    I, J, N, All: Integer;
    P, Way: TVector3;
    IsNew: Boolean;
    Id: string;
  begin
    Id := Format('geometry%d', [Part]);
    All := 0;
    for I := 0 to High(FScene.Parts[Part].Groups) do
      Inc(All, FScene.Parts[Part].Groups[I].Count);
    Points := nil;
    Ways := nil;
    Spots := nil;
    Numbers := nil;
    SetLength(Points, All * 3);
    SetLength(Ways, All * 3);
    SetLength(Spots, All * 2);
    SetLength(Numbers, All);
    All := 0;
    Rows := TRowFinder.Create(8);
    try
      for I := 0 to High(FScene.Parts[Part].Groups) do
        for J := 0 to FScene.Parts[Part].Groups[I].Count - 1 do
          with FScene.Parts[Part].Groups[I].Corners[J] do
          begin
            P := PointOut(Point);
            Way := WayOut(Normal);
            N := Rows.Add([P.X, P.Y, P.Z, RoundTo(Way.X, -6), RoundTo(Way.Y, -6),
              RoundTo(Way.Z, -6), Across, Up], IsNew);
            Numbers[All] := N;
            Inc(All);
            if not IsNew then Continue;
            Points[N * 3] := P.X;
            Points[N * 3 + 1] := P.Y;
            Points[N * 3 + 2] := P.Z;
            Ways[N * 3] := Way.X;
            Ways[N * 3 + 1] := Way.Y;
            Ways[N * 3 + 2] := Way.Z;
            Spots[N * 2] := Across;
            Spots[N * 2 + 1] := Up;
          end;
      N := Rows.Count;
    finally
      Rows.Free;
    end;
    Text.Line(Format('<geometry id="%s"><mesh>', [Id]));
    AddSource(Id + '-points', 'XYZ', Points, N, 3);
    AddSource(Id + '-normals', 'XYZ', Ways, N, 3);
    AddSource(Id + '-spots', 'ST', Spots, N, 2);
    Text.Line(Format('<vertices id="%s-vertices">' +
      '<input semantic="POSITION" source="#%0:s-points"/>' +
      '<input semantic="NORMAL" source="#%0:s-normals"/></vertices>', [Id]));
    All := 0;
    for I := 0 to High(FScene.Parts[Part].Groups) do
      with FScene.Parts[Part].Groups[I] do
      begin
        Text.Line(Format('<triangles count="%d" material="symbol%d">' +
          '<input semantic="VERTEX" source="#%s-vertices" offset="0"/>' +
          '<input semantic="TEXCOORD" source="#%2:s-spots" offset="0" set="0"/><p>',
          [Count div 3, Material, Id]));
        for J := 0 to Count - 1 do
        begin
          Text.Add(IntToStr(Numbers[All]));
          Text.Add(' ');
          Inc(All);
        end;
        Text.Line('</p></triangles>');
      end;
    Text.Line('</mesh></geometry>');
  end;

  procedure AddInside(Part: Integer);
  var
    I: Integer;
    M: TPlace3;
  begin
    if FScene.Parts[Part].Groups <> nil then
    begin
      Text.Line(Format('<instance_geometry url="#geometry%d"><bind_material>' +
        '<technique_common>', [Part]));
      for I := 0 to High(FScene.Parts[Part].Groups) do
        Text.Line(Format('<instance_material symbol="symbol%d" target="#material%0:d">' +
          '<bind_vertex_input semantic="UVMap" input_semantic="TEXCOORD" input_set="0"/>' +
          '</instance_material>', [FScene.Parts[Part].Groups[I].Material]));
      Text.Line('</technique_common></bind_material></instance_geometry>');
    end;
    for I := 0 to High(FScene.Parts[Part].Nodes) do
    begin
      Text.Add(Format('<node name="%s"><matrix>',
        [XmlText(FScene.Parts[Part].Nodes[I].Name)]));
      M := PlaceOut(FScene.Parts[Part].Nodes[I].Place);
      Text.Numbers([M.X.X, M.Y.X, M.Z.X, M.Origin.X, M.X.Y, M.Y.Y, M.Z.Y, M.Origin.Y,
        M.X.Z, M.Y.Z, M.Z.Z, M.Origin.Z, 0, 0, 0, 1]);
      Text.Line(Format('</matrix><instance_node url="#part%d"/></node>',
        [FScene.Parts[Part].Nodes[I].Part]));
    end;
  end;

var
  I: Integer;
  Axis, Now_: string;
begin
  WritePictures;
  Axis := 'Z_UP';
  if FOptions.YUp then Axis := 'Y_UP';
  Now_ := FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', Now);
  Text := TTextMaker.Create;
  try
    Text.Line('<?xml version="1.0" encoding="utf-8"?>');
    Text.Line('<COLLADA xmlns="http://www.collada.org/2005/11/COLLADASchema" ' +
      'version="1.4.1">');
    Text.Line(Format('<asset><contributor><authoring_tool>Scene3D</authoring_tool>' +
      '</contributor><created>%s</created><modified>%0:s</modified>' +
      '<unit name="unit" meter="%s"/><up_axis>%s</up_axis></asset>',
      [Now_, Number(FOptions.UnitSize / 1000), Axis]));
    Text.Line('<library_images>');
    for I := 0 to High(FPictures) do
      if FPictures[I] <> '' then
        Text.Line(Format('<image id="image%d"><init_from>%s</init_from></image>',
          [I, AddressText(FPictures[I])]));
    Text.Line('</library_images>');
    Text.Line('<library_materials>');
    for I := 0 to High(FScene.Materials) do
      Text.Line(Format('<material id="material%d" name="%s">' +
        '<instance_effect url="#effect%0:d"/></material>',
        [I, XmlText(FScene.Materials[I].Name)]));
    Text.Line('</library_materials>');
    Text.Line('<library_effects>');
    for I := 0 to High(FScene.Materials) do
      with FScene.Materials[I] do
      begin
        Text.Add(Format('<effect id="effect%d"><profile_COMMON>', [I]));
        if FPictures[I] <> '' then
          Text.Add(Format('<newparam sid="surface%d"><surface type="2D"><init_from>' +
            'image%0:d</init_from></surface></newparam><newparam sid="sampler%0:d">' +
            '<sampler2D><source>surface%0:d</source></sampler2D></newparam>', [I]));
        Text.Add('<technique sid="common"><lambert><diffuse>');
        if FPictures[I] <> '' then
          Text.Add(Format('<texture texture="sampler%d" texcoord="UVMap"/>', [I]))
        else
          Text.Add(Format('<color>%s %s %s 1</color>', [Number((Color and $FF) / 255),
            Number((Color shr 8 and $FF) / 255), Number((Color shr 16 and $FF) / 255)]));
        Text.Add('</diffuse>');
        if Opacity < 1 then
          Text.Add(Format('<transparent opaque="A_ONE"><color>1 1 1 1</color></transparent>' +
            '<transparency><float>%s</float></transparency>', [Number(Opacity)]));
        Text.Line('</lambert></technique></profile_COMMON></effect>');
      end;
    Text.Line('</library_effects>');
    Text.Line('<library_geometries>');
    for I := 0 to High(FScene.Parts) do
      if FScene.Parts[I].Groups <> nil then AddGeometry(I);
    Text.Line('</library_geometries>');
    Text.Line('<library_nodes>');
    for I := 1 to High(FScene.Parts) do
    begin
      Text.Line(Format('<node id="part%d" name="%s">', [I, XmlText(FScene.Parts[I].Name)]));
      AddInside(I);
      Text.Line('</node>');
    end;
    Text.Line('</library_nodes>');
    Text.Line('<library_visual_scenes><visual_scene id="scene"><node name="Model">');
    AddInside(0);
    Text.Line('</node></visual_scene></library_visual_scenes>');
    Text.Line('<scene><instance_visual_scene url="#scene"/></scene>');
    Text.Line('</COLLADA>');
    Text.SaveTo(FFileName);
  finally
    Text.Free;
  end;
end;

procedure TModelWriter.WriteDxf;
var
  Text: TTextMaker;
  All: TFlatParts;
  I, J, K, L: Integer;

  procedure Pair(Code: Integer; const Value: string);
  begin
    Text.Line(IntToStr(Code));
    Text.Line(Value);
  end;

  procedure AddPoint(Code: Integer; const P: TVector3);
  var
    Q: TVector3;
  begin
    Q := PointOut(PlacePoint(All[I].World, P));
    Pair(Code, Number(Q.X));
    Pair(Code + 10, Number(Q.Y));
    Pair(Code + 20, Number(Q.Z));
  end;

  function UnitCode: Integer;
  begin
    Result := 4;
    if SameValue(FOptions.UnitSize, 10, 1e-6) then Result := 5;
    if SameValue(FOptions.UnitSize, 1000, 1e-6) then Result := 6;
    if SameValue(FOptions.UnitSize, 25.4, 1e-6) then Result := 1;
    if SameValue(FOptions.UnitSize, 304.8, 1e-6) then Result := 2;
  end;

begin
  All := FlatParts(FScene);
  Text := TTextMaker.Create;
  try
    Pair(0, 'SECTION');
    Pair(2, 'HEADER');
    Pair(9, '$ACADVER');
    Pair(1, 'AC1009');
    Pair(9, '$INSUNITS');
    Pair(70, IntToStr(UnitCode));
    Pair(0, 'ENDSEC');
    Pair(0, 'SECTION');
    Pair(2, 'ENTITIES');
    for I := 0 to High(All) do
      with FScene.Parts[All[I].Part] do
      begin
        for J := 0 to High(Groups) do
          for K := 0 to Groups[J].Count div 3 - 1 do
          begin
            Pair(0, '3DFACE');
            Pair(8, 'FACES');
            for L := 0 to 2 do
              AddPoint(10 + L, Groups[J].Corners[K * 3 + L].Point);
            AddPoint(13, Groups[J].Corners[K * 3 + 2].Point);
            { No side is drawn. The edges come as lines. }
            Pair(70, '15');
          end;
        for J := 0 to Length(Lines) div 2 - 1 do
        begin
          Pair(0, 'LINE');
          Pair(8, 'EDGES');
          AddPoint(10, Lines[J * 2]);
          AddPoint(11, Lines[J * 2 + 1]);
        end;
      end;
    Pair(0, 'ENDSEC');
    Pair(0, 'EOF');
    Text.SaveTo(FFileName);
  finally
    Text.Free;
  end;
end;

function DefaultExport(const FileName: string): TExportOptions;
var
  Kind: string;
begin
  Kind := LowerCase(ExtractFileExt(FileName));
  Result.UnitSize := 1;
  Result.OnlySelected := False;
  Result.YUp := (Kind = '.obj') or (Kind = '.glb');
  if Kind = '.glb' then Result.UnitSize := 1000;
end;

procedure ExportModel(Model: TSketchModel; const FileName: string);
begin
  ExportModel(Model, FileName, DefaultExport(FileName));
end;

procedure ExportModel(Model: TSketchModel; const FileName: string;
  const Options: TExportOptions);
var
  Writer: TModelWriter;
  Kind: string;
begin
  Kind := LowerCase(ExtractFileExt(FileName));
  if (Kind <> '.stl') and (Kind <> '.obj') and (Kind <> '.glb') and (Kind <> '.dae') and
    (Kind <> '.dxf') then
    raise ESketchError.Create('OBJ, STL, GLB, DAE, DXF 파일로만 내보낼 수 있습니다.');
  Writer := TModelWriter.Create;
  try
    Writer.FScene := TakeMeshes(Model, Options.OnlySelected);
    Writer.FFileName := FileName;
    Writer.FOptions := Options;
    Writer.FindNames;
    if Kind = '.stl' then
      Writer.WriteStl
    else if Kind = '.obj' then
      Writer.WriteObj
    else if Kind = '.glb' then
      Writer.WriteGlb
    else if Kind = '.dae' then
      Writer.WriteDae
    else
      Writer.WriteDxf;
  finally
    Writer.Free;
  end;
end;

initialization
  Dots := DefaultFormatSettings;
  Dots.DecimalSeparator := '.';
  Dots.ThousandSeparator := #0;
end.
