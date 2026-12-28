{ What a new model begins with: the units, the style, the camera, and maybe something that is
  there already. Some are built in, and the user can add models of their own. }
unit Scene3D.Sketch.Templates;

{$mode delphi}{$H+}

interface

uses
  SysUtils, Classes, Vcl.Graphics, Scene3D.Geometry, Scene3D.Sketch.Look, Scene3D.Sketch.Units,
  Scene3D.Sketch.Model, Scene3D.Sketch.Storage, Scene3D.Sketch.Modeler;

type
  TSketchTemplate = record
    { Stays the same, so that a program can keep it }
    Key: string;
    Name, About: string;
    { Empty for those that are built in }
    FileName: string;
  end;
  TTemplateItems = array of TSketchTemplate;

  { Without a Folder there are only those that are built in. }
  TSketchTemplates = class(TComponent)
  private
    FModeler: TSketchModeler;
    FFolder, FDefaultKey: string;
    FItems: TTemplateItems;
    FRead: Boolean;
    function GetCount: Integer;
    function GetItem(Index: Integer): TSketchTemplate;
    procedure SetFolder(const Value: string);
    procedure SetModeler(Value: TSketchModeler);
    procedure Need;
    { Changes an empty model }
    procedure Fill(Index: Integer; Model: TSketchModel);
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    { Reads the folder again. Files that are no models are left out. }
    procedure Refresh;
    { -1 when there is none }
    function IndexOf(const Key: string): Integer;
    { The one with DefaultKey, or else the first one }
    function DefaultIndex: Integer;
    { Begins a new model. What was there cannot be brought back. Raises ESketchError when the
      file cannot be read, and leaves the model as it is. }
    procedure Start(Index: Integer);
    procedure StartDefault;
    { Where Save writes a template with this name }
    function FileFor(const Name: string): string;
    { Keeps the model of the Modeler, with everything in it, as a template. The name of the file
      can be without a folder and an ending. Returns its number. }
    function Save(const Name, About, FileName: string): Integer;
    { Deletes the file. Those that are built in stay. }
    procedure Remove(Index: Integer);
    { What a new model looks like, drawn by the Modeler }
    procedure TakePicture(Index: Integer; Bitmap: TBitmap; Width, Height: Integer);
    property Count: Integer read GetCount;
    { From 0 }
    property Items[Index: Integer]: TSketchTemplate read GetItem; default;
  published
    property Modeler: TSketchModeler read FModeler write SetModeler;
    { Where the templates of the user are. Save makes it when it is not there. }
    property Folder: string read FFolder write SetFolder;
    property DefaultKey: string read FDefaultKey write FDefaultKey;
  end;

implementation

type
  TBuiltIn = record
    Key, Name, About: string;
    Units: TSketchUnits;
    Profiles, Sky, Ground, Figure: Boolean;
    BackColor, SkyColor, GroundColor, CutColor: LongWord;
    { Without an angle the camera looks straight down, and there is no perspective. Then the
      eye tells how high a part of the ground one sees. }
    Eye, Target: TVector3;
    Angle: Double;
  end;

