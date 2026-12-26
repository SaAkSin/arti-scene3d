{ Reads the 3D files of other programs: .stl, .obj with its .mtl, .glb and .gltf, and .dae.
  The parts of the file become groups, and components where one is there more than once. }
unit Scene3D.Sketch.Import;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Classes, Math, StrUtils, base64, fpjson, jsonparser, DOM, XMLRead,
  Scene3D.Geometry, Scene3D.Sketch.Model, Scene3D.Sketch.Mesh, Scene3D.Sketch.MeshBuild,
  Scene3D.Sketch.Images;

type
  TUpAxis = (uaFile, uaY, uaZ);

  TImportOptions = record
    { How long one unit of the file is, in millimeters. Zero takes what the file tells, or
      else a millimeter. Those of glTF are always meters. }
    UnitSize: Double;
    { uaFile takes what the file tells, or else what is usual in such files. }
    UpAxis: TUpAxis;
    { Triangles in one plane become one face. }
    Merge: Boolean;
  end;

const
  ImportKinds: array[0..4] of string = ('.obj', '.stl', '.glb', '.gltf', '.dae');
  DefaultImport: TImportOptions = (UnitSize: 0; UpAxis: uaFile; Merge: True);

{ Whether the extension is one of ImportKinds }
function IsModelFile(const FileName: string): Boolean;
{ Whether the file tells itself how long its unit is and which axis goes up. The user can be
  asked otherwise. }
function KnowsUnit(const FileName: string): Boolean;
{ Raises ESketchError, which tells the user why the file cannot be read }
function ReadModel(const FileName: string; const Options: TImportOptions): TSketchState;
{ Adds it to a model, between BeginChange and EndChange. Returns the number of its place. }
function ImportModel(Model: TSketchModel; const FileName: string;
  const Options: TImportOptions): Integer;

implementation

type
  TReadNode = record
    Name: string;
    { Or -1 }
    Mesh: Integer;
    Place: TPlace3;
    Children: TIndexes;
    { What becomes of it, once that is known }
    Done, Empty: Boolean;
    Made: TSketchPlace;
  end;

  TReadMesh = record
    Name: string;
    Builder: TMeshBuilder;
    { The part that it became, or -1 }
    Part: Integer;
  end;

  TModelReader = class
  private
    FFileName: string;
    FOptions: TImportOptions;
    FUnitSize: Double;
    FYUp: Boolean;
    FNodes: array of TReadNode;
    FMeshes: array of TReadMesh;
    FMaterials: TSketchMaterials;
    { Those that nothing else is around }
    FRoots: TIndexes;
    FState: TSketchState;
    procedure Fail;
    procedure SetUnits(UnitSize: Double; YUp: Boolean);
    function WayIn(const V: TVector3): TVector3;
    function PointIn(const P: TVector3): TVector3;
    function PlaceIn(const M: TPlace3): TPlace3;
    function AddMesh(const Name: string): TMeshBuilder;
    function AddNode(const Name: string; Mesh: Integer; const Place: TPlace3): Integer;
    { One that is only white and has no name of its own is none. }
    function AddMaterial(const Name: string; Color: LongWord; Opacity: Double;
      const Image: TBytes): Integer;
    function IsPictured(Material: Integer): Boolean;
    function ReadPictureFile(Name: string): TBytes;
    function PartOf(const Name: string; const Content: TSketchContent): Integer;
    procedure MakeNode(Index, Depth: Integer);
    procedure MakeState;
    procedure ReadStl;
    procedure ReadObj;
    procedure ReadGltf;
    procedure ReadDae;
  public
    destructor Destroy; override;
  end;

const
  MaxFaces = 2000000;

var
  Dots: TFormatSettings;

destructor TModelReader.Destroy;
var
  I: Integer;
begin
  for I := 0 to High(FMeshes) do
    FMeshes[I].Builder.Free;
  inherited Destroy;
end;

procedure TModelReader.Fail;
begin
  raise ESketchError.Create('파일이 손상되었거나 알 수 없는 형식이라 읽을 수 없습니다.');
end;

procedure TModelReader.SetUnits(UnitSize: Double; YUp: Boolean);
begin
  FUnitSize := UnitSize;
  if FOptions.UnitSize > 0 then FUnitSize := FOptions.UnitSize;
  FYUp := YUp;
  if FOptions.UpAxis <> uaFile then FYUp := FOptions.UpAxis = uaY;
end;

function TModelReader.WayIn(const V: TVector3): TVector3;
begin
  if FYUp then
    Result := Vector3(V.X, -V.Z, V.Y)
  else
    Result := V;
end;

function TModelReader.PointIn(const P: TVector3): TVector3;
begin
  Result := Scale3(WayIn(P), FUnitSize);
end;

function TModelReader.PlaceIn(const M: TPlace3): TPlace3;
begin
  Result.X := WayIn(M.X);
  Result.Y := WayIn(M.Y);
  Result.Z := WayIn(M.Z);
  if FYUp then
  begin
    Result.Y := Scale3(WayIn(M.Z), -1);
    Result.Z := WayIn(M.Y);
  end;
  Result.Origin := PointIn(M.Origin);
end;

function TModelReader.AddMesh(const Name: string): TMeshBuilder;
begin
  Result := TMeshBuilder.Create;
  Result.Merge := FOptions.Merge;
  SetLength(FMeshes, Length(FMeshes) + 1);
  FMeshes[High(FMeshes)].Name := Name;
  FMeshes[High(FMeshes)].Builder := Result;
  FMeshes[High(FMeshes)].Part := -1;
end;

function TModelReader.AddNode(const Name: string; Mesh: Integer;
  const Place: TPlace3): Integer;
begin
  Result := Length(FNodes);
  SetLength(FNodes, Result + 1);
  FNodes[Result].Name := Name;
  FNodes[Result].Mesh := Mesh;
  FNodes[Result].Place := Place;
end;

function TModelReader.AddMaterial(const Name: string; Color: LongWord; Opacity: Double;
  const Image: TBytes): Integer;
begin
  if (Image = nil) and (Opacity >= 1) and (Color = $FFFFFF) and
    ((Name = '') or SameText(Name, 'Default')) then Exit(0);
  Result := Length(FMaterials) + 1;
  SetLength(FMaterials, Result);
  FMaterials[Result - 1] := Default(TSketchMaterial);
  FMaterials[Result - 1].Name := Name;
  if Name = '' then FMaterials[Result - 1].Name := Format('재질 %d', [Result]);
  FMaterials[Result - 1].Color := Color;
  FMaterials[Result - 1].Opacity := EnsureRange(Opacity, 0, 1);
  FMaterials[Result - 1].Image := Image;
end;

function TModelReader.IsPictured(Material: Integer): Boolean;
begin
  Result := (Material > 0) and (FMaterials[Material - 1].Image <> nil);
end;

function IsPicture(const Data: TBytes): Boolean;
begin
  Result := (Length(Data) > 8) and ((Data[0] = $89) and (Data[1] = Ord('P')) or
    (Data[0] = $FF) and (Data[1] = $D8) or (Data[0] = Ord('B')) and (Data[1] = Ord('M')));
end;

{ The %20 and so on of an address }
function PlainAddress(const S: string): string;
var
  I, Code: Integer;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    if (S[I] = '%') and TryStrToInt('$' + Copy(S, I + 1, 2), Code) then
    begin
      Result := Result + AnsiChar(Code);
      Inc(I, 3);
      Continue;
    end;
    Result := Result + S[I];
    Inc(I);
  end;
end;

{ Beside the model, also when it was somewhere else on the computer that wrote it. Nil when
  there is no picture that can be read. Nothing outside of the folder of the model is
  opened. }
function TModelReader.ReadPictureFile(Name: string): TBytes;
var
  Folder: string;