const
  { The first one is how a model of TSketchModeler begins. }
  BuiltIns: array[0..11] of TBuiltIn = (
    (Key: 'usual'; Name: '기본'; About: '무엇이든 그릴 수 있는 처음 설정입니다. 단위는 밀리미터입니다.';
      Units: (Format: ufDecimal; LengthUnit: luMillimeter; Precision: 1; Bare: False;
        AreaPrecision: 2; VolumePrecision: 2; AnglePrecision: 1);
      Profiles: False; Sky: True; Ground: True; Figure: True;
      BackColor: $C8AE9C; SkyColor: $DDA868; GroundColor: $C9C1BF; CutColor: $4A4644;
      Eye: (X: 3600; Y: -7000; Z: 2600); Target: (X: 200; Y: 0; Z: 1100); Angle: 35),
    (Key: 'simple-m'; Name: '단순 - 미터';
      About: '색이 단순하고 윤곽선이 굵은 일반 모델용 설정입니다.';
      Units: (Format: ufDecimal; LengthUnit: luMeter; Precision: 2; Bare: False;
        AreaPrecision: 2; VolumePrecision: 2; AnglePrecision: 1);
      Profiles: True; Sky: True; Ground: False; Figure: True;
      BackColor: $C6B7A2; SkyColor: $D59A2A; GroundColor: $C6BFBF; CutColor: $000000;
      Eye: (X: 4800; Y: -6100; Z: 1900); Target: (X: -300; Y: 1700; Z: 850); Angle: 35),
    (Key: 'building-mm'; Name: '건축 - 밀리미터';
      About: '건물을 그리는 설정입니다. 조금 높은 곳에서 봅니다.';
      Units: (Format: ufDecimal; LengthUnit: luMillimeter; Precision: 0; Bare: False;
        AreaPrecision: 2; VolumePrecision: 2; AnglePrecision: 1);
      Profiles: True; Sky: True; Ground: False; Figure: True;
      BackColor: $BBB2A4; SkyColor: $D0CDC6; GroundColor: $C9CCCC; CutColor: $000000;
      Eye: (X: 7400; Y: -7900; Z: 3500); Target: (X: 0; Y: 3300; Z: 100); Angle: 35),
    (Key: 'building-m'; Name: '건축 - 미터';
      About: '건물을 그리는 설정입니다. 조금 높은 곳에서 봅니다.';
      Units: (Format: ufDecimal; LengthUnit: luMeter; Precision: 2; Bare: False;
        AreaPrecision: 2; VolumePrecision: 2; AnglePrecision: 1);
      Profiles: True; Sky: True; Ground: False; Figure: True;
      BackColor: $BBB2A4; SkyColor: $D0CDC6; GroundColor: $C9CCCC; CutColor: $000000;
      Eye: (X: 7400; Y: -7900; Z: 3500); Target: (X: 0; Y: 3300; Z: 100); Angle: 35),
    (Key: 'building-ft'; Name: '건축 - 피트와 인치';
      About: '건물을 피트와 인치로 그리는 설정입니다. 조금 높은 곳에서 봅니다.';
      Units: (Format: ufArchitectural; LengthUnit: luInch; Precision: 4; Bare: False;
        AreaPrecision: 2; VolumePrecision: 2; AnglePrecision: 1);
      Profiles: True; Sky: True; Ground: False; Figure: True;
      BackColor: $BBB2A4; SkyColor: $D0CDC6; GroundColor: $C9CCCC; CutColor: $000000;
      Eye: (X: 7400; Y: -7900; Z: 3500); Target: (X: 0; Y: 3300; Z: 100); Angle: 35),
    (Key: 'plan-mm'; Name: '평면도 - 밀리미터';
      About: '바로 위에서 원근 없이 봅니다. 도면을 깔고 그리기에 좋습니다.';
      Units: (Format: ufDecimal; LengthUnit: luMillimeter; Precision: 0; Bare: False;
        AreaPrecision: 2; VolumePrecision: 2; AnglePrecision: 1);
      Profiles: True; Sky: False; Ground: False; Figure: False;
      BackColor: $BBB2A4; SkyColor: $D0D1BD; GroundColor: $FFFFFF; CutColor: $7F7F7F;
      Eye: (X: 0; Y: 0; Z: 20000); Target: (X: 0; Y: 0; Z: 0); Angle: 0),
    (Key: 'plan-m'; Name: '평면도 - 미터';
      About: '바로 위에서 원근 없이 봅니다. 도면을 깔고 그리기에 좋습니다.';
      Units: (Format: ufDecimal; LengthUnit: luMeter; Precision: 2; Bare: False;
        AreaPrecision: 2; VolumePrecision: 2; AnglePrecision: 1);
      Profiles: True; Sky: False; Ground: False; Figure: False;
      BackColor: $BBB2A4; SkyColor: $D0D1BD; GroundColor: $FFFFFF; CutColor: $7F7F7F;
      Eye: (X: 0; Y: 0; Z: 20000); Target: (X: 0; Y: 0; Z: 0); Angle: 0),
    (Key: 'room-mm'; Name: '실내 - 밀리미터';
      About: '방 안에 선 것처럼 낮고 넓게 봅니다.';
      Units: (Format: ufDecimal; LengthUnit: luMillimeter; Precision: 0; Bare: False;
        AreaPrecision: 2; VolumePrecision: 2; AnglePrecision: 1);
      Profiles: False; Sky: False; Ground: True; Figure: True;
      BackColor: $BBB2A4; SkyColor: $D0D1BD; GroundColor: $DDDDDD; CutColor: $3F3F3F;
      Eye: (X: 2100; Y: -3200; Z: 1400); Target: (X: -1200; Y: 1100; Z: 1100); Angle: 45),
    (Key: 'garden-m'; Name: '조경 - 미터';
      About: '정원과 넓은 땅을 그리는 설정입니다. 바닥은 풀빛입니다.';
      Units: (Format: ufDecimal; LengthUnit: luMeter; Precision: 2; Bare: False;
        AreaPrecision: 2; VolumePrecision: 2; AnglePrecision: 1);
      Profiles: False; Sky: True; Ground: True; Figure: True;
      BackColor: $BBB2A4; SkyColor: $CDB39F; GroundColor: $9EBEB2; CutColor: $000000;
      Eye: (X: 13500; Y: -20500; Z: 7600); Target: (X: 0; Y: 0; Z: 1000); Angle: 35),
    (Key: 'town-m'; Name: '도시 계획 - 미터';
      About: '여러 건물과 길을 멀리서 봅니다.';
      Units: (Format: ufDecimal; LengthUnit: luMeter; Precision: 2; Bare: False;
        AreaPrecision: 2; VolumePrecision: 2; AnglePrecision: 1);
      Profiles: True; Sky: True; Ground: False; Figure: False;
      BackColor: $BBB2A4; SkyColor: $EAC07A; GroundColor: $C9CCCC; CutColor: $000000;
      Eye: (X: 110000; Y: -165000; Z: 60000); Target: (X: 0; Y: 0; Z: 10000); Angle: 30),
    (Key: 'wood-mm'; Name: '목공 - 밀리미터';
      About: '가구와 부품을 0.1밀리미터까지 재며 그립니다.';
      Units: (Format: ufDecimal; LengthUnit: luMillimeter; Precision: 1; Bare: False;
        AreaPrecision: 2; VolumePrecision: 2; AnglePrecision: 1);
      Profiles: True; Sky: False; Ground: False; Figure: False;
      BackColor: $BBB2A4; SkyColor: $D0CDC6; GroundColor: $D4D8DA; CutColor: $3F3F3F;
      Eye: (X: 1700; Y: -2400; Z: 1700); Target: (X: 300; Y: 300; Z: 300); Angle: 35),
    (Key: 'print-mm'; Name: '3D 인쇄 - 밀리미터';
      About: '작은 물건을 가까이에서 봅니다. 뒤집힌 면이 빨갛게 보여 고치기 쉽습니다.';
      Units: (Format: ufDecimal; LengthUnit: luMillimeter; Precision: 2; Bare: False;
        AreaPrecision: 2; VolumePrecision: 2; AnglePrecision: 1);
      Profiles: True; Sky: True; Ground: False; Figure: False;
      BackColor: $1E1ED2; SkyColor: $CBA34A; GroundColor: $D4D8DA; CutColor: $3F3F3F;
      Eye: (X: -80; Y: -400; Z: 330); Target: (X: 100; Y: 80; Z: 60); Angle: 35));
  FileKey = 'file:';

{ TSketchTemplates }

procedure TSketchTemplates.SetModeler(Value: TSketchModeler);
begin
  if Value = FModeler then Exit;
  if FModeler <> nil then FModeler.RemoveFreeNotification(Self);
  FModeler := Value;
  if FModeler <> nil then FModeler.FreeNotification(Self);
end;

procedure TSketchTemplates.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FModeler) then FModeler := nil;
end;

procedure TSketchTemplates.SetFolder(const Value: string);
begin
  if Value = FFolder then Exit;
  FFolder := Value;
  FRead := False;
end;

procedure TSketchTemplates.Need;
begin
  if not FRead then Refresh;
end;

function TSketchTemplates.GetCount: Integer;
begin
  Need;
  Result := Length(FItems);
end;

function TSketchTemplates.GetItem(Index: Integer): TSketchTemplate;
begin
  Need;
  if (Index < 0) or (Index > High(FItems)) then
    raise ERangeError.CreateFmt('There is no template %d.', [Index]);
  Result := FItems[Index];
end;

procedure TSketchTemplates.Refresh;
var
  I: Integer;
  Search: TSearchRec;
  Path: string;
  Names: TStringList;
  Model: TSketchModel;
  New: TSketchTemplate;
begin
  FRead := True;
  SetLength(FItems, Length(BuiltIns));
  for I := 0 to High(BuiltIns) do
  begin
    FItems[I].Key := BuiltIns[I].Key;
    FItems[I].Name := BuiltIns[I].Name;
    FItems[I].About := BuiltIns[I].About;
    FItems[I].FileName := '';
  end;
  if FFolder = '' then Exit;
  Path := IncludeTrailingPathDelimiter(FFolder);
  Names := TStringList.Create;
  Model := nil;
  try
    if FindFirst(Path + '*', faAnyFile, Search) = 0 then
    try
      repeat
        if (Search.Attr and faDirectory = 0) and (Search.Name[1] <> '.') and
          SameText(ExtractFileExt(Search.Name), '.ask') then
          Names.Add(Search.Name);
      until FindNext(Search) <> 0;
    finally
      FindClose(Search);
    end;
    Names.Sort;
    Model := TSketchModel.Create;
    for I := 0 to Names.Count - 1 do
    begin
      try
        LoadSketch(Model, Path + Names[I]);
      except
        on ESketchError do Continue;
        on EStreamError do Continue;
      end;
      New.Key := FileKey + Names[I];
      New.FileName := Path + Names[I];
      New.Name := Model.About.Title;
      if New.Name = '' then New.Name := ChangeFileExt(Names[I], '');
      New.About := Model.About.Text;
      Insert([New], FItems, Length(FItems));
    end;
  finally
    Model.Free;
    Names.Free;
  end;