begin
  Result := nil;
  Name := StringReplace(Trim(Name), '\', '/', [rfReplaceAll]);
  if StartsText('file://', Name) then Delete(Name, 1, 7);
  Folder := ExtractFilePath(FFileName);
  if (Name = '') or (Pos('://', Name) > 0) then Exit;
  if (Name[1] = '/') or (Pos(':', Name) > 0) or (Pos('..', Name) > 0) or
    not FileExists(Folder + Name) then
    Name := ExtractFileName(Name);
  if not FileExists(Folder + Name) then Exit;
  try
    Result := ReadFile(Folder + Name);
  except
    on ESketchError do Exit(nil);
  end;
  if not IsPicture(Result) then Result := nil;
end;

{ Making the model }

function TModelReader.PartOf(const Name: string; const Content: TSketchContent): Integer;
begin
  Result := Length(FState.Parts);
  SetLength(FState.Parts, Result + 1);
  FState.Parts[Result] := Default(TSketchPart);
  FState.Parts[Result].Name := Name;
  FState.Parts[Result].Content := Content;
end;

procedure TModelReader.MakeNode(Index, Depth: Integer);
var
  Content: TSketchContent;
  I, Child, Mesh: Integer;
  Place: TSketchPlace;
begin
  if FNodes[Index].Done then Exit;
  if Depth > 200 then Fail;
  FNodes[Index].Done := True;
  FNodes[Index].Empty := True;
  Content := Default(TSketchContent);
  Mesh := FNodes[Index].Mesh;
  if (Mesh >= 0) and (FMeshes[Mesh].Builder.NumFaces > 0) then
  begin
    if FMeshes[Mesh].Part < 0 then
    begin
      I := PartOf(FMeshes[Mesh].Name, FMeshes[Mesh].Builder.Content);
      FMeshes[Mesh].Part := I;
    end;
    SetLength(Content.Places, 1);
    Content.Places[0].Part := FMeshes[Mesh].Part;
    Content.Places[0].Place := NoPlace3;
    Content.Places[0].Name := FMeshes[Mesh].Name;
  end;
  for I := 0 to High(FNodes[Index].Children) do
  begin
    Child := FNodes[Index].Children[I];
    if (Child < 0) or (Child > High(FNodes)) then Fail;
    MakeNode(Child, Depth + 1);
    if FNodes[Child].Empty then Continue;
    SetLength(Content.Places, Length(Content.Places) + 1);
    Content.Places[High(Content.Places)] := FNodes[Child].Made;
  end;
  if Content.Places = nil then Exit;
  { A part that is flat has no way back, and nothing could be done with it. }
  if Abs(PlaceSize(FNodes[Index].Place)) < 1e-12 then Exit;
  if Length(Content.Places) = 1 then
  begin
    Place := Content.Places[0];
    Place.Place := PlaceInside(FNodes[Index].Place, Place.Place);
    if (Place.Name = '') or (Mesh >= 0) and (FNodes[Index].Name <> '') then
      Place.Name := FNodes[Index].Name;
  end
  else
  begin
    Place := Default(TSketchPlace);
    Place.Name := FNodes[Index].Name;
    Place.Place := FNodes[Index].Place;
    Place.Part := PartOf(Place.Name, Content);
  end;
  FNodes[Index].Made := Place;
  FNodes[Index].Empty := False;
end;

procedure TModelReader.MakeState;
var
  Uses_: TIndexes;
  I, J: Integer;
  Name: string;
begin
  FState := Default(TSketchState);
  FState.UntaggedColor := UsualUntagged;
  for I := 0 to High(FRoots) do
  begin
    MakeNode(FRoots[I], 0);
    if FNodes[FRoots[I]].Empty then Continue;
    SetLength(FState.Places, Length(FState.Places) + 1);
    FState.Places[High(FState.Places)] := FNodes[FRoots[I]].Made;
  end;
  if FState.Places = nil then
    raise ESketchError.Create('파일에 가져올 면이 없습니다.');
  Name := ChangeFileExt(ExtractFileName(FFileName), '');
  if Length(FState.Places) = 1 then
  begin
    FState.Places[0].Name := Name;
    FState.Parts[FState.Places[0].Part].Name := Name;
  end;
  { Those that are there only once are groups. }
  Uses_ := nil;
  SetLength(Uses_, Length(FState.Parts));
  for I := 0 to High(FState.Places) do
    Inc(Uses_[FState.Places[I].Part]);
  for I := 0 to High(FState.Parts) do
    for J := 0 to High(FState.Parts[I].Content.Places) do
      Inc(Uses_[FState.Parts[I].Content.Places[J].Part]);
  for I := 0 to High(FState.Parts) do
  begin
    FState.Parts[I].IsGroup := Uses_[I] < 2;
    if FState.Parts[I].Name = '' then
      FState.Parts[I].Name := Name;
  end;
  for I := 0 to High(FMaterials) do
    if FMaterials[I].Image <> nil then
    begin
      J := 0;
      while (J <= High(FMeshes)) and (FMaterials[I].Width = 0) do
      begin
        FMeshes[J].Builder.PictureSize(I + 1, FMaterials[I].Width, FMaterials[I].Height);
        Inc(J);
      end;
      if FMaterials[I].Width > 0 then Continue;
      FMaterials[I].Width := 1000;
      FMaterials[I].Height := 1000;
    end;
  FState.Materials := FMaterials;
end;

{ STL }

procedure TModelReader.ReadStl;
var
  Data: TBytes;
  Builder: TMeshBuilder;
  Count, I, J: Integer;
  Numbers: array[0..11] of Single;
  P: array[0..2] of TVector3;
  Size: LongWord;

  procedure AddTriangle;
  begin
    Builder.AddFace([Builder.AddPoint(PointIn(P[0])), Builder.AddPoint(PointIn(P[1])),
      Builder.AddPoint(PointIn(P[2]))], 0, nil, []);
  end;

  procedure ReadText;
  var
    Text, Word_: string;
    At, N, K: Integer;

    function NextWord: string;
    var
      Start: Integer;
    begin
      while (At <= Length(Text)) and (Text[At] <= ' ') do
        Inc(At);
      Start := At;
      while (At <= Length(Text)) and (Text[At] > ' ') do
        Inc(At);
      Result := Copy(Text, Start, At - Start);
    end;

  var
    V: array[0..2] of Double;
  begin
    SetString(Text, PAnsiChar(@Data[0]), Length(Data));
    At := 1;
    N := 0;
    repeat
      Word_ := NextWord;
      if not SameText(Word_, 'vertex') then Continue;
      for K := 0 to 2 do
        if not TryStrToFloat(NextWord, V[K], Dots) then Fail;
      P[N] := Vector3(V[0], V[1], V[2]);
      Inc(N);
      if N < 3 then Continue;
      N := 0;
      AddTriangle;
    until Word_ = '';
  end;

begin
  SetUnits(1, False);
  Data := ReadFile(FFileName);
  if Length(Data) < 15 then Fail;
  Builder := AddMesh('');
  Size := 0;
  if Length(Data) >= 84 then Move(Data[80], Size, 4);
  Size := LEtoN(Size);
  if (Length(Data) >= 84) and (84 + Int64(Size) * 50 <= Length(Data)) and
    ((84 + Int64(Size) * 50 = Length(Data)) or (Data[0] <> Ord('s'))) then
  begin
    if Size > MaxFaces then
      raise ESketchError.Create('면이 너무 많아 가져올 수 없습니다.');
    Count := Size;
    for I := 0 to Count - 1 do
    begin
      Move(Data[84 + I * 50], Numbers, 48);
      for J := 3 to 11 do
        if IsNan(Numbers[J]) or IsInfinite(Numbers[J]) then Fail;
      for J := 0 to 2 do
        P[J] := Vector3(Numbers[3 + J * 3], Numbers[4 + J * 3], Numbers[5 + J * 3]);
      AddTriangle;
    end;
  end
  else
    ReadText;
  FRoots := TIndexes.Create(AddNode('', 0, NoPlace3));
end;

{ OBJ }

type
  { Goes through the words of a text without copies of it }
  TLineReader = record
    Text: PAnsiChar;
    At, Size: Integer;
    { Within the line }
    Stop: Integer;
    function NextLine: Boolean;
    function NextWord: string;
    function Rest: string;
    function NextNumber(out Value: Double): Boolean;
  end;

function TLineReader.NextLine: Boolean;
begin
  At := Stop;
  while (At < Size) and (Text[At] in [#0..' ']) do
    Inc(At);
  Result := At < Size;
  Stop := At;
  { A line goes on after a backslash. }
  while (Stop < Size) and (not (Text[Stop] in [#10, #13]) or
    (Text[Stop] = #10) and (Text[Stop - 1] = '\') or
    (Text[Stop] = #13) and (Text[Stop - 1] = '\') or
    (Text[Stop] = #10) and (Text[Stop - 1] = #13) and (Stop > 1) and
    (Text[Stop - 2] = '\')) do
    Inc(Stop);
end;

function TLineReader.NextWord: string;
var
  Start: Integer;
begin
  while (At < Stop) and (Text[At] in [#0..' ', '\']) do
    Inc(At);
  Start := At;
  while (At < Stop) and (Text[At] > ' ') do
    Inc(At);
  SetString(Result, Text + Start, At - Start);
end;

function TLineReader.Rest: string;
begin
  SetString(Result, Text + At, Stop - At);
  Result := Trim(Result);
  At := Stop;
end;

function TLineReader.NextNumber(out Value: Double): Boolean;
begin
  Result := TryStrToFloat(NextWord, Value, Dots) and not IsNan(Value) and
    not IsInfinite(Value);
  if not Result then Value := 0;
end;

function NewLines(const Data: TBytes): TLineReader;
begin
  Result := Default(TLineReader);
  if Data = nil then Exit;
  Result.Text := @Data[0];
  Result.Size := Length(Data);
end;

procedure TModelReader.ReadObj;
var
  Points, Lights: TVectors;
  Spots: array of Double;
  NumPoints, NumLights, NumSpots, Faces: Integer;
  { The points of the file in the current object, or -1 }
  Mine: TIndexes;
  Names: TStringList;
  Builder: TMeshBuilder;
  Material: Integer;

  procedure ReadLibrary(const FileName: string);
  var
    Data, Image: TBytes;
    Lines: TLineReader;
    Name, Key, Picture: string;
    Color: LongWord;
    Opacity, V: Double;
    I: Integer;

    procedure Finish;
    begin
      if Name = '' then Exit;
      Image := ReadPictureFile(Picture);
      Names.AddObject(Name, TObject(PtrInt(AddMaterial(Name, Color, Opacity, Image))));
    end;

  begin
    if not FileExists(FileName) then Exit;
    Data := ReadFile(FileName);
    Lines := NewLines(Data);
    Name := '';
    Picture := '';
    Color := $FFFFFF;
    Opacity := 1;
    while Lines.NextLine do
    begin
      Key := LowerCase(Lines.NextWord);
      if Key = 'newmtl' then
      begin
        Finish;
        Name := Lines.Rest;
        Picture := '';
        Color := $FFFFFF;
        Opacity := 1;
      end
      else if Key = 'kd' then
      begin
        Color := 0;
        for I := 0 to 2 do
          if Lines.NextNumber(V) then
            Color := Color or LongWord(Round(EnsureRange(V, 0, 1) * 255)) shl (I * 8);
      end
      else if (Key = 'd') and Lines.NextNumber(V) then
        Opacity := V
      else if (Key = 'tr') and Lines.NextNumber(V) then
        Opacity := 1 - V
      else if Key = 'map_kd' then
      begin
        Picture := Lines.Rest;
        { Options such as "-s 1 1 1" are in front of the name. }
        while StartsStr('-', Picture) do
        begin
          Delete(Picture, 1, Pos(' ', Picture + ' '));
          while (Pos(' ', Picture) > 0) and
            (TryStrToFloat(Copy(Picture, 1, Pos(' ', Picture) - 1), V, Dots) or
            MatchText(Copy(Picture, 1, Pos(' ', Picture) - 1), ['on', 'off'])) do
            Delete(Picture, 1, Pos(' ', Picture));
          Picture := Trim(Picture);
        end;
      end;
    end;
    Finish;
  end;

  procedure StartObject(const Name: string);
  var
    I: Integer;
  begin
    if (Builder <> nil) and (Builder.NumFaces = 0) then
    begin
      FMeshes[High(FMeshes)].Name := Name;
      FNodes[High(FNodes)].Name := Name;
      Exit;
    end;
    Builder := AddMesh(Name);
    I := AddNode(Name, High(FMeshes), NoPlace3);
    FRoots := Concat(FRoots, TIndexes.Create(I));
    for I := 0 to High(Mine) do
      Mine[I] := -1;
  end;

  { Such as 3, 3/1, 3//2 and 3/1/2. Less than zero counts from the end. }
  procedure ReadFaceLine(var Lines: TLineReader);
  var
    Loop, SpotNumbers, LightNumbers: TIndexes;
    MyLights: TVectors;
    MySpots: array of Double;
    Word_: string;
    I, N, Part, Value: Integer;
    Parts: array[0..2] of Integer;
    HasLights, HasSpots: Boolean;
  begin
    Loop := nil;
    SpotNumbers := nil;
    LightNumbers := nil;
    HasLights := True;
    HasSpots := True;
    repeat
      Word_ := Lines.NextWord;
      if (Word_ = '') or (Word_[1] = '#') then Break;
      Parts[0] := 0;
      Parts[1] := 0;
      Parts[2] := 0;
      for Part := 0 to 2 do
      begin
        N := Pos('/', Word_ + '/');
        if N > 1 then
          if not TryStrToInt(Copy(Word_, 1, N - 1), Parts[Part]) then Fail;
        Delete(Word_, 1, N);
        if Word_ = '' then Break;
      end;
      if Parts[0] < 0 then Inc(Parts[0], NumPoints + 1);
      if Parts[1] < 0 then Inc(Parts[1], NumSpots + 1);
      if Parts[2] < 0 then Inc(Parts[2], NumLights + 1);
      if (Parts[0] < 1) or (Parts[0] > NumPoints) then Fail;
      N := Length(Loop);
      SetLength(Loop, N + 1);
      SetLength(SpotNumbers, N + 1);
      SetLength(LightNumbers, N + 1);
      if Length(Mine) < NumPoints then
      begin
        I := Length(Mine);
        SetLength(Mine, Length(Points));
        for I := I to High(Mine) do
          Mine[I] := -1;
      end;
      Value := Mine[Parts[0] - 1];
      if Value < 0 then
      begin
        Value := Builder.AddPoint(Points[Parts[0] - 1]);
        Mine[Parts[0] - 1] := Value;
      end;
      Loop[N] := Value;
      SpotNumbers[N] := Parts[1] - 1;
      LightNumbers[N] := Parts[2] - 1;
      HasSpots := HasSpots and (Parts[1] > 0) and (Parts[1] <= NumSpots);
      HasLights := HasLights and (Parts[2] > 0) and (Parts[2] <= NumLights);
    until False;
    if Length(Loop) < 3 then Exit;
    MyLights := nil;
    MySpots := nil;
    if HasLights then
    begin
      SetLength(MyLights, Length(Loop));
      for I := 0 to High(Loop) do
        MyLights[I] := Lights[LightNumbers[I]];
    end;
    if HasSpots and IsPictured(Material) then
    begin
      SetLength(MySpots, Length(Loop) * 2);
      for I := 0 to High(Loop) do
      begin
        MySpots[I * 2] := Spots[SpotNumbers[I] * 2];
        MySpots[I * 2 + 1] := Spots[SpotNumbers[I] * 2 + 1];
      end;
    end;
    Builder.AddFace(Loop, Material, MyLights, MySpots);
    Inc(Faces, Length(Loop) - 2);
    if Faces > MaxFaces then
      raise ESketchError.Create('면이 너무 많아 가져올 수 없습니다.');
  end;

var
  Data: TBytes;
  Lines: TLineReader;
  Key, Text: string;
  X, Y, Z, Size: Double;
  YUp: Boolean;
  I: Integer;
begin
  Data := ReadFile(FFileName);
  if Data = nil then Fail;
  Points := nil;
  Lights := nil;
  Spots := nil;
  Mine := nil;
  NumPoints := 0;
  NumLights := 0;
  NumSpots := 0;
  Faces := 0;
  Material := 0;
  Size := 1;
  YUp := True;
  SetUnits(Size, YUp);
  Builder := nil;
  Names := TStringList.Create;
  try
    Names.CaseSensitive := True;
    StartObject('');
    Lines := NewLines(Data);
    while Lines.NextLine do
    begin
      Key := Lines.NextWord;
      if Key = 'v' then
      begin
        if NumPoints = Length(Points) then SetLength(Points, NumPoints * 2 + 256);
        if not (Lines.NextNumber(X) and Lines.NextNumber(Y) and Lines.NextNumber(Z)) then
          Fail;
        Points[NumPoints] := PointIn(Vector3(X, Y, Z));
        Inc(NumPoints);
      end
      else if Key = 'vn' then
      begin
        if NumLights = Length(Lights) then SetLength(Lights, NumLights * 2 + 256);
        Lines.NextNumber(X);
        Lines.NextNumber(Y);
        Lines.NextNumber(Z);
        Lights[NumLights] := Normalize3(WayIn(Vector3(X, Y, Z)));
        Inc(NumLights);
      end
      else if Key = 'vt' then
      begin
        if NumSpots * 2 = Length(Spots) then SetLength(Spots, NumSpots * 4 + 512);
        Lines.NextNumber(Spots[NumSpots * 2]);
        Lines.NextNumber(Spots[NumSpots * 2 + 1]);
        Inc(NumSpots);
      end
      else if Key = 'f' then
        ReadFaceLine(Lines)
      else if Key = 'o' then
        StartObject(Lines.Rest)
      else if Key = 'usemtl' then
      begin
        I := Names.IndexOf(Lines.Rest);
        Material := 0;
        if I >= 0 then Material := PtrInt(Names.Objects[I]);
      end
      else if Key = 'mtllib' then
      begin
        Text := StringReplace(Lines.Rest, '\', '/', [rfReplaceAll]);
        ReadLibrary(ExtractFilePath(FFileName) + ExtractFileName(Text));
      end
      else if (Key = '#') and (NumPoints = 0) then
      begin
        { What our own export and some others write there }
        Text := LowerCase(Lines.Rest);
        if StartsStr('file units = ', Text) then
        begin
          Delete(Text, 1, 13);
          if Pos(' ', Text) > 0 then
            if TryStrToFloat(Copy(Text, 1, Pos(' ', Text) - 1), X, Dots) and (X > 0) then
              Size := X;
          if Text = 'inches' then Size := 25.4;
          if Text = 'feet' then Size := 304.8;
          if Text = 'meters' then Size := 1000;
          if Text = 'centimeters' then Size := 10;
        end;
        if Text = 'up axis = z' then YUp := False;
        SetUnits(Size, YUp);
      end;
    end;
  finally
    Names.Free;
  end;
end;

{ glTF }

function ScreenColor(Value: Double): LongWord;
begin
  Value := EnsureRange(Value, 0, 1);
  if Value <= 0.0031308 then
    Value := Value * 12.92
  else
    Value := 1.055 * Power(Value, 1 / 2.4) - 0.055;
  Result := Round(Value * 255);
end;

function BytesOf64(const Text: string): TBytes;
var
  Plain: string;
begin
  Plain := DecodeStringBase64(Text);
  Result := nil;
  SetLength(Result, Length(Plain));
  if Plain <> '' then Move(Plain[1], Result[0], Length(Plain));
end;

procedure TModelReader.ReadGltf;
type
  TNumbers = array of Double;
var
  Root: TJSONObject;
  Buffers: array of TBytes;
  { For each material and its picture in the file }
  MaterialNumbers: TIndexes;

  function ItemOf(const ListName: string; Index: Integer): TJSONObject;
  var
    List: TJSONArray;
  begin
    List := Root.Get(ListName, TJSONArray(nil));
    if (List = nil) or (Index < 0) or (Index >= List.Count) or
      not (List[Index] is TJSONObject) then Fail;
    Result := List.Objects[Index];
  end;

  function CountOf(const ListName: string): Integer;
  var
    List: TJSONArray;
  begin
    List := Root.Get(ListName, TJSONArray(nil));
    Result := 0;
    if List <> nil then Result := List.Count;
  end;

  function NumbersOf(Item: TJSONObject; const Name: string; Count: Integer): TNumbers;
  var
    List: TJSONArray;
    I: Integer;
  begin
    Result := nil;
    List := Item.Get(Name, TJSONArray(nil));
    if (List = nil) or (List.Count < Count) then Exit;
    SetLength(Result, Count);
    for I := 0 to Count - 1 do
      Result[I] := List.Floats[I];
  end;

  function AddressData(const Address: string): TBytes;
  var
    Name: string;
  begin
    if StartsText('data:', Address) then
      Exit(BytesOf64(Copy(Address, Pos(',', Address) + 1, MaxInt)));
    Name := PlainAddress(Address);
    if (Pos('..', Name) > 0) or (Pos(':', Name) > 0) or StartsStr('/', Name) then Fail;
    Result := ReadFile(ExtractFilePath(FFileName) + Name);
  end;

  procedure ViewOf(Index: Integer; out Buffer, Start, Size, Step: Integer);
  var
    View: TJSONObject;
  begin
    View := ItemOf('bufferViews', Index);
    Buffer := View.Get('buffer', 0);
    Start := View.Get('byteOffset', 0);
    Size := View.Get('byteLength', 0);
    Step := View.Get('byteStride', 0);
    if (Buffer < 0) or (Buffer > High(Buffers)) or (Start < 0) or (Size < 0) or
      (Int64(Start) + Size > Length(Buffers[Buffer])) then Fail;
  end;

  { Width is how many numbers each item must have. }
  function ReadNumbers(Index, Width: Integer): TNumbers;
  const
    Shapes: array[1..4] of string = ('SCALAR', 'VEC2', 'VEC3', 'VEC4');
  var
    Item: TJSONObject;
    Kind, Count, Buffer, Start, Size, Step, One, I, J: Integer;
    Scaled: Boolean;
    P: PByte;
    Value: Double;
  begin
    Item := ItemOf('accessors', Index);
    Kind := Item.Get('componentType', 0);
    Count := Item.Get('count', 0);
    Scaled := Item.Get('normalized', False);
    if (Item.Get('type', '') <> Shapes[Width]) or (Count < 0) or (Count > MaxFaces * 3) or
      (Item.Find('sparse') <> nil) then Fail;
    case Kind of
      5120, 5121: One := 1;
      5122, 5123: One := 2;
      5125, 5126: One := 4;
    else
      Fail;
      One := 0;
    end;
    Result := nil;
    SetLength(Result, Count * Width);
    if Item.Find('bufferView') = nil then Exit;
    ViewOf(Item.Get('bufferView', -1), Buffer, Start, Size, Step);
    if Step = 0 then Step := One * Width;
    I := Item.Get('byteOffset', 0);
    if (I < 0) or (Step < 0) or (Count > 0) and
      (I + Int64(Count - 1) * Step + One * Width > Size) then Fail;
    Inc(Start, I);
    for I := 0 to Count - 1 do
      for J := 0 to Width - 1 do
      begin
        P := @Buffers[Buffer][Start + I * Step + J * One];
        case Kind of
          5120: Value := PShortInt(P)^;
          5121: Value := P^;
          5122: Value := SmallInt(LEtoN(PSmallInt(P)^));
          5123: Value := LEtoN(PWord(P)^);
          5125: Value := LEtoN(PLongWord(P)^);
        else
          Value := PSingle(P)^;
          if IsNan(Value) or IsInfinite(Value) then Fail;
        end;
        if Scaled then
          case Kind of
            5120: Value := Max(Value / 127, -1);
            5121: Value := Value / 255;
            5122: Value := Max(Value / 32767, -1);
            5123: Value := Value / 65535;
          end;
        Result[I * Width + J] := Value;
      end;
  end;

  procedure ReadMaterials;
  var
    I, Buffer, Start, Size, Step: Integer;
    Item, Look, Texture, Image: TJSONObject;
    Factor: TNumbers;
    Color: LongWord;
    Opacity: Double;
    Data: TBytes;
  begin
    SetLength(MaterialNumbers, CountOf('materials'));
    for I := 0 to High(MaterialNumbers) do
    begin
      Item := ItemOf('materials', I);
      Look := Item.Get('pbrMetallicRoughness', TJSONObject(nil));
      Color := $FFFFFF;
      Opacity := 1;
      Data := nil;
      if Look <> nil then
      begin
        Factor := NumbersOf(Look, 'baseColorFactor', 4);
        if Factor <> nil then
        begin
          Color := ScreenColor(Factor[0]) or ScreenColor(Factor[1]) shl 8 or
            ScreenColor(Factor[2]) shl 16;
          if Item.Get('alphaMode', 'OPAQUE') = 'BLEND' then Opacity := Factor[3];
        end;
        Texture := Look.Get('baseColorTexture', TJSONObject(nil));
        if Texture <> nil then
        begin
          Texture := ItemOf('textures', Texture.Get('index', -1));
          if Texture.Find('source') <> nil then
          begin
            Image := ItemOf('images', Texture.Get('source', -1));
            if Image.Find('bufferView') <> nil then
            begin
              ViewOf(Image.Get('bufferView', -1), Buffer, Start, Size, Step);
              Data := Copy(Buffers[Buffer], Start, Size);
            end
            else if StartsText('data:', Image.Get('uri', '')) then
              Data := AddressData(Image.Get('uri', ''))
            else
              Data := ReadPictureFile(PlainAddress(Image.Get('uri', '')));
            if not IsPicture(Data) then Data := nil;
          end;
        end;
      end;
      MaterialNumbers[I] := AddMaterial(Item.Get('name', ''), Color, Opacity, Data);
    end;
  end;

  procedure ReadPrimitive(Item: TJSONObject; Builder: TMeshBuilder);
  var
    Places: TJSONObject;
    Points, Ways, Spots, Indexes: TNumbers;
    Numbers: TIndexes;
    Mode, Material, I, K, N, Count: Integer;
    Corners: array[0..2] of Integer;
    Loop: array[0..2] of Integer;
    Lights: TVectors;
    MySpots: array of Double;
  begin
    Mode := Item.Get('mode', 4);
    if not (Mode in [4, 5, 6]) then Exit;
    Places := Item.Get('attributes', TJSONObject(nil));
    if (Places = nil) or (Places.Find('POSITION') = nil) then Exit;
    Material := Item.Get('material', -1);
    if Material > High(MaterialNumbers) then Fail;
    if Material >= 0 then
      Material := MaterialNumbers[Material]
    else
      Material := 0;
    Points := ReadNumbers(Places.Get('POSITION', -1), 3);
    Ways := nil;
    Spots := nil;
    if Places.Find('NORMAL') <> nil then Ways := ReadNumbers(Places.Get('NORMAL', -1), 3);
    if IsPictured(Material) and (Places.Find('TEXCOORD_0') <> nil) then
      Spots := ReadNumbers(Places.Get('TEXCOORD_0', -1), 2);
    N := Length(Points) div 3;
    if (Ways <> nil) and (Length(Ways) <> N * 3) or
      (Spots <> nil) and (Length(Spots) <> N * 2) then Fail;
    Numbers := nil;
    SetLength(Numbers, N);
    for I := 0 to N - 1 do
      Numbers[I] := Builder.AddPoint(PointIn(Vector3(Points[I * 3], Points[I * 3 + 1],
        Points[I * 3 + 2])));
    if Item.Find('indices') <> nil then
      Indexes := ReadNumbers(Item.Get('indices', -1), 1)
    else
    begin
      Indexes := nil;
      SetLength(Indexes, N);
      for I := 0 to N - 1 do
        Indexes[I] := I;
    end;
    for I := 0 to High(Indexes) do
      if (Indexes[I] < 0) or (Indexes[I] >= N) then Fail;
    Count := Length(Indexes) - 2;
    if Mode = 4 then Count := Length(Indexes) div 3;
    if Builder.NumFaces + Count > MaxFaces then
      raise ESketchError.Create('면이 너무 많아 가져올 수 없습니다.');
    for I := 0 to Count - 1 do
    begin
      for K := 0 to 2 do
        case Mode of
          4: Corners[K] := Round(Indexes[I * 3 + K]);
          5: Corners[K] := Round(Indexes[I + K]);
        else
          Corners[K] := Round(Indexes[IfThen(K = 0, 0, I + K)]);
        end;
      if (Mode = 5) and Odd(I) then
      begin
        K := Corners[1];
        Corners[1] := Corners[2];
        Corners[2] := K;
      end;
      Lights := nil;
      MySpots := nil;
      if Ways <> nil then SetLength(Lights, 3);
      if Spots <> nil then SetLength(MySpots, 6);
      for K := 0 to 2 do
      begin
        N := Corners[K];
        Loop[K] := Numbers[N];
        if Ways <> nil then
          Lights[K] := Normalize3(WayIn(Vector3(Ways[N * 3], Ways[N * 3 + 1],
            Ways[N * 3 + 2])));
        if Spots <> nil then
        begin
          MySpots[K * 2] := Spots[N * 2];
          { The first row of a picture is at 0 there. }
          MySpots[K * 2 + 1] := 1 - Spots[N * 2 + 1];
        end;
      end;
      Builder.AddFace(Loop, Material, Lights, MySpots);
    end;
  end;

  function PlaceOf(Item: TJSONObject): TPlace3;
  var
    M, T, S, Q: TNumbers;
    Size: Double;
  begin
    Result := NoPlace3;
    M := NumbersOf(Item, 'matrix', 16);
    if M <> nil then
    begin
      Result.X := Vector3(M[0], M[1], M[2]);
      Result.Y := Vector3(M[4], M[5], M[6]);
      Result.Z := Vector3(M[8], M[9], M[10]);
      Result.Origin := Vector3(M[12], M[13], M[14]);
      Exit;
    end;
    Q := NumbersOf(Item, 'rotation', 4);
    if Q <> nil then
    begin
      Size := Sqrt(Sqr(Q[0]) + Sqr(Q[1]) + Sqr(Q[2]) + Sqr(Q[3]));
      if Size < 1e-9 then Fail;
      Q[0] := Q[0] / Size;
      Q[1] := Q[1] / Size;
      Q[2] := Q[2] / Size;
      Q[3] := Q[3] / Size;
      Result.X := Vector3(1 - 2 * (Sqr(Q[1]) + Sqr(Q[2])), 2 * (Q[0] * Q[1] + Q[2] * Q[3]),
        2 * (Q[0] * Q[2] - Q[1] * Q[3]));
      Result.Y := Vector3(2 * (Q[0] * Q[1] - Q[2] * Q[3]), 1 - 2 * (Sqr(Q[0]) + Sqr(Q[2])),
        2 * (Q[1] * Q[2] + Q[0] * Q[3]));
      Result.Z := Vector3(2 * (Q[0] * Q[2] + Q[1] * Q[3]), 2 * (Q[1] * Q[2] - Q[0] * Q[3]),
        1 - 2 * (Sqr(Q[0]) + Sqr(Q[1])));
    end;
    S := NumbersOf(Item, 'scale', 3);
    if S <> nil then
    begin
      Result.X := Scale3(Result.X, S[0]);
      Result.Y := Scale3(Result.Y, S[1]);
      Result.Z := Scale3(Result.Z, S[2]);
    end;
    T := NumbersOf(Item, 'translation', 3);
    if T <> nil then Result.Origin := Vector3(T[0], T[1], T[2]);
  end;

  function IndexesOf(Item: TJSONObject; const Name: string): TIndexes;
  var
    List: TJSONArray;
    I: Integer;
  begin
    Result := nil;
    List := Item.Get(Name, TJSONArray(nil));
    if List = nil then Exit;
    SetLength(Result, List.Count);
    for I := 0 to High(Result) do
      Result[I] := List.Integers[I];
  end;

var
  Data, Inside: TBytes;
  Text: string;
  Json: TJSONData;
  Item: TJSONObject;
  List: TJSONArray;
  I, J: Integer;
  At, Size, Kind: LongWord;
  IsChild: array of Boolean;

  function WordAt(Place: Integer): LongWord;
  begin
    Move(Data[Place], Result, 4);
    Result := LEtoN(Result);
  end;

begin
  SetUnits(1000, True);
  { The format has only one unit. }
  FUnitSize := 1000;
  Data := ReadFile(FFileName);
  Inside := nil;
  if (Length(Data) >= 20) and (WordAt(0) = $46546C67) then
  begin
    if WordAt(4) <> 2 then Fail;
    At := 12;
    Text := '';
    while Int64(At) + 8 <= Length(Data) do
    begin
      Size := WordAt(At);
      Kind := WordAt(At + 4);
      Inc(At, 8);
      if Int64(At) + Size > Length(Data) then Fail;
      if (Kind = $4E4F534A) and (Text = '') then
        SetString(Text, PAnsiChar(@Data[At]), Size)
      else if (Kind = $004E4942) and (Inside = nil) then
        Inside := Copy(Data, At, Size);
      Inc(At, Size);
    end;
  end
  else if Data <> nil then
    SetString(Text, PAnsiChar(@Data[0]), Length(Data));
  Json := GetJSON(Text);
  try
    if not (Json is TJSONObject) then Fail;
    Root := TJSONObject(Json);
    List := Root.Get('extensionsRequired', TJSONArray(nil));
    if List <> nil then
      for I := 0 to List.Count - 1 do
        if MatchStr(List.Strings[I], ['KHR_draco_mesh_compression',
          'EXT_meshopt_compression']) then
          raise ESketchError.Create('압축된 glTF 파일은 읽을 수 없습니다. 압축하지 않고 다시 ' +
            '내보낸 파일을 써 주세요.');
    SetLength(Buffers, CountOf('buffers'));
    for I := 0 to High(Buffers) do
    begin
      Item := ItemOf('buffers', I);
      if Item.Find('uri') <> nil then
        Buffers[I] := AddressData(Item.Get('uri', ''))
      else
        Buffers[I] := Inside;
    end;
    ReadMaterials;
    for I := 0 to CountOf('meshes') - 1 do
    begin
      Item := ItemOf('meshes', I);
      AddMesh(Item.Get('name', ''));
      List := Item.Get('primitives', TJSONArray(nil));
      if List <> nil then
        for J := 0 to List.Count - 1 do
          ReadPrimitive(List.Objects[J], FMeshes[I].Builder);
    end;
    IsChild := nil;
    SetLength(IsChild, CountOf('nodes'));
    for I := 0 to High(IsChild) do
    begin
      Item := ItemOf('nodes', I);
      J := Item.Get('mesh', -1);
      if J > High(FMeshes) then Fail;
      AddNode(Item.Get('name', ''), J, PlaceIn(PlaceOf(Item)));
      FNodes[I].Children := IndexesOf(Item, 'children');
      for J := 0 to High(FNodes[I].Children) do
      begin
        if (FNodes[I].Children[J] < 0) or (FNodes[I].Children[J] > High(IsChild)) then Fail;
        IsChild[FNodes[I].Children[J]] := True;
      end;
    end;
    if CountOf('scenes') > 0 then
      FRoots := IndexesOf(ItemOf('scenes', Root.Get('scene', 0)), 'nodes')
    else
      for I := 0 to High(IsChild) do
        if not IsChild[I] then FRoots := Concat(FRoots, TIndexes.Create(I));
    for I := 0 to High(FRoots) do
      if (FRoots[I] < 0) or (FRoots[I] > High(FNodes)) then Fail;
  finally
    Json.Free;
  end;
end;

{ COLLADA }

procedure TModelReader.ReadDae;
type
  TNumbers = array of Double;
var
  Doc: TXMLDocument;
  { All elements with an id }
  Ids: TStringList;
  { The meshes for each geometry with its materials, and the nodes }
  MeshNames, NodeNames, MaterialNames: TStringList;

  function NameOf(Node: TDOMNode): string;
  begin
    Result := UTF8Encode(Node.NodeName);
    { Some files have a prefix in front of all names. }
    if Pos(':', Result) > 0 then Delete(Result, 1, Pos(':', Result));
  end;

  function TextOf(Node: TDOMNode): string;
  begin
    Result := '';
    if Node <> nil then Result := UTF8Encode(Node.TextContent);
  end;

  function Attribute(Node: TDOMNode; const Name: string): string;
  begin
    Result := UTF8Encode(TDOMElement(Node).GetAttribute(UTF8Decode(Name)));
  end;

  { The first one with this name inside, or nil }
  function Inside(Node: TDOMNode; const Name: string): TDOMNode;
  begin
    Result := nil;
    if Node = nil then Exit;
    Result := Node.FirstChild;
    while (Result <> nil) and ((Result.NodeType <> ELEMENT_NODE) or
      (NameOf(Result) <> Name)) do
      Result := Result.NextSibling;
  end;

  function ById(Address: string): TDOMNode;
  var
    I: Integer;
  begin
    if StartsStr('#', Address) then Delete(Address, 1, 1);
    Result := nil;
    if Ids.Find(Address, I) then Result := TDOMNode(Ids.Objects[I]);
  end;

  procedure FindIds(Node: TDOMNode; Depth: Integer);
  begin
    if Depth > 500 then Fail;
    Node := Node.FirstChild;
    while Node <> nil do
    begin
      if Node.NodeType = ELEMENT_NODE then
      begin
        if Attribute(Node, 'id') <> '' then Ids.AddObject(Attribute(Node, 'id'), Node);
        FindIds(Node, Depth + 1);
      end;
      Node := Node.NextSibling;
    end;
  end;

  function NumbersIn(const Text: string): TNumbers;
  var
    At, Start, N: Integer;
    Value: Double;
  begin
    Result := nil;
    N := 0;
    At := 1;
    repeat
      while (At <= Length(Text)) and (Text[At] <= ' ') do
        Inc(At);
      if At > Length(Text) then Break;
      Start := At;
      while (At <= Length(Text)) and (Text[At] > ' ') do
        Inc(At);
      if not TryStrToFloat(Copy(Text, Start, At - Start), Value, Dots) then Fail;
      if IsNan(Value) or IsInfinite(Value) then Fail;
      if N = Length(Result) then SetLength(Result, N * 2 + 16);
      Result[N] := Value;
      Inc(N);
    until False;
    SetLength(Result, N);
  end;

  { The numbers of a source, and how many belong together }
  function SourceOf(const Address: string; out Step: Integer): TNumbers;
  var
    Node, Accessor: TDOMNode;
  begin
    Node := ById(Address);
    if Node = nil then Fail;
    Accessor := Inside(Inside(Node, 'technique_common'), 'accessor');
    Step := 3;
    if Accessor <> nil then Step := StrToIntDef(Attribute(Accessor, 'stride'), 1);
    if Step < 1 then Fail;
    Result := NumbersIn(TextOf(Inside(Node, 'float_array')));
  end;

  { The number of our material for the id of one }
  function MaterialOf(const Id: string): Integer;
  var
    I: Integer;
    Node, Effect, Look, Item, Child: TDOMNode;
    Values: TNumbers;
    Color: LongWord;
    Opacity, Part: Double;
    Picture: TBytes;
    Name: string;

    { From the name that the texture has in the effect to the image }
    function PictureOf(const Name: string): TBytes;
    var
      Node, Image: TDOMNode;
      Found: string;
      Step: Integer;
    begin
      Result := nil;
      Found := Name;
      for Step := 1 to 2 do
      begin
        Node := Inside(Inside(Effect, 'profile_COMMON'), 'newparam');
        while (Node <> nil) and ((Node.NodeType <> ELEMENT_NODE) or
          (NameOf(Node) <> 'newparam') or (Attribute(Node, 'sid') <> Found)) do
          Node := Node.NextSibling;
        if Node = nil then Break;
        if Inside(Node, 'sampler2D') <> nil then
          Found := Trim(TextOf(Inside(Inside(Node, 'sampler2D'), 'source')))
        else
          Found := Trim(TextOf(Inside(Inside(Node, 'surface'), 'init_from')));
      end;
      Image := ById(Found);
      if Image = nil then Exit;
      Result := ReadPictureFile(PlainAddress(TextOf(Inside(Image, 'init_from'))));
    end;

  begin
    I := MaterialNames.IndexOf(Id);
    if I >= 0 then Exit(PtrInt(MaterialNames.Objects[I]));
    Result := 0;
    Node := ById(Id);
    if Node <> nil then
    begin
      Name := Attribute(Node, 'name');
      if Name = '' then Name := Attribute(Node, 'id');
      Color := $FFFFFF;
      Opacity := 1;
      Picture := nil;
      Look := nil;
      Item := Inside(Node, 'instance_effect');
      Effect := nil;
      if Item <> nil then Effect := ById(Attribute(Item, 'url'));
      Child := Inside(Inside(Effect, 'profile_COMMON'), 'technique');
      if Child <> nil then Child := Child.FirstChild;
      while (Child <> nil) and (Look = nil) do
      begin
        if (Child.NodeType = ELEMENT_NODE) and
          MatchStr(NameOf(Child), ['lambert', 'phong', 'blinn', 'constant']) then
          Look := Child;
        Child := Child.NextSibling;
      end;
      Item := Inside(Look, 'diffuse');
      if Inside(Item, 'color') <> nil then
      begin
        Values := NumbersIn(TextOf(Inside(Item, 'color')));
        if Length(Values) >= 3 then
          Color := Round(EnsureRange(Values[0], 0, 1) * 255) or
            Round(EnsureRange(Values[1], 0, 1) * 255) shl 8 or
            Round(EnsureRange(Values[2], 0, 1) * 255) shl 16;
      end
      else if Inside(Item, 'texture') <> nil then
        Picture := PictureOf(Attribute(Inside(Item, 'texture'), 'texture'));
      Part := 1;
      if Inside(Inside(Look, 'transparency'), 'float') <> nil then
      begin
        Values := NumbersIn(TextOf(Inside(Inside(Look, 'transparency'), 'float')));
        if Values <> nil then Part := Values[0];
      end;
      Item := Inside(Look, 'transparent');
      if Inside(Item, 'color') <> nil then
      begin
        Values := NumbersIn(TextOf(Inside(Item, 'color')));
        if Length(Values) >= 4 then
          if Attribute(Item, 'opaque') = 'RGB_ZERO' then
            Opacity := 1 - (Values[0] + Values[1] + Values[2]) / 3 * Part
          else
            Opacity := Values[3] * Part;
      end
      else if Look <> nil then
        if (Item = nil) and (Part > 0) then Opacity := Part;
      Result := AddMaterial(Name, Color, Opacity, Picture);
    end;
    MaterialNames.AddObject(Id, TObject(PtrInt(Result)));
  end;

  { Bound has a line for each symbol, with the id of its material }
  procedure ReadGeometry(Mesh: TDOMNode; Builder: TMeshBuilder; Bound: TStringList);
  var
    Node, Item, Vertices: TDOMNode;
    Kind, Meaning, Address: string;
    Points, Ways, Spots: TNumbers;
    PointStep, WayStep, SpotStep, PointAt, WayAt, SpotAt, Stride, Material: Integer;
    Places: TIndexes;
    { For each point of the file ours, or -1 }
    Mine: TIndexes;
    Indexes, Sizes: TNumbers;
    I, N, At: Integer;
    Turned: Boolean;

    procedure Input(Item: TDOMNode; Offset: Integer);
    begin
      Meaning := Attribute(Item, 'semantic');
      Address := Attribute(Item, 'source');
      if Meaning = 'POSITION' then
      begin
        Points := SourceOf(Address, PointStep);
        PointAt := Offset;
      end
      else if Meaning = 'NORMAL' then
      begin
        Ways := SourceOf(Address, WayStep);
        WayAt := Offset;
      end
      else if (Meaning = 'TEXCOORD') and (Spots = nil) then
      begin
        Spots := SourceOf(Address, SpotStep);
        SpotAt := Offset;
      end;
    end;

    { Corners count in groups of Stride numbers from the beginning of Indexes. }
    procedure AddOne(const Corners: array of Integer);
    var
      Loop: TIndexes;
      Lights: TVectors;
      MySpots: array of Double;
      I, K: Integer;

      function IndexAt(Offset, Step, Size: Integer): Integer;
      var
        Spot: Integer;
      begin
        Spot := Corners[I] * Stride + Offset;
        if Spot > High(Indexes) then Fail;
        Result := Round(Indexes[Spot]);
        if (Result < 0) or ((Int64(Result) + 1) * Step > Size) then Fail;
      end;

    begin
      SetLength(Loop, Length(Corners));
      Lights := nil;
      MySpots := nil;
      if Ways <> nil then SetLength(Lights, Length(Corners));
      if (Spots <> nil) and IsPictured(Material) then
        SetLength(MySpots, Length(Corners) * 2);
      for I := 0 to High(Corners) do
      begin
        K := IndexAt(PointAt, PointStep, Length(Points));
        if Mine[K] < 0 then
          Mine[K] := Builder.AddPoint(PointIn(Vector3(Points[K * PointStep],
            Points[K * PointStep + 1], Points[K * PointStep + 2])));
        Loop[I] := Mine[K];
        if Lights <> nil then
        begin
          K := IndexAt(WayAt, WayStep, Length(Ways)) * WayStep;
          Lights[I] := Normalize3(WayIn(Vector3(Ways[K], Ways[K + 1], Ways[K + 2])));
        end;
        if MySpots <> nil then
        begin
          K := IndexAt(SpotAt, SpotStep, Length(Spots)) * SpotStep;
          MySpots[I * 2] := Spots[K];
          MySpots[I * 2 + 1] := Spots[K + 1];
        end;
      end;
      Builder.AddFace(Loop, Material, Lights, MySpots);
      if Builder.NumFaces > MaxFaces then
        raise ESketchError.Create('면이 너무 많아 가져올 수 없습니다.');
    end;

    procedure AddCorners(First, Count: Integer);
    var
      I: Integer;
    begin
      SetLength(Places, Count);
      for I := 0 to Count - 1 do
        Places[I] := First + I;
      AddOne(Places);
    end;

  begin
    Node := Mesh.FirstChild;
    while Node <> nil do
    begin
      Kind := '';
      if Node.NodeType = ELEMENT_NODE then Kind := NameOf(Node);
      if MatchStr(Kind, ['triangles', 'polylist', 'polygons', 'tristrips', 'trifans']) then
      begin
        Points := nil;
        Ways := nil;
        Spots := nil;
        Stride := 1;
        Item := Node.FirstChild;
        while Item <> nil do
        begin
          if (Item.NodeType = ELEMENT_NODE) and (NameOf(Item) = 'input') then
          begin
            N := StrToIntDef(Attribute(Item, 'offset'), 0);
            if (N < 0) or (N > 100) then Fail;
            Stride := Max(Stride, N + 1);
            if Attribute(Item, 'semantic') = 'VERTEX' then
            begin
              Vertices := ById(Attribute(Item, 'source'));
              if Vertices = nil then Fail;
              Vertices := Vertices.FirstChild;
              while Vertices <> nil do
              begin
                if (Vertices.NodeType = ELEMENT_NODE) and (NameOf(Vertices) = 'input') then
                  Input(Vertices, N);
                Vertices := Vertices.NextSibling;
              end;
            end
            else
              Input(Item, N);
          end;
          Item := Item.NextSibling;
        end;
        if (Points = nil) or (PointStep < 3) or (Ways <> nil) and (WayStep < 3) or
          (Spots <> nil) and (SpotStep < 2) then Fail;
        SetLength(Mine, Length(Points) div PointStep);
        for I := 0 to High(Mine) do
          Mine[I] := -1;
        Material := 0;
        if Bound.IndexOfName(Attribute(Node, 'material')) >= 0 then
          Material := MaterialOf(Bound.Values[Attribute(Node, 'material')]);
        Sizes := nil;
        if Kind = 'polylist' then Sizes := NumbersIn(TextOf(Inside(Node, 'vcount')));
        Item := Node.FirstChild;
        while Item <> nil do
        begin
          if (Item.NodeType = ELEMENT_NODE) and ((NameOf(Item) = 'p') or
            (NameOf(Item) = 'ph')) then
          begin
            { Holes of a polygon are left out. }
            if NameOf(Item) = 'ph' then
              Indexes := NumbersIn(TextOf(Inside(Item, 'p')))
            else
              Indexes := NumbersIn(TextOf(Item));
            N := Length(Indexes) div Stride;
            if Kind = 'triangles' then
              for I := 0 to N div 3 - 1 do
                AddCorners(I * 3, 3)
            else if Kind = 'polylist' then
            begin
              At := 0;
              for I := 0 to High(Sizes) do
              begin
                if (Sizes[I] < 0) or (Sizes[I] > N - At) then Fail;
                if Sizes[I] >= 3 then AddCorners(At, Round(Sizes[I]));
                Inc(At, Round(Sizes[I]));
              end;
            end
            else if Kind = 'polygons' then
            begin
              if N >= 3 then AddCorners(0, N);
            end
            else
            begin
              Turned := False;
              for I := 0 to N - 3 do
              begin
                if Kind = 'trifans' then
                  AddOne([0, I + 1, I + 2])
                else if Turned then
                  AddOne([I, I + 2, I + 1])
                else
                  AddOne([I, I + 1, I + 2]);
                Turned := not Turned;
              end;
            end;
          end;
          Item := Item.NextSibling;
        end;
      end;
      Node := Node.NextSibling;
    end;
  end;

  { The number of the mesh, or -1 }
  function MeshOf(Item: TDOMNode): Integer;
  var
    Geometry, Node: TDOMNode;
    Bound: TStringList;
    Key: string;
    I: Integer;
  begin
    Result := -1;
    Geometry := ById(Attribute(Item, 'url'));
    if (Geometry <> nil) and (NameOf(Geometry) = 'controller') then
    begin
      Node := Inside(Geometry, 'skin');
      if Node = nil then Exit;
      Geometry := ById(Attribute(Node, 'source'));
    end;
    if Inside(Geometry, 'mesh') = nil then Exit;
    Bound := TStringList.Create;
    try
      Node := Inside(Inside(Inside(Item, 'bind_material'), 'technique_common'),
        'instance_material');
      while Node <> nil do
      begin
        if (Node.NodeType = ELEMENT_NODE) and (NameOf(Node) = 'instance_material') then
          Bound.Values[Attribute(Node, 'symbol')] := Attribute(Node, 'target');
        Node := Node.NextSibling;
      end;
      Key := Attribute(Geometry, 'id') + #1 + Bound.Text;
      I := MeshNames.IndexOf(Key);
      if I >= 0 then Exit(PtrInt(MeshNames.Objects[I]));
      AddMesh(Attribute(Geometry, 'name'));
      Result := High(FMeshes);
      MeshNames.AddObject(Key, TObject(PtrInt(Result)));
      ReadGeometry(Inside(Geometry, 'mesh'), FMeshes[Result].Builder, Bound);
    finally
      Bound.Free;
    end;
  end;

  { The place of a node: all of its turns and moves, one inside of the other }
  function PlaceOf(Node: TDOMNode): TPlace3;
  var
    V: TNumbers;
    One: TPlace3;
    Name: string;
    Axis: TVector3;
  begin
    Result := NoPlace3;
    Node := Node.FirstChild;
    while Node <> nil do
    begin
      Name := '';
      if Node.NodeType = ELEMENT_NODE then Name := NameOf(Node);
      if MatchStr(Name, ['matrix', 'translate', 'rotate', 'scale']) then
      begin
        V := NumbersIn(TextOf(Node));
        One := NoPlace3;
        if (Name = 'matrix') and (Length(V) >= 12) then
        begin
          One.X := Vector3(V[0], V[4], V[8]);
          One.Y := Vector3(V[1], V[5], V[9]);
          One.Z := Vector3(V[2], V[6], V[10]);
          One.Origin := Vector3(V[3], V[7], V[11]);
        end
        else if (Name = 'translate') and (Length(V) >= 3) then
          One.Origin := Vector3(V[0], V[1], V[2])
        else if (Name = 'scale') and (Length(V) >= 3) then
        begin
          One.X.X := V[0];
          One.Y.Y := V[1];
          One.Z.Z := V[2];
        end
        else if (Name = 'rotate') and (Length(V) >= 4) then
        begin
          Axis := Normalize3(Vector3(V[0], V[1], V[2]));
          One.X := Rotate3(One.X, Axis, DegToRad(V[3]));
          One.Y := Rotate3(One.Y, Axis, DegToRad(V[3]));
          One.Z := Rotate3(One.Z, Axis, DegToRad(V[3]));
        end;
        Result := PlaceInside(Result, One);
      end;
      Node := Node.NextSibling;
    end;
  end;

  function ReadNode(Node: TDOMNode; Depth: Integer): Integer;
  var
    Item: TDOMNode;
    Name: string;
    Child, Known: Integer;
  begin
    if Depth > 200 then Fail;
    { Library nodes are there once, however often they are used. }
    Name := Attribute(Node, 'id');
    if Name <> '' then
    begin
      Known := NodeNames.IndexOf(Name);
      if Known >= 0 then Exit(PtrInt(NodeNames.Objects[Known]));
    end;
    Result := AddNode(Attribute(Node, 'name'), -1, PlaceIn(PlaceOf(Node)));
    if Name <> '' then NodeNames.AddObject(Name, TObject(PtrInt(Result)));
    Item := Node.FirstChild;
    while Item <> nil do
    begin
      Child := -1;
      Name := '';
      if Item.NodeType = ELEMENT_NODE then Name := NameOf(Item);
      if Name = 'node' then
        Child := ReadNode(Item, Depth + 1)
      else if Name = 'instance_node' then
      begin
        if ById(Attribute(Item, 'url')) <> nil then
          Child := ReadNode(ById(Attribute(Item, 'url')), Depth + 1);
      end
      else if (Name = 'instance_geometry') or (Name = 'instance_controller') then
      begin
        Child := MeshOf(Item);
        if Child >= 0 then Child := AddNode(FMeshes[Child].Name, Child, NoPlace3);
      end;
      if Child >= 0 then
        FNodes[Result].Children := Concat(FNodes[Result].Children, TIndexes.Create(Child));
      Item := Item.NextSibling;
    end;
  end;

var
  Root, Node: TDOMNode;
  Size: Double;
  Item: Integer;
  Stream: TBytesStream;
begin
  Doc := nil;
  Ids := TStringList.Create;
  MeshNames := TStringList.Create;
  NodeNames := TStringList.Create;
  MaterialNames := TStringList.Create;
  Stream := TBytesStream.Create(ReadFile(FFileName));
  try
    Ids.CaseSensitive := True;
    MeshNames.CaseSensitive := True;
    NodeNames.CaseSensitive := True;
    MaterialNames.CaseSensitive := True;
    Ids.Sorted := True;
    ReadXMLFile(Doc, Stream);
    Root := Doc.DocumentElement;
    if (Root = nil) or (NameOf(Root) <> 'COLLADA') then Fail;
    FindIds(Root, 0);
    Node := Inside(Root, 'asset');
    Size := 1000;
    if Inside(Node, 'unit') <> nil then
      if not TryStrToFloat(Attribute(Inside(Node, 'unit'), 'meter'), Size, Dots) or
        (Size <= 0) then
        Size := 1000
      else
        Size := Size * 1000;
    SetUnits(Size, Trim(TextOf(Inside(Node, 'up_axis'))) <> 'Z_UP');
    Node := Inside(Inside(Root, 'scene'), 'instance_visual_scene');
    if Node <> nil then Node := ById(Attribute(Node, 'url'));
    if Node = nil then Node := Inside(Inside(Root, 'library_visual_scenes'), 'visual_scene');
    if Node = nil then Fail;
    Node := Node.FirstChild;
    while Node <> nil do
    begin
      if (Node.NodeType = ELEMENT_NODE) and (NameOf(Node) = 'node') then
      begin
        Item := ReadNode(Node, 0);
        FRoots := Concat(FRoots, TIndexes.Create(Item));
      end;
      Node := Node.NextSibling;
    end;
  finally
    Stream.Free;
    MaterialNames.Free;
    NodeNames.Free;
    MeshNames.Free;
    Ids.Free;
    Doc.Free;
  end;
end;

function IsModelFile(const FileName: string): Boolean;
begin
  Result := MatchText(ExtractFileExt(FileName), ImportKinds);
end;

function KnowsUnit(const FileName: string): Boolean;
var
  Stream: TFileStream;
  Text: string;
begin
  Result := not MatchText(ExtractFileExt(FileName), ['.stl', '.obj']);
  if Result or not SameText(ExtractFileExt(FileName), '.obj') then Exit;
  try
    Stream := TFileStream.Create(FileName, fmOpenRead or fmShareDenyWrite);
    try
      SetLength(Text, Min(1000, Stream.Size));
      if Text <> '' then Stream.ReadBuffer(Text[1], Length(Text));
      Result := Pos('# file units = ', LowerCase(Text)) > 0;
    finally
      Stream.Free;
    end;
  except
    Result := False;
  end;
end;

function ReadModel(const FileName: string; const Options: TImportOptions): TSketchState;
var
  Reader: TModelReader;
  Kind: string;
begin
  Kind := LowerCase(ExtractFileExt(FileName));
  if not IsModelFile(FileName) then
    raise ESketchError.Create('OBJ, STL, GLB, glTF, DAE 파일만 읽을 수 있습니다.');
  Reader := TModelReader.Create;
  try
    Reader.FFileName := FileName;
    Reader.FOptions := Options;
    try
      if Kind = '.stl' then
        Reader.ReadStl
      else if Kind = '.obj' then
        Reader.ReadObj
      else if Kind = '.dae' then
        Reader.ReadDae
      else
        Reader.ReadGltf;
      Reader.MakeState;
    except
      on ESketchError do raise;
      on EOutOfMemory do raise;
      on Exception do Reader.Fail;
    end;
    Result := Reader.FState;
  finally
    Reader.Free;
  end;
end;

function ImportModel(Model: TSketchModel; const FileName: string;
  const Options: TImportOptions): Integer;
begin
  Result := Model.AddModel(ChangeFileExt(ExtractFileName(FileName), ''),
    ReadModel(FileName, Options));
end;

initialization
  Dots := DefaultFormatSettings;
  Dots.DecimalSeparator := '.';
  Dots.ThousandSeparator := #0;
end.