end;

function TSketchTemplates.IndexOf(const Key: string): Integer;
begin
  Need;
  for Result := 0 to High(FItems) do
    if FItems[Result].Key = Key then Exit;
  Result := -1;
end;

function TSketchTemplates.DefaultIndex: Integer;
begin
  Result := IndexOf(FDefaultKey);
  if Result < 0 then Result := 0;
end;

function CameraOf(const Item: TBuiltIn): TSketchCamera;
var
  Camera: TCamera3D;
begin
  Camera := TCamera3D.Create;
  try
    Camera.LookAt(Item.Eye, Item.Target);
    if Item.Angle > 0 then
      Camera.FieldOfView := Item.Angle
    else
    begin
      Camera.FieldOfView := 35;
      Camera.Projection := pkParallel;
      Camera.SetStandardView(svTop);
    end;
    Result := TakeCamera(Camera);
  finally
    Camera.Free;
  end;
end;

procedure TSketchTemplates.Fill(Index: Integer; Model: TSketchModel);
var
  Item: TBuiltIn;
  Style: TSketchStyle;
  None: TSketchAbout;
begin
  if GetItem(Index).FileName <> '' then
    LoadSketch(Model, FItems[Index].FileName)
  else
  begin
    Item := BuiltIns[Index];
    Style := DefaultStyle;
    Style.Profiles := Item.Profiles;
    Style.Sky := Item.Sky;
    Style.Ground := Item.Ground;
    Style.BackColor := Item.BackColor;
    Style.SkyColor := Item.SkyColor;
    Style.GroundColor := Item.GroundColor;
    Style.CutColor := Item.CutColor;
    { Small things are drawn one by one, and the others would only be in the way. }
    Style.HideRest := Item.Key = 'print-mm';
    Model.Style := Style;
    Model.Units := Item.Units;
    Model.NoFigure := not Item.Figure;
    Model.SetCamera(CameraOf(Item));
  end;
  { These tell about the template, not about what the user makes from it. }
  None := Default(TSketchAbout);
  Model.About := None;
end;

procedure TSketchTemplates.Start(Index: Integer);
var
  Model: TSketchModel;
begin
  if FModeler = nil then Exit;
  Model := TSketchModel.Create;
  try
    Fill(Index, Model);
    FModeler.TakeModel(Model);
  finally
    Model.Free;
  end;
end;

procedure TSketchTemplates.StartDefault;
begin
  Start(DefaultIndex);
end;

function TSketchTemplates.FileFor(const Name: string): string;
var
  I: Integer;
begin
  if FFolder = '' then
    raise ESketchError.Create('템플릿을 둘 폴더가 없습니다.');
  Result := Trim(Name);
  if SameText(Copy(Result, Length(Result) - 3, 4), '.ask') then
    SetLength(Result, Length(Result) - 4);
  for I := 1 to Length(Result) do
    if Result[I] in ['/', '\', ':', '*', '?', '"', '<', '>', '|', #0..#31] then
      Result[I] := '-';
  { Files that begin with a point are hidden. }
  while (Result <> '') and (Result[1] in ['.', ' ']) do
    Delete(Result, 1, 1);
  if Result = '' then
    raise ESketchError.Create('템플릿의 이름을 적으세요.');
  Result := IncludeTrailingPathDelimiter(FFolder) + Result + '.ask';
end;

function TSketchTemplates.Save(const Name, About, FileName: string): Integer;
var
  Path: string;
  Model: TSketchModel;
  Mine: TSketchAbout;
begin
  Result := -1;
  if FModeler = nil then Exit;
  Mine.Title := Trim(Name);
  Mine.Text := Trim(About);
  if Mine.Title = '' then
    raise ESketchError.Create('템플릿의 이름을 적으세요.');
  if Trim(FileName) = '' then
    Path := FileFor(Name)
  else
    Path := FileFor(FileName);
  if not ForceDirectories(FFolder) then
    raise ESketchError.CreateFmt('폴더 %s을(를) 만들 수 없습니다.', [FFolder]);
  FModeler.Editor.Cancel;
  Model := TSketchModel.Create;
  try
    Model.Assign(FModeler.Model.Whole);
    Model.About := Mine;
    Model.SetCamera(TakeCamera(FModeler.Camera));
    SaveSketch(Model, Path);
  finally
    Model.Free;
  end;
  Refresh;
  Result := IndexOf(FileKey + ExtractFileName(Path));
end;

procedure TSketchTemplates.Remove(Index: Integer);
var
  Item: TSketchTemplate;
begin
  Item := GetItem(Index);
  if Item.FileName = '' then
    raise ESketchError.Create('처음부터 있는 템플릿은 지울 수 없습니다.');
  if FileExists(Item.FileName) and not DeleteFile(Item.FileName) then
    raise ESketchError.CreateFmt('%s 파일을 지울 수 없습니다.', [Item.FileName]);
  if FDefaultKey = Item.Key then FDefaultKey := '';
  Delete(FItems, Index, 1);
end;

procedure TSketchTemplates.TakePicture(Index: Integer; Bitmap: TBitmap; Width,
  Height: Integer);
var
  Model: TSketchModel;
  Start: TSketchCamera;
begin
  if FModeler = nil then Exit;
  Model := TSketchModel.Create;
  try
    Fill(Index, Model);
    Start := TakeCamera(FModeler.Camera);
    FModeler.Editor.BeginPictures;
    try
      FModeler.Editor.PictureModel.Assign(Model.Whole);
      { Some have nothing else that one could see. }
      FModeler.Editor.PictureAxes := Model.Style.Axes;
      if Model.Camera.Known then PutCamera(Model.Camera, FModeler.Camera);
      if not FModeler.Editor.TakePicture(Bitmap, Width, Height) then
        raise ESketchError.Create('이 크기의 그림을 만들 수 없습니다.');
    finally
      FModeler.Editor.EndPictures;
      PutCamera(Start, FModeler.Camera);
      FModeler.Invalidate;
    end;
  finally
    Model.Free;
  end;
end;

end.
